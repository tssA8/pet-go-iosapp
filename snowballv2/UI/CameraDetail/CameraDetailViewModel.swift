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
final class CameraDetailViewModel: ObservableObject {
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
            self.cameraProfile = await cameraRepository.getCameraProfile(id: camera.id)
            self.cameraProfile?.streamControl?.startStream()
        }
    }
    
    func onDisappear() {
        self.cameraProfile?.streamControl?.stopStream()
    }
    
    func onAnalyzeTapped() {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        analysisResult = []
        
        Task {
            do {
                // In a real app, we fetch a snapshot from the Camera stream.
                // Here we will use a dummy image or placeholder since we don't have a real stream.
                // Assuming we get a CGImage from somewhere.
                guard let dummyImage = createDummyImage() else {
                    self.error = "Failed to create snapshot"
                    isAnalyzing = false
                    return
                }
                
                let results = try await analyzeSnapshotUseCase.execute(image: dummyImage)
                self.analysisResult = results
            } catch {
                self.error = error.localizedDescription
            }
            isAnalyzing = false
        }
    }
    
    private func createDummyImage() -> CGImage? {
        // Just return a basic 1x1 image for mock
        let context = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage()
    }
}
