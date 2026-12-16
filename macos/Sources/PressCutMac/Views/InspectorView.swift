import SwiftUI

struct InspectorView: View {
    @Bindable var store: EditorStore

    var body: some View {
        ScrollView {
            if let idx = store.selectedClipIndex {
                let clip = store.project.clips[idx]
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CLIP INSPECTOR · \(clip.id.uppercased())")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.pcVermilion)
                        Text(clip.headline)
                            .font(.headline)
                    }
                    Divider()

                    // Mode & Scene
                    Picker("Mode", selection: Binding(
                        get: { clip.mode },
                        set: { val in store.updateSelectedClip { $0.mode = val } }
                    )) {
                        Text("Full B-roll").tag("full_broll")
                        Text("Graphic Overlay").tag("overlay")
                    }
                    .pickerStyle(.segmented)

                    Picker("Scene Template", selection: Binding(
                        get: { clip.sceneType },
                        set: { val in store.updateSelectedClip { $0.sceneType = val } }
                    )) {
                        ForEach(SceneCatalog.all, id: \.id) { s in
                            Text(s.label).tag(s.id)
                        }
                    }

                    Divider()

                    // Timing Sliders
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "Duration: %df (%.2fs)", clip.durationInFrames, Double(clip.durationInFrames) / Double(store.project.fps)))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(clip.durationInFrames) },
                                set: { val in store.updateSelectedClip { $0.durationInFrames = Int(val) } }
                            ),
                            in: 15...450
                        )
                        .tint(Color.pcVermilion)

                        Text(String(format: "Gap After: %df (%.2fs)", clip.gapAfterFrames, Double(clip.gapAfterFrames) / Double(store.project.fps)))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(clip.gapAfterFrames) },
                                set: { val in store.updateSelectedClip { $0.gapAfterFrames = Int(val) } }
                            ),
                            in: 0...60
                        )
                        .tint(Color.pcSteel)
                    }

                    Divider()

                    // Subtitle Chunks
                    VStack(alignment: .leading, spacing: 6) {
                        Text("SUBTITLE CHUNKS (Enter로 호흡 분할)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        TextEditor(text: Binding(
                            get: { clip.chunks.joined(separator: "\n") },
                            set: { val in
                                let lines = val.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                                store.updateSelectedClip {
                                    $0.chunks = lines
                                    $0.text = lines.joined(separator: " ")
                                }
                            }
                        ))
                        .font(.system(size: 13))
                        .frame(height: 96)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Color(red: 20/255, green: 24/255, blue: 32/255))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }

                    // Kicker & Headline
                    TextField("Kicker", text: Binding(
                        get: { clip.kicker },
                        set: { val in store.updateSelectedClip { $0.kicker = val } }
                    ))
                    .textFieldStyle(.roundedBorder)

                    TextField("Headline", text: Binding(
                        get: { clip.headline },
                        set: { val in store.updateSelectedClip { $0.headline = val } }
                    ))
                    .textFieldStyle(.roundedBorder)

                    Divider()

                    // Native Media Import
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MEDIA (B-ROLL & AUDIO)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        HStack {
                            Button("Import B-roll...") { store.importMedia(kind: "broll") }
                            Button("Import Audio...") { store.importMedia(kind: "audio") }
                        }
                        .controlSize(.small)

                        if let src = clip.broll?.src {
                            Text("B-roll: \(src)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        if let audio = clip.audio {
                            Text("Audio: \(audio)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            } else {
                Text("Select a clip on the timeline")
                    .foregroundStyle(.secondary)
                    .padding(24)
            }
        }
        .frame(width: 340)
        .background(Color(red: 14/255, green: 16/255, blue: 21/255))
    }
}
