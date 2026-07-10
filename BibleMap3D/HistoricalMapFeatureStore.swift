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
    private static var cachedFeaturesStorage: [HistoricalMapFeature]?

    static var allFeatures: [HistoricalMapFeature] {
        if let cachedFeaturesStorage { return cachedFeaturesStorage }
        let loaded = loadFeatures()
        cachedFeaturesStorage = loaded
        return loaded
    }

    static func features(activeAt year: Double, minimumOpacity: CGFloat = 0.08) -> [HistoricalMapFeature] {
        allFeatures.filter { $0.opacity(at: year) > minimumOpacity }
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
