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
/// mastering chain (highpass, silence trim, compressor, -14 LUFS loudnorm) off the main thread.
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
        let db = Double(recorder.averagePower(forChannel: 0))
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

        // Run ffmpeg completely off @MainActor so the UI never freezes
        let masteredOK: Bool = await Task.detached(priority: .userInitiated) {
            guard let ffmpegPath = Self.findFFmpeg() else { return false }
            return Self.runBroadcastMastering(ffmpegPath: ffmpegPath, input: rawURL, output: masteredURL)
        }.value

        let finalURL: URL
        if masteredOK {
            try? FileManager.default.removeItem(at: rawURL)
            finalURL = masteredURL
        } else {
            try? FileManager.default.removeItem(at: masteredURL)
            let fallbackURL = destDir.appendingPathComponent("rec_\(clipID)_\(timestamp).wav")
            if FileManager.default.fileExists(atPath: fallbackURL.path) {
                try? FileManager.default.removeItem(at: fallbackURL)
            }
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

    /// Studio Documentary Voice Mastering Chain (De-boom + Presence/Air EQ + Gentle Comp + -14 LUFS):
    /// 1) 110Hz High-pass (cut low rumble / proximity boom)
    /// 2) Gentle FFT denoise (-25dB floor to tame room reverb tail)
    /// 3) Leading & trailing silence trim
    /// 4) 220Hz -4.5dB mud/boom cut (removes boxy room resonance)
    /// 5) 3.2kHz +3.2dB presence boost & 8.5kHz +2.0dB air boost (crisp consonant clarity)
    /// 6) Slower-attack compressor (18ms attack preserves consonant transients)
    /// 7) -14 LUFS loudness normalization at 256kbps AAC 48kHz
    private nonisolated static func runBroadcastMastering(ffmpegPath: String, input: URL, output: URL) -> Bool {
        let filterChain = [
            "highpass=f=110",
            "afftdn=nf=-25:nt=w",
            "silenceremove=start_periods=1:start_silence=0.04:start_threshold=-42dB:detection=peak",
            "areverse",
            "silenceremove=start_periods=1:start_silence=0.06:start_threshold=-42dB:detection=peak",
            "areverse",
            "equalizer=f=220:t=q:w=1.2:g=-4.5",
            "equalizer=f=3200:t=q:w=1.4:g=3.2",
            "equalizer=f=8500:t=q:w=1.0:g=2.0",
            "acompressor=threshold=-18dB:ratio=2.4:attack=18:release=140:makeup=2",
            "loudnorm=I=-14:TP=-1.5:LRA=11",
        ].joined(separator: ",")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = [
            "-nostdin",
            "-y", "-loglevel", "error",
            "-i", input.path,
            "-af", filterChain,
            "-c:a", "aac", "-b:a", "256k", "-ar", "48000",
            output.path,
        ]
        // Crucial on macOS GUI apps: detach stdio so ffmpeg never blocks on TTY/SIGTTIN
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            // Safety watchdog: never allow ffmpeg to hang beyond 15 seconds
            let watchdog = DispatchWorkItem {
                if process.isRunning {
                    process.terminate()
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15, execute: watchdog)
            process.waitUntilExit()
            watchdog.cancel()

            guard process.terminationStatus == 0,
                  let attrs = try? FileManager.default.attributesOfItem(atPath: output.path),
                  let fileSize = attrs[.size] as? Int,
                  fileSize > 1024 else {
                return false
            }
            return true
        } catch {
            return false
        }
    }
}
