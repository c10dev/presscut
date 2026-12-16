import AVFoundation
import AppKit
import Foundation

/// Thread-safe in-memory cache for still B-roll images and decoded video frames.
/// Eliminates 30fps repeated disk I/O and JPEG decoding during playback & export.
final class MediaCache: @unchecked Sendable {
    static let shared = MediaCache()

    private let imageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        cache.totalCostLimit = 256 * 1024 * 1024 // 256 MB cap
        return cache
    }()

    private let generatorLock = NSLock()
    private var generators: [String: AVAssetImageGenerator] = [:]

    private init() {}

    func isVideoFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "mp4" || ext == "mov" || ext == "m4v" || ext == "webm"
    }

    func stillImage(for url: URL) -> NSImage? {
        let key = url.path as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        guard let img = NSImage(contentsOf: url) else { return nil }
        let cost = Int(img.size.width * img.size.height * 4)
        imageCache.setObject(img, forKey: key, cost: max(1, cost))
        return img
    }

    func videoFrame(for url: URL, atSeconds seconds: Double) -> NSImage? {
        // Quantize to 15fps buckets for smooth scrubbing with bounded cache size
        let bucket = Int((max(0, seconds) * 15.0).rounded())
        let key = "\(url.path)#\(bucket)" as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }

        let gen = imageGenerator(for: url)
        let time = CMTime(seconds: Double(bucket) / 15.0, preferredTimescale: 600)
        guard let cg = try? gen.copyCGImage(at: time, actualTime: nil) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        imageCache.setObject(img, forKey: key, cost: cg.width * cg.height * 4)
        return img
    }

    func mediaImage(for url: URL, localFrame: Int, fps: Int, startFrom: Double = 0) -> NSImage? {
        if isVideoFile(url) {
            let sec = startFrom + Double(max(0, localFrame)) / Double(max(1, fps))
            return videoFrame(for: url, atSeconds: sec)
        }
        return stillImage(for: url)
    }

    private func imageGenerator(for url: URL) -> AVAssetImageGenerator {
        generatorLock.lock()
        defer { generatorLock.unlock() }
        if let existing = generators[url.path] {
            return existing
        }
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        generators[url.path] = gen
        return gen
    }

    func clear() {
        imageCache.removeAllObjects()
        generatorLock.lock()
        generators.removeAll()
        generatorLock.unlock()
    }
}
