import Foundation
import HomeKit

protocol HomeKitServiceProtocol {
    func requestAuthorization() async throws
    func fetchHomes() async throws -> [HomeEntity]
    func fetchAccessories(homeID: UUID) async throws -> [CameraEntity]
    func fetchRooms(homeID: UUID) async throws -> [RoomEntity]
    func fetchCameraProfile(id: UUID) async -> HMCameraProfile?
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
final class HomeKitService: NSObject, HomeKitServiceProtocol, HMHomeManagerDelegate {

    private let manager = HMHomeManager()

    private var homesContinuation: CheckedContinuation<[HomeEntity], Error>?
    private var authContinuation: CheckedContinuation<Void, Error>?

    override init() {
        super.init()
        manager.delegate = self
    }

    // MARK: - Authorization

    func requestAuthorization() async throws {
        let status = manager.authorizationStatus
        print("HomeKitService: requestAuthorization status: \(status.rawValue)")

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
        print("HomeKitService: Fetching homes...")
        let status = manager.authorizationStatus
        print("HomeKitService: Auth status: \(status.rawValue)")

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
            print("HomeKitService: Did update homes. Count: \(manager.homes.count)")
            if let continuation = homesContinuation {
                continuation.resume(returning: mapHomes())
                homesContinuation = nil
            }
        }
    }

    nonisolated func homeManagerDidUpdateAuthorizationStatus(_ manager: HMHomeManager) {
        Task { @MainActor in
            let status = manager.authorizationStatus
            print("HomeKitService: Auth status updated: \(status.rawValue)")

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
        print("HomeKitService: fetchCameraProfile for ID: \(id)")
        for home in manager.homes {
            if let accessory = home.accessories.first(where: { $0.uniqueIdentifier == id }) {
                print("HomeKitService: Found accessory for profile: \(accessory.name)")
                let profile = accessory.cameraProfiles?.first
                print("HomeKitService: Returning profile: \(profile != nil ? "Success" : "Nil")")
                return profile
            }
        }
        print("HomeKitService: Accessory with ID \(id) NOT found in any home during profile fetch.")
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
