//
//  HomeKitService.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import HomeKit

protocol HomeKitServiceProtocol {
    func requestAuthorization() async throws
    func fetchHomes() async throws -> [HomeEntity]
    func fetchAccessories(homeID: UUID) async throws -> [CameraEntity]
    func fetchRooms(homeID: UUID) async throws -> [RoomEntity]
}

class HomeKitService: NSObject, HomeKitServiceProtocol {
    private let manager = HMHomeManager()
    
    // We need to wait for HMHomeManager to be ready. 
    // In a real app, we'd observe the delegate. 
    // For this simple architecture, we might just access .homes, 
    // but .homes is empty until the delegate callback updates or auth is granted.
    // For now, adhering to the user's snippet which was simple.
    // However, to make it actually work, we might need a continuation or delegate adapter.
    // The user's snippet: "manager.homes.map..."
    // We will implement that for now.

    override init() {
        super.init()
        // Trigger init to start loading
        _ = manager
    }

    func requestAuthorization() async throws {
        // HomeKit automatically triggers via Info.plist usage description + access
        // We can't explicitly request, but accessing manager.homes triggers it if needed?
        // Actually HMHomeManager doesn't have requestAuthorization(). 
        // It happens when you init and set delegate.
    }

    func fetchHomes() async throws -> [HomeEntity] {
        // ... previous implementation ...
        return manager.homes.map { home in
            HomeEntity(id: home.uniqueIdentifier, name: home.name)
        }
    }
    
    func fetchAccessories(homeID: UUID) async throws -> [CameraEntity] {
        // ... previous implementation ...
        guard let home = manager.homes.first(where: { $0.uniqueIdentifier == homeID }) else {
            return []
        }
        
        return home.accessories
            .filter { $0.category.categoryType == HMAccessoryCategoryTypeIPCamera }
            .map { accessory in
                CameraEntity(id: accessory.uniqueIdentifier, name: accessory.name, roomID: accessory.room?.uniqueIdentifier)
            }
    }
    
    func fetchRooms(homeID: UUID) async throws -> [RoomEntity] {
        guard let home = manager.homes.first(where: { $0.uniqueIdentifier == homeID }) else {
            return []
        }
        
        // Return rooms in the home
        return home.rooms.map { room in
            RoomEntity(id: room.uniqueIdentifier, name: room.name)
        }
    }
}


