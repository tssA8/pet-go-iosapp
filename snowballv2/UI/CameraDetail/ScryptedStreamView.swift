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
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.showsPlaybackControls = false
        controller.videoGravity = .resizeAspectFill
        controller.view.backgroundColor = .black
        
        let newPlayer = AVPlayer(url: streamURL)
        newPlayer.isMuted = true // Mute by default for live preview
        controller.player = newPlayer
        
        // Start playing immediately
        newPlayer.play()
        
        // Expose player
        DispatchQueue.main.async {
            self.player = newPlayer
        }
        
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        // If URL changed, update the player
        if let currentURL = (uiViewController.player?.currentItem?.asset as? AVURLAsset)?.url,
           currentURL != streamURL {
            let newPlayer = AVPlayer(url: streamURL)
            newPlayer.isMuted = true
            uiViewController.player = newPlayer
            newPlayer.play()
            
            DispatchQueue.main.async {
                self.player = newPlayer
            }
        }
    }
    
    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: ()) {
        uiViewController.player?.pause()
        uiViewController.player = nil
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
    ScryptedStreamView(streamURL: URL(string: "https://example.com/stream.m3u8")!, player: .constant(nil))
        .frame(height: 300)
        .cornerRadius(12)
}
