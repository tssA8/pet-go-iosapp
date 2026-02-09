//
//  ScryptedStreamView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/02/07.
//

import SwiftUI
import AVKit
import AVFoundation

/// A SwiftUI view that plays HLS video streams from Scrypted using AVPlayer.
struct ScryptedStreamView: UIViewControllerRepresentable {
    let streamURL: URL
    @Binding var player: AVPlayer?
    @Binding var isBuffering: Bool
    var isPlaying: Bool = true
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.showsPlaybackControls = false
        controller.videoGravity = .resizeAspectFill
        controller.view.backgroundColor = .black
        
        // Create player item with stability settings
        let item = AVPlayerItem(url: streamURL)
        item.preferredForwardBufferDuration = 5.0  // Buffer 5s for stability (2x segment duration)
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true  // Let AVPlayer handle buffering
        newPlayer.isMuted = true // Mute by default for live preview
        controller.player = newPlayer
        
        // Start playing immediately if allowed
        if isPlaying {
            newPlayer.play()
        }
        
        // Expose player and start observing
        DispatchQueue.main.async {
            self.player = newPlayer
            context.coordinator.startObserving(player: newPlayer)
        }
        
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        // Handle Play/Pause based on isPlaying state
        if isPlaying {
            if uiViewController.player?.timeControlStatus == .paused {
                uiViewController.player?.play()
            }
        } else {
            uiViewController.player?.pause()
        }
        
        // If URL changed, update the player
        if let currentURL = (uiViewController.player?.currentItem?.asset as? AVURLAsset)?.url,
           currentURL != streamURL {
            
            // Stop observing old player
            if let oldPlayer = uiViewController.player {
                context.coordinator.stopObserving(player: oldPlayer)
            }
            
            // Create new player with stability settings
            let item = AVPlayerItem(url: streamURL)
            item.preferredForwardBufferDuration = 5.0
            item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
            
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.automaticallyWaitsToMinimizeStalling = true
            newPlayer.isMuted = true
            uiViewController.player = newPlayer
            
            if isPlaying {
                newPlayer.play()
            }
            
            DispatchQueue.main.async {
                self.player = newPlayer
                context.coordinator.startObserving(player: newPlayer)
            }
        }
    }
    
    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        if let player = uiViewController.player {
            coordinator.stopObserving(player: player)
            player.pause()
        }
        uiViewController.player = nil
    }
    
    // MARK: - Coordinator (KVO)
    
    class Coordinator: NSObject {
        var parent: ScryptedStreamView
        private var timeControlStatusObservation: NSKeyValueObservation?
        private var stallCheckTimer: Timer?
        private var lastTime: CMTime = .zero
        private var sameTimeCount = 0
        
        init(_ parent: ScryptedStreamView) {
            self.parent = parent
        }
        
        func startObserving(player: AVPlayer) {
            // Initial state
            updateBufferingState(player: player)
            
            timeControlStatusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
                self?.updateBufferingState(player: player)
            }
            
            // Start stall detection
            stopStallTimer() // verify clean start
            stallCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                self?.checkStall(player: player)
            }
        }
        
        func stopObserving(player: AVPlayer) {
            timeControlStatusObservation?.invalidate()
            timeControlStatusObservation = nil
            stopStallTimer()
        }
        
        private func stopStallTimer() {
            stallCheckTimer?.invalidate()
            stallCheckTimer = nil
            sameTimeCount = 0
            lastTime = .zero
        }
        
        private func checkStall(player: AVPlayer) {
            // Only check if supposed to be playing
            guard parent.isPlaying else {
                sameTimeCount = 0
                return
            }
            
            // If player is waiting (buffering), let it wait. Do not count as stall.
            if player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                print("ScryptedStreamView: Buffering... (ignoring stall check)")
                sameTimeCount = 0
                return
            }
            
            // If player SAYS it's playing, but time isn't moving -> Zombie state
            if player.timeControlStatus == .playing {
                let currentTime = player.currentTime()
                // If time hasn't moved for 2 seconds (tolerance for rounding)
                if CMTimeCompare(currentTime, lastTime) == 0 {
                    sameTimeCount += 1
                    if sameTimeCount >= 3 { // Cached for 6 seconds (3 * 2s) -> STALLED
                        print("ScryptedStreamView: ⚠️ Stream STALLED (Frozen)! Reloading...")
                        self.reloadPlayer(player: player)
                        sameTimeCount = 0
                    }
                } else {
                    sameTimeCount = 0
                    lastTime = currentTime
                }
            } else {
                // Paused or other state
                sameTimeCount = 0
            }
        }
        
        private func reloadPlayer(player: AVPlayer) {
            DispatchQueue.main.async {
                print("ScryptedStreamView: Coordinator reloading player item")
                let newItem = AVPlayerItem(url: self.parent.streamURL)
                newItem.preferredForwardBufferDuration = 2.0
                newItem.canUseNetworkResourcesForLiveStreamingWhilePaused = true
                player.replaceCurrentItem(with: newItem)
                player.play()
            }
        }
        
        private func updateBufferingState(player: AVPlayer) {
            DispatchQueue.main.async {
                let isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                self.parent.isBuffering = isBuffering
                
                if let reason = player.reasonForWaitingToPlay {
                    print("ScryptedStreamView: Waiting reason: \(reason)")
                }
            }
        }
    }
}

/// Alternative: A UIView-based implementation for more control
struct ScryptedStreamUIView: UIViewRepresentable {
    let streamURL: URL
    @Binding var isPlaying: Bool
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    func makeUIView(context: Context) -> PlayerContainerView {
        let containerView = PlayerContainerView()
        
        let player = AVPlayer(url: streamURL)
        player.isMuted = true
        
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.backgroundColor = UIColor.black.cgColor
        
        containerView.playerLayer = playerLayer
        containerView.layer.addSublayer(playerLayer)
        
        context.coordinator.player = player
        context.coordinator.playerLayer = playerLayer
        
        if isPlaying {
            player.play()
        }
        
        return containerView
    }
    
    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        // Update playback state
        if isPlaying {
            context.coordinator.player?.play()
        } else {
            context.coordinator.player?.pause()
        }
        
        // Update URL if changed
        if let currentURL = (context.coordinator.player?.currentItem?.asset as? AVURLAsset)?.url,
           currentURL != streamURL {
            let newItem = AVPlayerItem(url: streamURL)
            context.coordinator.player?.replaceCurrentItem(with: newItem)
            if isPlaying {
                context.coordinator.player?.play()
            }
        }
    }
    
    static func dismantleUIView(_ uiView: PlayerContainerView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.player = nil
        coordinator.playerLayer?.removeFromSuperlayer()
    }
    
    class Coordinator {
        var player: AVPlayer?
        var playerLayer: AVPlayerLayer?
    }
}

/// Custom UIView that properly handles AVPlayerLayer resizing
class PlayerContainerView: UIView {
    var playerLayer: AVPlayerLayer?
    
    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer?.frame = bounds
    }
}

// MARK: - Preview

#Preview {
    ScryptedStreamView(streamURL: URL(string: "https://example.com/stream.m3u8")!, player: .constant(nil), isBuffering: .constant(true))
        .frame(height: 300)
        .cornerRadius(12)
}
