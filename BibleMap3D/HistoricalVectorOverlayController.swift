//
//  HistoricalVectorOverlayController.swift
//  BibleMap3D
//
//  Efficient diffing and alpha updates for historical vector overlays.
//

import MapKit

/// Manages `HistoricalVectorOverlay` instances on an `MKMapView`.
///
/// Performance strategy:
/// - During year changes, only updates renderer `.alpha` (no overlay rebuild).
/// - Adds overlays lazily when opacity becomes > 0.
/// - Removes overlays when opacity reaches 0.
/// - Optionally culls features outside the visible map rect.
final class HistoricalVectorOverlayController {
    private var features: [HistoricalMapFeature]
    private var featuresByID: [String: HistoricalMapFeature] = [:]

    private var activeOverlays: [String: HistoricalVectorOverlay] = [:]
    private(set) var renderers: [String: MKOverlayRenderer] = [:]

    private var lastAppliedYear: Double?

    var appliedYear: Double? { lastAppliedYear }

    init(features: [HistoricalMapFeature]) {
        self.features = features
        self.featuresByID = Dictionary(uniqueKeysWithValues: features.map { ($0.id, $0) })
    }

    private var syncedFeatureIDs: Set<String> = []

    func syncFeatures(_ newFeatures: [HistoricalMapFeature], on mapView: MKMapView) {
        let newIDs = Set(newFeatures.map(\.id))
        let featureListChanged = newIDs != syncedFeatureIDs
        features = newFeatures
        featuresByID = Dictionary(uniqueKeysWithValues: newFeatures.map { ($0.id, $0) })
        syncedFeatureIDs = newIDs

        if newFeatures.isEmpty {
            removeAllOverlays(on: mapView)
            lastAppliedYear = nil
            return
        }

        if featureListChanged, let year = lastAppliedYear {
            applyYear(year, on: mapView, cullToViewport: true, allowSameYear: true)
        }
    }

    func removeAllOverlays(on mapView: MKMapView) {
        for overlay in activeOverlays.values {
            mapView.removeOverlay(overlay)
        }
        activeOverlays.removeAll()
        renderers.removeAll()
    }

    /// Applies year-based opacity to all features, diffing against the previous state.
    func applyYear(
        _ year: Double,
        on mapView: MKMapView,
        cullToViewport: Bool = true,
        allowSameYear: Bool = false
    ) {
        if !allowSameYear, let lastAppliedYear, abs(lastAppliedYear - year) < 0.0001 { return }
        lastAppliedYear = year

        let visibleRect = cullToViewport ? mapView.visibleMapRect : MKMapRect.world

        for feature in features {
            guard !cullToViewport || feature.intersects(visibleRect) else {
                removeOverlayIfNeeded(featureID: feature.id, on: mapView)
                continue
            }

            let opacity = feature.opacity(at: year)

            if opacity <= 0.001 {
                removeOverlayIfNeeded(featureID: feature.id, on: mapView)
                continue
            }

            if activeOverlays[feature.id] == nil {
                let overlay = HistoricalVectorOverlay(feature: feature)
                activeOverlays[feature.id] = overlay
                mapView.addOverlay(overlay, level: .aboveRoads)
            }

            if let renderer = renderers[feature.id] {
                updateRenderer(renderer, feature: feature, opacity: opacity)
            }
        }

        // Drop overlays for features no longer in the dataset.
        let validIDs = Set(features.map(\.id))
        for featureID in activeOverlays.keys where !validIDs.contains(featureID) {
            removeOverlayIfNeeded(featureID: featureID, on: mapView)
        }
    }

    func renderer(for overlay: MKOverlay) -> MKOverlayRenderer? {
        guard let vectorOverlay = overlay as? HistoricalVectorOverlay else { return nil }

        let feature = vectorOverlay.feature
        let opacity = lastAppliedYear.map { feature.opacity(at: $0) } ?? 0

        if let polygon = vectorOverlay.polygon {
            let renderer = MKPolygonRenderer(polygon: polygon)
            renderer.fillColor = feature.style.fillUIColor.withAlphaComponent(opacity)
            renderer.strokeColor = feature.style.strokeUIColor.withAlphaComponent(min(opacity + 0.2, 1))
            renderer.lineWidth = feature.style.lineWidth
            renderer.alpha = 1
            renderers[feature.id] = renderer
            return renderer
        }

        if let polyline = vectorOverlay.polyline {
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = feature.style.strokeUIColor.withAlphaComponent(opacity)
            renderer.lineWidth = feature.style.lineWidth
            renderer.lineCap = .round
            renderer.lineJoin = .round

            if feature.kind == .route {
                renderer.lineDashPattern = [8, 6]
            }

            renderer.alpha = 1
            renderers[feature.id] = renderer
            return renderer
        }

        return nil
    }

  /// Re-apply opacities after a renderer is created in `mapView(_:rendererFor:)`.
    func refreshRendererAlpha(for featureID: String) {
        guard let year = lastAppliedYear,
              let feature = featuresByID[featureID],
              let renderer = renderers[featureID] else { return }
        updateRenderer(renderer, feature: feature, opacity: feature.opacity(at: year))
    }

    // MARK: - Private

    private func updateRenderer(
        _ renderer: MKOverlayRenderer,
        feature: HistoricalMapFeature,
        opacity: CGFloat
    ) {
        if let polygonRenderer = renderer as? MKPolygonRenderer {
            polygonRenderer.fillColor = feature.style.fillUIColor.withAlphaComponent(opacity)
            polygonRenderer.strokeColor = feature.style.strokeUIColor
                .withAlphaComponent(min(opacity + 0.2, 1))
        } else if let polylineRenderer = renderer as? MKPolylineRenderer {
            polylineRenderer.strokeColor = feature.style.strokeUIColor.withAlphaComponent(opacity)
        }
    }

    private func removeOverlayIfNeeded(featureID: String, on mapView: MKMapView) {
        guard let overlay = activeOverlays.removeValue(forKey: featureID) else { return }
        mapView.removeOverlay(overlay)
        renderers.removeValue(forKey: featureID)
    }

    /// Re-evaluates viewport culling after pan/zoom without requiring a year change.
    func refreshViewport(on mapView: MKMapView) {
        guard let year = lastAppliedYear else { return }
        applyYear(year, on: mapView, cullToViewport: true, allowSameYear: true)
    }
}
