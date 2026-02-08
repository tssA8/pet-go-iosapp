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
    @Published var playbackState: TimelinePlaybackState = .idle
    @Published var currentTimestamp: Int = 0  // milliseconds (由 time observer 更新)
    @Published var isLoadingBlocks = false
    @Published var player: AVPlayer?
    @Published var currentVideoURL: String?
    @Published var isUserScrubbing = false  // ✅ 防止 observer 搶走 scrubbing 時的 timestamp
    @Published var selectedDate: Date = Date()  // ✅ 日期選擇器同步
    
    // MARK: - Configuration
    
    let cameraId: String
    private let nvrClient: NVRClient
    private let throttler = RequestThrottler(minInterval: 0.2)
    private let debouncer = RequestDebouncer(delay: 0.3)
    
    // MARK: - Task Management
    
    private var mappingTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?
    
    // MARK: - Download Deduplication
    
    private var downloadTasks: [String: Task<URL, Error>] = [:]
    
    // MARK: - Time Observer (player → timeline 回饋)
    
    private var timeObserverToken: Any?
    private var playbackAnchorMs: Int?  // 這支影片的 0 秒對應時間軸哪個 timestamp
    
    // MARK: - Timeline Range
    
    var timelineStartMs: Int = 0
    var timelineEndMs: Int = 0
    
    // MARK: - Init
    
    init(cameraId: String, nvrClient: NVRClient) {
        self.cameraId = cameraId
        self.nvrClient = nvrClient
    }
    
    // MARK: - Timeline Data
    
    /// 載入指定日期範圍的時間軸
    func loadTimeline(from: Date, to: Date) async {
        isLoadingBlocks = true
        timelineStartMs = Int(from.timeIntervalSince1970 * 1000)
        timelineEndMs = Int(to.timeIntervalSince1970 * 1000)
        
        // 更新 selectedDate 為時間軸的日期
        selectedDate = from
        
        // 清除之前的播放狀態
        player?.pause()
        player = nil
        playbackState = .idle
        
        do {
            blocks = try await nvrClient.fetchTimeline(
                cameraId: cameraId,
                from: timelineStartMs,
                to: timelineEndMs
            )
            print("TimelineViewModel: Loaded \(blocks.count) blocks for \(from)")
            
            // 如果沒有錄影，顯示提示
            if blocks.isEmpty {
                playbackState = .gap
            }
            
            // 設定初始 timestamp 為時間軸開頭
            if currentTimestamp < timelineStartMs || currentTimestamp > timelineEndMs {
                currentTimestamp = timelineStartMs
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
        isUserScrubbing = true  // ✅ 標記正在拖
        currentTimestamp = timestamp
        
        mappingTask?.cancel()
        mappingTask = Task {
            guard await throttler.shouldRequest() else { return }
            await fetchPlaybackMapping(for: timestamp, shouldPlay: false)
        }
    }
    
    func scrubEnd(at timestamp: Int) {
        currentTimestamp = timestamp
        isUserScrubbing = false  // ✅ 放開手指
        
        mappingTask?.cancel()
        playbackTask?.cancel()
        
        playbackTask = Task {
            await debouncer.debounce { [weak self] in
                await self?.fetchPlaybackMapping(for: timestamp, shouldPlay: true)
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
        if currentVideoURL == fullURLString, let existingPlayer = player {
            let seekTime = CMTime(seconds: offsetSeconds, preferredTimescale: 600)
            await existingPlayer.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
            existingPlayer.play()
            playbackState = .playing(url: fullURLString)
            
        } else {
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
                
                if Task.isCancelled { return }
                
                await playLocalFile(url: fileURL, offset: offsetSeconds)
                currentVideoURL = fullURLString
            } catch {
                downloadTasks[videoId] = nil
                if Task.isCancelled { return }
                print("TimelineViewModel: Download failed: \(error)")
                playbackState = .error("下載失敗: \(error.localizedDescription)")
            }
        }
    }
    
    private func playLocalFile(url: URL, offset: Double) async {
        // ✅ 先移除舊的 observer
        detachTimeObserver()
        
        let asset = AVAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        
        if let existingPlayer = player {
            existingPlayer.replaceCurrentItem(with: item)
        } else {
            player = AVPlayer(playerItem: item)
        }
        
        await waitForReady()
        
        if offset > 0 {
            let seekTime = CMTime(seconds: offset, preferredTimescale: 600)
            await player?.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        
        // ✅ 掛上新的 time observer
        attachTimeObserver()
        
        player?.play()
        playbackState = .playing(url: url.absoluteString)
    }
    
    // MARK: - Time Observer (player → timeline)
    
    private func attachTimeObserver() {
        guard timeObserverToken == nil, let player = player else { return }
        
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self = self else { return }
                
                // ✅ 使用者正在拖時，不要搶走 timestamp
                guard !self.isUserScrubbing else { return }
                
                guard let anchorMs = self.playbackAnchorMs else { return }
                
                let currentMs = Int(time.seconds * 1000)
                let newTimestamp = anchorMs + currentMs
                
                // 更新 currentTimestamp（讓指針動）
                self.currentTimestamp = newTimestamp
            }
        }
        print("TimelineViewModel: Attached time observer")
    }
    
    private func detachTimeObserver() {
        if let token = timeObserverToken, let player = player {
            player.removeTimeObserver(token)
            print("TimelineViewModel: Detached time observer")
        }
        timeObserverToken = nil
    }
    
    // MARK: - Wait for Ready
    
    private func waitForReady() async {
        guard let player = player, let item = player.currentItem else { return }
        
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
        player?.pause()
    }
    
    // MARK: - Cleanup
    
    func cleanup() {
        mappingTask?.cancel()
        playbackTask?.cancel()
        downloadTasks.values.forEach { $0.cancel() }
        downloadTasks.removeAll()
        
        // ✅ 移除 time observer
        detachTimeObserver()
        
        player?.pause()
        player = nil
        currentVideoURL = nil
        playbackAnchorMs = nil
        playbackState = .idle
    }
}
