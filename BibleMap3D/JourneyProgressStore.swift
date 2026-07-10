//
//  JourneyProgressStore.swift
//  BibleMap3D
//
//  Persists last checkpoint per journey for resume.
//

import Foundation

struct JourneyProgress: Codable, Equatable {
    let journeyID: String
    let checkpointIndex: Int
    let updatedAt: Date
}

@MainActor
enum JourneyProgressStore {
    private static let key = "journey.progress.byID"

    static func progress(for journeyID: String) -> JourneyProgress? {
        allProgress()[journeyID]
    }

    static func save(journeyID: String, checkpointIndex: Int) {
        var all = allProgress()
        all[journeyID] = JourneyProgress(
            journeyID: journeyID,
            checkpointIndex: checkpointIndex,
            updatedAt: Date()
        )
        persist(all)
    }

    static func clear(journeyID: String) {
        var all = allProgress()
        all.removeValue(forKey: journeyID)
        persist(all)
    }

    private static func allProgress() -> [String: JourneyProgress] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: JourneyProgress].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func persist(_ progress: [String: JourneyProgress]) {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
