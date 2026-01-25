//
//  HomeListViewModel.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import SwiftUI

@MainActor
final class HomeListViewModel: ObservableObject {
    @Published var homes: [HomeEntity] = []
    @Published var error: String?

    private let loadHomesUseCase: LoadHomesUseCase

    init(loadHomesUseCase: LoadHomesUseCase) {
        self.loadHomesUseCase = loadHomesUseCase
    }

    func onAppear() {
        Task {
            do {
                homes = try await loadHomesUseCase.execute()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
