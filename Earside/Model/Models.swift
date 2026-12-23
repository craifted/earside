import Foundation
import SwiftData
import EarsideCore

enum SourceKind: String, Codable, CaseIterable {
    case pdf, text, video

    var badge: String {
        switch self {
        case .pdf: return "PDF"
        case .text: return "TEXT"
        case .video: return "VIDEO"
        }
    }

    var symbol: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .text: return "text.alignleft"
        case .video: return "play.rectangle"
        }
    }
}

/// Something the user added: a PDF, pasted text or a video link.
@Model
final class Source {
    var id: UUID = UUID()
    var title: String = ""
    var kindRaw: String = SourceKind.text.rawValue
    /// File name or link it came from.
    var origin: String = ""
    var levelRaw: String = "cet6"
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \VocabItem.source)
    var items: [VocabItem] = []

    init(title: String, kind: SourceKind, origin: String, level: String) {
        self.title = title
        self.kindRaw = kind.rawValue
        self.origin = origin
        self.levelRaw = level
    }

    var kind: SourceKind { SourceKind(rawValue: kindRaw) ?? .text }

    var activeItems: [VocabItem] { items.filter { !$0.isKnown } }
    var newCount: Int { items.filter { !$0.isKnown && !$0.isExpression }.count }
    var expressionCount: Int { items.filter { !$0.isKnown && $0.isExpression }.count }
    var knownCount: Int { items.filter(\.isKnown).count }

    /// Share of not-yet-known items heard at least once.
    var heardFraction: Double {
        let active = activeItems
        guard !active.isEmpty else { return items.isEmpty ? 0 : 1 }
        return Double(active.filter { $0.heardCount > 0 }.count) / Double(active.count)
    }
}

/// One word or expression and how often it has been heard.
@Model
final class VocabItem {
    var id: UUID = UUID()
    var term: String = ""
    var isExpression: Bool = false
    var phonetic: String = ""
    var zh: String = ""
    var example: String = ""
    /// Words to spell aloud, joined by spaces (empty: spell nothing).
    var spellWordsJoined: String = ""
    var rank: Int = 0
    /// Position in the source, so a list plays in reading order.
    var order: Int = 0
    var heardCount: Int = 0
    var lastHeard: Date?
    var isKnown: Bool = false
    /// In "My words": words the user wants to hear more of.
    var isStarred: Bool = false
    var starredAt: Date?
    /// Example sentences from the dictionary, as JSON ([DictExample]); empty when it has none.
    var dictExamplesJSON: String = ""
    /// `currentExamplesVersion` once dictionary examples were looked up by today's rules; older ones
    /// are looked up again at launch.
    var examplesVersion: Int = 0
    var createdAt: Date = Date()
    var source: Source?

    init(term: String, isExpression: Bool, phonetic: String, zh: String, example: String,
         spellWords: [String], rank: Int, order: Int) {
        self.term = term
        self.isExpression = isExpression
        self.phonetic = phonetic
        self.zh = zh
        self.example = example
        self.spellWordsJoined = spellWords.joined(separator: " ")
        self.rank = rank
        self.order = order
    }

    var spellWords: [String] { spellWordsJoined.split(separator: " ").map(String.init) }

    /// "ju:'bikwitəs" -> "/ju:'bikwitəs/"
    var phoneticLabel: String { phonetic.isEmpty ? "" : "/\(phonetic)/" }
}

extension VocabItem {
    /// 2: sentences fit the meaning shown, and names don't count as examples.
    static let currentExamplesVersion = 2

    var dictExamples: [DictExample] {
        guard let data = dictExamplesJSON.data(using: .utf8), !dictExamplesJSON.isEmpty else { return [] }
        return (try? JSONDecoder().decode([DictExample].self, from: data)) ?? []
    }

    func setDictExamples(_ list: [DictExample]) {
        dictExamplesJSON = list.isEmpty ? "" : (try? String(data: JSONEncoder().encode(list), encoding: .utf8)) ?? ""
        examplesVersion = Self.currentExamplesVersion
    }

    /// The example read next: a dictionary sentence, a different one each time the word comes
    /// round; the sentence from the source when the dictionary has none.
    var nextExample: (en: String, zh: String, fromText: Bool) {
        let list = dictExamples
        guard !list.isEmpty else { return (example, "", true) }
        let chosen = list[heardCount % list.count]
        return (chosen.en, chosen.zh, false)
    }

    /// Stars or unstars the word in every source it appears in, so My words has it once.
    func setStarred(_ on: Bool, in context: ModelContext) {
        let term = self.term
        let same = (try? context.fetch(FetchDescriptor<VocabItem>(predicate: #Predicate { $0.term == term }))) ?? [self]
        for item in same {
            item.isStarred = on
            item.starredAt = on ? Date() : nil
        }
        try? context.save()
    }

    /// Whether the word or its Chinese meaning contains the search text.
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || term.localizedStandardContains(q) || zh.localizedStandardContains(q)
    }
}

extension Array where Element == VocabItem {
    /// One item per term, keeping the first one seen.
    func uniqueTerms() -> [VocabItem] {
        var seen = Set<String>()
        return filter { seen.insert($0.term).inserted }
    }

    /// Search results: words that start with the text first, then the rest A–Z.
    func searched(_ query: String) -> [VocabItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return filter { $0.matches(q) }.sorted { a, b in
            let ap = a.term.lowercased().hasPrefix(q), bp = b.term.lowercased().hasPrefix(q)
            if ap != bp { return ap }
            return a.term.localizedCaseInsensitiveCompare(b.term) == .orderedAscending
        }
    }
}
