//
//  CameraRepositoryProtocol.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

protocol CameraRepositoryProtocol {
    func loadCameras(for homeID: UUID) async throws -> [CameraEntity]
}
