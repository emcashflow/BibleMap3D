//
//  OnboardingView.swift
//  BibleMap3D
//
//  First-run walkthrough for map, journeys, and daily inspiration.
//

import SwiftUI

struct OnboardingView: View {
    @Bindable private var preferences = AppPreferences.shared
    @State private var page = 0

    var onFinish: () -> Void

    private let pages: [(icon: String, title: String, body: String)] = [
        (
            "clock.arrow.circlepath",
            "Travel Through Time",
            "Scrub the timeline to see biblical places appear on the satellite map as history unfolds."
        ),
        (
            "point.topleft.down.to.point.bottomright.curvepath",
            "Follow Guided Journeys",
            "Walk the Exodus, Galilee, and more with cinematic flights, scripture, and narrated stops."
        ),
        (
            "bell.fill",
            "Daily Inspiration",
            "Optional: one encouraging Bible verse each day at 11:11 AM — tap the bell anytime to customize."
        )
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.14),
                    Color(red: 0.14, green: 0.09, blue: 0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: AppSpacing.lg) {
                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                        pageCard(item)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))

                Button(action: advance) {
                    Text(page == pages.count - 1 ? "Start Exploring" : "Continue")
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.sm)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .padding(.horizontal, AppSpacing.lg)

                if page < pages.count - 1 {
                    Button("Skip") {
                        finish()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, AppSpacing.lg)
        }
        .preferredColorScheme(.dark)
    }

    private func pageCard(_ item: (icon: String, title: String, body: String)) -> some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()

            Image(systemName: item.icon)
                .font(.system(size: 56))
                .foregroundStyle(
                    LinearGradient(colors: [.orange, .yellow], startPoint: .topLeading, endPoint: .bottomTrailing)
                )

            Text(item.title)
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)

            Text(item.body)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, AppSpacing.lg)

            Spacer()
        }
    }

    private func advance() {
        if page < pages.count - 1 {
            withAnimation(AppMotion.fluidSpring) {
                page += 1
            }
        } else {
            finish()
        }
    }

    private func finish() {
        preferences.completeOnboarding()
        onFinish()
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
