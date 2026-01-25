//
//  CameraRepositoryProtocol.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import HomeKit

protocol CameraRepositoryProtocol {
    func loadCameras(for homeID: UUID) async throws -> [CameraEntity]
    func getCameraProfile(id: UUID) async -> HMCameraProfile?
    func takeSnapshot(id: UUID) async throws -> Data?
}
