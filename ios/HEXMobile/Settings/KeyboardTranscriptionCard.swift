import SwiftUI

struct KeyboardTranscriptionCard: View {
    @State private var model = KeyboardTranscriptionModel.current
    @State private var options = GeminiOptions.current
    @State private var draft = ""
    @State private var message = ""
    @State private var test: Task<Void, Never>?
    @State private var confirmRemoval = false
    @Environment(\.scenePhase) private var scene

    private var entered: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Transcription engine", selection: $model) {
                    Text("Local").tag(KeyboardTranscriptionModel.local)
                    Text("Gemini Transcribe 1").tag(KeyboardTranscriptionModel.gemini)
                }
                .pickerStyle(.segmented)

                if model == .gemini {
                    Text("Direct keyboard dictation sends audio to Google when you finish. Keep mic warm off for direct capture. Free-tier data may improve Google products. Paid projects may incur charges.")
                        .font(.footnote)
                    geminiControls
                    DisclosureGroup("API key and connection") {
                        connection
                    }
                }

                HStack {
                    if model == .gemini {
                        Button(test == nil ? "Test connection" : "Testing…") { startTest() }
                            .disabled(test != nil)
                    }
                    Spacer()
                    Button("Save") { save() }
                        .buttonStyle(.borderedProminent)
                }
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            .padding(16)
            .buttonStyle(.borderless)
        }
        .confirmationDialog("Remove the Gemini key and use Local?", isPresented: $confirmRemoval) {
            Button("Remove key", role: .destructive) {
                resetTest()
                do {
                    try KeyboardTranscriptionModel.local.save()
                    try GeminiCredential.remove()
                    options = GeminiOptions()
                    try options.save()
                    draft = ""
                    model = .local
                } catch { message = GeminiFailure.keychain.rawValue }
            }
        }
        .onChange(of: options) { resetTest() }
        .onChange(of: model) { resetTest() }
        .onChange(of: scene) { if scene == .background { draft = ""; resetTest() } }
        .onDisappear { draft = ""; resetTest() }
    }

    private var geminiControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Transcription mode", selection: $options.smart) {
                Text("Verbatim").tag(false)
                Text("Smart").tag(true)
            }
            .pickerStyle(.segmented)
            Text(options.smart
                ? "Google applies spoken edits and formatting. Hex skips cleanup and style. Local spelling, replacements and translation still apply."
                : "Hex applies your style and formatting after transcription.")
                .font(.footnote)
            LabeledContent("Language hint") {
                Picker("Language hint", selection: $options.languageCode) {
                    Text("Automatic").tag("")
                    ForEach(Self.languageHints, id: \.self) { code in
                        Text(Self.languageName(code)).tag(code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            Toggle("Send custom vocabulary", isOn: $options.sendVocabulary)
            if options.sendVocabulary {
                Text("Google receives the active Custom vocabulary list with each recording. Learned corrections and word replacements stay local.")
                    .font(.footnote)
            }
            Toggle("Retry locally on network failure", isOn: $options.fallback)
            Toggle("Include app and system dictation", isOn: $options.includeApp)
            Text(options.includeApp
                ? "Finishing in Hex, warm sessions, the Action Button or Control Center also sends audio to Google. Automatic stops stay local."
                : "Hex, warm sessions and system controls use Local.")
                .font(.footnote)
        }
    }

    private static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }

    private static let languageHints = GeminiOptions.languages.sorted {
        languageName($0).localizedCaseInsensitiveCompare(languageName($1)) == .orderedAscending
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SecureField("Gemini API key", text: Binding(
                get: { draft },
                set: { resetTest(); draft = $0 }
            ))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)
            .privacySensitive()
            Text("Blank keeps the saved key. Test sends only synthetic speech in Verbatim mode. It does not save changes.")
                .font(.footnote)
            Button("Remove saved key", role: .destructive) { confirmRemoval = true }
                .font(.footnote)
        }
        .padding(.top, 8)
    }

    private func resetTest() {
        test?.cancel()
        test = nil
        message = ""
    }

    private func save() {
        resetTest()
        do {
            if model == .gemini {
                if !entered.isEmpty { try GeminiCredential.write(entered) }
                try options.save()
            }
            try model.save()
            draft = ""
            message = model == .local ? "Local saved." : "Gemini Transcribe 1 saved."
        } catch { message = GeminiFailure.keychain.rawValue }
    }

    private func startTest() {
        resetTest()
        test = Task {
            defer { if !Task.isCancelled { test = nil } }
            do {
                guard let url = Bundle.main.url(forResource: "GeminiTest", withExtension: "wav") else {
                    throw GeminiFailure.audio
                }
                let key = try entered.isEmpty ? GeminiCredential.read() : entered
                _ = try await GeminiTranscription.transcribe(url, key: key)
                guard !Task.isCancelled else { return }
                message = "Gemini transcribed the test audio. Test does not save changes."
            } catch {
                guard !Task.isCancelled else { return }
                message = (error as? GeminiFailure ?? .service).rawValue
            }
        }
    }
}
