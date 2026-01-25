//
//  CameraDetailView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI

struct CameraDetailView: View {
    @StateObject var viewModel: CameraDetailViewModel
    
    var body: some View {
        VStack {
            // Live View Placeholder
            ZStack {
                if let profile = viewModel.cameraProfile {
                    CameraStreamView(profile: profile)
                        .frame(height: 300)
                } else {
                    Rectangle()
                        .fill(Color.black)
                        .frame(height: 300)
                    
                    Image(systemName: "video")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 50)
                        .foregroundColor(.white)
                }
            }
            
            Button(action: {
                viewModel.onAnalyzeTapped()
            }) {
                HStack {
                    if viewModel.isAnalyzing {
                        ProgressView()
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text("Analyze Snapshot (AI)")
                }
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .disabled(viewModel.isAnalyzing)
            .padding()
            
            // Results
            List(viewModel.analysisResult, id: \.label) { result in
                HStack {
                    Text(result.label)
                    Spacer()
                    Text(String(format: "%.0f%%", result.confidence * 100))
                }
            }
        }
        .navigationTitle(viewModel.camera.name)
        .onAppear {
            viewModel.onAppear()
        }
        .onDisappear {
            viewModel.onDisappear()
        }
    }
}
