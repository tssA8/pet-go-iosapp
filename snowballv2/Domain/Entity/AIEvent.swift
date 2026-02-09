//
//  AIEvent.swift
//  snowballv2
//
//  AI 偵測事件模型 (Person/Cat/Dog/Car)
//

import Foundation

/// AI 偵測事件類型
enum AIEventLabel: String, Codable {
    case person
    case cat
    case dog
    case car
}

/// AI 偵測事件
struct AIEvent: Codable, Identifiable {
    let eventId: String
    let cameraId: String
    let label: AIEventLabel
    let score: Double
    let startTs: Int64      // Unix seconds
    let endTs: Int64?       // Unix seconds (optional)
    
    var id: String { eventId }
    
    enum CodingKeys: String, CodingKey {
        case eventId = "event_id"
        case cameraId = "camera_id"
        case label
        case score
        case startTs = "start_ts"
        case endTs = "end_ts"
    }
    
    // MARK: - Computed Properties
    
    /// 開始時間
    var startDate: Date {
        Date(timeIntervalSince1970: Double(startTs))
    }
    
    /// 結束時間
    var endDate: Date? {
        guard let ts = endTs else { return nil }
        return Date(timeIntervalSince1970: Double(ts))
    }
    
    /// 開始時間 (milliseconds) - 方便跟 timeline 比較
    var startTsMs: Int {
        Int(startTs * 1000)
    }
    
    /// 是人
    var isPerson: Bool { label == .person }
    
    /// 是貓
    var isCat: Bool { label == .cat }
    
    /// 顯示用 emoji
    var emoji: String {
        switch label {
        case .person: return "👤"
        case .cat: return "🐱"
        case .dog: return "🐕"
        case .car: return "🚗"
        }
    }
}
