//
//  BibleMapView.swift
//  BibleMap3D
//
//  SwiftUI facade over HistoricalBibleMapView — vector empires, pins, and journeys.
//

import MapKit
import SwiftUI

/// Jerusalem — the geographic and theological center of the biblical narrative.
private enum Jerusalem {
    static let coordinate = CLLocationCoordinate2D(latitude: 31.7683, longitude: 35.2137)
    static let cameraDistance: CLLocationDistance = 28_000
    static let cameraPitch: CGFloat = 62
}

/// A one-shot camera flight request consumed by `BibleMapView`.
struct MapCameraFlight: Equatable {
    let token: UUID
    let coordinate: CLLocationCoordinate2D
    let distance: CLLocationDistance
    let pitch: CGFloat

    init(
        coordinate: CLLocationCoordinate2D,
        distance: CLLocationDistance = 14_000,
        pitch: CGFloat = Jerusalem.cameraPitch
    ) {
        self.token = UUID()
        self.coordinate = coordinate
        self.distance = distance
        self.pitch = pitch
    }

    static func == (lhs: MapCameraFlight, rhs: MapCameraFlight) -> Bool {
        lhs.token == rhs.token
    }
}

struct BibleMapView: View {
    let locations: [BiblicalLocation]
    let alternativeSites: [AlternativeLocation]
    let journeyCheckpoints: [JourneyCheckpoint]
    let journeyTrail: [CLLocationCoordinate2D]
    let currentJourneyCheckpointIndex: Int
    var activeJourneyID: String?

    @Binding var selectedYear: Int
    @Binding var cameraFlight: MapCameraFlight?
    @Binding var cinematicFlight: JourneyCinematicFlight?

    var selectedLocationID: UUID?
    var mapViewportInsets: UIEdgeInsets = .zero
    var viewportFramingEnabled: Bool = false
    var onLocationTapped: (BiblicalLocation) -> Void
    var onCinematicFlightComplete: (_ advancesCheckpoint: Bool) -> Void
    var onMapReady: (() -> Void)?

    /// Historical vector overlays (empires, routes, walls).
    var historicalFeatures: [HistoricalMapFeature] = []

    init(
        locations: [BiblicalLocation],
        alternativeSites: [AlternativeLocation],
        journeyCheckpoints: [JourneyCheckpoint],
        journeyTrail: [CLLocationCoordinate2D],
        currentJourneyCheckpointIndex: Int,
        selectedYear: Binding<Int>,
        cameraFlight: Binding<MapCameraFlight?>,
        cinematicFlight: Binding<JourneyCinematicFlight?>,
        activeJourneyID: String? = nil,
        selectedLocationID: UUID? = nil,
        mapViewportInsets: UIEdgeInsets = .zero,
        viewportFramingEnabled: Bool = false,
        historicalFeatures: [HistoricalMapFeature] = [],
        onLocationTapped: @escaping (BiblicalLocation) -> Void,
        onCinematicFlightComplete: @escaping (_ advancesCheckpoint: Bool) -> Void,
        onMapReady: (() -> Void)? = nil
    ) {
        self.locations = locations
        self.alternativeSites = alternativeSites
        self.journeyCheckpoints = journeyCheckpoints
        self.journeyTrail = journeyTrail
        self.currentJourneyCheckpointIndex = currentJourneyCheckpointIndex
        self.activeJourneyID = activeJourneyID
        self._selectedYear = selectedYear
        self._cameraFlight = cameraFlight
        self._cinematicFlight = cinematicFlight
        self.selectedLocationID = selectedLocationID
        self.mapViewportInsets = mapViewportInsets
        self.viewportFramingEnabled = viewportFramingEnabled
        self.historicalFeatures = historicalFeatures
        self.onLocationTapped = onLocationTapped
        self.onCinematicFlightComplete = onCinematicFlightComplete
        self.onMapReady = onMapReady
    }

    private var currentYear: Binding<Double> {
        Binding(
            get: { Double(selectedYear) },
            set: { selectedYear = Int($0.rounded()) }
        )
    }

    var body: some View {
        HistoricalBibleMapView(
            currentYear: currentYear,
            historicalFeatures: historicalFeatures,
            locations: locations,
            alternativeSites: alternativeSites,
            journeyCheckpoints: journeyCheckpoints,
            journeyTrail: journeyTrail,
            currentJourneyCheckpointIndex: currentJourneyCheckpointIndex,
            activeJourneyID: activeJourneyID,
            selectedLocationID: selectedLocationID,
            mapViewportInsets: mapViewportInsets,
            viewportFramingEnabled: viewportFramingEnabled,
            cameraFlight: $cameraFlight,
            cinematicFlight: $cinematicFlight,
            onLocationTapped: onLocationTapped,
            onCinematicFlightComplete: onCinematicFlightComplete,
            onMapReady: onMapReady
        )
        .ignoresSafeArea()
    }
}

// MARK: - Historical Feature Label

struct HistoricalFeatureLabelPin: View {
    let label: String
    let accentUIColor: UIColor

    var body: some View {
        Text(label)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color(uiColor: accentUIColor).opacity(0.88), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(.white.opacity(0.45), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

// MARK: - Custom Map Pin

struct BiblicalMapPin: View {
    let location: BiblicalLocation
    var isSelected: Bool = false

    private var iconKind: MapPinIconKind {
        if isSelected { return .star }
        return location.mapPinIconKind
    }

    private var pinDiameter: CGFloat { isSelected ? 40 : 34 }
    private var iconSize: CGFloat { isSelected ? 17 : 15 }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(pinGradient)
                    .frame(width: pinDiameter, height: pinDiameter)
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 2)

                MapPinIconView(kind: iconKind, size: iconSize, strokeWidth: 1.7)
            }

            Text(location.localizedName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, AppSpacing.xs)
                .padding(.vertical, 3)
                .background(Color(white: 0.12, opacity: 0.88), in: Capsule())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .scaleEffect(isSelected ? 1.08 : 1.0)
        .animation(AppMotion.snapSpring, value: isSelected)
    }

    private var pinGradient: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(Color.yellow.gradient)
        }
        switch iconKind {
        case .crown:
            return AnyShapeStyle(Color(red: 0.85, green: 0.62, blue: 0.2).gradient)
        case .cross:
            return AnyShapeStyle(Color(red: 0.2, green: 0.45, blue: 0.82).gradient)
        case .flame:
            return AnyShapeStyle(Color(red: 0.9, green: 0.35, blue: 0.15).gradient)
        case .question:
            return AnyShapeStyle(Color.gray.gradient)
        case .scroll:
            return AnyShapeStyle(Color.orange.gradient)
        case .star:
            return AnyShapeStyle(Color.yellow.gradient)
        }
    }
}

// MARK: - Journey Checkpoint Pin

struct JourneyCheckpointPin: View {
    let number: Int
    let isCurrent: Bool
    let isReached: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(pinFill)
                .frame(width: isCurrent ? 36 : 28, height: isCurrent ? 36 : 28)
                .shadow(color: isCurrent ? .cyan.opacity(0.5) : .black.opacity(0.3), radius: isCurrent ? 8 : 3)

            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
        }
        .scaleEffect(isCurrent ? 1.1 : 1.0)
        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: isCurrent)
    }

    private var pinFill: AnyShapeStyle {
        if isCurrent {
            return AnyShapeStyle(Color.cyan.gradient)
        }
        if isReached {
            return AnyShapeStyle(Color.orange.gradient)
        }
        return AnyShapeStyle(Color.orange.opacity(0.35))
    }
}

// MARK: - Alternative Map Pin

struct AlternativeMapPin: View {
    let name: String

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .strokeBorder(.white.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    .background(Circle().fill(.white.opacity(0.22)))
                    .frame(width: 28, height: 28)

                Image(systemName: "mappin")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .hidden()
                    .overlay {
                        MapPinIconView(kind: .question, size: 12, strokeWidth: 1.4)
                    }
            }

            Text(name)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color(white: 0.14, opacity: 0.82), in: Capsule())
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 110)
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    BibleMapView(
        locations: [],
        alternativeSites: [],
        journeyCheckpoints: JourneyDataProvider.exodusJourney.checkpoints,
        journeyTrail: [
            JourneyDataProvider.exodusJourney.checkpoints[0].coordinate,
            JourneyDataProvider.exodusJourney.checkpoints[1].coordinate
        ],
        currentJourneyCheckpointIndex: 1,
        selectedYear: .constant(-1446),
        cameraFlight: .constant(nil),
        cinematicFlight: .constant(nil),
        selectedLocationID: nil,
        onLocationTapped: { _ in },
        onCinematicFlightComplete: { _ in }
    )
}
