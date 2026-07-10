//
//  SubscriptionPaywallView.swift
//  BibleMap3D
//
//  Premium Explorer Pass — frosted, calm upgrade surface.
//

import SwiftUI

struct SubscriptionPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var premium: PremiumAccessController

    @State private var selectedPlan: PremiumPlan = .monthly
    @State private var isPurchasing = false
    @State private var statusMessage: String?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.1, blue: 0.16),
                    Color(red: 0.16, green: 0.1, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VisualEffectBlur(style: .systemUltraThinMaterialDark)
                .ignoresSafeArea()
                .opacity(0.55)

            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: AppSpacing.sm) {
                        header
                        trialBanner
                        featureList
                        planPicker
                        storeKitStatus
                    }
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.sm)
                }

                stickyFooter
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await premium.refreshEntitlements()
        }
    }

    private var header: some View {
        VStack(spacing: AppSpacing.xs) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Image(systemName: "globe.europe.africa.fill")
                .font(.system(size: 32))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.orange, .yellow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Text("Premium Explorer Pass")
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)

            Text("7 days free, then choose your plan.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(AppSpacing.sm)
        .frostedPanel(cornerRadius: 16, material: .systemThinMaterialDark, strokeOpacity: 0.24)
    }

    @ViewBuilder
    private var trialBanner: some View {
        if let status = premium.trialStatusLabel {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: premium.isInFreeTrial ? "gift.fill" : "clock.badge.exclamationmark")
                    .foregroundStyle(.orange)
                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .frostedPanel(cornerRadius: 10, material: .systemUltraThinMaterialDark)
        }
    }

    private var featureList: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            ForEach(PremiumFeature.allCases) { feature in
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: feature.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .frame(width: 20)

                    Text(feature.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(AppSpacing.sm)
        .frostedPanel(cornerRadius: 14, material: .systemUltraThinMaterialDark)
    }

    private var planPicker: some View {
        VStack(spacing: AppSpacing.xxs) {
            ForEach(PremiumPlan.allCases) { plan in
                Button {
                    withAnimation(AppMotion.snapSpring) {
                        selectedPlan = plan
                    }
                } label: {
                    HStack(alignment: .center, spacing: AppSpacing.xs) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(plan.title)
                                    .font(.caption.weight(.semibold))

                                if plan.includesFreeTrial, !premium.hasStartedTrial {
                                    Text("7-day trial")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.14), in: Capsule())
                                }
                            }

                            Text(premium.displayPrice(for: plan))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if let savings = plan.savingsNote {
                            Text(savings)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }

                        Image(systemName: selectedPlan == plan ? "checkmark.circle.fill" : "circle")
                            .font(.body)
                            .foregroundStyle(selectedPlan == plan ? .orange : .secondary)
                    }
                    .padding(.horizontal, AppSpacing.sm)
                    .padding(.vertical, AppSpacing.xs)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(selectedPlan == plan ? Color.orange.opacity(0.12) : Color.white.opacity(0.05))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        selectedPlan == plan ? Color.orange.opacity(0.45) : Color.white.opacity(0.12),
                                        lineWidth: selectedPlan == plan ? 1.2 : 0.5
                                    )
                            }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(AppSpacing.sm)
        .frostedPanel(cornerRadius: 14, material: .systemUltraThinMaterialDark)
    }

    @ViewBuilder
    private var storeKitStatus: some View {
        if !premium.storeProductsLoaded, let message = premium.storeStatusMessage {
            VStack(alignment: .leading, spacing: 2) {
                Text("StoreKit products not loaded")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("Simulator: Scheme → Run → Options → StoreKit Configuration → Products.storekit")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(AppSpacing.xs)
            .frostedPanel(cornerRadius: 10, material: .systemUltraThinMaterialDark)
        }
    }

    private var stickyFooter: some View {
        VStack(spacing: AppSpacing.xs) {
            Button {
                Task { await purchaseSelectedPlan() }
            } label: {
                Group {
                    if isPurchasing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text(primaryActionTitle)
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.sm)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(isPurchasing)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            HStack(spacing: AppSpacing.md) {
                Button("Restore Purchases") {
                    Task { await restore() }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .disabled(isPurchasing)
            }

            Text("Free trial includes full access for 7 days. Subscriptions renew automatically unless canceled at least 24 hours before the trial or billing period ends. Manage in Settings › Apple ID › Subscriptions.")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.sm)
        .background {
            VisualEffectBlur(style: .systemUltraThinMaterialDark)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Divider().opacity(0.2)
                }
        }
    }

    private var primaryActionTitle: String {
        switch selectedPlan {
        case .lifetime:
            return "Unlock Forever — \(premium.displayPrice(for: .lifetime))"
        case .monthly, .yearly:
            if !premium.hasStartedTrial {
                return "Start 7-Day Free Trial"
            }
            return "Subscribe — \(premium.displayPrice(for: selectedPlan))"
        }
    }

    private func purchaseSelectedPlan() async {
        isPurchasing = true
        defer { isPurchasing = false }

        if selectedPlan.includesFreeTrial, !premium.hasStartedTrial {
            premium.startFreeTrial()
            statusMessage = "Your 7-day trial has begun. Enjoy every journey."
            try? await Task.sleep(for: .milliseconds(700))
            dismiss()
            return
        }

        do {
            try await premium.purchase(plan: selectedPlan)
            statusMessage = "Welcome, Explorer. Premium features are now unlocked."
            try? await Task.sleep(for: .milliseconds(700))
            dismiss()
        } catch StoreKitServiceError.purchaseCancelled {
            statusMessage = nil
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func restore() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await premium.restorePurchases()
            statusMessage = premium.hasFullAccess
                ? "Restored Premium Explorer Pass."
                : "No active subscription found for this Apple ID."
            if premium.hasFullAccess {
                try? await Task.sleep(for: .milliseconds(500))
                dismiss()
            }
        } catch {
            statusMessage = "Restore failed. Please try again."
        }
    }
}

#Preview {
    SubscriptionPaywallView(premium: PremiumAccessController.shared)
}
