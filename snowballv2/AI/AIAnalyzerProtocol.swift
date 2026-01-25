//
//  AIAnalyzerProtocol.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation
import CoreGraphics

// Simple result struct
struct DetectionResult {
    let label: String
    let confidence: Float
    let boundingBox: CGRect
}

protocol AIAnalyzerProtocol {
    func analyze(image: CGImage) async throws -> [DetectionResult]
}
