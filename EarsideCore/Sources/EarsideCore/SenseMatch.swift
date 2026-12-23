import Foundation

/// Compares Chinese meanings, so an example sentence is only used with a meaning it shows.
public enum SenseMatch {
    /// Characters too common to tell meanings apart.
    static let common = Set("的地得了着过是在有不使人们这那他她它我你一个上下中大小与和或及其被把对于为以之等某物事者性化可能会到出来去用作成")
    static let commonPairs: Set<String> = ["没有", "一种", "非常", "进行"]

    /// The pieces of a meaning that show it's meant: two characters in a row, or a one-character
    /// sense. "v. 侧身缓慢移动，挪" -> 侧身 身缓 缓慢 慢移 移动 挪. Single characters of longer senses
    /// aren't enough: 侧身移动 isn't 侧边栏.
    static func pieces(_ zh: String) -> Set<String> {
        let plain = zh.replacingOccurrences(of: #"[（(].*?[)）]"#, with: "", options: .regularExpression)
        var result = Set<String>()
        for run in plain.split(whereSeparator: { !isHan($0) }) {
            var sense = Array(run)
            if sense.count > 1, let last = sense.last, "的地".contains(last) { sense.removeLast() }
            if sense.count == 1, !common.contains(sense[0]) { result.insert(String(sense[0])) }
            for (a, b) in zip(sense, sense.dropFirst()) where !(common.contains(a) && common.contains(b)) {
                result.insert(String([a, b]))
            }
        }
        return result.subtracting(commonPairs)
    }

    private static func isHan(_ c: Character) -> Bool {
        c.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) }
    }

    /// Whether a Chinese text shows this meaning.
    static func shows(_ meaning: String, in text: String) -> Bool {
        pieces(meaning).contains { text.contains($0) }
    }

    /// Whether a meaning describes an adjective: "adj. 疲惫的", "焦头烂额的".
    static func isAdjective(_ zh: String) -> Bool {
        let text = zh.trimmingCharacters(in: .whitespaces).lowercased()
        if text.hasPrefix("adj") || text.hasPrefix("a.") { return true }
        if text.range(of: #"^[a-z]+\."#, options: .regularExpression) != nil { return false }
        let first = text.split(whereSeparator: { "，,；;、/".contains($0) }).first.map(String.init) ?? text
        return first.trimmingCharacters(in: .whitespaces).hasSuffix("的")
    }
}

extension VocabDictionary {
    /// Example sentences that fit `meaning`. The dictionary's own meaning takes all of them. So does
    /// a meaning from a text (the AI's) that agrees with it, for a word with one part of speech.
    /// Any other takes only the sentences whose translation shows it.
    public func examples(for term: String, meaning: String) -> [DictExample] {
        let all = examples(for: term)
        guard !all.isEmpty else { return [] }
        if let listed = listedMeaning(of: term) {
            if meaning == listed || meaning == adjective(term)?.zh { return all }
            if !listed.contains("；"), SenseMatch.shows(meaning, in: listed) { return all }
        }
        return all.filter { SenseMatch.shows(meaning, in: $0.zh) }
    }

    private func listedMeaning(of term: String) -> String? {
        if let entry = entry(for: term) { return entry.zh }
        if let adjective = adjective(term) { return adjective.zh }
        guard let first = term.split(separator: " ").first else { return nil }
        return phrases(startingWith: String(first)).first { $0.phrase == term }?.zh
    }
}

/// Corrected details for a word already in someone's list.
public struct ItemRepair: Equatable, Sendable {
    public let term: String
    public let phonetic: String
    public let examples: [DictExample]
}

extension VocabExtractor {
    /// "harried" when "harry" is listed with an adjective's meaning (焦头烂额的) and the sentence
    /// says "harried"; nil when the listed form is right.
    func adjectiveForm(of term: String, meaning: String, in sentence: String) -> String? {
        guard SenseMatch.isAdjective(meaning) else { return nil }
        if let entry = dictionary.entry(for: term), entry.zh.contains("adj.") { return nil }
        return tokenize(sentence).first {
            $0.lower != term && $0.lemma == term && Self.isParticiple($0.lower)
        }?.lower
    }

    static func isParticiple(_ word: String) -> Bool {
        word.hasSuffix("ed") || word.hasSuffix("ing") || word.hasSuffix("en")
    }

    /// The right form, phonetic and example sentences for an item saved by an earlier version.
    public func repair(term: String, isExpression: Bool, phonetic: String, meaning: String, example: String) -> ItemRepair {
        var term = term, phonetic = phonetic
        if !isExpression, dictionary.entry(for: term)?.zh != meaning,
           let form = adjectiveForm(of: term, meaning: meaning, in: example) {
            term = form
            phonetic = dictionary.adjective(form)?.phonetic ?? ""
        }
        return ItemRepair(term: term, phonetic: phonetic, examples: dictionary.examples(for: term, meaning: meaning))
    }
}
