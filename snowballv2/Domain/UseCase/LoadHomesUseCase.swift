//
//  LoadHomesUseCase.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

class LoadHomesUseCase {
    private let repository: HomeRepositoryProtocol

    init(repository: HomeRepositoryProtocol) {
        self.repository = repository
    }

    func execute() async throws -> [HomeEntity] {
        // Request authorization first, or assume it's handled? 
        // User logic: onAppear -> fetch. 
        // Usually we might want to ensure auth genericly, but let's follow the simple flow.
        try await repository.requestAuthorization()
        return try await repository.loadHomes()
    }
}
