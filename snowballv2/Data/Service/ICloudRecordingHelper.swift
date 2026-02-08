//
//  ICloudRecordingHelper.swift
//  snowballv2
//
//  iCloud Drive 錄影檔案存取輔助
//

import Foundation

struct ICloudRecordingHelper {
    
    // MARK: - Container Identifier
    
    /// iCloud container identifier (需與 entitlements 設定一致)
    private static let containerIdentifier: String? = nil  // nil = 使用預設 container
    
    // MARK: - Public Methods
    
    /// 取得 iCloud 錄影檔案 URL
    /// - Parameter path: 相對路徑，例如 "recordings/cam1/20260207_120000.mp4"
    /// - Returns: iCloud 檔案 URL，若 iCloud 不可用則返回 nil
    static func localURL(for path: String) -> URL? {
        guard let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier) else {
            print("ICloudRecordingHelper: ⚠️ iCloud container not available")
            return nil
        }
        
        return containerURL
            .appendingPathComponent("Documents")
            .appendingPathComponent("NVR")
            .appendingPathComponent(path)
    }
    
    /// 檢查檔案是否已下載到本機
    static func isDownloaded(url: URL) -> Bool {
        var isDownloaded: AnyObject?
        do {
            try (url as NSURL).getResourceValue(&isDownloaded, forKey: .ubiquitousItemDownloadingStatusKey)
            
            if let status = isDownloaded as? String {
                return status == URLUbiquitousItemDownloadingStatus.current.rawValue
            }
        } catch {
            print("ICloudRecordingHelper: Failed to check download status: \(error)")
        }
        return false
    }
    
    /// 觸發 iCloud 檔案下載
    static func startDownloading(url: URL) throws {
        try FileManager.default.startDownloadingUbiquitousItem(at: url)
        print("ICloudRecordingHelper: Started downloading \(url.lastPathComponent)")
    }
    
    /// 檢查 iCloud 是否可用
    static var isICloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }
    
    /// 取得 iCloud 容器 URL (用於 debug)
    static var containerURL: URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier)
    }
}

// MARK: - Download Status

extension ICloudRecordingHelper {
    
    enum DownloadStatus {
        case notDownloaded
        case downloading
        case downloaded
        case notInCloud  // 本機檔案，非 iCloud 項目
        case unknown
    }
    
    /// 取得詳細下載狀態
    static func downloadStatus(for url: URL) -> DownloadStatus {
        var status: AnyObject?
        
        do {
            try (url as NSURL).getResourceValue(&status, forKey: .ubiquitousItemDownloadingStatusKey)
            
            if let statusString = status as? String {
                switch statusString {
                case URLUbiquitousItemDownloadingStatus.notDownloaded.rawValue:
                    return .notDownloaded
                case URLUbiquitousItemDownloadingStatus.downloaded.rawValue,
                     URLUbiquitousItemDownloadingStatus.current.rawValue:
                    return .downloaded
                default:
                    return .unknown
                }
            }
            
            // 如果沒有 status，可能是本機檔案
            if FileManager.default.fileExists(atPath: url.path) {
                return .notInCloud
            }
            
        } catch {
            print("ICloudRecordingHelper: Error getting status: \(error)")
        }
        
        return .unknown
    }
    
    /// 取得下載進度 (0.0 ~ 1.0)
    static func downloadProgress(for url: URL) -> Double? {
        // FIXME: 'ubiquitousItemPercentDownloadedKey' is unavailable.
        // Temporarily disabled progress reporting to fix build.
        return nil
    }
}
