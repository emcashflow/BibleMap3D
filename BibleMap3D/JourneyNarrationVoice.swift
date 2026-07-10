//
//  JourneyNarrationVoice.swift
//  BibleMap3D
//
//  Picks the most natural on-device voice for journey narration.
//  Users can download Enhanced voices in Settings › Accessibility › Spoken Content › Voices.
//

import AVFoundation

enum JourneyNarrationVoice {
    /// Known high-quality voice identifiers, best-first (Premium → Enhanced).
  /// Apple may add voices over time; missing IDs are skipped safely.
    private static let preferredIdentifiers = [
        "com.apple.voice.enhanced.en-US.Alex",
        "com.apple.voice.enhanced.en-GB.Daniel",
        "com.apple.voice.enhanced.en-US.Daniel",
        "com.apple.voice.enhanced.en-GB.Serena",
        "com.apple.voice.enhanced.en-US.Karen",
        "com.apple.voice.enhanced.en-IE.Moira",
        "com.apple.voice.premium.en-US.Ava",
        "com.apple.voice.premium.en-US.Zoe",
        "com.apple.voice.enhanced.en-US.Samantha"
    ]

    private static let preferredNames = [
        "Alex",
        "Daniel",
        "Karen",
        "Moira",
        "Ava",
        "Zoe",
        "Serena",
        "Samantha"
    ]

    private static var cachedVoice: AVSpeechSynthesisVoice?

    /// Clears cached voice — call after changing voice preferences at runtime.
    static func resetVoiceCache() {
        cachedVoice = nil
    }

    static func preferredVoice() -> AVSpeechSynthesisVoice {
        if let cachedVoice { return cachedVoice }

        let resolved = resolveBestVoice()
        cachedVoice = resolved
        return resolved
    }

    static func configuredUtterance(
        for text: String,
        voice: AVSpeechSynthesisVoice? = nil
    ) -> AVSpeechUtterance {
        prepareAudioSession()

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice ?? preferredVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.82
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        utterance.preUtteranceDelay = 0.12
        utterance.postUtteranceDelay = 0.08
        return utterance
    }

    static func prepareAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Voice Resolution

    private static func resolveBestVoice() -> AVSpeechSynthesisVoice {
        for identifier in preferredIdentifiers {
            if let voice = AVSpeechSynthesisVoice(identifier: identifier),
               !isCompactVoice(voice) {
                return voice
            }
        }

        let englishVoices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !isCompactVoice($0) }

        if let premium = selectVoice(from: englishVoices, qualities: [.premium]) {
            return premium
        }
        if let enhanced = selectVoice(from: englishVoices, qualities: [.enhanced]) {
            return enhanced
        }
        if let named = selectVoice(from: englishVoices, qualities: [.premium, .enhanced, .default]) {
            return named
        }

        return AVSpeechSynthesisVoice(language: "en-US")
            ?? AVSpeechSynthesisVoice()
    }

    private static func selectVoice(
        from voices: [AVSpeechSynthesisVoice],
        qualities: [AVSpeechSynthesisVoiceQuality]
    ) -> AVSpeechSynthesisVoice? {
        let pool = voices.filter { qualities.contains($0.quality) }
        guard !pool.isEmpty else { return nil }

        for name in preferredNames {
            if let match = pool.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) {
                return match
            }
        }

        return pool.sorted { rank($0) < rank($1) }.first
    }

    private static func rank(_ voice: AVSpeechSynthesisVoice) -> Int {
        switch voice.quality {
        case .premium: return 0
        case .enhanced: return 1
        default: return 2
        }
    }

    private static func isCompactVoice(_ voice: AVSpeechSynthesisVoice) -> Bool {
        let id = voice.identifier.lowercased()
        return id.contains("compact") || id.contains("ttsbundle.siri")
    }
}
