//
//  TimelineSliderView.swift
//  BibleMap3D
//
//  Frosted-glass chronological slider with century haptic feedback.
//

import SwiftUI
import UIKit

// MARK: - Timeline Range

/// Default chronological bounds spanning the full biblical dataset.
enum TimelineRange {
    static let minimumYear = -2500
    static let maximumYear = 100
    static let defaultYear = -1000

    static func clampedRange(from database: DatabaseManager) -> ClosedRange<Int> {
        guard database.isLoaded, !database.locations.isEmpty else {
            return minimumYear...maximumYear
        }
        let dataMin = database.locations.map(\.activeYearStart).min() ?? minimumYear
        let dataMax = database.locations.map(\.activeYearEnd).max() ?? maximumYear
        let lower = min(minimumYear, dataMin - 25)
        let upper = max(maximumYear, dataMax + 25)
        return lower...upper
    }
}

// MARK: - Frosted Glass Background

struct VisualEffectBlur: UIViewRepresentable {
    var style: UIBlurEffect.Style

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

// MARK: - Timeline Slider

struct TimelineSliderView: View {
    @Binding var selectedYear: Int
    let yearRange: ClosedRange<Int>

    @State private var lastCenturyIndex: Int = HistoricalYear.centuryIndex(for: TimelineRange.defaultYear)
    @State private var impactGenerator = UIImpactFeedbackGenerator(style: .soft)

    var body: some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(HistoricalYear.format(selectedYear))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 6)

                Text(centuryLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: 110, alignment: .trailing)
            }

            ZStack(alignment: .leading) {
                CenturyNotchTrack(yearRange: yearRange)
                    .frame(height: 8)
                    .padding(.horizontal, 2)

                Slider(
                    value: sliderBinding,
                    in: Double(yearRange.lowerBound)...Double(yearRange.upperBound),
                    step: 1
                )
                .tint(.orange)
            }
            .frame(height: 20)

            HStack {
                Text(HistoricalYear.format(yearRange.lowerBound))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                Text(HistoricalYear.format(yearRange.upperBound))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.system(size: 9))
            .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(maxHeight: .infinity, alignment: .center)
        .background {
            VisualEffectBlur(style: .systemUltraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
        }
        .onAppear {
            clampSelectedYear()
            lastCenturyIndex = HistoricalYear.centuryIndex(for: selectedYear)
            impactGenerator.prepare()
        }
        .onChange(of: yearRange) { _, _ in
            clampSelectedYear()
        }
    }

    // MARK: - Bindings

    private var sliderBinding: Binding<Double> {
        Binding(
            get: { Double(selectedYear) },
            set: { newValue in
                let year = HistoricalYear.snap(newValue)
                selectedYear = min(max(year, yearRange.lowerBound), yearRange.upperBound)
                triggerCenturyHapticIfNeeded(for: selectedYear)
            }
        )
    }

    private func clampSelectedYear() {
        selectedYear = min(max(selectedYear, yearRange.lowerBound), yearRange.upperBound)
    }

    // MARK: - Century Label

    private var centuryLabel: String {
        let index = HistoricalYear.centuryIndex(for: selectedYear)
        if selectedYear < 0 {
            let centuryStart = (index * 100) - 99
            let centuryEnd = index * 100
            return "\(abs(centuryEnd))–\(abs(centuryStart)) BCE"
        } else if selectedYear == 0 {
            return "Turn of the Era"
        } else {
            let centuryStart = index * 100 + 1
            let centuryEnd = (index + 1) * 100
            return "\(centuryStart)–\(centuryEnd) CE"
        }
    }

    // MARK: - Haptics

    private func triggerCenturyHapticIfNeeded(for year: Int) {
        let currentCentury = HistoricalYear.centuryIndex(for: year)
        guard currentCentury != lastCenturyIndex else { return }

        lastCenturyIndex = currentCentury
        impactGenerator.impactOccurred(intensity: 0.55)
        impactGenerator.prepare()
    }
}

// MARK: - Century Notch Track

private struct CenturyNotchTrack: View {
    let yearRange: ClosedRange<Int>

    var body: some View {
        Canvas { context, size in
            let span = yearRange.upperBound - yearRange.lowerBound
            guard span > 0 else { return }

            let centuryCount = max(span / 100, 1)
            for index in 0...centuryCount {
                let progress = CGFloat(index) / CGFloat(centuryCount)
                let x = progress * size.width
                let isMajor = index % 5 == 0
                let height: CGFloat = isMajor ? 9 : 5
                let rect = CGRect(x: x - 0.5, y: (size.height - height) / 2, width: isMajor ? 1.5 : 1, height: height)
                context.fill(
                    Path(rect),
                    with: .color(.primary.opacity(isMajor ? 0.22 : 0.10))
                )
            }
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    TimelineSliderView(
        selectedYear: .constant(-1446),
        yearRange: TimelineRange.minimumYear...TimelineRange.maximumYear
    )
    .padding()
    .background(Color.gray.opacity(0.3))
}
