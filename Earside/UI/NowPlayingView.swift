import SwiftUI
import SwiftData
import EarsideCore

/// The Listen tab: the word being read, step by step. Always dark, like a player.
struct NowPlayingView: View {
    @EnvironmentObject private var player: ListeningPlayer
    @EnvironmentObject private var settings: SettingsStore
    @Query(filter: #Predicate<VocabItem> { !$0.isKnown }) private var activeItems: [VocabItem]

    var body: some View {
        Group {
            if player.isActive, let current = player.current {
                PlayingContent(current: current)
            } else {
                IdleContent(count: Set(activeItems.map(\.term)).count)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bg)
        .environment(\.colorScheme, .dark)
    }
}

private struct IdleContent: View {
    let count: Int
    @EnvironmentObject private var player: ListeningPlayer
    @EnvironmentObject private var settings: SettingsStore

    private var status: String {
        let s = settings.settings
        guard s.autoStart else { return "Auto-play is off. Turn it on in Settings to start when your headphones connect." }
        switch player.autoStartDecision() {
        case .start: return "You're inside your active hours. Connect your headphones and it starts."
        case .skip(.outsideActiveHours): return "Outside your active hours (\(s.schedule.windows.map(\.label).joined(separator: ", "))). Headphones won't start it now."
        case .skip(.stoppedForToday): return "Stopped for today. Auto-play is back tomorrow."
        case .skip(.justFinished): return "A session just finished. Auto-play waits a few minutes before starting again."
        case .skip(.nothingToPlay): return "Add a source in the Library to get words to listen to."
        default: return ""
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "headphones")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 96, height: 96)
                .background(Palette.accentSoft, in: Circle())
            Text("Ready when you are").font(.display(28)).foregroundStyle(Palette.text)
            Text("\(count) words and expressions in your list · \(settings.settings.sessionLength.label) per session")
                .font(.subheadline).foregroundStyle(Palette.text3).multilineTextAlignment(.center)
            Button {
                player.start(scope: .all, reason: .manual)
            } label: {
                Label("Play now", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: 260, minHeight: 52)
                    .foregroundStyle(Palette.onAccent)
                    .background(count > 0 ? Palette.accent : Palette.lineStrong, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(count == 0)
            Spacer()
            Text(status)
                .font(.footnote).foregroundStyle(Palette.text3).multilineTextAlignment(.center)
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(Palette.inset, in: RoundedRectangle(cornerRadius: 14))
        }
        .padding(24)
    }
}

private struct PlayingContent: View {
    let current: ListeningPlayer.NowItem
    @EnvironmentObject private var player: ListeningPlayer

    private var timeLabel: String {
        guard let remaining = player.remaining else { return "Until done" }
        let s = Int(remaining.rounded(.up))
        return String(format: "%d:%02d left", s / 60, s % 60)
    }

    private var currentKind: SpeechPart.Kind? {
        player.parts.indices.contains(player.partIndex) ? player.parts[player.partIndex].kind : nil
    }

    /// Letters to show: the word being spelled now, else the first word to spell.
    private var spelling: (word: String, letters: [String])? {
        let spellParts = player.parts.compactMap { part -> (String, [String])? in
            if case .spelling(let w, let l) = part { return (w, l) }
            return nil
        }
        if currentKind == .spelling, case .spelling(let w, let l) = player.parts[player.partIndex] { return (w, l) }
        return spellParts.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 6) {
                    Label(player.reason.label, systemImage: "headphones")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Palette.accentSoft, in: Capsule())
                    if let word = player.pickedUpAt {
                        Text("Picking up where you left off, at word \(word)")
                            .font(.caption).foregroundStyle(Palette.text3)
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(current.sourceTitle).lineLimit(1).layoutPriority(0)
                        Text("· \(player.position) of \(player.total)").fixedSize().layoutPriority(1)
                        Spacer(minLength: 8)
                        Text(timeLabel).monospacedDigit().fixedSize().layoutPriority(1)
                    }
                    .font(.footnote).foregroundStyle(Palette.text3)
                    ThinProgress(value: Double(player.position) / Double(max(player.total, 1)),
                                 track: Palette.inset, fill: Palette.accent)
                }

                wordCard
                controls
                secondaryButtons
                if let next = player.upNext {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Up next").font(.caption).foregroundStyle(Palette.text3)
                        Text(next.term).font(.subheadline.weight(.medium)).foregroundStyle(Palette.text)
                        + Text(next.isExpression ? (next.spellWords.isEmpty ? " · expression, not spelled" : " · expression")
                                                 : " · new word")
                            .font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.inset, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(20)
        }
    }

    private var wordCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(current.isExpression ? "EXPRESSION" : "NEW WORD")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(current.isExpression ? Palette.info : Palette.warn)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(current.isExpression ? Palette.infoBg : Palette.warnBg, in: RoundedRectangle(cornerRadius: 6))
                    Spacer()
                    Button { player.toggleStarCurrent() } label: {
                        Label(player.currentStarred ? "In My words" : "Star",
                              systemImage: player.currentStarred ? "star.fill" : "star")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(player.currentStarred ? Palette.onAccent : Palette.text2)
                            .padding(.horizontal, 12).frame(minHeight: 34)
                            .background(player.currentStarred ? Palette.accent : Color.clear, in: Capsule())
                            .overlay(Capsule().stroke(player.currentStarred ? Color.clear : Palette.lineStrong))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.currentStarred ? "Remove \(current.term) from My words" : "Add \(current.term) to My words")
                }
                Text(current.term)
                    .font(.display(36)).foregroundStyle(Palette.text)
                    .minimumScaleFactor(0.6).lineLimit(2)
                if !current.phonetic.isEmpty {
                    Text(current.phonetic).font(.subheadline).foregroundStyle(Palette.text3)
                }
            }

            if let spelling {
                let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: min(max(spelling.letters.count, 1), 10))
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(Array(spelling.letters.enumerated()), id: \.offset) { i, letter in
                        let spellingNow = currentKind == .spelling
                        let done = spellingNow ? i < (player.letterIndex ?? -1) : (currentKind?.rawValue ?? 0) > SpeechPart.Kind.spelling.rawValue
                        let now = spellingNow && i == player.letterIndex
                        Text(letter == "hyphen" ? "-" : letter == "apostrophe" ? "'" : letter.lowercased())
                            .font(.system(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(now ? Palette.onAccent : done ? Palette.accent : Palette.text3)
                            .background(now ? Palette.accent : done ? Palette.accentSoft : Palette.inset,
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Spelling: \(spelling.letters.joined(separator: " "))")
            } else if current.isExpression {
                Text("Every word here is easy, so it isn't spelled.")
                    .font(.footnote).foregroundStyle(Palette.text3)
            }

            Divider().overlay(Palette.inset)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(player.parts.enumerated()), id: \.offset) { i, part in
                    StepRow(number: i + 1, part: part, current: current,
                            state: i < player.partIndex ? .done : i == player.partIndex ? .now : .later)
                }
            }
        }
        .padding(18)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var controls: some View {
        HStack(spacing: 28) {
            Button { player.previous() } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 26))
                    .frame(width: 52, height: 52)
            }
            .accessibilityLabel("Previous word")
            Button { player.togglePause() } label: {
                Image(systemName: player.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 72, height: 72)
                    .background(Palette.accent, in: Circle())
            }
            .accessibilityLabel(player.isPaused ? "Resume" : "Pause")
            Button { player.next() } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 26))
                    .frame(width: 52, height: 52)
            }
            .accessibilityLabel("Next word")
        }
        .foregroundStyle(Palette.text2)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var secondaryButtons: some View {
        HStack(spacing: 10) {
            Button("I know this one") { player.markCurrentKnown() }
            Button("Stop for today") { player.stopForToday() }
        }
        .buttonStyle(OutlineButtonStyle())
    }
}

private struct StepRow: View {
    enum State { case done, now, later }
    let number: Int
    let part: SpeechPart
    let current: ListeningPlayer.NowItem
    let state: State

    private var label: String {
        switch part {
        case .term: return "Word"
        case .spelling(let w, _): return state == .now ? "Spelling “\(w)” — now reading" : "Spelling “\(w)”"
        case .meaning: return "中文"
        case .example: return current.exampleFromText ? "Example · from your text" : "Example · dictionary"
        }
    }

    private var text: String {
        switch part {
        case .term(let t): return t
        case .spelling(let w, _): return w.map(String.init).joined(separator: " · ")
        case .meaning(let zh): return zh
        case .example(let e): return e
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 22, height: 22)
                .foregroundStyle(state == .now ? Palette.onAccent : state == .done ? Palette.accent : Palette.text3)
                .background(state == .now ? Palette.accent : state == .done ? Palette.accentSoft : Palette.inset, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(state == .now && !label.contains("now") ? "\(label) — now reading" : label)
                    .font(.caption).foregroundStyle(Palette.text3)
                Text(text).font(.subheadline)
                    .foregroundStyle(state == .later ? Palette.text3 : Palette.text)
                if case .example = part, !current.exampleZh.isEmpty {
                    Text(current.exampleZh).font(.footnote).foregroundStyle(Palette.text3)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 46)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
