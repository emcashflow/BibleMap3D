//
//  JourneyNarrationEngine.swift
//  BibleMap3D
//
//  System TTS or OpenAI HD speech for journey checkpoints (cached on disk).
//

import AVFoundation
import Foundation

@MainActor
final class JourneyNarrationEngine: NSObject {
    static let shared = JourneyNarrationEngine()

    private(set) var lastErrorMessage: String?
    private(set) var activeVoiceLabel: String = "On-Device"

    var onPlaybackFinished: (() -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private let preferences = NarrationPreferences.shared

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    func stop() {
        audioPlayer?.stop()
        audioPlayer = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    @discardableResult
    func speak(journeyID: String, checkpointIndex: Int, checkpointID: UUID, text: String) async -> Bool {
        stop()
        lastErrorMessage = nil
        JourneyNarrationVoice.prepareAudioSession()

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if let bundledURL = BundledJourneyNarration.url(
            journeyID: journeyID,
            checkpointIndex: checkpointIndex
        ) {
            return playAudioFile(bundledURL, label: BundledJourneyNarration.voiceLabel)
        }

        switch preferences.engine {
        case .system:
            return speakWithSystem(trimmed)
        case .openAI:
            return await speakWithOpenAI(checkpointID: checkpointID, text: trimmed)
        }
    }

    @discardableResult
    private func playAudioFile(_ url: URL, label: String) -> Bool {
        do {
            JourneyNarrationVoice.prepareAudioSession()
            activeVoiceLabel = label
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            audioPlayer = player
            guard player.play() else {
                lastErrorMessage = "Could not start narration audio."
                return false
            }
            return true
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    private func speakWithSystem(_ text: String) -> Bool {
        let voice = JourneyNarrationVoice.preferredVoice()
        activeVoiceLabel = "On-Device · \(voice.name)"
        let utterance = JourneyNarrationVoice.configuredUtterance(for: text, voice: voice)
        synthesizer.speak(utterance)
        return true
    }

    private func speakWithOpenAI(checkpointID: UUID, text: String) async -> Bool {
        guard preferences.hasOpenAIKey else {
            lastErrorMessage = "Add an OpenAI API key in Narration Settings."
            return speakWithSystem(text)
        }

        activeVoiceLabel = "OpenAI · \(preferences.openAIVoice.rawValue.capitalized)"

        do {
            let fileURL = try await cachedOrFetchAudio(checkpointID: checkpointID, text: text)
            return playAudioFile(
                fileURL,
                label: "OpenAI · \(preferences.openAIVoice.rawValue.capitalized)"
            )
        } catch {
            lastErrorMessage = error.localizedDescription
            return speakWithSystem(text)
        }
    }

    private func notifyPlaybackFinished() {
        onPlaybackFinished?()
    }

    private func cachedOrFetchAudio(checkpointID: UUID, text: String) async throws -> URL {
        let cacheURL = cacheFileURL(checkpointID: checkpointID, text: text)
        if FileManager.default.fileExists(atPath: cacheURL.path) {
            return cacheURL
        }

        let data = try await fetchOpenAIAudio(text: text)
        try FileManager.default.createDirectory(
            at: cacheURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: cacheURL, options: .atomic)
        return cacheURL
    }

    private func cacheFileURL(checkpointID: UUID, text: String) -> URL {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JourneyNarration", isDirectory: true)
        let key = "\(checkpointID.uuidString)-\(preferences.openAIVoice.rawValue)-\(text.hashValue)"
        return folder.appendingPathComponent("\(key).mp3")
    }

    private func fetchOpenAIAudio(text: String) async throws -> Data {
        let apiKey = preferences.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: "https://api.openai.com/v1/audio/speech") else {
            throw NarrationError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: String] = [
            "model": "tts-1-hd",
            "input": text,
            "voice": preferences.openAIVoice.rawValue,
            "response_format": "mp3"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NarrationError.badResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NarrationError.api(message)
        }
        return data
    }
}

extension JourneyNarrationEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.notifyPlaybackFinished()
        }
    }
}

extension JourneyNarrationEngine: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.notifyPlaybackFinished()
        }
    }
}

enum NarrationError: LocalizedError {
    case invalidURL
    case badResponse
    case api(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid OpenAI URL."
        case .badResponse: return "Could not reach OpenAI."
        case .api(let message): return message
        }
    }
}
