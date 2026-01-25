import Foundation
import HomeKit
import UIKit
import CoreImage

protocol HomeKitServiceProtocol {
    func requestAuthorization() async throws
    func fetchHomes() async throws -> [HomeEntity]
    func fetchAccessories(homeID: UUID) async throws -> [CameraEntity]
    func fetchRooms(homeID: UUID) async throws -> [RoomEntity]
    func fetchCameraProfile(id: UUID) async -> HMCameraProfile?
    func takeSnapshot(cameraID: UUID) async throws -> Data?
    func debugDumpCameras() 
}

enum HomeKitAuthError: LocalizedError {
    case deniedOrRestricted
    case timeout

    var errorDescription: String? {
        switch self {
        case .deniedOrRestricted: return "HomeKit 權限被拒絕或受限制。"
        case .timeout: return "等待 HomeKit 授權逾時。"
        }
    }
}

@MainActor
final class HomeKitService: NSObject, HomeKitServiceProtocol, HMHomeManagerDelegate, HMCameraSnapshotControlDelegate {

    private let manager = HMHomeManager()
    private let instanceID = UUID().uuidString.prefix(8)

    private var homesContinuation: CheckedContinuation<[HomeEntity], Error>?
    private var authContinuation: CheckedContinuation<Void, Error>?
    
    private var snapshotContinuation: CheckedContinuation<Data?, Error>?
    private var snapshotControlInFlight: HMCameraSnapshotControl?

    override init() {
        super.init()
        print("HomeKitService[\(instanceID)]: INIT")
        manager.delegate = self
    }

    // MARK: - Authorization

    func requestAuthorization() async throws {
        let status = manager.authorizationStatus
        print("HomeKitService[\(instanceID)]: requestAuthorization status: \(status.rawValue)")

        // 已授權就直接回
        if status.contains(.authorized) { return }

        // 已決定且不是 authorized => 拒絕/限制
        if status.contains(.determined) && !status.contains(.authorized) {
            throw HomeKitAuthError.deniedOrRestricted
        }

        // 等待 delegate 回來（status 變更）
        try await withTimeout(seconds: 10) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if self.authContinuation != nil {
                    self.authContinuation?.resume(throwing: CancellationError())
                }
                self.authContinuation = continuation

                // ⚠️ 這行很重要：觸發 HomeKit manager 初始化流程，
                // 實務上只要 access manager.homes 就會促使系統跑授權 / 載入。
                _ = self.manager.homes
            }
        }
    }

    // MARK: - Fetch Homes

    func fetchHomes() async throws -> [HomeEntity] {
        print("HomeKitService[\(instanceID)]: Fetching homes...")
        let status = manager.authorizationStatus
        print("HomeKitService[\(instanceID)]: Auth status: \(status.rawValue)")
        if let home = manager.homes.first {
             print("HomeKitService[\(instanceID)]: Home Hub State: \(home.homeHubState.rawValue)")
        }

        if !status.contains(.authorized) {
            do {
                try await requestAuthorization()
            } catch {
                print("HomeKitService: Authorization failed: \(error)")
                return []
            }
        }

        if !manager.homes.isEmpty {
            print("HomeKitService: Already have homes (\(manager.homes.count)). Returning immediately.")
            let homes = mapHomes()
            debugDumpCameras()
            return homes
        }

        print("HomeKitService: Waiting for homes update...")
        return try await withTimeout(seconds: 10) {
            let result = try await withCheckedThrowingContinuation { continuation in
                if self.homesContinuation != nil {
                    self.homesContinuation?.resume(throwing: CancellationError())
                }
                self.homesContinuation = continuation
            }
            self.debugDumpCameras()
            return result
        }
    }

    private func mapHomes() -> [HomeEntity] {
        manager.homes.map { HomeEntity(id: $0.uniqueIdentifier, name: $0.name) }
    }

    // MARK: - HMHomeManagerDelegate

    nonisolated func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        Task { @MainActor in
            print("HomeKitService[\(instanceID)]: Did update homes. Count: \(manager.homes.count)")
            if let continuation = homesContinuation {
                continuation.resume(returning: mapHomes())
                homesContinuation = nil
            }
        }
    }

    nonisolated func homeManagerDidUpdateAuthorizationStatus(_ manager: HMHomeManager) {
        Task { @MainActor in
            let status = manager.authorizationStatus
            print("HomeKitService[\(instanceID)]: Auth status updated: \(status.rawValue)")

            if status.contains(.authorized) {
                authContinuation?.resume()
                authContinuation = nil
            } else if status.contains(.determined) && !status.contains(.authorized) {
                authContinuation?.resume(throwing: HomeKitAuthError.deniedOrRestricted)
                authContinuation = nil

                // 若有人正在等 homes，也一起放掉避免卡住
                homesContinuation?.resume(returning: [])
                homesContinuation = nil
            }
        }
    }

    // MARK: - Accessories / Rooms / Camera

    func fetchAccessories(homeID: UUID) async throws -> [CameraEntity] {
        guard let home = manager.homes.first(where: { $0.uniqueIdentifier == homeID }) else { return [] }

        return home.accessories
            .filter { $0.category.categoryType == HMAccessoryCategoryTypeIPCamera }
            .map { accessory in
                print("HomeKitService: Found Camera Accessory: \(accessory.name), ID: \(accessory.uniqueIdentifier)")
                print("HomeKitService: profiles count: \(accessory.cameraProfiles?.count ?? -1)")
                return CameraEntity(id: accessory.uniqueIdentifier, name: accessory.name, roomID: accessory.room?.uniqueIdentifier)
            }
    }

    func fetchRooms(homeID: UUID) async throws -> [RoomEntity] {
        guard let home = manager.homes.first(where: { $0.uniqueIdentifier == homeID }) else { return [] }
        return home.rooms.map { RoomEntity(id: $0.uniqueIdentifier, name: $0.name) }
    }

    func fetchCameraProfile(id: UUID) async -> HMCameraProfile? {
        print("HomeKitService[\(instanceID)]: Looking for camera profile with ID: \(id)")
        
        // Try up to 5 times with small delays if accessory found but profile is nil
        for attempt in 1...5 {
            for home in manager.homes {
                if let accessory = home.accessories.first(where: { $0.uniqueIdentifier == id }) {
                    print("HomeKitService[\(instanceID)]: Found accessory: \(accessory.name) (Attempt \(attempt))")
                    if let profile = accessory.cameraProfiles?.first {
                        print("HomeKitService[\(instanceID)]: Found profile successfully.")
                        return profile
                    } else {
                        print("HomeKitService[\(instanceID)]: Accessory found but cameraProfiles is empty. Waiting...")
                    }
                }
            }
            if attempt < 5 {
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5s delay
            }
        }
        
        print("HomeKitService[\(instanceID)]: Accessory with ID \(id) NOT found or missing profile after retries.")
        return nil
    }

    func takeSnapshot(cameraID: UUID) async throws -> Data? {
        print("HomeKitService[\(instanceID)]: takeSnapshot for camera: \(cameraID)")

        guard let profile = await fetchCameraProfile(id: cameraID) else {
            print("HomeKitService[\(instanceID)]: No profile found for snapshot.")
            return nil
        }
        guard let control = profile.snapshotControl else {
            print("HomeKitService[\(instanceID)]: Camera does not support snapshots.")
            return nil
        }

        // Use timeout to prevent hanging
        return try await withTimeout(seconds: 10) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data?, Error>) in

                // If a previous snapshot is still inflight, cancel it
                if self.snapshotContinuation != nil {
                    self.snapshotContinuation?.resume(throwing: CancellationError())
                }

                self.snapshotContinuation = continuation
                self.snapshotControlInFlight = control

                // Set delegate (ensure this HomeKitService instance stays alive)
                control.delegate = self

                print("HomeKitService[\(self.instanceID)]: calling snapshotControl.takeSnapshot()")
                control.takeSnapshot()
            }
        }
    }

    // MARK: - HMCameraSnapshotControlDelegate

    nonisolated func cameraSnapshotControl(
        _ cameraSnapshotControl: HMCameraSnapshotControl,
        didTake snapshot: HMCameraSnapshot?,
        error: Error?
    ) {
        Task { @MainActor in
            print("HomeKitService[\(self.instanceID)]: ✅ didTake called. error=\(String(describing: error)) snapshot=\(snapshot != nil)")

            guard cameraSnapshotControl === self.snapshotControlInFlight else {
                print("HomeKitService[\(self.instanceID)]: didTake ignored (not in-flight control).")
                return
            }

            defer {
                self.snapshotContinuation = nil
                self.snapshotControlInFlight = nil
            }

            if let error = error {
                print("HomeKitService[\(self.instanceID)]: didTake snapshot error: \(error.localizedDescription)")
                self.snapshotContinuation?.resume(throwing: error)
                return
            }

            // Some cameras return nil snapshot but update mostRecentSnapshot
            let finalSnapshot = snapshot ?? cameraSnapshotControl.mostRecentSnapshot

            guard let s = finalSnapshot else {
                print("HomeKitService[\(self.instanceID)]: didTake: snapshot nil and mostRecentSnapshot nil")
                self.snapshotContinuation?.resume(returning: nil)
                return
            }

            let data = self.extractJPEGData(from: s)
            print("HomeKitService[\(self.instanceID)]: didTake: dataSize=\(data?.count ?? -1)")
            self.snapshotContinuation?.resume(returning: data)
        }
    }

    nonisolated func cameraSnapshotControlDidUpdateMostRecentSnapshot(_ cameraSnapshotControl: HMCameraSnapshotControl) {
        Task { @MainActor in
            print("HomeKitService[\(self.instanceID)]: ✅ mostRecentSnapshot updated")

            guard cameraSnapshotControl === self.snapshotControlInFlight else {
                print("HomeKitService[\(self.instanceID)]: mostRecentSnapshot ignored (not in-flight control).")
                return
            }

            // If we are still waiting for a continuation, resume it with the latest snapshot
            if let cont = self.snapshotContinuation, let s = cameraSnapshotControl.mostRecentSnapshot {
                print("HomeKitService[\(self.instanceID)]: Fulfilling via mostRecentSnapshot")
                let data = self.extractJPEGData(from: s)
                cont.resume(returning: data)
                self.snapshotContinuation = nil
                self.snapshotControlInFlight = nil
            }
        }
    }

    private func extractJPEGData(from snapshot: HMCameraSnapshot) -> Data? {
        // --- SDK Exploration Template ---
        // Step 1: In Xcode, type 'snapshot.' and see what properties are available.
        // Step 2: Uncomment the line below that matches your SDK.
        
        // if let uiImage = snapshot.image { return uiImage.jpegData(compressionQuality: 0.9) }
        // if let cgImage = snapshot.cgImage { return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.9) }
        // return snapshot.jpegData
        
        print("HomeKitService[\(instanceID)]: ⚠️ snapshot type=\(type(of: snapshot)). Please check available properties in extractJPEGData.")
        return nil
    }

    func debugDumpCameras() {
        print("--- HomeKit Debug Dump ---")
        for home in manager.homes {
            print("Home: \(home.name), ID: \(home.uniqueIdentifier)")
            for acc in home.accessories {
                let isCam = acc.category.categoryType == HMAccessoryCategoryTypeIPCamera
                if isCam {
                    print("  [CAMERA] Name: \(acc.name), ID: \(acc.uniqueIdentifier)")
                    print("    Profiles Count: \(acc.cameraProfiles?.count ?? -1)")
                }
            }
        }
        print("--- End Debug Dump ---")
    }
}

// MARK: - Timeout helper

@MainActor
private func withTimeout<T>(
    seconds: TimeInterval,
    operation: @MainActor @escaping () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw HomeKitAuthError.timeout
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
