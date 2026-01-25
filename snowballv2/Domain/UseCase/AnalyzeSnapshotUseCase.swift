//
//  AnalyzeSnapshotUseCase.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import CoreGraphics

class AnalyzeSnapshotUseCase {
    private let analyzer: AIAnalyzerProtocol
    
    init(analyzer: AIAnalyzerProtocol) {
        self.analyzer = analyzer
    }
    
    func execute(image: CGImage) async throws -> [DetectionResult] {
        return try await analyzer.analyze(image: image)
    }
}
