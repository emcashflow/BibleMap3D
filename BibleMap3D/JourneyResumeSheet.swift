//
//  JourneyResumeSheet.swift
//  BibleMap3D
//
//  Offer to resume a journey from the last saved checkpoint.
//

import SwiftUI

struct JourneyResumeSheet: View {
    let journey: BiblicalJourney
    let checkpointIndex: Int
    let onResume: () -> Void
    let onRestart: () -> Void

    private var checkpointName: String {
        guard checkpointIndex < journey.checkpoints.count else { return "Checkpoint \(checkpointIndex + 1)" }
        return journey.checkpoints[checkpointIndex].name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text("Resume Journey?")
                    .font(.title3.weight(.bold))
                Text("You left **\(journey.title)** at stop \(checkpointIndex + 1): \(checkpointName).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button(action: onResume) {
                Text("Resume at Stop \(checkpointIndex + 1)")
                    .font(.headline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.sm)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)

            Button("Start Over", action: onRestart)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .padding(AppSpacing.lg)
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    JourneyResumeSheet(
        journey: JourneyDataProvider.exodusJourney,
        checkpointIndex: 2,
        onResume: {},
        onRestart: {}
    )
}
