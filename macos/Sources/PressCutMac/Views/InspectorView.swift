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

                    // In-App Voice Recording + 4-Stage Broadcast Mastering
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DIRECT VOICE RECORDING (방송 톤 자동 가공)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.pcVermilion)

                        HStack(spacing: 8) {
                            Button {
                                store.toggleRecordingForSelectedClip()
                            } label: {
                                Label(
                                    store.isRecording ? "Stop & Master" : (store.isMasteringAudio ? "Mastering..." : "Record Voice"),
                                    systemImage: store.isRecording ? "stop.fill" : "mic.fill"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.isRecording ? Color.pcVermilion : Color(red: 42/255, green: 48/255, blue: 60/255))
                            .disabled(store.isMasteringAudio)
                            .controlSize(.regular)
                        }

                        if store.isRecording {
                            // Live Mic Level Bar
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Color.white.opacity(0.1)
                                    Color.pcVermilion.frame(width: g.size.width * store.recordingLevel)
                                }
                            }
                            .frame(height: 6)

                            // Teleprompter readout for current clip
                            VStack(alignment: .leading, spacing: 4) {
                                Text("TELEPROMPTER")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color.pcAmber)
                                Text(clip.chunks.joined(separator: "\n"))
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Color.pcPaper)
                                    .lineSpacing(4)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 28/255, green: 18/255, blue: 20/255))
                            .overlay(Rectangle().stroke(Color.pcVermilion.opacity(0.6), lineWidth: 1))
                        }

                        Text("110Hz 저역 컷 · 220Hz 울림 제거 · 3.2k/8.5kHz 해상력 부스트 · 룸 노이즈 억제 · -14 LUFS (256k)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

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
