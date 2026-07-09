//
//  ContentView.swift
//  BibleMap3D
//
//  Main screen — full-screen map with draggable scripture reader sheet.
//

import SwiftUI
import UIKit

private enum LayoutMetrics {
    static let timelineHeight: CGFloat = 58
    static let journeyPanelHeight: CGFloat = 104
    static let stackSpacing: CGFloat = 8
    static let stackBottomPadding: CGFloat = 6
    static let topChromeHeight: CGFloat = 48
    static let chromeSpacing: CGFloat = 12
    static let mapClearance: CGFloat = 10

    static func bottomStackHeight(
        totalHeight: CGFloat,
        readerDetent: ScriptureReaderDetent,
        journeyActive: Bool
    ) -> CGFloat {
        var height = readerDetent.height(in: totalHeight) + stackBottomPadding

        if readerDetent != .expanded {
            height += timelineHeight + stackSpacing
        }

        if journeyActive, readerDetent != .expanded {
            height += journeyPanelHeight + stackSpacing
        }

        return height
    }

    static func mapViewportInsets(
        totalHeight: CGFloat,
        readerDetent: ScriptureReaderDetent,
        journeyActive: Bool
    ) -> UIEdgeInsets {
        let stackBottom = bottomStackHeight(
            totalHeight: totalHeight,
            readerDetent: readerDetent,
            journeyActive: journeyActive
        )

        // The stack is translucent and tighter than a full opaque band — scale down so
        // POIs land in the middle of the visible map, not pushed under the status bar.
        let framingBottom = stackBottom * framingBottomInsetScale

        return UIEdgeInsets(
            top: compassClearanceTop,
            left: 12,
            bottom: framingBottom,
            right: 12
        )
    }

    /// Top clearance for the journey badge / compass.
    static let compassClearanceTop: CGFloat = 44

    /// Chrome panels float over the map; full stack height over-estimates occlusion.
    static let framingBottomInsetScale: CGFloat = 0.68

    static func shouldFrameMapForViewport(
        journeyActive: Bool,
        readerDetent: ScriptureReaderDetent
    ) -> Bool {
        journeyActive && readerDetent != .expanded
    }
}

struct ContentView: View {
    @State private var databaseManager = DatabaseManager.shared
    @State private var scriptureStore = ScripturePassageStore.shared
    @State private var journeyController = JourneyPlaybackController()
    @State private var selectedYear: Int = TimelineRange.defaultYear
    @State private var scrollCommand: ScriptureScrollCommand?
    @State private var scrollCommandSequence: UInt64 = 0
    @State private var highlightedReference: ScriptureReference?
    @State private var cameraFlight: MapCameraFlight?
    @State private var cinematicFlight: JourneyCinematicFlight?
    @State private var selectedLocation: BiblicalLocation?
    @State private var isLocationDetailExpanded = false
    @State private var showingAlternativeSites = false
    @State private var showingJourneyPicker = false
    @State private var readerDetent: ScriptureReaderDetent = .compact

    private var activeLocations: [BiblicalLocation] {
        databaseManager.locations(activeIn: selectedYear)
    }

    /// Hide the full pin set during journeys — swapping dozens of SwiftUI-hosted pins freezes the map.
    private var mapLocations: [BiblicalLocation] {
        journeyController.isActive ? [] : activeLocations
    }

    private var journeyScriptureReferences: [ScriptureReference] {
        journeyController.activeJourney?.checkpoints.compactMap(\.scriptureReference) ?? []
    }

    private var activeJourneyCheckpointReference: ScriptureReference? {
        journeyController.currentCheckpoint?.scriptureReference
    }

    private var linkedReferences: [ScriptureReference] {
        databaseManager.linkedScriptureReferences
    }

    private var timelineYearRange: ClosedRange<Int> {
        TimelineRange.clampedRange(from: databaseManager)
    }

    private var visibleAlternativeSites: [AlternativeLocation] {
        guard showingAlternativeSites,
              let selectedLocation,
              selectedLocation.hasAlternativeProposals,
              activeLocations.contains(where: { $0.id == selectedLocation.id })
        else {
            return []
        }
        return selectedLocation.alternativeLocations ?? []
    }

    var body: some View {
        GeometryReader { geometry in
            let totalHeight = geometry.size.height
            let journeyActive = journeyController.isActive
            let bottomStackHeight = LayoutMetrics.bottomStackHeight(
                totalHeight: totalHeight,
                readerDetent: readerDetent,
                journeyActive: journeyActive
            )
            let mapViewportInsets = LayoutMetrics.mapViewportInsets(
                totalHeight: totalHeight,
                readerDetent: readerDetent,
                journeyActive: journeyActive
            )
            let viewportFramingEnabled = LayoutMetrics.shouldFrameMapForViewport(
                journeyActive: journeyActive,
                readerDetent: readerDetent
            )
            let maxJourneyPickerHeight = totalHeight
                - bottomStackHeight
                - LayoutMetrics.topChromeHeight
                - LayoutMetrics.chromeSpacing

            ZStack(alignment: .bottom) {
                mapSection(
                    height: totalHeight,
                    bottomInset: bottomStackHeight + LayoutMetrics.mapClearance,
                    mapViewportInsets: mapViewportInsets,
                    viewportFramingEnabled: viewportFramingEnabled,
                    maxJourneyPickerHeight: maxJourneyPickerHeight
                )

                bottomChrome(totalHeight: totalHeight, journeyActive: journeyActive)
            }
        }
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: readerDetent)
        .onAppear {
            databaseManager.loadIfNeeded()
            scriptureStore.loadIfNeeded()
            if databaseManager.isLoaded {
                scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
            }
        }
        .onChange(of: databaseManager.isLoaded) { _, isLoaded in
            guard isLoaded else { return }
            scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
        }
        .onChange(of: journeyController.isActive) { _, isActive in
            if !isActive {
                cinematicFlight = nil
                scriptureStore.rebuildJourneySections(for: [])
            }
        }
        .onChange(of: journeyController.activeJourney?.id) { _, _ in
            scriptureStore.rebuildJourneySections(for: journeyScriptureReferences)
        }
        .onChange(of: journeyController.currentCheckpointIndex) { _, _ in
            guard journeyController.isActive else { return }
            syncJourneyCheckpointPresentation()
        }
        .onChange(of: scriptureStore.isLoaded) { _, isLoaded in
            guard isLoaded, journeyController.isActive else { return }
            scriptureStore.rebuildJourneySections(for: journeyScriptureReferences)
            syncJourneyCheckpointPresentation()
        }
        .onChange(of: selectedYear) { _, _ in
            if !journeyController.isActive {
                dismissLocationDetail()
            }
        }
    }

    // MARK: - Bottom Chrome

    @ViewBuilder
    private func bottomChrome(totalHeight: CGFloat, journeyActive: Bool) -> some View {
        VStack(spacing: LayoutMetrics.stackSpacing) {
            if journeyActive, readerDetent != .expanded {
                JourneyActivePanel(
                    controller: journeyController,
                    onCinematicFlightRequested: { flight in
                        dismissLocationDetail()
                        cinematicFlight = flight
                    },
                    onScrollToScripture: { scrollToScripture($0, expandReader: true, animated: true) },
                    onCheckpointScripture: { scrollToScripture($0, expandReader: false, animated: false) }
                )
                .frame(height: LayoutMetrics.journeyPanelHeight)
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if readerDetent != .expanded {
                TimelineSliderView(
                    selectedYear: $selectedYear,
                    yearRange: timelineYearRange
                )
                .frame(height: LayoutMetrics.timelineHeight)
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            SlidableScriptureReaderPanel(
                totalHeight: totalHeight,
                detent: $readerDetent,
                linkedReferences: linkedReferences,
                journeyReferences: journeyScriptureReferences,
                journeyCheckpointReference: activeJourneyCheckpointReference,
                scrollCommand: $scrollCommand,
                highlightedReference: $highlightedReference,
                onVerseTapped: handleVerseTapped,
                onScrollRequested: { scrollToScripture($0, expandReader: true, animated: true) }
            )
            .padding(.horizontal, readerDetent == .expanded ? 0 : 8)
        }
        .padding(.bottom, readerDetent == .expanded ? 0 : LayoutMetrics.stackBottomPadding)
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: journeyActive)
    }

    // MARK: - Map Section

    @ViewBuilder
    private func mapSection(
        height: CGFloat,
        bottomInset: CGFloat,
        mapViewportInsets: UIEdgeInsets,
        viewportFramingEnabled: Bool,
        maxJourneyPickerHeight: CGFloat
    ) -> some View {
        ZStack(alignment: .bottom) {
            BibleMapView(
                locations: mapLocations,
                alternativeSites: visibleAlternativeSites,
                journeyCheckpoints: journeyController.activeJourney?.checkpoints ?? [],
                journeyTrail: journeyController.trailCoordinates,
                currentJourneyCheckpointIndex: journeyController.currentCheckpointIndex,
                selectedYear: $selectedYear,
                cameraFlight: $cameraFlight,
                cinematicFlight: $cinematicFlight,
                activeJourneyID: journeyController.activeJourney?.id,
                selectedLocationID: selectedLocation?.id,
                mapViewportInsets: mapViewportInsets,
                viewportFramingEnabled: viewportFramingEnabled,
                onLocationTapped: handleLocationTapped,
                onCinematicFlightComplete: { advancesCheckpoint in
                    journeyController.handleFlightCompletion(advancesCheckpoint: advancesCheckpoint)
                }
            )

            VStack(spacing: 8) {
                if let selectedLocation, !journeyController.isActive, readerDetent != .expanded {
                    LocationDetailCard(
                        location: selectedLocation,
                        isExpanded: $isLocationDetailExpanded,
                        showingAlternativeSites: $showingAlternativeSites,
                        highlightedReference: $highlightedReference,
                        onScriptureTapped: { scrollToScripture($0, expandReader: true) },
                        onDismiss: dismissLocationDetail
                    )
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, bottomInset)
            .animation(.spring(response: 0.45, dampingFraction: 0.86), value: selectedLocation?.id)
            .animation(.spring(response: 0.45, dampingFraction: 0.86), value: isLocationDetailExpanded)
        }
        .frame(height: height)
        .overlay(alignment: .top) {
            topChrome(maxJourneyPickerHeight: maxJourneyPickerHeight)
        }
    }

    private func topChrome(maxJourneyPickerHeight: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let loadError = databaseManager.loadError {
                    Text(loadError.localizedDescription)
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                } else {
                    activeLocationBadge
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !journeyController.isActive {
                ScriptureJourneyLauncher(
                    showingJourneyPicker: $showingJourneyPicker,
                    maxPickerHeight: maxJourneyPickerHeight,
                    onSelectJourney: startJourney
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var activeLocationBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: journeyController.isActive ? "map.fill" : "mappin.and.ellipse")
                .font(.caption.weight(.semibold))
            if journeyController.isActive {
                Text(journeyController.activeJourney?.title ?? "Journey")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            } else {
                Text("\(activeLocations.count)/\(databaseManager.locations.count) active")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: - Map ↔ Scripture Bridge

    private func handleLocationTapped(_ location: BiblicalLocation) {
        guard !journeyController.isActive else { return }

        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            showingJourneyPicker = false
            if selectedLocation?.id == location.id {
                dismissLocationDetail()
                return
            }
            selectedLocation = location
            showingAlternativeSites = false
            isLocationDetailExpanded = false
            readerDetent.expandForScriptureNavigation()
        }

        guard let primaryReference = location.scriptureReferences.first else { return }
        scrollToScripture(primaryReference)
    }

    private func handleVerseTapped(_ reference: ScriptureReference) {
        guard let location = databaseManager.location(matching: reference) else { return }
        highlightedReference = reference
        cameraFlight = MapCameraFlight(coordinate: location.coordinate)

        guard !journeyController.isActive else { return }

        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            selectedLocation = location
            showingAlternativeSites = false
            isLocationDetailExpanded = false
            readerDetent = .compact
        }
    }

    private func scrollToScripture(
        _ reference: ScriptureReference,
        expandReader: Bool = true,
        animated: Bool = true
    ) {
        if expandReader {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                if journeyController.isActive {
                    if readerDetent == .minimized {
                        readerDetent = .compact
                    }
                } else {
                    readerDetent.expandForScriptureNavigation()
                }
            }
        }

        highlightedReference = reference
        scrollCommandSequence &+= 1
        scrollCommand = ScriptureScrollCommand(
            reference: reference,
            sequence: scrollCommandSequence,
            animated: animated
        )
    }

    private func issueScrollCommand(
        for reference: ScriptureReference,
        animated: Bool
    ) {
        highlightedReference = reference
        scrollCommandSequence &+= 1
        scrollCommand = ScriptureScrollCommand(
            reference: reference,
            sequence: scrollCommandSequence,
            animated: animated
        )
    }

    private func startJourney(_ journey: BiblicalJourney) {
        cinematicFlight = nil

        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            showingJourneyPicker = false
            dismissLocationDetail()
            journeyController.start(journey)
            readerDetent = .minimized
        }

        if let firstYear = journey.checkpoints.first?.year {
            selectedYear = min(max(firstYear, timelineYearRange.lowerBound), timelineYearRange.upperBound)
        }

        scriptureStore.rebuildJourneySections(
            for: journey.checkpoints.compactMap(\.scriptureReference)
        )

        syncJourneyCheckpointPresentation()

        if let firstCheckpoint = journey.checkpoints.first {
            cinematicFlight = JourneyCinematicFlight(
                from: firstCheckpoint.coordinate,
                to: firstCheckpoint.coordinate,
                duration: 2.8,
                completesLeg: false
            )
        }
    }

    private func syncJourneyCheckpointPresentation() {
        guard journeyController.isActive,
              let checkpoint = journeyController.currentCheckpoint,
              let reference = checkpoint.scriptureReference else { return }

        selectedYear = min(
            max(checkpoint.year, timelineYearRange.lowerBound),
            timelineYearRange.upperBound
        )

        issueScrollCommand(for: reference, animated: false)
    }

    private func dismissLocationDetail() {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            selectedLocation = nil
            isLocationDetailExpanded = false
            showingAlternativeSites = false
        }
    }
}

#Preview {
    ContentView()
}
