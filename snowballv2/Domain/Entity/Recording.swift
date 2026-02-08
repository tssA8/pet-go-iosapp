//
//  Recording.swift
//  snowballv2
//
//  錄影片段資料模型 (NVR Playback API)
//

import Foundation

struct Recording: Codable, Identifiable {
    let id: Int
    let cameraId: String
    let startTs: Int      // Unix timestamp
    let endTs: Int
    let path: String      // 相對路徑 (e.g., "recordings/cam1/20260207_120000.mp4")
    let size: Int         // 檔案大小 bytes
    
    enum CodingKeys: String, CodingKey {
        case id
        case cameraId = "camera_id"
        case startTs = "start_ts"
        case endTs = "end_ts"
        case size = "size_bytes"
        case path
    }
    
    // MARK: - Computed Properties
    
    /// 開始時間
    var startDate: Date {
        Date(timeIntervalSince1970: TimeInterval(startTs))
    }
    
    /// 結束時間
    var endDate: Date {
        Date(timeIntervalSince1970: TimeInterval(endTs))
    }
    
    /// 片段長度 (秒)
    var duration: Int {
        endTs - startTs
    }
    
    /// 格式化顯示時間
    var formattedStartTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: startDate)
    }
    
    /// 格式化片段長度
    var formattedDuration: String {
        if duration < 60 {
            return "\(duration)s"
        } else {
            let mins = duration / 60
            let secs = duration % 60
            return secs > 0 ? "\(mins)m \(secs)s" : "\(mins)m"
        }
    }
    
    /// 格式化檔案大小
    var formattedSize: String {
        let mb = Double(size) / 1_048_576
        if mb < 1 {
            return String(format: "%.1f KB", Double(size) / 1024)
        } else {
            return String(format: "%.1f MB", mb)
        }
    }
}

// MARK: - API Response Wrapper

struct RecordingsResponse: Decodable {
    let recordings: [Recording]
}
