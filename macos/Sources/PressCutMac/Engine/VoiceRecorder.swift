import AVFoundation
import Foundation

enum VoiceRecorderError: Error, LocalizedError {
    case permissionDenied
    case recorderInitFailed
    case noActiveRecording

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "마이크 권한이 필요합니다 (시스템 설정 → 개인정보 보호 및 보안 → 마이크)."
        case .recorderInitFailed:
            return "마이크 녹음기를 초기화할 수 없습니다."
        case .noActiveRecording:
            return "진행 중인 녹음이 없습니다."
        }
    }
}

/// Records clean 48kHz PCM WAV from the Mac microphone and runs a 4-stage broadcast
/// mastering chain (highpass, silence trim, compressor, -14 LUFS loudnorm) via ffmpeg.
@MainActor
final class VoiceRecorder {
    private var recorder: AVAudioRecorder?
    private var rawURL: URL?

    func startRecording(tempDir: URL) async throws {
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { throw VoiceRecorderError.permissionDenied }

        let fileURL = tempDir.appendingPathComponent("presscut_raw_\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 48_000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]

        let rec = try AVAudioRecorder(url: fileURL, settings: settings)
        rec.isMeteringEnabled = true
        guard rec.prepareToRecord(), rec.record() else {
            throw VoiceRecorderError.recorderInitFailed
        }
        self.recorder = rec
        self.rawURL = fileURL
    }

    /// Returns normalized mic level in 0.0...1.0 for live meter UI
    func currentLevel() -> Double {
        guard let recorder, recorder.isRecording else { return 0 }
        recorder.updateMeters()
        let db = Double(recorder.averagePower(forChannel: 0)) // -160 ... 0 dB
        return max(0, min(1, (db + 55.0) / 55.0))
    }

    func stopAndMaster(destDir: URL, clipID: String) async throws -> (fileURL: URL, durationSec: Double) {
        guard let recorder, let rawURL else {
            throw VoiceRecorderError.noActiveRecording
        }
        recorder.stop()
        self.recorder = nil
        self.rawURL = nil

        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let timestamp = Int(Date().timeIntervalSince1970)
        let masteredURL = destDir.appendingPathComponent("rec_\(clipID)_\(timestamp).m4a")

        let finalURL: URL
        if let ffmpegPath = Self.findFFmpeg(),
           Self.runBroadcastMastering(ffmpegPath: ffmpegPath, input: rawURL, output: masteredURL) {
            try? FileManager.default.removeItem(at: rawURL)
            finalURL = masteredURL
        } else {
            // Graceful fallback if ffmpeg is unavailable
            let fallbackURL = destDir.appendingPathComponent("rec_\(clipID)_\(timestamp).wav")
            try FileManager.default.moveItem(at: rawURL, to: fallbackURL)
            finalURL = fallbackURL
        }

        let asset = AVURLAsset(url: finalURL)
        let duration = try await asset.load(.duration)
        let sec = max(0.5, CMTimeGetSeconds(duration))
        return (finalURL, sec)
    }

    private nonisolated static func findFFmpeg() -> String? {
        for candidate in ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"] {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// 4-Stage YouTube Broadcast Voice Mastering:
    /// 1) 80Hz High-pass (rumble/AC cut)
    /// 2) Leading & trailing silence trim (snappy pacing)
    /// 3) Broadcast dynamic compressor (consistent volume)
    /// 4) -14 LUFS loudness normalization (YouTube standard)
    private nonisolated static func runBroadcastMastering(ffmpegPath: String, input: URL, output: URL) -> Bool {
        let filterChain = [
            "highpass=f=80",
            "silenceremove=start_periods=1:start_silence=0.04:start_threshold=-42dB:detection=peak",
            "areverse",
            "silenceremove=start_periods=1:start_silence=0.06:start_threshold=-42dB:detection=peak",
            "areverse",
            "acompressor=threshold=-20dB:ratio=3:attack=10:release=120:makeup=3",
            "loudnorm=I=-14:TP=-1.5:LRA=11",
        ].joined(separator: ",")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = [
            "-y", "-loglevel", "error",
            "-i", input.path,
            "-af", filterChain,
            "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
            output.path,
        ]
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0 && FileManager.default.fileExists(atPath: output.path)
        } catch {
            return false
        }
    }
}
