//
//  DailyBibleQuote.swift
//  BibleMap3D
//
//  Inspirational verse for daily notifications.
//

import Foundation

struct DailyBibleQuote: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    let book: String
    let chapter: Int
    let verse: Int
    let citation: String
    let text: String

    var reference: ScriptureReference {
        ScriptureReference(book: book, chapter: chapter, verse: verse)
    }
}

private struct DailyBibleQuoteBundle: Codable {
    let version: Int
    let count: Int
    let quotes: [DailyBibleQuote]
}

enum DailyQuoteStore {
    private static var cachedQuotesStorage: [DailyBibleQuote]?

    static var allQuotes: [DailyBibleQuote] {
        if let cachedQuotesStorage { return cachedQuotesStorage }
        let loaded = loadQuotes()
        cachedQuotesStorage = loaded
        return loaded
    }

    static func quote(for date: Date = Date(), calendar: Calendar = .current) -> DailyBibleQuote? {
        let quotes = allQuotes
        guard !quotes.isEmpty else { return nil }
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let index = (dayOfYear - 1) % quotes.count
        return quotes[index]
    }

    static func quote(dayIndex: Int) -> DailyBibleQuote? {
        let quotes = allQuotes
        guard !quotes.isEmpty else { return nil }
        let normalized = ((dayIndex % quotes.count) + quotes.count) % quotes.count
        return quotes[normalized]
    }

    private static func loadQuotes() -> [DailyBibleQuote] {
        guard let url = Bundle.main.url(forResource: "daily_bible_quotes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(DailyBibleQuoteBundle.self, from: data) else {
            return []
        }
        return bundle.quotes
    }
}
