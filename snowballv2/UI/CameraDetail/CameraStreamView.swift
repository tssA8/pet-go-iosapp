//
//  CameraStreamView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI
import HomeKit

struct CameraStreamView: UIViewRepresentable {
    let source: HMCameraSource

    func makeUIView(context: Context) -> HMCameraView {
        let view = HMCameraView()
        view.backgroundColor = .black
        view.cameraSource = source
        return view
    }

    func updateUIView(_ uiView: HMCameraView, context: Context) {
        if uiView.cameraSource !== source {
            uiView.cameraSource = source
        }
    }
}
