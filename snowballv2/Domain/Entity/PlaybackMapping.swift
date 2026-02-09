//
//  PlaybackMapping.swift
//  snowballv2
//
//  播放映射模型 (HomeKit-style Timeline)
//

import Foundation

/// 播放類型
enum PlaybackType: String, Codable {
    case recording  // 有錄影
    case gap        // 無錄影 (空白區間)
}

/// 時間戳 → 播放資訊 的映射
struct PlaybackMapping: Codable {
    let type: PlaybackType
    let url: String?           // 播放 URL (gap 時為 nil)
    let offsetMs: Int?         // 在該片段中的 seek 偏移 (毫秒)
    let segmentStartTs: Int?   // 片段開始時間 (毫秒)
    let segmentEndTs: Int?     // 片段結束時間 (毫秒)
    
    enum CodingKeys: String, CodingKey {
        case type
        case url
        case offsetMs = "offset_ms"           // API 回傳 snake_case
        case segmentStartTs = "segment_start_ts"
        case segmentEndTs = "segment_end_ts"
    }
    
    // MARK: - Computed Properties
    
    /// 是否有可播放的錄影
    var hasRecording: Bool {
        type == .recording && url != nil
    }
    
    /// Seek 偏移 (秒)
    var offsetSeconds: Double {
        guard let ms = offsetMs else { return 0 }
        return Double(ms) / 1000
    }
    
    /// 片段開始時間
    var segmentStartDate: Date? {
        guard let ts = segmentStartTs else { return nil }
        return Date(timeIntervalSince1970: Double(ts) / 1000)
    }
    
    /// 片段結束時間
    var segmentEndDate: Date? {
        guard let ts = segmentEndTs else { return nil }
        return Date(timeIntervalSince1970: Double(ts) / 1000)
    }
}
