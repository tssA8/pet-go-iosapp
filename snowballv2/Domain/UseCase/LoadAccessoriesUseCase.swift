//
//  LoadAccessoriesUseCase.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class LoadAccessoriesUseCase {
    private let repository: CameraRepositoryProtocol

    init(repository: CameraRepositoryProtocol) {
        self.repository = repository
    }

    func execute(homeID: UUID) async throws -> [CameraEntity] {
        return try await repository.loadCameras(for: homeID)
    }
}
