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
                    .frame(height: 300)
                
                // Priority: Scrypted stream > HomeKit stream > Snapshot > Placeholder
                if let scryptedURL = viewModel.scryptedStreamURL {
                    ScryptedStreamView(streamURL: scryptedURL, player: $viewModel.player)
                        .frame(height: 300)
                        .cornerRadius(12)
                    
                    // LIVE badge (Scrypted)
                    VStack {
                        HStack {
                            Text("🔴 SCRYPTED LIVE")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.6))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                            Spacer()
                            
                            // Record Button
                            Button(action: {
                                viewModel.toggleRecording()
                            }) {
                                Image(systemName: viewModel.isRecording ? "stop.circle.fill" : "record.circle")
                                    .font(.system(size: 40))
                                    .foregroundColor(.red)
                                    .background(Color.white.clipShape(Circle()))
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    
                } else if let stream = viewModel.cameraStream {
                    CameraStreamView(source: stream)
                        .frame(height: 300)
                        .cornerRadius(12)
                    
                    // LIVE badge (HomeKit)
                    VStack {
                        HStack {
                            Text("🔴 LIVE")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.6))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                            Spacer()
                        }
                        Spacer()
                    }
                    .padding(12)
                    
                } else if viewModel.isLoadingSnapshot {
                    // ... (keep existing)
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    
                } else if let image = viewModel.snapshotImage {
                    // ... (keep existing)
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 300)
                        .cornerRadius(12)
                    
                    // Snapshot badge
                    VStack {
                        HStack {
                            Text("📸 SNAPSHOT")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.6))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                            Spacer()
                        }
                        Spacer()
                    }
                    .padding(12)
                    
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                        Text("Connecting Camera...")
                            .foregroundColor(.gray)
                    }
                }
            }
            .padding(.horizontal)
            
            // Analyze Button
            // ... (keep existing)
            Button(action: {
                viewModel.onAnalyzeTapped()
            }) {
                HStack {
                    if viewModel.isAnalyzing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .padding(.trailing, 8)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text("Analyze Snapshot (AI)")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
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
        .alert(item: Binding<AlertItem?>(
            get: { viewModel.error.map { AlertItem(message: $0) } },
            set: { _ in viewModel.error = nil }
        )) { item in
            Alert(title: Text("Error"), message: Text(item.message), dismissButton: .default(Text("OK")))
        }
    }
}

struct AlertItem: Identifiable {
    var id = UUID()
    var message: String
}
