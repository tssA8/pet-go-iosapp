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
        cameraView.cameraProfile = profile
        return cameraView
    }

    func updateUIView(_ uiView: HMCameraView, context: Context) {
        if uiView.cameraProfile != profile {
            uiView.cameraProfile = profile
        }
    }
}
