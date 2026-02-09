//
//  ScryptedService.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/02/07.
//

import Foundation

// MARK: - Protocol

protocol ScryptedServiceProtocol {
    func configure(baseURL: String, token: String?)
    func fetchCameras() async throws -> [ScryptedCamera]
    func getStreamURL(cameraId: String) async throws -> URL
    func takeSnapshot(cameraId: String) async throws -> Data
}

// MARK: - Models

struct ScryptedCamera: Identifiable, Decodable {
    let id: String
    let name: String
    let type: String?
    let interfaces: [String]?
    
    var supportsStreaming: Bool {
        interfaces?.contains("VideoCamera") ?? false
    }
}

struct ScryptedDevicesResponse: Decodable {
    let devices: [String: ScryptedCamera]
}

// MARK: - Errors

enum ScryptedError: LocalizedError {
    case notConfigured
    case invalidURL
    case networkError(Error)
    case invalidResponse
    case snapshotFailed
    case streamNotAvailable
    
    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Scrypted 尚未設定連線資訊。"
        case .invalidURL: return "無效的 Scrypted URL。"
        case .networkError(let error): return "網路錯誤：\(error.localizedDescription)"
        case .invalidResponse: return "Scrypted 回應格式錯誤。"
        case .snapshotFailed: return "無法取得快照。"
        case .streamNotAvailable: return "此攝影機不支援串流。"
        }
    }
}

// MARK: - Service Implementation

final class ScryptedService: ScryptedServiceProtocol {
    private var baseURL: String?
    private var token: String?
    private let session: URLSession
    
    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        // Use a delegate to handle self-signed certificates
        self.session = URLSession(configuration: config, delegate: UnsafeSSLDelegate(), delegateQueue: nil)
    }

    
    func configure(baseURL: String, token: String?) {
        // Remove trailing slash if present
        self.baseURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        self.token = token
        print("ScryptedService: Configured with baseURL=\(self.baseURL ?? "nil")")
    }
    
    func login(username: String, password: String) async throws {
        guard let baseURL = baseURL else { throw ScryptedError.notConfigured }
        guard let url = URL(string: "\(baseURL)/login") else { throw ScryptedError.invalidURL }
        
        print("ScryptedService: Logging in to \(url)...")
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body = ["username": username, "password": password]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ScryptedError.invalidResponse
            }
            
            if httpResponse.statusCode == 200 {
                // Parse response to get token
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let token = json["token"] as? String {
                    self.token = token
                    print("ScryptedService: ✅ Login successful! Token: \(token.prefix(10))...")
                } else {
                     // Fallback check
                     print("ScryptedService: Login 200 OK. Body: \(String(data: data, encoding: .utf8) ?? "")")
                }
            } else {
                print("ScryptedService: Login failed with status \(httpResponse.statusCode)")
                throw ScryptedError.invalidResponse
            }
        } catch {
            print("ScryptedService: Login error: \(error)")
            throw error
        }
    }
    
    // MARK: - Fetch Cameras
    
    func fetchCameras() async throws -> [ScryptedCamera] {
        guard let baseURL = baseURL else { throw ScryptedError.notConfigured }
        
        // Scrypted API endpoint for listing devices
        guard let url = URL(string: "\(baseURL)/api/devices") else {
            throw ScryptedError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        addAuthHeaders(to: &request)
        
        do {
            print("ScryptedService: Fetching cameras from \(url)...")
            print("ScryptedService: Fetching cameras from \(url)...")
            let (data, response) = try await session.data(for: request)
            print("ScryptedService: Got response! Data size: \(data.count) bytes")
            
            guard let httpResponse = response as? HTTPURLResponse else {
                print("ScryptedService: Response is not HTTP!")
                throw ScryptedError.invalidResponse
            }
            
            print("ScryptedService: HTTP status: \(httpResponse.statusCode)")
            
            guard (200...299).contains(httpResponse.statusCode) else {
                print("ScryptedService: Bad status code: \(httpResponse.statusCode)")
                throw ScryptedError.invalidResponse
            }
            
            // Scrypted returns devices as a dictionary, we need to parse it
            let decoder = JSONDecoder()
            
            // Try parsing as array first (some Scrypted versions)
            if let cameras = try? decoder.decode([ScryptedCamera].self, from: data) {
                return cameras.filter { $0.supportsStreaming }
            }
            
            // Try parsing as dictionary
            if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                var cameras: [ScryptedCamera] = []
                for (id, value) in dict {
                    if let deviceDict = value as? [String: Any],
                       let name = deviceDict["name"] as? String,
                       let interfaces = deviceDict["interfaces"] as? [String],
                       interfaces.contains("VideoCamera") {
                        cameras.append(ScryptedCamera(
                            id: id,
                            name: name,
                            type: deviceDict["type"] as? String,
                            interfaces: interfaces
                        ))
                    }
                }
                return cameras
            }
            
            throw ScryptedError.invalidResponse
            
        } catch let error as ScryptedError {
            throw error
        } catch {
            throw ScryptedError.networkError(error)
        }
    }
    
    // MARK: - Get Stream URL
    
    func getStreamURL(cameraId: String) async throws -> URL {
        guard let baseURL = baseURL else { throw ScryptedError.notConfigured }
        
        // Scrypted Rebroadcast plugin provides HLS streams at this endpoint
        // Format: /api/media/{deviceId}/video.m3u8
        var urlString = "\(baseURL)/api/media/\(cameraId)/video.m3u8"
        
        // Add token as query parameter if available
        if let token = token {
            urlString += "?token=\(token)"
        }
        
        guard let url = URL(string: urlString) else {
            throw ScryptedError.invalidURL
        }
        
        return url
    }
    
    // MARK: - Take Snapshot
    
    func takeSnapshot(cameraId: String) async throws -> Data {
        guard let baseURL = baseURL else { throw ScryptedError.notConfigured }
        
        // Scrypted snapshot endpoint
        guard let url = URL(string: "\(baseURL)/api/media/\(cameraId)/snapshot.jpg") else {
            throw ScryptedError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        addAuthHeaders(to: &request)
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                throw ScryptedError.snapshotFailed
            }
            
            return data
            
        } catch let error as ScryptedError {
            throw error
        } catch {
            throw ScryptedError.networkError(error)
        }
    }
    
    // MARK: - Private Helpers
    
    private func addAuthHeaders(to request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }
}

// Helper for self-signed certs
class UnsafeSSLDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            if let trust = challenge.protectionSpace.serverTrust {
                completionHandler(.useCredential, URLCredential(trust: trust))
                return
            }
        }
        completionHandler(.performDefaultHandling, nil)
    }
}
