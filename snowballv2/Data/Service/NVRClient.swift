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
    
    /// 專用 URLSession (短 timeout + 限制並發連線)
    private let playbackSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 5
        cfg.timeoutIntervalForResource = 10
        cfg.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: cfg)
    }()
    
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
        if let cam = cameras.first, let pb = cam.playback {
            print("NVRClient: Camera playback endpoints: rec=\(pb.recordingsEndpoint), vid=\(pb.videoEndpoint)")
        }
        return cameras
    }
    
    /// 強制重新偵測網路並獲取相機
    func refreshCameras() async throws -> [NVRCameraDTO] {
        let route = await resolver.forceResolve()
        return try await fetchCameras(route: route)
    }
    
    // MARK: - Playback API
    
    /// 查詢錄影片段
    /// - Parameters:
    ///   - cameraId: 攝影機 ID
    ///   - start: 開始時間 (Unix timestamp)
    ///   - end: 結束時間 (Unix timestamp)
    /// - Returns: 錄影片段列表
    func fetchRecordings(cameraId: String, start: Int, end: Int) async throws -> [Recording] {
        let route = await resolver.resolve()
        
        var components = URLComponents(url: config.baseURL(for: route), resolvingAgainstBaseURL: false)!
        components.path = "/api/recordings"
        components.queryItems = [
            URLQueryItem(name: "camera", value: cameraId),
            URLQueryItem(name: "from", value: String(start)),
            URLQueryItem(name: "to", value: String(end))
        ]
        
        guard let url = components.url else {
            throw NVRError.invalidResponse
        }
        
        print("NVRClient: Fetching recordings from \(url)")
        
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, resp) = try await URLSession.shared.data(for: req)
        
        guard let httpResp = resp as? HTTPURLResponse else {
            throw NVRError.invalidResponse
        }
        
        guard httpResp.statusCode == 200 else {
            throw NVRError.httpError(code: httpResp.statusCode)
        }
        // 嘗試解析 JSON (支援兩種格式)
        let recordings: [Recording]
        do {
            // 格式 1: {recordings: [...]}
            let response = try JSONDecoder().decode(RecordingsResponse.self, from: data)
            recordings = response.recordings
        } catch {
            // 格式 2: 直接陣列 [...]
            do {
                recordings = try JSONDecoder().decode([Recording].self, from: data)
            } catch let arrayError {
                // 兩種格式都失敗，印出原始資料以便 debug
                let rawString = String(data: data, encoding: .utf8) ?? "N/A"
                print("NVRClient: ❌ JSON decode failed. Raw response: \(rawString.prefix(500))")
                throw arrayError
            }
        }
        print("NVRClient: ✅ Got \(recordings.count) recordings")
        if let first = recordings.first {
            print("NVRClient: First recording path: \(first.path)")
        }
        return recordings
    }
    
    /// 取得錄影檔案播放 URL (使用 ID)
    /// - Parameters:
    ///   - id: 錄影 ID
    ///   - route: 指定路由，nil 則自動選擇
    /// - Returns: 完整播放 URL
    func recordingURL(id: Int, route: NVRRoute? = nil) async -> URL {
        let resolvedRoute: NVRRoute
        if let r = route {
            resolvedRoute = r
        } else {
            resolvedRoute = await resolver.resolve()
        }
        
        var components = URLComponents(url: config.baseURL(for: resolvedRoute), resolvingAgainstBaseURL: false)!
        components.path = "/api/video"
        components.queryItems = [
            URLQueryItem(name: "id", value: String(id))
        ]
        
        return components.url!
    }
    
    // Deprecated: Old path-based method
    func recordingURL(path: String, route: NVRRoute? = nil) async -> URL {
        // Fallback or just forward to ID based if possible? 
        // Cannot convert path to ID.
        // Keeping it but logic is known to be 404.
        let resolvedRoute: NVRRoute
        if let r = route {
            resolvedRoute = r
        } else {
            resolvedRoute = await resolver.resolve()
        }
        // Try adding /api/ prefix just in case path is used differently
        // But log showed /api/video?id={id} is the way.
        return config.baseURL(for: resolvedRoute).appendingPathComponent(path)
    }
    
    /// 取得今日錄影片段 (便捷方法)
    func fetchTodayRecordings(cameraId: String) async throws -> [Recording] {
        let calendar = Calendar.current
        let now = Date()
        let startOfDay = calendar.startOfDay(for: now)
        
        let start = Int(startOfDay.timeIntervalSince1970)
        let end = Int(now.timeIntervalSince1970)
        
        return try await fetchRecordings(cameraId: cameraId, start: start, end: end)
    }
    
    // MARK: - Timeline API (HomeKit-style scrubbing)
    
    /// 取得時間軸區塊 (用於渲染 Timeline 上的錄影區間)
    /// - Parameters:
    ///   - cameraId: 攝影機 ID
    ///   - from: 開始時間 (毫秒)
    ///   - to: 結束時間 (毫秒)
    /// - Returns: 時間軸區塊列表
    func fetchTimeline(cameraId: String, from: Int, to: Int) async throws -> [TimelineBlock] {
        let route = await resolver.resolve()
        
        var components = URLComponents(url: config.baseURL(for: route), resolvingAgainstBaseURL: false)!
        components.path = "/api/timeline"
        components.queryItems = [
            URLQueryItem(name: "camera", value: cameraId),  // API 用 camera 不是 cameraId
            URLQueryItem(name: "from", value: String(from)),
            URLQueryItem(name: "to", value: String(to))
        ]
        
        guard let url = components.url else {
            throw NVRError.invalidResponse
        }
        
        print("NVRClient: Fetching timeline from \(url)")
        
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, resp) = try await URLSession.shared.data(for: req)
        
        guard let httpResp = resp as? HTTPURLResponse else {
            throw NVRError.invalidResponse
        }
        
        guard httpResp.statusCode == 200 else {
            throw NVRError.httpError(code: httpResp.statusCode)
        }
        
        let blocks = try JSONDecoder().decode([TimelineBlock].self, from: data)
        print("NVRClient: ✅ Got \(blocks.count) timeline blocks")
        return blocks
    }
    
    /// 根據時間戳取得播放映射 (用於 Timeline Scrubbing)
    /// - Parameters:
    ///   - cameraId: 攝影機 ID
    ///   - ts: 目標時間戳 (毫秒)
    /// - Returns: 播放映射 (包含 URL、偏移量或 gap)
    func fetchPlayback(cameraId: String, ts: Int) async throws -> PlaybackMapping {
        let route = await resolver.resolve()
        
        var components = URLComponents(url: config.baseURL(for: route), resolvingAgainstBaseURL: false)!
        components.path = "/api/playback"
        components.queryItems = [
            URLQueryItem(name: "camera", value: cameraId),  // API 用 camera 不是 cameraId
            URLQueryItem(name: "ts", value: String(ts))
        ]
        
        guard let url = components.url else {
            throw NVRError.invalidResponse
        }
        
        print("NVRClient: Fetching playback for ts=\(ts)")
        
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        // ✅ 使用專用 session (已設 5s timeout + 限制並發)
        // 加入重試 1 次邏輯 (只有 timeout 才重試)
        var lastError: Error?
        for attempt in 1...2 {
            do {
                let (data, resp) = try await playbackSession.data(for: req)
                
                guard let httpResp = resp as? HTTPURLResponse else {
                    throw NVRError.invalidResponse
                }
                
                guard httpResp.statusCode == 200 else {
                    throw NVRError.httpError(code: httpResp.statusCode)
                }
                
                let mapping = try JSONDecoder().decode(PlaybackMapping.self, from: data)
                print("NVRClient: ✅ Playback mapping: type=\(mapping.type.rawValue), url=\(mapping.url ?? "nil")")
                return mapping
            } catch let error as URLError where error.code == .timedOut {
                print("NVRClient: ⚠️ Timeout on attempt \(attempt), \(attempt < 2 ? "retrying..." : "giving up")")
                lastError = error
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5s before retry
                }
            } catch {
                throw error
            }
        }
        
        throw lastError ?? NVRError.invalidResponse
    }
    
    // MARK: - AI Events
    
    /// 取得指定時間範圍的 AI 偵測事件
    /// - Parameters:
    ///   - cameraId: 攝影機 ID
    ///   - from: 開始時間 (Unix seconds)
    ///   - to: 結束時間 (Unix seconds)
    ///   - labels: 過濾標籤 (預設 person,cat)
    /// - Returns: AI 事件列表
    func fetchEvents(
        cameraId: String,
        from: Int64,
        to: Int64,
        labels: [AIEventLabel] = [.person, .cat]
    ) async throws -> [AIEvent] {
        let route = await resolver.resolve()
        
        var components = URLComponents(url: config.baseURL(for: route), resolvingAgainstBaseURL: false)!
        components.path = "/api/events"
        components.queryItems = [
            URLQueryItem(name: "camera", value: cameraId),
            URLQueryItem(name: "from", value: String(from)),
            URLQueryItem(name: "to", value: String(to)),
            URLQueryItem(name: "labels", value: labels.map { $0.rawValue }.joined(separator: ","))
        ]
        
        guard let url = components.url else {
            throw NVRError.invalidResponse
        }
        
        print("NVRClient: Fetching events from \(url)")
        
        var req = URLRequest(url: url)
        req.timeoutInterval = 10.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, resp) = try await URLSession.shared.data(for: req)
        
        guard let httpResp = resp as? HTTPURLResponse else {
            throw NVRError.invalidResponse
        }
        
        guard httpResp.statusCode == 200 else {
            throw NVRError.httpError(code: httpResp.statusCode)
        }
        
        let events = try JSONDecoder().decode([AIEvent].self, from: data)
        print("NVRClient: ✅ Loaded \(events.count) AI events")
        return events
    }
    
    // MARK: - URL Helper
    
    /// Build full URL from relative path (e.g., "/api/video?id=654")
    func buildFullURL(relativePath: String) async -> URL {
        let route = await resolver.resolve()
        let baseURL = config.baseURL(for: route)
        
        // Handle paths like "/api/video?id=654"
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        
        // Parse the relative path to extract path and query
        if let relativeComponents = URLComponents(string: relativePath) {
            components.path = relativeComponents.path
            components.queryItems = relativeComponents.queryItems
        } else {
            components.path = relativePath
        }
        
        return components.url!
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
