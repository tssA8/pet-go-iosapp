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
        VStack(spacing: 20) {
            // Camera Visual Section
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)
                    .frame(height: 240)
                
                if viewModel.isLoadingSnapshot {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else if let profile = viewModel.cameraProfile {
                    CameraStreamView(profile: profile)
                        .frame(height: 240)
                        .cornerRadius(12)
                } else if let image = viewModel.snapshotImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 240)
                        .cornerRadius(12)
                } else {
                    VStack {
                        Image(systemName: "video.slash")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                        Text("No Image Captured")
                            .foregroundColor(.gray)
                    }
                }
            }
            .padding(.horizontal)
            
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
