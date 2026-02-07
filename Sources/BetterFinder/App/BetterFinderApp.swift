import AppKit
import SwiftUI

final class BinderAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        focusMainWindow()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        focusMainWindow()
    }

    private func focusMainWindow(attempt: Int = 0) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let window = NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.mainWindow ?? NSApp.keyWindow {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(window.contentView)
            return
        }

        guard attempt < 12 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.focusMainWindow(attempt: attempt + 1)
        }
    }
}

@main
struct BetterFinderApp: App {
    @NSApplicationDelegateAdaptor(BinderAppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup("Binder") {
            ContentView()
                .environmentObject(appState)
        }
    }
}
