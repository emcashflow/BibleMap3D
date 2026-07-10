//
//  FavoritesOverlay.swift
//  BibleMap3D
//
//  Quick picker for starred biblical locations.
//

import SwiftUI

struct FavoritesOverlay: View {
    @Binding var isPresented: Bool
    var database: DatabaseManager
    var favorites: FavoriteLocationsStore
    var onSelectLocation: (BiblicalLocation) -> Void

    private var favoriteLocations: [BiblicalLocation] {
        favorites.locations(from: database)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if favoriteLocations.isEmpty {
                emptyState
            } else {
                favoritesList
            }
        }
        .frame(maxWidth: 340)
        .frostedPanel(cornerRadius: 16)
        .zIndex(200)
    }

    private var header: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: "star.fill")
                .foregroundStyle(.yellow)

            Text("Favorites")
                .font(.subheadline.weight(.semibold))

            Spacer()

            Button {
                isPresented = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close favorites")
        }
        .padding(AppSpacing.sm)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "star")
                .font(.title3)
                .foregroundStyle(.secondary)

            Text("Star locations from the map popup to save them here.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.bottom, AppSpacing.md)
    }

    private var favoritesList: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(favoriteLocations) { location in
                    Button {
                        select(location)
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Image(systemName: "star.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.yellow)
                                .frame(width: 20)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(location.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if let reference = location.scriptureReferences.first {
                                    Text(reference.citation)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                } else if !location.localizedName.isEmpty {
                                    Text(location.localizedName)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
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

    private func select(_ location: BiblicalLocation) {
        withAnimation(AppMotion.snapSpring) {
            isPresented = false
        }
        onSelectLocation(location)
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        FavoritesOverlay(
            isPresented: .constant(true),
            database: DatabaseManager.shared,
            favorites: FavoriteLocationsStore.shared,
            onSelectLocation: { _ in }
        )
        .padding()
    }
    .preferredColorScheme(.dark)
}
