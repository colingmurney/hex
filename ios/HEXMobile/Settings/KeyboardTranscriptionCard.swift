import SwiftUI

struct KeyboardTranscriptionCard: View {
    @State private var model = KeyboardTranscriptionModel.current
    @State private var draft = ""
    @State private var message = ""
    @State private var test: Task<Void, Never>?
    @State private var confirmRemoval = false
    @Environment(\.scenePhase) private var scene

    private var entered: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Keyboard transcription", selection: $model) {
                    Text("Local").tag(KeyboardTranscriptionModel.local)
                    Text("Gemini Transcribe 1").tag(KeyboardTranscriptionModel.gemini)
                }
                .pickerStyle(.segmented)

                if model == .gemini {
                    Text("With Full Access and Keep mic warm off, finishing direct keyboard dictation sends up to two minutes of audio to Google. Free-tier data may be used to improve Google products. Paid projects may incur charges. Warm sessions and dictation in Hex stay local.")
                        .font(.footnote)
                    SecureField("Gemini API key", text: Binding(
                        get: { draft },
                        set: { resetTest(); draft = $0 }
                    ))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .privacySensitive()
                    Text("Leave blank to use the saved key. Test sends a synthetic voice sample to Google without saving.")
                        .font(.footnote)
                    Button("Remove saved key", role: .destructive) { confirmRemoval = true }
                        .font(.footnote)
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
                    draft = ""
                    model = .local
                } catch { message = GeminiFailure.keychain.rawValue }
            }
        }
        .onChange(of: model) { resetTest() }
        .onChange(of: scene) { if scene == .background { draft = ""; resetTest() } }
        .onDisappear { draft = ""; resetTest() }
    }

    private func resetTest() {
        test?.cancel()
        test = nil
        message = ""
    }

    private func save() {
        resetTest()
        do {
            if model == .gemini, !entered.isEmpty { try GeminiCredential.write(entered) }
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
