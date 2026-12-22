import AVFoundation
import Foundation
import MediaPlayer
import SwiftData
import EarsideCore

/// Reads the word list aloud: word, spelling, Chinese meaning, example; for a set time or until done.
@MainActor
final class ListeningPlayer: NSObject, ObservableObject {
    static let shared = ListeningPlayer()

    enum StartReason: Equatable {
        case manual, headphones, shortcut

        var label: String {
            switch self {
            case .manual: return "Started by you"
            case .headphones: return "Started when your headphones connected"
            case .shortcut: return "Started by your Shortcuts automation"
            }
        }
    }

    enum Scope: Equatable {
        case all
        case myWords
        case source(UUID)
    }

    struct NowItem: Equatable {
        let term: String
        let phonetic: String
        let zh: String
        let example: String
        /// Chinese translation of a dictionary example; empty for a sentence from the source.
        let exampleZh: String
        let exampleFromText: Bool
        let isExpression: Bool
        let spellWords: [String]
        let sourceTitle: String
    }

    @Published private(set) var isActive = false
    @Published private(set) var isPaused = false
    @Published private(set) var current: NowItem?
    @Published private(set) var upNext: NowItem?
    @Published private(set) var parts: [SpeechPart] = []
    @Published private(set) var partIndex = 0
    /// Letter being spelled right now, within the spelling part.
    @Published private(set) var letterIndex: Int?
    @Published private(set) var position = 0
    @Published private(set) var total = 0
    @Published private(set) var heardThisSession = 0
    /// Seconds left; nil when the session runs until the list is done.
    @Published private(set) var remaining: TimeInterval?
    @Published private(set) var reason: StartReason = .manual
    /// Set when a session picks up partway through the list, e.g. 3 for "picking up at word 3".
    @Published private(set) var pickedUpAt: Int?
    /// Whether the word being read is in My words.
    @Published private(set) var currentStarred = false
    @Published private(set) var scope: Scope = .all
    @Published var notice: String?

    private let synth = AVSpeechSynthesizer()
    private var queue: [PersistentIdentifier] = []
    /// Each item's place in the whole list (newest source first, then reading order), from 1.
    private var listPosition: [PersistentIdentifier: Int] = [:]
    private var index = 0
    private var generation = 0
    /// Each queued utterance: its session generation, the part it reads, and whether it is the
    /// item's last utterance (a repeated sentence is two utterances for one part).
    private var utterances: [ObjectIdentifier: (generation: Int, part: Int, last: Bool)] = [:]
    private var letterOffsets: [Int] = []
    private var budget: TimeInterval?
    private var elapsedBeforePause: TimeInterval = 0
    private var runningSince = Date()
    private var ticker: Timer?
    private var pausedByRouteOrInterruption = false
    private var remoteReady = false

    private var settings: SettingsStore { SettingsStore.shared }
    private var context: ModelContext { AppData.container.mainContext }

    override init() {
        super.init()
        synth.delegate = self
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(audioInterrupted(_:)),
                           name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChanged(_:)),
                           name: AVAudioSession.routeChangeNotification, object: nil)
    }

    // MARK: Starting and stopping

    /// Whether a session would start now if headphones connected; also used by the Shortcuts action.
    func autoStartDecision(now: Date = Date()) -> AutoStartPolicy.Decision {
        let s = settings.settings
        return AutoStartPolicy().decide(now: now, enabled: s.autoStart, schedule: s.schedule, isPlaying: isActive,
                                        lastSessionEnd: s.lastSessionEnd, stoppedForTodayOn: s.stoppedForTodayOn,
                                        hasItems: hasItems())
    }

    @discardableResult
    func autoStart(reason: StartReason) -> AutoStartPolicy.Decision {
        let decision = autoStartDecision()
        if decision == .start { start(scope: autoPlayScope(), reason: reason) }
        return decision
    }

    /// The list chosen in Settings; all words while My words is still empty.
    func autoPlayScope() -> Scope {
        guard settings.settings.playList == .myWords else { return .all }
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate { $0.isStarred && !$0.isKnown })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0 ? .myWords : .all
    }

    @discardableResult
    func start(scope: Scope = .all, reason: StartReason = .manual) -> Bool {
        if isActive { finish(stopSpeech: true) }
        self.scope = scope
        queue = buildQueue()
        guard !queue.isEmpty else {
            switch settings.settings.readKinds {
            case .both: notice = "Nothing to play yet. Add a PDF, some text or a video first."
            case .words: notice = "No words to play here. Settings › Read is set to Words only."
            case .expressions: notice = "No expressions to play here. Settings › Read is set to Expressions only."
            }
            return false
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch {
            notice = "Couldn't start audio: \(error.localizedDescription)"
            return false
        }
        self.reason = reason
        budget = settings.settings.sessionLength.seconds
        elapsedBeforePause = 0
        runningSince = Date()
        index = 0
        heardThisSession = 0
        // Words heard last time sort to the back, so the queue starts where the last session stopped.
        let first = listPosition[queue[0]] ?? 1
        pickedUpAt = first > 1 ? first : nil
        isActive = true
        isPaused = false
        pausedByRouteOrInterruption = false
        setUpRemoteCommands()
        startTicker()
        speakCurrent()
        return true
    }

    func pause() {
        guard isActive, !isPaused else { return }
        synth.pauseSpeaking(at: .word)
        elapsedBeforePause += Date().timeIntervalSince(runningSince)
        isPaused = true
        updateNowPlaying()
    }

    func resume() {
        guard isActive, isPaused else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        runningSince = Date()
        isPaused = false
        pausedByRouteOrInterruption = false
        if synth.isPaused { synth.continueSpeaking() } else { speakCurrent() }
        updateNowPlaying()
    }

    func togglePause() { isPaused ? resume() : pause() }

    func next() {
        guard isActive else { return }
        index += 1
        restartSpeech()
    }

    func previous() {
        guard isActive else { return }
        index = max(0, index - 1)
        restartSpeech()
    }

    /// Takes the current item out of every future session.
    func markCurrentKnown() {
        guard isActive, index < queue.count, let item = context.model(for: queue[index]) as? VocabItem else { return }
        item.isKnown = true
        try? context.save()
        queue.remove(at: index)
        total = queue.count
        if queue.isEmpty { finish(stopSpeech: true) } else { restartSpeech() }
    }

    func stop() { finish(stopSpeech: true) }

    /// Adds the word being read to My words, or takes it out, without interrupting playback.
    func toggleStarCurrent() {
        guard isActive, let item = item(at: index) else { return }
        item.setStarred(!item.isStarred, in: context)
        currentStarred = item.isStarred
    }

    /// Stops and keeps auto-start off until tomorrow.
    func stopForToday() {
        settings.settings.stoppedForTodayOn = Date()
        finish(stopSpeech: true)
    }

    // MARK: Queue

    private func hasItems() -> Bool {
        let predicate: Predicate<VocabItem>
        switch settings.settings.readKinds {
        case .both: predicate = #Predicate { !$0.isKnown }
        case .words: predicate = #Predicate { !$0.isKnown && !$0.isExpression }
        case .expressions: predicate = #Predicate { !$0.isKnown && $0.isExpression }
        }
        return ((try? context.fetchCount(FetchDescriptor<VocabItem>(predicate: predicate))) ?? 0) > 0
    }

    private func buildQueue() -> [PersistentIdentifier] {
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate { !$0.isKnown })
        let kinds = settings.settings.readKinds
        var items = ((try? context.fetch(descriptor)) ?? []).filter { kinds.includes(isExpression: $0.isExpression) }
        if case .source(let id) = scope {
            items = items.filter { $0.source?.id == id }
        } else {
            if scope == .myWords { items = items.filter(\.isStarred) }
            // The same word from two sources is read once.
            var best: [String: VocabItem] = [:]
            for item in items where (best[item.term]?.heardCount ?? .max) > item.heardCount {
                best[item.term] = item
            }
            items = Array(best.values)
        }
        let entries = items.map {
            QueueEntry(id: $0.persistentModelID, heardCount: $0.heardCount,
                       sourceDate: $0.source?.createdAt ?? .distantPast, order: $0.order)
        }
        listPosition = QueueEntry.listPositions(entries)
        return QueueEntry.ordered(entries)
    }

    private func item(at i: Int) -> VocabItem? {
        guard i < queue.count else { return nil }
        return context.model(for: queue[i]) as? VocabItem
    }

    private func snapshot(_ item: VocabItem) -> NowItem {
        let example = item.nextExample
        return NowItem(term: item.term, phonetic: item.phoneticLabel, zh: item.zh, example: example.en,
                exampleZh: example.zh, exampleFromText: example.fromText, isExpression: item.isExpression, spellWords: item.spellWords,
                sourceTitle: item.source?.title ?? "")
    }

    // MARK: Speaking

    private func restartSpeech() {
        generation += 1
        synth.stopSpeaking(at: .immediate)
        if isPaused {
            runningSince = Date()
            isPaused = false
        }
        speakCurrent()
    }

    private func speakCurrent() {
        if index >= queue.count {
            guard budget != nil else { return finish(stopSpeech: false) }
            // Timed session with time left: go round again, least-heard first.
            queue = buildQueue()
            index = 0
            if queue.isEmpty { return finish(stopSpeech: false) }
        }
        guard let item = item(at: index), !item.isKnown else {
            queue.remove(at: index)
            return speakCurrent()
        }

        generation += 1
        utterances.removeAll()
        let s = settings.settings
        let newParts = SpeechScript.parts(term: item.term, isExpression: item.isExpression,
                                          spellWords: item.spellWords, zh: item.zh,
                                          example: item.nextExample.en, include: s.parts)
        current = snapshot(item)
        currentStarred = item.isStarred
        upNext = self.item(at: index + 1).map(snapshot)
        parts = newParts
        partIndex = 0
        letterIndex = nil
        position = listPosition[queue[index]] ?? index + 1
        total = queue.count

        // Paced like a teacher reading flashcards: a beat after the word, slower spelling,
        // a pause to think after the meaning, a longer rest before the next word.
        let baseRate = AVSpeechUtteranceDefaultSpeechRate * Float(s.speed)
        var queued: [(AVSpeechUtterance, Int)] = []
        for (i, part) in newParts.enumerated() {
            var utterance = AVSpeechUtterance(string: part.spokenText)
            if case .example(let sentence) = part {
                // Slower than the word, with short pauses between phrases, so linked words stay clear.
                let phrases = SentencePhrasing.phrases(sentence, term: item.term)
                let percent = Int((s.speed * s.sentenceSpeed * 100).rounded())
                if let marked = AVSpeechUtterance(ssmlRepresentation: SentencePhrasing.ssml(phrases, ratePercent: percent)) {
                    utterance = marked
                }
            }
            utterance.voice = Self.voice(for: part.languageCode, settings: s)
            utterance.prefersAssistiveTechnologySettings = false
            switch part {
            case .term:
                utterance.rate = clampRate(baseRate * 0.92)
                utterance.preUtteranceDelay = i == 0 ? 0.3 : 0
                utterance.postUtteranceDelay = 0.8
            case .spelling:
                utterance.rate = clampRate(baseRate * 0.78)
                utterance.postUtteranceDelay = 0.7
            case .meaning:
                utterance.rate = clampRate(baseRate * 0.95)
                utterance.postUtteranceDelay = 0.9
            case .example:
                utterance.rate = clampRate(baseRate * Float(s.sentenceSpeed))   // used if SSML isn't available
                utterance.postUtteranceDelay = s.repeatSentence ? 0.9 : 1.8
            }
            queued.append((utterance, i))
            if case .example = part, s.repeatSentence {
                let again = AVSpeechUtterance(string: part.spokenText)
                again.voice = utterance.voice
                again.prefersAssistiveTechnologySettings = false
                again.rate = clampRate(baseRate * 0.97)
                again.postUtteranceDelay = 1.8
                queued.append((again, i))
            }
        }
        for (n, (utterance, part)) in queued.enumerated() {
            utterances[ObjectIdentifier(utterance)] = (generation, part, n == queued.count - 1)
            synth.speak(utterance)
        }
        if newParts.isEmpty { itemFinished() }
        updateNowPlaying()
    }

    private func clampRate(_ r: Float) -> Float {
        min(max(r, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
    }

    /// The chosen voice, else the best installed one (Premium > Enhanced > default) for the language.
    static func voice(for language: String, settings: ListeningSettings) -> AVSpeechSynthesisVoice? {
        let chosen = language.hasPrefix("zh") ? settings.chineseVoiceID : settings.englishVoiceID
        if let chosen, let voice = AVSpeechSynthesisVoice(identifier: chosen) { return voice }
        return VoiceCatalog.voices(for: language).first ?? AVSpeechSynthesisVoice(language: language)
    }

    private func partStarted(_ id: ObjectIdentifier) {
        guard let entry = utterances[id], entry.generation == generation else { return }
        partIndex = entry.part
        letterIndex = nil
        if case .spelling(_, let letters) = parts[entry.part] {
            var offset = 0
            letterOffsets = letters.map { letter in
                defer { offset += letter.count + 2 } // ", "
                return offset
            }
        }
    }

    private func spokeRange(_ id: ObjectIdentifier, _ range: NSRange) {
        guard let entry = utterances[id], entry.generation == generation,
              case .spelling = parts[entry.part] else { return }
        letterIndex = letterOffsets.lastIndex { $0 <= range.location }
    }

    private func partFinished(_ id: ObjectIdentifier) {
        guard let entry = utterances.removeValue(forKey: id), entry.generation == generation else { return }
        if entry.last { itemFinished() }
    }

    private func itemFinished() {
        if let item = item(at: index) {
            item.heardCount += 1
            item.lastHeard = Date()
            try? context.save()
            heardThisSession += 1
        }
        index += 1
        if let budget, elapsed() >= budget { return finish(stopSpeech: false) }
        speakCurrent()
    }

    private func finish(stopSpeech: Bool) {
        generation += 1
        if stopSpeech { synth.stopSpeaking(at: .immediate) }
        utterances.removeAll()
        ticker?.invalidate()
        ticker = nil
        isActive = false
        isPaused = false
        current = nil
        upNext = nil
        parts = []
        remaining = nil
        settings.settings.lastSessionEnd = Date()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Time

    private func elapsed() -> TimeInterval {
        elapsedBeforePause + (isPaused ? 0 : Date().timeIntervalSince(runningSince))
    }

    private func startTicker() {
        ticker?.invalidate()
        updateRemaining()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateRemaining() }
        }
    }

    private func updateRemaining() {
        guard let budget else { remaining = nil; return }
        remaining = max(0, budget - elapsed())
    }

    // MARK: Lock screen and headphone buttons

    private func setUpRemoteCommands() {
        guard !remoteReady else { return }
        remoteReady = true
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePause() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.previous() }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard isActive, let current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.term,
            MPMediaItemPropertyArtist: SpeechScript.speakableChinese(current.zh),
            MPMediaItemPropertyAlbumTitle: current.sourceTitle,
            MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : 1.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed(),
        ]
        if let budget { info[MPMediaItemPropertyPlaybackDuration] = budget }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPaused ? .paused : .playing
    }

    // MARK: Audio session events

    @objc private func audioInterrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
            .map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
        Task { @MainActor in
            switch type {
            case .began:
                if self.isActive && !self.isPaused {
                    self.pause()
                    self.pausedByRouteOrInterruption = true
                }
            case .ended:
                if options.contains(.shouldResume) && self.pausedByRouteOrInterruption { self.resume() }
            @unknown default:
                break
            }
        }
    }

    @objc private func routeChanged(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        Task { @MainActor in
            switch reason {
            case .oldDeviceUnavailable:
                // Headphones out: never carry on through the speaker.
                if self.isActive && !self.isPaused {
                    self.pause()
                    self.pausedByRouteOrInterruption = true
                }
            case .newDeviceAvailable:
                guard HeadphoneRoute.isConnected() else { return }
                if self.isActive && self.isPaused && self.pausedByRouteOrInterruption {
                    self.resume()
                } else {
                    self.autoStart(reason: .headphones)
                }
            default:
                break
            }
        }
    }
}

extension ListeningPlayer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.partStarted(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.spokeRange(id, characterRange) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.partFinished(id) }
    }
}

enum HeadphoneRoute {
    static let headphonePorts: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP]

    static func isConnected() -> Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { headphonePorts.contains($0.portType) }
    }

    /// Name of the connected headphones, e.g. "AirPods Pro".
    static func connectedName() -> String? {
        AVAudioSession.sharedInstance().currentRoute.outputs.first { headphonePorts.contains($0.portType) }?.portName
    }
}
