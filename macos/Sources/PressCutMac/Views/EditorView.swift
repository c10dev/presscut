import SwiftUI

struct EditorView: View {
    @Bindable var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            // Top Native Toolbar
            HStack(spacing: 14) {
                HStack(spacing: 0) {
                    Text("PRESS").fontWeight(.black)
                    Text("CUT").fontWeight(.black).foregroundStyle(Color.pcVermilion)
                }
                .font(.system(size: 15, design: .monospaced))

                Divider().frame(height: 18)

                TextField("Project Title", text: $store.project.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: 320)

                Spacer()

                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text("AI :\(String(store.aiBridgePort))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .help("Localhost AI Bridge active at http://127.0.0.1:\(store.aiBridgePort) + Live JSON Hot-Reload")

                Text(store.statusMessage)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)

                Button("Import .md") { store.importObsidianPanel() }
                    .keyboardShortcut("i", modifiers: .command)
                    .help("Import Obsidian script note (⌘I)")
                    .controlSize(.small)

                Button("Open...") { store.openProjectPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                    .controlSize(.small)

                Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!store.canUndo)
                    .keyboardShortcut("z", modifiers: .command)
                    .controlSize(.small)

                Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!store.canRedo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .controlSize(.small)

                Button(store.project.format == "shorts" ? "9:16 Shorts" : "16:9 Longform") {
                    store.toggleFormat()
                }
                .controlSize(.small)

                Button("Save") { store.saveProject() }
                    .keyboardShortcut("s", modifiers: .command)
                    .controlSize(.small)

                Button(store.isExporting ? "Exporting..." : "Export MP4") {
                    store.exportMP4()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.pcVermilion)
                .disabled(store.isExporting)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(red: 14/255, green: 16/255, blue: 21/255))

            Divider()

            // Center: Preview Canvas + Inspector
            HStack(spacing: 0) {
                PreviewCanvasView(
                    project: store.project,
                    frame: store.currentFrame,
                    resolveURL: store.resolvePublicURL
                )
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 7/255, green: 8/255, blue: 10/255))

                Divider()

                InspectorView(store: store)
            }

            Divider()

            // Bottom Multi-Track Timeline
            TimelineView(store: store)
        }
        .preferredColorScheme(.dark)
        .onKeyPress(.space) {
            store.togglePlay()
            return .handled
        }
        .onKeyPress(.leftArrow) {
            store.seek(to: store.currentFrame - 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            store.seek(to: store.currentFrame + 1)
            return .handled
        }
    }
}
