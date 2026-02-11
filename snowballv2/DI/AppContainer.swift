//
//  AppContainer.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

@MainActor
final class AppContainer: ObservableObject {
    // Services
    let homeKitService: HomeKitServiceProtocol
    let scryptedService: ScryptedServiceProtocol
    let photoLibraryService: PhotoLibraryServiceProtocol
    
    // Repositories
    let cameraRepository: CameraRepositoryProtocol
    let roomRepository: RoomRepositoryProtocol
    let homeRepository: HomeRepositoryProtocol
    
    // Use Cases
    let analyzeSnapshotUseCase: AnalyzeSnapshotUseCase
    let loadRoomsUseCase: LoadRoomsUseCase
    let loadHomesUseCase: LoadHomesUseCase
    let loadAccessoriesUseCase: LoadAccessoriesUseCase

    init() {
        // 1. Services
        let homeKit = HomeKitService()
        self.homeKitService = homeKit
        
        let scrypted = ScryptedService()
        // ⚠️ IMPORTANT: Update these values with your Scrypted server settings
        // ⚠️ IMPORTANT: Base URL is now in Secrets.swift
        scrypted.configure(baseURL: Secrets.scryptedBaseURL, token: nil)
        
        // Auto-login with credentials
        Task {
            do {
                try await scrypted.login(username: Secrets.scryptedUsername, password: Secrets.scryptedPassword)
            } catch {
                print("AppContainer: Failed to login to Scrypted: \(error)")
            }
        }
        
        self.scryptedService = scrypted
        
        self.photoLibraryService = PhotoLibraryService()
        
        // 2. Repositories
        // CameraRepository needs both services
        self.cameraRepository = CameraRepository(homeKitService: homeKit, scryptedService: scrypted)
        
        // RoomRepository needs HomeKit
        self.roomRepository = RoomRepository(service: homeKit)
        
        // HomeRepository needs HomeKit
        self.homeRepository = HomeRepository(service: homeKit)
        
        // 3. AI & Use Cases
        let analyzer = CoreMLAnalyzer()
        self.analyzeSnapshotUseCase = AnalyzeSnapshotUseCase(analyzer: analyzer)
        
        self.loadRoomsUseCase = LoadRoomsUseCase(repository: self.roomRepository)
        self.loadHomesUseCase = LoadHomesUseCase(repository: self.homeRepository)
        self.loadAccessoriesUseCase = LoadAccessoriesUseCase(repository: self.cameraRepository)
    }
    
    // MARK: - Factory Methods
    
    func makeHomeListViewModel() -> HomeListViewModel {
        HomeListViewModel(loadHomesUseCase: loadHomesUseCase)
    }
    
    func makeRoomListViewModel(home: HomeEntity) -> RoomListViewModel {
        RoomListViewModel(homeID: home.id, loadRoomsUseCase: loadRoomsUseCase, loadAccessoriesUseCase: loadAccessoriesUseCase)
    }

    func makeCameraDetailViewModel(camera: CameraEntity) -> CameraDetailViewModel {
        CameraDetailViewModel(
            camera: camera,
            analyzeSnapshotUseCase: analyzeSnapshotUseCase,
            cameraRepository: cameraRepository,
            videoRecorderService: VideoRecorderService(),
            photoLibraryService: photoLibraryService
        )
    }
}

