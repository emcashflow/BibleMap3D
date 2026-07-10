//
//  ScriptureReaderView.swift
//  BibleMap3D
//
//  Scripture reader with map-linked verse highlighting.
//  Text: World English Bible (public domain).
//

import SwiftUI

// MARK: - Reader Models

struct BibleVerse: Identifiable, Hashable, Sendable {
    let book: String
    let chapter: Int
    let number: Int
    let text: String

    var id: String { passageID }

    var passageID: String {
        "\(book)-\(chapter)-\(number)"
    }

    var reference: ScriptureReference {
        ScriptureReference(book: book, chapter: chapter, verse: number)
    }
}

struct BibleChapterSection: Identifiable, Hashable, Sendable {
    let book: String
    let chapter: Int
    let verses: [BibleVerse]

    var id: String { "\(book)-\(chapter)" }
    var heading: String { "\(book) \(chapter)" }
}

// MARK: - Scroll Command

private struct VerseVisibility: Equatable {
    let passageID: String
    let minY: CGFloat
}

private struct VerseVisibilityPreferenceKey: PreferenceKey {
    static var defaultValue: [VerseVisibility] = []

    static func reduce(value: inout [VerseVisibility], nextValue: () -> [VerseVisibility]) {
        value.append(contentsOf: nextValue())
    }
}

/// A unique scroll request so repeated taps to the same verse still trigger navigation.
struct ScriptureScrollCommand: Equatable {
    let reference: ScriptureReference
    let sequence: UInt64
    let animated: Bool

    init(reference: ScriptureReference, sequence: UInt64, animated: Bool = true) {
        self.reference = reference
        self.sequence = sequence
        self.animated = animated
    }
}

// MARK: - Reader Scope

enum ScriptureReaderScope: String, CaseIterable {
    case fullBible
    case mapLinkedOnly

    mutating func toggle() {
        self = self == .fullBible ? .mapLinkedOnly : .fullBible
    }

    var label: String {
        switch self {
        case .fullBible: return "All"
        case .mapLinkedOnly: return "Map"
        }
    }

    var icon: String {
        switch self {
        case .fullBible: return "book.fill"
        case .mapLinkedOnly: return "mappin.and.ellipse"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .fullBible: return "Show entire Bible"
        case .mapLinkedOnly: return "Show map locations only"
        }
    }
}

// MARK: - Scripture Reader

struct ScriptureReaderView: View {
    let linkedReferences: [ScriptureReference]
    var journeyReferences: [ScriptureReference] = []
    var journeyCheckpointReference: ScriptureReference? = nil
    @Binding var scrollCommand: ScriptureScrollCommand?
    @Binding var highlightedReference: ScriptureReference?
    var isMinimized: Bool = false
    var onVerseTapped: (ScriptureReference) -> Void
    var onScrollRequested: (ScriptureReference) -> Void
    var onHeaderTapped: (() -> Void)?

    @State private var scriptureStore = ScripturePassageStore.shared
    @State private var readerScope: ScriptureReaderScope = .mapLinkedOnly
    @State private var scrollAttemptGeneration: UInt64 = 0
    @State private var pendingScrollReference: ScriptureReference?
    /// Reading position preserved when toggling Map ↔ All.
    @State private var readerAnchorReference: ScriptureReference?
    @State private var suppressVisibilityTracking = false

    private var isJourneyMode: Bool { !journeyReferences.isEmpty }

    /// During journeys, the active checkpoint drives the reader citation and scroll target.
    private var displayedReference: ScriptureReference? {
        if isJourneyMode, let journeyCheckpointReference {
            return journeyCheckpointReference
        }
        return highlightedReference
    }

    private var mapLinkedPassageIDs: Set<String> {
        Set(linkedReferences.map(\.passageID))
    }

    private var journeyPassageIDs: Set<String> {
        Set(journeyReferences.map(\.passageID))
    }

    private var sections: [BibleChapterSection] {
        switch readerScope {
        case .fullBible:
            return scriptureStore.allSections
        case .mapLinkedOnly:
            if isJourneyMode {
                return scriptureStore.journeySections
            }
            return scriptureStore.mapLinkedSections
        }
    }

    private var highlightedPassageID: String? {
        displayedReference?.passageID
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if isMinimized {
                    collapsedReaderBar
                } else {
                    readerHeader

                    if let reference = displayedReference, scriptureStore.isLoaded,
                       !scriptureStore.contains(reference) {
                        unavailablePassageBanner(reference)
                    }

                    Divider()
                        .overlay(Color.white.opacity(0.12))
                }

                if isMinimized {
                    Spacer(minLength: 0)
                } else if scriptureStore.isLoading {
                    loadingReaderState
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if sections.isEmpty {
                    emptyReaderState
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            ForEach(sections) { section in
                                chapterSection(section)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)
                    }
                    .coordinateSpace(name: "scriptureScroll")
                    .onPreferenceChange(VerseVisibilityPreferenceKey.self) { items in
                        updateReaderAnchorFromScroll(items)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: scrollCommand) { _, command in
                guard let command else { return }
                handleScrollRequest(command.reference, animated: command.animated, using: proxy)
            }
            .onChange(of: journeyCheckpointReference?.passageID) { _, _ in
                guard let reference = journeyCheckpointReference else { return }
                highlightedReference = reference
                handleScrollRequest(reference, animated: false, using: proxy)
            }
            .onChange(of: isMinimized) { _, minimized in
                guard !minimized else { return }
                let target = pendingScrollReference ?? journeyCheckpointReference ?? highlightedReference
                pendingScrollReference = nil
                guard let target else { return }
                handleScrollRequest(target, animated: false, using: proxy)
            }
            .onChange(of: readerScope) { old, new in
                guard old != new else { return }
                Task { @MainActor in
                    restoreReadingPosition(using: proxy)
                }
            }
            .onChange(of: sectionsSignature) { old, new in
                guard old != new, !sections.isEmpty else { return }
                Task { @MainActor in
                    restoreReadingPosition(using: proxy)
                }
            }
            .onChange(of: highlightedReference?.passageID) { _, passageID in
                guard let passageID,
                      let reference = highlightedReference,
                      passageID == reference.passageID else { return }
                readerAnchorReference = reference
            }
            .onAppear {
                if let reference = journeyCheckpointReference ?? highlightedReference, !isMinimized {
                    readerAnchorReference = reference
                    handleScrollRequest(reference, animated: false, using: proxy)
                }
            }
        }
        .onAppear {
            scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
            scriptureStore.rebuildJourneySections(for: journeyReferences)
            if isJourneyMode {
                readerScope = .mapLinkedOnly
            }
        }
        .onChange(of: linkedReferenceSignature) { old, new in
            guard old != new else { return }
            scriptureStore.rebuildMapLinkedSections(for: linkedReferences)
        }
        .onChange(of: journeyReferenceSignature) { old, new in
            guard old != new else { return }
            scriptureStore.rebuildJourneySections(for: journeyReferences)
            guard isJourneyMode else { return }
            Task { @MainActor in
                readerScope = .mapLinkedOnly
            }
        }
    }

    private var journeyReferenceSignature: String {
        journeyReferences.map(\.passageID).sorted().joined(separator: "|")
    }

    private var linkedReferenceSignature: String {
        linkedReferences.map(\.passageID).sorted().joined(separator: "|")
    }

    private var sectionsSignature: String {
        sections.map(\.id).joined(separator: "|")
    }

    // MARK: - Header

    private var collapsedReaderBar: some View {
        HStack(spacing: 8) {
            Button {
                onHeaderTapped?()
                if let reference = displayedReference {
                    onScrollRequested(reference)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)

                    Text(collapsedTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .layoutPriority(0)

            scopeToggleButton
                .layoutPriority(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private var collapsedTitle: String {
        if let reference = displayedReference {
            return reference.citation
        }
        return "Scripture"
    }

    private var readerHeader: some View {
        HStack(spacing: 12) {
            Button {
                guard let reference = displayedReference else { return }
                onHeaderTapped?()
                onScrollRequested(reference)
            } label: {
                HStack {
                    Image(systemName: "book.fill")
                        .foregroundStyle(.orange)

                    if let reference = displayedReference {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reference.citation)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("Tap to scroll to verse")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Scripture")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(
                                isJourneyMode
                                    ? "Journey passages"
                                    : (readerScope == .fullBible ? "World English Bible" : "Map-linked passages")
                            )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(displayedReference == nil)

            scopeToggleButton
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var scopeToggleButton: some View {
        Button {
            guard !isJourneyMode else { return }
            if readerScope == .mapLinkedOnly {
                scriptureStore.loadFullBibleIfNeeded()
            }
            let anchor = readerAnchorReference ?? displayedReference ?? highlightedReference
            readerAnchorReference = anchor
            pendingScrollReference = anchor
            readerScope.toggle()
        } label: {
            HStack(spacing: isMinimized ? 4 : 5) {
                Image(systemName: isJourneyMode ? "point.topleft.down.to.point.bottomright.curvepath" : readerScope.icon)
                    .font(isMinimized ? .caption.weight(.semibold) : .caption2.weight(.semibold))
                Text(isJourneyMode ? "Trip" : readerScope.label)
                    .font(isMinimized ? .caption.weight(.semibold) : .caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(readerScope == .mapLinkedOnly || isJourneyMode ? .orange : .secondary)
            .padding(.horizontal, isMinimized ? 9 : 10)
            .padding(.vertical, isMinimized ? 5 : 6)
            .background(
                (readerScope == .mapLinkedOnly || isJourneyMode)
                    ? Color.orange.opacity(0.18)
                    : Color.white.opacity(0.08),
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .strokeBorder(
                        (readerScope == .mapLinkedOnly || isJourneyMode) ? Color.orange.opacity(0.45) : Color.clear,
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
        .disabled(isJourneyMode)
        .opacity(isJourneyMode ? 0.7 : 1)
        .accessibilityLabel(isJourneyMode ? "Journey passages only" : readerScope.accessibilityLabel)
    }

    private func unavailablePassageBanner(_ reference: ScriptureReference) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.caption)
            Text("Text for \(reference.citation) is not yet in the local library.")
                .font(.caption2)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.08))
    }

    private var loadingReaderState: some View {
        VStack(spacing: 10) {
            Spacer()
            ProgressView()
            Text("Loading Bible text…")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
    }

    private var emptyReaderState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "book.closed")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(
                isJourneyMode
                    ? "Journey passages load as checkpoints advance."
                    : (readerScope == .fullBible
                        ? "Tap a map pin or scroll to browse the full Bible."
                        : "Showing passages linked to map locations. Tap All to browse the full Bible.")
            )
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding()
    }

    // MARK: - Chapter Layout

    @ViewBuilder
    private func chapterSection(_ section: BibleChapterSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.heading)
                .font(.title3.weight(.bold))
                .foregroundStyle(.orange)
                .id(section.id)

            ForEach(section.verses) { verse in
                VerseRowView(
                    verse: verse,
                    isMapLinked: mapLinkedPassageIDs.contains(verse.passageID)
                        || journeyPassageIDs.contains(verse.passageID),
                    isHighlighted: highlightedPassageID == verse.passageID,
                    onTap: {
                        readerAnchorReference = verse.reference
                        highlightedReference = verse.reference
                        if mapLinkedPassageIDs.contains(verse.passageID) {
                            onVerseTapped(verse.reference)
                        }
                    }
                )
                .equatable()
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: VerseVisibilityPreferenceKey.self,
                            value: [
                                VerseVisibility(
                                    passageID: verse.passageID,
                                    minY: geometry.frame(in: .named("scriptureScroll")).minY
                                )
                            ]
                        )
                    }
                }
                .id(verse.passageID)
            }
        }
    }

    private func restoreReadingPosition(using proxy: ScrollViewProxy) {
        guard !sections.isEmpty, !isMinimized else { return }
        let rawTarget = pendingScrollReference
            ?? readerAnchorReference
            ?? journeyCheckpointReference
            ?? highlightedReference
        guard let rawTarget else { return }
        let target = resolveScrollTarget(for: rawTarget)
        readerAnchorReference = target
        pendingScrollReference = nil
        handleScrollRequest(target, animated: false, using: proxy)
    }

    private func updateReaderAnchorFromScroll(_ items: [VerseVisibility]) {
        guard !suppressVisibilityTracking, !isMinimized, !items.isEmpty else { return }

        let visibleBand = items.filter { $0.minY >= -24 && $0.minY < 140 }
        guard let topItem = visibleBand.min(by: { $0.minY < $1.minY }),
              let reference = reference(forPassageID: topItem.passageID) else { return }
        readerAnchorReference = reference
    }

    private func reference(forPassageID passageID: String) -> ScriptureReference? {
        for section in sections {
            if let verse = section.verses.first(where: { $0.passageID == passageID }) {
                return verse.reference
            }
        }
        return nil
    }

    private func referenceExistsInSections(_ reference: ScriptureReference) -> Bool {
        sections.contains { section in
            section.book == reference.book
                && section.chapter == reference.chapter
                && section.verses.contains { $0.number == reference.verse }
        }
    }

    /// When Map mode omits non-linked verses, land on the closest verse still shown.
    private func resolveScrollTarget(for reference: ScriptureReference) -> ScriptureReference {
        if referenceExistsInSections(reference) {
            return reference
        }

        if let section = sections.first(where: { $0.book == reference.book && $0.chapter == reference.chapter }),
           let nearest = section.verses.min(by: {
               abs($0.number - reference.verse) < abs($1.number - reference.verse)
           }) {
            return nearest.reference
        }

        let sameBookSections = sections.filter { $0.book == reference.book }
        if let nearestSection = sameBookSections.min(by: {
            abs($0.chapter - reference.chapter) < abs($1.chapter - reference.chapter)
        }), let verse = nearestSection.verses.first {
            return verse.reference
        }

        return reference
    }

    private func handleScrollRequest(
        _ reference: ScriptureReference,
        animated: Bool,
        using proxy: ScrollViewProxy
    ) {
        let target = resolveScrollTarget(for: reference)
        readerAnchorReference = target
        highlightedReference = target

        if isMinimized || sections.isEmpty || scriptureStore.isLoading {
            pendingScrollReference = target
            scrollCommand = nil
            return
        }

        pendingScrollReference = nil
        scroll(to: target, using: proxy, animated: animated)
    }

    private func scroll(to reference: ScriptureReference, using proxy: ScrollViewProxy, animated: Bool = true) {
        if highlightedPassageID != reference.passageID {
            highlightedReference = reference
        }

        let chapterID = "\(reference.book)-\(reference.chapter)"
        let verseID = reference.passageID

        scrollAttemptGeneration &+= 1
        let generation = scrollAttemptGeneration
        suppressVisibilityTracking = true

        func scrollToVerseAtTop(useAnimation: Bool) {
            guard generation == scrollAttemptGeneration else { return }
            if useAnimation {
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(verseID, anchor: .top)
                }
            } else {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(verseID, anchor: .top)
                }
            }
        }

        // Prime the chapter heading so LazyVStack materializes the target section.
        var primeTransaction = Transaction()
        primeTransaction.disablesAnimations = true
        withTransaction(primeTransaction) {
            proxy.scrollTo(chapterID, anchor: .top)
        }

        scrollToVerseAtTop(useAnimation: false)

        let retryDelays: [TimeInterval] = [0.1, 0.25, 0.45]
        for (index, delay) in retryDelays.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let isLastRetry = index == retryDelays.count - 1
                scrollToVerseAtTop(useAnimation: animated && isLastRetry)
                if isLastRetry {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        suppressVisibilityTracking = false
                    }
                }
            }
        }

        scrollCommand = nil
    }
}

// MARK: - Verse Row

private struct VerseRowView: View, Equatable {
    let verse: BibleVerse
    let isMapLinked: Bool
    let isHighlighted: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(verse.number)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isHighlighted ? .orange : .secondary)
                    .frame(width: 24, alignment: .trailing)

                Text(verse.text)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isMapLinked {
                    Image(systemName: "mappin.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(backgroundColor)
            }
        }
        .buttonStyle(.plain)
    }

    private var backgroundColor: Color {
        if isHighlighted {
            return .orange.opacity(0.32)
        }
        if isMapLinked {
            return .orange.opacity(0.10)
        }
        return .clear
    }

    static func == (lhs: VerseRowView, rhs: VerseRowView) -> Bool {
        lhs.verse.passageID == rhs.verse.passageID &&
        lhs.isMapLinked == rhs.isMapLinked &&
        lhs.isHighlighted == rhs.isHighlighted
    }
}

#Preview {
    ScriptureReaderView(
        linkedReferences: [
            ScriptureReference(book: "Psalm", chapter: 48, verse: 2)
        ],
        scrollCommand: .constant(nil),
        highlightedReference: .constant(ScriptureReference(book: "Psalm", chapter: 48, verse: 2)),
        onVerseTapped: { _ in },
        onScrollRequested: { _ in }
    )
    .frame(height: 360)
    .preferredColorScheme(.dark)
}
