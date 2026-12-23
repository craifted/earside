import Foundation

/// A word or expression the AI picked from a text.
public struct AIPick: Codable, Equatable, Sendable {
    public let term: String
    public let kind: String
    public let zh: String
    public let sentence: String

    public var isExpression: Bool { kind == "expression" || term.contains(" ") }
}

/// Prompts for letting an AI choose the words and expressions, and turning its picks into list items.
public enum AIPicker {
    public static func system(level: VocabLevel, vocabularySize: Int?, maxWords: Int, maxExpressions: Int) -> String {
        let size = vocabularySize.map { "about \($0.formatted()) words" } ?? "about \(level.rankThreshold.formatted()) words"
        return """
            You help a Chinese learner of English (level \(level.label), knows \(size)) learn vocabulary from \
            a text they chose. Pick what is worth learning from this text:
            - words: up to \(maxWords) single words this learner probably does NOT know yet but will meet again. \
            Skip names, places, brands, very common words, and rare jargon that isn't central to the text. \
            Give each in dictionary form ("mitigate", not "mitigated"), but keep an -ed or -ing word used as an \
            adjective as it is ("harried", "compelling").
            - expressions: up to \(maxExpressions) phrasal verbs, idioms and fixed phrases whose meaning is not obvious \
            from easy words, or that use a word above this level ("figure out" only if this learner is likely not to \
            know it; never literal combinations like "make a choice"). Give each in dictionary form, using sth/sb for \
            objects ("take sth for granted").
            For each, give the Chinese meaning as used in this text (concise, 2–12 characters, may start with a part \
            of speech like "v."), and copy the sentence from the text where it appears, exactly.
            Pick fewer if the text has fewer good ones. Order by where they appear.
            """
    }

    public static let schema = """
        {"type":"object","additionalProperties":false,"required":["items"],"properties":{"items":{"type":"array",
        "items":{"type":"object","additionalProperties":false,"required":["term","kind","zh","sentence"],
        "properties":{"term":{"type":"string"},"kind":{"type":"string","enum":["word","expression"]},
        "zh":{"type":"string"},"sentence":{"type":"string"}}}}}}
        """

    struct Raw: Decodable { let items: [AIPick] }

    public static func picks(from data: Data) throws -> [AIPick] {
        try JSONDecoder().decode(Raw.self, from: data).items
    }
}

extension VocabExtractor {
    /// The part of a term to look for in the text: a word's stem ("mitigat" finds "mitigated"),
    /// or an expression's first content word ("granted" in "take sth for granted").
    static func probe(for term: String, original: String) -> String {
        let words = term.lowercased().split(separator: " ").map(String.init)
            .filter { !functionWords.contains($0) && !objectSlots.contains($0) && !possessiveSlots.contains($0) }
        let word = words.max(by: { $0.count < $1.count }) ?? original.lowercased()
        return word.count > 5 ? String(word.prefix(word.count - 2)) : word
    }

    /// Whether the sentence uses a term's main word, in any form ("edging" for "edge").
    func uses(_ term: String, _ sentence: String) -> Bool {
        let words = term.lowercased().split(separator: " ").map(String.init)
        let content = words.filter { !Self.functionWords.contains($0) && !Self.objectSlots.contains($0) && !Self.possessiveSlots.contains($0) }
        guard let main = content.max(by: { $0.count < $1.count }) ?? words.first else { return false }
        let base = dictionary.lemma(of: main)
        return tokenize(sentence).contains { $0.lower == main || $0.lemma == base }
    }

    /// Turns AI picks into list items: phonetics, spelling and example sentences come from the
    /// dictionary; the meaning is the AI's, as used in this text. Kept in the order they appear.
    public func items(from picks: [AIPick], text: String, level: VocabLevel) -> [ExtractedItem] {
        let normalized = Self.normalize(text)
        let sentences = Self.sentences(in: normalized)
        var seen = Set<String>()
        var placed: [(position: Int, item: ExtractedItem)] = []
        for (index, pick) in picks.enumerated() {
            var term = pick.term.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !term.isEmpty, !pick.zh.isEmpty else { continue }
            let expression = pick.isExpression
            var phonetic = "", rank = 0, spell: [String] = []
            if expression {
                term = term.lowercased()
                spell = hardWords(in: PhraseEntry(phrase: term, tokens: term.split(separator: " ").map(String.init), zh: pick.zh),
                                  level: level)
            } else {
                let lower = term.lowercased()
                let base = dictionary.lemma(of: lower)
                if base != lower, Self.isParticiple(lower), SenseMatch.isAdjective(pick.zh) {
                    term = lower   // "harried" 焦头烂额的 is not "harry"
                    phonetic = dictionary.adjective(lower)?.phonetic ?? ""
                    rank = dictionary.entry(for: base)?.rank ?? 0
                } else if let entry = dictionary.entry(for: base) ?? dictionary.entry(for: lower) {
                    term = entry.word
                    phonetic = entry.phonetic
                    rank = entry.rank
                } else {
                    term = lower
                }
            }
            // Use the AI's quote when it is really in the text; otherwise the text's own sentence
            // with the word in it, so the example and the order are always right.
            let quote = Self.normalize(pick.sentence)
            var sentence = quote
            var position: Range<String.Index>?
            if !quote.isEmpty, let full = sentences.first(where: { $0.contains(quote.prefix(40)) && uses(term, $0) }) {
                if full.count <= 220 { sentence = full }   // a part of a sentence becomes the whole one
                position = normalized.range(of: String(full.prefix(40)))
            }
            if position == nil {
                let probe = Self.probe(for: expression ? term : pick.term, original: pick.term)
                if let found = sentences.first(where: { uses(term, $0) })
                    ?? sentences.first(where: { $0.range(of: probe, options: .caseInsensitive) != nil }) {
                    sentence = found
                    position = normalized.range(of: String(found.prefix(40)))
                }
            }
            if !expression {
                if let form = adjectiveForm(of: term, meaning: pick.zh, in: sentence) {
                    term = form
                    phonetic = dictionary.adjective(form)?.phonetic ?? ""
                }
                spell = [term]
            }
            guard seen.insert(term).inserted else { continue }
            let item = ExtractedItem(term: term, isExpression: expression, phonetic: phonetic, zh: pick.zh,
                                     example: sentence, dictExamples: dictionary.examples(for: term, meaning: pick.zh),
                                     spellWords: spell, rank: rank, count: 1)
            placed.append((position.map { normalized.distance(from: normalized.startIndex, to: $0.lowerBound) }
                           ?? Int.max - picks.count + index, item))
        }
        return placed.sorted { $0.position < $1.position }.map(\.item)
    }
}
