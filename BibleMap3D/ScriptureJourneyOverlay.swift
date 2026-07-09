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
    var onSelectJourney: (BiblicalJourney) -> Void

    private let panelHeaderHeight: CGFloat = 30
    private let panelPadding: CGFloat = 12

    private var scrollMaxHeight: CGFloat {
        let chrome = panelHeaderHeight + panelPadding * 2 + 10
        return max(100, maxPickerHeight - chrome)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                    showingJourneyPicker.toggle()
                }
            } label: {
                Label("Journeys", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.caption.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)

            if showingJourneyPicker {
                journeyPickerPanel
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: showingJourneyPicker)
    }

    private var journeyPickerPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Scripture Journeys")
                    .font(.caption.weight(.bold))
                Spacer()
                Text("\(JourneyDataProvider.allJourneys.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.08), in: Capsule())
            }
            .frame(height: panelHeaderHeight, alignment: .center)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(JourneyDataProvider.journeysByCategory, id: \.category) { section in
                        VStack(alignment: .leading, spacing: 4) {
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
        .padding(panelPadding)
        .frame(width: 260)
        .background {
            VisualEffectBlur(style: .systemUltraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
    }

    private func journeyRow(_ journey: BiblicalJourney) -> some View {
        Button {
            onSelectJourney(journey)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(journey.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)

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
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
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

                Button("Exit") {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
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
                            .lineLimit(1)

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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            VisualEffectBlur(style: .systemUltraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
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
        ScriptureJourneyLauncher(showingJourneyPicker: .constant(true), maxPickerHeight: 320, onSelectJourney: { _ in })
            .padding()
    }
    .preferredColorScheme(.dark)
}
