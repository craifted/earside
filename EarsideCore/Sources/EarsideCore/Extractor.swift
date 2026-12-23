import Foundation
import NaturalLanguage

/// A word or expression picked out of a source, ready to be stored and read aloud.
public struct ExtractedItem: Equatable, Sendable {
    public let term: String
    public let isExpression: Bool
    public let phonetic: String
    public let zh: String
    /// A sentence from the source that uses the term.
    public let example: String
    /// Example sentences from the dictionary; read instead of `example` when there are any.
    public let dictExamples: [DictExample]
    /// Words to spell out loud. A new word spells itself; an expression spells only
    /// its hard words, and nothing when every word in it is easy.
    public let spellWords: [String]
    /// Frequency rank of the word (0 when unknown or for expressions).
    public let rank: Int
    /// How often the term occurs in the source.
    public let count: Int
}

public struct ExtractionOptions: Sendable {
    public var level: VocabLevel
    public var maxWords: Int
    public var maxExpressions: Int

    public init(level: VocabLevel, maxWords: Int = 120, maxExpressions: Int = 30) {
        self.level = level
        self.maxWords = maxWords
        self.maxExpressions = maxExpressions
    }
}

public final class VocabExtractor {
    let dictionary: VocabDictionary
    private var easyCache: [String: Bool] = [:]

    static let functionWords: Set<String> = [
        "a", "an", "the", "to", "of", "in", "on", "at", "for", "with", "by", "up", "down", "out", "off",
        "over", "into", "onto", "from", "about", "away", "back", "through", "around", "round", "as",
        "under", "after", "upon", "against", "along", "across", "it", "no", "not", "all", "be",
    ]
    static let objectSlots: Set<String> = ["sb", "sth", "somebody", "something", "someone"]
    static let possessiveSlots: Set<String> = ["one's", "sb's", "sth's"]
    static let possessives: Set<String> = ["my", "your", "his", "her", "its", "our", "their", "one's"]
    static let reflexives: Set<String> = ["myself", "yourself", "himself", "herself", "itself", "ourselves",
                                          "yourselves", "themselves", "oneself"]

    public init(dictionary: VocabDictionary) {
        self.dictionary = dictionary
    }

    struct Token {
        let raw: String
        let lower: String
        let lemma: String
        let range: NSRange
        let isCapitalized: Bool
        /// Could stand in for "sb"/"sth": a noun, pronoun, determiner, adjective or number.
        var isNounish = true
        /// Used as a noun, pronoun, determiner or number (not a verb or adjective).
        var isNominal = false
        var isAdjective = false
        /// Punctuation (comma, dash, bracket…) sits between this token and the previous one.
        var afterBreak = false
    }

    /// Particles that can follow an object: "figure it out", "turn the lights off".
    static let separableParticles: Set<String> = ["up", "down", "out", "off", "over", "away", "back", "around",
                                                  "through", "along", "aside", "apart", "together", "forward"]

    static let particles: Set<String> = ["up", "down", "out", "off", "over", "away", "back", "in", "on", "around",
                                         "through", "about", "for", "to", "of", "with", "from", "by", "at", "into"]

    func canFillSlot(_ t: Token) -> Bool {
        t.isNounish && !t.afterBreak && !Self.particles.contains(t.lower)
    }

    private struct Hit {
        var item: ExtractedItemDraft
        var position: Int
        var count: Int
    }

    private struct ExtractedItemDraft {
        var term: String
        var isExpression: Bool
        var phonetic: String
        var zh: String
        var example: String
        var spellWords: [String]
        var rank: Int
    }

    public func extract(from text: String, options: ExtractionOptions) -> [ExtractedItem] {
        let sentences = Self.sentences(in: Self.normalize(text))
        var words: [String: Hit] = [:]
        var expressions: [String: Hit] = [:]
        var position = 0
        let tokenized = sentences.map(tokenize)
        var lowerCased = Set<String>(), capitalized = Set<String>()
        for tokens in tokenized {
            for (index, token) in tokens.enumerated() {
                if !token.isCapitalized { lowerCased.insert(token.lower) }
                else if index > 0 { capitalized.insert(token.lower) }
            }
        }

        for (sentence, tokens) in zip(sentences, tokenized) {
            guard !tokens.isEmpty else { continue }
            var covered = Set<Int>()

            // Expressions first, so words used only inside them are not listed twice.
            // Where two overlap ("tip in" / "in favor of"), the longer one wins.
            let found = (0..<tokens.count).compactMap { i -> (start: Int, end: Int, phrase: PhraseEntry)? in
                guard let (phrase, end) = longestPhrase(at: i, in: tokens, level: options.level) else { return nil }
                return (i, end, phrase)
            }.sorted { a, b in
                a.phrase.tokens.count != b.phrase.tokens.count ? a.phrase.tokens.count > b.phrase.tokens.count : a.start < b.start
            }
            for m in found where covered.isDisjoint(with: m.start..<m.end) {
                covered.formUnion(m.start..<m.end)
                let phrase = m.phrase
                if var hit = expressions[phrase.phrase] {
                    hit.count += 1
                    expressions[phrase.phrase] = hit
                } else {
                    let draft = ExtractedItemDraft(
                        term: phrase.phrase, isExpression: true, phonetic: "", zh: phrase.zh,
                        example: Self.example(sentence, tokens: tokens, from: m.start, to: m.end - 1),
                        spellWords: hardWords(in: phrase, level: options.level), rank: phrase.freq)
                    expressions[phrase.phrase] = Hit(item: draft, position: position + m.start, count: 1)
                }
            }

            for (index, token) in tokens.enumerated() where !covered.contains(index) {
                // Mid-sentence capitals are usually names; all-caps are acronyms.
                if token.isCapitalized && index > 0 { continue }
                // "Harry couldn't keep up" is a person, not harry 折磨.
                if token.isCapitalized, dictionary.isUsuallyName(token.lower), !lowerCased.contains(token.lower),
                   capitalized.contains(token.lower) || Self.isName(token, in: sentence) { continue }
                if token.raw.count > 1 && token.raw == token.raw.uppercased() { continue }
                if token.raw.contains("'") { continue } // don't, we've, you're
                guard token.lemma.count >= 3, let entry = lookup(token) else { continue }
                guard !options.level.knows(entry) else { continue }
                // "a harried mom": the adjective, not the verb it comes from.
                let adjective = token.lower != entry.word && Self.isAdjectiveUse(tokens, index)
                    ? dictionary.adjective(token.lower) : nil
                let term = adjective?.form ?? entry.word
                if var hit = words[term] {
                    hit.count += 1
                    words[term] = hit
                } else {
                    let draft = ExtractedItemDraft(
                        term: term, isExpression: false, phonetic: adjective?.phonetic ?? entry.phonetic,
                        zh: adjective?.zh ?? entry.zh,
                        example: Self.example(sentence, tokens: tokens, from: index, to: index),
                        spellWords: [term], rank: entry.rank)
                    words[term] = Hit(item: draft, position: position + index, count: 1)
                }
            }
            position += tokens.count
        }

        let pickedWords = words.values
            .sorted { a, b in
                let ra = a.item.rank == 0 ? Int.max : a.item.rank
                let rb = b.item.rank == 0 ? Int.max : b.item.rank
                return ra != rb ? ra < rb : a.count > b.count
            }
            .prefix(options.maxWords)
        // Hardest first: ones with a word the learner doesn't know, then the least common.
        let pickedExpressions = expressions.values
            .sorted { a, b in
                let ha = !a.item.spellWords.isEmpty, hb = !b.item.spellWords.isEmpty
                if ha != hb { return ha }
                return a.item.rank != b.item.rank ? a.item.rank < b.item.rank : a.position < b.position
            }
            .prefix(options.maxExpressions)

        return (Array(pickedWords) + Array(pickedExpressions))
            .sorted { $0.position < $1.position }
            .map { hit in
                ExtractedItem(term: hit.item.term, isExpression: hit.item.isExpression,
                              phonetic: hit.item.phonetic, zh: hit.item.zh, example: hit.item.example,
                              dictExamples: dictionary.examples(for: hit.item.term, meaning: hit.item.zh),
                              spellWords: hit.item.spellWords, rank: hit.item.isExpression ? 0 : hit.item.rank,
                              count: hit.count)
            }
    }

    // MARK: Words

    private static let beforeAdjective: Set<String> = [
        "a", "an", "the", "very", "so", "too", "quite", "rather", "more", "most", "really", "extremely",
        "my", "your", "his", "her", "its", "our", "their", "some", "this", "that", "these", "those"]

    /// Tagged as an adjective, or placed like one ("a harrowing experience"), which the tagger can miss.
    private static func isAdjectiveUse(_ tokens: [Token], _ i: Int) -> Bool {
        if i + 1 < tokens.count, !tokens[i + 1].afterBreak, tokens[i + 1].lower == "by" { return false }
        if tokens[i].isAdjective { return true }
        guard i > 0, !tokens[i].afterBreak, beforeAdjective.contains(tokens[i - 1].lower) else { return false }
        return i + 1 == tokens.count || tokens[i + 1].afterBreak || !["of", "to", "the", "a"].contains(tokens[i + 1].lower)
    }

    private static func isName(_ token: Token, in sentence: String) -> Bool {
        guard let range = Range(token.range, in: sentence) else { return false }
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = sentence
        let (tag, _) = tagger.tag(at: range.lowerBound, unit: .word, scheme: .nameType)
        return tag == .personalName || tag == .placeName || tag == .organizationName
    }

    private func lookup(_ token: Token) -> WordEntry? {
        if let entry = dictionary.entry(for: token.lemma) { return entry }
        if token.lemma != token.lower, let entry = dictionary.entry(for: token.lower) { return entry }
        return nil
    }

    /// Words of an expression that the learner probably doesn't know yet.
    func hardWords(in phrase: PhraseEntry, level: VocabLevel) -> [String] {
        phrase.tokens.filter { word in
            guard !Self.functionWords.contains(word), !Self.objectSlots.contains(word),
                  !Self.possessiveSlots.contains(word), word != "oneself" else { return false }
            guard let entry = dictionary.entry(for: dictionary.lemma(of: word)) else { return false }
            return !level.knows(entry)
        }
    }

    // MARK: Expressions

    /// Whether the learner probably knows this expression already. Only expressions made of
    /// words they know can be: when the meaning is just the words' meanings ("make a choice"),
    /// when it is common ("give up"), or when it is so rare a match is likely an accident.
    func isEasy(_ phrase: PhraseEntry, level: VocabLevel) -> Bool {
        let key = level.rawValue + "|" + phrase.phrase
        if let cached = easyCache[key] { return cached }
        let easy = hardWords(in: phrase, level: level).isEmpty
            && (phrase.literal
                || phrase.freq > level.expressionFrequencyLimit
                || phrase.freq < VocabLevel.expressionMinimumFrequency)
        easyCache[key] = easy
        return easy
    }

    /// Whether an expression already in someone's list would be left out today: it is easy at
    /// this level, or the dictionary no longer lists it.
    public func wouldSkipExpression(_ term: String, level: VocabLevel) -> Bool {
        guard let first = term.split(separator: " ").first.map(String.init),
              let phrase = dictionary.phrases(startingWith: first).first(where: { $0.phrase == term }) else {
            return true
        }
        return isEasy(phrase, level: level)
    }

    private func longestPhrase(at start: Int, in tokens: [Token], level: VocabLevel) -> (PhraseEntry, Int)? {
        var candidates = dictionary.phrases(startingWith: tokens[start].lemma)
        if tokens[start].lower != tokens[start].lemma {
            candidates += dictionary.phrases(startingWith: tokens[start].lower)
        }
        var best: (PhraseEntry, Int)?
        for phrase in candidates {
            if let best, best.0.tokens.count >= phrase.tokens.count { continue }
            // "deal with", "fond of" — but not the noun in "a key figure in the debate".
            if phrase.tokens.count == 2, Self.particles.contains(phrase.tokens[1]), tokens[start].isNominal { continue }
            if isEasy(phrase, level: level) { continue }
            if let end = match(phrase.tokens, k: 1, tokens: tokens, j: start + 1, gapUsed: false) {
                best = (phrase, end)
            }
        }
        return best
    }

    /// Matches pattern[k...] against tokens[j...]; returns the end index on success.
    /// "sb"/"sth" stand for 1–3 words, "one's" for a possessive, and a verb-led
    /// expression may have a short object after its verb ("take it for granted").
    func match(_ pattern: [String], k: Int, tokens: [Token], j: Int, gapUsed: Bool) -> Int? {
        if k == pattern.count { return j }
        guard j < tokens.count else { return nil }
        let p = pattern[k]

        if Self.objectSlots.contains(p) {
            for length in 1...3 where j + length <= tokens.count && tokens[j..<(j + length)].allSatisfy(canFillSlot) {
                if let end = match(pattern, k: k + 1, tokens: tokens, j: j + length, gapUsed: gapUsed) { return end }
            }
            return nil
        }

        let token = tokens[j]
        if token.afterBreak { return nil }
        let matches: Bool
        if Self.possessiveSlots.contains(p) {
            matches = Self.possessives.contains(token.lower) || token.lower.hasSuffix("'s")
        } else if p == "oneself" {
            matches = Self.reflexives.contains(token.lower)
        } else {
            matches = token.lower == p || token.lemma == p
        }
        if matches, let end = match(pattern, k: k + 1, tokens: tokens, j: j + 1, gapUsed: gapUsed) {
            return end
        }

        let verbLed = !Self.functionWords.contains(pattern[0])
            && (pattern.count >= 3 || (pattern.count == 2 && Self.separableParticles.contains(pattern[1])))
        if k == 1 && !gapUsed && verbLed {
            for gap in 1...3 where j + gap < tokens.count && tokens[j..<(j + gap)].allSatisfy(canFillSlot) {
                if let end = match(pattern, k: k, tokens: tokens, j: j + gap, gapUsed: true) { return end }
            }
        }
        return nil
    }

    // MARK: Text handling

    static func normalize(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{00AD}", with: "")
        // Re-join words hyphenated across PDF line breaks: "consi-\nder" -> "consider".
        t = t.replacingOccurrences(of: #"([a-z])-\s*\n\s*([a-z])"#, with: "$1$2", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var result: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { result.append(s) }
            return true
        }
        return result
    }

    private static let wordPattern = try! NSRegularExpression(pattern: "[A-Za-z]+(?:['-][A-Za-z]+)*")

    private static let nounish: Set<NLTag> = [.noun, .pronoun, .determiner, .adjective, .number, .personalName,
                                              .placeName, .organizationName, .otherWord]

    private static let nominal: Set<NLTag> = [.noun, .pronoun, .determiner, .number, .personalName,
                                              .placeName, .organizationName]

    private static let breakCharacters = CharacterSet(charactersIn: ",;:()[]\"—–-")

    func tokenize(_ sentence: String) -> [Token] {
        let ns = sentence as NSString
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = sentence
        var previousEnd = 0
        return Self.wordPattern.matches(in: sentence, range: NSRange(location: 0, length: ns.length)).map { m in
            let gapText = ns.substring(with: NSRange(location: previousEnd, length: m.range.location - previousEnd))
            previousEnd = NSMaxRange(m.range)
            let raw = ns.substring(with: m.range)
            var lower = raw.lowercased()
            if lower.hasSuffix("'s") && lower.count > 3 { lower.removeLast(2) }
            let first = raw.first!
            var token = Token(raw: raw, lower: lower, lemma: dictionary.lemma(of: lower),
                              range: m.range, isCapitalized: first.isUppercase)
            token.afterBreak = gapText.rangeOfCharacter(from: Self.breakCharacters) != nil
            if let r = Range(m.range, in: sentence) {
                let (tag, _) = tagger.tag(at: r.lowerBound, unit: .word, scheme: .lexicalClass)
                if let tag {
                    token.isNounish = Self.nounish.contains(tag)
                    token.isNominal = Self.nominal.contains(tag)
                    token.isAdjective = tag == .adjective
                }
            }
            return token
        }
    }

    /// The sentence, cut to about 25 words around the term when it is long.
    static func example(_ sentence: String, tokens: [Token], from: Int, to: Int) -> String {
        let ns = sentence as NSString
        guard tokens.count > 28 else { return sentence }
        let lo = max(0, from - 10), hi = min(tokens.count - 1, to + 12)
        let start = tokens[lo].range.location
        let end = NSMaxRange(tokens[hi].range)
        var s = ns.substring(with: NSRange(location: start, length: end - start))
        if lo > 0 { s = "… " + s }
        if hi < tokens.count - 1 { s += " …" } else if let last = sentence.last, ".!?".contains(last) { s.append(last) }
        return s
    }
}
