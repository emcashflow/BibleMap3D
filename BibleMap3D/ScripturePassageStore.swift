//
//  ScripturePassageStore.swift
//  BibleMap3D
//
//  Loads scripture in two stages: small map-linked bundle first, full Bible on demand.
//

import Foundation
import Observation

private struct ScriptureVerseRecord: Codable, Sendable {
    let book: String
    let chapter: Int
    let verse: Int
    let text: String
}

private struct ScriptureVerseBundle: Codable, Sendable {
    let version: Int
    let translation: String?
    let verses: [ScriptureVerseRecord]
}

private struct ScriptureLoadPayload: Sendable {
    let verses: [String: String]
    let sections: [BibleChapterSection]
    let verseCount: Int
}

private enum ScriptureLoadMode: Sendable {
    case referencedOnly
    case fullBible
}

@MainActor
@Observable
final class ScripturePassageStore {
    static let shared = ScripturePassageStore()

    private(set) var allSections: [BibleChapterSection] = []
    private(set) var mapLinkedSections: [BibleChapterSection] = []
    private(set) var journeySections: [BibleChapterSection] = []
    private(set) var isLoaded = false
    private(set) var isLoading = false
    private(set) var verseCount = 0

    var isFullBibleLoaded: Bool { verseCount > 20_000 }

    private var versesByPassageID: [String: String] = [:]
    private var mapLinkedPassageIDs: Set<String> = []
    private var journeyChapterIDs: Set<String> = []
    private var loadTask: Task<Void, Never>?

    private init() {}

    /// Loads the compact map-linked scripture bundle (~40 KB).
    func scheduleReferencedLoad() {
        startLoad(mode: .referencedOnly, priority: .utility)
    }

    /// Loads the full World English Bible (~5 MB) when the user opens All or searches scripture.
    func loadFullBibleIfNeeded() {
        guard !isFullBibleLoaded else { return }
        startLoad(mode: .fullBible, priority: .userInitiated)
    }

    func loadIfNeeded() {
        loadFullBibleIfNeeded()
    }

    /// Backward-compatible alias — now loads only the compact bundle, not the full Bible.
    func scheduleDeferredLoad() {
        scheduleReferencedLoad()
    }

    func rebuildMapLinkedSections(for references: [ScriptureReference]) {
        let passageIDs = Set(references.map(\.passageID))
        guard passageIDs != mapLinkedPassageIDs else { return }
        mapLinkedPassageIDs = passageIDs

        guard isLoaded else { return }

        mapLinkedSections = allSections.compactMap { section in
            let linkedVerses = section.verses.filter { passageIDs.contains($0.passageID) }
            guard !linkedVerses.isEmpty else { return nil }
            return BibleChapterSection(book: section.book, chapter: section.chapter, verses: linkedVerses)
        }
    }

    func rebuildJourneySections(for references: [ScriptureReference]) {
        let chapterIDs = Set(references.map { "\($0.book)-\($0.chapter)" })
        guard chapterIDs != journeyChapterIDs else { return }
        journeyChapterIDs = chapterIDs

        guard isLoaded else {
            journeySections = []
            return
        }

        journeySections = allSections.filter { chapterIDs.contains($0.id) }
    }

    func text(for reference: ScriptureReference) -> String? {
        versesByPassageID[reference.passageID]
    }

    func contains(_ reference: ScriptureReference) -> Bool {
        versesByPassageID[reference.passageID] != nil
    }

    func section(containing reference: ScriptureReference) -> BibleChapterSection? {
        allSections.first { $0.book == reference.book && $0.chapter == reference.chapter }
    }

    var allBooks: [String] {
        var seen = Set<String>()
        return allSections.compactMap { section in
            guard seen.insert(section.book).inserted else { return nil }
            return section.book
        }
    }

    func searchScripture(matching query: String, limit: Int = 12) -> [ScriptureReference] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        if ScriptureSearchParser.parse(trimmed) != nil, !isFullBibleLoaded {
            loadFullBibleIfNeeded()
            return []
        }

        guard isLoaded else { return [] }

        if let parsed = ScriptureSearchParser.parse(trimmed) {
            return resolveReferences(from: parsed, limit: limit)
        }

        let needle = trimmed.lowercased()
        var results: [ScriptureReference] = []

        for section in allSections {
            if section.book.lowercased().contains(needle) {
                if let first = section.verses.first {
                    results.append(ScriptureReference(book: section.book, chapter: section.chapter, verse: first.number))
                }
            }
            if results.count >= limit { break }
        }

        return Array(results.prefix(limit))
    }

    private func resolveReferences(from parsed: ScriptureSearchParser.ParsedQuery, limit: Int) -> [ScriptureReference] {
        guard let book = matchBook(parsed.bookFragment) else { return [] }

        if let chapter = parsed.chapter {
            if let section = allSections.first(where: { $0.book == book && $0.chapter == chapter }) {
                let verse = parsed.verse ?? section.verses.first?.number ?? 1
                if section.verses.contains(where: { $0.number == verse }) {
                    return [ScriptureReference(book: book, chapter: chapter, verse: verse)]
                }
            }
            return []
        }

        return allSections
            .filter { $0.book == book }
            .prefix(limit)
            .compactMap { section in
                guard let first = section.verses.first else { return nil }
                return ScriptureReference(book: section.book, chapter: section.chapter, verse: first.number)
            }
    }

    private func matchBook(_ fragment: String) -> String? {
        let needle = fragment.lowercased()
        return allBooks.first { book in
            book.lowercased() == needle
                || book.lowercased().hasPrefix(needle)
                || book.lowercased().contains(needle)
        }
    }

    private func startLoad(mode: ScriptureLoadMode, priority: TaskPriority) {
        if mode == .referencedOnly {
            guard !isLoaded, !isLoading else { return }
        } else {
            guard !isFullBibleLoaded, !isLoading else { return }
        }

        isLoading = true
        loadTask?.cancel()

        loadTask = Task(priority: priority) {
            let payload = await Task.detached(priority: priority) {
                ScripturePassageStore.buildPayload(mode: mode)
            }.value

            guard !Task.isCancelled else { return }
            apply(payload)
        }
    }

    private func apply(_ payload: ScriptureLoadPayload) {
        versesByPassageID = payload.verses
        allSections = payload.sections
        verseCount = payload.verseCount
        isLoaded = true
        isLoading = false

        if !mapLinkedPassageIDs.isEmpty {
            mapLinkedSections = allSections.compactMap { section in
                let linkedVerses = section.verses.filter { mapLinkedPassageIDs.contains($0.passageID) }
                guard !linkedVerses.isEmpty else { return nil }
                return BibleChapterSection(book: section.book, chapter: section.chapter, verses: linkedVerses)
            }
        }

        if !journeyChapterIDs.isEmpty {
            journeySections = allSections.filter { journeyChapterIDs.contains($0.id) }
        }
    }

    // MARK: - Background Build

    nonisolated private static func buildPayload(mode: ScriptureLoadMode) -> ScriptureLoadPayload {
        var records: [ScriptureVerseRecord] = []

        switch mode {
        case .referencedOnly:
            if let referenced = loadBundle(named: "referenced_scripture") {
                records.append(contentsOf: referenced)
            }
        case .fullBible:
            if let web = loadBundle(named: "web_bible") {
                records.append(contentsOf: web)
            } else if let referenced = loadBundle(named: "referenced_scripture") {
                records.append(contentsOf: referenced)
            }
        }

        var verses: [String: String] = [:]
        verses.reserveCapacity(records.count)

        var chapterMap: [String: [BibleVerse]] = [:]
        chapterMap.reserveCapacity(mode == .fullBible ? 1_200 : 80)

        for record in records {
            let passageID = "\(record.book)-\(record.chapter)-\(record.verse)"
            verses[passageID] = record.text

            let chapterKey = "\(record.book)|\(record.chapter)"
            chapterMap[chapterKey, default: []].append(
                BibleVerse(book: record.book, chapter: record.chapter, number: record.verse, text: record.text)
            )
        }

        let sections = chapterMap
            .map { key, chapterVerses -> BibleChapterSection in
                let parts = key.split(separator: "|", maxSplits: 1)
                let book = String(parts[0])
                let chapter = Int(parts[1]) ?? 1
                return BibleChapterSection(
                    book: book,
                    chapter: chapter,
                    verses: chapterVerses.sorted { $0.number < $1.number }
                )
            }
            .sorted { lhs, rhs in
                let lhsIndex = bookSortIndex(lhs.book)
                let rhsIndex = bookSortIndex(rhs.book)
                if lhsIndex != rhsIndex { return lhsIndex < rhsIndex }
                return lhs.chapter < rhs.chapter
            }

        return ScriptureLoadPayload(verses: verses, sections: sections, verseCount: verses.count)
    }

    nonisolated private static func loadBundle(named resource: String) -> [ScriptureVerseRecord]? {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(ScriptureVerseBundle.self, from: data) else {
            return nil
        }
        return bundle.verses
    }

    nonisolated private static func bookSortIndex(_ book: String) -> Int {
        let order = [
            "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy",
            "Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel",
            "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles",
            "Ezra", "Nehemiah", "Esther", "Job", "Psalm", "Proverbs",
            "Ecclesiastes", "Song of Solomon", "Isaiah", "Jeremiah",
            "Lamentations", "Ezekiel", "Daniel", "Hosea", "Joel",
            "Amos", "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk",
            "Zephaniah", "Haggai", "Zechariah", "Malachi",
            "Matthew", "Mark", "Luke", "John", "Acts",
            "Romans", "1 Corinthians", "2 Corinthians", "Galatians",
            "Ephesians", "Philippians", "Colossians", "1 Thessalonians",
            "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus",
            "Philemon", "Hebrews", "James", "1 Peter", "2 Peter",
            "1 John", "2 John", "3 John", "Jude", "Revelation"
        ]
        return order.firstIndex(of: book) ?? Int.max
    }
}
