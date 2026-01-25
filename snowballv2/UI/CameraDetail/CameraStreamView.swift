//
//  CameraStreamView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI
import HomeKit

struct CameraStreamView: UIViewRepresentable {
    let stream: HMCameraStream

    func makeUIView(context: Context) -> HMCameraView {
        let cameraView = HMCameraView()
        cameraView.cameraSource = stream
        return cameraView
    }

    func updateUIView(_ uiView: HMCameraView, context: Context) {
        if uiView.cameraSource != stream {
            uiView.cameraSource = stream
        }
    }
}
