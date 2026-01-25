//
//  CameraRepository.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class CameraRepository: CameraRepositoryProtocol {
    private let service: HomeKitServiceProtocol

    init(service: HomeKitServiceProtocol) {
        self.service = service
    }

    func loadCameras(for homeID: UUID) async throws -> [CameraEntity] {
        return try await service.fetchAccessories(homeID: homeID)
    }
}
