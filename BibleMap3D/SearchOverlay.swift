//
//  SearchOverlay.swift
//  BibleMap3D
//
//  Free place & scripture search — frosted panel over the map.
//

import SwiftUI

// MARK: - Scripture Query Parser

enum ScriptureSearchParser {
    struct ParsedQuery {
        let bookFragment: String
        let chapter: Int?
        let verse: Int?
    }

    /// Parses citations like "Acts 9", "Acts 9:3", "1 Samuel 16".
    static func parse(_ query: String) -> ParsedQuery? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let pattern = #"^((?:\d\s+)?[A-Za-z]+(?:\s+[A-Za-z]+)*)\s+(\d+)(?::(\d+))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
              ),
              let bookRange = Range(match.range(at: 1), in: trimmed),
              let chapterRange = Range(match.range(at: 2), in: trimmed) else {
            return nil
        }

        let book = String(trimmed[bookRange])
        let chapter = Int(trimmed[chapterRange])
        var verse: Int?
        if match.range(at: 3).location != NSNotFound,
           let verseRange = Range(match.range(at: 3), in: trimmed) {
            verse = Int(trimmed[verseRange])
        }

        return ParsedQuery(bookFragment: book, chapter: chapter, verse: verse)
    }
}

// MARK: - Search Result

enum BibleSearchResult: Identifiable, Hashable {
    case location(BiblicalLocation)
    case scripture(ScriptureReference)

    var id: String {
        switch self {
        case .location(let location): return "loc-\(location.id.uuidString)"
        case .scripture(let reference): return "scr-\(reference.passageID)"
        }
    }

    var title: String {
        switch self {
        case .location(let location): return location.name
        case .scripture(let reference): return reference.citation
        }
    }

    var subtitle: String {
        switch self {
        case .location(let location):
            if location.scriptureReferences.isEmpty {
                return location.debatedNote ?? "Significant historical site"
            }
            return location.localizedName.isEmpty ? "Biblical site" : location.localizedName
        case .scripture(let reference):
            return "\(reference.book) chapter \(reference.chapter)"
        }
    }

    var icon: String {
        switch self {
        case .location: return "mappin.and.ellipse"
        case .scripture: return "text.book.closed"
        }
    }
}

// MARK: - Search Overlay

struct SearchOverlay: View {
    @Binding var isPresented: Bool
    @Binding var query: String

    var database: DatabaseManager
    var scriptureStore: ScripturePassageStore
    var onSelectLocation: (BiblicalLocation) -> Void
    var onSelectScripture: (ScriptureReference) -> Void

    @FocusState private var isFieldFocused: Bool

    private var results: [BibleSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        let locations = database.searchLocations(matching: trimmed, limit: 10)
            .map { BibleSearchResult.location($0) }
        let scriptures = scriptureStore.searchScripture(matching: trimmed, limit: 6)
            .map { BibleSearchResult.scripture($0) }

        return locations + scriptures
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField

            if query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
                resultsList
            } else {
                hintText
            }
        }
        .frame(maxWidth: 340)
        .frostedPanel(cornerRadius: 16)
        .zIndex(200)
        .onAppear {
            isFieldFocused = true
        }
        .onChange(of: isPresented) { _, presented in
            if !presented {
                query = ""
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Place or scripture (Egypt, Giza, Acts 9)", text: $query)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .focused($isFieldFocused)
                .submitLabel(.search)

            Button {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    isPresented = false
                } else {
                    query = ""
                    isFieldFocused = true
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(query.isEmpty ? "Close search" : "Clear search")
        }
        .padding(AppSpacing.sm)
    }

    private var hintText: some View {
        Text("Search biblical sites and landmarks — try Egypt, Jerusalem, or Acts 9.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.bottom, AppSpacing.sm)
    }

    @ViewBuilder
    private var resultsList: some View {
        if results.isEmpty {
            Text("No matches for \"\(query)\"")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(AppSpacing.sm)
        } else {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(results) { result in
                        Button {
                            select(result)
                        } label: {
                            HStack(spacing: AppSpacing.xs) {
                                Image(systemName: result.icon)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                                    .frame(width: 20)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(result.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(result.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)

                                Image(systemName: "arrow.up.left")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, AppSpacing.sm)
                            .padding(.vertical, AppSpacing.xs)
                            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppSpacing.xs)
                .padding(.bottom, AppSpacing.xs)
            }
            .frame(maxHeight: 280)
        }
    }

    private func select(_ result: BibleSearchResult) {
        withAnimation(AppMotion.snapSpring) {
            isPresented = false
        }
        switch result {
        case .location(let location):
            onSelectLocation(location)
        case .scripture(let reference):
            onSelectScripture(reference)
        }
    }
}

// MARK: - Ancient Borders Toggle

struct AncientBordersToggle: View {
    @Binding var isEnabled: Bool
    var isPremium: Bool
    var onPremiumRequired: () -> Void

    var body: some View {
        Button {
            if isPremium {
                isEnabled.toggle()
            } else {
                onPremiumRequired()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isEnabled && isPremium ? "map.fill" : "map")
                    .font(.caption.weight(.semibold))

                Text("Ancient Borders")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                if !isPremium {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.orange)
                }
            }
            .foregroundStyle(isEnabled && isPremium ? .white : .primary)
            .padding(.horizontal, AppSpacing.chipHorizontal)
            .padding(.vertical, AppSpacing.chipVertical)
            .background {
                if isEnabled && isPremium {
                    Capsule().fill(Color.orange.gradient)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        isEnabled && isPremium ? Color.orange.opacity(0.6) : Color.white.opacity(0.15),
                        lineWidth: 0.5
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEnabled && isPremium ? "Ancient Borders on" : "Ancient Borders off")
        .accessibilityAddTraits(isEnabled && isPremium ? .isSelected : [])
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        SearchOverlay(
            isPresented: .constant(true),
            query: .constant("Acts"),
            database: DatabaseManager.shared,
            scriptureStore: ScripturePassageStore.shared,
            onSelectLocation: { _ in },
            onSelectScripture: { _ in }
        )
        .padding()
    }
    .preferredColorScheme(.dark)
}
