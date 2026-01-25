//
//  LoadRoomsUseCase.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class LoadRoomsUseCase {
    private let repository: RoomRepositoryProtocol

    init(repository: RoomRepositoryProtocol) {
        self.repository = repository
    }

    func execute(homeID: UUID) async throws -> [RoomEntity] {
        return try await repository.loadRooms(for: homeID)
    }
}
