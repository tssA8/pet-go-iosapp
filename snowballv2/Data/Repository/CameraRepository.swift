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
        async let scryptedAccessoriesTask = homeKitService.fetchAccessories(homeID: homeID)
        async let directScryptedCamerasTask = scryptedService?.fetchCameras()
        
        let scryptedAccessories = try await scryptedAccessoriesTask
        let directScryptedCameras = try? await directScryptedCamerasTask
        
        print("CameraRepository: Loaded \(scryptedAccessories.count) HK accessories, \(directScryptedCameras?.count ?? 0) Scrypted cams")
        
        return scryptedAccessories.map { camera in
            
            // Match Scrypted camera by name
            let scryptedId = directScryptedCameras?.first(where: { 
                $0.name.lowercased().replacingOccurrences(of: " ", with: "") == camera.name.lowercased().replacingOccurrences(of: " ", with: "")
                || camera.name.contains($0.name) || $0.name.contains(camera.name)
            })?.id
            
            print("CameraRepository: Matched HK '\(camera.name)' -> Scrypted '\(scryptedId ?? "nil")'")
            
            // Manual mapping for Brio 300 -> NVR cam1 (since Scrypted API is 404)
            var nvrMapping: String? = nil
            if camera.name.lowercased().contains("brio") {
                nvrMapping = "cam1"
                print("CameraRepository: ⚠️ Force mapping '\(camera.name)' -> NVR 'cam1'")
            }

            return CameraEntity(
                id: camera.id,
                name: camera.name,
                roomID: camera.roomID,
                scryptedId: scryptedId, 
                nvrCameraId: nvrMapping, // Use manual mapping
                source: .homeKit
            )
        }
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

