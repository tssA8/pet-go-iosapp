//
//  CameraEntity.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import Foundation

/// Represents the source of a camera stream
enum CameraSource: Equatable {
    case homeKit
    case scrypted
    case rtsp(url: String)  // Direct RTSP stream URL
}

struct CameraEntity: Identifiable, Equatable {
    let id: UUID
    let name: String
    let roomID: UUID?
    let scryptedId: String?      // Scrypted device ID (nil for HomeKit-only cameras)
    let nvrCameraId: String?     // NVR camera ID for recordings API (e.g. "cam1")
    let source: CameraSource     // Where to get the stream from
    
    /// Convenience initializer for HomeKit cameras (backwards compatible)
    init(id: UUID, name: String, roomID: UUID?) {
        self.id = id
        self.name = name
        self.roomID = roomID
        self.scryptedId = nil
        self.nvrCameraId = nil
        self.source = .homeKit
    }
    
    /// Full initializer for Scrypted or mixed sources
    init(id: UUID, name: String, roomID: UUID?, scryptedId: String?, nvrCameraId: String? = nil, source: CameraSource) {
        self.id = id
        self.name = name
        self.roomID = roomID
        self.scryptedId = scryptedId
        self.nvrCameraId = nvrCameraId
        self.source = source
    }
    
    /// Convenience initializer for RTSP-only cameras (with optional NVR camera ID)
    static func rtspCamera(name: String, url: String, roomID: UUID? = nil, nvrCameraId: String? = nil) -> CameraEntity {
        CameraEntity(
            id: UUID(),
            name: name,
            roomID: roomID,
            scryptedId: nil,
            nvrCameraId: nvrCameraId,
            source: .rtsp(url: url)
        )
    }
}
