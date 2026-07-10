//
//  HistoricalVectorMapView.swift
//  BibleMap3D
//
//  Standalone UIKit-bridged map with historical vector overlays and year morphing.
//

import MapKit
import SwiftUI

/// Drop-in map that cross-fades empire polygons and route polylines by year.
struct HistoricalVectorMapView: UIViewRepresentable {
    @Binding var currentYear: Double
    var features: [HistoricalMapFeature]

    var initialRegion: MKCoordinateRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 31.7683, longitude: 35.2137),
        span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)
    )

    func makeCoordinator() -> Coordinator {
        Coordinator(features: features)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = CompassInsetMapView(frame: .zero)
        mapView.delegate = context.coordinator
        HistoricalMapViewConfiguration.configureBaseMap(mapView)

        if !context.coordinator.hasSetInitialRegion {
            mapView.setRegion(initialRegion, animated: false)
            context.coordinator.hasSetInitialRegion = true
        }

        context.coordinator.vectorController.applyYear(currentYear, on: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.vectorController.syncFeatures(features, on: mapView)
        context.coordinator.vectorController.applyYear(currentYear, on: mapView, allowSameYear: true)
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate {
        let vectorController: HistoricalVectorOverlayController
        fileprivate var hasSetInitialRegion = false

        init(features: [HistoricalMapFeature]) {
            self.vectorController = HistoricalVectorOverlayController(features: features)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let renderer = vectorController.renderer(for: overlay) {
                if let vectorOverlay = overlay as? HistoricalVectorOverlay {
                    vectorController.refreshRendererAlpha(for: vectorOverlay.feature.id)
                }
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            vectorController.refreshViewport(on: mapView)
        }
    }
}

#Preview {
    struct PreviewContainer: View {
        @State private var year = -1200.0

        var body: some View {
            VStack(spacing: 0) {
                HistoricalVectorMapView(
                    currentYear: $year,
                    features: HistoricalMapFeatureStore.allFeatures
                )
                .ignoresSafeArea(edges: .top)

                Slider(value: $year, in: -2500...100, step: 1)
                    .padding()
            }
        }
    }

    return PreviewContainer()
}
