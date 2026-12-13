import AppKit
import SwiftUI

@main
struct CopisteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Copiste", id: "main") {
            ContentView()
                .environmentObject(model)
                .onAppear { appDelegate.model = model }
        }
        .defaultSize(width: 640, height: 460)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Ajouter des partitions…") { model.chooseFiles() }
                    .keyboardShortcut("o")
            }
        }
    }
}

/// Reçoit les fichiers ouverts depuis le Finder (« Ouvrir avec › Copiste ») ou déposés sur l'icône du Dock.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor var model: AppModel? {
        didSet {
            guard let model, !pending.isEmpty else { return }
            model.add(pending)
            pending = []
        }
    }
    @MainActor private var pending: [URL] = []

    @MainActor func application(_ application: NSApplication, open urls: [URL]) {
        if let model { model.add(urls) } else { pending += urls }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
