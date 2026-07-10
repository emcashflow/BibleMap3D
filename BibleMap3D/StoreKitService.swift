//
//  StoreKitService.swift
//  BibleMap3D
//
//  StoreKit 2 product loading, purchases, and entitlement sync.
//

import Foundation
import StoreKit

enum StoreKitServiceError: LocalizedError {
    case productNotFound
    case purchasePending
    case purchaseCancelled
    case unverifiedTransaction

    var errorDescription: String? {
        switch self {
        case .productNotFound: return "This plan is not available right now."
        case .purchasePending: return "Your purchase is pending approval."
        case .purchaseCancelled: return "Purchase cancelled."
        case .unverifiedTransaction: return "Could not verify this purchase."
        }
    }
}

@MainActor
final class StoreKitService {
    static let shared = StoreKitService()

    private(set) var products: [Product] = []
    private(set) var productsByID: [String: Product] = [:]
    private(set) var lastLoadError: String?

    private var updatesTask: Task<Void, Never>?

    private init() {}

    func startListeningForTransactions() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(transactionResult: result)
            }
        }
    }

    func loadProducts() async {
        let ids = Set(PremiumPlan.allCases.map(\.productID))
        do {
            let loaded = try await Product.products(for: ids)
            products = loaded.sorted { lhs, rhs in
                sortOrder(for: lhs.id) < sortOrder(for: rhs.id)
            }
            productsByID = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
            lastLoadError = loaded.isEmpty
                ? "No products returned for: \(ids.sorted().joined(separator: ", "))"
                : nil
        } catch {
            products = []
            productsByID = [:]
            lastLoadError = error.localizedDescription
        }
    }

    func product(for plan: PremiumPlan) -> Product? {
        productsByID[plan.productID]
    }

    func purchase(plan: PremiumPlan) async throws -> Bool {
        guard let product = product(for: plan) else {
            throw StoreKitServiceError.productNotFound
        }

        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await transaction.finish()
            return await hasActivePremiumEntitlement()
        case .userCancelled:
            throw StoreKitServiceError.purchaseCancelled
        case .pending:
            throw StoreKitServiceError.purchasePending
        @unknown default:
            throw StoreKitServiceError.purchaseCancelled
        }
    }

    func restorePurchases() async throws -> Bool {
        try await AppStore.sync()
        return await hasActivePremiumEntitlement()
    }

    func hasActivePremiumEntitlement() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            if PremiumPlan.allCases.map(\.productID).contains(transaction.productID) {
                return true
            }
        }
        return false
    }

    private func handle(transactionResult: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(transactionResult) else { return }
        await transaction.finish()
        await PremiumAccessController.shared.refreshEntitlements()
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):
            return safe
        case .unverified:
            throw StoreKitServiceError.unverifiedTransaction
        }
    }

    private func sortOrder(for productID: String) -> Int {
        switch productID {
        case PremiumPlan.monthly.productID: return 0
        case PremiumPlan.yearly.productID: return 1
        case PremiumPlan.lifetime.productID: return 2
        default: return 99
        }
    }
}

extension PremiumPlan {
    func displayPrice(using store: StoreKitService) -> String {
        store.product(for: self)?.displayPrice ?? priceLabel
    }
}
