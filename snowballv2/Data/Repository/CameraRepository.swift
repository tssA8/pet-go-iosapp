//
//  CameraRepository.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import HomeKit

class CameraRepository: CameraRepositoryProtocol {
    private let service: HomeKitServiceProtocol

    init(service: HomeKitServiceProtocol) {
        self.service = service
    }

    func loadCameras(for homeID: UUID) async throws -> [CameraEntity] {
        return try await service.fetchAccessories(homeID: homeID)
    }
    
    func getCameraProfile(id: UUID) async -> HMCameraProfile? {
        await service.fetchCameraProfile(id: id)
    }
    
    func takeSnapshot(id: UUID) async throws -> Data? {
        try await service.takeSnapshot(cameraID: id)
    }
}
