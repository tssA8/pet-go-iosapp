//
//  PhotoLibraryService.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/02/07.
//

import Photos
import UIKit

protocol PhotoLibraryServiceProtocol {
    func saveVideo(at url: URL) async throws
    func requestAuthorization() async -> PHAuthorizationStatus
}

enum PhotoLibraryError: Error {
    case permissionDenied
    case saveFailed(Error)
}

final class PhotoLibraryService: PhotoLibraryServiceProtocol {
    
    func requestAuthorization() async -> PHAuthorizationStatus {
        return await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    }
    
    func saveVideo(at url: URL) async throws {
        let status = await requestAuthorization()
        
        guard status == .authorized || status == .limited else {
            throw PhotoLibraryError.permissionDenied
        }
        
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
        } catch {
            throw PhotoLibraryError.saveFailed(error)
        }
    }
}
