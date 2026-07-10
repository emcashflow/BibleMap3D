//
//  DailyInspirationSheet.swift
//  BibleMap3D
//
//  Enable daily inspirational verse notifications.
//

import SwiftUI

struct DailyInspirationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var preferences = DailyInspirationPreferences.shared

    @State private var isEnabled: Bool
    @State private var notificationTime: Date
    @State private var statusMessage: String?
    @State private var permissionDenied = false

    init() {
        let prefs = DailyInspirationPreferences.shared
        _isEnabled = State(initialValue: prefs.isEnabled)
        var components = DateComponents()
        components.hour = prefs.hour
        components.minute = prefs.minute
        _notificationTime = State(
            initialValue: Calendar.current.date(from: components) ?? Date()
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    headerCard
                    toggleSection
                    if isEnabled {
                        timeSection
                        previewSection
                    }
                    if permissionDenied {
                        permissionHelp
                    }
                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(AppSpacing.md)
            }
            .navigationTitle("Daily Inspiration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("360 Scripture Reminders", systemImage: "sun.max.fill")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Receive one inspirational Bible verse each day — a full year of encouragement with variety.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var toggleSection: some View {
        Toggle(isOn: $isEnabled) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily Notifications")
                    .font(.subheadline.weight(.semibold))
                Text("One verse per day at your chosen time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.orange)
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
        .onChange(of: isEnabled) { _, enabled in
            Task { await applyEnabled(enabled) }
        }
    }

    private var timeSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Delivery Time")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            DatePicker(
                "Time",
                selection: $notificationTime,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .onChange(of: notificationTime) { _, newValue in
                Task { await applyTime(newValue) }
            }
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Today's Verse")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if let quote = DailyQuoteStore.quote() {
                Text(quote.citation)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.orange)
                Text(quote.text)
                    .font(.body)
                    .foregroundStyle(.primary)

                ShareLink(
                    item: "\(quote.citation)\n\n\(quote.text)",
                    subject: Text("Daily Inspiration"),
                    message: Text("From BibleMap3D")
                ) {
                    Label("Share Verse", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                .padding(.top, AppSpacing.xs)
            } else {
                Text("Quotes are loading…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var permissionHelp: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Notifications are disabled for BibleMap3D.")
                .font(.caption.weight(.semibold))
            Text("Open Settings → BibleMap3D → Notifications and allow alerts.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private func applyEnabled(_ enabled: Bool) async {
        permissionDenied = false
        let success = await DailyQuoteNotificationService.shared.setEnabled(enabled)
        if enabled, !success {
            isEnabled = false
            permissionDenied = true
            statusMessage = "Turn on notifications in Settings to receive daily verses."
        } else {
            statusMessage = enabled ? "Scheduled at \(preferences.scheduledTimeLabel)." : "Daily inspiration paused."
        }
    }

    private func applyTime(_ date: Date) async {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        preferences.hour = parts.hour ?? 11
        preferences.minute = parts.minute ?? 11
        guard preferences.isEnabled else { return }
        await DailyQuoteNotificationService.shared.refreshSchedule()
        statusMessage = "Updated to \(preferences.scheduledTimeLabel)."
    }
}

#Preview {
    DailyInspirationSheet()
}
