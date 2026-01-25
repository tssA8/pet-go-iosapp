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
    @Published var snapshotImage: UIImage?
    @Published var isLoadingSnapshot = false
    @Published var error: String?
    @Published var cameraProfile: HMCameraProfile?
    @Published var cameraStream: HMCameraStream?
    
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
                print("CameraDetailViewModel: --- Capability Log ---")
                print("CameraDetailViewModel: Has streamControl: \(profile.streamControl != nil)")
                print("CameraDetailViewModel: Has snapshotControl: \(profile.snapshotControl != nil)")
                
                if let sc = profile.streamControl {
                    print("CameraDetailViewModel: streamControl type: \(String(describing: type(of: sc)))")
                    print("CameraDetailViewModel: streamControl state: \(sc.streamState.rawValue)") // 0=idle, 1=starting, 2=active, 3=stopping
                    
                    sc.delegate = self
                    print("CameraDetailViewModel: streamControl delegate set: \(sc.delegate === self)")
                    print("CameraDetailViewModel: Starting live stream via sc.startStream()...")
                    sc.startStream()
                    
                    // Log state immediately after start
                    print("CameraDetailViewModel: streamControl state after start: \(sc.streamState.rawValue)")
                } else {
                    print("CameraDetailViewModel: Camera does not support streaming.")
                }
            } else {
                print("CameraDetailViewModel: Profile not found for ID \(camera.id).")
                self.error = "Camera profile not found."
            }
        }
    }
    
    func onDisappear() {
        cameraProfile?.streamControl?.stopStream()
        cameraStream = nil
    }
    
    func onAnalyzeTapped() {
        guard !isAnalyzing else { return }
        
        Task {
            isAnalyzing = true
            isLoadingSnapshot = true
            defer { 
                isAnalyzing = false
                isLoadingSnapshot = false
            }
            
            do {
                print("CameraDetailViewModel: Taking snapshot for analysis...")
                guard let data = try await cameraRepository.takeSnapshot(id: camera.id),
                      let image = UIImage(data: data) else {
                    self.error = "Failed to capture snapshot from camera."
                    return
                }
                
                await MainActor.run {
                    self.snapshotImage = image
                }
                
                print("CameraDetailViewModel: Analyzing snapshot...")
                guard let cgImage = toCGImage(image) else {
                    self.error = "Unable to extract CGImage from captured snapshot."
                    return
                }
                
                let result = try await analyzeSnapshotUseCase.execute(image: cgImage)
                
                await MainActor.run {
                    self.analysisResult = result
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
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

    private func createDummyImage() -> CGImage? {
        // Just return a basic 1x1 image for mock
        let context = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage()
    }
}

extension CameraDetailViewModel: HMCameraStreamControlDelegate {
    func cameraStreamControlDidStartStream(_ cameraStreamControl: HMCameraStreamControl) {
        print("CameraDetailViewModel: Stream started successfully!")
        if let stream = cameraStreamControl.cameraStream {
            Task { @MainActor in
                self.cameraStream = stream
            }
        }
    }
    
    func cameraStreamControl(_ cameraStreamControl: HMCameraStreamControl, didStopStreamWithError error: Error?) {
        print("CameraDetailViewModel: Stream stopped. Error: \(String(describing: error))")
        
        if let nsError = error as NSError? {
            print("CameraDetailViewModel: error domain=\(nsError.domain) code=\(nsError.code) userInfo=\(nsError.userInfo)")
        }

        Task { @MainActor in
            self.cameraStream = nil
            if let error = error {
                self.error = error.localizedDescription
            }
        }
    }
}
