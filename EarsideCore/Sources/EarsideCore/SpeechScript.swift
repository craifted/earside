import Foundation

/// The parts read aloud for one item, in order.
public enum SpeechPart: Equatable, Sendable {
    case term(String)
    case spelling(word: String, letters: [String])
    case meaning(String)
    case example(String)

    public var kind: Kind {
        switch self {
        case .term: return .term
        case .spelling: return .spelling
        case .meaning: return .meaning
        case .example: return .example
        }
    }

    public enum Kind: Int, CaseIterable, Sendable { case term, spelling, meaning, example }

    /// Language the part is spoken in.
    public var languageCode: String {
        if case .meaning = self { return "zh-CN" }
        return "en-US"
    }

    /// The exact text handed to the speech synthesizer.
    public var spokenText: String {
        switch self {
        case .term(let t): return SpeechScript.speakableTerm(t)
        case .spelling(_, let letters): return letters.joined(separator: ", ")
        case .meaning(let zh): return SpeechScript.speakableChinese(zh)
        case .example(let e): return e
        }
    }
}

public struct ReadingParts: Codable, Equatable, Sendable {
    public var word = true
    public var spelling = true
    public var meaning = true
    public var example = true
    public init() {}
}

public enum SpeechScript {
    public static func parts(term: String, isExpression: Bool, spellWords: [String], zh: String,
                             example: String, include: ReadingParts) -> [SpeechPart] {
        var parts: [SpeechPart] = []
        if include.word { parts.append(.term(term)) }
        if include.spelling {
            let toSpell = isExpression ? spellWords : (spellWords.isEmpty ? [] : [term])
            for word in toSpell { parts.append(.spelling(word: word, letters: letters(of: word))) }
        }
        if include.meaning, !zh.isEmpty { parts.append(.meaning(zh)) }
        if include.example, !example.isEmpty { parts.append(.example(example)) }
        return parts
    }

    /// Upper-case letters read as letter names: "U, B, I…"; hyphens and apostrophes by name.
    public static func letters(of word: String) -> [String] {
        word.compactMap { ch in
            switch ch {
            case "-": return "hyphen"
            case "'": return "apostrophe"
            case " ": return nil
            default: return String(ch).uppercased()
            }
        }
    }

    /// Dictionary shorthand read in full: "put sth on" -> "put something on".
    public static func speakableTerm(_ term: String) -> String {
        let words: [String: String] = ["sb": "somebody", "sth": "something", "sb's": "somebody's", "sth's": "something's"]
        return term.split(separator: " ").map { words[String($0)] ?? String($0) }.joined(separator: " ")
    }

    private static let posPattern = try! NSRegularExpression(
        pattern: #"\b(?:n|v|vt|vi|adj|adv|a|ad|prep|conj|pron|art|aux|num|int|interj|abbr|pl)\.\s*"#)

    /// Strips part-of-speech labels and ellipses so a Chinese voice reads it cleanly.
    public static func speakableChinese(_ zh: String) -> String {
        let ns = zh as NSString
        var s = posPattern.stringByReplacingMatches(in: zh, range: NSRange(location: 0, length: ns.length),
                                                    withTemplate: "")
        s = s.replacingOccurrences(of: "...", with: "")
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "；", with: "。")
        return s.trimmingCharacters(in: .whitespaces)
    }
}
