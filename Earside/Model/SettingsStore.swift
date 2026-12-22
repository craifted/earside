import Foundation
import EarsideCore

/// What auto-play reads when headphones connect.
enum AutoPlayList: String, Codable, CaseIterable, Identifiable {
    case all, myWords
    var id: String { rawValue }
    var label: String { self == .all ? "All words" : "My words" }
}

/// Which items are read aloud.
enum ReadKinds: String, Codable, CaseIterable, Identifiable {
    case both, words, expressions
    var id: String { rawValue }
    var label: String {
        switch self {
        case .both: return "Both"
        case .words: return "Words"
        case .expressions: return "Expressions"
        }
    }

    func includes(isExpression: Bool) -> Bool {
        switch self {
        case .both: return true
        case .words: return !isExpression
        case .expressions: return isExpression
        }
    }
}

struct ListeningSettings: Codable, Equatable {
    var autoStart = true
    /// Optional so older saved settings still load; read through `playList`.
    var autoPlayList: AutoPlayList?
    /// Optional so older saved settings still load; read through `readKinds`.
    var readKindsChoice: ReadKinds?
    var sessionLength: SessionLength = .min20
    var schedule: ListeningSchedule = .standard
    var parts = ReadingParts()
    /// 1.0 = the system's normal speaking speed.
    var speed: Double = 0.9
    /// Example sentences, relative to `speed`; optional so older saved settings still load.
    var sentenceSpeedChoice: Double?
    /// After the slow, phrased reading, read the sentence again at normal speed.
    var repeatSentenceChoice: Bool?
    var level: VocabLevel = .cet6
    /// Chosen voices; nil = the best one installed. Optional so older saved settings still load.
    var englishVoiceID: String?
    var chineseVoiceID: String?
    /// Set by "Stop for today"; auto-start stays off for the rest of that day.
    var stoppedForTodayOn: Date?
    var lastSessionEnd: Date?
    /// AI service and model (the key is in the Keychain). Optional so older saved settings still load.
    var aiConfig: AIConfig?
    /// New sources are picked by the AI when a service is connected.
    var useAIPicking: Bool?
    var levelResult: LevelResult?

    var sentenceSpeed: Double {
        get { sentenceSpeedChoice ?? 0.8 }
        set { sentenceSpeedChoice = newValue }
    }

    var repeatSentence: Bool {
        get { repeatSentenceChoice ?? false }
        set { repeatSentenceChoice = newValue }
    }

    var readKinds: ReadKinds {
        get { readKindsChoice ?? .both }
        set { readKindsChoice = newValue }
    }

    var playList: AutoPlayList {
        get { autoPlayList ?? .all }
        set { autoPlayList = newValue }
    }
}

/// Settings saved in UserDefaults, shared by the app and its Shortcuts action.
@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private static let key = "listeningSettings.v1"
    private let defaults: UserDefaults

    @Published var settings: ListeningSettings {
        didSet { save() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(ListeningSettings.self, from: data) {
            settings = saved
        } else {
            settings = ListeningSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
