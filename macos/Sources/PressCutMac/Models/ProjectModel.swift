import Foundation
import SwiftUI

struct BrollItem: Codable, Equatable, Identifiable, Sendable {
    var id: String { src + (label ?? "") }
    var src: String
    var label: String?
    var credit: String?
    var startFrom: Double?
}

struct BrollConfig: Codable, Equatable, Sendable {
    var src: String?
    var credit: String?
    var startFrom: Double?
    var cuts: [BrollItem]?
    var layout: String? // "split" | "triptych"
    var items: [BrollItem]?
}

struct CutClip: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var sceneType: String
    var kicker: String
    var headline: String
    var accent: String
    var mode: String // "overlay" | "full_broll"
    var text: String
    var chunks: [String]
    var audio: String?
    var broll: BrollConfig?
    var startFrame: Int
    var durationInFrames: Int
    var gapAfterFrames: Int
}

struct BgmConfig: Codable, Equatable, Sendable {
    var src: String
    var volume: Double // 0.0 ... 1.0 (default ~0.12 for documentary narration)
}

struct PressCutProject: Codable, Equatable, Sendable {
    var id: String
    var title: String
    var format: String // "shorts" | "longform"
    var fps: Int
    var width: Int
    var height: Int
    var totalFrames: Int
    var brandSymbol: String?
    var bgm: BgmConfig?
    var obsidianNotePath: String?
    var clips: [CutClip]

    mutating func recalculateTimeline() {
        var cursor = 0
        for idx in clips.indices {
            clips[idx].durationInFrames = max(15, clips[idx].durationInFrames)
            clips[idx].gapAfterFrames = max(0, clips[idx].gapAfterFrames)
            clips[idx].startFrame = cursor
            cursor += clips[idx].durationInFrames + clips[idx].gapAfterFrames
        }
        totalFrames = max(fps * 2, cursor + fps)
    }

    func activeClip(at frame: Int) -> (index: Int, clip: CutClip)? {
        guard !clips.isEmpty else { return nil }
        var chosen = 0
        for i in clips.indices {
            if frame >= clips[i].startFrame {
                chosen = i
            }
        }
        return (chosen, clips[chosen])
    }
}

enum SceneCatalog {
    static let all: [(id: String, label: String)] = [
        ("headline_card", "Headline Card"),
        ("radar_blackout", "Orbital Radar + Data"),
        ("coldwar_vs_leo", "Era Comparison"),
        ("three_powers", "3-Row Dossier"),
        ("debris_counter", "Metric Counter"),
        ("editorial_quote", "Editorial Pull Quote"),
    ]
}

extension Color {
    static let pcInk = Color(red: 11/255, green: 12/255, blue: 14/255)
    static let pcPaper = Color(red: 243/255, green: 239/255, blue: 230/255)
    static let pcVermilion = Color(red: 217/255, green: 56/255, blue: 58/255)
    static let pcSteel = Color(red: 108/255, green: 168/255, blue: 214/255)
    static let pcAmber = Color(red: 226/255, green: 168/255, blue: 59/255)

    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

func formatTimecode(frame: Int, fps: Int) -> String {
    let clamped = max(0, frame)
    let totalSec = clamped / max(1, fps)
    let mins = totalSec / 60
    let secs = totalSec % 60
    let rem = clamped % max(1, fps)
    return String(format: "%02d:%02d.%02d", mins, secs, rem)
}
