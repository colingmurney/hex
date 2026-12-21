import Foundation
import XCTest
@testable import HEX

final class GeminiTranscriptionTests: XCTestCase {
    func testConsentAndShortClips() {
        let defaults = GeminiOptions()
        XCTAssertEqual(KeyboardTranscriptionModel.read(from: nil), .local)
        XCTAssertEqual(KeyboardTranscriptionModel.gemini.rawValue, GeminiTranscription.model)
        XCTAssertNil(GeminiOptions.start(inApp: false, model: .local, options: defaults))
        XCTAssertNil(GeminiOptions.start(inApp: true, model: .gemini, options: defaults))
        let all = GeminiOptions(includeApp: true)
        XCTAssertEqual(GeminiOptions.start(inApp: true, model: .gemini, options: all), all)
        XCTAssertEqual(GeminiOptions.start(inApp: false, model: .gemini, options: defaults), defaults)
        for duration in [0.30, 0.399, 0.4, 0.6] {
            for current in [nil, defaults, all] {
                for finished in [false, true] {
                    for interrupted in [false, true] {
                        XCTAssertEqual(
                            defaults.permitsUpload(seconds: duration, finishedByUser: finished, interrupted: interrupted, current: current),
                            duration >= 0.4 && finished && !interrupted && current == defaults
                        )
                    }
                }
            }
        }
    }

    func testOptionsAndVocabularyConsent() throws {
        let terms = ["SwiftUI", "Say \"hello\"", "français"]
        func config(_ options: GeminiOptions) throws -> [String: Any] {
            let body = try GeminiTranscription.payload(wav: Data(count: 50), options: options, vocabulary: terms)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let generation = try XCTUnwrap(json["generation_config"] as? [String: Any])
            return try XCTUnwrap(generation["transcription_config"] as? [String: Any])
        }
        XCTAssertEqual(Set(try config(.init()).keys), ["mode"])
        let enabled = try config(.init(smart: true, languageCode: "fr-FR", sendVocabulary: true))
        XCTAssertEqual(enabled["custom_vocabulary"] as? [String], terms)
        XCTAssertEqual(enabled["language_codes"] as? [String], ["fr-FR"])
        XCTAssertEqual(enabled["mode"] as? String, "smart")
        XCTAssertNil(try config(.init(languageCode: "unsupported"))["language_codes"])
    }

    func testFallbackPolicy() {
        for failure in [GeminiFailure.offline, .timeout, .denied, .quota, .unsupported, .service, .cancelled, .empty] {
            XCTAssertFalse(GeminiOptions().canRetryLocally(failure))
            XCTAssertEqual(GeminiOptions(fallback: true).canRetryLocally(failure), failure == .offline || failure == .timeout)
        }
    }

    // Dispatch through the protocol. A near-match to the optional Apple delegate
    // method compiles with a warning but otherwise silently permits redirects.
    func testRedirectRefusal() throws {
        let delegate: any URLSessionTaskDelegate = GeminiTranscription.NoRedirect()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let url = GeminiTranscription.endpoint
        let task = session.dataTask(with: url) // Never resumed. No key or network.
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 307, httpVersion: nil, headerFields: nil))
        let redirect = URLRequest(url: try XCTUnwrap(URL(string: "https://example.invalid/")))
        let called = expectation(description: "Redirect delegate called")
        delegate.urlSession?(session, task: task, willPerformHTTPRedirection: response, newRequest: redirect) {
            XCTAssertNil($0)
            called.fulfill()
        }
        wait(for: [called], timeout: 1)
    }

    func testAudioOnly() throws {
        let marker = UUID().uuidString
        let request = try GeminiTranscription.request(key: marker)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/interactions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), marker)
        let wav = Data(0...255)
        let body = try GeminiTranscription.payload(wav: wav)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["input", "model", "store", "generation_config"])
        XCTAssertEqual(json["model"] as? String, "gemini-transcribe-1")
        XCTAssertEqual(json["store"] as? Bool, false)
        XCTAssertEqual(json["input"] as? [[String: String]], [
            ["type": "audio", "mime_type": "audio/wav", "data": wav.base64EncodedString()]
        ])
        XCTAssertEqual(json["generation_config"] as? [String: [String: [String: String]]],
                       ["transcription_config": ["mode": ["type": "verbatim"]]])
    }

    func testCompletedOutputOnly() throws {
        let response = Data(#"""
        {"status":"completed","steps":[
          {"type":"user_input","content":[{"type":"text","text":"ignore"}]},
          {"type":"model_output","content":[{"type":"text","text":" Hello"},{"type":"text","text":" world "}]}
        ]}
        """#.utf8)
        XCTAssertEqual(try GeminiTranscription.transcript(status: 200, data: response), "Hello world")
    }

    @MainActor
    func testSmartPipeline() async {
        // Matching the target skips translation without touching the user's settings.
        let language = DictationTranslationSettings().targetLanguage
        let pipeline = DictationPipeline(
            style: .casual, language: language,
            replacements: [.init(heard: "widget", meant: "gadget")],
            lowercase: true, numbersAsDigits: true, cleanupTagger: true
        )
        let result = await pipeline.run("API widget", preserveFormatting: true, refine: { _ in
            XCTFail("Smart must skip refinement")
            return "changed"
        })
        XCTAssertEqual(result.formatted, "API gadget")
    }

    @MainActor
    func testSmartPipelineTranslation() async {
        let settings = DictationTranslationSettings()
        let wasEnabled = settings.isEnabled, target = settings.targetLanguage, failure = settings.lastFailure
        defer {
            settings.isEnabled = wasEnabled
            settings.targetLanguage = target
            settings.lastFailure = failure
        }
        settings.isEnabled = true
        settings.targetLanguage = "fr"
        let stub = StubTranslator()
        stub.replies = [.success("Mon API")]
        let pipeline = DictationPipeline(
            style: .casual, language: "en-US", lowercase: true, translationEngine: stub.engine
        )
        let result = await pipeline.run("My API", preserveFormatting: true)
        XCTAssertEqual(stub.inputs, ["My API"])
        XCTAssertEqual(result.formatted, "Mon API")
    }

    @MainActor
    func testExplicitReplacementWinsInBothFormattingModes() async {
        let pipeline = DictationPipeline(
            style: .verbatim, language: "en-US", vocabulary: ["kwibble"],
            replacements: [.init(heard: "quibble", meant: "kwibble")]
        )
        // Same source and target keeps the user's translation settings out of this test.
        let source = Locale.Language(identifier: DictationTranslationSettings().targetLanguage)
        for smart in [false, true] {
            let result = await pipeline.run(
                "Use quibble today", translationSource: source, preserveFormatting: smart
            )
            XCTAssertEqual(result.formatted, "Use kwibble today")
        }
    }

    func testFailures() {
        func check(_ status: Int, _ expected: GeminiFailure, _ json: String = "{}") {
            XCTAssertThrowsError(try GeminiTranscription.transcript(status: status, data: Data(json.utf8))) {
                XCTAssertEqual($0 as? GeminiFailure, expected)
            }
        }
        check(200, .service, #"{"status":"in_progress"}"#)
        check(200, .empty, #"{"status":"completed","steps":[]}"#)
        check(400, .denied, #"{"error":{"details":[{"reason":"API_KEY_INVALID"}]}}"#)
        check(400, .unsupported)
        check(403, .denied)
        check(429, .quota)
        check(504, .timeout)
        check(503, .service)
        XCTAssertThrowsError(try GeminiTranscription.request(key: " "))
        XCTAssertThrowsError(try GeminiTranscription.request(key: "a\nb"))
        XCTAssertThrowsError(try GeminiTranscription.payload(wav: Data(count: GeminiTranscription.maxBytes + 1)))
    }
}
