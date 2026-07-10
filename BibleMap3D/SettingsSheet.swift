//
//  SettingsSheet.swift
//  BibleMap3D
//
//  Subscription status, restore, notifications, and journey defaults.
//

import SwiftUI

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var premium: PremiumAccessController
    @Bindable private var appPreferences = AppPreferences.shared
    @Bindable private var dailyPreferences = DailyInspirationPreferences.shared

    @State private var showingPaywall = false
    @State private var showingDailyInspiration = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    premiumSection
                    journeySection
                    notificationsSection
                    aboutSection
                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(AppSpacing.md)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingPaywall) {
            SubscriptionPaywallView(premium: premium)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingDailyInspiration) {
            DailyInspirationSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var premiumSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Premium")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(premium.hasFullAccess ? "Explorer Pass Active" : "Free Plan")
                        .font(.subheadline.weight(.semibold))
                    if let label = premium.trialStatusLabel {
                        Text(label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !premium.hasPremiumExplorerPass {
                    Button("Upgrade") { showingPaywall = true }
                        .font(.caption.weight(.bold))
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                }
            }

            if !premium.hasPremiumExplorerPass {
                Button("Restore Purchases") {
                    Task { await restore() }
                }
                .font(.caption.weight(.semibold))
            }
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var journeySection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Journeys")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            Toggle(isOn: $appPreferences.narrationEnabledByDefault) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Narration On by Default")
                    Text("Play bundled voice at each stop when a journey starts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(.orange)

            Toggle(isOn: $appPreferences.handsFreeJourneys) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hands-Free Mode")
                    Text("Automatically fly to the next stop after narration ends.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(.orange)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Daily Inspiration")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            Button {
                showingDailyInspiration = true
            } label: {
                HStack {
                    Label("Verse Notifications", systemImage: "bell.fill")
                    Spacer()
                    Text(dailyPreferences.isEnabled ? dailyPreferences.scheduledTimeLabel : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("BibleMap3D")
                .font(.subheadline.weight(.semibold))
            Text("World English Bible · 27 guided journeys · Historical map layers")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private func restore() async {
        do {
            try await premium.restorePurchases()
            statusMessage = premium.hasFullAccess
                ? "Purchases restored."
                : "No active subscription found."
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}

#Preview {
    SettingsSheet(premium: PremiumAccessController.shared)
}
