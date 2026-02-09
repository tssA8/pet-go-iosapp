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
    @Environment(\.colorScheme) var colorScheme
    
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
                    if isPlaybackLoadingOrDownloading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(1.5)
                    } else if case .gap = timelineViewModel.playbackState {
                         VStack(spacing: 8) {
                            Image(systemName: "video.slash")
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                            Text("此時間沒有錄影")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .background(Color.black.opacity(0.6).padding(20).cornerRadius(10))
                    } else if case .error(let msg) = timelineViewModel.playbackState {
                         VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.largeTitle)
                                .foregroundColor(.red)
                            Text(msg)
                                .font(.caption)
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                        .background(Color.black.opacity(0.8).cornerRadius(8))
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
                // 1. Date Picker Strip (Only if NVR supported)
                if viewModel.camera.nvrCameraId != nil || viewModel.camera.scryptedId != nil {
                    DatePickerStripView(selectedDate: $timelineViewModel.selectedDate) { date in
                        Task {
                            await timelineViewModel.loadTimeline(for: date)
                        }
                    }
                    .padding(.bottom, 8)
                }
                
                Spacer()
                
                // 2. Central Time Header (HomeKit Style)
                if viewModel.camera.nvrCameraId != nil || viewModel.camera.scryptedId != nil {
                    timeHeader
                }
                
                Spacer()
                
                // 3. Timeline Scroll + Buttons
                timelineControlSection
            }
            .background(Color(.systemBackground))
        }
        .navigationBarBackButtonHidden(true) // Hide default back button for custom tiny one
        .toolbar {
            // Left: Tiny Back Button
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.primary)
                }
            }
            
            // Center: Camera Name
            ToolbarItem(placement: .principal) {
                Text(viewModel.camera.name)
                    .font(.headline)
            }
            
            // Right: Recording Indicator (Live Only) OR Playback List
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack {
                    if timelineViewModel.isLive {
                        Button(action: {
                            if isRecordingActive {
                                Task { await recorder.stopRecording() }
                            } else {
                                recorder.startRecording()
                            }
                        }) {
                            Image(systemName: isRecordingActive ? "stop.circle.fill" : "record.circle")
                                .font(.title3)
                                .foregroundColor(.red)
                        }
                    }
                    
                    Button(action: { showPlaybackList = true }) {
                        Image(systemName: "list.bullet")
                            .font(.body)
                            .foregroundColor(.primary)
                    }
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
            if (viewModel.camera.nvrCameraId != nil || viewModel.camera.scryptedId != nil) && timelineViewModel.blocks.isEmpty {
                 print("CameraDetailView: Initial timeline load")
                Task {
                    await timelineViewModel.loadTodayTimeline()
                }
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
    
    // MARK: - Time Header
    
    private var timeHeader: some View {
        VStack(spacing: 4) {
             Text(formatTime(timelineViewModel.currentTimestamp))
                .font(.system(size: 34, weight: .regular, design: .default)) // Big time
                .monospacedDigit()
            
            Text(formatFullDate(timelineViewModel.currentTimestamp))
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Timeline Control Section
    
    private var timelineControlSection: some View {
        VStack(spacing: 8) {
            // If NO NVR support, show simple Live status
            if viewModel.camera.nvrCameraId == nil && viewModel.camera.scryptedId == nil {
                HStack {
                    Spacer()
                    Image(systemName: "livephoto")
                        .foregroundColor(.orange)
                    Text("Live Stream")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding()
                Spacer()
            } else {
                // Controls Row: [Play/Pause] [Timeline] [Live]
                HStack(spacing: 12) {
                    // 1. Play/Pause Button (Fixed Left)
                    Button(action: togglePlayPause) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                    }
                    
                    // 2. Timeline Scroller
                    TimelineScrollView(
                        viewModel: timelineViewModel,
                        height: 60,
                        pixelsPerMinute: 8
                    )
                    .frame(height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    
                    // 3. Live Button (Right)
                    Button(action: {
                        timelineViewModel.returnToLive()
                    }) {
                        HStack(spacing: 4) {
                            if timelineViewModel.isLive {
                                Circle().fill(Color.gray).frame(width: 6, height: 6)
                                Text("LIVE")
                                    .font(.caption.bold())
                                    .foregroundColor(.gray)
                            } else {
                                Text("● 即時")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.orange)
                            }
                        }
                        .frame(width: 60, height: 44)
                        .background(Color(.systemGray6).opacity(0.5)) // Light background
                        .cornerRadius(22)
                    }
                    .disabled(timelineViewModel.isLive)
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 20)
    }
    
    // MARK: - Helpers
    
    private var isPlaying: Bool {
        timelineViewModel.player.timeControlStatus == .playing
    }
    
    private func togglePlayPause() {
        if isPlaying {
            timelineViewModel.player.pause()
        } else {
            timelineViewModel.player.play()
        }
    }
    
    // MARK: - Helpers
    
    private var isPlaybackLoadingOrDownloading: Bool {
        if case .loading = timelineViewModel.playbackState { return true }
        if case .downloading = timelineViewModel.playbackState { return true }
        return false
    }
    
    private func formatTime(_ timestamp: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(timestamp) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
    
    private func formatFullDate(_ timestamp: Int) -> String {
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
