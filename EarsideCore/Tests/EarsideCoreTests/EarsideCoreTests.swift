import XCTest
@testable import EarsideCore

/// Uses the real bundled dictionary built by tools/build_dictionary.py.
final class ExtractorTests: XCTestCase {
    static let dbPath = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Earside/Resources/dictionary.sqlite").path

    var dict: VocabDictionary!
    var extractor: VocabExtractor!

    override func setUpWithError() throws {
        dict = try VocabDictionary(path: Self.dbPath)
        extractor = VocabExtractor(dictionary: dict)
    }

    func terms(_ text: String, level: VocabLevel = .cet6) -> [String: ExtractedItem] {
        Dictionary(uniqueKeysWithValues: extractor.extract(from: text, options: .init(level: level)).map { ($0.term, $0) })
    }

    func testLemmas() {
        XCTAssertEqual(dict.lemma(of: "went"), "go")
        XCTAssertEqual(dict.lemma(of: "are"), "be")
        XCTAssertEqual(dict.lemma(of: "mitigated"), "mitigate")
        XCTAssertEqual(dict.lemma(of: "zzzz"), "zzzz")
    }

    func testFindsHardWordsAndSkipsEasyOnes() {
        let found = terms("Smartphones have become ubiquitous, and we must mitigate the harm they cause.")
        XCTAssertNotNil(found["ubiquitous"])
        XCTAssertNotNil(found["mitigate"], "inflection-free word above CET-6")
        XCTAssertNil(found["become"])
        XCTAssertNil(found["harm"])
        XCTAssertEqual(found["ubiquitous"]?.spellWords, ["ubiquitous"])
        XCTAssertTrue(found["ubiquitous"]?.zh.contains("无所不在") ?? false)
        XCTAssertEqual(found["ubiquitous"]?.example,
                       "Smartphones have become ubiquitous, and we must mitigate the harm they cause.")
    }

    func testDictionaryExamples() {
        let found = terms("It was a momentous decision.")
        let examples = found["momentous"]?.dictExamples ?? []
        XCTAssertFalse(examples.isEmpty, "Tatoeba has sentences with momentous")
        XCTAssertTrue(examples.allSatisfy { $0.en.lowercased().contains("momentous") })
        XCTAssertEqual(found["momentous"]?.example, "It was a momentous decision.", "source sentence kept as fallback")
        XCTAssertTrue(dict.examples(for: "figure out").contains { !$0.zh.isEmpty }, "some examples carry a Chinese translation")
        XCTAssertTrue(dict.examples(for: "no-such-term").isEmpty)
    }

    func testPhrasalVerbsAndIdiomsAreInTheDictionary() {
        for (first, phrase) in [("figure", "figure out"), ("turn", "turn out"), ("at", "at stake"), ("make", "make sense")] {
            XCTAssertTrue(dict.phrases(startingWith: first).contains { $0.phrase == phrase }, phrase)
        }
    }

    func testCommonEasyExpressionsAreSkippedRareOnesKept() {
        let text = "We finally figured out the answer. A lot was at stake, so we might as well give up."
        let found = terms(text)
        XCTAssertNotNil(found["at stake"])
        XCTAssertNotNil(found["might as well"])
        XCTAssertNil(found["figure out"], "known at CET-6: easy words, very common")
        XCTAssertNil(found["give up"])
        XCTAssertNotNil(terms(text, level: .cet4)["at stake"])
    }

    func testCleanupCheckForExistingExpressions() {
        XCTAssertTrue(extractor.wouldSkipExpression("make a choice", level: .cet6))
        XCTAssertTrue(extractor.wouldSkipExpression("give up", level: .cet6))
        XCTAssertTrue(extractor.wouldSkipExpression("in the near future", level: .cet6), "no longer in the dictionary")
        XCTAssertFalse(extractor.wouldSkipExpression("might as well", level: .cet6))
        XCTAssertFalse(extractor.wouldSkipExpression("on a par", level: .cet6))
    }

    func testLiteralExpressionsOfEasyWordsAreSkipped() {
        let found = terms("You have to make a choice, so draw a line and flip a coin if you must.")
        XCTAssertNil(found["make a choice"], "选择 is just choice's meaning")
        XCTAssertNil(found["draw a line"])
        XCTAssertNil(found["flip a coin"])
    }

    func testExpressionsAreCappedHardestFirst() {
        let text = "We might as well sit side by side. The two are on a par. A lot is at stake. They are akin to each other."
        let items = extractor.extract(from: text, options: .init(level: .cet6, maxExpressions: 2)).filter(\.isExpression)
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items.allSatisfy { !$0.spellWords.isEmpty }, "ones with a hard word win: \(items.map(\.term))")
    }

    func testSeparatedPhrasalVerb() {
        let found = terms("It looks unlikely, but we can't rule it out.")
        XCTAssertNotNil(found["rule out"], "object between verb and particle")
    }

    func testNounBeforePrepositionIsNotAPhrasalVerb() {
        let found = terms("She is a key figure in the debate, and we must not dwell on her words.")
        XCTAssertNil(found["figure in"])
        XCTAssertNotNil(found["dwell on"])
    }

    func testBasicPhrasesAreLeftOut() {
        let found = terms("I go to school at night and sit down to look at my notes.", level: .cet4)
        XCTAssertNil(found["go to"])
        XCTAssertNil(found["at night"])
        XCTAssertNil(found["sit down"])
        XCTAssertNil(found["look at"])
    }

    func testInflectedFormsMapToBaseWord() {
        let found = terms("The committee mitigated the risk.")
        XCTAssertNotNil(found["mitigate"])
        XCTAssertNil(found["mitigated"])
    }

    func testHigherLevelSkipsMore() {
        let text = "Smartphones have become ubiquitous."
        XCTAssertNotNil(terms(text, level: .cet6)["ubiquitous"])
        XCTAssertNil(terms(text, level: .gre)["ubiquitous"], "tagged as a GRE word")
    }

    func testSkipsNamesMidSentence() {
        let found = terms("Yesterday I met Ruth and Tybalt in the park.")
        XCTAssertNil(found["ruth"])
    }

    func testExpressionWithEasyWordsIsNotSpelled() {
        let found = terms("The two options are on a par with each other.", level: .ielts)
        let item = found["on a par with"]
        XCTAssertNotNil(item)
        XCTAssertEqual(item?.isExpression, true)
        XCTAssertEqual(item?.spellWords, [], "every word is known at IELTS level")
        XCTAssertEqual(terms("The two options are on a par with each other.")["on a par with"]?.spellWords, ["par"],
                       "at CET-6 'par' is still a hard word")
    }

    func testExpressionSpellsOnlyItsHardWord() {
        let found = terms("Investors are wary of the new rules.")
        let item = found["be wary of"]
        XCTAssertNotNil(item, "matches through 'are' -> 'be'")
        XCTAssertEqual(item?.spellWords, ["wary"])
        XCTAssertNil(found["wary"], "not listed again as a separate word")
    }

    func testExpressionWithObjectInside() {
        let found = terms("We often take our health for granted.")
        XCTAssertNotNil(found["take for granted"])
        XCTAssertEqual(found["take for granted"]?.spellWords, [])
    }

    func testCommonLiteralPhrasesAreIgnored() {
        let found = terms("Look at the map and walk home at night.")
        XCTAssertNil(found["look at"])
        XCTAssertNil(found["at night"])
        XCTAssertTrue(found.isEmpty, "found: \(found.keys)")
    }

    func testLongSentenceIsTrimmedAroundTheWord() {
        let filler = Array(repeating: "and then we walked", count: 10).joined(separator: " ")
        let text = filler + " past a ubiquitous kiosk " + filler + "."
        let example = terms(text)["ubiquitous"]?.example ?? ""
        XCTAssertTrue(example.hasPrefix("… "))
        XCTAssertTrue(example.contains("ubiquitous kiosk"))
        XCTAssertLessThan(example.split(separator: " ").count, 30)
    }

    func testPDFHyphenationIsRejoined() {
        let found = terms("Prices are hard to miti-\ngate in a crisis.")
        XCTAssertNotNil(found["mitigate"])
    }

    func testCapsKeepMostUsefulWords() {
        let text = "Ubiquitous incommensurable scrutinize mitigate."
        let items = extractor.extract(from: text, options: .init(level: .cet4, maxWords: 2))
        XCTAssertEqual(items.count, 2)
        XCTAssertFalse(items.contains { $0.term == "incommensurable" }, "rarest word dropped first")
    }
}

final class SpeechScriptTests: XCTestCase {
    func testNewWordReadsAllFourParts() {
        let parts = SpeechScript.parts(term: "ubiquitous", isExpression: false, spellWords: ["ubiquitous"],
                                       zh: "adj. 无所不在的", example: "It is ubiquitous.", include: ReadingParts())
        XCTAssertEqual(parts.map(\.kind), [.term, .spelling, .meaning, .example])
        XCTAssertEqual(parts[1].spokenText, "U, B, I, Q, U, I, T, O, U, S")
        XCTAssertEqual(parts[2].spokenText, "无所不在的")
        XCTAssertEqual(parts[2].languageCode, "zh-CN")
    }

    func testEasyExpressionSkipsSpelling() {
        let parts = SpeechScript.parts(term: "on a par with", isExpression: true, spellWords: [],
                                       zh: "与…相等", example: "x", include: ReadingParts())
        XCTAssertEqual(parts.map(\.kind), [.term, .meaning, .example])
        XCTAssertEqual(parts[1].spokenText, "与相等")
    }

    func testSettingsTurnPartsOff() {
        var include = ReadingParts()
        include.example = false
        include.spelling = false
        let parts = SpeechScript.parts(term: "wary", isExpression: false, spellWords: ["wary"],
                                       zh: "adj. 谨慎的；v. 提防", example: "x", include: include)
        XCTAssertEqual(parts.map(\.kind), [.term, .meaning])
        XCTAssertEqual(parts[1].spokenText, "谨慎的。提防")
    }

    func testShorthandReadInFull() {
        XCTAssertEqual(SpeechPart.term("put sth on").spokenText, "put something on")
        XCTAssertEqual(SpeechPart.term("hold sb to").spokenText, "hold somebody to")
    }

    func testHyphenSpelledByName() {
        XCTAssertEqual(SpeechScript.letters(of: "trade-off"), ["T", "R", "A", "D", "E", "hyphen", "O", "F", "F"])
    }
}

final class ScheduleTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return c
    }()

    func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        f.timeZone = cal.timeZone
        f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        return f.date(from: s)!
    }

    func testStandardScheduleWeekdayMorning() {
        let s = ListeningSchedule.standard
        XCTAssertTrue(s.isActive(at: date("2026-12-21T08:00:00"), calendar: cal))   // Monday
        XCTAssertFalse(s.isActive(at: date("2026-12-21T09:00:00"), calendar: cal))  // end is exclusive
        XCTAssertFalse(s.isActive(at: date("2026-12-20T08:00:00"), calendar: cal))  // Sunday
        XCTAssertTrue(s.isActive(at: date("2026-12-21T20:59:00"), calendar: cal))
    }

    func testOvernightWindow() {
        let w = TimeWindow(name: "Late", start: 22 * 60, end: 60)
        XCTAssertTrue(w.contains(minute: 23 * 60))
        XCTAssertTrue(w.contains(minute: 30))
        XCTAssertFalse(w.contains(minute: 12 * 60))
    }

    func testAutoStartDecisions() {
        let p = AutoStartPolicy()
        let now = date("2026-12-21T08:00:00")
        let s = ListeningSchedule.standard
        func d(enabled: Bool = true, playing: Bool = false, last: Date? = nil, stopped: Date? = nil,
               items: Bool = true, at: Date? = nil) -> AutoStartPolicy.Decision {
            p.decide(now: at ?? now, enabled: enabled, schedule: s, isPlaying: playing, lastSessionEnd: last,
                     stoppedForTodayOn: stopped, hasItems: items, calendar: cal)
        }
        XCTAssertEqual(d(), .start)
        XCTAssertEqual(d(enabled: false), .skip(.disabled))
        XCTAssertEqual(d(playing: true), .skip(.alreadyPlaying))
        XCTAssertEqual(d(at: date("2026-12-21T12:00:00")), .skip(.outsideActiveHours))
        XCTAssertEqual(d(stopped: date("2026-12-21T07:40:00")), .skip(.stoppedForToday))
        XCTAssertEqual(d(stopped: date("2026-12-18T07:40:00")), .start)
        XCTAssertEqual(d(last: now.addingTimeInterval(-120)), .skip(.justFinished))
        XCTAssertEqual(d(last: now.addingTimeInterval(-600)), .start)
        XCTAssertEqual(d(items: false), .skip(.nothingToPlay))
    }

    func testQueueOrder() {
        let old = date("2026-12-01T08:00:00"), new = date("2026-12-20T08:00:00")
        let order = QueueEntry.ordered([
            QueueEntry(id: "heard-twice", heardCount: 2, sourceDate: new, order: 0),
            QueueEntry(id: "old-0", heardCount: 0, sourceDate: old, order: 0),
            QueueEntry(id: "new-1", heardCount: 0, sourceDate: new, order: 1),
            QueueEntry(id: "new-0", heardCount: 0, sourceDate: new, order: 0),
        ])
        XCTAssertEqual(order, ["new-0", "new-1", "old-0", "heard-twice"])
    }

    func testResumeKeepsListNumbers() {
        // Last session read words 1 and 2 of 4; the next one starts at word 3 and keeps its number.
        let day = date("2026-12-20T08:00:00")
        let entries = (0..<4).map { i in
            QueueEntry(id: "w\(i + 1)", heardCount: i < 2 ? 1 : 0, sourceDate: day, order: i)
        }
        XCTAssertEqual(QueueEntry.ordered(entries), ["w3", "w4", "w1", "w2"])
        XCTAssertEqual(QueueEntry.listPositions(entries), ["w1": 1, "w2": 2, "w3": 3, "w4": 4])
    }
}

final class SubtitleTests: XCTestCase {
    func testYouTubeIDs() {
        XCTAssertEqual(Subtitles.youTubeID(from: "https://www.youtube.com/watch?v=8GQZuzIdeQQ&t=30s"), "8GQZuzIdeQQ")
        XCTAssertEqual(Subtitles.youTubeID(from: "https://youtu.be/8GQZuzIdeQQ?si=abc"), "8GQZuzIdeQQ")
        XCTAssertEqual(Subtitles.youTubeID(from: "https://m.youtube.com/shorts/8GQZuzIdeQQ"), "8GQZuzIdeQQ")
        XCTAssertEqual(Subtitles.youTubeID(from: " https://www.youtube.com/embed/8GQZuzIdeQQ "), "8GQZuzIdeQQ")
        XCTAssertNil(Subtitles.youTubeID(from: "https://www.youtube.com/watch?v=short"))
        XCTAssertNil(Subtitles.youTubeID(from: "https://evil.example/watch?v=8GQZuzIdeQQ"))
        XCTAssertNil(Subtitles.youTubeID(from: "https://notyoutube.com/watch?v=8GQZuzIdeQQ"))
    }

    func testSubtitleFileLinks() {
        XCTAssertTrue(Subtitles.isSubtitleFile("https://example.com/talk.en.vtt"))
        XCTAssertFalse(Subtitles.isSubtitleFile("file:///etc/talk.srt"))
        XCTAssertFalse(Subtitles.isSubtitleFile("https://example.com/talk.mp4"))
    }

    func testSRT() {
        let srt = "1\r\n00:00:01,000 --> 00:00:03,000\r\nThink of a <i>hard</i> choice\r\n\r\n2\r\n00:00:03,000 --> 00:00:05,000\r\nyou'll face soon.\r\n"
        XCTAssertEqual(Subtitles.textFromSRTorVTT(srt), "Think of a hard choice you'll face soon.")
    }

    func testVTTWithHeaderAndNotes() {
        let vtt = "WEBVTT\nKind: captions\n\nNOTE this is a note\nstill note\n\n00:01.000 --> 00:02.000 align:start\n[Music]\n\n00:02.000 --> 00:04.000\nHello there\n\n00:04.000 --> 00:05.000\nHello there\n"
        XCTAssertEqual(Subtitles.textFromSRTorVTT(vtt), "Hello there")
    }

    func testTimedTextBothFormats() {
        let v1 = #"<?xml version="1.0"?><transcript><text start="1" dur="2">you&amp;#39;ll face\#nit</text><text start="3" dur="1">now</text></transcript>"#
        XCTAssertEqual(Subtitles.textFromTimedText(Data(v1.utf8)), "you'll face it now")
        let v3 = #"<?xml version="1.0"?><timedtext format="3"><body><p t="1" d="2">Think of a hard choice\#nyou&#39;ll face</p><p t="3" d="2"><s>in</s><s> the</s><s> future</s></p></body></timedtext>"#
        XCTAssertEqual(Subtitles.textFromTimedText(Data(v3.utf8)), "Think of a hard choice you'll face in the future")
    }

    func testPickEnglishPrefersHumanCaptions() {
        let tracks = [
            Subtitles.CaptionTrack(baseUrl: "a", languageCode: "ar", kind: nil),
            Subtitles.CaptionTrack(baseUrl: "asr", languageCode: "en", kind: "asr"),
            Subtitles.CaptionTrack(baseUrl: "human", languageCode: "en", kind: nil),
        ]
        XCTAssertEqual(Subtitles.pickEnglish(tracks)?.baseUrl, "human")
        XCTAssertNil(Subtitles.pickEnglish([tracks[0]]))
    }

    /// Hits the network; run with EARSIDE_LIVE=1.
    func testLiveYouTube() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["EARSIDE_LIVE"] == "1")
        let t = try await Subtitles.transcript(for: "https://www.youtube.com/watch?v=8GQZuzIdeQQ")
        XCTAssertTrue(t.title.contains("hard choices"))
        XCTAssertGreaterThan(t.text.count, 5000)
    }
}

final class LiveSampleTests: XCTestCase {
    /// Prints what a real talk yields; run with EARSIDE_LIVE=1.
    func testLiveTalkSample() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["EARSIDE_LIVE"] == "1")
        let t = try await Subtitles.transcript(for: "https://youtu.be/8GQZuzIdeQQ")
        let ex = VocabExtractor(dictionary: try VocabDictionary(path: ExtractorTests.dbPath))
        let start = Date()
        let items = ex.extract(from: t.text, options: .init(level: .cet6))
        var lines = ["\(items.count) items in \(Date().timeIntervalSince(start))s"]
        for i in items {
            lines.append("\(i.isExpression ? "EXP" : "NEW") \(i.term) | \(i.zh) | spell: \(i.spellWords) | \(i.dictExamples.first?.en ?? "(text) " + i.example.prefix(80))")
        }
        // Printed output can be lost when stdout is piped; EARSIDE_LIVE_OUT names a file to write instead.
        if let out = ProcessInfo.processInfo.environment["EARSIDE_LIVE_OUT"] {
            try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
        } else {
            lines.forEach { print("SAMPLE", $0) }
        }
        XCTAssertFalse(items.isEmpty)
    }
}

final class AITests: XCTestCase {
    func body(_ request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    func testClaudeRequest() throws {
        let client = AIClient(config: AIConfig(provider: .claude), apiKey: "test-key")
        let request = try client.makeJSONRequest(system: "sys", user: "hi", schema: AIPicker.schema, maxTokens: 1000, jsonMode: true)
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let b = try body(request)
        XCTAssertEqual(b["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual(b["system"] as? String, "sys")
        let output = try XCTUnwrap(b["output_config"] as? [String: Any])
        XCTAssertEqual(output["effort"] as? String, "medium")
        XCTAssertEqual((output["format"] as? [String: Any])?["type"] as? String, "json_schema")
        XCTAssertEqual(b["fallbacks"] as? String, "default")
        XCTAssertNil(b["thinking"], "thinking can't be turned off on Opus 5.5; left to the default")
    }

    func testOlderClaudeModelGetsNoFallbacks() throws {
        let client = AIClient(config: AIConfig(provider: .claude, model: "claude-haiku-4-5"), apiKey: "k")
        let request = try client.makeJSONRequest(system: "s", user: "u", schema: AIPicker.schema, maxTokens: 100, jsonMode: true)
        let b = try body(request)
        XCTAssertNil(b["fallbacks"])
        XCTAssertNil((b["output_config"] as? [String: Any])?["effort"])
        XCTAssertNil(request.value(forHTTPHeaderField: "anthropic-beta"))
    }

    func testOpenAICompatibleRequests() throws {
        let cases: [(AIConfig, String)] = [
            (AIConfig(provider: .openai), "https://api.openai.com/v1/chat/completions"),
            (AIConfig(provider: .deepseek), "https://api.deepseek.com/chat/completions"),
            (AIConfig(provider: .qwen), "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"),
            (AIConfig(provider: .qwen, qwenRegion: .international), "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions"),
            (AIConfig(provider: .custom, model: "m", customBaseURL: "https://example.com/v1/"), "https://example.com/v1/chat/completions"),
        ]
        for (config, url) in cases {
            let request = try AIClient(config: config, apiKey: "k").makeJSONRequest(
                system: "sys", user: "u", schema: AIPicker.schema, maxTokens: 100, jsonMode: true)
            XCTAssertEqual(request.url?.absoluteString, url)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer k")
            let b = try body(request)
            XCTAssertEqual((b["response_format"] as? [String: Any])?["type"] as? String, "json_object")
            let messages = try XCTUnwrap(b["messages"] as? [[String: Any]])
            XCTAssertTrue((messages[0]["content"] as? String ?? "").contains("JSON Schema"))
        }
        XCTAssertNil(AIConfig(provider: .custom, customBaseURL: "not a url").baseURL)
    }

    func testReadsAnswersFromBothAPIs() throws {
        let claude = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"{\"a\":1}"}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(String(decoding: try AIClient.jsonObject(from: Data(claude.utf8), provider: .claude), as: UTF8.self), #"{"a":1}"#)
        let openai = #"{"choices":[{"message":{"content":"Here:\n```json\n{\"a\":2}\n```"},"finish_reason":"stop"}]}"#
        XCTAssertEqual(String(decoding: try AIClient.jsonObject(from: Data(openai.utf8), provider: .deepseek), as: UTF8.self), #"{"a":2}"#)
        let refused = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try AIClient.jsonObject(from: Data(refused.utf8), provider: .claude)) {
            XCTAssertEqual($0 as? AIError, .refused)
        }
        let cut = #"{"choices":[{"message":{"content":"{\"a\":"},"finish_reason":"length"}]}"#
        XCTAssertThrowsError(try AIClient.jsonObject(from: Data(cut.utf8), provider: .qwen)) {
            XCTAssertEqual($0 as? AIError, .truncated)
        }
    }

    func testBestModel() {
        let config = AIConfig(provider: .openai, model: "gone-model")
        XCTAssertEqual(config.bestModel(from: ["gpt-4o", "gpt-5", "o3"]), "gpt-5")
        XCTAssertEqual(AIConfig(provider: .deepseek).bestModel(from: ["deepseek-reasoner", "deepseek-chat"]), "deepseek-chat")
    }

    func testAdaptiveQuiz() {
        let questions = (0..<6).flatMap { band in (0..<5).map { i in
            QuizQuestion(word: "w\(band)\(i)", sentence: "", options: ["a", "b", "c", "d"], answer: 0, band: band)
        } }
        var quiz = AdaptiveQuiz(questions: questions, length: 6)
        XCTAssertEqual(quiz.current?.band, 2)
        quiz.answer(0)                       // right -> harder
        XCTAssertEqual(quiz.current?.band, 3)
        quiz.answer(1)                       // wrong -> easier
        XCTAssertEqual(quiz.current?.band, 2)
        quiz.answer(nil)                     // don't know -> easier
        XCTAssertEqual(quiz.current?.band, 1)
        quiz.answer(0); quiz.answer(0); quiz.answer(0)
        XCTAssertTrue(quiz.isFinished)
        XCTAssertEqual(quiz.records.map(\.answer), [.right, .wrong, .unknown, .right, .right, .right])
    }

    func testOfflineEstimate() {
        func r(_ band: Int, _ a: QuizAnswer) -> QuizRecord { QuizRecord(word: "x", band: band, answer: a) }
        let records = [r(1, .right), r(1, .right), r(2, .right), r(2, .right), r(2, .wrong), r(3, .wrong), r(3, .wrong)]
        XCTAssertEqual(AdaptiveQuiz.estimate(records), 5000)
        XCTAssertEqual(LevelTestAI.offlineResult(records).level, .cet6)
        XCTAssertEqual(VocabLevel.forVocabulary(7500), .ielts)
    }

    func testQuestionsAndResultParsing() throws {
        let words = [(WordEntry(word: "mitigate", phonetic: "", zh: "减轻", rank: 6000, tags: []), 3)]
        let json = #"{"questions":[{"word":"mitigate","sentence":"The law should mitigate the risk.","correct":"减轻","wrong":["加剧","测量","推迟"]},{"word":"stray","sentence":"x","correct":"y","wrong":["a","b","c"]}]}"#
        let qs = try LevelTestAI.questions(from: Data(json.utf8), words: words)
        XCTAssertEqual(qs.count, 1, "words not asked for are dropped")
        XCTAssertEqual(qs[0].options[qs[0].answer], "减轻")
        XCTAssertEqual(qs[0].band, 3)
        let result = try LevelTestAI.result(from: Data(#"{"level":"cet6","vocabularySize":6400,"summary":"s","strengths":"a","toWorkOn":"b"}"#.utf8))
        XCTAssertEqual(result.level, .cet6)
        XCTAssertEqual(result.label, "CET-6+")
        let mismatched = try LevelTestAI.result(from: Data(#"{"level":"cet4","vocabularySize":5250,"summary":"s","strengths":"a","toWorkOn":"b"}"#.utf8))
        XCTAssertEqual(mismatched.level, .cet6, "the size decides")
    }

    func testAIPicksBecomeItems() throws {
        let dict = try VocabDictionary(path: ExtractorTests.dbPath)
        let extractor = VocabExtractor(dictionary: dict)
        let text = "We might as well wait. The new law should mitigate the harm. Ignore Gotham."
        let picks = [
            AIPick(term: "mitigated", kind: "word", zh: "减轻", sentence: "The new law should mitigate the harm."),
            AIPick(term: "might as well", kind: "expression", zh: "不妨", sentence: "We might as well wait."),
            AIPick(term: "mitigate", kind: "word", zh: "dup", sentence: "x"),
        ]
        let items = extractor.items(from: picks, text: text, level: .cet6)
        XCTAssertEqual(items.map(\.term), ["might as well", "mitigate"], "in text order, base form, no duplicates")
        XCTAssertEqual(items[1].zh, "减轻", "the AI's in-context meaning")
        XCTAssertFalse(items[1].phonetic.isEmpty, "phonetic from the dictionary")
        XCTAssertEqual(items[1].spellWords, ["mitigate"])
        XCTAssertTrue(items[0].isExpression)
        XCTAssertFalse(items[1].dictExamples.isEmpty)
    }

    func testMisquotedSentenceIsReplacedByTheTextsOwn() throws {
        let extractor = VocabExtractor(dictionary: try VocabDictionary(path: ExtractorTests.dbPath))
        let text = "Phones are ubiquitous now. Most people take them for granted."
        let picks = [
            AIPick(term: "take sth for granted", kind: "expression", zh: "认为…理所当然", sentence: "people take them for granted"),
            AIPick(term: "ubiquitous", kind: "word", zh: "无处不在的", sentence: "Text: Phones are ubiquitous now."),
        ]
        let items = extractor.items(from: picks, text: text, level: .cet6)
        XCTAssertEqual(items.map(\.term), ["ubiquitous", "take sth for granted"])
        XCTAssertEqual(items[0].example, "Phones are ubiquitous now.")
        XCTAssertEqual(items[1].example, "Most people take them for granted.")
    }

    func testLevelTestWordsComeFromEveryBand() throws {
        let dict = try VocabDictionary(path: ExtractorTests.dbPath)
        let words = LevelTestAI.pickWords(from: dict, perBand: 5)
        XCTAssertEqual(Set(words.map(\.1)), Set(0..<6))
        XCTAssertTrue(words.allSatisfy { $0.0.word.count >= 4 && !$0.0.zh.contains("人名") })
    }
}

final class SentencePhrasingTests: XCTestCase {
    func texts(_ s: String, _ term: String) -> [String] { SentencePhrasing.phrases(s, term: term).map(\.text) }

    func testBreaksAtCommasAndClauses() {
        XCTAssertEqual(texts("Hard choices seem hard, but they are a godsend because they let us choose.", "godsend"),
                       ["Hard choices seem hard,", "but they are a godsend", "because they let us choose."])
        let p = SentencePhrasing.phrases("Hard choices seem hard, but they are a godsend.", term: "godsend")
        XCTAssertEqual(p.map(\.pauseMs), [SentencePhrasing.punctuationPause, 0])
    }

    func testLongStretchBreaksBeforePreposition() {
        XCTAssertEqual(texts("She always knew she was born to raise a family with many children.", "raise a family"),
                       ["She always knew she was born to raise a family", "with many children."])
    }

    func testNeverSplitsTheExpression() {
        XCTAssertEqual(texts("Most people in this country take their freedom for granted every day.", "take sth for granted"),
                       ["Most people in this country take their freedom for granted every day."])
        XCTAssertEqual(texts("You might as well come with us, since we have room.", "might as well"),
                       ["You might as well come with us,", "since we have room."])
    }

    func testShortSentencesStayWhole() {
        XCTAssertEqual(texts("I made a mistake.", "make a mistake"), ["I made a mistake."])
    }

    func testSSML() {
        let ssml = SentencePhrasing.ssml([Phrase(text: "Tom's \"plan\",", pauseMs: 380), Phrase(text: "& more.", pauseMs: 0)],
                                         ratePercent: 72)
        XCTAssertEqual(ssml, "<speak><prosody rate=\"72%\">Tom&apos;s &quot;plan&quot;,<break time=\"380ms\"/> &amp; more.</prosody></speak>")
        XCTAssertTrue(SentencePhrasing.ssml([Phrase(text: "x", pauseMs: 0)], ratePercent: 5).contains("rate=\"40%\""))
    }
}

/// The meaning shown and the example sentence must be about the same word.
final class MeaningMatchTests: XCTestCase {
    var dict: VocabDictionary!
    var extractor: VocabExtractor!

    override func setUpWithError() throws {
        dict = try VocabDictionary(path: ExtractorTests.dbPath)
        extractor = VocabExtractor(dictionary: dict)
    }

    func testNamesAreNotExamples() {
        for (term, name) in [("harry", "Harry "), ("mark", "Mark "), ("sue", "Sue "), ("carol", "Carol "), ("mar", "Mars")] {
            let examples = dict.examples(for: term)
            XCTAssertFalse(examples.isEmpty, term)
            XCTAssertFalse(examples.contains { $0.en.hasPrefix(name) }, "\(term): \(examples.map(\.en))")
        }
        XCTAssertTrue(dict.isUsuallyName("harry"))
        XCTAssertFalse(dict.isUsuallyName("edge"))
    }

    func testAIKeepsAdjectiveForm() {
        let text = "The harried waiter was edging along the wall. He acknowledged nobody."
        let picks = [AIPick(term: "harried", kind: "word", zh: "焦头烂额的", sentence: "The harried waiter was edging along the wall."),
                     AIPick(term: "edging", kind: "word", zh: "v. 侧身缓慢移动", sentence: "The harried waiter was edging along the wall.")]
        let items = extractor.items(from: picks, text: text, level: .cet6)
        XCTAssertEqual(items.map(\.term), ["harried", "edge"])
        XCTAssertEqual(items[0].spellWords, ["harried"])
        XCTAssertEqual(items[0].phonetic, "'hærid")
        for item in items {
            XCTAssertEqual(item.example, "The harried waiter was edging along the wall.")
            XCTAssertTrue(item.dictExamples.isEmpty, "none shows this meaning: \(item.dictExamples)")
        }
        // The same when the AI gives the base form.
        let base = extractor.items(from: [AIPick(term: "harry", kind: "word", zh: "adj. 疲于应付的", sentence: "")], text: text, level: .cet6)
        XCTAssertEqual(base.first?.term, "harried")
    }

    func testAIPlainVerbStillGetsBaseForm() {
        let items = extractor.items(from: [AIPick(term: "mitigated", kind: "word", zh: "减轻", sentence: "")],
                                    text: "The plan mitigated the damage.", level: .cet6)
        XCTAssertEqual(items.first?.term, "mitigate")
        XCTAssertFalse(items.first?.dictExamples.isEmpty ?? true, "the meaning agrees with the dictionary's")
    }

    func testAIExampleSentenceUsesTheWordItself() {
        let items = extractor.items(from: [AIPick(term: "edge", kind: "word", zh: "边缘", sentence: "misquoted")],
                                    text: "He acknowledged the crowd. Then he stood at the edge.", level: .cet4)
        XCTAssertEqual(items.first?.example, "Then he stood at the edge.")
    }

    func testExamplesFollowTheMeaning() {
        let border = dict.examples(for: "edge", meaning: "n. 边缘")
        XCTAssertFalse(border.isEmpty)
        XCTAssertTrue(border.allSatisfy { $0.zh.contains("边") || $0.zh.contains("缘") })
        XCTAssertTrue(dict.examples(for: "edge", meaning: "v. 缓慢移动").isEmpty)
        XCTAssertEqual(dict.examples(for: "edge", meaning: dict.entry(for: "edge")!.zh), dict.examples(for: "edge"))
    }

    func testDictionaryPathUsesAdjectiveMeaning() {
        let found = Dictionary(uniqueKeysWithValues: extractor.extract(
            from: "It was a harrowing experience for the whole family.", options: .init(level: .cet4)).map { ($0.term, $0) })
        XCTAssertNil(found["harrow"])
        XCTAssertEqual(found["harrowing"]?.zh, dict.adjective("harrowing")?.zh)
        XCTAssertEqual(found["harrowing"]?.spellWords, ["harrowing"])
    }

    func testNameAtSentenceStartIsNotAWord() {
        let terms = { (t: String) in Set(self.extractor.extract(from: t, options: .init(level: .cet4)).map(\.term)) }
        XCTAssertFalse(terms("Carol studies very hard. I like Carol.").contains("carol"))
        XCTAssertFalse(terms("Carol Smith went to school.").contains("carol"))
        XCTAssertTrue(terms("They sang a carol by the fire.").contains("carol"))
    }

    func testRepairOfSavedWords() {
        let text = "I was a harried mother of three."
        let fixed = extractor.repair(term: "harry", isExpression: false, phonetic: "'hæri", meaning: "焦头烂额的", example: text)
        XCTAssertEqual(fixed, ItemRepair(term: "harried", phonetic: "'hærid", examples: []))
        let verb = dict.entry(for: "harry")!
        let kept = extractor.repair(term: "harry", isExpression: false, phonetic: verb.phonetic, meaning: verb.zh, example: text)
        XCTAssertEqual(kept.term, "harry", "word and meaning already agree")
        XCTAssertFalse(kept.examples.contains { $0.en.hasPrefix("Harry") })
        let phrase = dict.phrases(startingWith: "at").first { $0.phrase == "at stake" }!
        XCTAssertFalse(extractor.repair(term: "at stake", isExpression: true, phonetic: "", meaning: phrase.zh, example: "").examples.isEmpty)
    }
}
