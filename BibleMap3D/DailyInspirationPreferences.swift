//
//  DailyInspirationPreferences.swift
//  BibleMap3D
//
//  User settings for daily verse notifications.
//

import Foundation
import Observation

@MainActor
@Observable
final class DailyInspirationPreferences {
    static let shared = DailyInspirationPreferences()

    private enum Key {
        static let isEnabled = "dailyInspiration.isEnabled"
        static let hour = "dailyInspiration.hour"
        static let minute = "dailyInspiration.minute"
        static let hasPrompted = "dailyInspiration.hasPrompted"
    }

    var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Key.isEnabled) }
    }

    var hour: Int {
        didSet { defaults.set(hour, forKey: Key.hour) }
    }

    var minute: Int {
        didSet { defaults.set(minute, forKey: Key.minute) }
    }

    var hasPromptedForPermission: Bool {
        didSet { defaults.set(hasPromptedForPermission, forKey: Key.hasPrompted) }
    }

    var scheduledTimeLabel: String {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: Key.isEnabled)
        hour = defaults.object(forKey: Key.hour) as? Int ?? 11
        minute = defaults.object(forKey: Key.minute) as? Int ?? 11
        hasPromptedForPermission = defaults.bool(forKey: Key.hasPrompted)
    }
}
