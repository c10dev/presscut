import SwiftUI

struct TimelineView: View {
    @Bindable var store: EditorStore
    private let pxPerFrame: CGFloat = 1.6

    @State private var trimStartDuration: Int?
    @State private var trimmingClipID: String?

    var body: some View {
        VStack(spacing: 0) {
            // Action bar
            HStack {
                HStack(spacing: 12) {
                    Button {
                        store.togglePlay()
                    } label: {
                        Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                            .frame(width: 24)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.pcVermilion)

                    Text(formatTimecode(frame: store.currentFrame, fps: store.project.fps))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.pcVermilion)
                    Text("/ \(formatTimecode(frame: store.project.totalFrames, fps: store.project.fps))  (\(store.project.clips.count) cuts)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        store.splitAtPlayhead()
                    } label: {
                        Label("Split", systemImage: "scissors")
                    }
                    .keyboardShortcut("b", modifiers: .command)
                    .help("Split clip at playhead (⌘B)")

                    Button("+ Add Cut") { store.addClip() }
                    Button { store.moveSelectedClip(by: -1) } label: { Image(systemName: "arrow.left") }
                    Button { store.moveSelectedClip(by: 1) } label: { Image(systemName: "arrow.right") }
                    Button("Duplicate") { store.duplicateSelectedClip() }
                    Button(role: .destructive) { store.deleteSelectedClip() } label: {
                        Image(systemName: "trash")
                    }
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(red: 15/255, green: 17/255, blue: 22/255))

            Divider()

            // Scrollable Multi-Track Timeline (Video + Audio + BGM)
            ScrollView(.horizontal) {
                let totalWidth = max(900, CGFloat(store.project.totalFrames) * pxPerFrame + 100)
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 8) {
                        // Click/Drag Scrub Ruler
                        ZStack(alignment: .topLeading) {
                            Color(red: 18/255, green: 20/255, blue: 26/255)
                            ForEach(0..<(store.project.totalFrames / (store.project.fps * 5) + 2), id: \.self) { step in
                                let sec = step * 5
                                Text("\(sec)s")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .offset(x: CGFloat(sec * store.project.fps) * pxPerFrame + 4, y: 6)
                            }
                        }
                        .frame(width: totalWidth, height: 26)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    let f = Int(val.location.x / pxPerFrame)
                                    store.seek(to: f)
                                }
                        )

                        // Track 1: Video / B-roll (with Right-Edge Drag-to-Trim Handle!)
                        Text("VIDEO / B-ROLL  (우측 끝 드래그로 길이 조절)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)

                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: totalWidth, height: 48)
                            ForEach(Array(store.project.clips.enumerated()), id: \.element.id) { idx, clip in
                                let isSelected = clip.id == store.selectedClipID
                                let left = CGFloat(clip.startFrame) * pxPerFrame
                                let width = max(46, CGFloat(clip.durationInFrames) * pxPerFrame)

                                ZStack(alignment: .trailing) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(String(format: "#%02d", idx + 1))
                                            Spacer()
                                            Text(clip.mode == "full_broll" ? "B-ROLL" : clip.sceneType)
                                                .foregroundStyle(clip.mode == "full_broll" ? Color.pcSteel : Color.pcAmber)
                                        }
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)

                                        Text(clip.text)
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.pcPaper)
                                            .lineLimit(1)
                                    }
                                    .padding(.leading, 6)
                                    .padding(.trailing, 12)
                                    .padding(.vertical, 6)
                                    .frame(width: width, height: 46, alignment: .topLeading)
                                    .background(clip.mode == "full_broll" ? Color(red: 24/255, green: 36/255, blue: 48/255) : Color(red: 27/255, green: 30/255, blue: 38/255))
                                    .overlay(Rectangle().stroke(isSelected ? Color.pcVermilion : Color.white.opacity(0.16), lineWidth: isSelected ? 2 : 1))
                                    .onTapGesture {
                                        store.selectedClipID = clip.id
                                        store.seek(to: clip.startFrame)
                                    }

                                    // Right-edge Drag-to-Trim Handle
                                    Rectangle()
                                        .fill(isSelected ? Color.pcVermilion.opacity(0.85) : Color.white.opacity(0.22))
                                        .frame(width: 6, height: 46)
                                        .contentShape(Rectangle().inset(by: -4))
                                        .gesture(
                                            DragGesture(minimumDistance: 1)
                                                .onChanged { val in
                                                    let isStart = (trimmingClipID != clip.id)
                                                    if isStart {
                                                        trimmingClipID = clip.id
                                                        trimStartDuration = clip.durationInFrames
                                                    }
                                                    let base = trimStartDuration ?? clip.durationInFrames
                                                    let deltaFrames = Int((val.translation.width / pxPerFrame).rounded())
                                                    store.trimClip(id: clip.id, newDurationInFrames: base + deltaFrames, recordUndo: isStart)
                                                }
                                                .onEnded { _ in
                                                    trimmingClipID = nil
                                                    trimStartDuration = nil
                                                }
                                        )
                                }
                                .offset(x: left)
                            }
                        }

                        // Track 2: Voice / Audio
                        Text("AUDIO / SUBTITLE")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)

                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: totalWidth, height: 28)
                            ForEach(store.project.clips) { clip in
                                let left = CGFloat(clip.startFrame) * pxPerFrame
                                let width = max(46, CGFloat(clip.durationInFrames) * pxPerFrame)
                                let hasAudio = clip.audio != nil
                                Text(hasAudio ? (clip.audio!.split(separator: "/").last.map(String.init) ?? "audio") : "silent")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(hasAudio ? Color.green.opacity(0.85) : .secondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                                    .frame(width: width, height: 24, alignment: .leading)
                                    .background(hasAudio ? Color(red: 24/255, green: 42/255, blue: 36/255) : Color(red: 22/255, green: 24/255, blue: 28/255))
                                    .overlay(Rectangle().stroke(hasAudio ? Color.green.opacity(0.35) : Color.white.opacity(0.1), lineWidth: 1))
                                    .offset(x: left)
                                    .onTapGesture {
                                        store.selectedClipID = clip.id
                                        store.seek(to: clip.startFrame)
                                    }
                            }
                        }

                        // Track 3: BGM Track
                        HStack(spacing: 10) {
                            Text("BGM TRACK")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Button(store.project.bgm == nil ? "+ Load BGM..." : "Change BGM...") {
                                store.importBgm()
                            }
                            .controlSize(.mini)

                            if let bgm = store.project.bgm {
                                Text(bgm.src.split(separator: "/").last.map(String.init) ?? bgm.src)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.pcAmber)
                                Slider(
                                    value: Binding(
                                        get: { bgm.volume },
                                        set: { store.setBgmVolume($0) }
                                    ),
                                    in: 0.0...0.5
                                )
                                .frame(width: 110)
                                .tint(Color.pcAmber)
                                Text("\(Int(bgm.volume * 100))%")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Button {
                                    store.removeBgm()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.leading, 6)
                        .padding(.top, 2)
                    }

                    // Playhead
                    Rectangle()
                        .fill(Color.pcVermilion)
                        .frame(width: 2, height: 220)
                        .offset(x: CGFloat(store.currentFrame) * pxPerFrame)
                        .allowsHitTesting(false)
                }
                .padding(.bottom, 12)
            }
            .background(Color(red: 12/255, green: 14/255, blue: 18/255))
        }
        .frame(height: 270)
    }
}
