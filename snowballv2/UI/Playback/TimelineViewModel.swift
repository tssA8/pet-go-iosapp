//
//  TimelineViewModel.swift
//  snowballv2
//
//  時間軸 ViewModel (HomeKit-style Timeline)
//  包含：Task 取消 + 下載去重 + player → timeline 回饋迴路
//

import SwiftUI
import AVKit
import Combine

/// Timeline playback state
enum TimelinePlaybackState: Equatable {
    case idle
    case loading
    case playing(url: String)
    case gap  // No recording at this timestamp
    case downloading(progress: String)
    case error(String)
}

/// TimelineViewModel manages timeline data, scrubbing, and playback coordination
@MainActor
final class TimelineViewModel: ObservableObject {
    // MARK: - Published State
    
    @Published var blocks: [TimelineBlock] = []
    @Published var events: [AIEvent] = []  // ✅ AI 事件
    @Published var playbackState: TimelinePlaybackState = .idle
    @Published var currentTimestamp: Int = 0  // milliseconds (由 time observer 更新)
    @Published var isLoadingBlocks = false
    @Published var player: AVPlayer = AVPlayer()  // ✅ Fix #2: 非 optional，避免 UI/VM 不同步
    @Published var currentVideoURL: String?
    @Published var isUserScrubbing = false  // ✅ 防止 observer 搶走 scrubbing 時的 timestamp
    @Published var selectedDate: Date = Date()  // ✅ 日期選擇器同步
    @Published var isLive: Bool = true          // ✅ 是否為 Live 模式
    
    // MARK: - Configuration
    
    let cameraId: String
    private let nvrClient: NVRClient
    private let throttler = RequestThrottler(minInterval: 0.2)
    private let debouncer = RequestDebouncer(delay: 0.5)  // ✅ 增加到 0.5s 避免過於頻繁的播放切換
    private var liveTimer: Timer? // ✅ 用於 Live 模式更新時間
    
    // MARK: - Task Management
    
    private var mappingTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?
    
    // MARK: - Download Deduplication
    
    private var downloadTasks: [String: Task<URL, Error>] = [:]
    
    /// 單飛鎖：同一個 ts 不重複處理
    private var lastScrubEndTs: Int = 0
    
    // MARK: - Time Observer (player → timeline 回饋)
    
    private var timeObserverToken: Any?
    private var playbackAnchorMs: Int?  // 這支影片的 0 秒對應時間軸哪個 timestamp
    private var lastObserverBucket: Int = -1  // 去抖用：200ms bucket
    private var lastPlaybackSwitchTime: Date = .distantPast  // ✅ 防止過於頻繁的播放切換
    
    // MARK: - Timeline Range
    
    var timelineStartMs: Int = 0
    var timelineEndMs: Int = 0
    
    // ✅ Fix #3: 防止重複載入相同範圍
    private var lastLoadedRange: (Int, Int)?
    private var lastLoadAt = Date.distantPast
    
    // MARK: - Init
    
    init(cameraId: String, nvrClient: NVRClient) {
        self.cameraId = cameraId
        self.nvrClient = nvrClient
        startLiveTimer()
    }
    
    deinit {
        // 直接 invalidate，不呼叫 MainActor 方法
        liveTimer?.invalidate()
    }
    
    // MARK: - Live Mode Logic
    
    func startLiveTimer() {
        stopLiveTimer()
        isLive = true
        currentTimestamp = Int(Date().timeIntervalSince1970 * 1000)
        
        liveTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isLive, !self.isUserScrubbing else { return }
            Task { @MainActor in
                self.currentTimestamp = Int(Date().timeIntervalSince1970 * 1000)
                
                // 如果目前選取的日期不是今天，自動切回今天
                if !Calendar.current.isDateInToday(self.selectedDate) {
                    self.selectedDate = Date()
                    await self.loadTimeline(for: Date())
                }
            }
        }
    }
    
    func stopLiveTimer() {
        liveTimer?.invalidate()
        liveTimer = nil
    }
    
    func returnToLive() {
        // ✅ 完整清除回放狀態
        player.pause()
        detachTimeObserver()
        playbackAnchorMs = nil
        lastObserverBucket = -1
        currentVideoURL = nil
        player.replaceCurrentItem(with: nil)
        playbackState = .idle
        
        // 回到 Live 模式
        startLiveTimer()
    }
    
    // MARK: - Timeline Data
    
    /// 載入指定日期範圍的時間軸
    func loadTimeline(from: Date, to: Date) async {
        let fromMs = Int(from.timeIntervalSince1970 * 1000)
        let toMs = Int(to.timeIntervalSince1970 * 1000)
        
        // ✅ Fix #3: 相同範圍 + 10秒內不重載
        if lastLoadedRange?.0 == fromMs, lastLoadedRange?.1 == toMs,
           Date().timeIntervalSince(lastLoadAt) < 10 {
            print("TimelineViewModel: Skip reload - same range & cooldown")
            return
        }
        
        lastLoadedRange = (fromMs, toMs)
        lastLoadAt = Date()
        
        isLoadingBlocks = true
        timelineStartMs = fromMs
        timelineEndMs = toMs
        
        // 更新 selectedDate 為時間軸的日期
        selectedDate = from
        
        // ✅ 清除播放狀態（完整清理）
        player.pause()
        detachTimeObserver()
        player.replaceCurrentItem(with: nil)
        currentVideoURL = nil
        playbackAnchorMs = nil
        lastObserverBucket = -1
        lastScrubEndTs = 0  // ✅ reset 單飛鎖
        playbackState = .idle
        
        do {
            blocks = try await nvrClient.fetchTimeline(
                cameraId: cameraId,
                from: timelineStartMs,
                to: timelineEndMs
            )
            print("TimelineViewModel: Loaded \(blocks.count) blocks for \(from)")
            
            // ✅ 嘗試載入 AI 事件 (如果 API 支援)
            do {
                let events = try await nvrClient.fetchEvents(
                    cameraId: cameraId,
                    from: Int64(fromMs) / 1000,
                    to: Int64(toMs) / 1000
                )
                self.events = events
                print("TimelineViewModel: Loaded \(events.count) events")
            } catch {
                print("TimelineViewModel: Failed to load events (optional): \(error)")
                self.events = []
            }
            
            // 如果沒有錄影，顯示提示
            if blocks.isEmpty {
                playbackState = .gap
            }
            
            // 設定初始 timestamp 為時間軸開頭
            if currentTimestamp < timelineStartMs || currentTimestamp > timelineEndMs {
                currentTimestamp = timelineStartMs
            }
            
            // ✅ Auto-jump logic with Grace Period
            let isInBlock = blocks.contains { $0.startTs <= currentTimestamp && $0.endTs >= currentTimestamp }
            
            if !isInBlock, let lastBlock = blocks.last {
                let nowMs = Int(Date().timeIntervalSince1970 * 1000)
                let lastEndMs = lastBlock.endTs
                
                // Grace Period: If "Now" is within 30 seconds of the last recording end, stay Live.
                // This handles cases where recording is active but maybe slightly delayed in API.
                if currentTimestamp >= lastEndMs && currentTimestamp <= lastEndMs + 120_000 {
                    print("TimelineViewModel: Current time is within grace period of last recording. Staying Live.")
                } else {
                    print("TimelineViewModel: Current time \(currentTimestamp) is in gap. Auto-jumping to last block at \(lastEndMs)")
                    
                    // 1. Stop Live Mode
                    stopLiveTimer()
                    isLive = false
                    
                    // 2. Calculate safe target (5s before end)
                    let targetMs = max(lastBlock.startTs, lastEndMs - 5000)
                    currentTimestamp = targetMs
                    print("TimelineViewModel: 🎯 Auto-jump target: \(targetMs) (Now: \(nowMs))")

                    // 3. Trigger Playback
                    // We must cancel existing tasks and start a new fetch
                    mappingTask?.cancel()
                    playbackTask?.cancel()
                    
                    playbackTask = Task {
                        // Small delay to ensure UI updates first
                        try? await Task.sleep(nanoseconds: 100_000_000)
                        await fetchPlaybackMapping(for: targetMs, shouldPlay: true)
                    }
                }
            }
        } catch {
            print("TimelineViewModel: Failed to load timeline: \(error)")
            playbackState = .error("無法載入時間軸: \(error.localizedDescription)")
        }
        
        isLoadingBlocks = false
    }
    
    /// 載入指定日期那一天的時間軸
    func loadTimeline(for date: Date) async {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let endOfDay: Date
        
        if calendar.isDateInToday(date) {
            endOfDay = Date()  // 今天只載到現在
        } else {
            endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!
        }
        
        await loadTimeline(from: startOfDay, to: endOfDay)
    }
    
    /// 載入今天的時間軸
    func loadTodayTimeline() async {
        selectedDate = Date()
        await loadTimeline(for: selectedDate)
    }
    
    // MARK: - Scrubbing
    
    func scrubbing(to timestamp: Int) {
        // ✅ 開始拖動時只停止 Live timer 更新，但不改變 isLive 狀態
        // isLive 狀態會在 scrubEnd 時根據最終位置決定
        stopLiveTimer()
        
        isUserScrubbing = true  // ✅ 標記正在拖
        
        // 限制不能拖到未來 (Buffer 2秒)
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let safeTimestamp = min(timestamp, nowMs + 2000)
        
        currentTimestamp = safeTimestamp
        
        // ✅ FIX: 拖動中不發 API 請求，只更新 UI
        // 真正的 fetch 會在 scrubEnd 時觸發
        // 這樣可以避免快速拖動時打爆 NVR Server
    }
    
    func scrubEnd(at timestamp: Int) {
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let safeTimestamp = min(timestamp, nowMs + 2000)
        
        // ✅ 單飛鎖：同一個 ts 不重複處理
        guard safeTimestamp != lastScrubEndTs else {
            print("TimelineViewModel: Skipping duplicate scrubEnd for ts=\(safeTimestamp)")
            return
        }
        lastScrubEndTs = safeTimestamp
        
        currentTimestamp = safeTimestamp
        isUserScrubbing = false  // ✅ 放開手指
        
        // ✅ Fix #5: 如果拖到非常接近現在 (2秒內)，自動回到 Live
        if safeTimestamp >= nowMs - 2000 {
            print("TimelineViewModel: Near current time, returning to Live")
            returnToLive()
            return
        }
        
        // 確保 isLive = false（進入回放模式）
        if isLive {
            isLive = false
            stopLiveTimer()
        }
        
        // ✅ 取消之前的 task，確保只有最新一筆生效
        mappingTask?.cancel()
        playbackTask?.cancel()
        
        playbackTask = Task {
            await debouncer.debounce { [weak self] in
                await self?.fetchPlaybackMapping(for: safeTimestamp, shouldPlay: true)
            }
        }
    }
    
    func jumpToBlock(_ block: TimelineBlock) {
        isUserScrubbing = false
        currentTimestamp = block.startTs
        
        mappingTask?.cancel()
        playbackTask?.cancel()
        
        playbackTask = Task {
            await fetchPlaybackMapping(for: block.startTs, shouldPlay: true)
        }
    }
    
    // MARK: - Playback Logic
    
    private func fetchPlaybackMapping(for timestamp: Int, shouldPlay: Bool) async {
        if Task.isCancelled { return }
        
        if shouldPlay {
            playbackState = .loading
        }
        
        do {
            let mapping = try await nvrClient.fetchPlayback(cameraId: cameraId, ts: timestamp)
            
            if Task.isCancelled { return }
            
            switch mapping.type {
            case .recording:
                guard let urlString = mapping.hasRecording ? mapping.url : nil else {
                    playbackState = .gap
                    pausePlayer()
                    return
                }
                
                // ✅ 計算 anchor：影片的 0 秒對應時間軸哪個時間點
                let anchorMs = timestamp - Int(mapping.offsetSeconds * 1000)
                
                await handleRecordingPlayback(
                    urlString: urlString,
                    offsetSeconds: mapping.offsetSeconds,
                    anchorMs: anchorMs,
                    shouldPlay: shouldPlay
                )
                
            case .gap:
                playbackState = .gap
                if shouldPlay {
                    pausePlayer()
                }
            }
            
        } catch {
            if Task.isCancelled { return }
            print("TimelineViewModel: Playback fetch error: \(error)")
            playbackState = .error("無法取得播放資訊")
        }
    }
    
    private func handleRecordingPlayback(
        urlString: String,
        offsetSeconds: Double,
        anchorMs: Int,
        shouldPlay: Bool
    ) async {
        // scrubbing 階段不下載
        guard shouldPlay else {
            playbackState = .idle
            return
        }
        
        if Task.isCancelled { return }
        
        // ✅ 設定 anchor（用於 time observer 計算 currentTimestamp）
        self.playbackAnchorMs = anchorMs
        
        let fullURL = await nvrClient.buildFullURL(relativePath: urlString)
        let fullURLString = fullURL.absoluteString
        
        print("TimelineViewModel: Playing URL: \(fullURLString), offset: \(offsetSeconds)s, anchor: \(anchorMs)")
        
        // Same video → seek only
        if currentVideoURL == fullURLString {
            let seekTime = CMTime(seconds: offsetSeconds, preferredTimescale: 600)
            await player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
            playbackState = .playing(url: fullURLString)
            return
        }
        
        // Different video → download first
        let videoId = urlString.components(separatedBy: "id=").last ?? "unknown"
        let fileName = "nvr_timeline_\(videoId).mp4"
        let tempDir = FileManager.default.temporaryDirectory
        let localFile = tempDir.appendingPathComponent(fileName)
        
        if FileManager.default.fileExists(atPath: localFile.path) {
            print("TimelineViewModel: Using cached file: \(localFile.lastPathComponent)")
            await playLocalFile(url: localFile, offset: offsetSeconds)
            currentVideoURL = fullURLString
            return
        }
        
        // Single-flight download
        let existingTask = downloadTasks[videoId]
        let downloadTask: Task<URL, Error>
        
        if let existing = existingTask {
            print("TimelineViewModel: Reusing existing download for \(videoId)")
            downloadTask = existing
        } else {
            playbackState = .downloading(progress: "下載中...")
            
            downloadTask = Task<URL, Error> {
                print("TimelineViewModel: Starting download for \(videoId)...")
                let (data, _) = try await URLSession.shared.data(from: fullURL)
                try data.write(to: localFile)
                print("TimelineViewModel: Downloaded \(data.count / 1024)KB to \(fileName)")
                return localFile
            }
            downloadTasks[videoId] = downloadTask
        }
        
        do {
            let fileURL = try await downloadTask.value
            downloadTasks[videoId] = nil
            
            // ✅ 不再檢查 Task.isCancelled
            // 下載完成後就播放，不管 parent task 有沒有被取消
            // 這樣可以避免下載完成但不播放的問題
            
            await playLocalFile(url: fileURL, offset: offsetSeconds)
            currentVideoURL = fullURLString
        } catch {
            downloadTasks[videoId] = nil
            // 只有真正的錯誤才 log，取消不算錯誤
            if !(error is CancellationError) {
                print("TimelineViewModel: Download failed: \(error)")
                playbackState = .error("下載失敗: \(error.localizedDescription)")
            }
        }
    }
    
    private func playLocalFile(url: URL, offset: Double) async {
        // ✅ Cooldown 保護：防止過於頻繁的 AVPlayerItem 切換
        // 這會觸發 AVFoundation system-level media pipeline reset
        let timeSinceLastSwitch = Date().timeIntervalSince(lastPlaybackSwitchTime)
        if timeSinceLastSwitch < 0.3 {
            print("TimelineViewModel: Skipping playback - cooldown \(Int(timeSinceLastSwitch * 1000))ms")
            // ✅ 重要：跳過時要設成 idle，否則 UI 會卡在 loading
            playbackState = .idle
            return
        }
        lastPlaybackSwitchTime = Date()
        
        // ✅ 先移除舊的 observer
        detachTimeObserver()
        
        let asset = AVAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        
        player.replaceCurrentItem(with: item)
        
        await waitForReady()
        
        if offset > 0 {
            let seekTime = CMTime(seconds: offset, preferredTimescale: 600)
            await player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        
        // ✅ 掛上新的 time observer
        attachTimeObserver()
        
        player.play()
        playbackState = .playing(url: url.absoluteString)
        print("TimelineViewModel: ▶️ Playing \(url.lastPathComponent) at offset \(offset)s")
    }
    
    // MARK: - Time Observer (player → timeline)
    
    private func attachTimeObserver() {
        guard timeObserverToken == nil else { return }
        
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            
            // ✅ 使用者正在拖時，不要搶走 timestamp
            guard !self.isUserScrubbing else { return }
            
            guard let anchorMs = self.playbackAnchorMs else { return }
            
            let newTimestamp = anchorMs + Int(time.seconds * 1000)
            
            // ✅ 去抖：200ms bucket，同一個 bucket 只更新一次
            // 避免 SwiftUI "multiple times per frame" 警告
            let bucket = newTimestamp / 200
            guard bucket != self.lastObserverBucket else { return }
            self.lastObserverBucket = bucket
            
            // 更新 currentTimestamp（讓指針動）
            self.currentTimestamp = newTimestamp
        }
        print("TimelineViewModel: Attached time observer")
    }
    
    private func detachTimeObserver() {
        if let token = timeObserverToken {
            player.removeTimeObserver(token)
            print("TimelineViewModel: Detached time observer")
        }
        timeObserverToken = nil
    }
    
    // MARK: - Wait for Ready
    
    private func waitForReady() async {
        guard let item = player.currentItem else { return }
        
        for i in 0..<150 {
            if item.status == .readyToPlay {
                print("TimelineViewModel: Player ready after \(i * 100)ms")
                return
            } else if item.status == .failed {
                print("TimelineViewModel: Player failed: \(String(describing: item.error))")
                playbackState = .error("影片載入失敗")
                return
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        
        print("TimelineViewModel: Player still loading after 15s, continuing anyway...")
    }
    
    private func pausePlayer() {
        player.pause()
    }
    
    // MARK: - Cleanup
    
    func cleanup() {
        mappingTask?.cancel()
        playbackTask?.cancel()
        downloadTasks.values.forEach { $0.cancel() }
        downloadTasks.removeAll()
        
        // ✅ 移除 time observer
        detachTimeObserver()
        
        player.pause()
        player.replaceCurrentItem(with: nil)  // ✅ 清除影片但不重建 player
        currentVideoURL = nil
        playbackAnchorMs = nil
        playbackState = .idle
    }
}
