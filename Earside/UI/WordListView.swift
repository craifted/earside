import SwiftUI
import SwiftData
import EarsideCore

struct WordListView: View {
    enum Filter: String, CaseIterable { case all = "All", new = "New", expressions = "Expressions", known = "Known" }

    let source: Source
    @EnvironmentObject private var player: ListeningPlayer
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var context
    @State private var filter: Filter = .all
    @State private var query = ""

    private var sorted: [VocabItem] { source.items.sorted { $0.order < $1.order } }

    private var shown: [VocabItem] {
        sorted.filter { item in
            guard item.matches(query) else { return false }
            switch filter {
            case .all: return !item.isKnown
            case .new: return !item.isKnown && !item.isExpression
            case .expressions: return !item.isKnown && item.isExpression
            case .known: return item.isKnown
            }
        }
    }

    private func count(_ f: Filter) -> Int {
        switch f {
        case .all: return source.activeItems.count
        case .new: return source.newCount
        case .expressions: return source.expressionCount
        case .known: return source.knownCount
        }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.kind.badge).font(.caption.weight(.bold)).foregroundStyle(Palette.text3)
                    Text(source.title).font(.display(24)).foregroundStyle(Palette.text)
                    Text("\(source.activeItems.count) words · \(source.newCount) new · \(source.expressionCount) expressions · \(Int(source.heardFraction * 100))% heard")
                        .font(.footnote).foregroundStyle(Palette.text3)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Filter.allCases, id: \.self) { f in
                            Chip(label: "\(f.rawValue) \(count(f))", selected: filter == f) { filter = f }
                        }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            Section {
                if shown.isEmpty {
                    Text(!query.isEmpty ? "No words here match “\(query)”."
                         : filter == .known ? "Words you mark as known show up here." : "Nothing left here. Nice work.")
                        .font(.subheadline).foregroundStyle(Palette.text3)
                        .listRowBackground(Color.clear)
                }
                ForEach(shown) { item in
                    WordCard(item: item, parts: settings.settings.parts)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20))
                        .swipeActions(edge: .leading) {
                            Button {
                                item.setStarred(!item.isStarred, in: context)
                            } label: {
                                Label(item.isStarred ? "Unstar" : "Star", systemImage: item.isStarred ? "star.slash" : "star")
                            }
                            .tint(Palette.warn)
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                item.isKnown.toggle()
                                try? context.save()
                            } label: {
                                Label(item.isKnown ? "Learn again" : "I know it",
                                      systemImage: item.isKnown ? "arrow.uturn.backward" : "checkmark")
                            }
                            .tint(item.isKnown ? Palette.info : Palette.accent)
                        }
                }
            } footer: {
                if !shown.isEmpty && filter != .known {
                    Text("Tap ☆ to add a word to My words. Swipe left to mark it known — it leaves the rotation.")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.bg)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search this list")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if player.start(scope: .source(source.id), reason: .manual) { appState.tab = .listen }
                } label: {
                    Label("Play this list", systemImage: "play.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(source.activeItems.isEmpty)
            }
        }
    }
}

struct WordCard: View {
    let item: VocabItem
    let parts: ReadingParts

    private var readsLine: String {
        var steps: [String] = []
        if parts.word { steps.append(item.isExpression ? "expression" : "word") }
        if parts.spelling {
            if !item.isExpression { steps.append("spelling") }
            else if !item.spellWords.isEmpty { steps.append("spells “\(item.spellWords.joined(separator: "”, “"))”") }
        }
        if parts.meaning { steps.append("中文") }
        if parts.example && !item.example.isEmpty { steps.append("example") }
        var line = "Reads: " + steps.joined(separator: " · ")
        if item.isExpression && item.spellWords.isEmpty && parts.spelling { line += " (easy words, not spelled)" }
        return line
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.term).font(.title3.weight(.bold)).foregroundStyle(Palette.text)
                    if !item.phoneticLabel.isEmpty {
                        Text(item.phoneticLabel).font(.footnote).foregroundStyle(Palette.text3)
                    }
                }
                Spacer()
                ItemTag(item: item)
                StarButton(item: item)
                    .padding(.top, -8).padding(.trailing, -10)
            }
            Text(item.zh).font(.body).foregroundStyle(Palette.text)
            let example = item.nextExample
            if !example.en.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(example.fromText ? "FROM YOUR TEXT" : "DICTIONARY EXAMPLE")
                        .font(.system(size: 10, weight: .bold)).tracking(0.4)
                        .foregroundStyle(Palette.text3)
                    Text(highlighted(example.en, term: item.term))
                        .font(.footnote).foregroundStyle(Palette.text2)
                    if !example.zh.isEmpty {
                        Text(example.zh).font(.footnote).foregroundStyle(Palette.text3)
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.inset, in: RoundedRectangle(cornerRadius: 10))
                if !example.fromText && !item.example.isEmpty {
                    Text("In your text: \(item.example)")
                        .font(.caption).foregroundStyle(Palette.text3).lineLimit(2)
                }
            }
            Label(readsLine, systemImage: "speaker.wave.2")
                .font(.caption).foregroundStyle(Palette.text3)
        }
        .card()
        .accessibilityElement(children: .contain)
    }
}
