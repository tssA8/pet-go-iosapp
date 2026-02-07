//
//  ICloudStorageService.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/02/07.
//

import Foundation

protocol ICloudStorageServiceProtocol {
    var isAvailable: Bool { get }
    func saveVideo(from localURL: URL, filename: String) async throws -> URL
    func getRecordings() async throws -> [URL]
}

final class ICloudStorageService: ICloudStorageServiceProtocol {
    
    // Use nil to use the default container specified in entitlements
    private let containerIdentifier: String? = nil
    
    var isAvailable: Bool {
        return FileManager.default.ubiquityIdentityToken != nil
    }
    
    private var documentsURL: URL? {
        guard let url = FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier) else {
            print("ICloudStorageService: Could not access ubiquity container. Check entitlements.")
            return nil
        }
        // In iCloud Drive, files inside "Documents" are visible to the user
        return url.appendingPathComponent("Documents")
    }
    
    init() {
        // Ensure Documents directory exists
        if let docs = documentsURL {
            try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        }
    }
    
    func saveVideo(from localURL: URL, filename: String) async throws -> URL {
        guard let docsURL = documentsURL else {
            throw NSError(domain: "ICloudStorageService", code: 404, userInfo: [NSLocalizedDescriptionKey: "iCloud Drive not available"])
        }
        
        // Ensure filename has extension
        let name = filename.hasSuffix(".mp4") ? filename : "\(filename).mp4"
        let destinationURL = docsURL.appendingPathComponent(name)
        
        // Setup file coordinator for safe move
        return try await withCheckedThrowingContinuation { continuation in
            var fileCoordinatorError: NSError?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            
            coordinator.coordinate(writingItemAt: destinationURL, options: .forReplacing, error: &fileCoordinatorError) { url in
                do {
                    // Remove existing file if any
                    if FileManager.default.fileExists(atPath: url.path) {
                        try FileManager.default.removeItem(at: url)
                    }
                    
                    // Move file
                    try FileManager.default.moveItem(at: localURL, to: url)
                    continuation.resume(returning: url)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            
            if let error = fileCoordinatorError {
                continuation.resume(throwing: error)
            }
        }
    }
    
    func getRecordings() async throws -> [URL] {
        guard let docsURL = documentsURL else { return [] }
        
        // For simple listing, we can use FileManager. 
        // For production, use NSMetadataQuery to find ubiquitous items.
        
        // Use local file coordination to read directory
        let content = try FileManager.default.contentsOfDirectory(at: docsURL, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)
        
        // Sort by date descending
        return content.sorted {
            let date0 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
            let date1 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
            return date0 > date1
        }
    }
}
