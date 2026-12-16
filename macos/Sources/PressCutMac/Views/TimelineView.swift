import SwiftUI

struct TimelineView: View {
    @Bindable var store: EditorStore
    private let pxPerFrame: CGFloat = 1.6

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

            // Scrollable Multi-Track Timeline
            ScrollView(.horizontal) {
                let totalWidth = max(900, CGFloat(store.project.totalFrames) * pxPerFrame + 80)
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 10) {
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

                        // Track 1: Video / B-roll
                        Text("VIDEO / B-ROLL")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)

                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: totalWidth, height: 48)
                            ForEach(Array(store.project.clips.enumerated()), id: \.element.id) { idx, clip in
                                let isSelected = clip.id == store.selectedClipID
                                let left = CGFloat(clip.startFrame) * pxPerFrame
                                let width = max(46, CGFloat(clip.durationInFrames) * pxPerFrame)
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
                                .padding(6)
                                .frame(width: width, height: 46, alignment: .topLeading)
                                .background(clip.mode == "full_broll" ? Color(red: 24/255, green: 36/255, blue: 48/255) : Color(red: 27/255, green: 30/255, blue: 38/255))
                                .overlay(Rectangle().stroke(isSelected ? Color.pcVermilion : Color.white.opacity(0.16), lineWidth: isSelected ? 2 : 1))
                                .offset(x: left)
                                .onTapGesture {
                                    store.selectedClipID = clip.id
                                    store.seek(to: clip.startFrame)
                                }
                            }
                        }

                        // Track 2: Audio / Subtitle
                        Text("AUDIO / SUBTITLE")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)

                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: totalWidth, height: 30)
                            ForEach(store.project.clips) { clip in
                                let left = CGFloat(clip.startFrame) * pxPerFrame
                                let width = max(46, CGFloat(clip.durationInFrames) * pxPerFrame)
                                let hasAudio = clip.audio != nil
                                Text(hasAudio ? (clip.audio!.split(separator: "/").last.map(String.init) ?? "audio") : "silent")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(hasAudio ? Color.green.opacity(0.85) : .secondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                                    .frame(width: width, height: 26, alignment: .leading)
                                    .background(hasAudio ? Color(red: 24/255, green: 42/255, blue: 36/255) : Color(red: 22/255, green: 24/255, blue: 28/255))
                                    .overlay(Rectangle().stroke(hasAudio ? Color.green.opacity(0.35) : Color.white.opacity(0.1), lineWidth: 1))
                                    .offset(x: left)
                                    .onTapGesture {
                                        store.selectedClipID = clip.id
                                        store.seek(to: clip.startFrame)
                                    }
                            }
                        }
                    }

                    // Playhead
                    Rectangle()
                        .fill(Color.pcVermilion)
                        .frame(width: 2, height: 185)
                        .offset(x: CGFloat(store.currentFrame) * pxPerFrame)
                        .allowsHitTesting(false)
                }
                .padding(.bottom, 12)
            }
            .background(Color(red: 12/255, green: 14/255, blue: 18/255))
        }
        .frame(height: 235)
    }
}
