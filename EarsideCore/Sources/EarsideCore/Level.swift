import Foundation

/// The learner's level: words at or below it count as already known and are skipped.
public enum VocabLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case cet4, cet6, ielts, gre

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .cet4: return "CET-4"
        case .cet6: return "CET-6"
        case .ielts: return "IELTS 7"
        case .gre: return "GRE"
        }
    }

    /// Exam word-list tags (from ECDICT) that this level covers.
    var knownTags: Set<String> {
        switch self {
        case .cet4: return ["zk", "gk", "cet4"]
        case .cet6: return ["zk", "gk", "cet4", "cet6", "ky"]
        case .ielts: return ["zk", "gk", "cet4", "cet6", "ky", "ielts", "toefl"]
        case .gre: return ["zk", "gk", "cet4", "cet6", "ky", "ielts", "toefl", "gre"]
        }
    }

    /// Words more frequent than this rank count as known.
    var rankThreshold: Int {
        switch self {
        case .cet4: return 3000
        case .cet6: return 5000
        case .ielts: return 7000
        case .gre: return 10000
        }
    }

    /// An expression made only of words this level knows counts as known when it is this common:
    /// used in more than this many of Tatoeba's two million sentences ("go on", "make a mistake").
    var expressionFrequencyLimit: Int {
        switch self {
        case .cet4: return 400
        case .cet6: return 150
        case .ielts: return 80
        case .gre: return 40
        }
    }

    /// Easy-word expressions used in fewer sentences than this are mostly odd dictionary entries
    /// that only match by accident ("make big" in "may make big hard choices").
    static let expressionMinimumFrequency = 3

    public func knows(_ entry: WordEntry) -> Bool {
        if entry.rank > 0 && entry.rank <= rankThreshold { return true }
        return !entry.tags.isDisjoint(with: knownTags)
    }
}
