//
//  PremiumAccess.swift
//  BibleMap3D
//
//  Premium Explorer Pass — StoreKit 2 entitlements with optional local trial.
//

import Foundation
import Observation

enum PremiumFeature: String, CaseIterable, Identifiable {
    case guidedJourneys
    case historicalLayers
    case alternativeSites
    case locationStudyNotes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .guidedJourneys: return "Guided Story Journeys"
        case .historicalLayers: return "Ancient Borders & Empires"
        case .alternativeSites: return "Alternative Site Proposals"
        case .locationStudyNotes: return "Location Study Notes"
        }
    }

    var subtitle: String {
        switch self {
        case .guidedJourneys:
            return "Unlock every cinematic journey — Exodus and Galilee are free to sample."
        case .historicalLayers:
            return "Toggle empire polygons and ancient borders over the satellite map."
        case .alternativeSites:
            return "Compare debated coordinates and scholarly proposals on the map."
        case .locationStudyNotes:
            return "Full verse context and related places for every biblical site."
        }
    }

    var icon: String {
        switch self {
        case .guidedJourneys: return "point.topleft.down.to.point.bottomright.curvepath"
        case .historicalLayers: return "map.fill"
        case .alternativeSites: return "map"
        case .locationStudyNotes: return "text.book.closed.fill"
        }
    }
}

/// Journeys available without a paid plan — defined in one place.
enum FreemiumJourneys {
    static let freeJourneyIDs: Set<String> = [
        "exodus",
        "jesus-galilee"
    ]

    static func isFreeJourney(id: String) -> Bool {
        freeJourneyIDs.contains(id)
    }
}

enum PremiumPlan: String, CaseIterable, Identifiable {
    case monthly
    case yearly
    case lifetime

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .monthly: return "com.elliot.BibleMap3D.Premium-Monthly"
        case .yearly: return "com.elliot.BibleMap3D.Premium-Yearly"
        case .lifetime: return "com.elliot.BibleMap3D.Premium-Lifetime"
        }
    }

    var title: String {
        switch self {
        case .monthly: return "Monthly"
        case .yearly: return "Yearly"
        case .lifetime: return "Lifetime"
        }
    }

    var priceLabel: String {
        switch self {
        case .monthly: return "$4.99 / mo"
        case .yearly: return "$29.99 / yr"
        case .lifetime: return "$74.99 forever"
        }
    }

    var includesFreeTrial: Bool {
        switch self {
        case .monthly, .yearly: return true
        case .lifetime: return false
        }
    }

    var savingsNote: String? {
        switch self {
        case .monthly: return nil
        case .yearly: return "Save 50% vs monthly"
        case .lifetime: return "Best value"
        }
    }
}

enum PremiumTrial {
    static let durationDays = 7
}

@MainActor
@Observable
final class PremiumAccessController {
    static let shared = PremiumAccessController()

    private enum StorageKey {
        static let trialStart = "premium.trialStart"
    }

    private(set) var hasPremiumExplorerPass: Bool = false
    private(set) var trialStartDate: Date?
    var storeProductsLoaded: Bool { !store.products.isEmpty }

    var storeStatusMessage: String? {
        if storeProductsLoaded {
            return "\(store.products.count) App Store products loaded"
        }
        return store.lastLoadError
    }

    private let defaults: UserDefaults
    private let store = StoreKitService.shared

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadPersistedTrial()
        store.startListeningForTransactions()
    }

    var hasFullAccess: Bool {
        hasPremiumExplorerPass || isInFreeTrial
    }

    var isInFreeTrial: Bool {
        guard !hasPremiumExplorerPass, let trialStartDate else { return false }
        return Date() < trialEndDate(from: trialStartDate)
    }

    var hasStartedTrial: Bool {
        trialStartDate != nil
    }

    var trialDaysRemaining: Int {
        guard isInFreeTrial, let trialStartDate else { return 0 }
        let end = trialEndDate(from: trialStartDate)
        let remaining = Calendar.current.dateComponents([.day], from: Date(), to: end).day ?? 0
        return max(remaining + 1, 1)
    }

    var trialStatusLabel: String? {
        if isInFreeTrial {
            return "\(trialDaysRemaining) day\(trialDaysRemaining == 1 ? "" : "s") left in your free trial"
        }
        if hasStartedTrial, !hasPremiumExplorerPass {
            return "Your 7-day trial has ended"
        }
        return nil
    }

    var shouldShowTrialBanner: Bool {
        isInFreeTrial && !hasPremiumExplorerPass
    }

    func canAccess(_ feature: PremiumFeature) -> Bool {
        hasFullAccess
    }

    func canAccessJourney(id: String) -> Bool {
        hasFullAccess || FreemiumJourneys.isFreeJourney(id: id)
    }

    func displayPrice(for plan: PremiumPlan) -> String {
        plan.displayPrice(using: store)
    }

    func refreshEntitlements() async {
        await store.loadProducts()
        hasPremiumExplorerPass = await store.hasActivePremiumEntitlement()
        loadPersistedTrial()
    }

    func startFreeTrial() {
        guard !hasPremiumExplorerPass, trialStartDate == nil else { return }
        trialStartDate = Date()
        defaults.set(trialStartDate, forKey: StorageKey.trialStart)
    }

    func purchase(plan: PremiumPlan) async throws {
        let entitled = try await store.purchase(plan: plan)
        hasPremiumExplorerPass = entitled
        if entitled, plan.includesFreeTrial, trialStartDate == nil {
            startFreeTrial()
        }
    }

    func restorePurchases() async throws {
        hasPremiumExplorerPass = try await store.restorePurchases()
    }

    #if DEBUG
    func setPremiumForPreview(_ enabled: Bool) {
        hasPremiumExplorerPass = enabled
    }
    #endif

    private func trialEndDate(from start: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: PremiumTrial.durationDays, to: start) ?? start
    }

    private func loadPersistedTrial() {
        trialStartDate = defaults.object(forKey: StorageKey.trialStart) as? Date
    }
}
