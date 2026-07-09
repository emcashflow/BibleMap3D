//
//  HistoricalMapFeatureStore.swift
//  BibleMap3D
//
//  Loads bundled historical vector features from JSON.
//

import Foundation

private struct HistoricalMapFeatureBundle: Codable {
    let version: Int
    let features: [HistoricalMapFeature]
}

enum HistoricalMapFeatureStore {
    private static let cachedFeatures: [HistoricalMapFeature] = loadFeatures()

    static var allFeatures: [HistoricalMapFeature] { cachedFeatures }

    static func features(activeAt year: Double) -> [HistoricalMapFeature] {
        cachedFeatures.filter { $0.opacity(at: year) > 0 }
    }

    private static func loadFeatures() -> [HistoricalMapFeature] {
        guard let url = Bundle.main.url(forResource: "historical_map_features", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(HistoricalMapFeatureBundle.self, from: data) else {
            return []
        }
        return bundle.features
    }
}
