//
//  TimelineView.swift
//  snowballv2
//
//  HomeKit-style 時間軸視圖
//

import SwiftUI
import AVKit

/// HomeKit-style timeline with blocks, playhead, and video player
struct TimelineView: View {
    @StateObject var viewModel: TimelineViewModel
    @Environment(\.dismiss) private var dismiss
    
    // Timeline visual config
    private let timelineHeight: CGFloat = 60
    private let pixelsPerMinute: CGFloat = 10 // Scale: 1 minute = 10 points
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Video Player
                videoPlayerSection
                
                // Timeline Control
                timelineSection
                
                // Status Bar
                statusBar
            }
            .background(Color.black)
            .navigationTitle("時間軸回放")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") {
                        viewModel.cleanup()
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .task {
            await viewModel.loadTodayTimeline()
        }
        .onDisappear {
            viewModel.cleanup()
        }
    }
    
    // MARK: - Video Player Section
    
    private var videoPlayerSection: some View {
        ZStack {
            Color.black
            
            if let player = viewModel.player {
                VideoPlayer(player: player)
                    .aspectRatio(16/9, contentMode: .fit)
            } else {
                placeholderView
            }
            
            // Overlay for loading/gap states
            stateOverlay
        }
        .frame(maxHeight: UIScreen.main.bounds.height * 0.4)
    }
    
    private var placeholderView: some View {
        VStack(spacing: 12) {
            Image(systemName: "play.rectangle")
                .font(.system(size: 48))
                .foregroundColor(.gray)
            Text("拖動時間軸開始播放")
                .font(.callout)
                .foregroundColor(.gray)
        }
    }
    
    @ViewBuilder
    private var stateOverlay: some View {
        switch viewModel.playbackState {
        case .loading:
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
        case .downloading(let progress):
            VStack(spacing: 8) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                Text(progress)
                    .font(.callout)
            }
            .foregroundColor(.white)
            .padding()
            .background(Color.black.opacity(0.7))
            .cornerRadius(12)
        case .gap:
            VStack(spacing: 8) {
                Image(systemName: "video.slash")
                    .font(.title)
                Text("此時間無錄影")
                    .font(.callout)
            }
            .foregroundColor(.orange)
            .padding()
            .background(Color.black.opacity(0.7))
            .cornerRadius(12)
        case .error(let msg):
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title)
                Text(msg)
                    .font(.callout)
                    .multilineTextAlignment(.center)
            }
            .foregroundColor(.red)
            .padding()
            .background(Color.black.opacity(0.7))
            .cornerRadius(12)
        default:
            EmptyView()
        }
    }
    
    // MARK: - Timeline Section
    
    private var timelineSection: some View {
        VStack(spacing: 0) {
            // Current time label
            currentTimeLabel
            
            // Timeline with blocks and playhead
            TimelineScrollView(
                viewModel: viewModel,
                height: timelineHeight,
                pixelsPerMinute: pixelsPerMinute
            )
            .frame(height: timelineHeight + 30) // Extra for ruler
        }
        .padding(.vertical, 12)
        .background(Color(.systemGray6).opacity(0.3))
    }
    
    private var currentTimeLabel: some View {
        Text(formatTimestamp(viewModel.currentTimestamp))
            .font(.system(.title2, design: .monospaced))
            .fontWeight(.medium)
            .foregroundColor(.white)
            .padding(.bottom, 8)
    }
    
    // MARK: - Status Bar
    
    private var statusBar: some View {
        HStack {
            // Loading indicator for blocks
            if viewModel.isLoadingBlocks {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .gray))
                    .scaleEffect(0.8)
                Text("載入中...")
                    .font(.caption)
                    .foregroundColor(.gray)
            } else {
                Text("\(viewModel.blocks.count) 個錄影片段")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Play/Pause button
            if viewModel.player != nil {
                Button(action: togglePlayPause) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.8))
    }
    
    // MARK: - Helpers
    
    private var isPlaying: Bool {
        viewModel.player?.timeControlStatus == .playing
    }
    
    private func togglePlayPause() {
        if isPlaying {
            viewModel.player?.pause()
        } else {
            viewModel.player?.play()
        }
    }
    
    private func formatTimestamp(_ ms: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

// MARK: - Preview

#if DEBUG
struct TimelineView_Previews: PreviewProvider {
    static var previews: some View {
        TimelineView(viewModel: TimelineViewModel(cameraId: "cam1", nvrClient: NVRClient()))
            .preferredColorScheme(.dark)
    }
}
#endif
