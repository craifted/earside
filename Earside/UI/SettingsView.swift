import AVFoundation
import SwiftUI
import EarsideCore

struct SettingsView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var player: ListeningPlayer
    @State private var editing: TimeWindow?
    @State private var headphones = HeadphoneRoute.connectedName()

    private var s: Binding<ListeningSettings> { $store.settings }

    private var aiStatus: String {
        guard let config = store.settings.aiConfig else { return "Not connected" }
        return AIService.isConnected ? "\(config.provider.label) · \(config.model)" : "\(config.provider.label) · no key yet"
    }

    private func voiceName(_ id: String?, _ language: String) -> String {
        let voice = ListeningPlayer.voice(for: language, settings: {
            var copy = store.settings
            if language.hasPrefix("zh") { copy.chineseVoiceID = id } else { copy.englishVoiceID = id }
            return copy
        }())
        guard let voice else { return "None installed" }
        return "\(voice.name) · \(VoiceCatalog.qualityLabel(voice))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Play when headphones connect", isOn: s.autoStart)
                    Picker("Play from", selection: s.playList) {
                        ForEach(AutoPlayList.allCases) { Text($0.label).tag($0) }
                    }
                    NavigationLink("Make it work when the app is closed") { AutoStartHelpView() }
                } header: {
                    Text("Auto-play")
                } footer: {
                    Text(headphones.map { "Connected now: \($0). " } ?? "No headphones connected. ")
                        + Text("Starts only inside your active hours. “Stop for today” pauses it until tomorrow. My words reads only the words you starred; while it's empty, all words are read.")
                }

                Section {
                    Picker("Read", selection: s.readKinds) {
                        ForEach(ReadKinds.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("What to read")
                } footer: {
                    Text("Words are single new words; expressions are phrasal verbs and idioms like “might as well”. Applies to auto-play and Play buttons.")
                }

                Section("Each session lasts") {
                    Picker("Session length", selection: s.sessionLength) {
                        ForEach(SessionLength.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    ForEach(store.settings.schedule.windows) { window in
                        Button { editing = window } label: {
                            HStack {
                                Text(window.name).foregroundStyle(Palette.text)
                                Spacer()
                                Text(window.label).foregroundStyle(Palette.accent).monospacedDigit()
                            }
                        }
                    }
                    .onDelete { offsets in store.settings.schedule.windows.remove(atOffsets: offsets) }
                    WeekdayPicker(weekdays: s.schedule.weekdays)
                    Button {
                        editing = TimeWindow(name: "New window", start: 12 * 60, end: 13 * 60)
                    } label: {
                        Label("Add a time window", systemImage: "plus")
                    }
                } header: {
                    Text("Active hours")
                } footer: {
                    if store.settings.schedule.windows.isEmpty {
                        Text("With no time windows, headphones never start a session. You can still press Play.")
                    }
                }

                Section("For each word, read") {
                    Toggle(isOn: s.parts.word) { TwoLine("The word or expression", "Always in English") }
                    Toggle(isOn: s.parts.spelling) { TwoLine("Spelling", "New words only · never easy expressions") }
                    Toggle(isOn: s.parts.meaning) { TwoLine("中文 meaning", "Read by a Chinese voice") }
                    Toggle(isOn: s.parts.example) { TwoLine("Example sentence", "From the dictionary, or your source") }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Speed")
                            Spacer()
                            Text(String(format: "%.1f×", store.settings.speed)).foregroundStyle(Palette.text3).monospacedDigit()
                        }
                        Slider(value: s.speed, in: 0.6...1.3, step: 0.1)
                            .accessibilityLabel("Speaking speed")
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            TwoLine("Sentence speed", "Example sentences, with short pauses between phrases")
                            Spacer()
                            Text("\(Int((store.settings.sentenceSpeed * 100).rounded()))%").foregroundStyle(Palette.text3).monospacedDigit()
                        }
                        Slider(value: s.sentenceSpeed, in: 0.6...1.0, step: 0.05)
                            .accessibilityLabel("Sentence speed, compared with words")
                    }
                    Toggle(isOn: s.repeatSentence) {
                        TwoLine("Repeat sentence at normal speed", "Hear it slowly first, then as people say it")
                    }
                }

                Section {
                    NavigationLink {
                        VoicePickerView(language: "en-US", selection: s.englishVoiceID)
                    } label: {
                        LabeledContent("English voice", value: voiceName(store.settings.englishVoiceID, "en-US"))
                    }
                    NavigationLink {
                        VoicePickerView(language: "zh-CN", selection: s.chineseVoiceID)
                    } label: {
                        LabeledContent("Chinese voice", value: voiceName(store.settings.chineseVoiceID, "zh-CN"))
                    }
                } header: {
                    Text("Voices")
                } footer: {
                    Text("Enhanced and Premium voices sound much more natural. Download them free in iOS Settings › Accessibility › Read & Speak › Voices.")
                }

                Section {
                    Picker("Skip words I already know", selection: s.level) {
                        ForEach(VocabLevel.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("New sources")
                } footer: {
                    Text("Changes what new imports leave out. Lists you already added stay as they are.")
                }

                Section {
                    NavigationLink { AIServiceView() } label: {
                        TwoLine("AI service", aiStatus)
                    }
                    Toggle(isOn: Binding(get: { store.settings.useAIPicking ?? true },
                                         set: { store.settings.useAIPicking = $0 })) {
                        TwoLine("Pick words with AI", "Uses your level and the text's meaning")
                    }
                    .disabled(!AIService.isConnected)
                    NavigationLink { LevelTestView() } label: {
                        TwoLine("Find my level", store.settings.levelResult.map {
                            "Last result: \($0.label) · about \($0.vocabularySize.formatted()) words"
                        } ?? "A 3-minute adaptive word quiz")
                    }
                } header: {
                    Text("AI helper")
                } footer: {
                    Text("Use your own key for Claude, ChatGPT, DeepSeek, Qwen or another service. Text you add with AI picking is sent to that service.")
                }

                Section("About") {
                    LabeledContent("Dictionary", value: "ECDICT · MIT License")
                    LabeledContent("Example sentences", value: "Tatoeba · CC BY 2.0 FR")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.bg)
            .navigationTitle("Listening")
            .sheet(item: $editing) { window in
                TimeWindowEditor(window: window) { saved in
                    if let i = store.settings.schedule.windows.firstIndex(where: { $0.id == saved.id }) {
                        store.settings.schedule.windows[i] = saved
                    } else {
                        store.settings.schedule.windows.append(saved)
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
                headphones = HeadphoneRoute.connectedName()
            }
        }
    }
}

private struct TwoLine: View {
    let title: String
    let subtitle: String
    init(_ title: String, _ subtitle: String) { self.title = title; self.subtitle = subtitle }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle).font(.caption).foregroundStyle(Palette.text3)
        }
    }
}

private struct WeekdayPicker: View {
    @Binding var weekdays: Set<Int>
    /// Monday first; Calendar weekday numbers (1 = Sunday).
    private let days: [(Int, String, String)] = [(2, "M", "Monday"), (3, "T", "Tuesday"), (4, "W", "Wednesday"),
                                                 (5, "T", "Thursday"), (6, "F", "Friday"), (7, "S", "Saturday"),
                                                 (1, "S", "Sunday")]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(days, id: \.0) { day, short, name in
                let on = weekdays.contains(day)
                Button {
                    if on { weekdays.remove(day) } else { weekdays.insert(day) }
                } label: {
                    Text(short)
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(on ? Palette.onAccent : Palette.text2)
                        .background(on ? Palette.accent : Palette.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.clear : Palette.line))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

private struct TimeWindowEditor: View {
    @State var window: TimeWindow
    var onSave: (TimeWindow) -> Void
    @Environment(\.dismiss) private var dismiss

    private func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    private func minute(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $window.name)
                DatePicker("From", selection: Binding(get: { date(window.start) }, set: { window.start = minute($0) }),
                           displayedComponents: .hourAndMinute)
                DatePicker("To", selection: Binding(get: { date(window.end) }, set: { window.end = minute($0) }),
                           displayedComponents: .hourAndMinute)
                if window.end < window.start {
                    Text("Runs past midnight.").font(.footnote).foregroundStyle(Palette.text3)
                }
            }
            .navigationTitle("Time window")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(window); dismiss() }
                        .disabled(window.start == window.end || window.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// iOS can't wake a closed app when headphones connect; a Shortcuts automation can.
struct AutoStartHelpView: View {
    @Environment(\.openURL) private var openURL

    private let steps = [
        "Open the Shortcuts app and go to Automation.",
        "Tap New Automation, then choose Bluetooth.",
        "Pick your headphones (for example your AirPods), choose “Is Connected”, and set it to Run Immediately.",
        "Add the action “Start Earside Listening”. Leave “Only during my active hours” on.",
    ]

    var body: some View {
        List {
            Section {
                Text("While Earside is open or was just used, it notices your headphones by itself. iOS doesn't let a closed app wake up on its own, so for every other time, add this one-time automation.")
                    .font(.subheadline).foregroundStyle(Palette.text2)
            }
            Section("Set up once") {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Palette.onAccent)
                            .frame(width: 24, height: 24)
                            .background(Palette.accent, in: Circle())
                        Text(step)
                    }
                    .padding(.vertical, 2)
                }
            }
            Section {
                Button {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                } label: {
                    Label("Open Shortcuts", systemImage: "arrow.up.forward.app")
                }
            } footer: {
                Text("Wired headphones can't trigger a Shortcuts automation, so they only start Earside while the app is open.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.bg)
        .navigationTitle("Auto-play when closed")
        .navigationBarTitleDisplayMode(.inline)
    }
}
