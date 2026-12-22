import Foundation

/// A piece of an example sentence, read with a short pause after it.
public struct Phrase: Equatable, Sendable {
    public let text: String
    /// Pause after this phrase, in milliseconds (0 after the last one).
    public let pauseMs: Int
}

/// Splits an example sentence into phrases so it can be read clearly: a longer pause after
/// commas and similar marks, a short one before words that start a new clause, and in long
/// stretches before a preposition. Never splits inside the word or expression being learned.
public enum SentencePhrasing {
    static let clauseStarters: Set<String> = ["and", "but", "or", "because", "that", "which", "who", "whom", "whose",
                                              "when", "while", "if", "so", "although", "though", "since", "until",
                                              "where", "unless", "whether", "after", "before"]
    /// Not "to": it is usually part of a verb ("born to raise").
    static let prepositions: Set<String> = ["in", "on", "at", "for", "with", "from", "about", "into", "by",
                                            "during", "without", "through", "between", "under", "over"]
    static let slots: Set<String> = ["sb", "sth", "somebody", "something", "someone", "one's", "sb's", "oneself"]

    public static let punctuationPause = 380
    public static let clausePause = 240
    public static let longStretchPause = 180

    public static func phrases(_ sentence: String, term: String) -> [Phrase] {
        let words = sentence.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > 3 else { return [Phrase(text: sentence, pauseMs: 0)] }
        let bare = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        let protected = protectedRange(bare, term: term)

        var phrases: [Phrase] = []
        var current: [String] = []
        func close(_ pause: Int) {
            guard !current.isEmpty else { return }
            phrases.append(Phrase(text: current.joined(separator: " "), pauseMs: pause))
            current = []
        }
        for (i, word) in words.enumerated() {
            let remaining = words.count - i
            let canBreakHere = !current.isEmpty && !(protected.map { $0.contains(i) && $0.contains(i - 1) } ?? false)
            if canBreakHere && remaining >= 2 {
                if clauseStarters.contains(bare[i]) && current.count >= 3 {
                    close(clausePause)
                } else if prepositions.contains(bare[i]) && current.count >= 5 && wordsToNextMark(words, from: i) >= 3 {
                    close(longStretchPause)
                }
            }
            current.append(word)
            let endsWithMark = word.last.map { ",;:—–".contains($0) } ?? false
            if endsWithMark && remaining > 1 && !(protected?.contains(i + 1) ?? false && protected?.contains(i) ?? false) {
                close(punctuationPause)
            }
        }
        close(0)
        return phrases
    }

    /// Words from `index` up to and including the next comma-like mark or the end.
    static func wordsToNextMark(_ words: [String], from index: Int) -> Int {
        var count = 0
        for word in words[index...] {
            count += 1
            if let last = word.last, ",;:—–.!?".contains(last) { break }
        }
        return count
    }

    /// Word indices covered by the term in this sentence, matched loosely ("took ... for granted").
    static func protectedRange(_ bare: [String], term: String) -> ClosedRange<Int>? {
        let parts = term.lowercased().split(separator: " ").map(String.init).filter { !slots.contains($0) }
        guard parts.count > 1, let first = parts.first else { return nil }
        func matches(_ word: String, _ part: String) -> Bool {
            let stem = part.count > 4 ? String(part.prefix(part.count - 2)) : part
            return word == part || word.hasPrefix(stem)
        }
        for start in bare.indices where matches(bare[start], first) {
            var position = start
            var ok = true
            for part in parts.dropFirst() {
                guard let next = (position + 1..<min(bare.count, position + 5)).first(where: { matches(bare[$0], part) }) else {
                    ok = false; break
                }
                position = next
            }
            if ok { return start...position }
        }
        return nil
    }

    /// SSML for the synthesizer: the phrases with breaks between them, at `ratePercent` of
    /// normal speed. (With SSML the synthesizer ignores the utterance's own rate.)
    public static func ssml(_ phrases: [Phrase], ratePercent: Int = 100) -> String {
        let body = phrases.map { phrase -> String in
            escape(phrase.text) + (phrase.pauseMs > 0 ? "<break time=\"\(phrase.pauseMs)ms\"/>" : "")
        }.joined(separator: " ")
        let rate = min(max(ratePercent, 40), 150)
        return "<speak><prosody rate=\"\(rate)%\">\(body)</prosody></speak>"
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
