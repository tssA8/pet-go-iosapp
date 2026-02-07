//
//  ScryptedRecorder.swift
//  snowballv2
//
//  RTSP Recording using ffmpeg-kit
//

import Foundation
import Photos
import ffmpegkit

enum RecorderState: Equatable {
    case idle
    case recording(outputURL: URL)
    case stopping
    case failed(message: String)
}

final class ScryptedRecorder: ObservableObject {
    @Published private(set) var state: RecorderState = .idle

    private var session: FFmpegSession?
    private var currentOutputURL: URL?

    // RTSP URL - hardcoded for now, can be made configurable
    var rtspURL: String = "rtsp://192.168.1.110:59175/4d0ba3b0935a6885"

    /// 開始錄影：輸出 mp4 到 tmp
    func startRecording() {
        guard case .idle = state else { return }

        let outputURL = makeOutputURL()
        currentOutputURL = outputURL
        state = .recording(outputURL: outputURL)

        // ✅ 盡量不轉碼：-c copy（省 CPU、省電、速度快）
        // ✅ RTSP 常見需要 TCP：-rtsp_transport tcp
        // ✅ iOS 播放/相簿相容性：-movflags +faststart
        let cmd = """
        -hide_banner -loglevel error \
        -rtsp_transport tcp -i "\(rtspURL)" \
        -fflags +genpts \
        -c copy -movflags +faststart \
        "\(outputURL.path)"
        """

        print("ScryptedRecorder: Starting FFmpeg with command: \(cmd)")

        session = FFmpegKit.executeAsync(cmd) { [weak self] session in
            guard let self else { return }
            let rc = session?.getReturnCode()

            DispatchQueue.main.async {
                // 如果是 user stop，通常 rc 會是非 0（因為 cancel），這裡用 state 判斷比較準
                if case .stopping = self.state {
                    // stopRecording() 會負責存檔
                    return
                }

                if let rc, ReturnCode.isSuccess(rc) {
                    // 理論上長錄不會自然結束，除非串流中斷
                    self.state = .idle
                } else {
                    let failStack = session?.getFailStackTrace() ?? "Unknown error"
                    print("ScryptedRecorder: FFmpeg failed: \(failStack)")
                    self.state = .failed(message: failStack)
                    self.currentOutputURL = nil
                }
            }
        }
    }

    /// 停止錄影：cancel ffmpeg，然後存相簿
    func stopRecording() async {
        guard case .recording = state, let outputURL = currentOutputURL else { return }

        DispatchQueue.main.async {
            self.state = .stopping
        }

        print("ScryptedRecorder: Stopping recording...")

        // 停止 ffmpeg
        session?.cancel()
        session = nil

        // 等檔案 flush（避免太快存相簿抓到空檔）
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5s

        // 檢查檔案存在
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            print("ScryptedRecorder: Output file not found!")
            DispatchQueue.main.async {
                self.state = .failed(message: "Output file not found: \(outputURL.lastPathComponent)")
                self.currentOutputURL = nil
            }
            return
        }

        // Check file size
        let attrs = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = attrs?[.size] as? Int64 ?? 0
        print("ScryptedRecorder: Output file size: \(size) bytes")

        if size < 1000 {
            print("ScryptedRecorder: File too small, recording may have failed")
            DispatchQueue.main.async {
                self.state = .failed(message: "Recording too short or failed (file size: \(size) bytes)")
                self.currentOutputURL = nil
            }
            return
        }

        do {
            try await saveToPhotoLibrary(videoURL: outputURL)
            print("ScryptedRecorder: Saved to Photos! ✅")
            // 存完刪 tmp 檔
            try? FileManager.default.removeItem(at: outputURL)

            DispatchQueue.main.async {
                self.state = .idle
                self.currentOutputURL = nil
            }
        } catch {
            print("ScryptedRecorder: Save to Photos failed: \(error)")
            DispatchQueue.main.async {
                self.state = .failed(message: "Save to Photos failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Helpers

    private func makeOutputURL() -> URL {
        let ts = Int(Date().timeIntervalSince1970)
        let filename = "scrypted_\(ts).mp4"
        return FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    }

    private func requestPhotoAddOnlyPermission() async throws {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .authorized || status == .limited { return }

        let newStatus = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        if newStatus != .authorized && newStatus != .limited {
            throw NSError(domain: "PhotosPermission", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Photo Library permission not granted."
            ])
        }
    }

    private func saveToPhotoLibrary(videoURL: URL) async throws {
        try await requestPhotoAddOnlyPermission()

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)
            }, completionHandler: { success, error in
                if let error { cont.resume(throwing: error); return }
                if success { cont.resume(); return }
                cont.resume(throwing: NSError(domain: "PhotosSave", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Unknown save failure."
                ]))
            })
        }
    }
}
