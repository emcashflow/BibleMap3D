//
//  NarrationPreferences.swift
//  BibleMap3D
//
//  Journey narration engine selection and OpenAI voice settings.
//

import Foundation
import Observation
import Security

enum NarrationEngine: String, CaseIterable, Identifiable {
    case system
    case openAI

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "On-Device"
        case .openAI: return "Natural (OpenAI)"
        }
    }

    var subtitle: String {
        switch self {
        case .system:
            return "Free, works offline. Quality depends on voices installed in iOS Settings."
        case .openAI:
            return "Human-like HD speech via developer API key. Bundled narration is used automatically when available."
        }
    }
}

enum OpenAINarrationVoice: String, CaseIterable, Identifiable {
    case onyx
    case nova
    case shimmer
    case alloy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onyx: return "Onyx — deep documentary"
        case .nova: return "Nova — warm narrator"
        case .shimmer: return "Shimmer — clear storyteller"
        case .alloy: return "Alloy — neutral guide"
        }
    }
}

@MainActor
@Observable
final class NarrationPreferences {
    static let shared = NarrationPreferences()

    private enum Key {
        static let engine = "narration.engine"
        static let openAIVoice = "narration.openai.voice"
        static let keychainService = "com.elliot.BibleMap3D.narration"
        static let keychainAccount = "openai-api-key"
    }

    var engine: NarrationEngine {
        didSet { defaults.set(engine.rawValue, forKey: Key.engine) }
    }

    var openAIVoice: OpenAINarrationVoice {
        didSet { defaults.set(openAIVoice.rawValue, forKey: Key.openAIVoice) }
    }

    var openAIAPIKey: String {
        get { KeychainHelper.read(service: Key.keychainService, account: Key.keychainAccount) ?? "" }
        set {
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                KeychainHelper.delete(service: Key.keychainService, account: Key.keychainAccount)
            } else {
                KeychainHelper.save(newValue, service: Key.keychainService, account: Key.keychainAccount)
            }
        }
    }

    var hasOpenAIKey: Bool {
        !openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let engineRaw = defaults.string(forKey: Key.engine) ?? NarrationEngine.system.rawValue
        engine = NarrationEngine(rawValue: engineRaw) ?? .system

        let voiceRaw = defaults.string(forKey: Key.openAIVoice) ?? OpenAINarrationVoice.onyx.rawValue
        openAIVoice = OpenAINarrationVoice(rawValue: voiceRaw) ?? .onyx

        migrateAPIKeyFromUserDefaultsIfNeeded()
    }

    private func migrateAPIKeyFromUserDefaultsIfNeeded() {
        let legacyKey = "narration.openai.apiKey"
        guard let legacy = defaults.string(forKey: legacyKey),
              !legacy.isEmpty,
              !hasOpenAIKey else { return }
        openAIAPIKey = legacy
        defaults.removeObject(forKey: legacyKey)
    }
}

// MARK: - Keychain

private enum KeychainHelper {
    static func save(_ value: String, service: String, account: String) {
        let data = Data(value.utf8)
        delete(service: service, account: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    static func delete(service: String, account: String) {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ] as CFDictionary)
    }
}
