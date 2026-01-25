//
//  CameraStreamView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI
import HomeKit

struct CameraStreamView: UIViewRepresentable {
    var source: HMCameraSource?

    func makeUIView(context: Context) -> HMCameraView {
        let v = HMCameraView()
        v.cameraSource = source
        return v
    }

    func updateUIView(_ uiView: HMCameraView, context: Context) {
        if uiView.cameraSource !== source {
            uiView.cameraSource = source
        }
    }
}
