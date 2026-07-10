//
//  ScriptureJourneyOverlay.swift
//  BibleMap3D
//
//  Journey launcher and active journey playback panel.
//

import SwiftUI

// MARK: - Launcher (top bar)

struct ScriptureJourneyLauncher: View {
    @Binding var showingJourneyPicker: Bool
    var maxPickerHeight: CGFloat
    var premium: PremiumAccessController
    var onPremiumRequired: () -> Void
    var onSelectJourney: (BiblicalJourney) -> Void

    private let panelHeaderHeight: CGFloat = 30

    private var scrollMaxHeight: CGFloat {
        let chrome = panelHeaderHeight + AppSpacing.panelPadding * 2 + 10
        return max(100, maxPickerHeight - chrome)
    }

    private var hasLockedJourneys: Bool {
        !premium.hasFullAccess
    }

    var body: some View {
        Button {
            withAnimation(AppMotion.fluidSpring) {
                showingJourneyPicker.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.body.weight(.semibold))

                if hasLockedJourneys {
                    Text("2")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                }
            }
            .foregroundStyle(.primary)
        }
        .chromeIconButton()
        .buttonStyle(.plain)
        .accessibilityLabel(hasLockedJourneys ? "Journeys, 2 free" : "Journeys")
        .overlay(alignment: .topTrailing) {
            if showingJourneyPicker {
                journeyPickerPanel
                    .fixedSize(horizontal: true, vertical: true)
                    .offset(y: 40)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .zIndex(showingJourneyPicker ? 50 : 0)
        .animation(AppMotion.fluidSpring, value: showingJourneyPicker)
    }

    private var journeyPickerPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: 6) {
                Text("Scripture Journeys")
                    .font(AppFont.panelTitle())
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("\(JourneyDataProvider.allJourneys.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, AppSpacing.xs - 2)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.08), in: Capsule())
                    .layoutPriority(1)
            }
            .frame(height: panelHeaderHeight, alignment: .center)

            if hasLockedJourneys {
                Text("Exodus and Galilee are free — unlock all journeys with Premium.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.sm - 2) {
                    ForEach(JourneyDataProvider.journeysByCategory, id: \.category) { section in
                        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                            Text(section.category)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.orange)
                                .textCase(.uppercase)

                            ForEach(section.journeys) { journey in
                                journeyRow(journey)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: scrollMaxHeight)
        }
        .padding(AppSpacing.panelPadding)
        .frame(minWidth: 248, maxWidth: 280)
        .frostedPanel(cornerRadius: 14)
    }

    private func journeyRow(_ journey: BiblicalJourney) -> some View {
        let isLocked = !premium.canAccessJourney(id: journey.id)

        return Button {
            if isLocked {
                onPremiumRequired()
            } else {
                onSelectJourney(journey)
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(journey.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)

                        if journey.isFreeJourney, hasLockedJourneys {
                            Text("FREE")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.green)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.16), in: Capsule())
                        }
                    }

                    HStack(spacing: 6) {
                        Text(journey.subtitle)
                            .lineLimit(1)
                        if let span = journey.formattedYearSpan {
                            Text("·")
                            Text(span)
                                .lineLimit(1)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.sm - 3)
            .padding(.vertical, AppSpacing.chipVertical)
            .background(.white.opacity(isLocked ? 0.04 : 0.06), in: RoundedRectangle(cornerRadius: 10))
            .opacity(isLocked ? 0.75 : 1)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Active Journey Panel (map bottom)

struct JourneyActivePanel: View {
    @Bindable var controller: JourneyPlaybackController
    var onCinematicFlightRequested: (JourneyCinematicFlight) -> Void
    var onScrollToScripture: (ScriptureReference) -> Void
    var onCheckpointScripture: (ScriptureReference) -> Void

    @State private var showingNarrationSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(controller.activeJourney?.title ?? "")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                    Text(controller.progressLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.orange)
                }

                Spacer(minLength: 0)

                Button {
                    showingNarrationSettings = true
                } label: {
                    Image(systemName: "waveform.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Narration voice settings")

                Button {
                    controller.toggleNarration()
                } label: {
                    Image(systemName: controller.isNarrationEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(controller.isNarrationEnabled ? .orange : .secondary)
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(controller.isNarrationEnabled ? "Mute narration" : "Enable narration")

                Button("Exit") {
                    withAnimation(AppMotion.fluidSpring) {
                        controller.exit()
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            }

            if let checkpoint = controller.currentCheckpoint {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(checkpoint.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)

                        Text(checkpoint.narrativeNote)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)

                        if controller.isNarrationEnabled {
                            Text(controller.narrationVoiceLabel)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }

                        if let error = controller.narrationStatusMessage {
                            Text(error)
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .lineLimit(2)
                        }

                        if let reference = checkpoint.scriptureReference {
                            Button {
                                onScrollToScripture(reference)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(reference.citation)
                                        .font(.caption2.weight(.semibold))
                                    Image(systemName: "text.book.closed")
                                        .font(.caption2)
                                }
                                .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer(minLength: 0)

                    Button(action: advanceCheckpoint) {
                        Group {
                            if controller.isFlying {
                                ProgressView()
                                    .tint(.white)
                            } else if controller.canAdvance {
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.title3)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                            }
                        }
                        .frame(width: 40, height: 40)
                        .background(
                            controller.canAdvance || controller.isFlying
                                ? AnyShapeStyle(Color.orange.gradient)
                                : AnyShapeStyle(Color.gray.opacity(0.35)),
                            in: Circle()
                        )
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.canAdvance)
                }
            }
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, AppSpacing.sm - 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .frostedPanel(cornerRadius: 14)
        .sheet(isPresented: $showingNarrationSettings) {
            NarrationVoiceSettingsSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func advanceCheckpoint() {
        guard let flight = controller.beginNextLeg() else { return }
        onCinematicFlightRequested(flight)
    }
}

#Preview("Launcher") {
    ZStack(alignment: .topTrailing) {
        Color.black.ignoresSafeArea()
        ScriptureJourneyLauncher(
            showingJourneyPicker: .constant(true),
            maxPickerHeight: 320,
            premium: PremiumAccessController.shared,
            onPremiumRequired: {},
            onSelectJourney: { _ in }
        )
            .padding()
    }
    .preferredColorScheme(.dark)
}
