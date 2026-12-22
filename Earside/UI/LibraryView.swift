import SwiftUI
import SwiftData
import EarsideCore

enum LibraryRoute: Hashable { case myWords }

struct LibraryView: View {
    enum Mode: String, CaseIterable { case bySource = "By source", all = "All words" }
    enum Filter: String, CaseIterable { case all = "All", new = "New", expressions = "Expressions" }

    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var player: ListeningPlayer
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var context
    @Query(sort: \Source.createdAt, order: .reverse) private var sources: [Source]
    @Query(sort: \VocabItem.term) private var items: [VocabItem]

    @State private var mode: Mode = .bySource
    @State private var filter: Filter = .all
    @State private var showingAdd = false
    @State private var path = NavigationPath()
    @State private var pendingDelete: Source?
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var activeItems: [VocabItem] { items.filter { !$0.isKnown } }

    /// One row per term across all sources.
    private var allWords: [VocabItem] {
        var seen = Set<String>()
        return activeItems.filter { item in
            switch filter {
            case .all: break
            case .new: if item.isExpression || item.heardCount > 0 { return false }
            case .expressions: if !item.isExpression { return false }
            }
            return seen.insert(item.term).inserted
        }
    }

    private var searching: Bool { searchFocused || !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Starred words, each once.
    private var myWords: [VocabItem] { activeItems.filter(\.isStarred).uniqueTerms() }

    /// Every word, known ones included, each once (a not-yet-known copy wins).
    private var searchResults: [VocabItem] {
        items.sorted { !$0.isKnown && $1.isKnown }.uniqueTerms().searched(query)
    }

    private var heardToday: Int {
        let start = Calendar.current.startOfDay(for: Date())
        return items.filter { ($0.lastHeard ?? .distantPast) >= start }.count
    }

    private var newThisWeek: Int {
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        return activeItems.filter { $0.createdAt >= weekAgo && $0.heardCount == 0 }.count
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        listeningCard
                        if sources.isEmpty {
                            emptyState
                        } else {
                            SearchField(prompt: "Search words or 中文", text: $query)
                                .focused($searchFocused)
                            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                                searchList
                            } else {
                                myWordsCard
                                Picker("View", selection: $mode) {
                                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                                }
                                .pickerStyle(.segmented)
                                if mode == .bySource { sourceList } else { wordList }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 96)
                }
                .scrollDismissesKeyboard(.immediately)
                .background(Palette.bg)

                Button { showingAdd = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.onAccent)
                        .frame(width: 56, height: 56)
                        .background(Palette.accent, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 9, y: 6)
                }
                .accessibilityLabel("Add a source")
                .padding(20)
                .opacity(searching ? 0 : 1)
                .allowsHitTesting(!searching)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                if let source = sources.first(where: { $0.id == id }) { WordListView(source: source) }
            }
            .navigationDestination(for: LibraryRoute.self) { _ in MyWordsView() }
            .sheet(isPresented: $showingAdd) {
                AddSourceView { source in path.append(source.id) }
            }
            .sheet(item: Binding(get: { appState.incomingPDF.map(IncomingFile.init) },
                                 set: { appState.incomingPDF = $0?.url })) { file in
                AddSourceView(initialPDF: file.url) { source in path.append(source.id) }
            }
            .alert("Delete this source?", isPresented: Binding(get: { pendingDelete != nil },
                                                                set: { if !$0 { pendingDelete = nil } })) {
                Button("Delete", role: .destructive) {
                    if let source = pendingDelete {
                        context.delete(source)
                        try? context.save()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("“\(pendingDelete?.title ?? "")” and its \(pendingDelete?.items.count ?? 0) words will be removed. This can't be undone.")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("EARSIDE · 耳边词")
                .font(.footnote.weight(.semibold)).tracking(0.5)
                .foregroundStyle(Palette.accent)
            Text("Your words").font(.display(30)).foregroundStyle(Palette.text)
            Text("\(activeItems.count) words from \(sources.count) source\(sources.count == 1 ? "" : "s") · \(newThisWeek) new this week")
                .font(.subheadline).foregroundStyle(Palette.text3)
        }
        .padding(.top, 12)
    }

    private var listeningCard: some View {
        let s = settings.settings
        let hours = s.schedule.windows.map(\.label).joined(separator: " and ")
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "headphones")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.autoStart ? "Plays when your headphones connect" : "Auto-play is off")
                        .font(.subheadline.weight(.bold))
                    Text(s.autoStart ? "Active \(hours.isEmpty ? "all day" : hours) · \(s.sessionLength.label)"
                                         + (s.playList == .myWords ? " · My words" : "")
                                     : "Turn it on in Settings")
                        .font(.footnote).opacity(0.9)
                }
            }
            HStack(spacing: 8) {
                Button {
                    if player.start(scope: .all, reason: .manual) { appState.tab = .listen }
                } label: {
                    Label("Play now", systemImage: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Palette.accent)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                Text("Today: \(heardToday) heard")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.onAccent.opacity(0.6)))
            }
        }
        .foregroundStyle(Palette.onAccent)
        .padding(16)
        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.badge.plus").font(.system(size: 36)).foregroundStyle(Palette.accent)
            Text("No words yet").font(.display(20)).foregroundStyle(Palette.text)
            Text("Add a PDF, paste some text or drop in a video link. Earside picks out the words you probably don't know and reads them to you.")
                .font(.subheadline).multilineTextAlignment(.center).foregroundStyle(Palette.text3)
            Button("Add your first source") { showingAdd = true }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .card(padding: 24)
    }

    private var myWordsCard: some View {
        let words = myWords
        let sourceCount = Set(activeItems.filter(\.isStarred).compactMap { $0.source?.id }).count
        return NavigationLink(value: LibraryRoute.myWords) {
            HStack(spacing: 12) {
                Image(systemName: "star.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.warn)
                    .frame(width: 44, height: 44)
                    .background(Palette.warnBg, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text("My words").font(.body.weight(.semibold)).foregroundStyle(Palette.text)
                    Text(words.isEmpty ? "Tap ☆ on a word to collect it here"
                         : "\(words.count) starred · from \(sourceCount) source\(sourceCount == 1 ? "" : "s")")
                        .font(.caption).foregroundStyle(Palette.text3)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.accent, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !words.isEmpty {
                Button {
                    if player.start(scope: .myWords, reason: .manual) { appState.tab = .listen }
                } label: { Label("Play My words", systemImage: "play") }
            }
        }
    }

    private var searchList: some View {
        let results = searchResults
        return VStack(alignment: .leading, spacing: 10) {
            Text(results.isEmpty ? "No words match “\(query)”." : "\(results.count) match\(results.count == 1 ? "" : "es") in all sources")
                .font(.footnote).foregroundStyle(Palette.text3)
            if !results.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(results) { item in
                        HStack(alignment: .center, spacing: 6) {
                            Button {
                                if let id = item.source?.id { path.append(id) }
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.term).font(.body.weight(.medium)).foregroundStyle(Palette.text)
                                        Text(item.zh).font(.footnote).foregroundStyle(Palette.text3).lineLimit(1)
                                        if let title = item.source?.title {
                                            Text(title).font(.caption).foregroundStyle(Palette.text3).lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    ItemTag(item: item)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            StarButton(item: item)
                        }
                        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 8)
                        .contextMenu {
                            Button { item.isKnown.toggle(); try? context.save() } label: {
                                Label(item.isKnown ? "Learn again" : "I know this",
                                      systemImage: item.isKnown ? "arrow.uturn.backward" : "checkmark")
                            }
                        }
                        Divider().overlay(Palette.inset)
                    }
                }
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.line))
            }
        }
    }

    private var sourceList: some View {
        LazyVStack(spacing: 10) {
            ForEach(sources) { source in
                NavigationLink(value: source.id) {
                    SourceRow(source: source)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        if player.start(scope: .source(source.id), reason: .manual) { appState.tab = .listen }
                    } label: { Label("Play this list", systemImage: "play") }
                    Button(role: .destructive) { pendingDelete = source } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }

    private var wordList: some View {
        let list = allWords
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Chip(label: f.rawValue, selected: filter == f) { filter = f }
                }
            }
            if list.isEmpty {
                Text("Nothing here yet.").font(.subheadline).foregroundStyle(Palette.text3).padding(.vertical, 20)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(list) { item in
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.term).font(.body.weight(.medium)).foregroundStyle(Palette.text)
                                Text(item.zh).font(.footnote).foregroundStyle(Palette.text3).lineLimit(1)
                            }
                            Spacer()
                            ItemTag(item: item)
                            StarButton(item: item)
                        }
                        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 6)
                        .contextMenu {
                            Button { item.isKnown = true; try? context.save() } label: {
                                Label("I know this", systemImage: "checkmark")
                            }
                        }
                        Divider().overlay(Palette.inset)
                    }
                }
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.line))
            }
        }
    }
}

private struct IncomingFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct SourceRow: View {
    let source: Source

    var body: some View {
        HStack(spacing: 12) {
            Text(source.kind.badge)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Palette.text2)
                .frame(width: 44, height: 44)
                .background(Palette.inset, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(source.title).font(.body.weight(.medium)).foregroundStyle(Palette.text).lineLimit(1)
                Text(meta).font(.caption).foregroundStyle(Palette.text3)
                ThinProgress(value: source.heardFraction)
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.text3)
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        let active = source.activeItems.count
        let fraction = source.heardFraction
        let heard = active == 0 ? "all known" : fraction >= 1 ? "all heard" : fraction == 0 ? "not started" : "\(Int(fraction * 100))% heard"
        return "\(active) words · \(source.newCount) new · \(heard)"
    }
}
