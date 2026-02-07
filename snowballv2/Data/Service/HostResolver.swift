//
//  HostResolver.swift
//  snowballv2
//
//  自動偵測 LAN/Tailscale 可用性並選擇最佳路由
//

import Foundation

@MainActor
final class HostResolver {
    private let config = NVRConfig()
    private var cachedRoute: NVRRoute?
    private var lastResolveTime: Date?
    
    // 快取有效期：5 分鐘
    private let cacheValidDuration: TimeInterval = 300
    
    /// 解析最佳路由 (帶快取)
    func resolve() async -> NVRRoute {
        // 如果快取還有效，直接用
        if let cached = cachedRoute,
           let lastTime = lastResolveTime,
           Date().timeIntervalSince(lastTime) < cacheValidDuration {
            print("HostResolver: Using cached route: \(cached)")
            return cached
        }
        
        print("HostResolver: Probing network...")
        
        // 優先試 LAN (通常更快)
        if await isHealthy(config.baseURL(for: .lan)) {
            print("HostResolver: ✅ LAN available")
            cacheRoute(.lan)
            return .lan
        }
        
        // LAN 不通，試 Tailscale
        if await isHealthy(config.baseURL(for: .tailscale)) {
            print("HostResolver: ✅ Tailscale available")
            cacheRoute(.tailscale)
            return .tailscale
        }
        
        // 都不通，fallback to LAN (讓錯誤訊息更清楚)
        print("HostResolver: ⚠️ No route available, defaulting to LAN")
        cacheRoute(.lan)
        return .lan
    }
    
    /// 強制重新偵測 (清除快取)
    func forceResolve() async -> NVRRoute {
        cachedRoute = nil
        lastResolveTime = nil
        return await resolve()
    }
    
    private func isHealthy(_ baseURL: URL) async -> Bool {
        var req = URLRequest(url: baseURL.appendingPathComponent("health"))
        req.timeoutInterval = 1.2  // 短 timeout，快速失敗
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let httpResp = resp as? HTTPURLResponse else { return false }
            
            // Check for "OK" response
            if httpResp.statusCode == 200,
               let body = String(data: data, encoding: .utf8),
               body.trimmingCharacters(in: .whitespacesAndNewlines) == "OK" {
                return true
            }
            return false
        } catch {
            return false
        }
    }
    
    private func cacheRoute(_ route: NVRRoute) {
        cachedRoute = route
        lastResolveTime = Date()
    }
}
