//
//  CameraDetailView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI
import AVKit

struct CameraDetailView: View {
    @StateObject var viewModel: CameraDetailViewModel
    @StateObject private var timelineViewModel: TimelineViewModel
    @StateObject private var recorder = ScryptedRecorder()
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.dismiss) var dismiss
    
    // Playback List (Floating or separate?)
    @State private var showPlaybackList = false
    
    init(viewModel: CameraDetailViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        
        let client = NVRClient()
        let cameraId = viewModel.camera.nvrCameraId ?? viewModel.camera.scryptedId ?? viewModel.camera.name.lowercased().replacingOccurrences(of: " ", with: "_")
        _timelineViewModel = StateObject(wrappedValue: TimelineViewModel(cameraId: cameraId, nvrClient: client))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Video Player Section (Live + Playback)
            ZStack {
                Color.black.edgesIgnoringSafeArea(.top)
                
                // 1. Snapshot / Placeholder (Bottom Layer)
                if let image = viewModel.snapshotImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
                
                // 2. Live Stream (Visible when Live)
                if timelineViewModel.isLive {
                    if let scryptedURL = viewModel.scryptedStreamURL {
                        ScryptedStreamView(streamURL: scryptedURL, player: $viewModel.player, isBuffering: $viewModel.isBuffering, isPlaying: true)
                    } else if let stream = viewModel.cameraStream {
                        CameraStreamView(source: stream)
                    }
                    
                    // Live Badge
                    VStack {
                        Spacer()
                        HStack {
                            Text(viewModel.isBuffering ? "BUFFERING" : "LIVE")
                                .font(.caption.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.red)
                                .foregroundColor(.white)
                                .cornerRadius(4)
                            Spacer()
                        }
                        .padding(8)
                    }
                }
                
                // 3. Timeline Playback (Visible when !Live)
                if !timelineViewModel.isLive {
                    VideoPlayer(player: timelineViewModel.player)
                        .aspectRatio(16/9, contentMode: .fit)
                        .background(Color.black)
                    
                    // Loading Indicator
                    if timelineViewModel.playbackState == .loading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(1.5)
                    }
                }
                
                // 4. Manual Record Button Overlay (Top Right)
                VStack {
                    HStack {
                        Spacer()
                        recordButton
                    }
                    Spacer()
                }
                .padding()
            }
            .frame(maxHeight: 300) // Adjust height as needed or make flexible
            
            // MARK: - Timeline Controls
            VStack(spacing: 0) {
                // Date Picker
                DatePickerStripView(selectedDate: $timelineViewModel.selectedDate) { date in
                    Task {
                        await timelineViewModel.loadTimeline(for: date)
                    }
                }
                .padding(.bottom, 8)
                
                Spacer()
                
                // Timeline Scroll + Buttons
                timelineControlSection
            }
            .background(Color(.systemBackground))
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(viewModel.camera.name)
                    .font(.headline)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                 Button(action: { showPlaybackList = true }) {
                    Image(systemName: "list.bullet")
                }
            }
        }
        .sheet(isPresented: $showPlaybackList) {
            // Keep existing list view
            PlaybackListView(
                cameraId: timelineViewModel.cameraId,
                nvrClient: NVRClient(),
                isPresented: $showPlaybackList
            )
        }
        .onAppear {
            viewModel.onAppear()
            Task {
                await timelineViewModel.loadTodayTimeline()
            }
        }
        .onDisappear {
            viewModel.onDisappear()
            timelineViewModel.cleanup()
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                // ✅ 正在回放時，不重啟 Live pipeline（避免打斷 playback）
                guard timelineViewModel.isLive else {
                    print("CameraDetailView: Skip Live restart while in Playback mode")
                    return
                }
                viewModel.onAppear()
                
            case .background:
                viewModel.onDisappear()
                
            default:
                break
            }
        }
        // ✅ 只在「使用者拖動」時才檢查 day boundary（避免播放中狂 reload）
        .onChange(of: timelineViewModel.currentTimestamp) { newTimestamp in
            guard timelineViewModel.isUserScrubbing else { return }
            checkDayBoundary(newTimestamp)
        }
    }
    
    // MARK: - Legacy Components (Record Button)
    
    private var recordButton: some View {
        Button(action: {
            if isRecordingActive {
                Task { await recorder.stopRecording() }
            } else {
                recorder.startRecording()
            }
        }) {
            Image(systemName: isRecordingActive ? "stop.circle.fill" : "record.circle")
                .font(.title)
                .foregroundColor(.red)
                .background(Color.white.clipShape(Circle()))
        }
    }
    
    private var isRecordingActive: Bool {
        if case .recording = recorder.state { return true }
        if case .stopping = recorder.state { return true }
        return false
    }
    
    // MARK: - Timeline Control Section
    
    private var timelineControlSection: some View {
        VStack(spacing: 8) {
            // Live Status & Time
            HStack {
                // Share Button (Left)
                Button(action: {
                    // TODO: Implement Clip/Share
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                }
                
                Spacer()
                
                // Current Time Display
                VStack(spacing: 2) {
                    Text(formatTime(timelineViewModel.currentTimestamp))
                        .font(.title2.monospacedDigit())
                        .fontWeight(.medium)
                    
                    Text(formatWeekday(timelineViewModel.currentTimestamp))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Live Button (Right) - Only active if not live
                Button(action: {
                    timelineViewModel.returnToLive()
                }) {
                    Text("即時") // LIVE
                        .font(.subheadline.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(timelineViewModel.isLive ? Color.orange : Color(.systemGray5))
                        .foregroundColor(timelineViewModel.isLive ? .white : .primary)
                        .cornerRadius(16)
                }
                .disabled(timelineViewModel.isLive)
            }
            .padding(.horizontal)
            
            // Timeline Scroller
            TimelineScrollView(
                viewModel: timelineViewModel,
                height: 80,
                pixelsPerMinute: 8
            )
            .frame(height: 80)
        }
        .padding(.bottom, 20)
    }
    
    // MARK: - Helpers
    
    private func formatTime(_ timestamp: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(timestamp) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
    
    private func formatWeekday(_ timestamp: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(timestamp) / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.dateFormat = "EEEE" // 星期幾
        return formatter.string(from: date)
    }
    
    private func checkDayBoundary(_ timestamp: Int) {
        // ... (Keep existing logic from TimelineView, adapted for Embedded)
        let calendar = Calendar.current
        
        // Future restriction logic is now in ViewModel, but day switching is here
        if timestamp < timelineViewModel.timelineStartMs {
             if let previousDay = calendar.date(byAdding: .day, value: -1, to: timelineViewModel.selectedDate) {
                Task { await timelineViewModel.loadTimeline(for: previousDay) }
            }
        }
        
        if timestamp > timelineViewModel.timelineEndMs {
             if let nextDay = calendar.date(byAdding: .day, value: 1, to: timelineViewModel.selectedDate),
               nextDay <= Date() {
                Task { await timelineViewModel.loadTimeline(for: nextDay) }
            }
        }
    }
}
