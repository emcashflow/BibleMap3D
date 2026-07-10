//
//  BiblicalDataModels.swift
//  BibleMap3D
//
//  Core data structures linking geography, chronology, and scripture.
//

import CoreLocation
import Foundation

// MARK: - Site Confidence

/// Indicates how archaeologically and biblically certain a coordinate placement is.
enum SiteConfidence: String, Codable, CaseIterable, Sendable {
    case verified = "Verified"
    case debated = "Debated"
    case alternative = "Alternative Site"
}

// MARK: - Scripture Reference

/// A single scripture citation (e.g. Genesis 12:1).
struct ScriptureReference: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let book: String
    let chapter: Int
    let verse: Int

    init(id: UUID = UUID(), book: String, chapter: Int, verse: Int) {
        self.id = id
        self.book = book
        self.chapter = chapter
        self.verse = verse
    }

    /// Standard citation string, e.g. "Genesis 12:1".
    var citation: String {
        "\(book) \(chapter):\(verse)"
    }

    /// Stable identifier for scroll positioning in the reader.
    var passageID: String {
        "\(book)-\(chapter)-\(verse)"
    }

    /// Returns whether this reference points to the same passage (ignoring `id`).
    func matches(_ other: ScriptureReference) -> Bool {
        book == other.book && chapter == other.chapter && verse == other.verse
    }

    func matches(book: String, chapter: Int, verse: Int) -> Bool {
        self.book == book && self.chapter == chapter && self.verse == verse
    }

    enum CodingKeys: String, CodingKey {
        case id, book, chapter, verse
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        book = try container.decode(String.self, forKey: .book)
        chapter = try container.decode(Int.self, forKey: .chapter)
        verse = try container.decode(Int.self, forKey: .verse)
    }
}

// MARK: - Alternative Location

/// A proposed alternative coordinate for a debated biblical site.
/// The `name` carries the scholarly label; coordinates are shown without endorsing one theory.
struct AlternativeLocation: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let name: String
    let latitude: Double
    let longitude: Double

    init(id: UUID = UUID(), name: String, latitude: Double, longitude: Double) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, latitude, longitude
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
    }
}

// MARK: - Biblical Location

/// A geographically anchored biblical site with chronology and scripture links.
struct BiblicalLocation: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let name: String
    let localizedName: String
    let latitude: Double
    let longitude: Double

    /// First year this location is historically active (inclusive). Negative = BCE.
    let activeYearStart: Int

    /// Last year this location is historically active (inclusive). Negative = BCE.
    let activeYearEnd: Int

    /// Scripture passages that reference this location.
    let scriptureReferences: [ScriptureReference]

    /// Archaeological / scholarly confidence in this coordinate placement.
    let siteConfidence: SiteConfidence

    /// Optional note when `siteConfidence` is `.debated` or `.alternative`.
    let debatedNote: String?

    /// When `true`, the primary coordinate is one proposal among several.
    let isDebated: Bool?

    /// Scholarly labels and coordinates for alternative site proposals.
    let alternativeLocations: [AlternativeLocation]?

    /// Optional alternate names, regions, and keywords for search (e.g. "Egypt", "Giza").
    let searchAliases: [String]?

    init(
        id: UUID = UUID(),
        name: String,
        localizedName: String,
        latitude: Double,
        longitude: Double,
        activeYearStart: Int,
        activeYearEnd: Int,
        scriptureReferences: [ScriptureReference],
        siteConfidence: SiteConfidence = .verified,
        debatedNote: String? = nil,
        isDebated: Bool? = nil,
        alternativeLocations: [AlternativeLocation]? = nil,
        searchAliases: [String]? = nil
    ) {
        self.id = id
        self.name = name
        self.localizedName = localizedName
        self.latitude = latitude
        self.longitude = longitude
        self.activeYearStart = activeYearStart
        self.activeYearEnd = activeYearEnd
        self.scriptureReferences = scriptureReferences
        self.siteConfidence = siteConfidence
        self.debatedNote = debatedNote
        self.isDebated = isDebated
        self.alternativeLocations = alternativeLocations
        self.searchAliases = searchAliases
    }

    /// Whether this site has debated status with at least one alternative proposal.
    var hasAlternativeProposals: Bool {
        isDebated == true && !(alternativeLocations?.isEmpty ?? true)
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Human-readable active span, e.g. "2100–2000 BCE".
    var formattedActiveRange: String {
        "\(HistoricalYear.format(activeYearStart))–\(HistoricalYear.format(activeYearEnd))"
    }

    /// Returns whether this location is active during the given year (inclusive range).
    func isActive(in year: Int) -> Bool {
        year >= activeYearStart && year <= activeYearEnd
    }

    enum CodingKeys: String, CodingKey {
        case id, name, localizedName, latitude, longitude
        case activeYearStart, activeYearEnd
        case scriptureReferences, siteConfidence, debatedNote
        case isDebated, alternativeLocations, searchAliases
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        localizedName = try container.decodeIfPresent(String.self, forKey: .localizedName) ?? name
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
        activeYearStart = try container.decode(Int.self, forKey: .activeYearStart)
        activeYearEnd = try container.decode(Int.self, forKey: .activeYearEnd)
        scriptureReferences = try container.decode([ScriptureReference].self, forKey: .scriptureReferences)
        siteConfidence = try container.decodeIfPresent(SiteConfidence.self, forKey: .siteConfidence) ?? .verified
        debatedNote = try container.decodeIfPresent(String.self, forKey: .debatedNote)
        isDebated = try container.decodeIfPresent(Bool.self, forKey: .isDebated)
        alternativeLocations = try container.decodeIfPresent([AlternativeLocation].self, forKey: .alternativeLocations)
        searchAliases = try container.decodeIfPresent([String].self, forKey: .searchAliases)
    }

    /// All strings consulted by place search.
    var searchableText: [String] {
        var fields = [name, localizedName]
        if let searchAliases { fields.append(contentsOf: searchAliases) }
        if let debatedNote { fields.append(debatedNote) }
        if let alternativeLocations {
            fields.append(contentsOf: alternativeLocations.map(\.name))
        }
        return fields
    }
}

// MARK: - Data Store

/// Root container for bundled biblical geography JSON.
struct BiblicalDataStore: Codable, Sendable {
    let version: Int
    let locations: [BiblicalLocation]
}

// MARK: - Historical Period

/// A named span of biblical history with associated regional context.
struct HistoricalPeriod: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let name: String
    let startYear: Int
    let endYear: Int
    let regionDescription: String

    init(
        id: UUID = UUID(),
        name: String,
        startYear: Int,
        endYear: Int,
        regionDescription: String
    ) {
        self.id = id
        self.name = name
        self.startYear = startYear
        self.endYear = endYear
        self.regionDescription = regionDescription
    }

    /// Returns whether the given year falls within this period (inclusive).
    func contains(year: Int) -> Bool {
        year >= startYear && year <= endYear
    }

    /// Human-readable year range, e.g. "2000–1500 BCE".
    var formattedYearRange: String {
        "\(HistoricalYear.format(startYear))–\(HistoricalYear.format(endYear))"
    }
}

// MARK: - Year Formatting

/// Utilities for displaying biblical chronology in BCE/CE notation.
enum HistoricalYear {
    /// Formats a year integer as a BCE or CE label.
    static func format(_ year: Int) -> String {
        if year < 0 {
            return "\(abs(year)) BCE"
        } else if year == 0 {
            return "1 BCE/CE"
        } else {
            return "\(year) CE"
        }
    }

    /// Snaps a continuous slider value to the nearest whole year.
    static func snap(_ value: Double) -> Int {
        Int(value.rounded())
    }

    /// Returns the century index for haptic notch detection.
    /// Century 0 covers years -100…-1 BCE, century 1 covers 1…100 CE, etc.
    static func centuryIndex(for year: Int) -> Int {
        if year < 0 {
            return (year + 1) / 100 - 1
        } else {
            return (year - 1) / 100
        }
    }
}
