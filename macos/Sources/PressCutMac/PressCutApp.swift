import AppKit
import SwiftUI

@main
struct PressCutMacApp: App {
    @State private var store = EditorStore()

    init() {
        // Ensure the SwiftPM executable activates as a foreground macOS GUI app
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("PressCut — Editorial Cut-Editor") {
            EditorView(store: store)
                .frame(minWidth: 1180, minHeight: 760)
        }
    }
}
