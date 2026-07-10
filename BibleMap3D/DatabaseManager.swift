//
//  DatabaseManager.swift
//  BibleMap3D
//
//  Loads bundled biblical geography data from local JSON.
//

import Foundation
import Observation
import CoreLocation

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
    private(set) var isLoading = false

    private var locationSearchFields: [UUID: [String]] = [:]

    private let filename = "sample_biblical_data"
    private let fileExtension = "json"
    private var loadTask: Task<Void, Never>?

    private init() {}

    /// Loads `sample_biblical_data.json` from the app bundle.
    func loadIfNeeded() {
        guard !isLoaded, loadTask == nil else { return }
        loadTask = Task { await loadInBackground() }
    }

    /// Awaitable load for launch bootstrap.
    func loadIfNeeded() async {
        if isLoaded { return }
        if let loadTask {
            await loadTask.value
            return
        }
        let task = Task { await loadInBackground() }
        loadTask = task
        await task.value
    }

    func load() {
        loadIfNeeded()
    }

    private func loadInBackground() async {
        guard !isLoaded else { return }
        isLoading = true

        let result: Result<[BiblicalLocation], DatabaseError> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try Self.decodeLocationsFromBundle(filename: "sample_biblical_data", fileExtension: "json"))
            } catch let error as DatabaseError {
                return .failure(error)
            } catch {
                return .failure(.decodingFailed(error))
            }
        }.value

        let searchFields: [UUID: [String]]
        switch result {
        case .success(let decoded):
            searchFields = Self.makeSearchFields(for: decoded)
        case .failure:
            searchFields = [:]
        }

        switch result {
        case .success(let decoded):
            locations = decoded
            locationSearchFields = searchFields
            linkedScriptureReferences = decoded.flatMap(\.scriptureReferences)
            loadError = nil
            isLoaded = true
        case .failure(let error):
            loadError = error
            locations = []
            locationSearchFields = [:]
            linkedScriptureReferences = []
            isLoaded = false
        }

        isLoading = false
        loadTask = nil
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

    func location(id: UUID) -> BiblicalLocation? {
        locations.first { $0.id == id }
    }

    /// Returns whether a passage is linked to any known biblical site.
    func isLinkedToMap(_ reference: ScriptureReference) -> Bool {
        location(matching: reference) != nil
    }

    /// All scripture references across every loaded location.
    func allScriptureReferences() -> [ScriptureReference] {
        linkedScriptureReferences
    }

    /// Ranked search across names, aliases, notes, and alternative site labels.
    func searchLocations(matching query: String, limit: Int = 12) -> [BiblicalLocation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        let needle = trimmed.lowercased()
        let tokens = needle.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.count >= 2 }

        let ranked = locations.compactMap { location -> (BiblicalLocation, Int)? in
            let score = locationSearchScore(location, needle: needle, tokens: tokens)
            guard score > 0 else { return nil }
            return (location, score)
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.name.localizedCaseInsensitiveCompare(rhs.0.name) == .orderedAscending
        }

        return Array(ranked.prefix(limit).map(\.0))
    }

    private func locationSearchScore(
        _ location: BiblicalLocation,
        needle: String,
        tokens: [String]
    ) -> Int {
        var best = 0

        for field in locationSearchFields[location.id] ?? [] {
            let haystack = field.lowercased()
            guard !haystack.isEmpty else { continue }

            if haystack == needle {
                best = max(best, 100)
            } else if haystack.hasPrefix(needle) {
                best = max(best, 90)
            } else if haystack.contains(needle) {
                best = max(best, 75)
            }

            for token in tokens {
                if haystack.contains(token) {
                    best = max(best, token == needle ? 95 : 60)
                }
            }
        }

        return best
    }

    /// Other active sites within `radiusKilometers` of the given location.
    func nearbyLocations(
        to location: BiblicalLocation,
        year: Int,
        radiusKilometers: Double = 75,
        limit: Int = 6
    ) -> [BiblicalLocation] {
        let origin = CLLocation(latitude: location.latitude, longitude: location.longitude)
        let maxMeters = radiusKilometers * 1_000

        return locations
            .filter { $0.id != location.id && $0.isActive(in: year) }
            .compactMap { candidate -> (BiblicalLocation, CLLocationDistance)? in
                let distance = origin.distance(
                    from: CLLocation(latitude: candidate.latitude, longitude: candidate.longitude)
                )
                guard distance <= maxMeters else { return nil }
                return (candidate, distance)
            }
            .sorted { $0.1 < $1.1 }
            .prefix(limit)
            .map(\.0)
    }

    /// Sites referenced in the same book/chapter as this location's scriptures.
    func locationsSharingScripture(with location: BiblicalLocation, limit: Int = 4) -> [BiblicalLocation] {
        let chapterKeys = Set(
            location.scriptureReferences.map { "\($0.book)|\($0.chapter)" }
        )
        guard !chapterKeys.isEmpty else { return [] }

        return locations
            .filter { $0.id != location.id }
            .filter { candidate in
                candidate.scriptureReferences.contains { reference in
                    chapterKeys.contains("\(reference.book)|\(reference.chapter)")
                }
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Nearby sites plus same-chapter links, de-duplicated and ordered nearest-first.
    func relatedLocations(to location: BiblicalLocation, year: Int, limit: Int = 6) -> [BiblicalLocation] {
        var seen = Set<UUID>()
        var results: [BiblicalLocation] = []

        for candidate in nearbyLocations(to: location, year: year, limit: limit) {
            guard seen.insert(candidate.id).inserted else { continue }
            results.append(candidate)
        }

        for candidate in locationsSharingScripture(with: location, limit: limit) where results.count < limit {
            guard seen.insert(candidate.id).inserted else { continue }
            results.append(candidate)
        }

        return Array(results.prefix(limit))
    }

    private func loadLocationsFromBundle() throws -> [BiblicalLocation] {
        try Self.decodeLocationsFromBundle(filename: filename, fileExtension: fileExtension)
    }

    nonisolated private static func makeSearchFields(for locations: [BiblicalLocation]) -> [UUID: [String]] {
        Dictionary(uniqueKeysWithValues: locations.map { ($0.id, searchFields(for: $0)) })
    }

    nonisolated private static func searchFields(for location: BiblicalLocation) -> [String] {
        var fields = [location.name, location.localizedName]
        if let searchAliases = location.searchAliases {
            fields.append(contentsOf: searchAliases)
        }
        if let debatedNote = location.debatedNote {
            fields.append(debatedNote)
        }
        if let alternativeLocations = location.alternativeLocations {
            fields.append(contentsOf: alternativeLocations.map(\.name))
        }
        return fields
    }

    nonisolated private static func decodeLocationsFromBundle(
        filename: String,
        fileExtension: String
    ) throws -> [BiblicalLocation] {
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
