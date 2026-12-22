import AVFoundation
import SwiftUI

enum VoiceCatalog {
    /// Installed voices for a language family ("en-US" -> all English), best quality first.
    /// Novelty voices (Bells, Bubbles…) are left out.
    static func voices(for language: String) -> [AVSpeechSynthesisVoice] {
        let family = language.prefix(2)
        let exact = language
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(family) && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { a, b in
                if a.quality != b.quality { return a.quality.rawValue > b.quality.rawValue }
                if isLegacy(a) != isLegacy(b) { return !isLegacy(a) }
                if (a.language == exact) != (b.language == exact) { return a.language == exact }
                return a.name < b.name
            }
    }

    /// Old MacinTalk and Eloquence voices (Fred, Albert, Eddy…) sound the most robotic.
    static func isLegacy(_ voice: AVSpeechSynthesisVoice) -> Bool {
        let id = voice.identifier.lowercased()
        return id.contains("speech.synthesis.voice") || id.contains("eloquence")
    }

    static func qualityLabel(_ voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Standard"
        }
    }

    static func regionLabel(_ voice: AVSpeechSynthesisVoice) -> String {
        Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
    }
}

/// Lists installed voices for one language; tapping one picks it and plays a sample.
struct VoicePickerView: View {
    let language: String
    @Binding var selection: String?
    @State private var previewer = AVSpeechSynthesizer()
    @EnvironmentObject private var store: SettingsStore

    private var isChinese: Bool { language.hasPrefix("zh") }
    private var sample: String {
        isChinese ? "无所不在的，到处存在的。" : "Ubiquitous. Smartphones have become ubiquitous in daily life."
    }

    var body: some View {
        let voices = VoiceCatalog.voices(for: language)
        List {
            Section {
                row(title: "Best installed", subtitle: voices.first.map { "Now: \($0.name)" } ?? "", id: nil)
            }
            Section {
                ForEach(voices, id: \.identifier) { voice in
                    row(title: voice.name,
                        subtitle: "\(VoiceCatalog.qualityLabel(voice)) · \(VoiceCatalog.regionLabel(voice))",
                        id: voice.identifier)
                }
            } footer: {
                Text("Standard voices sound robotic. For a natural voice, open iOS Settings › Accessibility › Read & Speak › Voices › \(isChinese ? "Chinese" : "English"), download one marked Premium or Enhanced (iOS keeps Siri voices to itself, so those won't appear here), then come back here.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.bg)
        .navigationTitle(isChinese ? "Chinese voice" : "English voice")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { previewer.stopSpeaking(at: .immediate) }
    }

    private func row(title: String, subtitle: String, id: String?) -> some View {
        Button {
            selection = id
            preview(id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Palette.text)
                    if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(Palette.text3) }
                }
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
            }
        }
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }

    private func preview(_ id: String?) {
        previewer.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        let utterance = AVSpeechUtterance(string: sample)
        var settings = store.settings
        if isChinese { settings.chineseVoiceID = id } else { settings.englishVoiceID = id }
        utterance.voice = ListeningPlayer.voice(for: language, settings: settings)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(settings.speed) * 0.95
        previewer.speak(utterance)
    }
}
