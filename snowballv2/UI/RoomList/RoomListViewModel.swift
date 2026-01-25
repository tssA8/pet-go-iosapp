//
//  RoomListViewModel.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import SwiftUI

@MainActor
final class RoomListViewModel: ObservableObject {
    @Published var rooms: [RoomEntity] = []
    @Published var accessories: [CameraEntity] = []
    @Published var error: String?
    
    // We will show cameras for selected room, or all cameras?
    // Plan: List Rooms. When room selected, show cameras in that room.
    // However, to keep it simple, let's load both and filter.
    // Or better: load rooms, and when navigating to detail, we pass the room info.
    // But `LoadAccessoriesUseCase` fetches per Home, not per Room directly (Data layer filtering).
    
    private let loadRoomsUseCase: LoadRoomsUseCase
    private let loadAccessoriesUseCase: LoadAccessoriesUseCase
    let homeID: UUID

    init(homeID: UUID, loadRoomsUseCase: LoadRoomsUseCase, loadAccessoriesUseCase: LoadAccessoriesUseCase) {
        self.homeID = homeID
        self.loadRoomsUseCase = loadRoomsUseCase
        self.loadAccessoriesUseCase = loadAccessoriesUseCase
    }

    func onAppear() {
        Task {
            do {
                // Load Rooms
                rooms = try await loadRoomsUseCase.execute(homeID: homeID)
                // Load All Cameras (in a real app we might optimize this)
                let allCameras = try await loadAccessoriesUseCase.execute(homeID: homeID)
                self.accessories = allCameras
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
    
    func cameras(in room: RoomEntity) -> [CameraEntity] {
        return accessories.filter { $0.roomID == room.id }
    }
}
