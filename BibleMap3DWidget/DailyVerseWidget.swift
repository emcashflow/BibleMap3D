//
//  DailyVerseWidget.swift
//  BibleMap3DWidget
//
//  Home screen widget showing today's inspirational verse.
//

import SwiftUI
import WidgetKit

struct DailyVerseEntry: TimelineEntry {
    let date: Date
    let citation: String
    let text: String
}

struct DailyVerseProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyVerseEntry {
        DailyVerseEntry(date: .now, citation: "John 3:16", text: "For God so loved the world…")
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyVerseEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyVerseEntry>) -> Void) {
        let entry = currentEntry()
        let nextUpdate = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func currentEntry() -> DailyVerseEntry {
        if let quote = WidgetQuoteLoader.quote() {
            return DailyVerseEntry(date: .now, citation: quote.citation, text: quote.text)
        }
        return DailyVerseEntry(date: .now, citation: "BibleMap3D", text: "Open the app for today's verse.")
    }
}

struct DailyVerseWidgetView: View {
    let entry: DailyVerseEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Daily Inspiration", systemImage: "sun.max.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

            Text(entry.citation)
                .font(.caption.weight(.bold))

            Text(entry.text)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .containerBackground(for: .widget) {
            Color(red: 0.08, green: 0.1, blue: 0.14)
        }
    }
}

struct DailyVerseWidget: Widget {
    let kind = "DailyVerseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyVerseProvider()) { entry in
            DailyVerseWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Verse")
        .description("Today's inspirational Bible verse.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct BibleMap3DWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyVerseWidget()
    }
}

enum WidgetQuoteLoader {
    struct Quote: Decodable {
        let citation: String
        let text: String
    }

    struct BundleFile: Decodable {
        let quotes: [Quote]
    }

    static func quote(for date: Date = .now) -> Quote? {
        guard let url = Bundle.main.url(forResource: "daily_bible_quotes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bundle = try? JSONDecoder().decode(BundleFile.self, from: data),
              !bundle.quotes.isEmpty else { return nil }
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
        let index = (dayOfYear - 1) % bundle.quotes.count
        return bundle.quotes[index]
    }
}
