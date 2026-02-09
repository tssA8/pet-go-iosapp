//
//  TimelineScrollView.swift
//  snowballv2
//
//  HomeKit 風格時間軸 (Canvas Rendering)
//  - Canvas 繪製錄影區塊 (淺灰/橘色)
//  - 中央橘色播放頭
//  - 無錄影區域為背景色 (深色)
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
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .center) {
                // Background (Dark Gray for empty areas)
                Color.black.opacity(0.8)
                
                // Timeline Blocks (Recorded Segments)
                timelineBlocksCanvas
                    .frame(width: timelineWidth, height: height)
                    .offset(x: -scrollOffset)
                    
                // Hours Markers (Optional, but helpful)
                // To be added later if needed
            }
            .frame(width: geometry.size.width, height: height)
            .clipped()
            // Playhead (Orange, Centered)
            .overlay(
                Rectangle()
                    .fill(Color.orange)
                    .frame(width: 2, height: height)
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
    
    // MARK: - Blocks Rendering (Canvas)
    
    private var timelineBlocksCanvas: some View {
        Canvas { context, size in
            let blocks = viewModel.blocks
            let events = viewModel.events
            let startMs = viewModel.timelineStartMs
            // let ppm = pixelsPerMinute // captured implicitly
            
            // 1. Draw Recording Blocks
            for block in blocks {
                // Calculate position
                let offsetMs = Double(block.startTs - startMs)
                let durationMs = Double(block.durationMs)
                
                let x = (offsetMs / 60000.0) * pixelsPerMinute
                let w = (durationMs / 60000.0) * pixelsPerMinute
                
                // Draw Rect
                let rect = CGRect(x: x, y: 0, width: w, height: size.height)
                
                // Color: Light Gray for recording
                let color: Color = Color.white.opacity(0.3)
                context.fill(Path(rect), with: .color(color))
            }
            
            // 2. Draw AI Events (dots)
            for event in events {
                let eventMs = Double(event.startTs * 1000)
                
                // Only draw visible events
                if eventMs < Double(startMs) { continue }
                
                let offsetMs = eventMs - Double(startMs)
                let x = (offsetMs / 60000.0) * pixelsPerMinute
                
                // Draw dot
                let dotSize = 8.0
                let dotRect = CGRect(x: x - dotSize/2, y: size.height - 12, width: dotSize, height: dotSize)
                
                var color: Color = .white
                switch event.label {
                case .person: color = .orange
                case .cat: color = .blue
                case .dog: color = .brown
                case .car: color = .red
                }
                
                context.fill(Path(ellipseIn: dotRect), with: .color(color))
            }
        }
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
