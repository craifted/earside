import Foundation

/// A band of word frequency used by the level test: band 0 holds the most common words.
public struct LevelBand: Sendable, Equatable {
    public let index: Int
    public let ranks: ClosedRange<Int>

    public static let all: [LevelBand] = [
        LevelBand(index: 0, ranks: 1...2000),
        LevelBand(index: 1, ranks: 2001...3500),
        LevelBand(index: 2, ranks: 3501...5000),
        LevelBand(index: 3, ranks: 5001...7000),
        LevelBand(index: 4, ranks: 7001...10000),
        LevelBand(index: 5, ranks: 10001...16000),
    ]
}

/// One multiple-choice question: pick the Chinese meaning of `word` as used in `sentence`.
public struct QuizQuestion: Codable, Equatable, Sendable, Identifiable {
    public var id: String { word }
    public let word: String
    public let sentence: String
    /// Four Chinese meanings, shuffled; `answer` is the right one's index.
    public let options: [String]
    public let answer: Int
    public let band: Int
}

public enum QuizAnswer: String, Codable, Sendable {
    case right, wrong, unknown
}

public struct QuizRecord: Codable, Equatable, Sendable {
    public let word: String
    public let band: Int
    public let answer: QuizAnswer
}

/// The level test's outcome.
public struct LevelResult: Codable, Equatable, Sendable {
    public let level: VocabLevel
    public let vocabularySize: Int
    public let summary: String
    public let strengths: String
    public let toWorkOn: String
    public let date: Date

    public init(level: VocabLevel, vocabularySize: Int, summary: String, strengths: String, toWorkOn: String, date: Date = Date()) {
        self.level = level
        self.vocabularySize = vocabularySize
        self.summary = summary
        self.strengths = strengths
        self.toWorkOn = toWorkOn
        self.date = date
    }

    /// "CET-6+" style label: the level, plus a "+" when the size is well above its threshold.
    public var label: String {
        level.label + (vocabularySize >= level.rankThreshold + 1000 && level != .gre ? "+" : "")
    }
}

extension VocabLevel {
    /// The level whose known-word threshold a vocabulary of this size reaches.
    public static func forVocabulary(_ size: Int) -> VocabLevel {
        if size >= 10000 { return .gre }
        if size >= 7000 { return .ielts }
        if size >= 5000 { return .cet6 }
        return .cet4
    }
}

/// Runs the quiz on the phone: a right answer moves to harder words, a wrong one to easier.
public struct AdaptiveQuiz: Sendable {
    public private(set) var records: [QuizRecord] = []
    public private(set) var band: Int
    public let length: Int
    private var pool: [Int: [QuizQuestion]]

    public init(questions: [QuizQuestion], length: Int = 20, startBand: Int = 2) {
        pool = Dictionary(grouping: questions, by: \.band)
        self.length = min(length, questions.count)
        band = startBand
    }

    public var isFinished: Bool { records.count >= length || current == nil }

    /// The next question: from the current band, else the nearest band that still has one.
    public var current: QuizQuestion? {
        guard records.count < length else { return nil }
        for distance in 0..<LevelBand.all.count {
            for b in [band + distance, band - distance] where (pool[b] ?? []).isEmpty == false {
                return pool[b]?.first
            }
        }
        return nil
    }

    public mutating func answer(_ choice: Int?) {
        guard let q = current else { return }
        pool[q.band]?.removeFirst()
        let result: QuizAnswer = choice == nil ? .unknown : choice == q.answer ? .right : .wrong
        records.append(QuizRecord(word: q.word, band: q.band, answer: result))
        band = result == .right ? min(band + 1, LevelBand.all.count - 1) : max(band - 1, 0)
    }

    /// Estimate without AI: the top of the hardest band answered at least 60% right,
    /// counting only bands that were asked at least twice.
    public static func estimate(_ records: [QuizRecord]) -> Int {
        var size = 1000
        for band in LevelBand.all {
            let asked = records.filter { $0.band == band.index }
            guard asked.count >= 2 else { continue }
            let right = Double(asked.filter { $0.answer == .right }.count) / Double(asked.count)
            if right >= 0.6 { size = band.ranks.upperBound } else if right < 0.4 { break }
        }
        return size
    }
}

/// Prompts and answer formats for the AI parts of the level test.
public enum LevelTestAI {
    public static func pickWords(from dictionary: VocabDictionary, perBand: Int = 5) -> [(WordEntry, Int)] {
        LevelBand.all.flatMap { band in dictionary.sampleWords(ranks: band.ranks, count: perBand).map { ($0, band.index) } }
    }

    public static let questionSystem = """
        You write vocabulary test questions for Chinese learners of English. For each word you get, \
        write one natural English sentence (8–16 words) that uses the word in its most common meaning, \
        the correct Chinese meaning of the word as used in that sentence (2–8 characters), and three wrong \
        Chinese meanings that are plausible, the same part of speech, and clearly different from the right one.
        """

    public static func questionPrompt(_ words: [(WordEntry, Int)]) -> String {
        "Words (with a dictionary meaning as a hint):\n" + words.map { "- \($0.0.word): \($0.0.zh)" }.joined(separator: "\n")
    }

    public static let questionSchema = """
        {"type":"object","additionalProperties":false,"required":["questions"],"properties":{"questions":{"type":"array",
        "items":{"type":"object","additionalProperties":false,"required":["word","sentence","correct","wrong"],
        "properties":{"word":{"type":"string"},"sentence":{"type":"string"},"correct":{"type":"string"},
        "wrong":{"type":"array","items":{"type":"string"}}}}}}}
        """

    struct RawQuestions: Decodable {
        struct Q: Decodable { let word: String; let sentence: String; let correct: String; let wrong: [String] }
        let questions: [Q]
    }

    /// Questions from the AI's answer, options shuffled, matched back to the words' bands.
    public static func questions(from data: Data, words: [(WordEntry, Int)]) throws -> [QuizQuestion] {
        let raw = try JSONDecoder().decode(RawQuestions.self, from: data)
        let bands = Dictionary(words.map { ($0.0.word.lowercased(), $0.1) }, uniquingKeysWith: { a, _ in a })
        return raw.questions.compactMap { q in
            guard let band = bands[q.word.lowercased()], q.wrong.count >= 3, !q.correct.isEmpty else { return nil }
            var options = Array(q.wrong.prefix(3)) + [q.correct]
            options.shuffle()
            return QuizQuestion(word: q.word, sentence: q.sentence, options: options,
                                answer: options.firstIndex(of: q.correct) ?? 3, band: band)
        }
    }

    public static let resultSystem = """
        You assess a Chinese learner's English vocabulary from an adaptive word quiz. Words are grouped in \
        frequency bands: band 0 = the 2,000 most common words, 1 = 2,001–3,500, 2 = 3,501–5,000, \
        3 = 5,001–7,000, 4 = 7,001–10,000, 5 = 10,001–16,000. "unknown" means the learner said they didn't know it. \
        Estimate how many English words they know, and give their level: cet4 (under 5,000 words), \
        cet6 (5,000–7,000), ielts (7,000–10,000) or gre (10,000+). Write summary, strengths and toWorkOn as one \
        short, encouraging sentence each, in simple English.
        """

    public static func resultPrompt(_ records: [QuizRecord]) -> String {
        "Answers, in order:\n" + records.map { "- band \($0.band): \($0.word) — \($0.answer.rawValue)" }.joined(separator: "\n")
    }

    public static let resultSchema = """
        {"type":"object","additionalProperties":false,"required":["level","vocabularySize","summary","strengths","toWorkOn"],
        "properties":{"level":{"type":"string","enum":["cet4","cet6","ielts","gre"]},"vocabularySize":{"type":"integer"},
        "summary":{"type":"string"},"strengths":{"type":"string"},"toWorkOn":{"type":"string"}}}
        """

    struct RawResult: Decodable {
        let level: String; let vocabularySize: Int; let summary: String; let strengths: String; let toWorkOn: String
    }

    public static func result(from data: Data) throws -> LevelResult {
        let raw = try JSONDecoder().decode(RawResult.self, from: data)
        let size = max(500, min(raw.vocabularySize, 30000))
        // The level follows the estimated size, so the two never disagree.
        return LevelResult(level: .forVocabulary(size), vocabularySize: size,
                           summary: raw.summary, strengths: raw.strengths, toWorkOn: raw.toWorkOn)
    }

    /// Used when the AI can't be reached for the final step.
    public static func offlineResult(_ records: [QuizRecord]) -> LevelResult {
        let size = AdaptiveQuiz.estimate(records)
        let right = records.filter { $0.answer == .right }.count
        return LevelResult(level: .forVocabulary(size), vocabularySize: size,
                           summary: "You got \(right) of \(records.count) right.",
                           strengths: "Words up to about the \(size.formatted())th most common.",
                           toWorkOn: "Less common words above that.")
    }
}
