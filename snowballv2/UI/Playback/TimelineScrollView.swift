//
//  TimelineScrollView.swift
//  snowballv2
//
//  可滑動的時間軸 (含錄影區塊 + Playhead)
//

import SwiftUI

/// Horizontal scrollable timeline with recording blocks and playhead
struct TimelineScrollView: View {
    @ObservedObject var viewModel: TimelineViewModel
    let height: CGFloat
    let pixelsPerMinute: CGFloat
    
    @State private var scrollOffset: CGFloat = 0
    @State private var isDragging = false
    @GestureState private var dragOffset: CGFloat = 0
    
    // Calculate total timeline width
    private var timelineWidth: CGFloat {
        let durationMinutes = Double(viewModel.timelineEndMs - viewModel.timelineStartMs) / 60000
        return CGFloat(durationMinutes) * pixelsPerMinute
    }
    
    // Playhead position (center of screen maps to currentTimestamp)
    private var playheadScreenPosition: CGFloat {
        UIScreen.main.bounds.width / 2
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                // Timeline Ruler (time labels)
                TimelineRulerView(
                    startMs: viewModel.timelineStartMs,
                    endMs: viewModel.timelineEndMs,
                    pixelsPerMinute: pixelsPerMinute
                )
                .offset(x: -scrollOffset)
                
                // Recording Blocks
                TimelineBlocksView(
                    blocks: viewModel.blocks,
                    timelineStartMs: viewModel.timelineStartMs,
                    pixelsPerMinute: pixelsPerMinute,
                    height: height
                ) { block in
                    viewModel.jumpToBlock(block)
                }
                .offset(x: -scrollOffset, y: 20)
                
                // Playhead (fixed at center)
                PlayheadView(height: height + 20)
                    .position(x: playheadScreenPosition, y: (height + 20) / 2)
            }
            .frame(width: geometry.size.width, height: height + 20)
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .updating($dragOffset) { value, state, _ in
                        state = value.translation.width
                    }
                    .onChanged { value in
                        isDragging = true
                        viewModel.isUserScrubbing = true  // ✅ 告知 ViewModel 正在拖
                        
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
            // ✅ 當播放時，自動捲動時間軸跟隨 currentTimestamp
            .onChange(of: viewModel.currentTimestamp) { newTimestamp in
                // 只有在「沒有拖拉」時才自動捲動
                guard !isDragging && !viewModel.isUserScrubbing else { return }
                
                let newOffset = timestampToOffset(newTimestamp, screenWidth: geometry.size.width)
                let clampedOffset = clampOffset(newOffset, in: geometry.size.width)
                
                // 用動畫平滑移動
                withAnimation(.linear(duration: 0.2)) {
                    scrollOffset = clampedOffset
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func clampOffset(_ offset: CGFloat, in screenWidth: CGFloat) -> CGFloat {
        let maxOffset = max(0, timelineWidth - screenWidth)
        return min(max(0, offset), maxOffset)
    }
    
    private func offsetToTimestamp(_ offset: CGFloat, screenWidth: CGFloat) -> Int {
        // Playhead is at center, so offset represents the start of visible area
        let centerOffset = offset + screenWidth / 2
        let minutesFromStart = centerOffset / pixelsPerMinute
        let msFromStart = Int(minutesFromStart * 60000)
        return viewModel.timelineStartMs + msFromStart
    }
    
    // ✅ 新增：timestamp → offset（用於自動捲動）
    private func timestampToOffset(_ timestamp: Int, screenWidth: CGFloat) -> CGFloat {
        let msFromStart = timestamp - viewModel.timelineStartMs
        let minutesFromStart = CGFloat(msFromStart) / 60000
        let positionX = minutesFromStart * pixelsPerMinute
        // 指針在螢幕中央，所以 offset = positionX - screenWidth/2
        return positionX - screenWidth / 2
    }
}

/// Timeline ruler with time labels
struct TimelineRulerView: View {
    let startMs: Int
    let endMs: Int
    let pixelsPerMinute: CGFloat
    
    var body: some View {
        Canvas { context, size in
            let startMinute = startMs / 60000
            let endMinute = endMs / 60000
            
            for minute in startMinute...endMinute {
                let x = CGFloat(minute - startMinute) * pixelsPerMinute
                
                // Draw tick
                let tickHeight: CGFloat = (minute % 10 == 0) ? 12 : 6
                context.stroke(
                    Path { p in
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: tickHeight))
                    },
                    with: .color(.gray),
                    lineWidth: 1
                )
                
                // Draw time label every 10 minutes
                if minute % 10 == 0 {
                    let date = Date(timeIntervalSince1970: Double(minute * 60))
                    let formatter = DateFormatter()
                    formatter.dateFormat = "HH:mm"
                    let text = formatter.string(from: date)
                    
                    context.draw(
                        Text(text)
                            .font(.system(size: 9))
                            .foregroundColor(.gray),
                        at: CGPoint(x: x, y: 18),
                        anchor: .top
                    )
                }
            }
        }
        .frame(width: CGFloat((endMs - startMs) / 60000) * pixelsPerMinute, height: 20)
    }
}

/// Recording blocks layer
struct TimelineBlocksView: View {
    let blocks: [TimelineBlock]
    let timelineStartMs: Int
    let pixelsPerMinute: CGFloat
    let height: CGFloat
    let onTap: (TimelineBlock) -> Void
    
    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(blocks) { block in
                TimelineBlockView(
                    block: block,
                    timelineStartMs: timelineStartMs,
                    pixelsPerMinute: pixelsPerMinute,
                    height: height
                )
                .onTapGesture {
                    onTap(block)
                }
            }
        }
    }
}

/// Individual recording block
struct TimelineBlockView: View {
    let block: TimelineBlock
    let timelineStartMs: Int
    let pixelsPerMinute: CGFloat
    let height: CGFloat
    
    private var xPosition: CGFloat {
        let minutesFromStart = Double(block.startTs - timelineStartMs) / 60000
        return CGFloat(minutesFromStart) * pixelsPerMinute
    }
    
    private var width: CGFloat {
        let durationMinutes = Double(block.durationMs) / 60000
        return max(2, CGFloat(durationMinutes) * pixelsPerMinute)
    }
    
    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(blockColor)
            .frame(width: width, height: height - 10)
            .offset(x: xPosition)
    }
    
    private var blockColor: Color {
        switch block.label {
        case "motion":
            return .orange.opacity(0.8)
        case "recording":
            return .blue.opacity(0.6)
        default:
            return .green.opacity(0.5)
        }
    }
}

/// Playhead (scrubber indicator)
struct PlayheadView: View {
    let height: CGFloat
    
    var body: some View {
        VStack(spacing: 0) {
            // Top triangle
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 12))
                .foregroundColor(.red)
            
            // Vertical line
            Rectangle()
                .fill(Color.red)
                .frame(width: 2, height: height - 12)
        }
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
