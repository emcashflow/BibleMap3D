//
//  BiblicalJourneyModels.swift
//  BibleMap3D
//
//  Guided narrative journeys with sequential geographic checkpoints.
//

import CoreLocation
import Foundation
import Observation
import AVFoundation

// MARK: - Journey Checkpoint

/// A single stop along a scripted biblical journey.
struct JourneyCheckpoint: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let name: String
    let localizedName: String?
    let latitude: Double
    let longitude: Double
    let year: Int
    let narrativeNote: String
    let scriptureReference: ScriptureReference?

    init(
        id: UUID = UUID(),
        name: String,
        localizedName: String? = nil,
        latitude: Double,
        longitude: Double,
        year: Int,
        narrativeNote: String,
        scriptureReference: ScriptureReference? = nil
    ) {
        self.id = id
        self.name = name
        self.localizedName = localizedName
        self.latitude = latitude
        self.longitude = longitude
        self.year = year
        self.narrativeNote = narrativeNote
        self.scriptureReference = scriptureReference
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    func withID(_ id: UUID) -> JourneyCheckpoint {
        JourneyCheckpoint(
            id: id,
            name: name,
            localizedName: localizedName,
            latitude: latitude,
            longitude: longitude,
            year: year,
            narrativeNote: narrativeNote,
            scriptureReference: scriptureReference
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, name, localizedName, latitude, longitude, year, narrativeNote, scriptureReference
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        localizedName = try container.decodeIfPresent(String.self, forKey: .localizedName)
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
        year = try container.decode(Int.self, forKey: .year)
        narrativeNote = try container.decode(String.self, forKey: .narrativeNote)
        scriptureReference = try container.decodeIfPresent(ScriptureReference.self, forKey: .scriptureReference)
    }
}

// MARK: - Biblical Journey

/// A sequenced narrative path across biblical geography.
struct BiblicalJourney: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let summary: String
    let category: String
    let sortOrder: Int
    let checkpoints: [JourneyCheckpoint]

    init(
        id: String,
        title: String,
        subtitle: String,
        summary: String,
        category: String = "Scripture",
        sortOrder: Int = 0,
        checkpoints: [JourneyCheckpoint]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.summary = summary
        self.category = category
        self.sortOrder = sortOrder
        self.checkpoints = checkpoints
    }

    var checkpointCount: Int { checkpoints.count }

    var isFreeJourney: Bool {
        FreemiumJourneys.isFreeJourney(id: id)
    }

    var formattedYearSpan: String? {
        guard let first = checkpoints.first?.year, let last = checkpoints.last?.year else { return nil }
        return "\(HistoricalYear.format(first)) – \(HistoricalYear.format(last))"
    }
}

// MARK: - Stable Checkpoint IDs

private extension UUID {
    static func stableJourneyCheckpointID(journeyID: String, index: Int) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        let seed = "journey-checkpoint:\(journeyID):\(index)"
        for (offset, byte) in seed.utf8.enumerated() where offset < 16 {
            bytes[offset] = byte
        }
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3],
                bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11],
                bytes[12], bytes[13], bytes[14], bytes[15]
            )
        )
    }
}

// MARK: - Cinematic Flight Request

/// A slow, cinematic camera move between two journey checkpoints.
struct JourneyCinematicFlight: Equatable {
    let token: UUID
    let from: CLLocationCoordinate2D
    let to: CLLocationCoordinate2D
    let duration: TimeInterval
    /// When false (intro zoom), completing the flight does not advance the checkpoint index.
    let completesLeg: Bool

    init(
        from: CLLocationCoordinate2D,
        to: CLLocationCoordinate2D,
        duration: TimeInterval? = nil,
        completesLeg: Bool = true
    ) {
        self.token = UUID()
        self.from = from
        self.to = to
        self.duration = duration ?? Self.recommendedDuration(from: from, to: to)
        self.completesLeg = completesLeg
    }

    static func recommendedDuration(
        from: CLLocationCoordinate2D,
        to: CLLocationCoordinate2D
    ) -> TimeInterval {
        let fromLocation = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let toLocation = CLLocation(latitude: to.latitude, longitude: to.longitude)
        let groundDistance = fromLocation.distance(from: toLocation)
        if groundDistance < 1_000 {
            return 2.8
        }
        return min(max(groundDistance / 175_000 * 5.5, 3.2), 8.5)
    }

    static func == (lhs: JourneyCinematicFlight, rhs: JourneyCinematicFlight) -> Bool {
        lhs.token == rhs.token
    }
}

// MARK: - Playback Controller

@MainActor
@Observable
final class JourneyPlaybackController {
    private(set) var activeJourney: BiblicalJourney?
    private(set) var currentCheckpointIndex: Int = 0
    private(set) var trailCoordinates: [CLLocationCoordinate2D] = []
    private(set) var isFlying = false
    var isNarrationEnabled = false
    private(set) var didCompleteJourney = false

    private var lastNarratedCheckpointIndex: Int?
    private var narrationTask: Task<Void, Never>?
    private var autoAdvanceTask: Task<Void, Never>?
    private var hasShownCompletion = false
    private var pendingAutoAdvance = false

    /// Called when narration finishes and hands-free mode may advance the journey.
    var onRequestAutoAdvance: (() -> JourneyCinematicFlight?)?
    var onJourneyCompleted: (() -> Void)?

    var narrationVoiceLabel: String {
        JourneyNarrationEngine.shared.activeVoiceLabel
    }

    var narrationStatusMessage: String? {
        JourneyNarrationEngine.shared.lastErrorMessage
    }

    var isActive: Bool { activeJourney != nil }

    var currentCheckpoint: JourneyCheckpoint? {
        guard let journey = activeJourney, currentCheckpointIndex < journey.checkpoints.count else { return nil }
        return journey.checkpoints[currentCheckpointIndex]
    }

    var nextCheckpoint: JourneyCheckpoint? {
        guard let journey = activeJourney else { return nil }
        let nextIndex = currentCheckpointIndex + 1
        guard nextIndex < journey.checkpoints.count else { return nil }
        return journey.checkpoints[nextIndex]
    }

    var progressLabel: String {
        guard let journey = activeJourney else { return "" }
        return "Checkpoint \(currentCheckpointIndex + 1) of \(journey.checkpointCount)"
    }

    var canAdvance: Bool {
        activeJourney != nil && nextCheckpoint != nil && !isFlying
    }

    var isAtFinalCheckpoint: Bool {
        guard let journey = activeJourney else { return false }
        return currentCheckpointIndex >= journey.checkpoints.count - 1
    }

    func start(_ journey: BiblicalJourney, resumeAt checkpointIndex: Int? = nil) {
        stopNarration()
        cancelAutoAdvance()
        JourneyNarrationVoice.resetVoiceCache()
        JourneyNarrationVoice.prepareAudioSession()
        activeJourney = journey
        didCompleteJourney = false
        hasShownCompletion = false
        pendingAutoAdvance = false

        let savedIndex = checkpointIndex ?? JourneyProgressStore.progress(for: journey.id)?.checkpointIndex ?? 0
        let clampedIndex = min(max(savedIndex, 0), journey.checkpoints.count - 1)
        currentCheckpointIndex = clampedIndex
        trailCoordinates = Array(journey.checkpoints.prefix(clampedIndex + 1).map(\.coordinate))
        isFlying = false
        isNarrationEnabled = AppPreferences.shared.narrationEnabledByDefault
        lastNarratedCheckpointIndex = nil
        persistProgress()
        wireNarrationCompletionHandler()
    }

    func notifyCinematicFlightStarted() {
        isFlying = true
    }

    /// Call when the active checkpoint changes and narration should resume.
    func speakAtCurrentCheckpointIfNeeded() {
        speakCurrentCheckpointIfEnabled()
    }

    func exit() {
        narrationTask?.cancel()
        narrationTask = nil
        cancelAutoAdvance()
        stopNarration()
        lastNarratedCheckpointIndex = nil
        didCompleteJourney = false
        hasShownCompletion = false
        activeJourney = nil
        currentCheckpointIndex = 0
        trailCoordinates = []
        isFlying = false
        JourneyNarrationEngine.shared.onPlaybackFinished = nil
    }

    func restartCurrentJourney() {
        guard let journey = activeJourney else { return }
        JourneyProgressStore.clear(journeyID: journey.id)
        start(journey, resumeAt: 0)
    }

    func toggleNarration() {
        isNarrationEnabled.toggle()
        if isNarrationEnabled {
            speakCurrentCheckpointIfEnabled(force: true)
        } else {
            narrationTask?.cancel()
            narrationTask = nil
            stopNarration()
        }
    }

    /// Called when a cinematic flight finishes.
    func handleFlightCompletion(advancesCheckpoint: Bool) {
        if advancesCheckpoint {
            completeLeg()
        } else {
            isFlying = false
            speakCurrentCheckpointIfEnabled()
            // Defer completion to the narration-finished handler when the final
            // checkpoint will narrate, so the completion screen appears after the
            // last audio ends rather than the moment it begins.
            if !willNarrateCurrentCheckpoint() {
                evaluateJourneyCompletion()
            }
        }
    }

    /// Prepares the next leg and returns coordinates for cinematic flight.
    func beginNextLeg() -> JourneyCinematicFlight? {
        guard let from = currentCheckpoint?.coordinate,
              let to = nextCheckpoint?.coordinate,
              !isFlying else { return nil }

        isFlying = true
        return JourneyCinematicFlight(from: from, to: to)
    }

    func completeLeg() {
        guard let journey = activeJourney else {
            isFlying = false
            return
        }

        currentCheckpointIndex += 1
        if currentCheckpointIndex < journey.checkpoints.count {
            let coordinate = journey.checkpoints[currentCheckpointIndex].coordinate
            if trailCoordinates.last?.latitude != coordinate.latitude ||
                trailCoordinates.last?.longitude != coordinate.longitude {
                trailCoordinates.append(coordinate)
            }
        }
        isFlying = false
        speakCurrentCheckpointIfEnabled()
        persistProgress()
        // Arriving at the final checkpoint starts its narration; defer the
        // completion screen until that audio finishes (see narration handler).
        // When nothing will narrate, complete immediately on arrival.
        if !willNarrateCurrentCheckpoint() {
            evaluateJourneyCompletion()
        }
    }

    func updateTrail(with coordinates: [CLLocationCoordinate2D]) {
        trailCoordinates = coordinates
    }

    func handleNarrationPlaybackFinished() {
        guard AppPreferences.shared.handsFreeJourneys,
              isNarrationEnabled,
              !pendingAutoAdvance,
              canAdvance else {
            if isAtFinalCheckpoint {
                evaluateJourneyCompletion()
            }
            return
        }

        pendingAutoAdvance = true
        autoAdvanceTask?.cancel()
        autoAdvanceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            pendingAutoAdvance = false
            guard isActive, canAdvance, !isFlying else { return }
            _ = onRequestAutoAdvance?()
        }
    }

    private func wireNarrationCompletionHandler() {
        JourneyNarrationEngine.shared.onPlaybackFinished = { [weak self] in
            self?.handleNarrationPlaybackFinished()
        }
    }

    private func persistProgress() {
        guard let journey = activeJourney else { return }
        JourneyProgressStore.save(journeyID: journey.id, checkpointIndex: currentCheckpointIndex)
    }

    private func evaluateJourneyCompletion() {
        guard isAtFinalCheckpoint, !hasShownCompletion else { return }
        hasShownCompletion = true
        didCompleteJourney = true
        onJourneyCompleted?()
    }

    /// True when arriving at the current checkpoint will start narration whose
    /// finish should drive journey completion. When false (narration disabled or
    /// an empty note), completion must fire immediately on arrival instead.
    private func willNarrateCurrentCheckpoint() -> Bool {
        guard isNarrationEnabled,
              let journey = activeJourney,
              currentCheckpointIndex < journey.checkpoints.count else { return false }
        let note = journey.checkpoints[currentCheckpointIndex].narrativeNote
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return !note.isEmpty
    }

    private func cancelAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        pendingAutoAdvance = false
    }

    private func speakCurrentCheckpointIfEnabled(force: Bool = false) {
        guard isNarrationEnabled,
              let journey = activeJourney,
              currentCheckpointIndex < journey.checkpoints.count else { return }

        // Narrate only on arrival, never mid-flight. Starting a new journey resets
        // the checkpoint index (e.g. 4 -> 0), which fires the index observer and would
        // otherwise narrate checkpoint 0 while the intro flight is still in progress.
        // That early narration's finished-callback lands while `isFlying` is true, so
        // hands-free auto-advance is dropped and the journey stalls at the first stop.
        // The flight-completion handlers clear `isFlying` before narrating on arrival.
        if !force, isFlying { return }

        let checkpoint = journey.checkpoints[currentCheckpointIndex]
        guard !checkpoint.narrativeNote.isEmpty else { return }

        let index = currentCheckpointIndex
        if !force, lastNarratedCheckpointIndex == index { return }

        narrationTask?.cancel()
        JourneyNarrationEngine.shared.stop()

        let note = checkpoint.narrativeNote
        let checkpointID = checkpoint.id
        let journeyID = journey.id

        narrationTask = Task { @MainActor in
            guard isNarrationEnabled, currentCheckpointIndex == index else { return }

            let started = await JourneyNarrationEngine.shared.speak(
                journeyID: journeyID,
                checkpointIndex: index,
                checkpointID: checkpointID,
                text: note
            )

            guard !Task.isCancelled, currentCheckpointIndex == index else { return }
            if started {
                lastNarratedCheckpointIndex = index
            } else if isAtFinalCheckpoint {
                // Narration could not start for the final checkpoint, so the
                // playback-finished handler will never fire — complete now.
                evaluateJourneyCompletion()
            }
        }
    }

    private func stopNarration() {
        narrationTask?.cancel()
        narrationTask = nil
        JourneyNarrationEngine.shared.stop()
    }
}

// MARK: - Journey Catalog

private struct BiblicalJourneyBundle: Codable {
    let version: Int
    let journeys: [BiblicalJourney]
}

enum JourneyDataProvider {
    private static var cachedJourneysStorage: [BiblicalJourney]?

    static var allJourneys: [BiblicalJourney] {
        if let cachedJourneysStorage { return cachedJourneysStorage }
        let loaded = loadJourneys()
        cachedJourneysStorage = loaded
        return loaded
    }

    static var journeysByCategory: [(category: String, journeys: [BiblicalJourney])] {
        let grouped = Dictionary(grouping: allJourneys, by: \.category)
        return grouped.keys.sorted().map { category in
            let journeys = grouped[category]?.sorted { $0.sortOrder < $1.sortOrder } ?? []
            return (category: category, journeys: journeys)
        }
    }

    static func journey(id: String) -> BiblicalJourney? {
        allJourneys.first { $0.id == id }
    }

    static func isFreeJourney(id: String) -> Bool {
        FreemiumJourneys.isFreeJourney(id: id)
    }

    static var exodusJourney: BiblicalJourney {
        journey(id: "exodus") ?? allJourneys[0]
    }

    private static func loadJourneys() -> [BiblicalJourney] {
        guard let url = Bundle.main.url(forResource: "biblical_journeys", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(BiblicalJourneyBundle.self, from: data),
              !bundle.journeys.isEmpty else {
            return fallbackJourneys
        }
        return bundle.journeys
            .sorted { $0.sortOrder < $1.sortOrder }
            .map(normalizeCheckpointIDs)
    }

    private static func normalizeCheckpointIDs(_ journey: BiblicalJourney) -> BiblicalJourney {
        let checkpoints = journey.checkpoints.enumerated().map { index, checkpoint in
            checkpoint.withID(.stableJourneyCheckpointID(journeyID: journey.id, index: index))
        }
        return BiblicalJourney(
            id: journey.id,
            title: journey.title,
            subtitle: journey.subtitle,
            summary: journey.summary,
            category: journey.category,
            sortOrder: journey.sortOrder,
            checkpoints: checkpoints
        )
    }

    /// Minimal inline fallback if the bundled JSON is missing.
    private static let fallbackJourneys: [BiblicalJourney] = [
        BiblicalJourney(
            id: "exodus",
            title: "The Exodus Journey",
            subtitle: "Exodus 12–Numbers 22",
            summary: "Follow Israel's departure from Egypt through the wilderness.",
            category: "Exodus & Wilderness",
            sortOrder: 30,
            checkpoints: [
                JourneyCheckpoint(
                    name: "Rameses (Goshen)",
                    localizedName: "רַעְמְסֵס",
                    latitude: 30.7935,
                    longitude: 31.8200,
                    year: -1446,
                    narrativeNote: "Israel departs Egypt after the Passover.",
                    scriptureReference: ScriptureReference(book: "Exodus", chapter: 12, verse: 37)
                ),
                JourneyCheckpoint(
                    name: "Mount Sinai",
                    localizedName: "הַר סִינַי",
                    latitude: 28.5391,
                    longitude: 33.9738,
                    year: -1446,
                    narrativeNote: "The covenant is given at the mountain of God.",
                    scriptureReference: ScriptureReference(book: "Exodus", chapter: 19, verse: 20)
                )
            ]
        )
    ]
}
