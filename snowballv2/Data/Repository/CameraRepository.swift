//
//  CameraRepository.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import HomeKit

class CameraRepository: CameraRepositoryProtocol {
    private let homeKitService: HomeKitServiceProtocol
    private let scryptedService: ScryptedServiceProtocol?

    init(homeKitService: HomeKitServiceProtocol, scryptedService: ScryptedServiceProtocol? = nil) {
        self.homeKitService = homeKitService
        self.scryptedService = scryptedService
    }
    
    // Backwards compatible initializer
    convenience init(service: HomeKitServiceProtocol) {
        self.init(homeKitService: service, scryptedService: nil)
    }

    // MARK: - HomeKit Methods
    
    func loadCameras(for homeID: UUID) async throws -> [CameraEntity] {
        return try await homeKitService.fetchAccessories(homeID: homeID)
    }
    
    func getCameraProfile(id: UUID) async -> HMCameraProfile? {
        await homeKitService.fetchCameraProfile(id: id)
    }
    
    func takeSnapshot(id: UUID) async throws -> Data? {
        try await homeKitService.takeSnapshot(cameraID: id)
    }
    
    // MARK: - Scrypted Methods
    
    func loadScryptedCameras() async throws -> [CameraEntity] {
        guard let scryptedService = scryptedService else {
            return []
        }
        
        let scryptedCameras = try await scryptedService.fetchCameras()
        return scryptedCameras.map { camera in
            CameraEntity(
                id: UUID(), // Generate a new UUID for local use
                name: camera.name,
                roomID: nil,
                scryptedId: camera.id,
                source: .scrypted
            )
        }
    }
    
    func getScryptedStreamURL(scryptedId: String) async throws -> URL {
        guard let scryptedService = scryptedService else {
            throw ScryptedError.notConfigured
        }
        return try await scryptedService.getStreamURL(cameraId: scryptedId)
    }
    
    func takeScryptedSnapshot(scryptedId: String) async throws -> Data {
        guard let scryptedService = scryptedService else {
            throw ScryptedError.notConfigured
        }
        return try await scryptedService.takeSnapshot(cameraId: scryptedId)
    }
}

