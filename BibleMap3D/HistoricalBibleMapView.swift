//
//  HistoricalBibleMapView.swift
//  BibleMap3D
//
//  Unified MKMapView: historical vector overlays + biblical annotations + journeys.
//  Single map instance keeps camera, tiles, and pins perfectly in sync.
//

import MapKit
import QuartzCore
import SwiftUI

// MARK: - Map Constants

private enum BiblicalMapDefaults {
    static let center = CLLocationCoordinate2D(latitude: 31.7683, longitude: 35.2137)
    static let cameraDistance: CLLocationDistance = 28_000
    static let cameraPitch: CGFloat = 62
    /// Vertical focus within the unobstructed map band (0 = top, 1 = bottom).
    static let viewportFocusFraction: CGFloat = 0.5
}

// MARK: - Cinematic Flight Animator

/// 60fps camera interpolation — more reliable than Task.sleep loops under UI load.
private final class CinematicFlightAnimator: NSObject {
    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private let duration: TimeInterval
    private let onFrame: (Double) -> Void
    private let onComplete: () -> Void

    init(
        duration: TimeInterval,
        onFrame: @escaping (Double) -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.duration = max(duration, 0.1)
        self.onFrame = onFrame
        self.onComplete = onComplete
    }

    func start() {
        startTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(step))
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    func cancel() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        let elapsed = CACurrentMediaTime() - startTime
        let progress = min(elapsed / duration, 1)
        onFrame(progress)
        if progress >= 1 {
            cancel()
            onComplete()
        }
    }
}

// MARK: - Overlay Models

private enum JourneyTrailStyle {
    case glow
    case core
}

private final class JourneyTrailPolyline: NSObject, MKOverlay {
    let polyline: MKPolyline
    let style: JourneyTrailStyle

    var coordinate: CLLocationCoordinate2D { polyline.coordinate }
    var boundingMapRect: MKMapRect { polyline.boundingMapRect }

    init(coordinates: [CLLocationCoordinate2D], style: JourneyTrailStyle) {
        self.style = style
        self.polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
    }
}

// MARK: - Annotations

private final class HistoricalFeatureLabelAnnotation: NSObject, MKAnnotation {
    let feature: HistoricalMapFeature

    var coordinate: CLLocationCoordinate2D { feature.labelCoordinate }
    var title: String? { feature.displayLabel }

    init(feature: HistoricalMapFeature) {
        self.feature = feature
    }
}

private final class BiblicalLocationAnnotation: NSObject, MKAnnotation {
    let location: BiblicalLocation

    var coordinate: CLLocationCoordinate2D { location.coordinate }
    var title: String? { location.name }

    init(location: BiblicalLocation) {
        self.location = location
    }
}

private final class AlternativeSiteAnnotation: NSObject, MKAnnotation {
    let site: AlternativeLocation

    var coordinate: CLLocationCoordinate2D { site.coordinate }
    var title: String? { site.name }

    init(site: AlternativeLocation) {
        self.site = site
    }
}

private final class JourneyCheckpointAnnotation: NSObject, MKAnnotation {
    let checkpoint: JourneyCheckpoint
    let index: Int

    var coordinate: CLLocationCoordinate2D { checkpoint.coordinate }
    var title: String? { checkpoint.name }

    init(checkpoint: JourneyCheckpoint, index: Int) {
        self.checkpoint = checkpoint
        self.index = index
    }
}

// MARK: - Hosted Annotation View

/// Lightweight UIKit checkpoint marker — avoids SwiftUI hosting overhead during journeys.
private final class JourneyCheckpointAnnotationView: MKAnnotationView {
    private let numberLabel = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        centerOffset = CGPoint(x: 0, y: -16)
        numberLabel.textAlignment = .center
        numberLabel.textColor = .white
        addSubview(numberLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(number: Int, isCurrent: Bool, isReached: Bool) {
        let size: CGFloat = isCurrent ? 36 : 28
        frame = CGRect(origin: .zero, size: CGSize(width: size, height: size))
        layer.cornerRadius = size / 2
        layer.masksToBounds = true
        numberLabel.font = .boldSystemFont(ofSize: isCurrent ? 14 : 12)
        numberLabel.frame = bounds
        numberLabel.text = "\(number)"

        if isCurrent {
            backgroundColor = .systemCyan
            layer.shadowColor = UIColor.systemCyan.cgColor
            layer.shadowOpacity = 0.45
            layer.shadowRadius = 6
            layer.shadowOffset = .zero
        } else if isReached {
            backgroundColor = .systemOrange
            layer.shadowOpacity = 0
        } else {
            backgroundColor = UIColor.systemOrange.withAlphaComponent(0.35)
            layer.shadowOpacity = 0
        }
    }
}

/// Reuses a UIHostingController so SwiftUI pin designs render natively on MKMapView.
private final class HostedAnnotationView<Content: View>: MKAnnotationView {
    private var hostingController: UIHostingController<Content>?
    private var hostedSize: CGSize = .zero

    func setHostedContent(_ content: Content, size: CGSize, centerOffset: CGPoint = .zero) {
        hostedSize = size
        self.centerOffset = centerOffset

        if let hostingController {
            hostingController.rootView = content
            hostingController.view.frame = CGRect(origin: .zero, size: size)
        } else {
            let controller = UIHostingController(rootView: content)
            controller.overrideUserInterfaceStyle = .dark
            controller.view.backgroundColor = .clear
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.view.isUserInteractionEnabled = false
            addSubview(controller.view)
            hostingController = controller
        }

        hostingController?.overrideUserInterfaceStyle = .dark

        frame.size = size
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        // Keep the hosting controller alive; `setHostedContent` updates it in place.
    }
}

// MARK: - Historical Bible Map View

struct HistoricalBibleMapView: UIViewRepresentable {
    @Binding var currentYear: Double

    var historicalFeatures: [HistoricalMapFeature]
    var locations: [BiblicalLocation]
    var alternativeSites: [AlternativeLocation]
    var journeyCheckpoints: [JourneyCheckpoint]
    var journeyTrail: [CLLocationCoordinate2D]
    var currentJourneyCheckpointIndex: Int
    var activeJourneyID: String?
    var selectedLocationID: UUID?
    var mapViewportInsets: UIEdgeInsets = .zero
    var viewportFramingEnabled: Bool = false

    @Binding var cameraFlight: MapCameraFlight?
    @Binding var cinematicFlight: JourneyCinematicFlight?

    var onLocationTapped: (BiblicalLocation) -> Void
    var onCinematicFlightComplete: (_ advancesCheckpoint: Bool) -> Void
    var onMapReady: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(
            features: historicalFeatures,
            onLocationTapped: onLocationTapped,
            onCinematicFlightComplete: onCinematicFlightComplete,
            onMapReady: onMapReady
        )
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = CompassInsetMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinator = context.coordinator

        if !coordinator.hasConfiguredBaseMap {
            coordinator.hasConfiguredBaseMap = true
            HistoricalMapViewConfiguration.configureInitialMap(mapView)

            if !coordinator.hasSetInitialCamera {
                let camera = MKMapCamera(
                    lookingAtCenter: BiblicalMapDefaults.center,
                    fromDistance: BiblicalMapDefaults.cameraDistance,
                    pitch: BiblicalMapDefaults.cameraPitch,
                    heading: 0
                )
                mapView.setCamera(camera, animated: false)
                coordinator.hasSetInitialCamera = true
            }

            coordinator.vectorController.applyYear(currentYear, on: mapView)
        }

        coordinator.onLocationTapped = onLocationTapped
        coordinator.onCinematicFlightComplete = onCinematicFlightComplete
        coordinator.onMapReady = onMapReady

        coordinator.vectorController.syncFeatures(historicalFeatures, on: mapView)
        if historicalFeatures.isEmpty {
            coordinator.clearFeatureLabels(on: mapView)
        } else if !coordinator.isAnimatingCinematicFlight {
            coordinator.vectorController.applyYear(currentYear, on: mapView, allowSameYear: true)
            coordinator.syncFeatureLabels(historicalFeatures, year: currentYear, on: mapView)
        }

        coordinator.syncLocations(
            locations,
            selectedLocationID: selectedLocationID,
            on: mapView
        )
        coordinator.syncAlternativeSites(alternativeSites, on: mapView)

        if coordinator.trackedJourneyID != activeJourneyID {
            coordinator.resetJourneyDisplay(
                on: mapView,
                journeyID: activeJourneyID,
                introCoordinate: journeyCheckpoints.first?.coordinate
            )
        }

        coordinator.syncJourneyCheckpoints(
            journeyCheckpoints,
            currentIndex: currentJourneyCheckpointIndex,
            on: mapView
        )

        let activeTrail: [CLLocationCoordinate2D]
        if coordinator.isAnimatingCinematicFlight {
            activeTrail = coordinator.displayedTrail
        } else {
            coordinator.displayedTrail = journeyTrail
            activeTrail = journeyTrail
        }
        coordinator.syncJourneyTrail(activeTrail, on: mapView)

        coordinator.syncViewport(
            insets: mapViewportInsets,
            framingEnabled: viewportFramingEnabled,
            journeyCheckpoints: journeyCheckpoints,
            currentIndex: currentJourneyCheckpointIndex,
            on: mapView
        )

        if let flight = cameraFlight {
            coordinator.flyCamera(to: flight, on: mapView)
            DispatchQueue.main.async { cameraFlight = nil }
        }

        if let flight = cinematicFlight,
           coordinator.shouldProcessCinematicFlight(flight) {
            coordinator.performCinematicFlight(
                flight,
                fullTrail: journeyTrail,
                journeyCheckpoints: journeyCheckpoints,
                on: mapView
            )
            DispatchQueue.main.async { cinematicFlight = nil }
        }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate {
        let vectorController: HistoricalVectorOverlayController

        private var locationAnnotations: [UUID: BiblicalLocationAnnotation] = [:]
        private var alternativeAnnotations: [UUID: AlternativeSiteAnnotation] = [:]
        private var checkpointAnnotations: [UUID: JourneyCheckpointAnnotation] = [:]
        private var featureLabelAnnotations: [String: HistoricalFeatureLabelAnnotation] = [:]
        private var trailOverlays: [JourneyTrailPolyline] = []

        // Retained so label visibility can be re-evaluated on zoom without a year change.
        private var labelFeatures: [HistoricalMapFeature] = []
        private var labelYear: Double = 0

        /// City-scale border labels that clutter the map once the border shrinks
        /// to a dot surrounded by location pins. Hidden above `cityLabelMaxAltitude`.
        private static let zoomRestrictedLabelIDs: Set<String> = ["jerusalem-walls"]
        private static let cityLabelMaxAltitude: CLLocationDistance = 200_000

        private var selectedLocationID: UUID?
        private var currentJourneyCheckpointIndex = 0
        private var flightAnimator: CinematicFlightAnimator?

        private var lastLocationSignature: String?
        private var lastSelectedLocationID: UUID?
        private var lastCheckpointSignature: String?
        private var lastAlternativeSignature: String?
        private var lastTrailSignature: String?
        var trackedJourneyID: String?
        private var activeFlightToken: UUID?
        private var processedCinematicFlightTokens: Set<UUID> = []
        private var viewportInsets: UIEdgeInsets = .zero
        private var viewportFramingEnabled = false
        private var lastViewportSignature: String?
        private var lastReframedCheckpointSignature: String?

        var displayedTrail: [CLLocationCoordinate2D] = []
        fileprivate var hasSetInitialCamera = false
        fileprivate var hasConfiguredBaseMap = false
        var isAnimatingCinematicFlight: Bool { flightAnimator != nil }

        var onLocationTapped: (BiblicalLocation) -> Void
        var onCinematicFlightComplete: (_ advancesCheckpoint: Bool) -> Void
        var onMapReady: (() -> Void)?
        private var hasReportedMapReady = false

        init(
            features: [HistoricalMapFeature],
            onLocationTapped: @escaping (BiblicalLocation) -> Void,
            onCinematicFlightComplete: @escaping (_ advancesCheckpoint: Bool) -> Void,
            onMapReady: (() -> Void)? = nil
        ) {
            self.vectorController = HistoricalVectorOverlayController(features: features)
            self.onLocationTapped = onLocationTapped
            self.onCinematicFlightComplete = onCinematicFlightComplete
            self.onMapReady = onMapReady
        }

        // MARK: Annotation Sync

        func syncFeatureLabels(
            _ features: [HistoricalMapFeature],
            year: Double,
            on mapView: MKMapView
        ) {
            labelFeatures = features
            labelYear = year
            applyFeatureLabels(on: mapView)
        }

        /// Re-evaluates which feature labels should be on the map for the current
        /// year and zoom level. Cheap enough to call on every region change.
        func applyFeatureLabels(on mapView: MKMapView) {
            let altitude = mapView.camera.altitude
            let visible = labelFeatures.filter { feature in
                guard feature.opacity(at: labelYear) > 0.12 else { return false }
                if Self.zoomRestrictedLabelIDs.contains(feature.id),
                   altitude > Self.cityLabelMaxAltitude {
                    return false
                }
                return true
            }
            let incomingIDs = Set(visible.map(\.id))

            let staleIDs = Set(featureLabelAnnotations.keys).subtracting(incomingIDs)
            for id in staleIDs {
                if let annotation = featureLabelAnnotations[id] {
                    mapView.removeAnnotation(annotation)
                    featureLabelAnnotations.removeValue(forKey: id)
                }
            }

            for feature in visible where featureLabelAnnotations[feature.id] == nil {
                let annotation = HistoricalFeatureLabelAnnotation(feature: feature)
                featureLabelAnnotations[feature.id] = annotation
                mapView.addAnnotation(annotation)
            }
        }

        func clearFeatureLabels(on mapView: MKMapView) {
            for annotation in featureLabelAnnotations.values {
                mapView.removeAnnotation(annotation)
            }
            featureLabelAnnotations.removeAll()
        }

        func syncLocations(
            _ locations: [BiblicalLocation],
            selectedLocationID: UUID?,
            on mapView: MKMapView
        ) {
            self.selectedLocationID = selectedLocationID

            let signature = locations
                .map { "\($0.id.uuidString):\($0.latitude):\($0.longitude)" }
                .sorted()
                .joined(separator: "|")

            if signature != lastLocationSignature {
                lastLocationSignature = signature

                let incomingIDs = Set(locations.map(\.id))
                let staleIDs = Set(locationAnnotations.keys).subtracting(incomingIDs)
                for id in staleIDs {
                    if let annotation = locationAnnotations[id] {
                        mapView.removeAnnotation(annotation)
                        locationAnnotations.removeValue(forKey: id)
                    }
                }

                for location in locations where locationAnnotations[location.id] == nil {
                    let annotation = BiblicalLocationAnnotation(location: location)
                    locationAnnotations[location.id] = annotation
                    mapView.addAnnotation(annotation)
                }
            }

            if selectedLocationID != lastSelectedLocationID {
                lastSelectedLocationID = selectedLocationID
                refreshLocationPinSelection(on: mapView)
            }
        }

        private func refreshLocationPinSelection(on mapView: MKMapView) {
            for annotation in mapView.annotations {
                guard let locationAnnotation = annotation as? BiblicalLocationAnnotation,
                      let view = mapView.view(for: annotation) as? HostedAnnotationView<BiblicalMapPin> else {
                    continue
                }

                let location = locationAnnotation.location
                view.setHostedContent(
                    BiblicalMapPin(
                        location: location,
                        isSelected: selectedLocationID == location.id
                    ),
                    size: CGSize(width: 120, height: 72),
                    centerOffset: CGPoint(x: 0, y: -24)
                )
            }
        }

        func syncAlternativeSites(_ sites: [AlternativeLocation], on mapView: MKMapView) {
            let signature = sites.map(\.id.uuidString).sorted().joined(separator: "|")
            guard signature != lastAlternativeSignature else { return }
            lastAlternativeSignature = signature

            let incomingIDs = Set(sites.map(\.id))
            let staleIDs = Set(alternativeAnnotations.keys).subtracting(incomingIDs)
            for id in staleIDs {
                if let annotation = alternativeAnnotations[id] {
                    mapView.removeAnnotation(annotation)
                    alternativeAnnotations.removeValue(forKey: id)
                }
            }

            for site in sites where alternativeAnnotations[site.id] == nil {
                let annotation = AlternativeSiteAnnotation(site: site)
                alternativeAnnotations[site.id] = annotation
                mapView.addAnnotation(annotation)
            }
        }

        func syncJourneyCheckpoints(
            _ checkpoints: [JourneyCheckpoint],
            currentIndex: Int,
            on mapView: MKMapView
        ) {
            currentJourneyCheckpointIndex = currentIndex

            let signature = checkpoints.enumerated()
                .map { "\($0.offset):\($0.element.id.uuidString)" }
                .joined(separator: "|")
            let selectionSignature = "\(signature)|\(currentIndex)"
            guard selectionSignature != lastCheckpointSignature else { return }
            lastCheckpointSignature = selectionSignature

            let incomingIDs = Set(checkpoints.map(\.id))
            let staleIDs = Set(checkpointAnnotations.keys).subtracting(incomingIDs)
            for id in staleIDs {
                if let annotation = checkpointAnnotations[id] {
                    mapView.removeAnnotation(annotation)
                    checkpointAnnotations.removeValue(forKey: id)
                }
            }

            for (index, checkpoint) in checkpoints.enumerated() {
                if let existing = checkpointAnnotations[checkpoint.id],
                   let view = mapView.view(for: existing) as? JourneyCheckpointAnnotationView {
                    view.configure(
                        number: index + 1,
                        isCurrent: index == currentIndex,
                        isReached: index <= currentIndex
                    )
                } else if checkpointAnnotations[checkpoint.id] == nil {
                    let annotation = JourneyCheckpointAnnotation(checkpoint: checkpoint, index: index)
                    checkpointAnnotations[checkpoint.id] = annotation
                    mapView.addAnnotation(annotation)
                }
            }
        }

        func syncJourneyTrail(_ trail: [CLLocationCoordinate2D], on mapView: MKMapView) {
            guard trail.count >= 2 else {
                for overlay in trailOverlays {
                    mapView.removeOverlay(overlay)
                }
                trailOverlays.removeAll()
                lastTrailSignature = nil
                return
            }

            let signature = trail
                .map { String(format: "%.4f,%.4f", $0.latitude, $0.longitude) }
                .joined(separator: "|")

            if signature == lastTrailSignature { return }
            lastTrailSignature = signature

            for overlay in trailOverlays {
                mapView.removeOverlay(overlay)
            }
            trailOverlays.removeAll()

            let glow = JourneyTrailPolyline(coordinates: trail, style: .glow)
            let core = JourneyTrailPolyline(coordinates: trail, style: .core)
            trailOverlays = [glow, core]
            mapView.addOverlay(glow, level: .aboveRoads)
            mapView.addOverlay(core, level: .aboveRoads)
        }

        func resetJourneyDisplay(
            on mapView: MKMapView,
            journeyID: String?,
            introCoordinate: CLLocationCoordinate2D?
        ) {
            cancelActiveFlight()
            processedCinematicFlightTokens.removeAll()
            trackedJourneyID = journeyID
            displayedTrail = []
            lastTrailSignature = nil
            lastCheckpointSignature = nil
            lastReframedCheckpointSignature = nil
            currentJourneyCheckpointIndex = 0

            for annotation in checkpointAnnotations.values {
                mapView.removeAnnotation(annotation)
            }
            checkpointAnnotations.removeAll()
            syncJourneyTrail([], on: mapView)

            // Camera is positioned by the intro cinematic flight from ContentView.
        }

        func shouldProcessCinematicFlight(_ flight: JourneyCinematicFlight) -> Bool {
            !processedCinematicFlightTokens.contains(flight.token)
        }

        func cancelActiveFlight() {
            activeFlightToken = nil
            flightAnimator?.cancel()
            flightAnimator = nil
        }

        // MARK: Viewport

        func syncViewport(
            insets: UIEdgeInsets,
            framingEnabled: Bool,
            journeyCheckpoints: [JourneyCheckpoint],
            currentIndex: Int,
            on mapView: MKMapView
        ) {
            let signature = viewportSignature(insets: insets, framingEnabled: framingEnabled)
            if signature != lastViewportSignature {
                lastViewportSignature = signature
                viewportInsets = insets
                viewportFramingEnabled = framingEnabled
                HistoricalMapViewConfiguration.applyViewportInsets(insets, to: mapView)
                reframeCurrentCheckpointIfNeeded(
                    journeyCheckpoints: journeyCheckpoints,
                    currentIndex: currentIndex,
                    on: mapView
                )
            }
        }

        private func viewportSignature(insets: UIEdgeInsets, framingEnabled: Bool) -> String {
            [
                String(format: "%.1f", insets.top),
                String(format: "%.1f", insets.bottom),
                String(format: "%.1f", insets.left),
                String(format: "%.1f", insets.right),
                framingEnabled ? "1" : "0"
            ].joined(separator: "|")
        }

        func reframeCurrentCheckpointIfNeeded(
            journeyCheckpoints: [JourneyCheckpoint],
            currentIndex: Int,
            on mapView: MKMapView
        ) {
            guard viewportFramingEnabled,
                  !isAnimatingCinematicFlight,
                  currentIndex >= 0,
                  currentIndex < journeyCheckpoints.count else { return }

            let checkpoint = journeyCheckpoints[currentIndex]
            let signature = "\(lastViewportSignature ?? "")|\(checkpoint.id.uuidString)|\(currentIndex)"
            guard signature != lastReframedCheckpointSignature else { return }
            lastReframedCheckpointSignature = signature

            let distance = max(mapView.camera.centerCoordinateDistance, introCameraDistance(for: journeyCheckpoints))
            snapCamera(
                framing: checkpoint.coordinate,
                on: mapView,
                distance: distance,
                pitch: 56,
                heading: mapView.camera.heading,
                animated: false
            )
        }

        private func markCheckpointAsFramed(
            _ checkpoint: JourneyCheckpoint,
            index: Int
        ) {
            lastReframedCheckpointSignature =
                "\(lastViewportSignature ?? "")|\(checkpoint.id.uuidString)|\(index)"
        }

        // MARK: Camera

        func flyCamera(to flight: MapCameraFlight, on mapView: MKMapView) {
            let camera = makeCamera(
                framing: flight.coordinate,
                on: mapView,
                distance: flight.distance,
                pitch: flight.pitch,
                heading: 0
            )
            mapView.setCamera(camera, animated: true)
        }

        func snapCamera(
            to coordinate: CLLocationCoordinate2D,
            on mapView: MKMapView,
            distance: CLLocationDistance,
            animated: Bool
        ) {
            snapCamera(
                framing: coordinate,
                on: mapView,
                distance: distance,
                pitch: 58,
                heading: 0,
                animated: animated
            )
        }

        func snapCamera(
            framing coordinate: CLLocationCoordinate2D,
            on mapView: MKMapView,
            distance: CLLocationDistance,
            pitch: CGFloat,
            heading: CLLocationDirection,
            animated: Bool
        ) {
            let camera = makeCamera(
                framing: coordinate,
                on: mapView,
                distance: distance,
                pitch: pitch,
                heading: heading
            )
            mapView.setCamera(camera, animated: animated)
        }

        func makeCamera(
            framing coordinate: CLLocationCoordinate2D,
            on mapView: MKMapView,
            distance: CLLocationDistance,
            pitch: CGFloat,
            heading: CLLocationDirection
        ) -> MKMapCamera {
            let center = cameraCenter(
                framing: coordinate,
                on: mapView,
                distance: distance,
                pitch: pitch,
                heading: heading
            )
            return MKMapCamera(
                lookingAtCenter: center,
                fromDistance: distance,
                pitch: pitch,
                heading: heading
            )
        }

        func cameraCenter(
            framing coordinate: CLLocationCoordinate2D,
            on mapView: MKMapView,
            distance: CLLocationDistance,
            pitch: CGFloat,
            heading: CLLocationDirection
        ) -> CLLocationCoordinate2D {
            guard viewportFramingEnabled, mapView.bounds.height > 0 else { return coordinate }

            let top = viewportInsets.top
            let bottom = viewportInsets.bottom
            let visibleHeight = mapView.bounds.height - top - bottom
            guard visibleHeight > 80 else { return coordinate }

            // Center of the unobstructed map band above the bottom chrome.
            let targetPoint = CGPoint(
                x: mapView.bounds.midX,
                y: top + visibleHeight * BiblicalMapDefaults.viewportFocusFraction
            )

            let probe = MKMapCamera(
                lookingAtCenter: coordinate,
                fromDistance: distance,
                pitch: pitch,
                heading: heading
            )
            mapView.setCamera(probe, animated: false)

            let pinPoint = mapView.convert(coordinate, toPointTo: mapView)
            let centerPoint = CGPoint(
                x: mapView.bounds.midX + (targetPoint.x - pinPoint.x),
                y: mapView.bounds.midY + (targetPoint.y - pinPoint.y)
            )
            return mapView.convert(centerPoint, toCoordinateFrom: mapView)
        }

        func introCameraDistance(for checkpoints: [JourneyCheckpoint]) -> CLLocationDistance {
            // Keep the intro tight on the first stop; wide-journey spans were pushing
            // the camera high enough to blank the map tiles.
            16_000
        }

        func performCinematicFlight(
            _ flight: JourneyCinematicFlight,
            fullTrail: [CLLocationCoordinate2D],
            journeyCheckpoints: [JourneyCheckpoint],
            on mapView: MKMapView
        ) {
            processedCinematicFlightTokens.insert(flight.token)
            cancelActiveFlight()

            let flightToken = flight.token
            activeFlightToken = flightToken

            let isIntroFlight = coordinatesApproximatelyEqual(flight.from, flight.to)
            if isIntroFlight {
                animateIntroZoom(
                    to: flight.to,
                    on: mapView,
                    duration: flight.duration,
                    journeyCheckpoints: journeyCheckpoints,
                    flightToken: flightToken,
                    completesLeg: flight.completesLeg,
                    fullTrail: fullTrail
                )
                return
            }

            let startCamera = mapView.camera.copy() as! MKMapCamera
            let baseTrail = fullTrail
            let legDistance = legCameraDistance(from: flight.from, to: flight.to)
            let destinationHeading = bearing(from: flight.from, to: flight.to)
            let arrivingIndex = min(currentJourneyCheckpointIndex + 1, journeyCheckpoints.count - 1)
            var frameIndex = 0

            let animator = CinematicFlightAnimator(duration: flight.duration) { [weak self] progress in
                guard let self, self.shouldContinueFlight(flightToken) else { return }

                let eased = self.easeInOutCubic(progress)
                let arc = sin(progress * .pi)
                let targetDistance = legDistance + arc * (legDistance * 0.22)
                let targetPitch = 54 + arc * 14
                let focusCoordinate = self.interpolateCoordinate(
                    from: flight.from,
                    to: flight.to,
                    t: eased
                )

                let distance = self.interpolate(
                    startCamera.centerCoordinateDistance,
                    targetDistance,
                    eased
                )
                let pitch = self.interpolate(
                    Double(startCamera.pitch),
                    targetPitch,
                    eased
                )
                let heading = self.interpolateHeading(
                    from: startCamera.heading,
                    to: destinationHeading,
                    t: eased
                )

                let camera = self.makeCamera(
                    framing: focusCoordinate,
                    on: mapView,
                    distance: distance,
                    pitch: CGFloat(pitch),
                    heading: heading
                )
                mapView.setCamera(camera, animated: false)

                self.displayedTrail = self.trailPrefix(
                    baseTrail,
                    extendingToward: focusCoordinate,
                    from: flight.from
                )
                frameIndex += 1
                if frameIndex % 3 == 0 || progress >= 1 {
                    self.syncJourneyTrail(self.displayedTrail, on: mapView)
                }
            } onComplete: { [weak self] in
                guard let self, self.shouldContinueFlight(flightToken) else { return }

                self.displayedTrail = self.trailPrefix(
                    baseTrail,
                    extendingToward: flight.to,
                    from: flight.from,
                    includeEndpoint: true
                )
                self.syncJourneyTrail(self.displayedTrail, on: mapView)

                if arrivingIndex < journeyCheckpoints.count {
                    self.markCheckpointAsFramed(
                        journeyCheckpoints[arrivingIndex],
                        index: arrivingIndex
                    )
                }
                self.clearFlightIfCurrent(flightToken)
                self.onCinematicFlightComplete(flight.completesLeg)
            }

            flightAnimator = animator
            animator.start()
        }

        private func animateIntroZoom(
            to coordinate: CLLocationCoordinate2D,
            on mapView: MKMapView,
            duration: TimeInterval,
            journeyCheckpoints: [JourneyCheckpoint],
            flightToken: UUID,
            completesLeg: Bool,
            fullTrail: [CLLocationCoordinate2D]
        ) {
            let startCamera = mapView.camera.copy() as! MKMapCamera
            let endDistance = introCameraDistance(for: journeyCheckpoints)

            let animator = CinematicFlightAnimator(duration: duration) { [weak self] progress in
                guard let self, self.shouldContinueFlight(flightToken) else { return }

                let eased = self.easeInOutCubic(progress)
                let distance = self.interpolate(
                    startCamera.centerCoordinateDistance,
                    endDistance,
                    eased
                )
                let pitch = self.interpolate(Double(startCamera.pitch), 58, eased)

                let camera = self.makeCamera(
                    framing: coordinate,
                    on: mapView,
                    distance: distance,
                    pitch: CGFloat(pitch),
                    heading: startCamera.heading
                )
                mapView.setCamera(camera, animated: false)
            } onComplete: { [weak self] in
                guard let self, self.shouldContinueFlight(flightToken) else { return }

                self.displayedTrail = fullTrail
                self.syncJourneyTrail(fullTrail, on: mapView)
                if let firstCheckpoint = journeyCheckpoints.first {
                    self.markCheckpointAsFramed(firstCheckpoint, index: 0)
                }
                self.clearFlightIfCurrent(flightToken)
                self.onCinematicFlightComplete(completesLeg)
            }

            flightAnimator = animator
            animator.start()
        }

        private func shouldContinueFlight(_ token: UUID) -> Bool {
            activeFlightToken == token
        }

        private func clearFlightIfCurrent(_ token: UUID) {
            guard activeFlightToken == token else { return }
            flightAnimator = nil
            activeFlightToken = nil
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let renderer = vectorController.renderer(for: overlay) {
                if let vectorOverlay = overlay as? HistoricalVectorOverlay {
                    vectorController.refreshRendererAlpha(for: vectorOverlay.feature.id)
                }
                return renderer
            }

            if let trail = overlay as? JourneyTrailPolyline {
                let renderer = MKPolylineRenderer(polyline: trail.polyline)
                renderer.lineCap = .round
                renderer.lineJoin = .round
                switch trail.style {
                case .glow:
                    renderer.strokeColor = UIColor.systemOrange.withAlphaComponent(0.40)
                    renderer.lineWidth = 16
                case .core:
                    renderer.strokeColor = UIColor.systemOrange
                    renderer.lineWidth = 5.5
                }
                return renderer
            }

            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            guard flightAnimator == nil else { return }
            vectorController.refreshViewport(on: mapView)
            applyFeatureLabels(on: mapView)
        }

        func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
            guard !hasReportedMapReady else { return }
            hasReportedMapReady = true
            onMapReady?()
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let locationAnnotation = annotation as? BiblicalLocationAnnotation {
                let identifier = "BiblicalLocationAnnotation"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? HostedAnnotationView<BiblicalMapPin>
                    ?? HostedAnnotationView<BiblicalMapPin>(annotation: annotation, reuseIdentifier: identifier)

                view.annotation = annotation
                view.canShowCallout = false
                view.setHostedContent(
                    BiblicalMapPin(
                        location: locationAnnotation.location,
                        isSelected: selectedLocationID == locationAnnotation.location.id
                    ),
                    size: CGSize(width: 120, height: 72),
                    centerOffset: CGPoint(x: 0, y: -24)
                )
                return view
            }

            if let alternativeAnnotation = annotation as? AlternativeSiteAnnotation {
                let identifier = "AlternativeSiteAnnotation"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? HostedAnnotationView<AlternativeMapPin>
                    ?? HostedAnnotationView<AlternativeMapPin>(annotation: annotation, reuseIdentifier: identifier)

                view.annotation = annotation
                view.canShowCallout = false
                view.setHostedContent(
                    AlternativeMapPin(name: alternativeAnnotation.site.name),
                    size: CGSize(width: 120, height: 80),
                    centerOffset: CGPoint(x: 0, y: -28)
                )
                return view
            }

            if let checkpointAnnotation = annotation as? JourneyCheckpointAnnotation {
                let identifier = "JourneyCheckpointAnnotation"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? JourneyCheckpointAnnotationView
                    ?? JourneyCheckpointAnnotationView(annotation: annotation, reuseIdentifier: identifier)

                view.annotation = annotation
                view.configure(
                    number: checkpointAnnotation.index + 1,
                    isCurrent: checkpointAnnotation.index == currentJourneyCheckpointIndex,
                    isReached: checkpointAnnotation.index <= currentJourneyCheckpointIndex
                )
                return view
            }

            if let labelAnnotation = annotation as? HistoricalFeatureLabelAnnotation {
                let identifier = "HistoricalFeatureLabelAnnotation"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? HostedAnnotationView<HistoricalFeatureLabelPin>
                    ?? HostedAnnotationView<HistoricalFeatureLabelPin>(annotation: annotation, reuseIdentifier: identifier)

                view.annotation = annotation
                view.canShowCallout = false
                view.isUserInteractionEnabled = false
                let feature = labelAnnotation.feature
                view.setHostedContent(
                    HistoricalFeatureLabelPin(
                        label: feature.displayLabel,
                        accentUIColor: feature.style.strokeUIColor
                    ),
                    size: CGSize(width: 120, height: 28),
                    centerOffset: .zero
                )
                return view
            }

            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            mapView.deselectAnnotation(view.annotation, animated: false)

            if let locationAnnotation = view.annotation as? BiblicalLocationAnnotation {
                onLocationTapped(locationAnnotation.location)
            }
        }

        // MARK: Geometry Helpers

        private func legCameraDistance(
            from: CLLocationCoordinate2D,
            to: CLLocationCoordinate2D
        ) -> CLLocationDistance {
            let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
            let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
            let groundDistance = fromLocation.distance(from: toLocation)
            return min(max(groundDistance * 0.55 + 18_000, 16_000), 200_000)
        }

        private func trailPrefix(
            _ baseTrail: [CLLocationCoordinate2D],
            extendingToward tip: CLLocationCoordinate2D,
            from origin: CLLocationCoordinate2D,
            includeEndpoint: Bool = true
        ) -> [CLLocationCoordinate2D] {
            var trail = baseTrail

            if trail.isEmpty {
                trail = [origin]
            } else if !coordinatesApproximatelyEqual(trail.last!, origin),
                      !coordinatesApproximatelyEqual(trail.last!, tip) {
                trail.append(origin)
            }

            if includeEndpoint {
                trail.append(tip)
            }

            return trail
        }

        private func interpolateCoordinate(
            from: CLLocationCoordinate2D,
            to: CLLocationCoordinate2D,
            t: Double
        ) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(
                latitude: from.latitude + (to.latitude - from.latitude) * t,
                longitude: from.longitude + (to.longitude - from.longitude) * t
            )
        }

        private func interpolate(_ from: CLLocationDistance, _ to: CLLocationDistance, _ t: Double) -> CLLocationDistance {
            from + (to - from) * t
        }

        private func interpolateHeading(from: CLLocationDirection, to: CLLocationDirection, t: Double) -> CLLocationDirection {
            var delta = to - from
            if delta > 180 { delta -= 360 }
            if delta < -180 { delta += 360 }
            var result = from + delta * t
            if result < 0 { result += 360 }
            if result >= 360 { result -= 360 }
            return result
        }

        private func easeInOutCubic(_ value: Double) -> Double {
            value < 0.5
                ? 4 * value * value * value
                : 1 - pow(-2 * value + 2, 3) / 2
        }

        private func bearing(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> CLLocationDirection {
            let lat1 = from.latitude * .pi / 180
            let lat2 = to.latitude * .pi / 180
            let deltaLon = (to.longitude - from.longitude) * .pi / 180

            let y = sin(deltaLon) * cos(lat2)
            let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
            let radians = atan2(y, x)
            let degrees = radians * 180 / .pi
            return degrees >= 0 ? degrees : degrees + 360
        }

        private func coordinatesApproximatelyEqual(
            _ lhs: CLLocationCoordinate2D,
            _ rhs: CLLocationCoordinate2D
        ) -> Bool {
            abs(lhs.latitude - rhs.latitude) < 0.0001 &&
            abs(lhs.longitude - rhs.longitude) < 0.0001
        }
    }
}
