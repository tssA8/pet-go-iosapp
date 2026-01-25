//
//  RoomRepositoryProtocol.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

protocol RoomRepositoryProtocol {
    func loadRooms(for homeID: UUID) async throws -> [RoomEntity]
}
