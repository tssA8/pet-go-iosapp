//
//  PlaybackPlayerView.swift
//  snowballv2
//
//  錄影播放器 (Download-then-Play)
//

import SwiftUI
import AVKit

struct PlaybackPlayerView: View {
    let recording: Recording
    let nvrClient: NVRClient
    
    @Environment(\.dismiss) private var dismiss
    
    // MARK: - State
    @StateObject private var downloader = VideoDownloader()
    
    @State private var player: AVPlayer?
    @State private var error: String?
    @State private var useICloud = false
    @State private var localVideoURL: URL?
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if let error = error {
                    errorView(error)
                } else if let player = player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea()
                } else if downloader.isDownloading {
                    downloadingView
                } else {
                    loadingView
                }
            }
            .navigationTitle(recording.formattedStartTime)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") {
                        cleanup()
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
                
                ToolbarItem(placement: .primaryAction) {
                    menuContent
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .task {
            await startProcess()
        }
        .onDisappear {
            cleanup()
        }
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
            Text("準備中...")
                .foregroundColor(.white)
        }
    }
    
    private var downloadingView: some View {
        VStack(spacing: 20) {
            ProgressView(value: downloader.progress, total: 1.0)
                .progressViewStyle(LinearProgressViewStyle(tint: .white))
                .frame(width: 200)
            
            Text("下載中... \(Int(downloader.progress * 100))%")
                .font(.headline)
                .foregroundColor(.white)
            
            Text(recording.formattedSize)
                .font(.caption)
                .foregroundColor(.gray)
                
            Button("取消") {
                downloader.cancel()
                dismiss()
            }
            .padding(.top)
        }
    }
    
    private func errorView(_ msg: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundColor(.orange)
            Text(msg)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            HStack(spacing: 16) {
                Button("重試") {
                    Task { await startProcess() }
                }
                .buttonStyle(.bordered)
                
                if ICloudRecordingHelper.isICloudAvailable {
                    Button("從 iCloud 播放") {
                        useICloud = true
                        Task { await startProcess() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
    
    private var menuContent: some View {
        Menu {
            if ICloudRecordingHelper.isICloudAvailable {
                Button(action: {
                    useICloud.toggle()
                    Task { await startProcess() }
                }) {
                    Label(
                        useICloud ? "從 NVR 下載" : "從 iCloud 播放",
                        systemImage: useICloud ? "server.rack" : "icloud"
                    )
                }
            }
            
            Button(action: {
                // TODO: Share functionality
            }) {
                Label("分享", systemImage: "square.and.arrow.up")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundColor(.white)
        }
    }
    
    // MARK: - Logic
    
    private func cleanup() {
        downloader.cancel()
        player?.pause()
        player = nil
        
        // Optional: Delete temp file?
        // Since it's in temp dir, OS cleans it up eventually.
    }
    
    private func startProcess() async {
        error = nil
        player?.pause()
        player = nil
        
        if useICloud {
            await processICloud()
        } else {
            await processNVRDownload()
        }
    }
    
    private func processICloud() async {
        guard let iCloudURL = ICloudRecordingHelper.localURL(for: recording.path) else {
            self.error = "iCloud 不可用"
            return
        }
        
        // ... (Reuse iCloud logic or simplify)
        // For simplicity, reusing existing logic structure
        let status = ICloudRecordingHelper.downloadStatus(for: iCloudURL)
        switch status {
        case .downloaded, .notInCloud:
            playLocalFile(url: iCloudURL)
        case .notDownloaded:
            do {
                try ICloudRecordingHelper.startDownloading(url: iCloudURL)
                self.error = "iCloud 下載請求已送出，請稍候..."
                // Note: iCloud download progress is hard to track perfectly here without polling
            } catch {
                self.error = "無法從 iCloud 下載: \(error.localizedDescription)"
            }
        case .downloading:
            self.error = "iCloud 同步中..."
        case .unknown:
            self.error = "iCloud 狀態未知"
        }
    }
    
    private func processNVRDownload() async {
        let remoteURL = await nvrClient.recordingURL(id: recording.id)
        print("PlaybackPlayerView: Downloading from \(remoteURL)")
        
        do {
            let fileName = "recording_\(recording.id).mp4"
            let localURL = try await downloader.download(url: remoteURL, fileName: fileName)
            print("PlaybackPlayerView: Download complete to \(localURL)")
            self.localVideoURL = localURL
            playLocalFile(url: localURL)
        } catch {
            print("PlaybackPlayerView: Download error: \(error)")
            self.error = "下載失敗：\(error.localizedDescription)"
        }
    }
    
    private func playLocalFile(url: URL) {
        // Check if file exists and get size (Keep existing check)
        do {
            let resources = try url.resourceValues(forKeys: [.fileSizeKey])
            if let fileSize = resources.fileSize {
                print("PlaybackPlayerView: Local file size: \(fileSize) bytes")
                if fileSize < 1000 {
                    self.error = "下載的檔案無效 (太小)"
                    return
                }
            }
        } catch {
            print("PlaybackPlayerView: Error reading file attributes: \(error)")
        }
        
        print("PlaybackPlayerView: Start playing local file: \(url)")
        let asset = AVAsset(url: url)
        
        // Inspect tracks for debug info
        Task {
            var fileInfo = ""
            do {
                let tracks = try await asset.load(.tracks)
                if let videoTrack = tracks.first(where: { $0.mediaType == .video }) {
                    let formats = try await videoTrack.load(.formatDescriptions)
                    if let format = formats.first {
                        let subType = CMFormatDescriptionGetMediaSubType(format)
                        let codec = fourCCToString(subType)
                        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
                        fileInfo = "Codec: \(codec)\nResolution: \(dimensions.width)x\(dimensions.height)"
                        print("PlaybackPlayerView: Video Info -> \(fileInfo)")
                    }
                } else {
                    fileInfo = "No Video Track"
                    print("PlaybackPlayerView: ⚠️ No video track found!")
                }
            } catch {
                fileInfo = "Track Load Error: \(error.localizedDescription)"
                print("PlaybackPlayerView: Failed to load tracks: \(error)")
            }
            
            // Timeout Check (5 seconds)
            try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
            
            await MainActor.run {
                if let player = self.player, player.status == .unknown && self.error == nil {
                    print("PlaybackPlayerView: Playback timeout!")
                    self.error = "無法播放影片\n(格式不支援或檔案損壞)\n\n檔案資訊：\n\(fileInfo)"
                }
            }
        }
        
        let playerItem = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: playerItem)
        self.player = newPlayer
        newPlayer.play()
        
        // Monitor status
        Task {
            print("PlaybackPlayerView: Waiting for local player ready...")
            for await status in playerItem.publisher(for: \.status).values {
                print("PlaybackPlayerView: Local player status -> \(status.rawValue)")
                if status == .readyToPlay {
                    print("PlaybackPlayerView: Local player Ready!") 
                } else if status == .failed {
                    print("PlaybackPlayerView: Local player FAILED: \(String(describing: playerItem.error))")
                    self.error = "播放失敗：\(playerItem.error?.localizedDescription ?? "未知錯誤")"
                }
            }
        }
    }
    
    // Helper to convert FourCC to String
    private func fourCCToString(_ code: FourCharCode) -> String {
        let n = Int(code)
        var s = ""
        s.append(Character(UnicodeScalar((n >> 24) & 255)!))
        s.append(Character(UnicodeScalar((n >> 16) & 255)!))
        s.append(Character(UnicodeScalar((n >> 8) & 255)!))
        s.append(Character(UnicodeScalar(n & 255)!))
        return s.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - VideoDownloader Class
// (Assuming VideoDownloader is defined in separate file or here.
// Since separate file handles it, no need to redefine)

// MARK: - Preview

#if DEBUG
struct PlaybackPlayerView_Previews: PreviewProvider {
    static var previews: some View {
        PlaybackPlayerView(
            recording: Recording(
                id: 1,
                cameraId: "cam1",
                startTs: Int(Date().timeIntervalSince1970) - 60,
                endTs: Int(Date().timeIntervalSince1970),
                path: "recordings/cam1/test.mp4",
                size: 5_242_880
            ),
            nvrClient: NVRClient()
        )
    }
}
#endif
