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
    func fetchCameraProfile(id: UUID) async -> HMCameraProfile?
}

class HomeKitService: NSObject, HomeKitServiceProtocol, HMHomeManagerDelegate {
    private let manager = HMHomeManager()
    private var homesContinuation: CheckedContinuation<[HomeEntity], Error>?
    
    override init() {
        super.init()
        manager.delegate = self
    }

    func requestAuthorization() async throws {
        // Trigger init to start loading if not already
    }

    func fetchHomes() async throws -> [HomeEntity] {
        print("HomeKitService: Fetching homes...")
        let status = manager.authorizationStatus
        print("HomeKitService: Auth status: \(status.rawValue)")
        
        // Check if we are authorized
        if status.contains(.authorized) {
             // If we already have homes, return immediately!
             // HomeKit data is cached, so often it's available early.
             if !manager.homes.isEmpty {
                 print("HomeKitService: Already have homes (\(manager.homes.count)). Returning immediately.")
                 return mapHomes()
             } else {
                 print("HomeKitService: Authorized but homes is empty. This could be real (0 homes) or not loaded.")
                 // Optimization: if it's authorized but empty, we might want to wait briefly or just wait for delegate.
                 // Given the log showed "Count: 2" earlier, it means homes ARE there.
                 // So if we reach here, it might be a timing gap or the persistence is just ready.
             }
        }
        
        // If explicitly determined but not authorized, return empty
        if status.contains(.determined) && !status.contains(.authorized) {
             print("HomeKitService: Auth denied/restricted.")
             return []
        }
        
        // Wait for delegate update (fallback)
        print("HomeKitService: Waiting for delegate update...")
        return try await withCheckedThrowingContinuation { continuation in
            // If another request is pending, we might override it, but in this MVP single-VM flow it's okay.
            if self.homesContinuation != nil {
                print("HomeKitService: Warning - overriding existing continuation.")
                self.homesContinuation?.resume(throwing: NSError(domain: "HomeKitService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Cancelled by new request"]))
            }
            self.homesContinuation = continuation
        }
    }
    
    private func mapHomes() -> [HomeEntity] {
        return manager.homes.map { home in
            HomeEntity(id: home.uniqueIdentifier, name: home.name)
        }
    }
    
    // MARK: - HMHomeManagerDelegate
    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        print("HomeKitService: Did update homes. Count: \(manager.homes.count)")
        if let continuation = homesContinuation {
            continuation.resume(returning: mapHomes())
            homesContinuation = nil
        }
    }
    
    func homeManagerDidUpdateAuthorizationStatus(_ manager: HMHomeManager) {
        print("HomeKitService: Auth status updated: \(manager.authorizationStatus.rawValue)")
        // Check if authorized
        if manager.authorizationStatus.contains(.authorized) {
            // Wait for homes update
        } else if manager.authorizationStatus.contains(.determined) {
             // Determined but not authorized -> Denied
             if let continuation = homesContinuation {
                 continuation.resume(returning: [])
                 homesContinuation = nil
             }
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
    
    func fetchCameraProfile(id: UUID) async -> HMCameraProfile? {
        print("HomeKitService: Looking for camera profile with ID: \(id)")
        // Iterate all homes to find the accessory
        for home in manager.homes {
            print("HomeKitService: Checking home \(home.name). Accessories: \(home.accessories.count)")
            if let accessory = home.accessories.first(where: { $0.uniqueIdentifier == id }) {
                print("HomeKitService: Found accessory: \(accessory.name). Profiles count: \(accessory.cameraProfiles?.count ?? 0)")
                if let profile = accessory.cameraProfiles?.first {
                    return profile
                } else {
                    print("HomeKitService: Accessory found but has NO camera profiles.")
                }
                // If found but no profile, we can stop searching or continue? Usually ID is unique.
                return nil
            }
        }
        print("HomeKitService: Accessory with ID \(id) NOT found in any home.")
        return nil
    }
}


