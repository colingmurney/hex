import Foundation
import Security

/// Only the selected model ID goes into App Group preferences. Unknown values stay local.
nonisolated enum KeyboardTranscriptionModel: String, CaseIterable {
    case local
    case gemini = "gemini-transcribe-1"

    private static let preference = "personal.directKeyboard.model"

    static var current: Self {
        read(from: KeyboardBridge.sharedDefaults)
    }

    static func read(from defaults: UserDefaults?) -> Self {
        Self(rawValue: defaults?.string(forKey: preference) ?? "") ?? .local
    }

    /// Require opt-in both when recording started and when the user finished it.
    func shouldUpload(finishedByUser: Bool, interrupted: Bool, selected: Self) -> Bool {
        self == .gemini && selected == .gemini && finishedByUser && !interrupted
    }

    func save() throws {
        guard let defaults = KeyboardBridge.sharedDefaults else { throw GeminiFailure.keychain }
        defaults.set(rawValue, forKey: Self.preference)
    }
}

nonisolated enum GeminiCredential {
    // iOS includes entitled App Groups in the list of valid Keychain access groups.
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: KeyboardBridge.appGroup,
            kSecAttrService as String: "hex.personal.transcription",
            kSecAttrAccount as String: "gemini"
        ]
    }

    static func read() throws -> String {
        var attributes = query
        attributes[kSecReturnData as String] = true
        attributes[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &item)
        if status == errSecItemNotFound { throw GeminiFailure.missingKey }
        guard status == errSecSuccess, let data = item as? Data,
              let value = String(data: data, encoding: .utf8), !value.isEmpty else {
            throw GeminiFailure.keychain
        }
        return value
    }

    static func write(_ key: String) throws {
        let values: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw GeminiFailure.keychain }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw GeminiFailure.keychain }
    }
}
