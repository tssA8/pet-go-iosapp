//
//  TimelineScrollView.swift
//  snowballv2
//
//  HomeKit 風格時間軸 (重構版)
//  - 透明背景
//  - 中央橘色播放頭
//  - 事件縮圖 + 人物/寵物圖示
//

import SwiftUI

/// HomeKit-style horizontal scrollable timeline
struct TimelineScrollView: View {
    @ObservedObject var viewModel: TimelineViewModel
    let height: CGFloat
    let pixelsPerMinute: CGFloat
    
    @State private var scrollOffset: CGFloat = 0
    @State private var isDragging = false
    @GestureState private var dragOffset: CGFloat = 0
    
    // Total timeline width based on duration
    private var timelineWidth: CGFloat {
        let durationMinutes = Double(viewModel.timelineEndMs - viewModel.timelineStartMs) / 60000
        return CGFloat(durationMinutes) * pixelsPerMinute
    }
    
    // Playhead is fixed at center
    private var playheadScreenPosition: CGFloat {
        UIScreen.main.bounds.width / 2
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .center) {
                // 底部時間刻度線 (灰色虛線)
                timelineTrack
                    .offset(x: -scrollOffset)
                
                // 事件縮圖 + 圖示
                eventThumbnails
                    .offset(x: -scrollOffset)
            }
            .frame(width: geometry.size.width, height: height)
            // 中央橘色播放頭 (固定在時間軸中央)
            .overlay(
                PlayheadView(height: height)
                    .position(x: geometry.size.width / 2, y: height / 2)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .updating($dragOffset) { value, state, _ in
                        state = value.translation.width
                    }
                    .onChanged { value in
                        isDragging = true
                        viewModel.isUserScrubbing = true
                        
                        let newOffset = scrollOffset - value.translation.width / 2
                        scrollOffset = clampOffset(newOffset, in: geometry.size.width)
                        
                        let timestamp = offsetToTimestamp(scrollOffset, screenWidth: geometry.size.width)
                        viewModel.scrubbing(to: timestamp)
                    }
                    .onEnded { value in
                        isDragging = false
                        
                        let finalOffset = scrollOffset - value.translation.width / 2
                        scrollOffset = clampOffset(finalOffset, in: geometry.size.width)
                        
                        let timestamp = offsetToTimestamp(scrollOffset, screenWidth: geometry.size.width)
                        viewModel.scrubEnd(at: timestamp)
                    }
            )
            .onChange(of: viewModel.currentTimestamp) { newTimestamp in
                guard !isDragging && !viewModel.isUserScrubbing else { return }
                
                let newOffset = timestampToOffset(newTimestamp, screenWidth: geometry.size.width)
                let clampedOffset = clampOffset(newOffset, in: geometry.size.width)
                
                withAnimation(.linear(duration: 0.2)) {
                    scrollOffset = clampedOffset
                }
            }
        }
    }
    
    // MARK: - Timeline Track (底部虛線)
    
    private var timelineTrack: some View {
        Canvas { context, size in
            // 畫一條灰色虛線作為時間軸底部
            let y = size.height / 2
            
            // 虛線樣式
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: timelineWidth, y: y))
            
            context.stroke(
                path,
                with: .color(.gray.opacity(0.5)),
                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
            )
        }
        .frame(width: timelineWidth, height: height)
    }
    
    // MARK: - Event Thumbnails (事件縮圖)
    
    private var eventThumbnails: some View {
        ZStack(alignment: .leading) {
            ForEach(viewModel.blocks) { block in
                EventThumbnailView(
                    block: block,
                    timelineStartMs: viewModel.timelineStartMs,
                    pixelsPerMinute: pixelsPerMinute,
                    height: height
                )
                .onTapGesture {
                    viewModel.jumpToBlock(block)
                }
            }
        }
        .frame(width: timelineWidth, height: height)
    }
    
    // MARK: - Helpers
    
    private func clampOffset(_ offset: CGFloat, in screenWidth: CGFloat) -> CGFloat {
        let maxOffset = max(0, timelineWidth - screenWidth)
        return min(max(0, offset), maxOffset)
    }
    
    private func offsetToTimestamp(_ offset: CGFloat, screenWidth: CGFloat) -> Int {
        let centerOffset = offset + screenWidth / 2
        let minutesFromStart = centerOffset / pixelsPerMinute
        let msFromStart = Int(minutesFromStart * 60000)
        return viewModel.timelineStartMs + msFromStart
    }
    
    private func timestampToOffset(_ timestamp: Int, screenWidth: CGFloat) -> CGFloat {
        let msFromStart = timestamp - viewModel.timelineStartMs
        let minutesFromStart = CGFloat(msFromStart) / 60000
        let positionX = minutesFromStart * pixelsPerMinute
        return positionX - screenWidth / 2
    }
}

// MARK: - Event Thumbnail (事件縮圖 + 圖示)

struct EventThumbnailView: View {
    let block: TimelineBlock
    let timelineStartMs: Int
    let pixelsPerMinute: CGFloat
    let height: CGFloat
    
    private var xPosition: CGFloat {
        let minutesFromStart = Double(block.startTs - timelineStartMs) / 60000
        return CGFloat(minutesFromStart) * pixelsPerMinute
    }
    
    // 縮圖寬度 (至少 40pt，最多 80pt)
    private var thumbnailWidth: CGFloat {
        let durationMinutes = Double(block.durationMs) / 60000
        let calculatedWidth = CGFloat(durationMinutes) * pixelsPerMinute
        return min(80, max(40, calculatedWidth))
    }
    
    var body: some View {
        VStack(spacing: 2) {
            // 縮圖區域 (圓角矩形背景 + 圖示)
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(.systemGray5).opacity(0.8))
                
                // 根據 label 顯示對應圖示
                eventIcon
            }
            .frame(width: thumbnailWidth, height: height - 16)
            
            // 底部橘色菱形標記 (動態事件標記)
            if block.label == "motion" || block.label == "person" || block.label == "pet" {
                Image(systemName: "diamond.fill")
                    .font(.system(size: 8))
                    .foregroundColor(.orange)
            }
        }
        .offset(x: xPosition)
    }
    
    @ViewBuilder
    private var eventIcon: some View {
        switch block.label.lowercased() {
        case "person", "human":
            Image(systemName: "figure.stand")
                .font(.title3)
                .foregroundColor(.orange)
        case "pet", "dog", "cat", "animal":
            Image(systemName: "pawprint.fill")
                .font(.title3)
                .foregroundColor(.orange)
        default:
            // 一般錄影/動態 - 攝影機圖示
            Image(systemName: "video.fill")
                .font(.caption)
                .foregroundColor(.gray)
        }
    }
}

// MARK: - Playhead (HomeKit 風格：單純橘色垂直線)

struct PlayheadView: View {
    let height: CGFloat
    
    var body: some View {
        Rectangle()
            .fill(Color.orange)
            .frame(width: 2, height: height)
    }
}

// MARK: - Preview

#if DEBUG
struct TimelineScrollView_Previews: PreviewProvider {
    static var previews: some View {
        TimelineScrollView(
            viewModel: TimelineViewModel(cameraId: "cam1", nvrClient: NVRClient()),
            height: 60,
            pixelsPerMinute: 10
        )
        .frame(height: 80)
        .background(Color.black)
        .preferredColorScheme(.dark)
    }
}
#endif
