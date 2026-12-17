import AVFoundation
import AppKit
import Foundation
import Observation
import QuartzCore

@MainActor
@Observable
final class EditorStore {
    var project: PressCutProject
    var projectRoot: URL
    var projectFileURL: URL
    var selectedClipID: String?
    var currentFrame: Int = 0
    var isPlaying: Bool = false
    var statusMessage: String = "Ready"
    var isExporting: Bool = false
    var exportProgress: Double = 0
    var isRecording: Bool = false
    var isMasteringAudio: Bool = false
    var recordingLevel: Double = 0

    private let voiceRecorder = VoiceRecorder()
    private var meterTimer: Timer?

    // Undo / Redo snapshot stacks (capped at 50 steps)
    private var undoStack: [PressCutProject] = []
    private var redoStack: [PressCutProject] = []
    private let maxUndoSteps = 50

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    // Drift-free wall-clock playback state
    private var timer: Timer?
    private var playbackStartHostTime: CFTimeInterval = 0
    private var playbackStartFrame: Int = 0
    private var audioPlayer: AVAudioPlayer?
    private var bgmPlayer: AVAudioPlayer?
    private var playingClipID: String?

    // Live JSON Hot-Reload + Localhost AI Bridge
    private var fileWatchTimer: Timer?
    private var lastKnownModDate: Date?
    private var aiBridge: AIBridgeServer?
    var aiBridgePort: UInt16 = 4199

    init() {
        let root = EditorStore.detectProjectRoot()
        self.projectRoot = root
        let fileURL = root.appendingPathComponent("projects/shorts_01.json")
        self.projectFileURL = fileURL

        if let data = try? Data(contentsOf: fileURL),
           var loaded = try? JSONDecoder().decode(PressCutProject.self, from: data) {
            loaded.recalculateTimeline()
            self.project = loaded
            self.selectedClipID = loaded.clips.first?.id
        } else {
            var fallback = PressCutProject(
                id: "untitled",
                title: "PressCut Editorial Project",
                format: "shorts",
                fps: 30,
                width: 1080,
                height: 1920,
                totalFrames: 180,
                brandSymbol: nil,
                clips: [
                    CutClip(
                        id: "clip_01",
                        sceneType: "headline_card",
                        kicker: "EDITORIAL",
                        headline: "첫 번째 컷을 편집하세요",
                        accent: "#D9383A",
                        mode: "overlay",
                        text: "PressCut Native macOS Cut-Editor",
                        chunks: ["PressCut Native macOS Cut-Editor"],
                        audio: nil,
                        broll: nil,
                        startFrame: 0,
                        durationInFrames: 120,
                        gapAfterFrames: 5
                    )
                ]
            )
            fallback.recalculateTimeline()
            self.project = fallback
            self.selectedClipID = fallback.clips.first?.id
        }

        self.lastKnownModDate = Self.fileModDate(fileURL)
        startFileWatcher()
        let bridge = AIBridgeServer(port: aiBridgePort, store: self)
        bridge.start()
        self.aiBridge = bridge
    }

    private static func fileModDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    private func startFileWatcher() {
        fileWatchTimer?.invalidate()
        fileWatchTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkExternalProjectChange()
            }
        }
    }

    private func checkExternalProjectChange() {
        guard let mod = Self.fileModDate(projectFileURL), mod != lastKnownModDate else { return }
        lastKnownModDate = mod
        guard let data = try? Data(contentsOf: projectFileURL),
              var reloaded = try? JSONDecoder().decode(PressCutProject.self, from: data) else { return }
        reloaded.recalculateTimeline()
        if reloaded == project { return }

        recordUndoSnapshot()
        project = reloaded
        if let sid = selectedClipID, !project.clips.contains(where: { $0.id == sid }) {
            selectedClipID = project.clips.first?.id
        }
        currentFrame = min(currentFrame, max(0, project.totalFrames - 1))
        statusMessage = "Hot-reloaded from disk (⌘Z to undo)"
    }

    /// Apply a structured patch from AIBridgeServer (always protected by Undo snapshot)
    func applyAIEdit(clipID: String, patch: [String: Any]) -> Bool {
        guard let idx = project.clips.firstIndex(where: { $0.id == clipID }) else { return false }
        recordUndoSnapshot()
        var clip = project.clips[idx]
        if let mode = patch["mode"] as? String { clip.mode = mode }
        if let sceneType = patch["sceneType"] as? String { clip.sceneType = sceneType }
        if let kicker = patch["kicker"] as? String { clip.kicker = kicker }
        if let headline = patch["headline"] as? String { clip.headline = headline }
        if let duration = patch["durationInFrames"] as? Int { clip.durationInFrames = duration }
        if let gap = patch["gapAfterFrames"] as? Int { clip.gapAfterFrames = gap }
        if let chunks = patch["chunks"] as? [String], !chunks.isEmpty {
            clip.chunks = chunks
            clip.text = chunks.joined(separator: " ")
        } else if let text = patch["text"] as? String {
            clip.text = text
        }
        if let brollSrc = patch["brollSrc"] as? String {
            var b = clip.broll ?? BrollConfig()
            b.src = brollSrc
            b.layout = nil
            b.items = nil
            b.cuts = nil
            if let credit = patch["brollCredit"] as? String { b.credit = credit }
            clip.broll = b
        }
        project.clips[idx] = clip
        project.recalculateTimeline()
        selectedClipID = clipID
        statusMessage = "AI edited \(clipID) (⌘Z to undo)"
        return true
    }

    static func detectProjectRoot() -> URL {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        if FileManager.default.fileExists(atPath: cwd.appendingPathComponent("projects").path) {
            return cwd
        }
        let parent = cwd.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: parent.appendingPathComponent("projects").path) {
            return parent
        }
        return cwd
    }

    func resolvePublicURL(_ relativePath: String?) -> URL? {
        guard let relativePath, !relativePath.isEmpty else { return nil }
        if relativePath.hasPrefix("/") {
            return URL(fileURLWithPath: relativePath)
        }
        return projectRoot.appendingPathComponent("public").appendingPathComponent(relativePath)
    }

    // MARK: - Undo / Redo

    private func recordUndoSnapshot() {
        if undoStack.last == project { return }
        undoStack.append(project)
        if undoStack.count > maxUndoSteps {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(project)
        project = previous
        if let sid = selectedClipID, !project.clips.contains(where: { $0.id == sid }) {
            selectedClipID = project.clips.first?.id
        }
        currentFrame = min(currentFrame, max(0, project.totalFrames - 1))
        statusMessage = "Undone"
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        if let sid = selectedClipID, !project.clips.contains(where: { $0.id == sid }) {
            selectedClipID = project.clips.first?.id
        }
        currentFrame = min(currentFrame, max(0, project.totalFrames - 1))
        statusMessage = "Redone"
    }

    // MARK: - Drift-Free Playback

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        guard !isPlaying else { return }
        if currentFrame >= project.totalFrames - 1 {
            currentFrame = 0
        }
        isPlaying = true
        playbackStartHostTime = CACurrentMediaTime()
        playbackStartFrame = currentFrame
        syncAudioForCurrentFrame(forceStart: true)
        startBgmIfConfigured()

        // Poll at 60Hz, computing frame strictly from CACurrentMediaTime() so audio never drifts
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickFrame()
            }
        }
    }

    func pause() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        audioPlayer?.stop()
        bgmPlayer?.stop()
        playingClipID = nil
    }

    func seek(to frame: Int) {
        let clamped = max(0, min(project.totalFrames - 1, frame))
        currentFrame = clamped
        if isPlaying {
            playbackStartHostTime = CACurrentMediaTime()
            playbackStartFrame = clamped
            syncAudioForCurrentFrame(forceStart: true)
            startBgmIfConfigured()
        } else {
            audioPlayer?.stop()
            bgmPlayer?.stop()
            playingClipID = nil
        }
    }

    private func startBgmIfConfigured() {
        bgmPlayer?.stop()
        bgmPlayer = nil
        guard let bgm = project.bgm,
              let url = resolvePublicURL(bgm.src),
              FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = Float(max(0, min(1, bgm.volume)))
            let sec = Double(currentFrame) / Double(max(1, project.fps))
            if p.duration > 0 {
                p.currentTime = sec.truncatingRemainder(dividingBy: p.duration)
            }
            p.prepareToPlay()
            p.play()
            bgmPlayer = p
        } catch {
            statusMessage = "BGM error: \(error.localizedDescription)"
        }
    }

    func setBgmVolume(_ vol: Double) {
        guard project.bgm != nil else { return }
        project.bgm?.volume = max(0, min(1, vol))
        bgmPlayer?.volume = Float(max(0, min(1, vol)))
    }

    func removeBgm() {
        guard project.bgm != nil else { return }
        recordUndoSnapshot()
        bgmPlayer?.stop()
        bgmPlayer = nil
        project.bgm = nil
        statusMessage = "Removed BGM"
    }

    func toggleRecordingForSelectedClip() {
        if isRecording {
            stopAndMasterRecording()
        } else {
            startRecordingForSelectedClip()
        }
    }

    private func startRecordingForSelectedClip() {
        guard let idx = selectedClipIndex else {
            statusMessage = "녹음할 컷을 먼저 선택하세요."
            return
        }
        pause()
        let clipID = project.clips[idx].id
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.voiceRecorder.startRecording(tempDir: FileManager.default.temporaryDirectory)
                self.isRecording = true
                self.statusMessage = "Recording \(clipID)... (Read script, then click Stop)"
                self.meterTimer?.invalidate()
                self.meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        self?.recordingLevel = self?.voiceRecorder.currentLevel() ?? 0
                    }
                }
            } catch {
                self.isRecording = false
                self.statusMessage = error.localizedDescription
            }
        }
    }

    private func stopAndMasterRecording() {
        guard isRecording, let idx = selectedClipIndex else { return }
        let clipID = project.clips[idx].id
        let fps = max(1, project.fps)
        meterTimer?.invalidate()
        meterTimer = nil
        recordingLevel = 0
        isRecording = false
        isMasteringAudio = true
        statusMessage = "Mastering voice (trim + EQ + comp + -14 LUFS)..."

        let destDir = projectRoot.appendingPathComponent("public/audio/recorded")
        Task {
            do {
                let (fileURL, durSec) = try await voiceRecorder.stopAndMaster(destDir: destDir, clipID: clipID)
                let relPath = "audio/recorded/\(fileURL.lastPathComponent)"
                let newFrames = max(15, Int(ceil(durSec * Double(fps))))
                self.updateSelectedClip { clip in
                    clip.audio = relPath
                    clip.durationInFrames = newFrames
                }
                self.isMasteringAudio = false
                self.statusMessage = String(format: "Mastered & synced %@ (%.2fs)", fileURL.lastPathComponent, durSec)
            } catch {
                self.isMasteringAudio = false
                self.statusMessage = "Recording failed: \(error.localizedDescription)"
            }
        }
    }

    func importBgm() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio, .mp3, .wav]
        guard panel.runModal() == .OK, let srcURL = panel.url else { return }
        let destDir = projectRoot.appendingPathComponent("public/audio/bgm")
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let safeName = "\(Int(Date().timeIntervalSince1970))_\(srcURL.lastPathComponent)"
        let destURL = destDir.appendingPathComponent(safeName)
        do {
            try FileManager.default.copyItem(at: srcURL, to: destURL)
            recordUndoSnapshot()
            project.bgm = BgmConfig(src: "audio/bgm/\(safeName)", volume: project.bgm?.volume ?? 0.14)
            if isPlaying { startBgmIfConfigured() }
            statusMessage = "Loaded BGM: \(srcURL.lastPathComponent)"
        } catch {
            statusMessage = "BGM import failed: \(error.localizedDescription)"
        }
    }

    /// Split the active clip cleanly at the current playhead frame (⌘B Blade tool)
    func splitAtPlayhead() {
        guard let (idx, clip) = project.activeClip(at: currentFrame) else { return }
        let local = currentFrame - clip.startFrame
        guard local >= 15, (clip.durationInFrames - local) >= 15 else {
            statusMessage = "Move playhead away from clip edges to split"
            return
        }

        recordUndoSnapshot()
        let leftDur = local
        let rightDur = clip.durationInFrames - local

        var leftClip = clip
        leftClip.durationInFrames = leftDur
        leftClip.gapAfterFrames = 0

        var rightClip = clip
        rightClip.id = "clip_\(Int.random(in: 1000...9999))"
        rightClip.durationInFrames = rightDur
        rightClip.audio = nil // Avoid duplicating voiceover; user can attach new audio or trim

        if clip.chunks.count >= 2 {
            let splitPoint = max(1, min(clip.chunks.count - 1, Int((Double(local) / Double(clip.durationInFrames) * Double(clip.chunks.count)).rounded())))
            leftClip.chunks = Array(clip.chunks[0..<splitPoint])
            leftClip.text = leftClip.chunks.joined(separator: " ")
            rightClip.chunks = Array(clip.chunks[splitPoint...])
            rightClip.text = rightClip.chunks.joined(separator: " ")
        }

        project.clips[idx] = leftClip
        project.clips.insert(rightClip, at: idx + 1)
        project.recalculateTimeline()
        selectedClipID = rightClip.id
        statusMessage = "Split clip at \(formatTimecode(frame: currentFrame, fps: project.fps))"
    }

    /// Live drag-to-trim from the timeline right edge handle
    func trimClip(id: String, newDurationInFrames: Int, recordUndo: Bool) {
        guard let idx = project.clips.firstIndex(where: { $0.id == id }) else { return }
        if recordUndo { recordUndoSnapshot() }
        project.clips[idx].durationInFrames = max(15, min(900, newDurationInFrames))
        project.recalculateTimeline()
    }

    private func tickFrame() {
        let elapsed = CACurrentMediaTime() - playbackStartHostTime
        let targetFrame = playbackStartFrame + Int((elapsed * Double(max(1, project.fps))).rounded(.down))
        if targetFrame >= project.totalFrames {
            currentFrame = max(0, project.totalFrames - 1)
            pause()
            return
        }
        if targetFrame != currentFrame {
            currentFrame = targetFrame
            syncAudioForCurrentFrame(forceStart: false)
        }
    }

    private func syncAudioForCurrentFrame(forceStart: Bool) {
        guard let (_, clip) = project.activeClip(at: currentFrame) else { return }
        let localFrame = currentFrame - clip.startFrame
        if localFrame >= clip.durationInFrames {
            if playingClipID != nil {
                audioPlayer?.stop()
                playingClipID = nil
            }
            return
        }
        if !forceStart && playingClipID == clip.id { return }

        audioPlayer?.stop()
        playingClipID = clip.id
        guard let url = resolvePublicURL(clip.audio),
              FileManager.default.fileExists(atPath: url.path) else { return }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.currentTime = Double(localFrame) / Double(max(1, project.fps))
            player.prepareToPlay()
            player.play()
            audioPlayer = player
        } catch {
            statusMessage = "Audio error: \(error.localizedDescription)"
        }
    }

    // MARK: - Editing Operations

    var selectedClipIndex: Int? {
        project.clips.firstIndex(where: { $0.id == selectedClipID })
    }

    func updateSelectedClip(_ mutate: (inout CutClip) -> Void) {
        guard let idx = selectedClipIndex else { return }
        recordUndoSnapshot()
        mutate(&project.clips[idx])
        project.recalculateTimeline()
    }

    func addClip() {
        recordUndoSnapshot()
        let newID = "clip_\(Int.random(in: 1000...9999))"
        let newClip = CutClip(
            id: newID,
            sceneType: "headline_card",
            kicker: "NEW CUT",
            headline: "새 컷 헤드라인",
            accent: "#D9383A",
            mode: "overlay",
            text: "새로운 자막을 입력하세요.",
            chunks: ["새로운 자막을 입력하세요."],
            audio: nil,
            broll: nil,
            startFrame: 0,
            durationInFrames: project.fps * 3,
            gapAfterFrames: 5
        )
        project.clips.append(newClip)
        project.recalculateTimeline()
        selectedClipID = newID
        if let added = project.clips.last {
            seek(to: added.startFrame)
        }
    }

    func duplicateSelectedClip() {
        guard let idx = selectedClipIndex else { return }
        recordUndoSnapshot()
        var copy = project.clips[idx]
        copy.id = "clip_\(Int.random(in: 1000...9999))"
        project.clips.insert(copy, at: idx + 1)
        project.recalculateTimeline()
        selectedClipID = copy.id
    }

    func deleteSelectedClip() {
        guard project.clips.count > 1, let idx = selectedClipIndex else { return }
        recordUndoSnapshot()
        project.clips.remove(at: idx)
        project.recalculateTimeline()
        selectedClipID = project.clips[min(idx, project.clips.count - 1)].id
    }

    func moveSelectedClip(by offset: Int) {
        guard let idx = selectedClipIndex else { return }
        let target = idx + offset
        guard target >= 0 && target < project.clips.count else { return }
        recordUndoSnapshot()
        let item = project.clips.remove(at: idx)
        project.clips.insert(item, at: target)
        project.recalculateTimeline()
    }

    func toggleFormat() {
        recordUndoSnapshot()
        if project.format == "shorts" {
            project.format = "longform"
            project.width = 1920
            project.height = 1080
        } else {
            project.format = "shorts"
            project.width = 1080
            project.height = 1920
        }
    }

    func importObsidianPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.text, .plainText]
        let defaultDir = ObsidianImporter.defaultObsidianProjectsDir
        if FileManager.default.fileExists(atPath: defaultDir.path) {
            panel.directoryURL = defaultDir
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importObsidianNote(at: url)
    }

    @discardableResult
    func importObsidianNote(at url: URL) -> Bool {
        do {
            let imported = try ObsidianImporter.parseNote(at: url)
            pause()
            recordUndoSnapshot()
            project = imported
            selectedClipID = imported.clips.first?.id
            currentFrame = 0
            projectFileURL = projectRoot.appendingPathComponent("projects/\(imported.id).json")
            saveProject()
            statusMessage = "Imported Obsidian: \(url.lastPathComponent) (\(imported.clips.count) cuts)"
            return true
        } catch {
            statusMessage = "Obsidian import failed: \(error.localizedDescription)"
            return false
        }
    }

    func openProjectPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            var loaded = try JSONDecoder().decode(PressCutProject.self, from: data)
            loaded.recalculateTimeline()
            pause()
            MediaCache.shared.clear()
            undoStack.removeAll()
            redoStack.removeAll()
            projectFileURL = url
            // If file is inside a projects/ folder, treat parent as projectRoot
            let parent = url.deletingLastPathComponent()
            projectRoot = parent.lastPathComponent == "projects" ? parent.deletingLastPathComponent() : parent
            project = loaded
            selectedClipID = loaded.clips.first?.id
            currentFrame = 0
            statusMessage = "Opened \(url.lastPathComponent)"
        } catch {
            statusMessage = "Open failed: \(error.localizedDescription)"
        }
    }

    func importMedia(kind: String) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = kind == "audio" ? [.audio, .mp3, .wav] : [.image, .movie]

        guard panel.runModal() == .OK, let srcURL = panel.url else { return }
        let subDir = kind == "audio" ? "audio" : "broll"
        let destDir = projectRoot.appendingPathComponent("public").appendingPathComponent(subDir)
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

        let safeName = "\(Int(Date().timeIntervalSince1970))_\(srcURL.lastPathComponent)"
        let destURL = destDir.appendingPathComponent(safeName)
        do {
            try FileManager.default.copyItem(at: srcURL, to: destURL)
            let rel = "\(subDir)/\(safeName)"
            if kind == "audio" {
                updateSelectedClip { $0.audio = rel }
            } else {
                updateSelectedClip { clip in
                    var b = clip.broll ?? BrollConfig()
                    b.src = rel
                    b.layout = nil
                    b.items = nil
                    b.cuts = nil
                    clip.broll = b
                }
            }
            statusMessage = "Imported \(safeName)"
        } catch {
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
    }

    func saveProject() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(project)
            try data.write(to: projectFileURL, options: .atomic)
            lastKnownModDate = Self.fileModDate(projectFileURL)
            statusMessage = "Saved → \(projectFileURL.lastPathComponent)"
        } catch {
            statusMessage = "Save error: \(error.localizedDescription)"
        }
    }

    func exportMP4() {
        saveProject()
        pause()
        isExporting = true
        exportProgress = 0
        statusMessage = "Exporting native H.264 MP4..."

        let outURL = projectRoot.appendingPathComponent("out/\(project.id)_native.mp4")
        let projectSnapshot = project
        let rootSnapshot = projectRoot

        Task {
            do {
                try await VideoExporter.export(
                    project: projectSnapshot,
                    projectRoot: rootSnapshot,
                    outputURL: outURL
                ) { prog in
                    Task { @MainActor in
                        self.exportProgress = prog
                        self.statusMessage = "Exporting MP4... \(Int(prog * 100))%"
                    }
                }
                self.isExporting = false
                ObsidianImporter.syncStatus(notePath: projectSnapshot.obsidianNotePath, newStatus: "editing")
                self.statusMessage = "Exported → out/\(projectSnapshot.id)_native.mp4"
                NSWorkspace.shared.activateFileViewerSelecting([outURL])
            } catch {
                self.isExporting = false
                self.statusMessage = "Export failed: \(error.localizedDescription)"
            }
        }
    }
}
