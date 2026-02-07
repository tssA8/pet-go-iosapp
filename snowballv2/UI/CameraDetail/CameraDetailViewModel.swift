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
            switch camera.source {
            case .homeKit:
                await startHomeKitStream()
            case .scrypted:
                await startScryptedStream()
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
    
    func toggleRecording() {
        Task { @MainActor in
            if isRecording {
                // Stop Recording
                do {
                    let tempURL = try await videoRecorderService.stopRecording()
                    try await photoLibraryService.saveVideo(at: tempURL)
                    
                    self.error = "Saved to Photos"
                    self.isRecording = false
                    
                    // Cleanup temp file
                    try? FileManager.default.removeItem(at: tempURL)
                } catch {
                    self.error = "Recording failed: \(error.localizedDescription)"
                    self.isRecording = false
                }
            } else {
                // Start Recording
                guard let player = player else {
                    self.error = "No video stream available to record."
                    return
                }
                
                // Only allow recording for Scrypted (AVPlayer)
                guard camera.source == .scrypted else {
                    self.error = "Recording is only supported for Scrypted cameras."
                    return
                }
                
                do {
                    try videoRecorderService.startRecording(player: player)
                    self.isRecording = true
                    self.error = nil // Clear previous errors
                } catch {
                    self.error = "Failed to start recording: \(error.localizedDescription)"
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
