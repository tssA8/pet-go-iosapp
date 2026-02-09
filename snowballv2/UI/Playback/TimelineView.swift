//
//  TimelineView.swift
//  snowballv2
//
//  HomeKit-style 時間軸視圖 (Phase 2 redesign)
//

import SwiftUI
import AVKit

/// HomeKit-style timeline with date picker, video player, and scrubbing controls
struct TimelineView: View {
    @StateObject var viewModel: TimelineViewModel
    @Environment(\.dismiss) private var dismiss
    
    // Camera info
    var cameraName: String = "攝影機"
    
    // Timeline visual config
    private let timelineHeight: CGFloat = 50
    private let pixelsPerMinute: CGFloat = 8
    
    var body: some View {
        VStack(spacing: 0) {
            // 頂部導航列
            topNavigationBar
            
            // 日期選擇器 (與 ViewModel.selectedDate 雙向綁定)
            DatePickerStripView(selectedDate: $viewModel.selectedDate) { date in
                Task {
                    await viewModel.loadTimeline(for: date)
                }
            }
            
            // 攝影機名稱
            cameraNameLabel
            
            Spacer()
            
            // 影片播放區
            videoPlayerSection
            
            Spacer()
            
            // 底部控制區
            bottomControlSection
        }
        .background(Color.black)
        .task {
            await viewModel.loadTodayTimeline()
        }
        .onDisappear {
            viewModel.cleanup()
        }
        // ✅ 監聽 currentTimestamp 變化，自動切換日期
        // 只有拖動時才檢查跨日（播放中 currentTimestamp 會一直變）
        .onChange(of: viewModel.currentTimestamp) { newTimestamp in
            guard viewModel.isUserScrubbing else { return }
            checkDayBoundary(newTimestamp)
        }
    }
    
    // MARK: - Day Boundary Detection
    
    /// 當滑到時間軸邊界外時，自動載入前一天/後一天
    private func checkDayBoundary(_ timestamp: Int) {
        let calendar = Calendar.current
        
        // Debug: 輸出時間戳比較資訊
        let timestampDate = Date(timeIntervalSince1970: Double(timestamp) / 1000)
        let startDate = Date(timeIntervalSince1970: Double(viewModel.timelineStartMs) / 1000)
        let endDate = Date(timeIntervalSince1970: Double(viewModel.timelineEndMs) / 1000)
        
        // 只在邊界附近才輸出 debug
        if timestamp < viewModel.timelineStartMs || timestamp > viewModel.timelineEndMs {
            print("DayBoundary: timestamp=\(timestampDate), start=\(startDate), end=\(endDate)")
        }
        
        // 如果滑到時間軸開始之前（00:00 往左），載入前一天
        if timestamp < viewModel.timelineStartMs {
            print("DayBoundary: 切換到前一天")
            if let previousDay = calendar.date(byAdding: .day, value: -1, to: viewModel.selectedDate) {
                Task {
                    await viewModel.loadTimeline(for: previousDay)
                }
            }
        }
        
        // 如果滑超過時間軸結尾，載入後一天（但不能超過今天）
        if timestamp > viewModel.timelineEndMs {
            print("DayBoundary: 切換到後一天")
            if let nextDay = calendar.date(byAdding: .day, value: 1, to: viewModel.selectedDate),
               nextDay <= Date() {
                Task {
                    await viewModel.loadTimeline(for: nextDay)
                }
            }
        }
    }
    
    // MARK: - Top Navigation Bar
    
    private var topNavigationBar: some View {
        HStack {
            // 關閉按鈕
            Button {
                viewModel.cleanup()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.title3)
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(Color(.systemGray5))
                    .clipShape(Circle())
            }
            
            Spacer()
            
            // 可以加其他按鈕 (例如：截圖、設定)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Camera Name Label
    
    private var cameraNameLabel: some View {
        HStack(spacing: 6) {
            // 鋄影指示燈：只在 Live 模式顯示
            if viewModel.isLive {
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)
            }
            
            Text(cameraName)
                .font(.callout)
                .foregroundColor(.white)
        }
        .padding(.top, 8)
    }
    
    // MARK: - Video Player Section
    
    private var videoPlayerSection: some View {
        ZStack {
            Color.black
            
            // ✅ player 沒有 item 時顯示 placeholder
            if viewModel.player.currentItem == nil && viewModel.playbackState == .idle {
                placeholderView
            } else {
                VideoPlayer(player: viewModel.player)
                    .aspectRatio(16/9, contentMode: .fit)
            }
            
            // Overlay for loading/gap states
            stateOverlay
        }
        .frame(maxHeight: UIScreen.main.bounds.height * 0.45)
        .cornerRadius(12)
        .padding(.horizontal, 8)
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
                    .progressViewStyle(CircularProgressViewStyle(tint: .orange))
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
    
    // MARK: - Bottom Control Section (HomeKit Style)
    
    private var bottomControlSection: some View {
        VStack(spacing: 8) {
            // 第一行：分享 / 時間日期 / 網格按鈕
            HStack {
                // 分享按鈕
                Button(action: {}) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
                
                Spacer()
                
                // 時間 + 日期顯示
                VStack(spacing: 2) {
                    Text(formatTime(viewModel.currentTimestamp))
                        .font(.system(size: 28, weight: .medium, design: .monospaced))
                        .foregroundColor(.white)
                    
                    Text(formatWeekday(viewModel.currentTimestamp))
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                // 網格按鈕 (可以用來切換視圖)
                Button(action: {}) {
                    Image(systemName: "square.grid.2x2")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal)
            
            // 第二行：播放按鈕 / 時間軸 / 即時按鈕
            HStack(spacing: 12) {
                // 播放/暫停按鈕
                Button(action: togglePlayPause) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                }
                
                // 時間軸
                TimelineScrollView(
                    viewModel: viewModel,
                    height: timelineHeight,
                    pixelsPerMinute: pixelsPerMinute
                )
                .frame(height: timelineHeight)
                
                // 「即時」按鈕：回到 Live（不是關頁面）
                Button {
                    viewModel.returnToLive()
                } label: {
                    HStack(spacing: 4) {
                        if viewModel.isLive {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                        }
                        Text("即時")
                            .font(.callout)
                            .fontWeight(.medium)
                    }
                    .foregroundColor(viewModel.isLive ? .red : .white)
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 16)
        .background(Color(.systemGray6).opacity(0.15))
    }
    
    // MARK: - Helpers
    
    private var isPlaying: Bool {
        viewModel.player.timeControlStatus == .playing
    }
    
    private func togglePlayPause() {
        if isPlaying {
            viewModel.player.pause()
        } else {
            viewModel.player.play()
        }
    }
    
    private func formatTime(_ ms: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
    
    private func formatWeekday(_ ms: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.dateFormat = "EEEE"  // 星期六
        return formatter.string(from: date)
    }
}

// MARK: - Preview

#if DEBUG
struct TimelineView_Previews: PreviewProvider {
    static var previews: some View {
        TimelineView(
            viewModel: TimelineViewModel(cameraId: "cam1", nvrClient: NVRClient()),
            cameraName: "Brio 300"
        )
        .preferredColorScheme(.dark)
    }
}
#endif
