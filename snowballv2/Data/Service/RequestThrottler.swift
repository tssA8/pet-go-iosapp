//
//  RequestThrottler.swift
//  snowballv2
//
//  請求節流器 (用於 Timeline Scrubbing)
//

import Foundation

/// Actor-based request throttler for smooth scrubbing
/// Prevents excessive API calls during rapid user interactions
actor RequestThrottler {
    private var lastRequestTime: Date = .distantPast
    private let minInterval: TimeInterval
    
    /// Initialize with minimum interval between requests
    /// - Parameter minInterval: Minimum seconds between allowed requests (default: 200ms)
    init(minInterval: TimeInterval = 0.2) {
        self.minInterval = minInterval
    }
    
    /// Check if enough time has passed to make a new request
    /// - Returns: true if request should proceed, false if throttled
    func shouldRequest() -> Bool {
        let now = Date()
        if now.timeIntervalSince(lastRequestTime) >= minInterval {
            lastRequestTime = now
            return true
        }
        return false
    }
    
    /// Force update the last request time (for when request completes)
    func markCompleted() {
        lastRequestTime = Date()
    }
    
    /// Reset the throttler state
    func reset() {
        lastRequestTime = .distantPast
    }
}

/// Debouncer for final scrub action (when user lifts finger)
actor RequestDebouncer {
    private var pendingTask: Task<Void, Never>?
    private let delay: TimeInterval
    
    init(delay: TimeInterval = 0.3) {
        self.delay = delay
    }
    
    /// Debounce an action - cancels previous pending action
    func debounce(action: @escaping () async -> Void) {
        pendingTask?.cancel()
        pendingTask = Task {
            do {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                if !Task.isCancelled {
                    await action()
                }
            } catch {
                // Cancelled, do nothing
            }
        }
    }
    
    /// Cancel any pending debounced action
    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
    }
}
