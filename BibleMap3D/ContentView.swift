//
//  ContentView.swift
//  BibleMap3D
//
//  Main screen — full-screen map with draggable scripture reader sheet.
//

import SwiftUI
import UIKit

private enum LayoutMetrics {
    static let timelineHeight: CGFloat = 50
    static let ancientBordersToggleHeight: CGFloat = 32
    static let timelineStackHeight: CGFloat = timelineHeight + ancientBordersToggleHeight
    static let journeyPanelHeight: CGFloat = 104
    static let stackSpacing: CGFloat = 8
    static let stackBottomPadding: CGFloat = 6
    static let readerSheetHorizontalInset: CGFloat = 8
    static let trialBannerHeight: CGFloat = 40
    static let topChromeHeight: CGFloat = 52
    static let chromeSpacing: CGFloat = 12
    static let mapClearance: CGFloat = 10

    static func bottomStackHeight(
        totalHeight: CGFloat,
        sheetHeight: CGFloat,
        journeyActive: Bool,
        showsTimelineChrome: Bool,
        bottomPadding: CGFloat
    ) -> CGFloat {
        var height = sheetHeight + bottomPadding

        if showsTimelineChrome {
            height += timelineStackHeight + stackSpacing
        }

        if journeyActive, showsTimelineChrome {
            height += journeyPanelHeight + stackSpacing
        }

        return height
    }

    static func mapViewportInsets(
        totalHeight: CGFloat,
        sheetHeight: CGFloat,
        journeyActive: Bool,
        showsTimelineChrome: Bool,
        bottomPadding: CGFloat
    ) -> UIEdgeInsets {
        let stackBottom = bottomStackHeight(
            totalHeight: totalHeight,
            sheetHeight: sheetHeight,
            journeyActive: journeyActive,
            showsTimelineChrome: showsTimelineChrome,
            bottomPadding: bottomPadding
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
    @Environment(PremiumAccessController.self) private var premiumAccess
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
    @State private var showingPaywall = false
    @State private var showingSearch = false
    @State private var showingFavorites = false
    @State private var favoriteLocations = FavoriteLocationsStore.shared
    @State private var showingDailyInspiration = false
    @State private var searchQuery = ""
    @Bindable private var appPreferences = AppPreferences.shared
    @State private var showingSettings = false
    @State private var showingJourneyCompletion = false
    @State private var showingJourneyResume = false
    @State private var pendingJourney: BiblicalJourney?
    @State private var resumeCheckpointIndex = 0
    @State private var readerDetent: ScriptureReaderDetent = .compact
    @State private var liveReaderHeight: CGFloat?
    @State private var mapDidRender = false
    @State private var launchComplete = false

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
        guard premiumAccess.canAccess(.alternativeSites),
              showingAlternativeSites,
              let selectedLocation,
              selectedLocation.hasAlternativeProposals,
              activeLocations.contains(where: { $0.id == selectedLocation.id })
        else {
            return []
        }
        return selectedLocation.alternativeLocations ?? []
    }

    private var visibleHistoricalFeatures: [HistoricalMapFeature] {
        guard premiumAccess.canAccess(.historicalLayers), appPreferences.ancientBordersEnabled else {
            return []
        }
        return HistoricalMapFeatureStore.allFeatures
    }

    var body: some View {
        GeometryReader { geometry in
            let totalHeight = geometry.size.height
            let journeyActive = journeyController.isActive
            let trialBannerVisible = premiumAccess.shouldShowTrialBanner && !journeyActive
            let showsTimelineChrome = shouldShowTimelineChrome(totalHeight: totalHeight)
            let readerSheetHeight = liveReaderHeight ?? readerDetent.height(in: totalHeight)
            let readerBottomPadding = LayoutMetrics.stackBottomPadding
            let reservedAboveReader = reservedHeightAboveReader(
                totalHeight: totalHeight,
                journeyActive: journeyActive,
                trialBannerVisible: trialBannerVisible,
                showsTimelineChrome: showsTimelineChrome
            )
            let bottomStackHeight = LayoutMetrics.bottomStackHeight(
                totalHeight: totalHeight,
                sheetHeight: readerSheetHeight,
                journeyActive: journeyActive,
                showsTimelineChrome: showsTimelineChrome,
                bottomPadding: readerBottomPadding
            )
            let mapViewportInsets = LayoutMetrics.mapViewportInsets(
                totalHeight: totalHeight,
                sheetHeight: readerSheetHeight,
                journeyActive: journeyActive,
                showsTimelineChrome: showsTimelineChrome,
                bottomPadding: readerBottomPadding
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

                VStack(spacing: LayoutMetrics.stackSpacing) {
                    if trialBannerVisible {
                        TrialBannerView(daysRemaining: premiumAccess.trialDaysRemaining) {
                            showingPaywall = true
                        }
                        .padding(.horizontal, AppSpacing.screenHorizontal)
                    }

                    bottomChrome(
                        totalHeight: totalHeight,
                        journeyActive: journeyActive,
                        showsTimelineChrome: showsTimelineChrome,
                        reservedAboveReader: reservedAboveReader
                    )
                }
                .frame(maxHeight: totalHeight, alignment: .bottom)
                .clipped()
            }
        }
        .overlay {
            if !launchComplete {
                LaunchSplashView()
                    .transition(.opacity)
                    .zIndex(1000)
            }
        }
        .task {
            // Safety net: never let the splash outstay a reasonable launch window,
            // even if the map never reports a finished render (e.g. offline tiles).
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !launchComplete {
                withAnimation(.easeOut(duration: 0.35)) { launchComplete = true }
            }
        }
        .onChange(of: readerDetent) { _, _ in
            liveReaderHeight = nil
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingPaywall) {
            SubscriptionPaywallView(premium: premiumAccess)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingDailyInspiration) {
            DailyInspirationSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsSheet(premium: premiumAccess)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingJourneyCompletion) {
            if let journey = journeyController.activeJourney {
                JourneyCompletionSheet(
                    journey: journey,
                    onReplay: {
                        showingJourneyCompletion = false
                        journeyController.restartCurrentJourney()
                        flyToCurrentCheckpointIntro()
                    },
                    onNextJourney: { next in
                        showingJourneyCompletion = false
                        journeyController.exit()
                        // Defer the new journey's start to the next runloop so the
                        // exit() teardown (map/coordinator reset, cleared cinematic
                        // flight state) fully settles first. Running exit() + start()
                        // in the same SwiftUI transaction coalesced the journey
                        // switch and left the second journey's hands-free
                        // auto-advance flight stuck after checkpoint 0. Deferring
                        // makes this path behave exactly like the journey picker.
                        DispatchQueue.main.async {
                            startJourney(next)
                        }
                    },
                    onDismiss: {
                        showingJourneyCompletion = false
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingJourneyResume) {
            if let journey = pendingJourney {
                JourneyResumeSheet(
                    journey: journey,
                    checkpointIndex: resumeCheckpointIndex,
                    onResume: {
                        showingJourneyResume = false
                        beginJourney(journey, resumeAt: resumeCheckpointIndex)
                        pendingJourney = nil
                    },
                    onRestart: {
                        showingJourneyResume = false
                        JourneyProgressStore.clear(journeyID: journey.id)
                        beginJourney(journey, resumeAt: 0)
                        pendingJourney = nil
                    }
                )
            }
        }
        .onAppear {
            if databaseManager.isLoaded {
                scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
            }
            wireJourneyHandlers()
        }
        .onReceive(NotificationCenter.default.publisher(for: .dailyInspirationNotificationOpened)) { notification in
            handleDailyInspirationNotification(notification.userInfo)
            showingDailyInspiration = true
        }
        .onChange(of: databaseManager.isLoaded) { _, isLoaded in
            guard isLoaded else { return }
            Task { @MainActor in
                scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
            }
            updateLaunchState()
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
        .onChange(of: journeyController.didCompleteJourney) { _, completed in
            guard completed else { return }
            showingJourneyCompletion = true
        }
        .onChange(of: journeyController.currentCheckpointIndex) { _, _ in
            guard journeyController.isActive else { return }
            syncJourneyCheckpointPresentation()
            journeyController.speakAtCurrentCheckpointIfNeeded()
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
        .onChange(of: premiumAccess.hasFullAccess) { _, hasAccess in
            guard !hasAccess else { return }
            showingAlternativeSites = false
            appPreferences.ancientBordersEnabled = false
            if journeyController.isActive,
               let journeyID = journeyController.activeJourney?.id,
               !premiumAccess.canAccessJourney(id: journeyID) {
                journeyController.exit()
            }
        }
    }

    // MARK: - Bottom Chrome

    private func shouldShowTimelineChrome(totalHeight: CGFloat) -> Bool {
        guard readerDetent != .expanded else { return false }
        let sheetHeight = liveReaderHeight ?? readerDetent.height(in: totalHeight)
        let compactHeight = ScriptureReaderDetent.compact.height(in: totalHeight)
        return sheetHeight <= compactHeight + 24
    }

    private func reservedHeightAboveReader(
        totalHeight: CGFloat,
        journeyActive: Bool,
        trialBannerVisible: Bool,
        showsTimelineChrome: Bool
    ) -> CGFloat {
        var reserved: CGFloat = 0

        if trialBannerVisible {
            reserved += LayoutMetrics.trialBannerHeight + LayoutMetrics.stackSpacing
        }

        if showsTimelineChrome {
            reserved += LayoutMetrics.timelineStackHeight + LayoutMetrics.stackSpacing
        }

        if journeyActive, showsTimelineChrome {
            reserved += LayoutMetrics.journeyPanelHeight + LayoutMetrics.stackSpacing
        }

        reserved += LayoutMetrics.stackBottomPadding

        return reserved
    }

    @ViewBuilder
    private func bottomChrome(
        totalHeight: CGFloat,
        journeyActive: Bool,
        showsTimelineChrome: Bool,
        reservedAboveReader: CGFloat
    ) -> some View {
        VStack(spacing: LayoutMetrics.stackSpacing) {
            if journeyActive, showsTimelineChrome {
                JourneyActivePanel(
                    controller: journeyController,
                    onCinematicFlightRequested: { flight in
                        dismissLocationDetail()
                        journeyController.notifyCinematicFlightStarted()
                        cinematicFlight = flight
                    },
                    onScrollToScripture: { scrollToScripture($0, expandReader: true, animated: true) },
                    onCheckpointScripture: { scrollToScripture($0, expandReader: false, animated: false) }
                )
                .frame(height: LayoutMetrics.journeyPanelHeight)
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showsTimelineChrome {
                VStack(spacing: LayoutMetrics.stackSpacing) {
                    HStack {
                        AncientBordersToggle(
                            isEnabled: $appPreferences.ancientBordersEnabled,
                            isPremium: premiumAccess.canAccess(.historicalLayers),
                            onPremiumRequired: { showingPaywall = true }
                        )
                        Spacer()
                    }
                    .frame(height: LayoutMetrics.ancientBordersToggleHeight)
                    .padding(.horizontal, 12)

                    TimelineSliderView(
                        selectedYear: $selectedYear,
                        yearRange: timelineYearRange
                    )
                    .frame(height: LayoutMetrics.timelineHeight)
                    .padding(.horizontal, 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            SlidableScriptureReaderPanel(
                totalHeight: totalHeight,
                reservedHeightAboveSheet: reservedAboveReader,
                detent: $readerDetent,
                onDisplayedHeightChange: { liveReaderHeight = $0 },
                linkedReferences: linkedReferences,
                journeyReferences: journeyScriptureReferences,
                journeyCheckpointReference: activeJourneyCheckpointReference,
                scrollCommand: $scrollCommand,
                highlightedReference: $highlightedReference,
                onVerseTapped: handleVerseTapped,
                onScrollRequested: { scrollToScripture($0, expandReader: true, animated: true) }
            )
            .padding(.horizontal, LayoutMetrics.readerSheetHorizontalInset)
        }
        .padding(.bottom, LayoutMetrics.stackBottomPadding)
        .animation(AppMotion.fluidSpring, value: journeyActive)
    }

    // MARK: - Map Section

    @ViewBuilder
    /// Lifts the launch splash once the map has drawn its first frame *and* the
    /// location database is ready, so users never see bare placeholders.
    private func updateLaunchState() {
        guard !launchComplete, mapDidRender, databaseManager.isLoaded else { return }
        withAnimation(.easeOut(duration: 0.35)) { launchComplete = true }
    }

    private func mapSection(
        height: CGFloat,
        bottomInset: CGFloat,
        mapViewportInsets: UIEdgeInsets,
        viewportFramingEnabled: Bool,
        maxJourneyPickerHeight: CGFloat
    ) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.07, blue: 0.12),
                    Color(red: 0.10, green: 0.11, blue: 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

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
                historicalFeatures: visibleHistoricalFeatures,
                onLocationTapped: handleLocationTapped,
                onCinematicFlightComplete: { advancesCheckpoint in
                    journeyController.handleFlightCompletion(advancesCheckpoint: advancesCheckpoint)
                },
                onMapReady: {
                    mapDidRender = true
                    updateLaunchState()
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 8) {
                if let selectedLocation, !journeyController.isActive, readerDetent != .expanded {
                    LocationDetailCard(
                        location: selectedLocation,
                        selectedYear: selectedYear,
                        database: databaseManager,
                        isExpanded: $isLocationDetailExpanded,
                        showingAlternativeSites: $showingAlternativeSites,
                        highlightedReference: $highlightedReference,
                        premium: premiumAccess,
                        onPremiumRequired: { showingPaywall = true },
                        onScriptureTapped: { scrollToScripture($0, expandReader: true) },
                        onRelatedPlaceTapped: handleRelatedPlaceTapped,
                        onDismiss: dismissLocationDetail
                    )
                    .padding(.horizontal, AppSpacing.screenHorizontal)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, bottomInset)
            .animation(AppMotion.fluidSpring, value: selectedLocation?.id)
            .animation(AppMotion.fluidSpring, value: isLocationDetailExpanded)
        }
        .frame(height: height)
        .overlay(alignment: .top) {
            topChrome(maxJourneyPickerHeight: maxJourneyPickerHeight)
        }
        .overlay(alignment: .top) {
            if showingFavorites {
                FavoritesOverlay(
                    isPresented: $showingFavorites,
                    database: databaseManager,
                    favorites: favoriteLocations,
                    onSelectLocation: handleSearchLocationSelected
                )
                .padding(.horizontal, AppSpacing.screenHorizontal)
                .padding(.top, LayoutMetrics.topChromeHeight + AppSpacing.xs)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(300)
            } else if showingSearch {
                SearchOverlay(
                    isPresented: $showingSearch,
                    query: $searchQuery,
                    database: databaseManager,
                    scriptureStore: scriptureStore,
                    onSelectLocation: handleSearchLocationSelected,
                    onSelectScripture: handleSearchScriptureSelected
                )
                .padding(.horizontal, AppSpacing.screenHorizontal)
                .padding(.top, LayoutMetrics.topChromeHeight + AppSpacing.xs)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(300)
            }
        }
        .animation(AppMotion.fluidSpring, value: showingSearch)
        .animation(AppMotion.fluidSpring, value: showingFavorites)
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
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.body.weight(.semibold))
                }
                .chromeIconButton()
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")

                if !premiumAccess.hasFullAccess {
                    Button {
                        showingPaywall = true
                    } label: {
                        Image(systemName: "crown.fill")
                            .font(.body.weight(.semibold))
                    }
                    .chromeIconButton()
                    .buttonStyle(.plain)
                    .accessibilityLabel("Premium Explorer Pass")
                }

                Button {
                    withAnimation(AppMotion.fluidSpring) {
                        showingJourneyPicker = false
                        showingSearch = false
                        showingDailyInspiration = true
                    }
                } label: {
                    Image(systemName: "bell.fill")
                        .font(.body.weight(.semibold))
                }
                .chromeIconButton()
                .buttonStyle(.plain)
                .accessibilityLabel("Daily inspiration notifications")

                Button {
                    withAnimation(AppMotion.fluidSpring) {
                        showingJourneyPicker = false
                        showingSearch = false
                        showingFavorites.toggle()
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "star.fill")
                            .font(.body.weight(.semibold))

                        if favoriteLocations.count > 0 {
                            Text(favoriteLocations.count > 9 ? "9+" : "\(favoriteLocations.count)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Circle().fill(Color.orange))
                                .offset(x: 8, y: -8)
                        }
                    }
                }
                .chromeIconButton()
                .buttonStyle(.plain)
                .accessibilityLabel("Favorite locations")

                Button {
                    withAnimation(AppMotion.fluidSpring) {
                        showingJourneyPicker = false
                        showingFavorites = false
                        showingSearch.toggle()
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.body.weight(.semibold))
                }
                .chromeIconButton()
                .buttonStyle(.plain)
                .accessibilityLabel("Search places and scripture")

                ScriptureJourneyLauncher(
                    showingJourneyPicker: $showingJourneyPicker,
                    maxPickerHeight: maxJourneyPickerHeight,
                    premium: premiumAccess,
                    onPremiumRequired: { showingPaywall = true },
                    onSelectJourney: startJourney
                )
                .zIndex(showingJourneyPicker ? 50 : 0)
            }
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.top, AppSpacing.xs)
    }

    private var activeLocationBadge: some View {
        HStack(spacing: 6) {
            if databaseManager.isLoading {
                ProgressView()
                    .controlSize(.small)
                Text("Loading places…")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            } else {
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
        }
        .foregroundStyle(.primary)
        .chromeCapsule()
    }

    // MARK: - Map ↔ Scripture Bridge

    private func handleLocationTapped(_ location: BiblicalLocation) {
        guard !journeyController.isActive else { return }

        withAnimation(AppMotion.fluidSpring) {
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

    private func handleRelatedPlaceTapped(_ location: BiblicalLocation) {
        guard !journeyController.isActive else { return }

        withAnimation(AppMotion.fluidSpring) {
            selectedLocation = location
            showingAlternativeSites = false
            isLocationDetailExpanded = true
            readerDetent.expandForScriptureNavigation()
        }

        cameraFlight = MapCameraFlight(coordinate: location.coordinate)

        if let reference = location.scriptureReferences.first {
            scrollToScripture(reference)
        }
    }

    private func handleVerseTapped(_ reference: ScriptureReference) {
        guard let location = databaseManager.location(matching: reference) else { return }
        highlightedReference = reference
        cameraFlight = MapCameraFlight(coordinate: location.coordinate)

        guard !journeyController.isActive else { return }

        withAnimation(AppMotion.fluidSpring) {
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
            withAnimation(AppMotion.fluidSpring) {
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
        guard premiumAccess.canAccessJourney(id: journey.id) else {
            showingJourneyPicker = false
            showingPaywall = true
            return
        }

        if let progress = JourneyProgressStore.progress(for: journey.id),
           progress.checkpointIndex > 0 {
            pendingJourney = journey
            resumeCheckpointIndex = progress.checkpointIndex
            showingJourneyResume = true
            showingJourneyPicker = false
            return
        }

        beginJourney(journey, resumeAt: 0)
    }

    private func beginJourney(_ journey: BiblicalJourney, resumeAt checkpointIndex: Int) {
        cinematicFlight = nil

        withAnimation(AppMotion.fluidSpring) {
            showingJourneyPicker = false
            dismissLocationDetail()
            journeyController.start(journey, resumeAt: checkpointIndex)
            readerDetent = .minimized
        }

        if let checkpoint = journey.checkpoints[safe: checkpointIndex] ?? journey.checkpoints.first {
            selectedYear = min(
                max(checkpoint.year, timelineYearRange.lowerBound),
                timelineYearRange.upperBound
            )
        }

        scriptureStore.rebuildJourneySections(
            for: journey.checkpoints.compactMap(\.scriptureReference)
        )

        syncJourneyCheckpointPresentation()
        flyToCurrentCheckpointIntro()
    }

    private func flyToCurrentCheckpointIntro() {
        guard let checkpoint = journeyController.currentCheckpoint else { return }
        journeyController.notifyCinematicFlightStarted()
        cinematicFlight = JourneyCinematicFlight(
            from: checkpoint.coordinate,
            to: checkpoint.coordinate,
            duration: 2.8,
            completesLeg: false
        )
    }

    private func wireJourneyHandlers() {
        journeyController.onRequestAutoAdvance = {
            guard let flight = journeyController.beginNextLeg() else { return nil }
            journeyController.notifyCinematicFlightStarted()
            cinematicFlight = flight
            return flight
        }

        journeyController.onJourneyCompleted = {
            showingJourneyCompletion = true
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
        withAnimation(AppMotion.fluidSpring) {
            selectedLocation = nil
            isLocationDetailExpanded = false
            showingAlternativeSites = false
        }
    }

    private func handleSearchLocationSelected(_ location: BiblicalLocation) {
        withAnimation(AppMotion.fluidSpring) {
            showingJourneyPicker = false
            selectedLocation = location
            showingAlternativeSites = false
            isLocationDetailExpanded = false
            readerDetent.expandForScriptureNavigation()
        }

        selectedYear = min(
            max(location.activeYearStart, timelineYearRange.lowerBound),
            timelineYearRange.upperBound
        )
        cameraFlight = MapCameraFlight(coordinate: location.coordinate)

        if let reference = location.scriptureReferences.first {
            scrollToScripture(reference)
        }
    }

    private func handleSearchScriptureSelected(_ reference: ScriptureReference) {
        highlightedReference = reference
        scrollToScripture(reference, expandReader: true, animated: true)

        if let location = databaseManager.location(matching: reference) {
            withAnimation(AppMotion.fluidSpring) {
                selectedLocation = location
                showingAlternativeSites = false
                isLocationDetailExpanded = false
                readerDetent.expandForScriptureNavigation()
            }
            selectedYear = min(
                max(location.activeYearStart, timelineYearRange.lowerBound),
                timelineYearRange.upperBound
            )
            cameraFlight = MapCameraFlight(coordinate: location.coordinate)
        }
    }

    private func handleDailyInspirationNotification(_ userInfo: [AnyHashable: Any]?) {
        guard let userInfo,
              let book = userInfo["book"] as? String,
              let chapter = userInfo["chapter"] as? Int,
              let verse = userInfo["verse"] as? Int else { return }

        let reference = ScriptureReference(book: book, chapter: chapter, verse: verse)
        highlightedReference = reference
        scrollToScripture(reference, expandReader: true, animated: true)

        if let location = databaseManager.location(matching: reference) {
            withAnimation(AppMotion.fluidSpring) {
                selectedLocation = location
                showingAlternativeSites = false
                isLocationDetailExpanded = false
                readerDetent.expandForScriptureNavigation()
            }
            selectedYear = min(
                max(location.activeYearStart, timelineYearRange.lowerBound),
                timelineYearRange.upperBound
            )
            cameraFlight = MapCameraFlight(coordinate: location.coordinate)
        }
    }
}

#Preview {
    ContentView()
        .environment(PremiumAccessController.shared)
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
