//
//  HistoricalTileMapView.swift
//  BibleMap3D
//
//  UIKit-bridged MKMapView with alpha-blended historical tile overlays.
//  Drop this component into any SwiftUI layout and drive it with `currentYear`.
//

import MapKit
import SwiftUI

// MARK: - Era Configuration

/// A single historical era represented by a tile pyramid URL template.
///
/// Example template: `"https://cdn.example.com/tiles/iron_age/{z}/{x}/{y}.png"`
/// or a bundled resource path resolved at runtime before passing in.
struct HistoricalEraConfiguration: Identifiable, Hashable, Sendable {
    let id: String
    let year: Double
    let tileURLTemplate: String

    init(id: String? = nil, year: Double, tileURLTemplate: String) {
        self.id = id ?? "\(year)-\(tileURLTemplate)"
        self.year = year
        self.tileURLTemplate = tileURLTemplate
    }
}

// MARK: - Tile Overlay

/// MKTileOverlay tagged with its era so renderers can be looked up efficiently.
final class EraTileOverlay: MKTileOverlay {
    let eraID: String

    init(era: HistoricalEraConfiguration) {
        self.eraID = era.id
        super.init(urlTemplate: era.tileURLTemplate)

        // Replace Apple's raster content wherever our tiles exist.
        canReplaceMapContent = true
    }
}

// MARK: - Cross-Fade Math

/// Describes which two eras bracket `year` and the normalized blend position between them.
struct HistoricalEraBlend: Equatable {
    let before: HistoricalEraConfiguration
    let after: HistoricalEraConfiguration

    /// 0.0 = fully on `before`, 1.0 = fully on `after`.
    let blend: Double

    /// Alpha for the "before" era renderer.
    var beforeAlpha: CGFloat { CGFloat(1.0 - blend) }

    /// Alpha for the "after" era renderer.
    var afterAlpha: CGFloat { CGFloat(blend) }
}

enum HistoricalEraBlendCalculator {
    /// Finds the two closest eras and the interpolation ratio for `year`.
    ///
    /// Alpha math:
    /// - `span = after.year - before.year`
    /// - `blend = (year - before.year) / span`  (clamped to 0...1)
    /// - `beforeAlpha = 1 - blend`
    /// - `afterAlpha  = blend`
    ///
    /// Edge cases:
    /// - Before the first era  → first era at alpha 1.0
    /// - After the last era    → last era at alpha 1.0
    /// - Only one era          → that era at alpha 1.0
    static func blend(for year: Double, eras: [HistoricalEraConfiguration]) -> HistoricalEraBlend? {
        let sorted = eras.sorted { $0.year < $1.year }
        guard let first = sorted.first else { return nil }

        if sorted.count == 1 {
            return HistoricalEraBlend(before: first, after: first, blend: 0)
        }

        if year <= first.year {
            return HistoricalEraBlend(before: first, after: first, blend: 0)
        }

        guard let last = sorted.last else { return nil }

        if year >= last.year {
            return HistoricalEraBlend(before: last, after: last, blend: 1)
        }

        for index in 0..<(sorted.count - 1) {
            let before = sorted[index]
            let after = sorted[index + 1]

            if year >= before.year, year <= after.year {
                let span = after.year - before.year
                let rawBlend = span == 0 ? 1.0 : (year - before.year) / span
                let blend = min(max(rawBlend, 0), 1)
                return HistoricalEraBlend(before: before, after: after, blend: blend)
            }
        }

        return HistoricalEraBlend(before: last, after: last, blend: 1)
    }
}

// MARK: - Historical Tile Map View

/// SwiftUI wrapper around `MKMapView` that cross-fades historical tile overlays by year.
struct HistoricalTileMapView: UIViewRepresentable {
    @Binding var currentYear: Double

    /// Sorted internally; order in the array does not matter.
    var eras: [HistoricalEraConfiguration]

    /// Optional initial map region. Defaults to biblical Levant centered on Jerusalem.
    var initialRegion: MKCoordinateRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 31.7683, longitude: 35.2137),
        span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)
    )

    func makeCoordinator() -> Coordinator {
        Coordinator(eras: eras)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator

        configureBaseMap(mapView)
        context.coordinator.installOverlays(on: mapView)

        if !context.coordinator.hasSetInitialRegion {
            mapView.setRegion(initialRegion, animated: false)
            context.coordinator.hasSetInitialRegion = true
        }

        context.coordinator.applyAlpha(for: currentYear, on: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.syncErasIfNeeded(eras, on: mapView)
        context.coordinator.applyAlpha(for: currentYear, on: mapView)
    }

    /// Strips modern map chrome so contemporary labels/POI do not bleed through tiles.
    private func configureBaseMap(_ mapView: MKMapView) {
        let config = MKImageryMapConfiguration(elevationStyle: .realistic)
        mapView.preferredConfiguration = config

        mapView.showsBuildings = false
        mapView.showsTraffic = false
        mapView.pointOfInterestFilter = MKPointOfInterestFilter.excludingAll
        mapView.showsCompass = true
        mapView.isPitchEnabled = true
        mapView.isRotateEnabled = true
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate {
        private var eras: [HistoricalEraConfiguration]
        private var overlaysByEraID: [String: EraTileOverlay] = [:]
        private var renderersByEraID: [String: MKTileOverlayRenderer] = [:]
        private var lastAppliedYear: Double?
        fileprivate var hasSetInitialRegion = false

        init(eras: [HistoricalEraConfiguration]) {
            self.eras = eras.sorted { $0.year < $1.year }
        }

        func installOverlays(on mapView: MKMapView) {
            guard overlaysByEraID.isEmpty else { return }

            for era in eras {
                let overlay = EraTileOverlay(era: era)
                overlaysByEraID[era.id] = overlay
                mapView.addOverlay(overlay, level: .aboveRoads)
            }
        }

        /// Rebuild overlays only when the era list changes (not on every slider tick).
        func syncErasIfNeeded(_ newEras: [HistoricalEraConfiguration], on mapView: MKMapView) {
            let sorted = newEras.sorted { $0.year < $1.year }
            guard sorted != eras else { return }

            for overlay in overlaysByEraID.values {
                mapView.removeOverlay(overlay)
            }

            overlaysByEraID.removeAll()
            renderersByEraID.removeAll()
            eras = sorted
            installOverlays(on: mapView)
        }

        /// Updates renderer alpha values for the two bracketing eras.
        func applyAlpha(for year: Double, on mapView: MKMapView) {
            guard let blend = HistoricalEraBlendCalculator.blend(for: year, eras: eras) else {
                return
            }

            let hasActiveRenderers =
                renderersByEraID[blend.before.id] != nil &&
                renderersByEraID[blend.after.id] != nil

            // Skip redundant work only when the slider hasn't moved and renderers are ready.
            if let lastAppliedYear,
               abs(lastAppliedYear - year) < 0.0001,
               hasActiveRenderers {
                return
            }
            lastAppliedYear = year

            // All non-participating eras are fully hidden.
            for (eraID, renderer) in renderersByEraID {
                if eraID == blend.before.id {
                    renderer.alpha = blend.beforeAlpha
                } else if eraID == blend.after.id {
                    renderer.alpha = blend.afterAlpha
                } else {
                    renderer.alpha = 0
                }
            }

            // If renderers haven't been created yet, queue a display refresh once they exist.
            if renderersByEraID.isEmpty {
                mapView.setNeedsDisplay()
            }
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let eraOverlay = overlay as? EraTileOverlay else {
                return MKOverlayRenderer(overlay: overlay)
            }

            let renderer = MKTileOverlayRenderer(tileOverlay: eraOverlay)

            // Start hidden; `applyAlpha` will set the correct value immediately after creation.
            renderer.alpha = 0
            renderersByEraID[eraOverlay.eraID] = renderer

            if let year = lastAppliedYear {
                applyAlpha(for: year, on: mapView)
            }

            return renderer
        }
    }
}

// MARK: - Preview

#Preview {
    struct PreviewContainer: View {
        @State private var year = -1200.0

        private let eras = [
            HistoricalEraConfiguration(
                year: -2000,
                tileURLTemplate: "https://example.com/tiles/bronze_age/{z}/{x}/{y}.png"
            ),
            HistoricalEraConfiguration(
                year: -1000,
                tileURLTemplate: "https://example.com/tiles/iron_age/{z}/{x}/{y}.png"
            ),
            HistoricalEraConfiguration(
                year: 0,
                tileURLTemplate: "https://example.com/tiles/roman/{z}/{x}/{y}.png"
            )
        ]

        var body: some View {
            VStack(spacing: 0) {
                HistoricalTileMapView(currentYear: $year, eras: eras)
                    .ignoresSafeArea(edges: .top)

                Slider(value: $year, in: -2000...100, step: 1)
                    .padding()
            }
        }
    }

    return PreviewContainer()
}
