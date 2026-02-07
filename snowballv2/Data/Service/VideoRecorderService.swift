//
//  VideoRecorderService.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/02/07.
//

import Foundation
import AVFoundation
import QuartzCore

protocol VideoRecorderServiceProtocol {
    var isRecording: Bool { get }
    func startRecording(player: AVPlayer) throws
    func stopRecording() async throws -> URL
}

enum VideoRecorderError: Error {
    case alreadyRecording
    case notRecording
    case outputSetupFailed
    case assetWriterSetupFailed
    case recordingFailed
    case processing
}

final class VideoRecorderService: NSObject, VideoRecorderServiceProtocol {
    
    private(set) var isRecording = false
    
    // AV tools
    private var assetWriter: AVAssetWriter?
    private var assetWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var videoOutput: AVPlayerItemVideoOutput?
    private var displayLink: CADisplayLink?
    
    private var recordingStartTime: CFTimeInterval = 0
    private var sessionStartTime: CMTime = .invalid
    
    private var outputURL: URL?
    private weak var player: AVPlayer?
    
    private let processingQueue = DispatchQueue(label: "VideoRecorderService.processing")
    
    // MARK: - Start Recording
    
    func startRecording(player: AVPlayer) throws {
        guard !isRecording else { throw VideoRecorderError.alreadyRecording }
        guard let currentItem = player.currentItem else { throw VideoRecorderError.outputSetupFailed }
        
        self.player = player
        
        // 1. Setup Output
        let settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput = AVPlayerItemVideoOutput(pixelBufferAttributes: settings)
        
        // Delay adding output to allow it to sync? Usually immediate.
        currentItem.add(videoOutput!)
        
        // 2. Setup Writer
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "temp_recording_\(UUID().uuidString).mp4"
        outputURL = tempDir.appendingPathComponent(fileName)
        
        // Remove existing
        if FileManager.default.fileExists(atPath: outputURL!.path) {
            try? FileManager.default.removeItem(at: outputURL!)
        }
        
        assetWriter = try AVAssetWriter(outputURL: outputURL!, fileType: .mp4)
        
        // Settings for 1080p output (or match source)
        // Ideally we inspect source size, but let's default to HD for reliability
        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 1920,
            AVVideoHeightKey: 1080
        ]
        
        assetWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        assetWriterInput?.expectsMediaDataInRealTime = true
        
        let sourcePixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1920,
            kCVPixelBufferHeightKey as String: 1080
        ]
        
        pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: assetWriterInput!,
            sourcePixelBufferAttributes: sourcePixelBufferAttributes
        )
        
        if assetWriter!.canAdd(assetWriterInput!) {
            assetWriter!.add(assetWriterInput!)
        } else {
            throw VideoRecorderError.assetWriterSetupFailed
        }
        
        if assetWriter!.startWriting() {
            // Wait for first frame to start session
        } else {
            throw VideoRecorderError.assetWriterSetupFailed
        }
        
        // 3. Start DisplayLink
        sessionStartTime = .invalid
        isRecording = true
        
        DispatchQueue.main.async {
            self.displayLink = CADisplayLink(target: self, selector: #selector(self.handleDisplayLink(_:)))
            self.displayLink?.preferredFramesPerSecond = 30
            self.displayLink?.add(to: .main, forMode: .common)
            self.recordingStartTime = CACurrentMediaTime()
        }
        
        print("VideoRecorderService: Started recording to \(outputURL!.path)")
    }
    
    // MARK: - Frame Loop
    
    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        guard isRecording,
              let videoOutput = videoOutput,
              let assetWriter = assetWriter,
              let input = assetWriterInput,
              let adaptor = pixelBufferAdaptor else { return }
        
        // Get current time from player
        let itemTime = videoOutput.itemTime(forHostTime: CACurrentMediaTime())
        
        if videoOutput.hasNewPixelBuffer(forItemTime: itemTime) {
            
            if let buffer = videoOutput.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) {
                
                // Initialize session time on first frame
                if sessionStartTime == .invalid {
                    sessionStartTime = itemTime
                    assetWriter.startSession(atSourceTime: sessionStartTime)
                }
                
                // We need to re-time the frames to be monotonic starting from sessionStartTime
                // Or just use itemTime if it's reliable. Streaming HLS itemTime usually works.
                // Let's safe check status
                if assetWriter.status == .writing && input.isReadyForMoreMediaData {
                    let success = adaptor.append(buffer, withPresentationTime: itemTime)
                    if !success {
                        print("VideoRecorderService: Failed to append buffer. Error: \(String(describing: assetWriter.error))")
                    }
                }
            }
        }
    }
    
    // MARK: - Stop Recording
    
    func stopRecording() async throws -> URL {
        guard isRecording else { throw VideoRecorderError.notRecording }
        
        isRecording = false
        displayLink?.invalidate()
        displayLink = nil
        
        guard let writer = assetWriter else { throw VideoRecorderError.processing }
        guard let url = outputURL else { throw VideoRecorderError.processing }
        
        // Finish writing
        return try await withCheckedThrowingContinuation { continuation in
            processingQueue.async {
                self.assetWriterInput?.markAsFinished()
                writer.finishWriting {
                    if let error = writer.error {
                        continuation.resume(throwing: error)
                    } else {
                        // Cleanup
                        self.cleanup()
                        continuation.resume(returning: url)
                    }
                }
            }
        }
    }
    
    private func cleanup() {
        if let player = player, let output = videoOutput {
            player.currentItem?.remove(output)
        }
        videoOutput = nil
        assetWriter = nil
        assetWriterInput = nil
        pixelBufferAdaptor = nil
    }
}
