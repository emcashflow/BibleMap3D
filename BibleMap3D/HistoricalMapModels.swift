//
//  HistoricalMapModels.swift
//  BibleMap3D
//
//  Vector feature models for empire territories, routes, and walls.
//

import CoreLocation
import MapKit
import UIKit

// MARK: - Feature Kind

enum HistoricalMapFeatureKind: String, Codable, Sendable {
    case empire
    case route
    case wall
}

// MARK: - Style

struct HistoricalMapFeatureStyle: Codable, Hashable, Sendable {
    var fillHex: String?
    var strokeHex: String
    var targetAlpha: Double
    var lineWidth: Double

    init(
        fillHex: String? = nil,
        strokeHex: String = "#FF9F4A",
        targetAlpha: Double = 0.5,
        lineWidth: Double = 3
    ) {
        self.fillHex = fillHex
        self.strokeHex = strokeHex
        self.targetAlpha = targetAlpha
        self.lineWidth = lineWidth
    }
}

// MARK: - Feature

struct HistoricalMapFeature: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    var shortName: String?
    let kind: HistoricalMapFeatureKind
    let activeYearStart: Double
    let activeYearEnd: Double
    let fadeInStart: Double?
    let fadeOutEnd: Double?
    /// Coordinate pairs as `[latitude, longitude]`.
    let coordinates: [[Double]]
    let style: HistoricalMapFeatureStyle

    var fadeInBoundary: Double { fadeInStart ?? activeYearStart }
    var fadeOutBoundary: Double { fadeOutEnd ?? activeYearEnd }

    var displayLabel: String {
        if let shortName, !shortName.isEmpty { return shortName }
        return name
            .replacingOccurrences(of: " (traditional approx.)", with: "")
            .replacingOccurrences(of: " (approx.)", with: "")
    }

    var labelCoordinate: CLLocationCoordinate2D {
        let coords = locationCoordinates()
        guard !coords.isEmpty else { return kCLLocationCoordinate2DInvalid }
        if kind == .route, coords.count >= 2 {
            let midpoint = coords[coords.count / 2]
            return midpoint
        }
        let latitude = coords.map(\.latitude).reduce(0, +) / Double(coords.count)
        let longitude = coords.map(\.longitude).reduce(0, +) / Double(coords.count)
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Opacity at a given year using linear fade-in / hold / fade-out windows.
    ///
    /// - Before `fadeInStart` or after `fadeOutEnd` → 0
    /// - Between `fadeInStart` and `activeYearStart` → ramps 0 → targetAlpha
    /// - Between `activeYearStart` and `activeYearEnd` → targetAlpha
    /// - Between `activeYearEnd` and `fadeOutEnd` → ramps targetAlpha → 0
    func opacity(at year: Double) -> CGFloat {
        guard year >= fadeInBoundary, year <= fadeOutBoundary else { return 0 }

        let target = CGFloat(style.targetAlpha)

        if year < activeYearStart {
            let span = activeYearStart - fadeInBoundary
            guard span > 0 else { return target }
            return target * CGFloat((year - fadeInBoundary) / span)
        }

        if year > activeYearEnd {
            let span = fadeOutBoundary - activeYearEnd
            guard span > 0 else { return target }
            return target * CGFloat(1 - (year - activeYearEnd) / span)
        }

        return target
    }

    func locationCoordinates() -> [CLLocationCoordinate2D] {
        coordinates.compactMap { pair in
            guard pair.count == 2 else { return nil }
            return CLLocationCoordinate2D(latitude: pair[0], longitude: pair[1])
        }
    }

    var boundingMapRect: MKMapRect {
        let points = locationCoordinates().map { MKMapPoint($0) }
        guard let first = points.first else { return .null }
        var rect = MKMapRect(origin: first, size: MKMapSize(width: 0, height: 0))
        for point in points.dropFirst() {
            rect = rect.union(MKMapRect(origin: point, size: MKMapSize(width: 0, height: 0)))
        }
        return rect
    }

    func intersects(_ mapRect: MKMapRect) -> Bool {
        boundingMapRect.intersects(mapRect)
    }
}

// MARK: - Overlay Wrapper

/// Tags a MapKit geometry overlay with its source feature for renderer lookup.
final class HistoricalVectorOverlay: NSObject, MKOverlay {
    let feature: HistoricalMapFeature
    let polygon: MKPolygon?
    let polyline: MKPolyline?

    var coordinate: CLLocationCoordinate2D {
        polygon?.coordinate ?? polyline?.coordinate ?? kCLLocationCoordinate2DInvalid
    }

    var boundingMapRect: MKMapRect {
        polygon?.boundingMapRect ?? polyline?.boundingMapRect ?? .null
    }

    init(feature: HistoricalMapFeature) {
        self.feature = feature
        let coords = feature.locationCoordinates()

        switch feature.kind {
        case .empire, .wall:
            self.polygon = MKPolygon(coordinates: coords, count: coords.count)
            self.polyline = nil
        case .route:
            self.polyline = MKPolyline(coordinates: coords, count: coords.count)
            self.polygon = nil
        }
    }
}

// MARK: - Color Helpers

extension HistoricalMapFeatureStyle {
    var fillUIColor: UIColor {
        guard let fillHex else { return .clear }
        return UIColor(hex: fillHex) ?? UIColor.systemOrange.withAlphaComponent(0.25)
    }

    var strokeUIColor: UIColor {
        UIColor(hex: strokeHex) ?? .systemOrange
    }
}

private extension UIColor {
    convenience init?(hex: String) {
        var sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if sanitized.hasPrefix("#") { sanitized.removeFirst() }
        guard sanitized.count == 6, let value = Int(sanitized, radix: 16) else { return nil }

        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}

// MARK: - Base Map Configuration

/// MKMapView that applies compass insets once (re-applying in `layoutSubviews` causes layout churn).
final class CompassInsetMapView: MKMapView {
    private var didApplyCompassInsets = false
    var onBoundsReady: (() -> Void)?
    private var didReportBoundsReady = false

    override func layoutSubviews() {
        super.layoutSubviews()
        if !didApplyCompassInsets {
            didApplyCompassInsets = true
            HistoricalMapViewConfiguration.applyControlInsets(to: self)
        }

        if !didReportBoundsReady, bounds.width > 1, bounds.height > 1 {
            didReportBoundsReady = true
            onBoundsReady?()
        }
    }
}

enum HistoricalMapViewConfiguration {
    /// Clears the top-trailing Journeys control in `ContentView` (safe area + padding + capsule).
    static let compassTopLayoutMargin: CGFloat = 52

    /// Standard map for fast first paint — avoids satellite tile/style lookups at launch.
    static func configureInitialMap(_ mapView: MKMapView) {
        mapView.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
        applyCommonMapSettings(to: mapView)
    }

    /// Satellite imagery with modern POI, traffic, and buildings stripped away.
    static func upgradeToSatelliteImagery(_ mapView: MKMapView) {
        mapView.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
    }

    /// Legacy entry point — prefers the fast initial configuration.
    static func configureBaseMap(_ mapView: MKMapView) {
        configureInitialMap(mapView)
    }

    private static func applyCommonMapSettings(to mapView: MKMapView) {
        mapView.showsBuildings = false
        mapView.showsTraffic = false
        mapView.pointOfInterestFilter = MKPointOfInterestFilter.excludingAll
        mapView.showsCompass = true
        mapView.isPitchEnabled = true
        mapView.isRotateEnabled = true

        applyControlInsets(to: mapView)
    }

    static func applyControlInsets(to mapView: MKMapView) {
        var margins = mapView.layoutMargins
        margins.top = max(margins.top, compassTopLayoutMargin)
        mapView.layoutMargins = margins
    }

    /// Reserves space for bottom sheets and top chrome so POIs stay in the visible map band.
    static func applyViewportInsets(_ insets: UIEdgeInsets, to mapView: MKMapView) {
        var margins = mapView.layoutMargins
        margins.top = max(insets.top, compassTopLayoutMargin)
        margins.bottom = insets.bottom
        margins.left = insets.left
        margins.right = insets.right
        mapView.layoutMargins = margins
    }
}
