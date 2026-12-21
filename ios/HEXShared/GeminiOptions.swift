import Foundation
#if DEBUG && canImport(os)
import os
#endif

/// New permissions default off for existing keyboard users. Never persist terms here.
nonisolated struct GeminiOptions: Codable, Equatable, Sendable {
    var smart = false
    var languageCode = ""
    var sendVocabulary = false
    var fallback = false
    var includeApp = false

    // BCP-47 hints listed by Google for Gemini Transcribe 1. Empty means automatic.
    static let languages = """
    af-ZA ja-JP am-ET jv-ID ar-EG kea-CV hy-AM kn-IN as-IN kk-KZ az-AZ ko-KR
    be-BY ky-KG bn-BD lv-LV bn-IN ln-CD bs-BA lt-LT bg-BG mk-MK rup-BG ms-MY
    my-MM ml-IN yue-Hant-HK mt-MT ca-ES cmn-Hans-CN ceb mr-IN km-KH mn-MN hr-HR ne-NP
    cs-CZ nb-NO da-DK or-IN nl-NL pl-PL en-GB pt-BR en-IN pt-PT en-US pa-IN
    et-EE pa-Guru-IN fa-IR ro-RO fil-PH ru-RU fi-FI sr-RS fr-FR sd-Arab-IN gl-ES sk-SK
    ka-GE sl-SI de-DE es-419 el-GR es-US gu-IN sw-KE ha-NG sv-SE he-IL tg-TJ
    hi-IN te-IN hu-HU th-TH is-IS tr-TR id-ID uk-UA it-IT uz-UZ vi-VN
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init)

    private static let preference = "personal.gemini.options.v1"

    static var current: Self {
        guard let data = KeyboardBridge.sharedDefaults?.data(forKey: preference),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    func save() throws {
        guard let defaults = KeyboardBridge.sharedDefaults else { throw GeminiFailure.keychain }
        defaults.set(try JSONEncoder().encode(self), forKey: Self.preference)
    }

    static func start(
        inApp: Bool, model: KeyboardTranscriptionModel = .current, options: Self = .current
    ) -> Self? {
        guard model == .gemini else { return nil }
        return inApp && !options.includeApp ? nil : options
    }

    /// A changed consent, interruption or accidental tap keeps this recording local.
    func permitsUpload(seconds: Double, finishedByUser: Bool, interrupted: Bool, current: Self?) -> Bool {
        seconds >= 0.4 && finishedByUser && !interrupted && self == current
    }

    func configuration(vocabulary: [String]) -> [String: Any] {
        var config: [String: Any] = ["mode": ["type": "verbatim"]]
        // Google's shorthand for new speech, without a document to edit.
        if smart { config["mode"] = "smart" }
        if Self.languages.contains(languageCode) { config["language_codes"] = [languageCode] }
        if sendVocabulary && !vocabulary.isEmpty { config["custom_vocabulary"] = Array(vocabulary.prefix(1_000)) }
        return ["transcription_config": config]
    }

    func canRetryLocally(_ failure: GeminiFailure) -> Bool {
        fallback && (failure == .offline || failure == .timeout)
    }

    /// nil asks the caller to use its original recognizer on the still-open job's WAV.
    func recognize(_ file: URL, vocabulary: [String]) async throws -> String? {
        try Task.checkCancellation()
        let terms = sendVocabulary ? Set(CustomVocabularySettings().activeTerms) : []
        do {
            return try await GeminiTranscription.transcribe(
                file, key: GeminiCredential.read(), options: self, vocabulary: vocabulary.filter(terms.contains)
            )
        } catch let failure as GeminiFailure where canRetryLocally(failure) {
            try Task.checkCancellation()
            #if DEBUG && canImport(os)
            Logger(subsystem: "hex.personal", category: "dictation").notice("Retrying Gemini recording locally")
            #endif
            return nil
        }
    }
}
