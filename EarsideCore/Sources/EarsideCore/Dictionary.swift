import Foundation
import SQLite3

/// One dictionary headword.
public struct WordEntry: Equatable, Sendable {
    public let word: String
    public let phonetic: String
    public let zh: String
    /// Frequency rank (1 = most common); 0 when unknown.
    public let rank: Int
    public let tags: Set<String>
}

/// An "-ed"/"-ing" form that is an adjective of its own ("harried", "compelling").
public struct AdjectiveEntry: Equatable, Sendable {
    public let form: String
    public let phonetic: String
    public let zh: String
}

/// An example sentence from the dictionary (Tatoeba), with a Chinese translation when there is one.
public struct DictExample: Codable, Equatable, Hashable, Sendable {
    public let en: String
    public let zh: String

    public init(en: String, zh: String) {
        self.en = en
        self.zh = zh
    }
}

public struct PhraseEntry: Equatable, Sendable {
    public let phrase: String
    public let tokens: [String]
    public let zh: String
    /// How many Tatoeba sentences use it: high means common, so probably already known.
    public let freq: Int
    /// Its meaning is just its words' meanings ("make a choice" 选择), so easy words make it easy.
    public let literal: Bool

    public init(phrase: String, tokens: [String], zh: String, freq: Int = 0, literal: Bool = false) {
        self.phrase = phrase
        self.tokens = tokens
        self.zh = zh
        self.freq = freq
        self.literal = literal
    }
}

public enum DictionaryError: Error, LocalizedError {
    case cannotOpen(String)
    public var errorDescription: String? {
        switch self {
        case .cannotOpen(let path): return "The built-in dictionary could not be opened (\(path))."
        }
    }
}

/// Read-only access to the bundled ECDICT extract (see tools/build_dictionary.py).
/// Not thread-safe: use one instance per thread or guard calls.
public final class VocabDictionary {
    private var db: OpaquePointer?
    private var wordStmt: OpaquePointer?
    private var formStmt: OpaquePointer?
    private var phraseStmt: OpaquePointer?
    private var exampleStmt: OpaquePointer?
    private var adjectiveStmt: OpaquePointer?
    private var nameStmt: OpaquePointer?
    private var wordCache: [String: WordEntry?] = [:]
    private var phraseCache: [String: [PhraseEntry]] = [:]

    /// A few irregular forms the source data leaves out.
    private static let extraForms: [String: String] = [
        "am": "be", "are": "be", "were": "be", "'s": "be", "'re": "be",
        "has": "have", "had": "have", "does": "do", "did": "do", "done": "do",
    ]

    public init(path: String) throws {
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw DictionaryError.cannotOpen(path)
        }
        sqlite3_prepare_v2(db, "SELECT word, phonetic, zh, rank, tags FROM words WHERE word = ?", -1, &wordStmt, nil)
        sqlite3_prepare_v2(db, "SELECT lemma FROM forms WHERE form = ?", -1, &formStmt, nil)
        sqlite3_prepare_v2(db, "SELECT phrase, zh, freq, literal FROM phrases WHERE first = ?", -1, &phraseStmt, nil)
        // Older dictionary files have no examples table; then there are simply no examples.
        sqlite3_prepare_v2(db, "SELECT en, zh FROM examples WHERE term = ? ORDER BY n", -1, &exampleStmt, nil)
        sqlite3_prepare_v2(db, "SELECT form, phonetic, zh FROM adjectives WHERE form = ?", -1, &adjectiveStmt, nil)
        sqlite3_prepare_v2(db, "SELECT 1 FROM names WHERE form = ?", -1, &nameStmt, nil)
        guard wordStmt != nil, formStmt != nil, phraseStmt != nil else {
            throw DictionaryError.cannotOpen(path)
        }
    }

    deinit {
        sqlite3_finalize(wordStmt)
        sqlite3_finalize(formStmt)
        sqlite3_finalize(phraseStmt)
        sqlite3_finalize(exampleStmt)
        sqlite3_finalize(adjectiveStmt)
        sqlite3_finalize(nameStmt)
        sqlite3_close(db)
    }

    /// Base form of a lower-cased word ("went" -> "go"); the word itself when it has none.
    public func lemma(of word: String) -> String {
        if let extra = Self.extraForms[word] { return extra }
        guard let stmt = formStmt else { return word }
        defer { sqlite3_reset(stmt) }
        bind(stmt, word)
        if sqlite3_step(stmt) == SQLITE_ROW, let text = column(stmt, 0) { return text }
        return word
    }

    public func entry(for word: String) -> WordEntry? {
        if let cached = wordCache[word] { return cached }
        guard let stmt = wordStmt else { return nil }
        defer { sqlite3_reset(stmt) }
        bind(stmt, word)
        var result: WordEntry?
        if sqlite3_step(stmt) == SQLITE_ROW {
            result = WordEntry(
                word: column(stmt, 0) ?? word,
                phonetic: column(stmt, 1) ?? "",
                zh: column(stmt, 2) ?? "",
                rank: Int(sqlite3_column_int64(stmt, 3)),
                tags: Set((column(stmt, 4) ?? "").split(separator: " ").map(String.init))
            )
        }
        wordCache[word] = result
        return result
    }

    /// The adjective an "-ed"/"-ing" form can be, with its own meaning ("harried" 受折磨的).
    public func adjective(_ form: String) -> AdjectiveEntry? {
        guard let stmt = adjectiveStmt else { return nil }
        defer { sqlite3_reset(stmt) }
        bind(stmt, form)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return AdjectiveEntry(form: form, phonetic: column(stmt, 1) ?? "", zh: column(stmt, 2) ?? "")
    }

    /// Whether a lower-cased word, when it has a capital, is usually a name ("harry", "mark").
    public func isUsuallyName(_ word: String) -> Bool {
        guard let stmt = nameStmt else { return false }
        defer { sqlite3_reset(stmt) }
        bind(stmt, word)
        return sqlite3_step(stmt) == SQLITE_ROW
    }

    /// Random headwords whose frequency rank is in `ranks`, for a level test. Leaves out names,
    /// abbreviations and very short words.
    public func sampleWords(ranks: ClosedRange<Int>, count: Int) -> [WordEntry] {
        var stmt: OpaquePointer?
        let sql = """
            SELECT word, phonetic, zh, rank, tags FROM words
            WHERE rank BETWEEN ? AND ? AND length(word) >= 4 AND word NOT LIKE '%-%' AND word NOT LIKE '%''%'
              AND zh NOT LIKE '%人名%' AND zh NOT LIKE '%地名%' AND zh NOT LIKE '%abbr%' AND zh NOT LIKE '%缩写%'
            ORDER BY random() LIMIT ?
            """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, Int64(ranks.lowerBound))
        sqlite3_bind_int64(stmt, 2, Int64(ranks.upperBound))
        sqlite3_bind_int64(stmt, 3, Int64(count))
        var list: [WordEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            list.append(WordEntry(word: column(stmt, 0) ?? "", phonetic: column(stmt, 1) ?? "", zh: column(stmt, 2) ?? "",
                                  rank: Int(sqlite3_column_int64(stmt, 3)),
                                  tags: Set((column(stmt, 4) ?? "").split(separator: " ").map(String.init))))
        }
        return list
    }

    /// Up to three example sentences for a headword or expression, best first.
    public func examples(for term: String) -> [DictExample] {
        guard let stmt = exampleStmt else { return [] }
        defer { sqlite3_reset(stmt) }
        bind(stmt, term)
        var list: [DictExample] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let en = column(stmt, 0) { list.append(DictExample(en: en, zh: column(stmt, 1) ?? "")) }
        }
        return list
    }

    /// Expressions whose first word is `first`.
    public func phrases(startingWith first: String) -> [PhraseEntry] {
        if let cached = phraseCache[first] { return cached }
        guard let stmt = phraseStmt else { return [] }
        defer { sqlite3_reset(stmt) }
        bind(stmt, first)
        var list: [PhraseEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let phrase = column(stmt, 0) else { continue }
            list.append(PhraseEntry(phrase: phrase,
                                    tokens: phrase.split(separator: " ").map(String.init),
                                    zh: column(stmt, 1) ?? "",
                                    freq: Int(sqlite3_column_int64(stmt, 2)),
                                    literal: sqlite3_column_int64(stmt, 3) != 0))
        }
        // Longest first, so the matcher prefers "take for granted" over "take for".
        list.sort { $0.tokens.count > $1.tokens.count }
        phraseCache[first] = list
        return list
    }

    private func bind(_ stmt: OpaquePointer, _ text: String) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, text, -1, transient)
    }

    private func column(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard let raw = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: raw)
    }
}
