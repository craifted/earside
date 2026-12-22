import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// AI services the learner can connect with their own API key.
public enum AIProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude, openai, deepseek, qwen, custom

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .claude: return "Claude (Anthropic)"
        case .openai: return "ChatGPT (OpenAI)"
        case .deepseek: return "DeepSeek"
        case .qwen: return "Qwen 通义千问"
        case .custom: return "Other (OpenAI-compatible)"
        }
    }

    /// Used until the learner picks one from the service's own list.
    public var defaultModel: String {
        switch self {
        case .claude: return "claude-opus-5-5"
        case .openai: return "gpt-5"
        case .deepseek: return "deepseek-chat"
        case .qwen: return "qwen-plus"
        case .custom: return ""
        }
    }

    /// Where to create a key.
    public var keyPage: String {
        switch self {
        case .claude: return "platform.claude.com"
        case .openai: return "platform.openai.com"
        case .deepseek: return "platform.deepseek.com"
        case .qwen: return "bailian.console.aliyun.com"
        case .custom: return "your service's website"
        }
    }

    /// Model ids to prefer when the saved one isn't offered by the service.
    var preferredModels: [String] {
        switch self {
        case .claude: return ["claude-opus-5-5", "claude-sonnet-5-5"]
        case .openai: return ["gpt-5", "gpt-4.1", "gpt-4o"]
        case .deepseek: return ["deepseek-chat"]
        case .qwen: return ["qwen-plus", "qwen-max", "qwen-turbo"]
        case .custom: return []
        }
    }
}

public enum QwenRegion: String, Codable, CaseIterable, Identifiable, Sendable {
    case china, international
    public var id: String { rawValue }
    public var label: String { self == .china ? "China" : "International" }
}

/// Which service and model to use. The API key is kept separately, in the Keychain.
public struct AIConfig: Codable, Equatable, Sendable {
    public var provider: AIProvider
    public var model: String
    public var qwenRegion: QwenRegion
    public var customBaseURL: String

    public init(provider: AIProvider = .claude, model: String? = nil,
                qwenRegion: QwenRegion = .china, customBaseURL: String = "") {
        self.provider = provider
        self.model = model ?? provider.defaultModel
        self.qwenRegion = qwenRegion
        self.customBaseURL = customBaseURL
    }

    public var baseURL: URL? {
        switch provider {
        case .claude: return URL(string: "https://api.anthropic.com/v1")
        case .openai: return URL(string: "https://api.openai.com/v1")
        case .deepseek: return URL(string: "https://api.deepseek.com")
        case .qwen:
            return URL(string: qwenRegion == .china
                       ? "https://dashscope.aliyuncs.com/compatible-mode/v1"
                       : "https://dashscope-intl.aliyuncs.com/compatible-mode/v1")
        case .custom:
            var s = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            while s.hasSuffix("/") { s.removeLast() }
            guard let url = URL(string: s), url.scheme == "https" || url.scheme == "http", url.host != nil else { return nil }
            return url
        }
    }

    /// The best model from a service's list: the saved one if offered, else a preferred one.
    public func bestModel(from available: [String]) -> String {
        if available.contains(model) { return model }
        for preferred in provider.preferredModels where available.contains(preferred) { return preferred }
        return available.first ?? model
    }
}

public enum AIError: LocalizedError, Equatable {
    case notConfigured
    case badBaseURL
    case http(status: Int, message: String)
    case refused
    case truncated
    case badResponse(String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "Connect an AI service in Settings first."
        case .badBaseURL: return "The service address isn't a valid https:// URL."
        case .http(401, _), .http(403, _): return "The service didn't accept the API key. Check it in Settings › AI service."
        case .http(402, _): return "Your account with this AI service is out of credit."
        case .http(404, let message): return "The service couldn't find that model or address. \(message)"
        case .http(429, _): return "The AI service is busy or your usage limit was reached. Try again in a minute."
        case .http(let status, let message): return "The AI service returned an error (\(status)). \(message)"
        case .refused: return "The AI service declined this request."
        case .truncated: return "The AI's answer was cut off. Try a shorter text."
        case .badResponse(let detail): return "The AI's answer couldn't be read. \(detail)"
        }
    }
}

/// Talks to one AI service. Claude uses the Messages API; the others use the
/// OpenAI-style Chat Completions API that ChatGPT, DeepSeek and Qwen all offer.
public struct AIClient: Sendable {
    public let config: AIConfig
    private let apiKey: String
    private let session: URLSession

    static let anthropicVersion = "2026-10-21"

    public init(config: AIConfig, apiKey: String, session: URLSession = .shared) {
        self.config = config
        self.apiKey = apiKey
        self.session = session
    }

    // MARK: Models

    /// Model ids the key can use, as the service lists them.
    public func listModels() async throws -> [String] {
        guard let base = config.baseURL else { throw AIError.badBaseURL }
        var request = URLRequest(url: base.appendingPathComponent("models"))
        request.timeoutInterval = 30
        authorize(&request)
        let data = try await send(request)
        struct List: Decodable { struct Model: Decodable { let id: String }; let data: [Model] }
        guard let list = try? JSONDecoder().decode(List.self, from: data) else {
            throw AIError.badResponse("The model list had an unexpected shape.")
        }
        return list.data.map(\.id).sorted()
    }

    // MARK: JSON answers

    /// Asks for a JSON object matching `schema` (a JSON Schema, as JSON text) and returns its bytes.
    public func completeJSON(system: String, user: String, schema: String, maxTokens: Int = 16000) async throws -> Data {
        guard let request = try? makeJSONRequest(system: system, user: user, schema: schema, maxTokens: maxTokens,
                                                 jsonMode: true) else { throw AIError.badBaseURL }
        do {
            return try Self.jsonObject(from: try await send(request), provider: config.provider)
        } catch AIError.http(400, let message) where config.provider != .claude && message.lowercased().contains("response_format") {
            // Some models (e.g. reasoning models) don't take JSON mode; the prompt still asks for JSON.
            let retry = try makeJSONRequest(system: system, user: user, schema: schema, maxTokens: maxTokens, jsonMode: false)
            return try Self.jsonObject(from: try await send(retry), provider: config.provider)
        }
    }

    func makeJSONRequest(system: String, user: String, schema: String, maxTokens: Int, jsonMode: Bool) throws -> URLRequest {
        guard let base = config.baseURL else { throw AIError.badBaseURL }
        let schemaObject = try JSONSerialization.jsonObject(with: Data(schema.utf8))
        var body: [String: Any]
        var request: URLRequest
        if config.provider == .claude {
            request = URLRequest(url: base.appendingPathComponent("messages"))
            var output: [String: Any] = ["format": ["type": "json_schema", "schema": schemaObject]]
            if Self.takesEffort(config.model) { output["effort"] = "medium" }
            body = [
                "model": config.model,
                "max_tokens": maxTokens,
                "system": system,
                "messages": [["role": "user", "content": user]],
                "output_config": output,
            ]
            if Self.takesFallbacks(config.model) {
                // If a safety check declines, the API retries on a suitable model in the same call.
                body["fallbacks"] = "default"
                request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            }
        } else {
            request = URLRequest(url: base.appendingPathComponent("chat/completions"))
            let instructions = system + "\n\nReply with one JSON object only, no other text, matching this JSON Schema:\n" + schema
            body = [
                "model": config.model,
                "messages": [["role": "system", "content": instructions], ["role": "user", "content": user]],
            ]
            if jsonMode { body["response_format"] = ["type": "json_object"] }
        }
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        authorize(&request)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Claude models that take `output_config.effort`.
    static func takesEffort(_ model: String) -> Bool {
        ["claude-opus-5", "claude-sonnet-5", "claude-fable-5", "claude-mythos-5", "claude-haiku-5",
         "claude-opus-4-8", "claude-opus-4-7", "claude-opus-4-6", "claude-sonnet-4-6"].contains { model.hasPrefix($0) }
    }

    /// Claude models with server-side refusal fallbacks.
    static func takesFallbacks(_ model: String) -> Bool {
        ["claude-opus-5", "claude-fable-5", "claude-sonnet-5-5"].contains { model.hasPrefix($0) }
    }

    private func authorize(_ request: inout URLRequest) {
        if config.provider == .claude {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")
        } else {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AIError.http(status: status, message: Self.errorMessage(in: data))
        }
        return data
    }

    /// The service's own error text, when it sends one.
    static func errorMessage(in data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(decoding: data.prefix(200), as: UTF8.self)
        }
        if let error = object["error"] as? [String: Any], let message = error["message"] as? String { return message }
        if let message = object["message"] as? String { return message }
        return ""
    }

    /// The JSON object the model wrote, from either API's response.
    static func jsonObject(from data: Data, provider: AIProvider) throws -> Data {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.badResponse("Not JSON.")
        }
        let text: String
        if provider == .claude {
            let stop = object["stop_reason"] as? String
            if stop == "refusal" { throw AIError.refused }
            if stop == "max_tokens" { throw AIError.truncated }
            let blocks = object["content"] as? [[String: Any]] ?? []
            text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        } else {
            let choice = (object["choices"] as? [[String: Any]])?.first
            if choice?["finish_reason"] as? String == "length" { throw AIError.truncated }
            if choice?["finish_reason"] as? String == "content_filter" { throw AIError.refused }
            text = (choice?["message"] as? [String: Any])?["content"] as? String ?? ""
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else {
            throw AIError.badResponse("No JSON object in the answer.")
        }
        return Data(text[start...end].utf8)
    }
}
