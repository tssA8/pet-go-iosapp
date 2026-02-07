//
//  NVRClient.swift
//  snowballv2
//
//  NVR API 客戶端 (支援自動 LAN/Tailscale 切換)
//

import Foundation

// MARK: - DTOs

struct NVRCameraDTO: Decodable {
    struct Live: Decodable {
        let type: String
        let url: String
    }
    
    struct Playback: Decodable {
        let recordingsEndpoint: String
        let videoEndpoint: String
    }
    
    let id: String
    let name: String
    let live: Live
    let playback: Playback?
    let healthEndpoint: String?
}

// MARK: - Client

@MainActor
final class NVRClient {
    private let config = NVRConfig()
    private let resolver = HostResolver()
    
    /// 獲取相機列表 (自動選擇路由)
    func fetchCameras() async throws -> [NVRCameraDTO] {
        let route = await resolver.resolve()
        return try await fetchCameras(route: route)
    }
    
    /// 獲取相機列表 (指定路由)
    func fetchCameras(route: NVRRoute) async throws -> [NVRCameraDTO] {
        let url = config.baseURL(for: route).appendingPathComponent("api/cameras")
        print("NVRClient: Fetching cameras from \(url)")
        
        var req = URLRequest(url: url)
        req.timeoutInterval = 5.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, resp) = try await URLSession.shared.data(for: req)
        
        guard let httpResp = resp as? HTTPURLResponse else {
            throw NVRError.invalidResponse
        }
        
        guard httpResp.statusCode == 200 else {
            throw NVRError.httpError(code: httpResp.statusCode)
        }
        
        let cameras = try JSONDecoder().decode([NVRCameraDTO].self, from: data)
        print("NVRClient: ✅ Got \(cameras.count) cameras")
        return cameras
    }
    
    /// 強制重新偵測網路並獲取相機
    func refreshCameras() async throws -> [NVRCameraDTO] {
        let route = await resolver.forceResolve()
        return try await fetchCameras(route: route)
    }
}

// MARK: - Errors

enum NVRError: LocalizedError {
    case invalidResponse
    case httpError(code: Int)
    case decodingError(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "NVR 回應格式錯誤"
        case .httpError(let code):
            return "NVR HTTP 錯誤: \(code)"
        case .decodingError(let msg):
            return "NVR 資料解析失敗: \(msg)"
        }
    }
}
