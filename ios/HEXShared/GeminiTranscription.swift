import Foundation
#if DEBUG && canImport(os)
import os
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Only fixed messages cross the network boundary. Hex logs error descriptions.
nonisolated enum GeminiFailure: String, Error {
    case missingKey = "Enter a Gemini key in Hex › Dictation."
    case keychain = "Can't access the Gemini key. Unlock and check signing."
    case denied = "Check your Gemini key and project access."
    case unsupported = "Gemini rejected the audio or request settings."
    case unavailable = "Gemini Transcribe 1 isn't available for this project."
    case quota = "Gemini limit reached. Try later or switch to Local."
    case billing = "Check your Gemini project credits."
    case timeout = "Gemini timed out. Try a shorter recording."
    case offline = "Can't reach Gemini. Check your connection or use Local."
    case service = "Gemini is unavailable. Try again later."
    case empty = "Gemini returned no speech. Try again."
    case audio = "Could not read the recording."
    case tooLong = "Use a shorter recording (up to 2 minutes) or Local."
    case cancelled = "Gemini transcription cancelled."
}

nonisolated enum GeminiTranscription {
    static let model = "gemini-transcribe-1"
    static let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")!
    // Bound inline base64 allocations in the keyboard. Hex writes mono 16 kHz PCM16.
    static let maxBytes = 44 + 120 * 16_000 * 2

    static func request(key: String) throws -> URLRequest {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GeminiFailure.missingKey }
        guard key.utf8.allSatisfy({ (33...126).contains($0) }) else { throw GeminiFailure.denied }
        var request = URLRequest(url: endpoint, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        return request
    }

    static func payload(wav: Data, options: GeminiOptions = .init(), vocabulary: [String] = []) throws -> Data {
        guard wav.count > 44 else { throw GeminiFailure.audio }
        guard wav.count <= maxBytes else { throw GeminiFailure.tooLong }
        // Base64 has no JSON metacharacters. Append directly to avoid another large String.
        var body = Data()
        body.reserveCapacity((wav.count + 2) / 3 * 4 + 256)
        body.append(contentsOf: #"{"model":"\#(model)","store":false,"input":[{"type":"audio","mime_type":"audio/wav","data":""#.utf8)
        body.append(wav.base64EncodedData())
        body.append(contentsOf: #""}],"generation_config":"#.utf8)
        body.append(try JSONSerialization.data(withJSONObject: options.configuration(vocabulary: vocabulary)))
        body.append(0x7D) // closing brace
        return body
    }

    static func transcript(status: Int, data: Data) throws -> String {
        switch status {
        case 200...299: break
        case 400:
            // Google can report an invalid key as INVALID_ARGUMENT.
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = json["error"] as? [String: Any],
               let details = error["details"] as? [[String: Any]],
               details.contains(where: { $0["reason"] as? String == "API_KEY_INVALID" }) {
                throw GeminiFailure.denied
            }
            throw GeminiFailure.unsupported
        case 401, 403: throw GeminiFailure.denied
        case 402: throw GeminiFailure.billing
        case 404: throw GeminiFailure.unavailable
        case 408, 504: throw GeminiFailure.timeout
        case 429: throw GeminiFailure.quota
        default: throw GeminiFailure.service
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["status"] as? String == "completed" else { throw GeminiFailure.service }
        let steps = json["steps"] as? [[String: Any]] ?? []
        var parts: [String] = []
        for step in steps where step["type"] as? String == "model_output" {
            let content = step["content"] as? [[String: Any]] ?? []
            for part in content where part["type"] as? String == "text" {
                if let text = part["text"] as? String { parts.append(text) }
            }
        }
        let text = parts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiFailure.empty }
        return text
    }

    final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    @concurrent
    static func transcribe(
        _ file: URL, key: String, options: GeminiOptions = .init(), vocabulary: [String] = []
    ) async throws -> String {
        do {
            try Task.checkCancellation()
            let request = try request(key: key)
            guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw GeminiFailure.audio }
            guard size <= maxBytes else { throw GeminiFailure.tooLong }
            let body = try payload(
                wav: Data(contentsOf: file, options: .mappedIfSafe), options: options, vocabulary: vocabulary
            )
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForResource = 75
            config.urlCache = nil
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            try Task.checkCancellation()
            #if DEBUG && canImport(os)
            Logger(subsystem: "hex.personal", category: "dictation").notice("Gemini upload requested")
            #endif
            let (data, response) = try await session.upload(for: request, from: body)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { throw GeminiFailure.service }
            return try transcript(status: http.statusCode, data: data)
        } catch let error as GeminiFailure {
            throw error
        } catch is CancellationError {
            throw GeminiFailure.cancelled
        } catch let error as URLError {
            switch error.code {
            case .timedOut: throw GeminiFailure.timeout
            case .cancelled: throw GeminiFailure.cancelled
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
                 .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                throw GeminiFailure.offline
            default: throw GeminiFailure.service
            }
        } catch {
            throw GeminiFailure.audio
        }
    }
}
