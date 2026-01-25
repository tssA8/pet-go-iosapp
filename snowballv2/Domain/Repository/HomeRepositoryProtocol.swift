//
//  HomeRepositoryProtocol.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

protocol HomeRepositoryProtocol {
    func requestAuthorization() async throws
    func loadHomes() async throws -> [HomeEntity]
}
