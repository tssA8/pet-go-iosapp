//
//  RoomEntity.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

struct RoomEntity: Identifiable {
    let id: UUID
    let name: String
    // Link to Home? In Clean Arch, maybe just ID or composition handled by aggregate root.
}
