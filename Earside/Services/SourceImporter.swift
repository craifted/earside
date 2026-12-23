import Foundation
import PDFKit
import SwiftData
import Vision
import EarsideCore

enum AppData {
    /// One container for the app and the Shortcuts action, which runs in the same process.
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Source.self, VocabItem.self)
        } catch {
            fatalError("Could not open the word library: \(error)")
        }
    }()
}

enum ImportError: LocalizedError {
    case emptyText
    case unreadablePDF
    case nothingFound
    case dictionaryMissing

    var errorDescription: String? {
        switch self {
        case .emptyText: return "There's no English text to read here."
        case .unreadablePDF: return "This PDF couldn't be opened. It may be password-protected."
        case .nothingFound: return "No new words or expressions at this level. Try a lower level, or a harder text."
        case .dictionaryMissing: return "The built-in dictionary is missing from the app."
        }
    }
}

/// What the user chose to import, before any text is read.
enum ImportRequest {
    case text(String)
    case pdf(URL)
    case video(String)
}

struct ImportResult {
    let title: String
    let kind: SourceKind
    let origin: String
    let items: [ExtractedItem]
}

/// Reads text from a source and picks out words. Runs off the main thread.
actor SourceImporter {
    static let shared = SourceImporter()
    private var dictionary: VocabDictionary?
    private var extractor: VocabExtractor?

    private func openDictionary() throws -> VocabDictionary {
        if let dictionary { return dictionary }
        guard let path = Bundle.main.path(forResource: "dictionary", ofType: "sqlite") else {
            throw ImportError.dictionaryMissing
        }
        let opened = try VocabDictionary(path: path)
        dictionary = opened
        return opened
    }

    private func makeExtractor() throws -> VocabExtractor {
        if let extractor { return extractor }
        let made = VocabExtractor(dictionary: try openDictionary())
        extractor = made
        return made
    }

    /// Of these (term, level) pairs, the expressions that today's rules would leave out.
    func expressionsToSkip(_ pairs: [(term: String, level: VocabLevel)]) throws -> Set<String> {
        let extractor = try makeExtractor()
        return Set(pairs.filter { extractor.wouldSkipExpression($0.term, level: $0.level) }
                        .map { "\($0.level.rawValue)|\($0.term)" })
    }

    /// Details of a saved word that decide its form and example sentences.
    struct SavedWord: Sendable {
        let term: String, isExpression: Bool, phonetic: String, zh: String, example: String
    }

    /// Today's form, phonetic and example sentences for words saved earlier, in the same order.
    func repairs(for words: [SavedWord]) throws -> [ItemRepair] {
        let extractor = try makeExtractor()
        return words.map {
            extractor.repair(term: $0.term, isExpression: $0.isExpression, phonetic: $0.phonetic,
                             meaning: $0.zh, example: $0.example)
        }
    }

    /// Words for the level test, a few from each frequency band.
    func levelTestWords() throws -> [(WordEntry, Int)] {
        LevelTestAI.pickWords(from: try openDictionary())
    }

    /// Longest text sent to the AI in one request; longer texts go in parts.
    static let aiChunkLength = 40_000
    static let aiMaxChunks = 4

    func run(_ request: ImportRequest, level: VocabLevel, ai: AIClient? = nil,
             vocabularySize: Int? = nil) async throws -> ImportResult {
        let title: String, kind: SourceKind, origin: String, text: String
        switch request {
        case .text(let pasted):
            text = pasted
            title = Self.titleFromText(pasted)
            kind = .text
            origin = ""
        case .pdf(let url):
            text = try PDFTextReader.text(from: url)
            title = url.deletingPathExtension().lastPathComponent
            kind = .pdf
            origin = url.lastPathComponent
        case .video(let link):
            let transcript = try await Subtitles.transcript(for: link)
            text = transcript.text
            title = transcript.title
            kind = .video
            origin = link
        }
        guard text.rangeOfCharacter(from: .letters) != nil else { throw ImportError.emptyText }
        let items: [ExtractedItem]
        if let ai {
            items = try await aiItems(text: text, level: level, vocabularySize: vocabularySize, client: ai)
        } else {
            items = try makeExtractor().extract(from: text, options: ExtractionOptions(level: level))
        }
        guard !items.isEmpty else { throw ImportError.nothingFound }
        return ImportResult(title: title, kind: kind, origin: origin, items: items)
    }

    /// The AI picks the words and expressions; the dictionary adds phonetics, spelling and examples.
    private func aiItems(text: String, level: VocabLevel, vocabularySize: Int?, client: AIClient) async throws -> [ExtractedItem] {
        let chunks = Self.chunks(of: text)
        let options = ExtractionOptions(level: level)
        let perChunkWords = (options.maxWords + chunks.count - 1) / chunks.count
        let perChunkExpressions = (options.maxExpressions + chunks.count - 1) / chunks.count
        var picks: [AIPick] = []
        for chunk in chunks {
            let data = try await client.completeJSON(
                system: AIPicker.system(level: level, vocabularySize: vocabularySize,
                                        maxWords: perChunkWords, maxExpressions: perChunkExpressions),
                user: "Text:\n" + chunk, schema: AIPicker.schema)
            picks += try AIPicker.picks(from: data)
        }
        return try makeExtractor().items(from: picks, text: text, level: level)
    }

    /// The text in parts of at most `aiChunkLength` characters, cut at sentence ends.
    static func chunks(of text: String) -> [String] {
        var parts: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty && parts.count < aiMaxChunks {
            if rest.count <= aiChunkLength { parts.append(String(rest)); break }
            let limit = rest.index(rest.startIndex, offsetBy: aiChunkLength)
            let cut = rest[..<limit].lastIndex(where: { ".!?\n".contains($0) }).map { rest.index(after: $0) } ?? limit
            parts.append(String(rest[..<cut]))
            rest = rest[cut...]
        }
        return parts
    }

    /// "Pasted · first few words…"
    static func titleFromText(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ")
        return words.isEmpty ? "Pasted text" : "Pasted · \(words)…"
    }
}

@MainActor
enum LibraryWriter {
    /// Saves an import as a new source and returns it.
    @discardableResult
    static func save(_ result: ImportResult, level: VocabLevel, in context: ModelContext) throws -> Source {
        let source = Source(title: result.title, kind: result.kind, origin: result.origin, level: level.rawValue)
        context.insert(source)
        for (index, item) in result.items.enumerated() {
            let vocab = VocabItem(term: item.term, isExpression: item.isExpression, phonetic: item.phonetic,
                                  zh: item.zh, example: item.example, spellWords: item.spellWords,
                                  rank: item.rank, order: index)
            vocab.setDictExamples(item.dictExamples)
            vocab.source = source
            context.insert(vocab)
        }
        try context.save()
        return source
    }
}

/// Once: removes easy expressions ("make a choice", "give up") from sources added before the
/// stricter expression rules. Starred expressions stay.
@MainActor
enum ExpressionCleanup {
    private static let doneKey = "expressionCleanup.v1"

    static func run() async {
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        let context = AppData.container.mainContext
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate { $0.isExpression && !$0.isStarred })
        guard let items = try? context.fetch(descriptor) else { return }
        let level = { (item: VocabItem) in VocabLevel(rawValue: item.source?.levelRaw ?? "") ?? .cet6 }
        guard let skip = try? await SourceImporter.shared.expressionsToSkip(items.map { ($0.term, level($0)) }) else { return }
        for item in items where skip.contains("\(level(item).rawValue)|\(item.term)") {
            context.delete(item)
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: doneKey)
    }
}

/// Once per examples version: looks up example sentences again for saved words, so they fit the
/// meaning shown, and corrects words listed in the wrong form ("harry" for "harried").
@MainActor
enum ExampleBackfill {
    static func run() async {
        let context = AppData.container.mainContext
        let current = VocabItem.currentExamplesVersion
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate { $0.examplesVersion < current })
        guard let items = try? context.fetch(descriptor), !items.isEmpty else { return }
        let saved = items.map {
            SourceImporter.SavedWord(term: $0.term, isExpression: $0.isExpression, phonetic: $0.phonetic,
                                     zh: $0.zh, example: $0.example)
        }
        guard let repairs = try? await SourceImporter.shared.repairs(for: saved) else { return }
        for (item, repair) in zip(items, repairs) where !item.isDeleted {
            if repair.term != item.term {
                item.term = repair.term
                item.phonetic = repair.phonetic
                item.spellWordsJoined = repair.term
            }
            item.setDictExamples(repair.examples)
        }
        try? context.save()
    }
}

enum PDFTextReader {
    /// Text of every page; pages without a text layer (scans) go through on-device OCR.
    static func text(from url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url), !document.isLocked else { throw ImportError.unreadablePDF }
        var pages: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let text = page.string ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 40 {
                pages.append(text)
            } else if let scanned = recognize(page) {
                pages.append(scanned)
            }
        }
        return pages.joined(separator: "\n")
    }

    private static func recognize(_ page: PDFPage) -> String? {
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard let image = page.thumbnail(of: size, for: .mediaBox).cgImage else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
