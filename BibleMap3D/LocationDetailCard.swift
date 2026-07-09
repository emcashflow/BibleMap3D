//
//  LocationDetailCard.swift
//  BibleMap3D
//
//  Frosted-glass detail card for map pins, with neutral debated-site disclosure.
//

import SwiftUI

struct LocationDetailCard: View {
    let location: BiblicalLocation
    @Binding var isExpanded: Bool
    @Binding var showingAlternativeSites: Bool
    @Binding var highlightedReference: ScriptureReference?
    var onScriptureTapped: (ScriptureReference) -> Void
    var onDismiss: () -> Void

    var body: some View {
        Group {
            if isExpanded {
                expandedCard
            } else {
                collapsedTab
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - Collapsed Tab

    private var collapsedTab: some View {
        Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                isExpanded = true
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text(location.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let reference = location.scriptureReferences.first {
                        Text(reference.citation)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.up")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background {
                VisualEffectBlur(style: .systemUltraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.22), radius: 16, y: -2)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Expanded Card

    private var expandedCard: some View {
        VStack(spacing: 0) {
            dragHandle

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    headerSection
                    chronologySection
                    scriptureSection

                    if location.hasAlternativeProposals {
                        debatedSection
                    }

                    if let note = location.debatedNote, location.hasAlternativeProposals {
                        academicNote(note)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .frame(maxHeight: 180)
        }
        .background {
            VisualEffectBlur(style: .systemUltraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.28), radius: 24, y: -4)
    }

    // MARK: - Sections

    private var dragHandle: some View {
        Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                isExpanded = false
            }
        } label: {
            Capsule()
                .fill(.secondary.opacity(0.45))
                .frame(width: 38, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(location.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(location.localizedName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private var chronologySection: some View {
        Label {
            Text(location.formattedActiveRange)
                .font(.subheadline.weight(.medium))
        } icon: {
            Image(systemName: "clock")
                .foregroundStyle(.orange)
        }
        .foregroundStyle(.primary)
    }

    private var scriptureSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Scripture")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            FlowLayout(spacing: 8) {
                ForEach(location.scriptureReferences) { reference in
                    let isSelected = highlightedReference?.matches(reference) == true

                    Button {
                        onScriptureTapped(reference)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "book.fill")
                                .font(.caption2)
                            Text(reference.citation)
                                .font(.caption.weight(.semibold))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected
                                ? Color.orange.opacity(0.38)
                                : Color.orange.opacity(0.16),
                            in: Capsule()
                        )
                        .overlay {
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.orange : Color.orange.opacity(0.35),
                                    lineWidth: isSelected ? 1.5 : 1
                                )
                        }
                        .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var debatedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                    showingAlternativeSites.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: showingAlternativeSites ? "map.fill" : "map")
                        .font(.subheadline.weight(.semibold))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Alternative Sites Proposed")
                            .font(.subheadline.weight(.semibold))

                        Text(showingAlternativeSites ? "Tap to hide alternative pins" : "Tap to view alternative pins on map")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: showingAlternativeSites ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(white: 0.55).opacity(0.16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color(white: 0.7).opacity(0.28), lineWidth: 0.5)
                        }
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            if showingAlternativeSites, let alternatives = location.alternativeLocations {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(alternatives) { alternative in
                        HStack(spacing: 8) {
                            Circle()
                                .strokeBorder(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                .frame(width: 8, height: 8)
                            Text(alternative.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.leading, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func academicNote(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Text(note)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(Color(white: 0.5).opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Flow Layout

/// Lightweight wrapping layout for scripture citation chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                proposal: .unspecified
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x)
        }

        return (CGSize(width: maxX, height: y + rowHeight), positions)
    }
}

#Preview {
    ZStack(alignment: .bottom) {
        Color.black.ignoresSafeArea()

        LocationDetailCard(
            location: BiblicalLocation(
                name: "Mount Sinai (Horeb)",
                localizedName: "הַר סִינַי",
                latitude: 28.5391,
                longitude: 33.9738,
                activeYearStart: -1447,
                activeYearEnd: -1446,
                scriptureReferences: [
                    ScriptureReference(book: "Exodus", chapter: 19, verse: 20)
                ],
                siteConfidence: .debated,
                debatedNote: "Scripture does not identify the precise location of Mount Sinai. Multiple proposals are shown without endorsing any single theory.",
                isDebated: true,
                alternativeLocations: [
                    AlternativeLocation(name: "Jebel al-Lawz — Northwest Arabia", latitude: 28.655, longitude: 35.337),
                    AlternativeLocation(name: "Mount Serbal — South Sinai", latitude: 28.661, longitude: 33.644)
                ]
            ),
            isExpanded: .constant(true),
            showingAlternativeSites: .constant(true),
            highlightedReference: .constant(ScriptureReference(book: "Exodus", chapter: 19, verse: 20)),
            onScriptureTapped: { _ in },
            onDismiss: {}
        )
        .padding()
    }
    .preferredColorScheme(.dark)
}
