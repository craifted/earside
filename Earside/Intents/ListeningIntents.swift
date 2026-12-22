import AppIntents
import EarsideCore

/// The action the Shortcuts "When my headphones connect" automation runs.
/// AudioPlaybackIntent lets it start speaking in the background without opening the app.
struct StartListeningIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start Earside Listening"
    static let description = IntentDescription(
        "Reads your word list aloud: each word, its spelling, the Chinese meaning and an example.")

    @Parameter(title: "Only during my active hours", default: true)
    var respectSchedule: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Start Earside listening") {
            \.$respectSchedule
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let player = ListeningPlayer.shared
        if respectSchedule {
            player.autoStart(reason: .shortcut)
        } else if !player.isActive {
            player.start(scope: player.autoPlayScope(), reason: .shortcut)
        }
        return .result()
    }
}

struct StopListeningIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Stop Earside Listening"

    @MainActor
    func perform() async throws -> some IntentResult {
        ListeningPlayer.shared.stop()
        return .result()
    }
}

struct EarsideShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartListeningIntent(),
                    phrases: ["Start \(.applicationName)", "Play my words in \(.applicationName)"],
                    shortTitle: "Start listening",
                    systemImageName: "headphones")
        AppShortcut(intent: StopListeningIntent(),
                    phrases: ["Stop \(.applicationName)"],
                    shortTitle: "Stop listening",
                    systemImageName: "stop.circle")
    }
}
