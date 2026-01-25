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
    
    // Repositories
    let homeRepository: HomeRepositoryProtocol
    let cameraRepository: CameraRepositoryProtocol
    let roomRepository: RoomRepositoryProtocol
    
    // UseCases
    let loadHomesUseCase: LoadHomesUseCase
    let loadAccessoriesUseCase: LoadAccessoriesUseCase
    let loadRoomsUseCase: LoadRoomsUseCase
    
    // AI
    let aiAnalyzer: AIAnalyzerProtocol
    let analyzeSnapshotUseCase: AnalyzeSnapshotUseCase

    init() {
        let service = HomeKitService()
        self.homeKitService = service
        
        let homeRepo = HomeRepository(service: service)
        self.homeRepository = homeRepo
        self.loadHomesUseCase = LoadHomesUseCase(repository: homeRepo)
        
        let cameraRepo = CameraRepository(service: service)
        self.cameraRepository = cameraRepo
        self.loadAccessoriesUseCase = LoadAccessoriesUseCase(repository: cameraRepo)
        
        let roomRepo = RoomRepository(service: service)
        self.roomRepository = roomRepo
        self.loadRoomsUseCase = LoadRoomsUseCase(repository: roomRepo)
        
        let ai = CoreMLAnalyzer()
        self.aiAnalyzer = ai
        self.analyzeSnapshotUseCase = AnalyzeSnapshotUseCase(analyzer: ai)
    }
    
    // ViewModel Factories
    func makeHomeListViewModel() -> HomeListViewModel {
        HomeListViewModel(loadHomesUseCase: loadHomesUseCase)
    }
    
    func makeRoomListViewModel(homeID: UUID) -> RoomListViewModel {
        RoomListViewModel(
            homeID: homeID,
            loadRoomsUseCase: loadRoomsUseCase,
            loadAccessoriesUseCase: loadAccessoriesUseCase
        )
    }
    
    func makeCameraDetailViewModel(camera: CameraEntity) -> CameraDetailViewModel {
        CameraDetailViewModel(
            camera: camera,
            analyzeSnapshotUseCase: analyzeSnapshotUseCase,
            cameraRepository: cameraRepository
        )
    }
}
