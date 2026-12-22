import Foundation
import Security
import EarsideCore

/// API keys, one per AI service, kept in this iPhone's Keychain (never in settings or backups).
enum AIKeychain {
    private static let service = "app.earside.ai-key"

    static func key(for provider: AIProvider) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: provider.rawValue,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        let key = String(decoding: data, as: UTF8.self)
        return key.isEmpty ? nil : key
    }

    @discardableResult
    static func setKey(_ key: String, for provider: AIProvider) -> Bool {
        removeKey(for: provider)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: provider.rawValue,
                                   kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                   kSecValueData as String: Data(trimmed.utf8)]
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func removeKey(for provider: AIProvider) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: provider.rawValue]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
enum AIService {
    /// A client for the connected service, or nil when none is set up.
    static func client() -> AIClient? {
        guard let config = SettingsStore.shared.settings.aiConfig, config.baseURL != nil, !config.model.isEmpty,
              let key = AIKeychain.key(for: config.provider) else { return nil }
        return AIClient(config: config, apiKey: key)
    }

    static var isConnected: Bool { client() != nil }

    /// Whether new sources should be picked by the AI right now.
    static var picksSources: Bool {
        isConnected && (SettingsStore.shared.settings.useAIPicking ?? true)
    }
}
