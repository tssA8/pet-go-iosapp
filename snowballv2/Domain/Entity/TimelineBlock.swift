//
//  TimelineBlock.swift
//  snowballv2
//
//  時間軸區塊模型 (HomeKit-style Timeline)
//

import Foundation

/// 時間軸上的錄影區塊
struct TimelineBlock: Codable, Identifiable {
    let id: Int           // recordingId
    let startTs: Int      // 開始時間 (milliseconds)
    let endTs: Int        // 結束時間 (milliseconds)
    let label: String     // 類型標籤 (recording / motion / etc.)
    
    enum CodingKeys: String, CodingKey {
        case id = "recording_id"      // API 回傳 snake_case
        case startTs = "start_ts"
        case endTs = "end_ts"
        case label
    }
    
    // MARK: - Computed Properties
    
    /// 開始時間
    var startDate: Date {
        Date(timeIntervalSince1970: Double(startTs) / 1000)
    }
    
    /// 結束時間
    var endDate: Date {
        Date(timeIntervalSince1970: Double(endTs) / 1000)
    }
    
    /// 區塊長度 (毫秒)
    var durationMs: Int {
        endTs - startTs
    }
    
    /// 區塊長度 (秒)
    var durationSeconds: Double {
        Double(durationMs) / 1000
    }
    
    /// 檢查某時間戳是否在此區塊內
    func contains(timestamp: Int) -> Bool {
        timestamp >= startTs && timestamp <= endTs
    }
}
