import SwiftUI
import EarsideCore

/// Choose an AI service, paste your own API key, pick a model, and test the connection.
struct AIServiceView: View {
    @EnvironmentObject private var store: SettingsStore

    @State private var provider: AIProvider = .claude
    @State private var model = ""
    @State private var qwenRegion: QwenRegion = .china
    @State private var customURL = ""
    @State private var keyText = ""
    @State private var hasKey = false
    @State private var models: [String] = []
    @State private var status: Status = .idle
    @State private var loaded = false

    enum Status: Equatable {
        case idle, testing, ok(String), failed(String)
    }

    private var config: AIConfig {
        AIConfig(provider: provider, model: model.trimmingCharacters(in: .whitespaces), qwenRegion: qwenRegion,
                 customBaseURL: customURL)
    }

    var body: some View {
        Form {
            Section("Service") {
                ForEach(AIProvider.allCases) { p in
                    Button { select(p) } label: {
                        HStack {
                            Text(p.label).foregroundStyle(Palette.text)
                            Spacer()
                            if p == provider { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
                        }
                    }
                    .accessibilityAddTraits(p == provider ? .isSelected : [])
                }
            }

            if provider == .qwen {
                Section {
                    Picker("Region", selection: $qwenRegion) {
                        ForEach(QwenRegion.allCases) { Text($0.label).tag($0) }
                    }
                } footer: {
                    Text("Use the region your Alibaba Cloud Model Studio account is in.")
                }
            }

            if provider == .custom {
                Section {
                    TextField("https://api.example.com/v1", text: $customURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                } header: {
                    Text("Service address")
                } footer: {
                    Text("Any service with an OpenAI-compatible Chat Completions API, such as Kimi or Zhipu GLM.")
                }
            }

            Section {
                SecureField(hasKey ? "Saved · paste a new key to replace it" : "Paste your API key", text: $keyText)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if hasKey {
                    Button("Remove saved key", role: .destructive) {
                        AIKeychain.removeKey(for: provider)
                        hasKey = false
                        status = .idle
                    }
                }
            } header: {
                Text("API key")
            } footer: {
                Text("Create a key at \(provider.keyPage). It's stored only in this iPhone's Keychain and sent only to \(provider.label).")
            }

            Section {
                if models.isEmpty {
                    TextField("Model name", text: $model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } else {
                    Picker("Model", selection: $model) {
                        ForEach(models.contains(model) ? models : [model] + models, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
            } header: {
                Text("Model")
            } footer: {
                Text(models.isEmpty ? "Test the connection to load the list of models your key can use."
                                    : "\(models.count) models from \(provider.label).")
            }

            Section {
                Button(action: saveAndTest) {
                    HStack {
                        Text("Save and test connection")
                        Spacer()
                        if status == .testing { ProgressView() }
                    }
                }
                .disabled(status == .testing || (!hasKey && keyText.isEmpty) || (provider == .custom && config.baseURL == nil))
                switch status {
                case .ok(let message):
                    Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Palette.accent)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.danger)
                default:
                    EmptyView()
                }
            } footer: {
                Text("The text of sources you add with AI picking, and your level test answers, are sent to this service. You pay the service for what you use; a typical source costs a few cents.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.bg)
        .navigationTitle("AI service")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let saved = store.settings.aiConfig ?? AIConfig()
        provider = saved.provider
        model = saved.model
        qwenRegion = saved.qwenRegion
        customURL = saved.customBaseURL
        hasKey = AIKeychain.key(for: provider) != nil
    }

    private func select(_ p: AIProvider) {
        guard p != provider else { return }
        provider = p
        let saved = store.settings.aiConfig
        model = saved?.provider == p ? saved!.model : p.defaultModel
        models = []
        keyText = ""
        hasKey = AIKeychain.key(for: p) != nil
        status = .idle
    }

    private func saveAndTest() {
        if !keyText.isEmpty {
            guard AIKeychain.setKey(keyText, for: provider) else {
                status = .failed("The key couldn't be saved to the Keychain.")
                return
            }
            keyText = ""
            hasKey = true
        }
        store.settings.aiConfig = config
        guard let key = AIKeychain.key(for: provider) else { return }
        status = .testing
        let client = AIClient(config: config, apiKey: key)
        Task {
            do {
                let list = try await client.listModels()
                models = list
                if !list.isEmpty { model = config.bestModel(from: list) }
                store.settings.aiConfig = config
                status = .ok("Connected to \(provider.label)")
            } catch AIError.http(let code, _) where code != 401 && code != 403 {
                // Some services don't list models; a tiny request still proves the key works.
                do {
                    _ = try await client.completeJSON(system: "Reply with {\"ok\": true}.", user: "Test",
                                                      schema: #"{"type":"object","additionalProperties":false,"required":["ok"],"properties":{"ok":{"type":"boolean"}}}"#,
                                                      maxTokens: 2000)
                    status = .ok("Connected to \(provider.label)")
                } catch {
                    status = .failed(error.localizedDescription)
                }
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }
}
