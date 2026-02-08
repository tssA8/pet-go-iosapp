//
//  CameraDetailView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI

struct CameraDetailView: View {
    @StateObject var viewModel: CameraDetailViewModel
    @StateObject private var recorder = ScryptedRecorder()
    @Environment(\.scenePhase) var scenePhase
    
    // Playback
    @State private var showPlaybackList = false
    @State private var showTimeline = false
    private let nvrClient = NVRClient()
    
    var body: some View {
        VStack(spacing: 20) {
            // Camera Visual Section
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)
                    .frame(height: 300)
                
                // Priority: Scrypted stream > HomeKit stream > Snapshot > Placeholder
                if let scryptedURL = viewModel.scryptedStreamURL {
                    ZStack {
                        ScryptedStreamView(streamURL: scryptedURL, player: $viewModel.player, isBuffering: $viewModel.isBuffering, isPlaying: !(showPlaybackList || showTimeline))
                            .frame(height: 300)
                            .cornerRadius(12)
                        
                        if viewModel.isBuffering {
                            ZStack {
                                Color.black.opacity(0.4)
                                    .cornerRadius(12)
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(1.5)
                            }
                        }
                    }
                    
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
                            
                            // Record Button (ffmpeg-kit)
                            recordButton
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
                            
                            // Record Button (ffmpeg-kit)
                            recordButton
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
            
            // MARK: - Playback Section
            HStack(spacing: 12) {
                // Existing recordings list
                Button(action: {
                    showPlaybackList = true
                }) {
                    HStack {
                        Image(systemName: "list.bullet")
                        Text("列表")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .foregroundColor(.primary)
                    .cornerRadius(10)
                }
                
                // NEW: HomeKit-style Timeline
                Button(action: {
                    showTimeline = true
                }) {
                    HStack {
                        Image(systemName: "timeline.selection")
                        Text("時間軸")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
                }
            }
            .padding(.horizontal)
            
            // Results
            List(viewModel.analysisResult, id: \.label) { result in
                HStack {
                    Text(result.label)
                    Spacer()
                    Text(String(format: "%.0f%%", result.confidence * 100))
                }
            }
        }
        .sheet(isPresented: $showPlaybackList) {
            // Pass NVR camera ID for recordings API
            PlaybackListView(
                cameraId: viewModel.camera.nvrCameraId ?? viewModel.camera.scryptedId ?? viewModel.camera.name.lowercased().replacingOccurrences(of: " ", with: "_"),
                nvrClient: nvrClient,
                isPresented: $showPlaybackList
            )
        }
        .sheet(isPresented: $showTimeline) {
            TimelineView(
                viewModel: TimelineViewModel(
                    cameraId: viewModel.camera.nvrCameraId ?? viewModel.camera.scryptedId ?? viewModel.camera.name.lowercased().replacingOccurrences(of: " ", with: "_"),
                    nvrClient: nvrClient
                ),
                cameraName: viewModel.camera.name
            )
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
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                print("CameraDetailView: App active, restarting stream")
                viewModel.onAppear()
            case .background:
                print("CameraDetailView: App background, stopping stream")
                viewModel.onDisappear()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }
    
    // MARK: - Record Button (ffmpeg-kit)
    
    private var recordButton: some View {
        Button(action: {
            if isRecordingActive {
                Task { await recorder.stopRecording() }
            } else {
                recorder.startRecording()
            }
        }) {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 44, height: 44)
                
                Image(systemName: isRecordingActive ? "stop.circle.fill" : "record.circle")
                    .font(.system(size: 40))
                    .foregroundColor(.red)
            }
        }
        .overlay(recordingStatusOverlay)
    }
    
    private var isRecordingActive: Bool {
        if case .recording = recorder.state { return true }
        if case .stopping = recorder.state { return true }
        return false
    }
    
    @ViewBuilder
    private var recordingStatusOverlay: some View {
        switch recorder.state {
        case .recording:
            Text("REC")
                .font(.caption2.bold())
                .foregroundColor(.white)
                .padding(4)
                .background(Color.red)
                .cornerRadius(4)
                .offset(y: 28)
        case .stopping:
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(0.6)
                .offset(y: 28)
        case .failed(let msg):
            Text("!")
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(6)
                .background(Color.orange)
                .clipShape(Circle())
                .offset(y: 28)
                .onAppear {
                    viewModel.error = msg
                }
        case .idle:
            EmptyView()
        }
    }
}

struct AlertItem: Identifiable {
    var id = UUID()
    var message: String
}
