//
//  CameraEntity.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

struct CameraEntity: Identifiable {
    let id: UUID
    let name: String
    let roomID: UUID?
    // Access to underlying HomeKit accessory/profile might be needed in Data layer, 
    // but in Domain we keep it pure.
}
