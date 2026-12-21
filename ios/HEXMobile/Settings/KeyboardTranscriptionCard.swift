import SwiftUI

private enum GeminiKeyStatus {
    case missing, saved, unavailable

    static func read() -> Self {
        do {
            _ = try GeminiCredential.read()
            return .saved
        } catch GeminiFailure.missingKey {
            return .missing
        } catch {
            return .unavailable
        }
    }
}

private enum KeyEditor: String, Identifiable {
    case add, activate, manage
    var id: String { rawValue }
}

struct KeyboardTranscriptionCard: View {
    @State private var model = KeyboardTranscriptionModel.current
    @State private var options = GeminiOptions.current
    @State private var status = GeminiKeyStatus.missing
    @State private var editor: KeyEditor?
    @State private var failed = false
    @State private var confirmation = ""
    @Environment(\.scenePhase) private var scene

    var body: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Transcription engine", selection: Binding(get: { model }, set: select)) {
                    Text("Local").tag(KeyboardTranscriptionModel.local)
                    Text("Gemini Transcribe 1").tag(KeyboardTranscriptionModel.gemini)
                }
                .pickerStyle(.segmented)
                Text(engineSummary).font(.footnote)
                keyRow
                if !confirmation.isEmpty {
                    Text(confirmation).font(.footnote.weight(.medium))
                }
                if model == .gemini {
                    Divider()
                    geminiControls
                }
                Text("Engine and option changes save automatically.")
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                if failed { Text("Couldn’t save this setting. Check App Group access.").font(.footnote) }
            }
            .padding(16)
        }
        .onAppear { refresh() }
        .onChange(of: scene) { if scene == .active { refresh() } }
        .sheet(item: $editor, onDismiss: refresh) { action in
            GeminiKeySheet(action: action) { result in
                failed = false
                confirmation = result
            }
        }
    }

    private var engineSummary: String {
        if model == .local {
            return "Local is active. Choosing Gemini sends finished recordings to Google for the enabled paths."
        }
        guard status == .saved else { return "Gemini needs a saved API key. Add one or switch to Local." }
        return options.includeApp
            ? "Gemini sends finished keyboard, app and system recordings to Google."
            : "Gemini sends direct keyboard recordings to Google. The app and warm sessions use Local."
    }

    private var keyRow: some View {
        Button {
            guard editor == nil else { return }
            confirmation = ""
            editor = status == .saved ? .manage : .add
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gemini API key").font(.subheadline.weight(.medium))
                    switch status {
                    case .saved:
                        Label("Saved in Keychain  ••••••••", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(HexTheme.success)
                            .accessibilityLabel("Saved in Keychain")
                    case .missing:
                        Text("No key saved")
                    case .unavailable:
                        Text("Keychain unavailable. Unlock and try again.")
                    }
                }
                .font(.footnote)
                Spacer()
                if status != .unavailable {
                    Text(status == .saved ? "Manage" : "Add key")
                    Image(systemName: "chevron.right").font(.caption)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(status == .unavailable)
    }

    private func refresh() {
        model = .current
        options = .current
        status = .read()
    }

    private func select(_ choice: KeyboardTranscriptionModel) {
        guard editor == nil else { return }
        failed = false
        confirmation = ""
        if choice == .gemini {
            status = .read()
            guard status == .saved else {
                if status == .missing { editor = .activate }
                return
            }
        }
        do {
            try choice.save()
            model = choice
        } catch { failed = true }
    }

    private func option<Value>(_ key: WritableKeyPath<GeminiOptions, Value>) -> Binding<Value> {
        Binding(get: { options[keyPath: key] }, set: { value in
            confirmation = ""
            var next = options
            next[keyPath: key] = value
            do {
                try next.save()
                options = next
                failed = false
            } catch { failed = true }
        })
    }

    private var geminiControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Formatting", selection: option(\.smart)) {
                Text("Hex formatting").tag(false)
                Text("Gemini Smart").tag(true)
            }
            .pickerStyle(.segmented)
            Text(options.smart
                ? "Gemini can rewrite spoken corrections. Hex skips Style and cleanup."
                : "Hex applies the Style below. Gemini may still omit fillers.")
                .font(.footnote)
            DisclosureGroup {
                advancedOptions.padding(.top, 8)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gemini options")
                    Text(optionSummary)
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                }
            }
        }
    }

    private var optionSummary: String {
        var items = [options.languageCode.isEmpty ? "Auto language" : options.languageCode]
        if options.sendVocabulary { items.append("Vocabulary sharing on") }
        if options.fallback { items.append("Local retry") }
        return items.joined(separator: " · ")
    }

    private var advancedOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Language hint") {
                Picker("Language hint", selection: option(\.languageCode)) {
                    Text("Automatic").tag("")
                    ForEach(Self.languageHints, id: \.self) { code in
                        Text(Self.languageName(code)).tag(code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            Text("Automatic lets Gemini detect speech. A hint also sets the source for Apple translation. With Automatic, translation uses Hex’s dictation language.")
                .font(.footnote)
            Toggle("Send custom vocabulary", isOn: option(\.sendVocabulary))
            if options.sendVocabulary {
                Text("Google receives active terms as hints. For consistent spelling, add a local rule under Custom vocabulary › Word replacements.")
                    .font(.footnote)
            }
            Toggle("Retry locally on network failure", isOn: option(\.fallback))
            Toggle("Include app and system dictation", isOn: option(\.includeApp))
            Text(options.includeApp
                ? "Finishing in Hex, warm sessions, the Action Button or Control Center also sends audio to Google. Automatic stops stay local."
                : "Hex, warm sessions and system controls use Local.")
                .font(.footnote)
        }
        // Match SettingsToggleRow: the app's white accent hides which side a switch is on.
        .toggleStyle(SwitchToggleStyle(tint: HexTheme.success))
        // The disclosure clips a switch's trailing edge without this.
        .padding(.trailing, 2)
    }

    private static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }

    private static let languageHints = GeminiOptions.languages.sorted {
        languageName($0).localizedCaseInsensitiveCompare(languageName($1)) == .orderedAscending
    }
}

private struct GeminiKeySheet: View {
    let action: KeyEditor
    let confirm: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var draft = ""
    @State private var message = ""
    @State private var test: Task<Void, Never>?
    @State private var confirmRemoval = false

    private var entered: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var saveTitle: String {
        switch action {
        case .add: "Save key"
        case .activate: "Save key and use Gemini"
        case .manage: "Replace saved key"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if action == .manage {
                        Label("Saved in Keychain  ••••••••", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(HexTheme.success)
                    }
                    Text(action == .activate
                        ? "Local stays active until you save a key. Gemini sends finished keyboard recordings to Google."
                        : "Saving a key keeps your current transcription engine.")
                    Text("Google may use free-tier data to improve its products. Paid projects may incur charges.")
                        .font(.footnote)
                    SecureField(action == .manage ? "Enter a replacement key" : "Paste your Gemini API key", text: Binding(
                        get: { draft },
                        set: { resetTest(); draft = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .privacySensitive()

                    Button(action: save) {
                        Text(saveTitle)
                            .font(.headline)
                            .foregroundStyle(HexTheme.textContrast)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(HexTheme.bgContrast, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(entered.isEmpty)
                    .opacity(entered.isEmpty ? 0.55 : 1)
                    if action == .manage || !entered.isEmpty {
                        Button(test == nil ? (entered.isEmpty ? "Test saved key" : "Test entered key") : "Testing…") {
                            startTest()
                        }
                        .buttonStyle(.bordered)
                        .disabled(test != nil)
                        Text("Optional. Sends synthetic speech to Google without saving changes.")
                            .font(.footnote)
                    }
                    if !message.isEmpty { Text(message).font(.subheadline) }
                    if action == .manage {
                        Divider()
                        Button("Remove saved key", role: .destructive) { confirmRemoval = true }
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Gemini API key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Remove the key, reset Gemini options and use Local?", isPresented: $confirmRemoval) {
            Button("Remove key", role: .destructive) {
                resetTest()
                do {
                    try KeyboardTranscriptionModel.local.save()
                    try GeminiOptions().save()
                    try GeminiCredential.remove()
                    confirm("Key removed. Local is active.")
                    dismiss()
                } catch { message = GeminiFailure.keychain.rawValue }
            }
        }
        .onChange(of: scene) { if scene == .background { draft = ""; resetTest() } }
        .onDisappear { draft = ""; resetTest() }
    }

    private func save() {
        resetTest()
        guard !entered.isEmpty else { return }
        do {
            try GeminiCredential.write(entered)
            guard try GeminiCredential.read() == entered else { throw GeminiFailure.keychain }
            if action == .activate { try KeyboardTranscriptionModel.gemini.save() }
            draft = ""
            confirm(action == .manage ? "Saved key replaced." : "API key saved on this iPhone.")
            dismiss()
        } catch { message = "Couldn’t confirm the save. Check Keychain and App Group access." }
    }

    private func resetTest() {
        test?.cancel()
        test = nil
        message = ""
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
                message = entered.isEmpty ? "The saved key worked." : "The entered key worked. Tap “\(saveTitle)” to keep it."
            } catch {
                guard !Task.isCancelled else { return }
                message = (error as? GeminiFailure ?? .service).rawValue
            }
        }
    }
}
