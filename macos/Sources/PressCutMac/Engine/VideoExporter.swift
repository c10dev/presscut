import AVFoundation
import AppKit
import CoreVideo
import Foundation
import SwiftUI

enum ExportError: Error, LocalizedError {
    case writerFailed(String)
    case pixelBufferFailed
    case muxFailed(String)

    var errorDescription: String? {
        switch self {
        case .writerFailed(let msg): return "AVAssetWriter failed: \(msg)"
        case .pixelBufferFailed: return "Failed to allocate CVPixelBuffer"
        case .muxFailed(let msg): return "Audio/video mux failed: \(msg)"
        }
    }
}

enum VideoExporter {
    /// Renders SwiftUI PreviewCanvasView frames via AVAssetWriter (hardware H.264)
    /// and muxes per-clip audio tracks via AVMutableComposition into a final MP4.
    static func export(
        project: PressCutProject,
        projectRoot: URL,
        outputURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let tempVideoURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("presscut_video_\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: tempVideoURL) }

        let width = project.width
        let height = project.height
        let fps = max(1, project.fps)

        let writer = try AVAssetWriter(outputURL: tempVideoURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 8_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )

        guard writer.canAdd(input) else { throw ExportError.writerFailed("Cannot add video input") }
        writer.add(input)
        guard writer.startWriting() else {
            throw ExportError.writerFailed(writer.error?.localizedDescription ?? "Unknown")
        }
        writer.startSession(atSourceTime: .zero)

        let resolver: @Sendable (String?) -> URL? = { rel in
            guard let rel, !rel.isEmpty else { return nil }
            if rel.hasPrefix("/") { return URL(fileURLWithPath: rel) }
            return projectRoot.appendingPathComponent("public").appendingPathComponent(rel)
        }

        for frame in 0..<project.totalFrames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }

            let cgImage: CGImage = try await MainActor.run {
                try autoreleasepool {
                    let view = PreviewCanvasView(project: project, frame: frame, resolveURL: resolver)
                        .frame(width: CGFloat(width), height: CGFloat(height))
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 1.0
                    guard let img = renderer.cgImage else {
                        throw ExportError.pixelBufferFailed
                    }
                    return img
                }
            }

            try autoreleasepool {
                guard let pb = makePixelBuffer(from: cgImage, width: width, height: height) else {
                    throw ExportError.pixelBufferFailed
                }
                let pts = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
                adaptor.append(pb, withPresentationTime: pts)
            }

            if frame % 15 == 0 {
                onProgress(Double(frame) / Double(max(1, project.totalFrames)) * 0.85)
            }
        }

        input.markAsFinished()
        await writer.finishWriting()
        if writer.status == .failed {
            throw ExportError.writerFailed(writer.error?.localizedDescription ?? "Writer failed")
        }

        // Mux silent video + per-clip audio tracks
        onProgress(0.9)
        try await muxAudioAndVideo(
            videoURL: tempVideoURL,
            project: project,
            resolveURL: resolver,
            outputURL: outputURL
        )
        onProgress(1.0)
    }

    private static func makePixelBuffer(from cgImage: CGImage, width: Int, height: Int) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32ARGB,
            attrs as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pb = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pb
    }

    private static func muxAudioAndVideo(
        videoURL: URL,
        project: PressCutProject,
        resolveURL: (String?) -> URL?,
        outputURL: URL
    ) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: videoURL)
        let videoDuration = try await videoAsset.load(.duration)

        if let srcVideoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
           let compVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try compVideoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: videoDuration), of: srcVideoTrack, at: .zero)
        }

        let compAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let fps = CMTimeScale(max(1, project.fps))

        for clip in project.clips {
            guard let audioURL = resolveURL(clip.audio),
                  FileManager.default.fileExists(atPath: audioURL.path) else { continue }
            let audioAsset = AVURLAsset(url: audioURL)
            guard let srcAudioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else { continue }
            let clipDur = CMTime(value: CMTimeValue(clip.durationInFrames), timescale: fps)
            let assetDur = try await audioAsset.load(.duration)
            let insertDur = CMTimeMinimum(clipDur, assetDur)
            let startTime = CMTime(value: CMTimeValue(clip.startFrame), timescale: fps)
            try? compAudioTrack?.insertTimeRange(CMTimeRange(start: .zero, duration: insertDur), of: srcAudioTrack, at: startTime)
        }

        var audioMixParams: [AVMutableAudioMixInputParameters] = []

        // Optional BGM Track (looped across full video duration at configured documentary volume)
        if let bgm = project.bgm,
           let bgmURL = resolveURL(bgm.src),
           FileManager.default.fileExists(atPath: bgmURL.path),
           let bgmTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let bgmAsset = AVURLAsset(url: bgmURL)
            if let srcBgmTrack = try await bgmAsset.loadTracks(withMediaType: .audio).first {
                let bgmDur = try await bgmAsset.load(.duration)
                if CMTimeGetSeconds(bgmDur) > 0.1 {
                    var cursor = CMTime.zero
                    while cursor < videoDuration {
                        let remaining = CMTimeSubtract(videoDuration, cursor)
                        let slice = CMTimeMinimum(bgmDur, remaining)
                        try? bgmTrack.insertTimeRange(CMTimeRange(start: .zero, duration: slice), of: srcBgmTrack, at: cursor)
                        cursor = CMTimeAdd(cursor, slice)
                    }
                    let params = AVMutableAudioMixInputParameters(track: bgmTrack)
                    params.setVolume(Float(max(0, min(1, bgm.volume))), at: .zero)
                    audioMixParams.append(params)
                }
            }
        }

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.muxFailed("Unable to create AVAssetExportSession")
        }
        if !audioMixParams.isEmpty {
            let audioMix = AVMutableAudioMix()
            audioMix.inputParameters = audioMixParams
            exportSession.audioMix = audioMix
        }
        try await exportSession.export(to: outputURL, as: .mp4)
    }
}
