import SwiftUI
import SwiftData
import EarsideCore

/// Words the user starred, from every source, each once.
struct MyWordsView: View {
    @EnvironmentObject private var player: ListeningPlayer
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<VocabItem> { $0.isStarred && !$0.isKnown },
           sort: \VocabItem.starredAt, order: .reverse) private var starred: [VocabItem]
    @State private var query = ""

    private var words: [VocabItem] { starred.uniqueTerms() }
    private var shown: [VocabItem] { query.isEmpty ? words : words.searched(query) }
    private var sourceCount: Int { Set(starred.compactMap { $0.source?.id }).count }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                        Text("STARRED")
                    }
                    .font(.caption.weight(.bold)).foregroundStyle(Palette.warn)
                    Text("My words").font(.display(24)).foregroundStyle(Palette.text)
                    Text(words.isEmpty ? "Nothing starred yet"
                         : "\(words.count) word\(words.count == 1 ? "" : "s") · from \(sourceCount) source\(sourceCount == 1 ? "" : "s")")
                        .font(.footnote).foregroundStyle(Palette.text3)
                    if settings.settings.playList == .myWords {
                        Text("Auto-play reads this list when your headphones connect.")
                            .font(.footnote).foregroundStyle(Palette.accent)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            Section {
                if words.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Collect the words you want to hear more")
                            .font(.headline).foregroundStyle(Palette.text)
                        Text("Tap ☆ on any word in your lists, or on the Listen screen while it's being read. Starred words gather here from every source.")
                            .font(.subheadline).foregroundStyle(Palette.text3)
                    }
                    .card()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else if shown.isEmpty {
                    Text("No starred words match “\(query)”.")
                        .font(.subheadline).foregroundStyle(Palette.text3)
                        .listRowBackground(Color.clear)
                }
                ForEach(shown) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        WordCard(item: item, parts: settings.settings.parts)
                        if let title = item.source?.title {
                            Text("From \(title)").font(.caption).foregroundStyle(Palette.text3)
                                .lineLimit(1).padding(.leading, 4)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20))
                    .swipeActions(edge: .trailing) {
                        Button {
                            item.setStarred(false, in: context)
                        } label: { Label("Unstar", systemImage: "star.slash") }
                        .tint(Palette.warn)
                        Button {
                            item.isKnown = true
                            try? context.save()
                        } label: { Label("I know it", systemImage: "checkmark") }
                        .tint(Palette.accent)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.bg)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search My words")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if player.start(scope: .myWords, reason: .manual) { appState.tab = .listen }
                } label: {
                    Label("Play My words", systemImage: "play.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(words.isEmpty)
            }
        }
    }
}
