import SwiftUI
import SwiftData

enum AppTab: Hashable { case library, listen, settings }

@MainActor
final class AppState: ObservableObject {
    @Published var tab: AppTab = .library
    /// A PDF opened from another app, waiting to be imported.
    @Published var incomingPDF: URL?
}

@main
struct EarsideApp: App {
    @StateObject private var settings = SettingsStore.shared
    @StateObject private var player = ListeningPlayer.shared
    @StateObject private var appState = AppState()

    init() {
        EarsideShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(player)
                .environmentObject(appState)
                .tint(Palette.accent)
                .onOpenURL { url in
                    if url.pathExtension.lowercased() == "pdf" { appState.incomingPDF = url }
                }
        }
        .modelContainer(AppData.container)
    }
}

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var player: ListeningPlayer

    var body: some View {
        TabView(selection: $appState.tab) {
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(AppTab.library)
            NowPlayingView()
                .tabItem { Label("Listen", systemImage: "headphones") }
                .tag(AppTab.listen)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .task {
            await ExpressionCleanup.run()
            await ExampleBackfill.run()
        }
        .alert("Earside", isPresented: Binding(get: { player.notice != nil }, set: { if !$0 { player.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(player.notice ?? "")
        }
    }
}
