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

@MainActor
final class CameraDetailViewModel: NSObject, ObservableObject {
    let camera: CameraEntity
    @Published var analysisResult: [DetectionResult] = []
    @Published var isAnalyzing = false
    @Published var error: String?
    @Published var cameraProfile: HMCameraProfile?
    
    private let analyzeSnapshotUseCase: AnalyzeSnapshotUseCase
    private let cameraRepository: CameraRepositoryProtocol
    
    init(camera: CameraEntity, analyzeSnapshotUseCase: AnalyzeSnapshotUseCase, cameraRepository: CameraRepositoryProtocol) {
        self.camera = camera
        self.analyzeSnapshotUseCase = analyzeSnapshotUseCase
        self.cameraRepository = cameraRepository
    }
    
    func onAppear() {
        Task {
            print("CameraDetailViewModel: Fetching profile for camera \(camera.name) (\(camera.id))")
            self.cameraProfile = await cameraRepository.getCameraProfile(id: camera.id)
            
            if let profile = self.cameraProfile {
                print("CameraDetailViewModel: Found profile. Has streamControl? \(profile.streamControl != nil)")
                if let streamControl = profile.streamControl {
                    streamControl.delegate = self
                    print("CameraDetailViewModel: Starting stream...")
                    streamControl.startStream()
                } else {
                    print("CameraDetailViewModel: Error - Stream control is nil.")
                    self.error = "Camera does not support streaming."
                }
            } else {
                print("CameraDetailViewModel: Profile not found for ID \(camera.id).")
                self.error = "Camera profile not found."
            }
        }
    }
    
    func onDisappear() {
        self.cameraProfile?.streamControl?.stopStream()
    }
    
    func onAnalyzeTapped() {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        
        Task {
            // In a real scenario, you would capture a snapshot from the camera stream
            // For now, we'll use a dummy image for analysis
            guard let image = createDummyImage() else {
                await MainActor.run {
                    self.error = "Failed to create dummy image for analysis."
                    self.isAnalyzing = false
                }
                return
            }
            
            do {
                let result = try await analyzeSnapshotUseCase.execute(image: image)
                await MainActor.run {
                    self.analysisResult = result
                    self.isAnalyzing = false
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.isAnalyzing = false
                }
            }
        }
    }
    
    private func createDummyImage() -> CGImage? {
        // Just return a basic 1x1 image for mock
        let context = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage()
    }
}

extension CameraDetailViewModel: HMCameraStreamControlDelegate {
    func cameraStreamControlDidStartStream(_ cameraStreamControl: HMCameraStreamControl) {
        print("CameraDetailViewModel: Stream started successfully!")
    }
    
    func cameraStreamControl(_ cameraStreamControl: HMCameraStreamControl, didStopStreamWithError error: Error?) {
        print("CameraDetailViewModel: Stream stopped. Error: \(String(describing: error))")
        if let error = error {
             // Dispatch to main because this delegate might be on bg thread
             Task { @MainActor in
                 self.error = error.localizedDescription
             }
        }
    }
}
