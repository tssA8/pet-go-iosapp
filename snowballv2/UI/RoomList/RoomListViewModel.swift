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
    
    private let loadRoomsUseCase: LoadRoomsUseCase
    private let loadAccessoriesUseCase: LoadAccessoriesUseCase
    private let nvrClient = NVRClient()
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
                
                // Load HomeKit Cameras
                var allCameras = try await loadAccessoriesUseCase.execute(homeID: homeID)
                
                // --- 載入 NVR 攝影機 (自動 LAN/Tailscale 切換) ---
                let snowballRoom = allCameras.first { $0.name.contains("雪球探測器") }?.roomID
                
                do {
                    let nvrCameras = try await nvrClient.fetchCameras()
                    print("RoomListViewModel: Got \(nvrCameras.count) NVR cameras")
                    
                    // 轉換 NVR DTO 為 CameraEntity
                    for nvrCam in nvrCameras {
                        let camera = CameraEntity.rtspCamera(
                            name: nvrCam.name,
                            url: nvrCam.live.url,  // API 回傳的 URL (已經是正確的 host)
                            roomID: snowballRoom,
                            nvrCameraId: nvrCam.id  // 用於 recordings API
                        )
                        
                        // 插入在雪球探測器v2 之後
                        if let idx = allCameras.firstIndex(where: { $0.name.contains("雪球探測器v2") }) {
                            allCameras.insert(camera, at: idx + 1)
                        } else {
                            allCameras.append(camera)
                        }
                    }
                } catch {
                    print("RoomListViewModel: Failed to load NVR cameras: \(error)")
                    // 不阻止 HomeKit 相機顯示，只記錄錯誤
                    self.error = "無法載入 NVR 攝影機: \(error.localizedDescription)"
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
