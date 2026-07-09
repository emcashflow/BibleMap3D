//
//  DatabaseManager.swift
//  BibleMap3D
//
//  Loads bundled biblical geography data from local JSON.
//

import Foundation
import Observation

enum DatabaseError: LocalizedError {
    case fileNotFound(String)
    case decodingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let filename):
            return "Could not find \(filename) in the app bundle."
        case .decodingFailed(let error):
            return "Failed to decode biblical data: \(error.localizedDescription)"
        }
    }
}

@MainActor
@Observable
final class DatabaseManager {
    static let shared = DatabaseManager()

    private(set) var locations: [BiblicalLocation] = []
    private(set) var linkedScriptureReferences: [ScriptureReference] = []
    private(set) var loadError: DatabaseError?
    private(set) var isLoaded = false

    private let filename = "sample_biblical_data"
    private let fileExtension = "json"

    private init() {}

    /// Loads `sample_biblical_data.json` from the app bundle.
    func loadIfNeeded() {
        guard !isLoaded else { return }
        load()
    }

    func load() {
        do {
            locations = try loadLocationsFromBundle()
            linkedScriptureReferences = locations.flatMap(\.scriptureReferences)
            loadError = nil
            isLoaded = true
        } catch let error as DatabaseError {
            loadError = error
            locations = []
            linkedScriptureReferences = []
            isLoaded = false
        } catch {
            loadError = .decodingFailed(error)
            locations = []
            linkedScriptureReferences = []
            isLoaded = false
        }
    }

    /// Returns locations whose active year range includes the given year.
    func locations(activeIn year: Int) -> [BiblicalLocation] {
        locations.filter { $0.isActive(in: year) }
    }

    /// Finds the first location linked to a scripture passage.
    func location(matching reference: ScriptureReference) -> BiblicalLocation? {
        locations.first { location in
            location.scriptureReferences.contains { $0.matches(reference) }
        }
    }

    /// Returns whether a passage is linked to any known biblical site.
    func isLinkedToMap(_ reference: ScriptureReference) -> Bool {
        location(matching: reference) != nil
    }

    /// All scripture references across every loaded location.
    func allScriptureReferences() -> [ScriptureReference] {
        linkedScriptureReferences
    }

    private func loadLocationsFromBundle() throws -> [BiblicalLocation] {
        guard let url = Bundle.main.url(forResource: filename, withExtension: fileExtension) else {
            throw DatabaseError.fileNotFound("\(filename).\(fileExtension)")
        }

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .useDefaultKeys

        do {
            let store = try decoder.decode(BiblicalDataStore.self, from: data)
            return store.locations
        } catch {
            throw DatabaseError.decodingFailed(error)
        }
    }
}
