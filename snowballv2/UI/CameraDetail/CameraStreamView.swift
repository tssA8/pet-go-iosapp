//
//  CameraStreamView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI
import HomeKit

struct CameraStreamView: UIViewRepresentable {
    let profile: HMCameraProfile

    func makeUIView(context: Context) -> HMCameraView {
        let cameraView = HMCameraView()
        cameraView.cameraSource = profile.streamControl?.cameraStream
        return cameraView
    }

    func updateUIView(_ uiView: HMCameraView, context: Context) {
        // Update stream if needed, though usually the profile doesn't change instance often.
        if uiView.cameraSource != profile.streamControl?.cameraStream {
            uiView.cameraSource = profile.streamControl?.cameraStream
        }
    }
}
