//
//  RoomRepository.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class RoomRepository: RoomRepositoryProtocol {
    private let service: HomeKitServiceProtocol
    
    init(service: HomeKitServiceProtocol) {
        self.service = service
    }
    
    func loadRooms(for homeID: UUID) async throws -> [RoomEntity] {
        return try await service.fetchRooms(homeID: homeID)
    }
}
