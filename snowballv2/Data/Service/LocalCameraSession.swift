import Foundation
import AVFoundation
import CoreImage
import UIKit

@MainActor
final class LocalCameraSession: NSObject, ObservableObject {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "LocalCameraSession.queue")

    @Published var isRunning = false
    @Published var errorMessage: String?

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { return }

            self.session.beginConfiguration()
            self.session.sessionPreset = .high

            // Remove old inputs
            for input in self.session.inputs {
                self.session.removeInput(input)
            }

            // Camera input (FaceTime HD / built-in wide angle)
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
                ?? AVCaptureDevice.default(for: .video) else {
                self.fail("No camera device found.")
                self.session.commitConfiguration()
                return
            }

            do {
                let input = try AVCaptureDeviceInput(device: device)
                if self.session.canAddInput(input) {
                    self.session.addInput(input)
                } else {
                    self.fail("Cannot add camera input.")
                    self.session.commitConfiguration()
                    return
                }

                // Add Video Data Output for AI Analysis
                self.output.alwaysDiscardsLateVideoFrames = true
                self.output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]
                self.output.setSampleBufferDelegate(self, queue: self.queue)

                if self.session.canAddOutput(self.output) {
                    self.session.addOutput(self.output)
                }
            } catch {
                self.fail("Camera input error: \(error.localizedDescription)")
                self.session.commitConfiguration()
                return
            }

            self.session.commitConfiguration()
            self.session.startRunning()

            Task { @MainActor in
                self.isRunning = true
                self.errorMessage = nil
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.session.isRunning { return }
            self.session.stopRunning()
            Task { @MainActor in
                self.isRunning = false
            }
        }
    }

    private func fail(_ msg: String) {
        Task { @MainActor in
            self.errorMessage = msg
            self.isRunning = false
        }
    }
    
    /// Capture current frame as JPEG Data for AI
    func captureSnapshotJPEG(quality: CGFloat = 0.9) -> Data? {
        // Warning: This access might need synchronization if latestPixelBuffer is written on background queue
        // For simplicity in this demo, accessing on MainActor (LocalCameraSession is MainActor-bound? No, ObservableObject)
        // Ideally we protect access. But let's assume queue.sync or similar.
        // Wait, latestPixelBuffer is written in delegate (queue).
        // Let's use queue.sync to read safely.
        
        return queue.sync { () -> Data? in
            guard let pb = self.latestPixelBuffer else { return nil }
            let ciImage = CIImage(cvPixelBuffer: pb)
            let context = CIContext()
            guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
            let uiImage = UIImage(cgImage: cgImage)
            return uiImage.jpegData(compressionQuality: quality)
        }
    }
    
    private let output = AVCaptureVideoDataOutput()
    private var latestPixelBuffer: CVPixelBuffer?
}

extension LocalCameraSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // Retain the pixel buffer? It's CVPixelBuffer, reference counted.
        // We only need the latest.
        latestPixelBuffer = pb
    }
}
