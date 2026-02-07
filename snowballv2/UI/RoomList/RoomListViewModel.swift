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
                var allCameras = try await loadAccessoriesUseCase.execute(homeID: homeID)
                
                // --- 手動新增 NVR 攝影機 (HLS) ---
                // 找到雪球探測器v2 所在的 room，把新攝影機加在同一個 room
                let snowballRoom = allCameras.first { $0.name.contains("雪球探測器") }?.roomID
                
                // 使用 NVR 的 HLS 串流 URL (AVPlayer 原生支援)
                let nvrCamera = CameraEntity.rtspCamera(
                    name: "雪球探測器v1",
                    url: "http://192.168.1.200:8888/brio/index.m3u8",  // HLS stream from NVR (LAN)
                    roomID: snowballRoom
                )
                
                // 插入在雪球探測器v2 之後
                if let idx = allCameras.firstIndex(where: { $0.name.contains("雪球探測器v2") }) {
                    allCameras.insert(nvrCamera, at: idx + 1)
                } else {
                    allCameras.append(nvrCamera)
                }
                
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
