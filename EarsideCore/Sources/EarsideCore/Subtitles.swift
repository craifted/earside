import Foundation

public enum SubtitleError: Error, LocalizedError, Equatable {
    case unsupportedLink
    case noEnglishSubtitles
    case emptySubtitles
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedLink:
            return "This link isn't a YouTube video or a subtitle file (.srt / .vtt)."
        case .noEnglishSubtitles:
            return "This video has no English subtitles. Paste its transcript as text instead."
        case .emptySubtitles:
            return "The subtitles came back empty. Try again later, or paste the transcript as text."
        case .network(let message):
            return "Couldn't reach the video site: \(message)"
        }
    }
}

public struct VideoTranscript: Equatable, Sendable {
    public let title: String
    public let text: String
}

public enum Subtitles {
    // MARK: Links

    /// The 11-character video id of a YouTube link, or nil.
    public static func youTubeID(from link: String) -> String? {
        guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased() else { return nil }
        let isValid: (String) -> Bool = { id in
            id.count == 11 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        }
        var candidate: String?
        if host == "youtu.be" {
            candidate = url.pathComponents.dropFirst().first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            let parts = url.pathComponents
            if parts.count >= 3, ["shorts", "embed", "live", "v"].contains(parts[1]) {
                candidate = parts[2]
            } else {
                candidate = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "v" }?.value
            }
        }
        guard let id = candidate, isValid(id) else { return nil }
        return id
    }

    public static func isSubtitleFile(_ link: String) -> Bool {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return false }
        return ["srt", "vtt"].contains(url.pathExtension.lowercased())
    }

    // MARK: Parsing

    /// Plain text from an .srt or .vtt file: drops cue numbers, timings, headers and tags.
    public static func textFromSRTorVTT(_ raw: String) -> String {
        var lines: [String] = []
        var skipBlock = false
        for line in raw.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { skipBlock = false; continue }
            if skipBlock { continue }
            if t.hasPrefix("WEBVTT") || t.hasPrefix("NOTE") || t.hasPrefix("STYLE") || t.hasPrefix("REGION") {
                skipBlock = true
                continue
            }
            if t.contains("-->") || t.allSatisfy(\.isNumber) { continue }
            lines.append(stripTags(t))
        }
        return joinCaptionLines(lines)
    }

    /// Plain text from YouTube's timed-text XML (both the `<text>` and the `<p>` formats).
    public static func textFromTimedText(_ data: Data) -> String {
        let collector = TimedTextCollector()
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        return joinCaptionLines(collector.lines.map { decodeEntities($0) })
    }

    /// Joins caption lines, dropping the repeats rolling auto-captions produce.
    static func joinCaptionLines(_ lines: [String]) -> String {
        var out: [String] = []
        for line in lines {
            let t = line.replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, t != out.last else { continue }
            if t.hasPrefix("[") && t.hasSuffix("]") { continue } // [Music], [Applause]
            out.append(t)
        }
        return out.joined(separator: " ")
    }

    static func stripTags(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    static func decodeEntities(_ s: String) -> String {
        var t = s
        let named = ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " "]
        // YouTube's <text> format escapes twice ("&amp;#39;"), so decode until stable.
        for _ in 0..<2 {
            for (k, v) in named { t = t.replacingOccurrences(of: k, with: v) }
        }
        return t
    }

    // MARK: YouTube

    public struct CaptionTrack: Decodable, Equatable, Sendable {
        public let baseUrl: String
        public let languageCode: String
        public let kind: String?
    }

    /// Prefers human-made English subtitles over automatic ones.
    public static func pickEnglish(_ tracks: [CaptionTrack]) -> CaptionTrack? {
        let english = tracks.filter { $0.languageCode == "en" || $0.languageCode.hasPrefix("en-") }
        return english.first { $0.kind != "asr" } ?? english.first
    }

    struct PlayerResponse: Decodable {
        struct Captions: Decodable {
            struct Renderer: Decodable { let captionTracks: [CaptionTrack]? }
            let playerCaptionsTracklistRenderer: Renderer?
        }
        struct Details: Decodable { let title: String? }
        let captions: Captions?
        let videoDetails: Details?
    }

    /// YouTube's web page now needs a proof-of-origin token for subtitles, so this asks
    /// the player API the way YouTube's own mobile apps do. Unofficial: YouTube can change it.
    static let clients: [(body: [String: Any], userAgent: String)] = [
        (["clientName": "ANDROID", "clientVersion": "20.10.38", "androidSdkVersion": 30, "hl": "en"],
         "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip"),
        (["clientName": "IOS", "clientVersion": "20.10.4", "deviceModel": "iPhone16,2", "hl": "en"],
         "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"),
    ]

    public static func fetchYouTube(videoID: String, session: URLSession = .shared) async throws -> VideoTranscript {
        var lastError: SubtitleError = .noEnglishSubtitles
        for client in clients {
            do {
                var request = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!)
                request.httpMethod = "POST"
                request.timeoutInterval = 20
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
                request.httpBody = try JSONSerialization.data(withJSONObject: [
                    "context": ["client": client.body], "videoId": videoID,
                ])
                let (data, _) = try await session.data(for: request)
                let player = try JSONDecoder().decode(PlayerResponse.self, from: data)
                let title = player.videoDetails?.title ?? "YouTube video"
                guard let track = pickEnglish(player.captions?.playerCaptionsTracklistRenderer?.captionTracks ?? []),
                      let url = URL(string: track.baseUrl) else {
                    lastError = .noEnglishSubtitles
                    continue
                }
                var captionRequest = URLRequest(url: url)
                captionRequest.timeoutInterval = 20
                captionRequest.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
                let (xml, _) = try await session.data(for: captionRequest)
                let text = textFromTimedText(xml)
                if text.isEmpty { lastError = .emptySubtitles; continue }
                return VideoTranscript(title: title, text: text)
            } catch let error as SubtitleError {
                lastError = error
            } catch is DecodingError {
                lastError = .emptySubtitles
            } catch {
                lastError = .network(error.localizedDescription)
            }
        }
        throw lastError
    }

    public static func fetchSubtitleFile(_ link: String, session: URLSession = .shared) async throws -> VideoTranscript {
        guard let url = URL(string: link) else { throw SubtitleError.unsupportedLink }
        do {
            let (data, _) = try await session.data(from: url)
            let text = textFromSRTorVTT(String(decoding: data, as: UTF8.self))
            guard !text.isEmpty else { throw SubtitleError.emptySubtitles }
            return VideoTranscript(title: url.deletingPathExtension().lastPathComponent, text: text)
        } catch let error as SubtitleError {
            throw error
        } catch {
            throw SubtitleError.network(error.localizedDescription)
        }
    }

    /// Any supported link: a YouTube video, or a direct .srt / .vtt file.
    public static func transcript(for link: String, session: URLSession = .shared) async throws -> VideoTranscript {
        if let id = youTubeID(from: link) { return try await fetchYouTube(videoID: id, session: session) }
        if isSubtitleFile(link) { return try await fetchSubtitleFile(link, session: session) }
        throw SubtitleError.unsupportedLink
    }
}

private final class TimedTextCollector: NSObject, XMLParserDelegate {
    var lines: [String] = []
    private var current: String?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "text" || name == "p" { current = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        current? += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "text" || name == "p", let c = current {
            lines.append(c)
            current = nil
        }
    }
}
