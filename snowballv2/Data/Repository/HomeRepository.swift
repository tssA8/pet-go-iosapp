//
//  HomeRepository.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class HomeRepository: HomeRepositoryProtocol {
    private let service: HomeKitServiceProtocol

    init(service: HomeKitServiceProtocol) {
        self.service = service
    }

    func requestAuthorization() async throws {
        try await service.requestAuthorization()
    }

    func loadHomes() async throws -> [HomeEntity] {
        try await service.fetchHomes()
    }
}
