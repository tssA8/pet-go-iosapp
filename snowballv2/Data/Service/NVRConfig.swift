//
//  NVRConfig.swift
//  snowballv2
//
//  NVR 網路路由配置 (LAN / Tailscale 自動切換)
//

import Foundation

enum NVRRoute: String {
    case lan
    case tailscale
}

struct NVRConfig {
    // LAN (區網)
    let lanHost: String = Secrets.nvrLanHost
    
    // Tailscale (外網)
    let tsHost: String = Secrets.nvrTailscaleHost
    
    // Ports
    let apiPort: Int = 8080      // NVR API Server
    let hlsPort: Int = 8888      // mediamtx HLS
    
    func baseURL(for route: NVRRoute) -> URL {
        let host = (route == .lan) ? lanHost : tsHost
        return URL(string: "http://\(host):\(apiPort)")!
    }
    
    func hlsBaseURL(for route: NVRRoute) -> URL {
        let host = (route == .lan) ? lanHost : tsHost
        return URL(string: "http://\(host):\(hlsPort)")!
    }
}
