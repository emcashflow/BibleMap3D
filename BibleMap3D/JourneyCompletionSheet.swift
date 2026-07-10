//
//  JourneyCompletionSheet.swift
//  BibleMap3D
//
//  Shown when a guided journey reaches its final checkpoint.
//

import SwiftUI

struct JourneyCompletionSheet: View {
    let journey: BiblicalJourney
    let onReplay: () -> Void
    let onNextJourney: (BiblicalJourney) -> Void
    let onDismiss: () -> Void

    private var suggestedNext: BiblicalJourney? {
        let all = JourneyDataProvider.allJourneys
        guard let currentIndex = all.firstIndex(where: { $0.id == journey.id }) else { return nil }
        let remaining = all.dropFirst(currentIndex + 1)
        return remaining.first ?? all.first(where: { $0.id != journey.id })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    header
                    statsCard
                    actions
                }
                .padding(AppSpacing.md)
            }
            .navigationTitle("Journey Complete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { onDismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("You made it", systemImage: "checkmark.seal.fill")
                .font(.headline.weight(.bold))
                .foregroundStyle(.orange)

            Text(journey.title)
                .font(.title3.weight(.semibold))

            Text(journey.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Your pilgrimage")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            HStack {
                statBlock(value: "\(journey.checkpointCount)", label: "Stops")
                statBlock(value: journey.formattedYearSpan ?? "—", label: "Timeline")
                statBlock(value: journey.category, label: "Era")
            }
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private func statBlock(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        VStack(spacing: AppSpacing.sm) {
            Button(action: onReplay) {
                Label("Replay Journey", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)

            if let next = suggestedNext {
                Button {
                    onNextJourney(next)
                } label: {
                    VStack(spacing: 4) {
                        Text("Continue to")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(next.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.sm)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

#Preview {
    JourneyCompletionSheet(
        journey: JourneyDataProvider.exodusJourney,
        onReplay: {},
        onNextJourney: { _ in },
        onDismiss: {}
    )
}
