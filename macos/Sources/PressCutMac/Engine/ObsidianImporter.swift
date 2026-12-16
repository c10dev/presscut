import Foundation

/// Parses Obsidian Markdown script notes (both Shorts table format and Long-form `> [!quote]` format)
/// into a ready-to-edit PressCutProject, and syncs YAML `status:` back on export.
enum ObsidianImporter {
    static var defaultObsidianProjectsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/iCloud~md~obsidian/Documents/시사유튜브/30_Projects")
    }

    static func parseNote(at url: URL) throws -> PressCutProject {
        let raw = try String(contentsOf: url, encoding: .utf8)
        let lines = raw.components(separatedBy: .newlines)

        // 1. Parse YAML frontmatter
        var format = "shorts"
        var topic = ""
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            for line in lines.dropFirst() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed == "---" { break }
                if trimmed.hasPrefix("format:") {
                    format = trimmed.replacingOccurrences(of: "format:", with: "").trimmingCharacters(in: .whitespaces)
                } else if trimmed.hasPrefix("topic:") {
                    topic = trimmed.replacingOccurrences(of: "topic:", with: "").trimmingCharacters(in: .whitespaces)
                }
            }
        }

        // 2. Parse H1 title
        let title = lines.first(where: { $0.hasPrefix("# ") })?
            .replacingOccurrences(of: "# ", with: "")
            .trimmingCharacters(in: .whitespaces)
            ?? url.deletingPathExtension().lastPathComponent

        let isLongform = (format == "longform")
        let fps = 30
        let width = isLongform ? 1920 : 1080
        let height = isLongform ? 1080 : 1920

        // 3. Try Shorts table rows first; otherwise parse `> [!quote]` long-form blocks
        var clips = parseTableFormat(lines: lines, fps: fps, defaultKicker: topic.isEmpty ? "EDITORIAL" : topic)
        if clips.isEmpty {
            clips = parseQuoteBlockFormat(lines: lines, fps: fps, defaultKicker: topic.isEmpty ? "CHAPTER" : topic)
        }

        if clips.isEmpty {
            clips = [
                CutClip(
                    id: "clip_01",
                    sceneType: "headline_card",
                    kicker: "OBSIDIAN IMPORT",
                    headline: title,
                    accent: "#D9383A",
                    mode: "overlay",
                    text: title,
                    chunks: [title],
                    audio: nil,
                    broll: nil,
                    startFrame: 0,
                    durationInFrames: fps * 4,
                    gapAfterFrames: 5
                )
            ]
        }

        let safeID = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: " ", with: "_")

        var project = PressCutProject(
            id: safeID,
            title: title,
            format: isLongform ? "longform" : "shorts",
            fps: fps,
            width: width,
            height: height,
            totalFrames: 0,
            brandSymbol: "assets/brand_symbol.svg",
            bgm: nil,
            obsidianNotePath: url.path,
            clips: clips
        )
        project.recalculateTimeline()
        return project
    }

    private static func parseTableFormat(lines: [String], fps: Int, defaultKicker: String) -> [CutClip] {
        var clips: [CutClip] = []
        var idx = 1

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("|"), trimmed.hasSuffix("|") else { continue }
            let cols = trimmed
                .split(separator: "|", omittingEmptySubsequences: false)
                .dropFirst()
                .dropLast()
                .map { String($0).trimmingCharacters(in: .whitespaces) }

            guard cols.count >= 2 else { continue }
            let col0 = cleanMarkdown(cols[0])
            let col1 = cleanMarkdown(cols[1])

            // Skip header & divider rows
            if col0.contains("---") || col1.contains("---") || col0.contains("구간") || col1.contains("내레이션") {
                continue
            }
            guard !col1.isEmpty else { continue }

            let headline = cols.count >= 4 ? cleanMarkdown(cols[3]) : col0
            let sentences = splitSentences(col1)
            for (sIdx, sentence) in sentences.enumerated() {
                let chunks = balancedChunks(sentence, maxChars: 19)
                let estFrames = max(fps * 2, Int(Double(sentence.count) / 5.2 * Double(fps)))
                clips.append(
                    CutClip(
                        id: String(format: "clip_%02d", idx),
                        sceneType: "headline_card",
                        kicker: col0.isEmpty ? defaultKicker : col0,
                        headline: headline.isEmpty ? col0 : headline,
                        accent: "#D9383A",
                        mode: sIdx % 2 == 0 ? "overlay" : "full_broll",
                        text: sentence,
                        chunks: chunks,
                        audio: nil,
                        broll: nil,
                        startFrame: 0,
                        durationInFrames: estFrames,
                        gapAfterFrames: 5
                    )
                )
                idx += 1
            }
        }
        return clips
    }

    private static func parseQuoteBlockFormat(lines: [String], fps: Int, defaultKicker: String) -> [CutClip] {
        var clips: [CutClip] = []
        var currentHeading = defaultKicker
        var inQuote = false
        var idx = 1

        for raw in lines {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("### ") {
                currentHeading = cleanMarkdown(trimmed.replacingOccurrences(of: "### ", with: ""))
                inQuote = false
                continue
            }
            if trimmed.hasPrefix("> [!quote]") {
                inQuote = true
                continue
            }
            if inQuote {
                if trimmed.hasPrefix(">") {
                    let body = cleanMarkdown(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
                    guard !body.isEmpty else { continue }
                    let chunks = balancedChunks(body, maxChars: 24)
                    let estFrames = max(fps * 2, Int(Double(body.count) / 5.2 * Double(fps)))
                    clips.append(
                        CutClip(
                            id: String(format: "clip_%02d", idx),
                            sceneType: "headline_card",
                            kicker: defaultKicker,
                            headline: currentHeading,
                            accent: "#D9383A",
                            mode: idx % 2 == 0 ? "full_broll" : "overlay",
                            text: body,
                            chunks: chunks,
                            audio: nil,
                            broll: nil,
                            startFrame: 0,
                            durationInFrames: estFrames,
                            gapAfterFrames: 5
                        )
                    )
                    idx += 1
                } else {
                    inQuote = false
                }
            }
        }
        return clips
    }

    /// Update YAML frontmatter `status:` in the linked Obsidian note (e.g., scripting -> editing)
    static func syncStatus(notePath: String?, newStatus: String) {
        guard let notePath, !notePath.isEmpty else { return }
        let url = URL(fileURLWithPath: notePath)
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return }
        var lines = content.components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return }

        var updated = false
        for i in 1..<lines.count {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed == "---" { break }
            if trimmed.hasPrefix("status:") {
                lines[i] = "status: \(newStatus)"
                updated = true
                break
            }
        }
        if updated {
            try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private static func cleanMarkdown(_ s: String) -> String {
        s.replacingOccurrences(of: "<br>", with: " ")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"“”"))
    }

    private static func splitSentences(_ text: String) -> [String] {
        var result: [String] = []
        var buf = ""
        for ch in text {
            buf.append(ch)
            if ch == "." || ch == "?" || ch == "!" {
                let s = buf.trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { result.append(s) }
                buf = ""
            }
        }
        let rem = buf.trimmingCharacters(in: .whitespaces)
        if !rem.isEmpty { result.append(rem) }
        return result.isEmpty ? [text] : result
    }

    private static func balancedChunks(_ text: String, maxChars: Int) -> [String] {
        if text.count <= maxChars { return [text] }
        let words = text.split(separator: " ").map(String.init)
        let num = Int(ceil(Double(text.count) / Double(maxChars)))
        let target = Int(ceil(Double(text.count) / Double(max(1, num))))
        var out: [String] = []
        var cur = ""
        for (i, w) in words.enumerated() {
            let rem = words.count - 1 - i
            if cur.isEmpty {
                cur = w
            } else if (cur.count + 1 + w.count) <= target + 3 || (rem == 0 && w.count <= 5) {
                cur += " " + w
            } else {
                out.append(cur)
                cur = w
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}
