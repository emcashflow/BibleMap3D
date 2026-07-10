//
//  AppPreferences.swift
//  BibleMap3D
//
//  Onboarding and app-wide defaults.
//

import Foundation
import Observation

@MainActor
@Observable
final class AppPreferences {
    static let shared = AppPreferences()

    private enum Key {
        static let hasCompletedOnboarding = "app.hasCompletedOnboarding"
        static let narrationEnabledByDefault = "app.narrationEnabledByDefault"
        static let handsFreeJourneys = "app.handsFreeJourneys"
        static let ancientBordersEnabled = "app.ancientBordersEnabled"
    }

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Key.hasCompletedOnboarding) }
    }

    var narrationEnabledByDefault: Bool {
        didSet { defaults.set(narrationEnabledByDefault, forKey: Key.narrationEnabledByDefault) }
    }

    var handsFreeJourneys: Bool {
        didSet { defaults.set(handsFreeJourneys, forKey: Key.handsFreeJourneys) }
    }

    var ancientBordersEnabled: Bool {
        didSet { defaults.set(ancientBordersEnabled, forKey: Key.ancientBordersEnabled) }
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasCompletedOnboarding = defaults.bool(forKey: Key.hasCompletedOnboarding)
        narrationEnabledByDefault = defaults.object(forKey: Key.narrationEnabledByDefault) as? Bool ?? true
        handsFreeJourneys = defaults.object(forKey: Key.handsFreeJourneys) as? Bool ?? true
        ancientBordersEnabled = defaults.bool(forKey: Key.ancientBordersEnabled)
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
    }
}
