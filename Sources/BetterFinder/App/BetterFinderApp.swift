import SwiftUI

@main
struct BetterFinderApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup("Binder") {
            ContentView()
                .environmentObject(appState)
        }
    }
}
