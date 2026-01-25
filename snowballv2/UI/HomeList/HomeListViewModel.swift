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
    private var didLoad = false

    private let loadHomesUseCase: LoadHomesUseCase

    init(loadHomesUseCase: LoadHomesUseCase) {
        self.loadHomesUseCase = loadHomesUseCase
    }

    func onAppear() {
        guard !didLoad else {
            print("HomeListViewModel: Already loaded, skipping.")
            return
        }
        didLoad = true

        print("HomeListViewModel: onAppear called.")
        Task {
            do {
                print("HomeListViewModel: Requesting homes...")
                let fetchedHomes = try await loadHomesUseCase.execute()
                print("HomeListViewModel: Got \(fetchedHomes.count) homes. Updating UI.")
                self.homes = fetchedHomes
            } catch {
                print("HomeListViewModel: Error loading homes: \(error)")
                self.error = error.localizedDescription
            }
        }
    }
}
