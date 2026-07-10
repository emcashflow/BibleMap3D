//
//  BundledJourneyNarration.swift
//  BibleMap3D
//
//  Pre-generated OpenAI narration clips shipped in the app bundle.
//

import Foundation

enum BundledJourneyNarration {
  static let voiceLabel = "Narrator · Onyx"

    static func url(journeyID: String, checkpointIndex: Int) -> URL? {
        Bundle.main.url(
            forResource: "\(checkpointIndex)",
            withExtension: "mp3",
            subdirectory: "JourneyNarration/\(journeyID)"
        )
    }

    static func hasClip(journeyID: String, checkpointIndex: Int) -> Bool {
        url(journeyID: journeyID, checkpointIndex: checkpointIndex) != nil
    }
}
