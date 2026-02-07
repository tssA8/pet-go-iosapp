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
    private weak var inflightSnapshotControl: HMCameraSnapshotControl?

    override init() {
        super.init()
        print("HomeKitService[\(instanceID)]: INIT")
        manager.delegate = self
    }

    // MARK: - Authorization

    func requestAuthorization() async throws {
        let status = manager.authorizationStatus
        print("HomeKitService[\(instanceID)]: requestAuthorization status: \(status.rawValue)")

        if status.contains(.authorized) { return }

        if status.contains(.determined) && !status.contains(.authorized) {
            throw HomeKitAuthError.deniedOrRestricted
        }

        try await withTimeout(seconds: 10) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if self.authContinuation != nil {
                    self.authContinuation?.resume(throwing: CancellationError())
                }
                self.authContinuation = continuation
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
            return mapHomes()
        }

        return try await withTimeout(seconds: 10) {
            return try await withCheckedThrowingContinuation { continuation in
                if self.homesContinuation != nil {
                    self.homesContinuation?.resume(throwing: CancellationError())
                }
                self.homesContinuation = continuation
            }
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
            if status.contains(.authorized) {
                authContinuation?.resume()
                authContinuation = nil
            } else if status.contains(.determined) && !status.contains(.authorized) {
                authContinuation?.resume(throwing: HomeKitAuthError.deniedOrRestricted)
                authContinuation = nil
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
            .map { CameraEntity(id: $0.uniqueIdentifier, name: $0.name, roomID: $0.room?.uniqueIdentifier) }
    }

    func fetchRooms(homeID: UUID) async throws -> [RoomEntity] {
        guard let home = manager.homes.first(where: { $0.uniqueIdentifier == homeID }) else { return [] }
        return home.rooms.map { RoomEntity(id: $0.uniqueIdentifier, name: $0.name) }
    }

    func fetchCameraProfile(id: UUID) async -> HMCameraProfile? {
        for attempt in 1...5 {
            for home in manager.homes {
                if let accessory = home.accessories.first(where: { $0.uniqueIdentifier == id }) {
                    if let profile = accessory.cameraProfiles?.first {
                        return profile
                    }
                }
            }
            if attempt < 5 {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        return nil
    }

    // MARK: - Snapshot (delegate + continuation)

    private var snapshotInFlight: SnapshotInFlight?

    private struct SnapshotInFlight {
        let cameraID: UUID
        weak var control: HMCameraSnapshotControl?
        let continuation: CheckedContinuation<HMCameraSnapshot?, Error>
        let startedAt: Date
        var isFinished: Bool = false
    }

    func takeSnapshot(cameraID: UUID) async throws -> Data? {
        print("HomeKitService[\(instanceID)]: takeSnapshot for camera: \(cameraID)")

        guard let profile = await fetchCameraProfile(id: cameraID),
              let snapshotControl = profile.snapshotControl else {
            print("HomeKitService[\(instanceID)]: No profile or snapshotControl found.")
            return nil
        }

        // 1) Cancel previous inflight if any
        if let inflight = snapshotInFlight, !inflight.isFinished {
            print("HomeKitService[\(instanceID)]: Cancelling previous snapshot in-flight")
            snapshotInFlight?.isFinished = true
            inflight.continuation.resume(throwing: CancellationError())
            snapshotInFlight = nil
        }

        // 2) Set delegate
        snapshotControl.delegate = self

        // 3) Use timeout to prevent hanging
        let snapshot: HMCameraSnapshot? = try await withTimeout(seconds: 10) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HMCameraSnapshot?, Error>) in
                self.snapshotInFlight = SnapshotInFlight(
                    cameraID: cameraID,
                    control: snapshotControl,
                    continuation: continuation,
                    startedAt: Date(),
                    isFinished: false
                )

                print("HomeKitService[\(self.instanceID)]: calling snapshotControl.takeSnapshot()")
                snapshotControl.takeSnapshot()
            }
        }

        // 4) Extract data
        guard let snapshot = snapshot else { return nil }
        let data = extractJPEGData(from: snapshot)
        print("HomeKitService[\(instanceID)]: takeSnapshot success. data size: \(data?.count ?? -1)")
        return data
    }

    // MARK: - HMCameraSnapshotControlDelegate

    nonisolated func cameraSnapshotControlDidUpdateMostRecentSnapshot(_ cameraSnapshotControl: HMCameraSnapshotControl) {
        Task { @MainActor in
            guard var inflight = self.snapshotInFlight,
                  !inflight.isFinished,
                  inflight.control === cameraSnapshotControl else { return }

            print("HomeKitService[\(instanceID)]: ✅ mostRecentSnapshot updated")

            if let snapshot = cameraSnapshotControl.mostRecentSnapshot {
                inflight.isFinished = true
                self.snapshotInFlight?.isFinished = true
                self.snapshotInFlight = nil
                inflight.continuation.resume(returning: snapshot)
            }
        }
    }

    nonisolated func cameraSnapshotControl(_ cameraSnapshotControl: HMCameraSnapshotControl,
                                           didTake snapshot: HMCameraSnapshot?,
                                           error: Error?) {
        Task { @MainActor in
            guard var inflight = self.snapshotInFlight,
                  !inflight.isFinished,
                  inflight.control === cameraSnapshotControl else { return }

            print("HomeKitService[\(instanceID)]: ✅ didTake called. error=\(String(describing: error)) snapshot=\(snapshot != nil)")

            inflight.isFinished = true
            self.snapshotInFlight?.isFinished = true
            self.snapshotInFlight = nil

            if let error = error {
                inflight.continuation.resume(throwing: error)
            } else {
                inflight.continuation.resume(returning: snapshot)
            }
        }
    }

    private func extractJPEGData(from snapshot: HMCameraSnapshot) -> Data? {
        print("HomeKitService[\(instanceID)]: snapshot type=\(type(of: snapshot))")
        
        // Debug Mirror dump to see hidden properties
        let m = Mirror(reflecting: snapshot)
        print("HomeKitService[\(instanceID)]: Snapshot Mirror children:")
        for c in m.children {
            print(" - \(c.label ?? "nil"): \(type(of: c.value))")
            if let data = c.value as? Data {
                print("   -> found Data(\(data.count)) bytes via Mirror scan")
            }
        }

        // Use KVC to try common keys (HMCameraSnapshot data varies by iOS version)
        let anySnapshot = snapshot as AnyObject
        
        if let data = anySnapshot.value(forKey: "jpegData") as? Data { return data }
        if let data = anySnapshot.value(forKey: "imageData") as? Data { return data }
        if let url = anySnapshot.value(forKey: "imageFileURL") as? URL { return try? Data(contentsOf: url) }
        if let url = anySnapshot.value(forKey: "fileURL") as? URL { return try? Data(contentsOf: url) }
        if let img = anySnapshot.value(forKey: "image") as? UIImage { return img.jpegData(compressionQuality: 0.9) }
        
        print("HomeKitService[\(instanceID)]: ⚠️ No data found via standard KVC keys.")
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
