//
//  LaunchSplashView.swift
//  BibleMap3D
//
//  Branded splash shown instantly while map data loads.
//

import SwiftUI

struct LaunchSplashView: View {
    var statusMessage: String = "Preparing the map…"

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.07, blue: 0.12),
                    Color(red: 0.10, green: 0.11, blue: 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.14))
                        .frame(width: 92, height: 92)

                    Image(systemName: "map.fill")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(.orange.gradient)
                }

                VStack(spacing: 6) {
                    Text("BibleMap3D")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("Explore scripture on the map")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 10) {
                    ProgressView()
                        .tint(.orange)

                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
            }
            .padding(.bottom, 40)
        }
    }
}

#Preview {
    LaunchSplashView()
        .preferredColorScheme(.dark)
}
