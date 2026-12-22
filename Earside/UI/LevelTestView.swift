import SwiftUI
import EarsideCore

/// An adaptive word quiz: the AI writes the questions once, the phone adapts the difficulty,
/// and the AI turns the answers into a level.
struct LevelTestView: View {
    @EnvironmentObject private var store: SettingsStore

    enum Phase {
        case intro, preparing, quiz, assessing, result(LevelResult), failed(String)
    }

    @State private var phase: Phase = .intro
    @State private var quiz: AdaptiveQuiz?
    @State private var picked: Int?
    @State private var applied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch phase {
                case .intro: intro
                case .preparing: waiting("Writing your questions…", "This takes about half a minute.")
                case .quiz: question
                case .assessing: waiting("Working out your level…", "Almost done.")
                case .result(let result): resultView(result)
                case .failed(let message): failed(message)
                }
            }
            .padding(20)
        }
        .background(Palette.bg)
        .navigationTitle("Find my level")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Phases

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How many English words do you know?").font(.display(26)).foregroundStyle(Palette.text)
            Text("About 20 questions, 3 minutes. Pick the Chinese meaning of a word in a sentence. Right answers bring harder words, wrong ones easier, so the quiz finds your level quickly. Tap “I don't know” instead of guessing.")
                .font(.subheadline).foregroundStyle(Palette.text2)
            if let last = store.settings.levelResult {
                Text("Last result: \(last.label) · about \(last.vocabularySize.formatted()) words · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                    .font(.footnote).foregroundStyle(Palette.text3)
            }
            if AIService.isConnected {
                primaryButton("Start the test", action: start)
            } else {
                Text("Connect an AI service first.").font(.subheadline).foregroundStyle(Palette.danger)
                NavigationLink("Set up an AI service") { AIServiceView() }
                    .font(.headline)
            }
        }
    }

    private func waiting(_ title: String, _ note: String) -> some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(title).font(.headline).foregroundStyle(Palette.text)
            Text(note).font(.footnote).foregroundStyle(Palette.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    @ViewBuilder
    private var question: some View {
        if let quiz, let q = quiz.current {
            HStack {
                Text("Level test").font(.footnote).foregroundStyle(Palette.text3)
                Spacer()
                Text("\(quiz.records.count + 1) of \(quiz.length)").font(.footnote).monospacedDigit().foregroundStyle(Palette.text3)
            }
            ThinProgress(value: Double(quiz.records.count) / Double(max(quiz.length, 1)))
            Text("What does this word mean?").font(.subheadline).foregroundStyle(Palette.text3).padding(.top, 8)
            Text(q.word).font(.display(36)).foregroundStyle(Palette.text)
            Text(highlighted(q.sentence, term: q.word)).font(.body).foregroundStyle(Palette.text2)
            VStack(spacing: 10) {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                    Button { choose(i, for: q) } label: {
                        Text(option)
                            .font(.body)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 14)
                            .foregroundStyle(Palette.text)
                            .background(fill(for: i, q), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(stroke(for: i, q), lineWidth: picked == nil ? 1 : 2))
                    }
                    .buttonStyle(.plain)
                    .disabled(picked != nil)
                }
                Button { choose(nil, for: q) } label: {
                    Text("I don't know")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Palette.text3)
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
            }
            .padding(.top, 6)
        }
    }

    private func resultView(_ result: LevelResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your result").font(.subheadline).foregroundStyle(Palette.text3)
            Text(result.label).font(.display(44)).foregroundStyle(Palette.text)
            Text("About \(result.vocabularySize.formatted()) words").font(.headline).foregroundStyle(Palette.text2)
            Text(result.summary).font(.subheadline).foregroundStyle(Palette.text2)
            infoCard("Strong", result.strengths)
            infoCard("To work on", result.toWorkOn)
            if applied || store.settings.level == result.level && store.settings.levelResult == result {
                Label("Your level is set to \(result.level.label). New sources skip words below it.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(Palette.accent)
            } else {
                primaryButton("Use this level") {
                    store.settings.level = result.level
                    store.settings.levelResult = result
                    applied = true
                }
                Text("New sources will skip words below \(result.level.label). Your current level is \(store.settings.level.label).")
                    .font(.footnote).foregroundStyle(Palette.text3)
            }
            Button("Take the test again") { phase = .intro; applied = false }
                .font(.subheadline).padding(.top, 4)
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.danger)
            primaryButton("Try again", action: start)
            NavigationLink("Check the AI service") { AIServiceView() }.font(.subheadline)
        }
    }

    // MARK: Actions

    private func start() {
        guard let client = AIService.client() else { phase = .failed(AIError.notConfigured.localizedDescription); return }
        phase = .preparing
        picked = nil
        Task {
            do {
                let words = try await SourceImporter.shared.levelTestWords()
                let data = try await client.completeJSON(system: LevelTestAI.questionSystem,
                                                         user: LevelTestAI.questionPrompt(words),
                                                         schema: LevelTestAI.questionSchema)
                let questions = try LevelTestAI.questions(from: data, words: words)
                guard questions.count >= 10 else { throw AIError.badResponse("Too few questions came back.") }
                quiz = AdaptiveQuiz(questions: questions.shuffled(), length: 20)
                phase = .quiz
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func choose(_ choice: Int?, for q: QuizQuestion) {
        picked = choice ?? -1
        Task {
            try? await Task.sleep(for: .milliseconds(choice == nil ? 150 : 700))
            quiz?.answer(choice)
            picked = nil
            if quiz?.isFinished == true { assess() }
        }
    }

    private func assess() {
        guard let records = quiz?.records else { return }
        phase = .assessing
        Task {
            var result = LevelTestAI.offlineResult(records)
            if let client = AIService.client(),
               let data = try? await client.completeJSON(system: LevelTestAI.resultSystem,
                                                         user: LevelTestAI.resultPrompt(records),
                                                         schema: LevelTestAI.resultSchema, maxTokens: 4000),
               let ai = try? LevelTestAI.result(from: data) {
                result = ai
            }
            phase = .result(result)
        }
    }

    // MARK: Helpers

    private func fill(for i: Int, _ q: QuizQuestion) -> Color {
        guard let picked else { return Palette.surface }
        if i == q.answer { return Palette.accentSoft }
        return i == picked ? Palette.danger.opacity(0.12) : Palette.surface
    }

    private func stroke(for i: Int, _ q: QuizQuestion) -> Color {
        guard let picked else { return Palette.line }
        if i == q.answer { return Palette.accent }
        return i == picked ? Palette.danger : Palette.line
    }

    private func infoCard(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
            Text(text).font(.subheadline).foregroundStyle(Palette.text2)
        }
        .card()
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Palette.onAccent)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
