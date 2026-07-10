//
//  FavoriteLocationsStore.swift
//  BibleMap3D
//
//  Persists starred biblical locations for quick return visits.
//

import Foundation
import Observation

@MainActor
@Observable
final class FavoriteLocationsStore {
    static let shared = FavoriteLocationsStore()

    private(set) var favoriteLocationIDs: [UUID] = []

    private let defaultsKey = "favorite.locationIDs"

    private init() {
        load()
    }

    var count: Int { favoriteLocationIDs.count }

    func isFavorite(_ location: BiblicalLocation) -> Bool {
        favoriteLocationIDs.contains(location.id)
    }

    func isFavorite(id: UUID) -> Bool {
        favoriteLocationIDs.contains(id)
    }

    @discardableResult
    func toggle(_ location: BiblicalLocation) -> Bool {
        let isNowFavorite: Bool
        if let index = favoriteLocationIDs.firstIndex(of: location.id) {
            favoriteLocationIDs.remove(at: index)
            isNowFavorite = false
        } else {
            favoriteLocationIDs.insert(location.id, at: 0)
            isNowFavorite = true
        }
        persist()
        return isNowFavorite
    }

    func remove(_ location: BiblicalLocation) {
        guard let index = favoriteLocationIDs.firstIndex(of: location.id) else { return }
        favoriteLocationIDs.remove(at: index)
        persist()
    }

    func locations(from database: DatabaseManager) -> [BiblicalLocation] {
        favoriteLocationIDs.compactMap { id in
            database.location(id: id)
        }
    }

    private func load() {
        guard let rawIDs = UserDefaults.standard.stringArray(forKey: defaultsKey) else {
            favoriteLocationIDs = []
            return
        }
        favoriteLocationIDs = rawIDs.compactMap(UUID.init(uuidString:))
    }

    private func persist() {
        let rawIDs = favoriteLocationIDs.map(\.uuidString)
        UserDefaults.standard.set(rawIDs, forKey: defaultsKey)
    }
}
