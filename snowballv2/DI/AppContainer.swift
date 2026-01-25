//
//  AppContainer.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

final class AppContainer {
    // Services
    lazy var homeKitService: HomeKitServiceProtocol = HomeKitService()
    
    // Repositories
    lazy var homeRepository: HomeRepositoryProtocol = HomeRepository(service: homeKitService)
    
    // UseCases
    lazy var loadHomesUseCase = LoadHomesUseCase(repository: homeRepository)

    // AI
    lazy var aiAnalyzer: AIAnalyzerProtocol = CoreMLAnalyzer()
    lazy var analyzeSnapshotUseCase = AnalyzeSnapshotUseCase(analyzer: aiAnalyzer)

    // Camera
    lazy var cameraRepository: CameraRepositoryProtocol = CameraRepository(service: homeKitService)
    lazy var loadAccessoriesUseCase = LoadAccessoriesUseCase(repository: cameraRepository)
    
    // Room
    lazy var roomRepository: RoomRepositoryProtocol = RoomRepository(service: homeKitService)
    lazy var loadRoomsUseCase = LoadRoomsUseCase(repository: roomRepository)
    
    // ViewModel Factories
    @MainActor
    func makeHomeListViewModel() -> HomeListViewModel {
        HomeListViewModel(loadHomesUseCase: loadHomesUseCase)
    }
    
    @MainActor
    func makeRoomListViewModel(homeID: UUID) -> RoomListViewModel {
        RoomListViewModel(
            homeID: homeID,
            loadRoomsUseCase: loadRoomsUseCase,
            loadAccessoriesUseCase: loadAccessoriesUseCase
        )
    }
    
    @MainActor
    func makeCameraDetailViewModel(camera: CameraEntity) -> CameraDetailViewModel {
        CameraDetailViewModel(
            camera: camera,
            analyzeSnapshotUseCase: analyzeSnapshotUseCase,
            cameraRepository: cameraRepository
        )
    }
}
