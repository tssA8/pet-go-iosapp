//
//  VideoDownloader.swift
//  snowballv2
//
//  負責下載影片並提供進度回報
//

import Foundation
import Combine

class VideoDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var progress: Double = 0
    @Published var isDownloading = false
    @Published var downloadError: Error?
    @Published var downloadedURL: URL?

    private var session: URLSession!
    private var downloadTask: URLSessionDownloadTask?
    private var completionHandler: ((Result<URL, Error>) -> Void)?

    override init() {
        super.init()
        let config = URLSessionConfiguration.default
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }

    @MainActor
    func download(url: URL, fileName: String? = nil) async throws -> URL {
        guard !isDownloading else {
            throw NSError(domain: "VideoDownloader", code: -1, userInfo: [NSLocalizedDescriptionKey: "下載已在進行中"])
        }
        
        // Reset state
        self.progress = 0
        self.isDownloading = true
        self.downloadError = nil
        self.downloadedURL = nil
        
        // Store desired filename for delegate
        self.outputFileName = fileName
        
        return try await withCheckedThrowingContinuation { continuation in
            self.completionHandler = { result in
                switch result {
                case .success(let localURL):
                    continuation.resume(returning: localURL)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
                self.completionHandler = nil
            }
            
            let task = self.session.downloadTask(with: url)
            self.downloadTask = task
            task.resume()
        }
    }
    
    // Internal state to pass filename to delegate
    private var outputFileName: String?
    
    @MainActor
    func cancel() {
        downloadTask?.cancel()
        isDownloading = false
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Move file to temporary directory with correct extension
        do {
            let tempDir = FileManager.default.temporaryDirectory
            let fileName = self.outputFileName ?? downloadTask.originalRequest?.url?.lastPathComponent ?? "temp_video.mp4"
            let destinationURL = tempDir.appendingPathComponent(fileName)
            
            // Remove existing file if needed
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            try FileManager.default.moveItem(at: location, to: destinationURL)
            
            DispatchQueue.main.async {
                self.isDownloading = false
                self.downloadedURL = destinationURL
                self.completionHandler?(.success(destinationURL))
            }
        } catch {
            DispatchQueue.main.async {
                self.isDownloading = false
                self.downloadError = error
                self.completionHandler?(.failure(error))
            }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async {
            if totalBytesExpectedToWrite > 0 {
                self.progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            }
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            DispatchQueue.main.async {
                self.isDownloading = false
                self.downloadError = error
                self.completionHandler?(.failure(error))
            }
        }
    }
}
