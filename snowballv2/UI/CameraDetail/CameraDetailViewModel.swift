//
//  CameraDetailViewModel.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import SwiftUI
import CoreGraphics
import HomeKit
import AVFoundation

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

@MainActor
final class CameraDetailViewModel: NSObject, ObservableObject {
    let camera: CameraEntity
    @Published var analysisResult: [DetectionResult] = []
    @Published var isAnalyzing = false
    @Published var snapshotImage: UIImage?
    @Published var isLoadingSnapshot = false
    @Published var error: String?
    @Published var cameraProfile: HMCameraProfile?
    @Published var cameraStream: HMCameraStream?
    @Published var scryptedStreamURL: URL?
    @Published var player: AVPlayer? // To hold the AVPlayer from ScryptedStreamView
    @Published var isRecording = false
    @Published var isBuffering = false // Loading state for RTSP stream
    private var recordingStartTime: Date?
    
    private let analyzeSnapshotUseCase: AnalyzeSnapshotUseCase
    private let cameraRepository: CameraRepositoryProtocol
    private let videoRecorderService: VideoRecorderServiceProtocol
    private let photoLibraryService: PhotoLibraryServiceProtocol
    
    init(camera: CameraEntity, 
         analyzeSnapshotUseCase: AnalyzeSnapshotUseCase, 
         cameraRepository: CameraRepositoryProtocol,
         videoRecorderService: VideoRecorderServiceProtocol,
         photoLibraryService: PhotoLibraryServiceProtocol) {
        self.camera = camera
        self.analyzeSnapshotUseCase = analyzeSnapshotUseCase
        self.cameraRepository = cameraRepository
        self.videoRecorderService = videoRecorderService
        self.photoLibraryService = photoLibraryService
    }
    
    func onAppear() {
        Task {
            // Prioritize Scrypted Stream if available (Hybrid Mode)
            if let _ = camera.scryptedId {
                print("CameraDetailViewModel: Camera has Scrypted ID, seeking Scrypted stream...")
                await startScryptedStream()
            } else {
                switch camera.source {
                case .homeKit:
                    await startHomeKitStream()
                case .scrypted:
                    await startScryptedStream()
                case .rtsp(let url):
                    await startRTSPStream(url: url)
                }
            }
        }
    }
    
    private func startHomeKitStream() async {
        print("CameraDetailViewModel: Fetching profile for camera \(camera.name) (ID: \(camera.id))")
        
        self.cameraProfile = await cameraRepository.getCameraProfile(id: camera.id)
        
        guard let profile = self.cameraProfile else {
            print("CameraDetailViewModel: ❌ Camera profile not found!")
            self.error = "相機 Profile 找不到。請確認：\n1. 相機在「家庭」App 可正常使用\n2. 相機已開機並連上網路"
            return
        }
        
        print("CameraDetailViewModel: ✅ Got camera profile")
        
        guard let streamControl = profile.streamControl else {
            print("CameraDetailViewModel: ❌ Stream control not available!")
            self.error = "此相機不支援串流控制。\n請確認相機支援 HomeKit Secure Video。"
            return
        }
        
        print("CameraDetailViewModel: ✅ Stream control available, starting stream...")
        streamControl.delegate = self
        streamControl.startStream()
    }
    
    private func startScryptedStream() async {
        // ✅ Manual Fallback for Brio/Snowball (Low Latency Mode)
        if camera.scryptedId == nil {
            if camera.name.lowercased().contains("brio") || camera.name.contains("雪球") {
                print("CameraDetailViewModel: 🚀 Activating Low Latency Mode for \(camera.name)")
                // Use local MediaMTX RTSP stream
                let rtspURL = URL(string: "http://127.0.0.1:8888/brio/index.m3u8")! // Use HLS for now as AVPlayer handles it better
                self.scryptedStreamURL = rtspURL
                self.isBuffering = true
                return
            }
        }

        guard let scryptedId = camera.scryptedId else {
            self.error = "Scrypted ID not found."
            return
        }
        
        do {
            print("CameraDetailViewModel: Getting Scrypted stream URL for \(scryptedId)")
            let url = try await cameraRepository.getScryptedStreamURL(scryptedId: scryptedId)
            self.scryptedStreamURL = url
            print("CameraDetailViewModel: Scrypted stream URL: \(url)")
        } catch {
            print("CameraDetailViewModel: Failed to get Scrypted stream: \(error)")
            self.error = error.localizedDescription
        }
    }
    
    private func startRTSPStream(url: String) async {
        print("CameraDetailViewModel: Starting RTSP stream for \(camera.name)")
        print("CameraDetailViewModel: RTSP URL: \(url)")
        
        guard let rtspURL = URL(string: url) else {
            self.error = "無效的 RTSP URL: \(url)"
            return
        }
        
        // For RTSP, we use the same scryptedStreamURL property to display in ScryptedStreamView
        // AVPlayer with ffmpeg-kit or VLCKit would be needed for actual RTSP playback
        // For now, set the URL and let the view handle it
        self.scryptedStreamURL = rtspURL
        self.isBuffering = true // Show loading indicator immediately
        print("CameraDetailViewModel: ✅ RTSP stream URL set")
    }
    
    func onDisappear() {
        // Stop recording if active
        if isRecording {
            let recorder = videoRecorderService
            Task {
                try? await recorder.stopRecording()
            }
            isRecording = false
        }
        
        // Stop HomeKit stream if active
        cameraProfile?.streamControl?.stopStream()
        cameraStream = nil
        // Scrypted uses AVPlayer which handles its own lifecycle via ScryptedStreamView
        scryptedStreamURL = nil
        player = nil
    }
    
    func onAnalyzeTapped() {
        guard !isAnalyzing else { return }

        Task { @MainActor in
            isAnalyzing = true
            isLoadingSnapshot = true
            error = nil

            do {
                let data: Data?
                
                switch camera.source {
                case .homeKit:
                    // 1) Stop live stream to avoid conflict (HMErrorDomain Code=54)
                    if let sc = cameraProfile?.streamControl {
                        sc.stopStream()
                    }
                    cameraStream = nil
                    
                    // Small delay for teardown
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    
                    // 2) Take snapshot
                    data = try await cameraRepository.takeSnapshot(id: camera.id)
                    
                case .scrypted:
                    // Take Scrypted snapshot (stream doesn't need to stop)
                    guard let scryptedId = camera.scryptedId else {
                        self.error = "Scrypted ID not found."
                        self.isLoadingSnapshot = false
                        self.isAnalyzing = false
                        return
                    }
                    data = try await cameraRepository.takeScryptedSnapshot(scryptedId: scryptedId)
                    
                case .rtsp:
                    // RTSP/HLS cameras don't support snapshot yet
                    self.error = "此攝影機不支援快照功能"
                    self.isLoadingSnapshot = false
                    self.isAnalyzing = false
                    return
                }
                
                guard let snapshotData = data, let image = UIImage(data: snapshotData) else {
                    self.error = "Failed to capture snapshot from camera."
                    self.isLoadingSnapshot = false
                    self.isAnalyzing = false
                    // Resume HomeKit stream if applicable
                    if camera.source == .homeKit {
                        self.cameraProfile?.streamControl?.startStream()
                    }
                    return
                }

                self.snapshotImage = image
                self.isLoadingSnapshot = false

                // 3) Analyze
                guard let cgImage = toCGImage(image) else {
                    self.error = "Unable to extract CGImage from captured snapshot."
                    self.isAnalyzing = false
                    if camera.source == .homeKit {
                        self.cameraProfile?.streamControl?.startStream()
                    }
                    return
                }

                let result = try await analyzeSnapshotUseCase.execute(image: cgImage)
                self.analysisResult = result

                // 4) Resume live (HomeKit only)
                if camera.source == .homeKit {
                    self.cameraProfile?.streamControl?.startStream()
                }
                self.isAnalyzing = false

            } catch {
                self.error = error.localizedDescription
                self.isLoadingSnapshot = false
                self.isAnalyzing = false
                // Resume live even on failure (HomeKit only)
                if camera.source == .homeKit {
                    self.cameraProfile?.streamControl?.startStream()
                }
            }
        }
    }
    
    // Background player for recording (Hybrid mode)
    private var recordingPlayer: AVPlayer?
    private var recordingPlayerItemObserver: NSKeyValueObservation?

    func toggleRecording() {
        Task { @MainActor in
            if isRecording {
                // Stop Recording
                print("CameraDetailViewModel: Stopping recording...")
                
                // Check minimum duration (2 seconds)
                if let startTime = recordingStartTime {
                    let duration = Date().timeIntervalSince(startTime)
                    if duration < 2.0 {
                        print("CameraDetailViewModel: Too short! Waiting for minimum duration...")
                        try? await Task.sleep(nanoseconds: UInt64((2.0 - duration) * 1_000_000_000))
                    }
                }
                
                do {
                    let tempURL = try await videoRecorderService.stopRecording()
                    print("CameraDetailViewModel: Recording stopped. Saving to photos...")
                    try await photoLibraryService.saveVideo(at: tempURL)
                    
                    self.error = "影片已儲存至相簿"
                    self.isRecording = false
                    
                    // Cleanup temp file
                    try? FileManager.default.removeItem(at: tempURL)
                    
                    // Cleanup background player
                    self.recordingPlayer?.pause()
                    self.recordingPlayer = nil
                    
                } catch {
                    print("CameraDetailViewModel: Recording failed: \(error)")
                    self.error = "錄影失敗: \(error.localizedDescription)"
                    self.isRecording = false
                    self.recordingPlayer = nil
                }
            } else {
                // Start Recording
                // Guard against multiple rapid presses
                guard !isRecording else { return }
                
                print("CameraDetailViewModel: Starting recording process...")
                
                // 1. Determine Scrypted ID
                var targetScryptedId = camera.scryptedId
                
                if targetScryptedId == nil {
                    // Start Hardcoded Match for Debugging
                    if camera.name.contains("雪球") {
                        print("CameraDetailViewModel: Auto-matching '雪球' camera to Scrypted ID 41")
                        targetScryptedId = "41"
                    } else {
                        print("CameraDetailViewModel: No Scrypted ID and name does not match hardcoded rules.")
                        // Fallback to discovery (which might fail)
                        // ... existing discovery logic if needed, but for now we rely on hardcode for this camera
                    }
                }
                
                /* 
                // Previous discovery logic (Disabled due to API 404)
                if targetScryptedId == nil { ... }
                */
                
                guard let scryptedId = targetScryptedId else {
                    self.error = "無法錄影：找不到對應的 Scrypted 相機 (ID: 41)"
                    return
                }
                
                // 2. Get Stream URL
                do {
                    let streamURL = try await cameraRepository.getScryptedStreamURL(scryptedId: scryptedId)
                    print("CameraDetailViewModel: Got recording stream URL: \(streamURL)")
                    
                    // 3. Create Background Player
                    let playerItem = AVPlayerItem(url: streamURL)
                    let newPlayer = AVPlayer(playerItem: playerItem)
                    newPlayer.isMuted = true
                    
                    // Start playing first
                    newPlayer.play()
                    self.recordingPlayer = newPlayer
                    
                    // 4. Wait for player to be ready (up to 3 seconds)
                    print("CameraDetailViewModel: Waiting for stream to load...")
                    for _ in 0..<30 {
                        try await Task.sleep(nanoseconds: 100_000_000) // 0.1s
                        if playerItem.status == .readyToPlay {
                            print("CameraDetailViewModel: Stream ready!")
                            break
                        }
                        if playerItem.status == .failed {
                            throw playerItem.error ?? NSError(domain: "Playback", code: -1)
                        }
                    }
                    
                    guard playerItem.status == .readyToPlay else {
                        throw NSError(domain: "Playback", code: -2, userInfo: [NSLocalizedDescriptionKey: "串流載入超時"])
                    }
                    
                    // 5. Now start recording
                    try videoRecorderService.startRecording(player: newPlayer)
                    
                    self.isRecording = true
                    self.recordingStartTime = Date()
                    self.error = nil
                    print("CameraDetailViewModel: Recording started!")
                    
                } catch {
                    print("CameraDetailViewModel: Start recording error: \(error)")
                    self.error = "無法開始錄影: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func toCGImage(_ image: UIImage) -> CGImage? {
        if let cg = image.cgImage { return cg }
        if let ci = image.ciImage {
            let context = CIContext()
            return context.createCGImage(ci, from: ci.extent)
        }
        return nil
    }
}

extension CameraDetailViewModel: HMCameraStreamControlDelegate {
    nonisolated func cameraStreamControlDidStartStream(_ cameraStreamControl: HMCameraStreamControl) {
        print("CameraDetailViewModel: 🎉 Stream started successfully!")
        print("CameraDetailViewModel: cameraStream = \(String(describing: cameraStreamControl.cameraStream))")
        
        if let stream = cameraStreamControl.cameraStream {
            Task { @MainActor in
                print("CameraDetailViewModel: Setting cameraStream to UI")
                self.cameraStream = stream
                self.error = nil // Clear any previous error
            }
        } else {
            print("CameraDetailViewModel: ⚠️ Stream started but cameraStream is nil!")
        }
    }
    
    nonisolated func cameraStreamControl(_ cameraStreamControl: HMCameraStreamControl, didStopStreamWithError error: Error?) {
        print("CameraDetailViewModel: ❌ Stream stopped!")
        print("CameraDetailViewModel: Error: \(String(describing: error))")
        
        if let nsError = error as NSError? {
            print("CameraDetailViewModel: domain=\(nsError.domain) code=\(nsError.code)")
            print("CameraDetailViewModel: userInfo=\(nsError.userInfo)")
        }

        Task { @MainActor in
            self.cameraStream = nil
            if let error = error {
                self.error = "串流錯誤: \(error.localizedDescription)"
            }
        }
    }
}
