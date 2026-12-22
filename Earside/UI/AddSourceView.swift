import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import EarsideCore

struct AddSourceView: View {
    var initialPDF: URL?
    var onAdded: (Source) -> Void

    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var kind: SourceKind = .video
    @State private var text = ""
    @State private var link = ""
    @State private var pdf: URL?
    @State private var choosingPDF = false
    @State private var working = false
    @State private var error: String?
    @State private var lastVideoFailed = false
    @State private var lastRunUsedAI = false

    static let maxTextLength = 50_000

    init(initialPDF: URL? = nil, onAdded: @escaping (Source) -> Void) {
        self.initialPDF = initialPDF
        self.onAdded = onAdded
    }

    private var canSubmit: Bool {
        switch kind {
        case .pdf: return pdf != nil
        case .text: return text.rangeOfCharacter(from: .letters) != nil
        case .video: return !link.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Drop in anything you read or watch. We pick the words.")
                        .font(.display(24)).foregroundStyle(Palette.text)
                    kindPicker
                    switch kind {
                    case .pdf: pdfInput
                    case .text: textInput
                    case .video: videoInput
                    }
                    levelPicker
                    if AIService.isConnected { aiToggle }
                    if let error {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .font(.subheadline).foregroundStyle(Palette.danger)
                            if lastVideoFailed {
                                Button("Paste the transcript instead") {
                                    kind = .text
                                    self.error = nil
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                            if lastRunUsedAI && !lastVideoFailed {
                                Button("Pick without AI instead") { submit(useAI: false) }
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(20)
            }
            .background(Palette.bg)
            .safeAreaInset(edge: .bottom) {
                Button { submit() } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(Palette.onAccent) }
                        Text(working ? workingLabel : "Find words").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Palette.onAccent)
                    .background(canSubmit && !working ? Palette.accent : Palette.lineStrong,
                                in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(!canSubmit || working)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Palette.bg)
            }
            .navigationTitle("Add a source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(working) }
            }
            .fileImporter(isPresented: $choosingPDF, allowedContentTypes: [.pdf]) { result in
                if case .success(let url) = result { pdf = url; error = nil }
            }
            .interactiveDismissDisabled(working)
            .onAppear {
                if let initialPDF { kind = .pdf; pdf = initialPDF }
            }
        }
    }

    private var useAI: Bool { AIService.isConnected && (settings.settings.useAIPicking ?? true) }

    private var aiToggle: some View {
        Toggle(isOn: Binding(get: { settings.settings.useAIPicking ?? true },
                             set: { settings.settings.useAIPicking = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Pick with AI", systemImage: "sparkles").font(.subheadline.weight(.bold)).foregroundStyle(Palette.text)
                Text("\(settings.settings.aiConfig?.provider.label ?? "AI") picks words for \(settings.settings.levelResult?.label ?? settings.settings.level.label) and gives the meaning used in this text. Off: the offline dictionary rules.")
                    .font(.caption).foregroundStyle(Palette.text3)
            }
        }
        .tint(Palette.accent)
        .card()
    }

    private var workingLabel: String {
        if useAI && kind != .video { return "AI is reading…" }
        switch kind {
        case .pdf: return "Reading the PDF…"
        case .text: return "Finding words…"
        case .video: return "Getting subtitles…"
        }
    }

    private var kindPicker: some View {
        HStack(spacing: 10) {
            ForEach([SourceKind.pdf, .text, .video], id: \.self) { k in
                let selected = k == kind
                Button { kind = k; error = nil } label: {
                    VStack(spacing: 6) {
                        Image(systemName: k.symbol).font(.title3)
                        Text(k == .pdf ? "PDF file" : k == .text ? "Paste text" : "Video link").font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .foregroundStyle(selected ? Palette.accent : Palette.text2)
                    .background(selected ? Palette.accentSoft : Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.accent : Palette.line, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var pdfInput: some View {
        Button { choosingPDF = true } label: {
            VStack(spacing: 10) {
                Image(systemName: pdf == nil ? "doc.badge.plus" : "doc.text.fill")
                    .font(.system(size: 28)).foregroundStyle(Palette.accent)
                Text(pdf?.lastPathComponent ?? "Choose a PDF from Files")
                    .font(.body.weight(.medium)).foregroundStyle(Palette.text).lineLimit(2)
                Text(pdf == nil ? "Or open a PDF in Earside from any app's Share menu. Scanned pages are read with on-device text recognition."
                                : "Tap to choose a different file")
                    .font(.footnote).multilineTextAlignment(.center).foregroundStyle(Palette.text3)
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.lineStrong, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
        }
        .buttonStyle(.plain)
    }

    private var textInput: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Paste text").font(.footnote.weight(.medium)).foregroundStyle(Palette.text2)
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 160)
                .padding(8)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.lineStrong))
                .accessibilityLabel("Text to read")
                .onChange(of: text) { _, new in
                    if new.count > Self.maxTextLength { text = String(new.prefix(Self.maxTextLength)) }
                }
            HStack {
                Text("\(text.count.formatted()) characters · up to 50,000")
                Spacer()
                if text.isEmpty, UIPasteboard.general.hasStrings {
                    Button("Paste") { text = UIPasteboard.general.string ?? "" }.font(.footnote.weight(.semibold))
                }
            }
            .font(.caption).foregroundStyle(Palette.text3)
        }
    }

    private var videoInput: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Video link").font(.footnote.weight(.medium)).foregroundStyle(Palette.text2)
            TextField("https://www.youtube.com/watch?v=…", text: $link)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(.horizontal, 12).frame(minHeight: 48)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.lineStrong))
            Label("We read the video's English subtitles: YouTube links, or a direct link to an .srt or .vtt file. Videos without subtitles can't be used yet.",
                  systemImage: "info.circle")
                .font(.caption).foregroundStyle(Palette.text3)
        }
    }

    private var levelPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Skip words I already know").font(.subheadline.weight(.bold)).foregroundStyle(Palette.text)
            HStack(spacing: 6) {
                ForEach(VocabLevel.allCases) { level in
                    Chip(label: level.label, selected: settings.settings.level == level) {
                        settings.settings.level = level
                    }
                }
            }
            Text("Words easier than this level are left out. Expressions are kept when they're idioms or contain a harder word; easy, common ones (“give up”) are left out.")
                .font(.caption).foregroundStyle(Palette.text3)
        }
        .card()
    }

    private func submit(useAI requested: Bool? = nil) {
        let request: ImportRequest
        switch kind {
        case .pdf:
            guard let pdf else { return }
            request = .pdf(pdf)
        case .text: request = .text(text)
        case .video: request = .video(link.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let level = settings.settings.level
        let ai = (requested ?? useAI) ? AIService.client() : nil
        let size = settings.settings.levelResult.flatMap { $0.level == level ? $0.vocabularySize : nil }
        lastRunUsedAI = ai != nil
        working = true
        error = nil
        lastVideoFailed = false
        Task {
            do {
                let result = try await SourceImporter.shared.run(request, level: level, ai: ai, vocabularySize: size)
                let source = try LibraryWriter.save(result, level: level, in: context)
                working = false
                dismiss()
                onAdded(source)
            } catch {
                working = false
                self.error = error.localizedDescription
                lastVideoFailed = kind == .video
            }
        }
    }
}
