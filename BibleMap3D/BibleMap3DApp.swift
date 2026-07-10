//
//  BibleMap3DApp.swift
//  BibleMap3D
//
//  Created by Agent 00 on 7/9/26.
//

import SwiftUI

@main
struct BibleMap3DApp: App {
    var body: some Scene {
        WindowGroup {
            MainAppShell()
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Main App

private struct MainAppShell: View {
    @State private var premiumAccess = PremiumAccessController.shared
    @State private var appPreferences = AppPreferences.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            ContentView()
                .environment(premiumAccess)

            if !appPreferences.hasCompletedOnboarding {
                OnboardingView {
                    withAnimation(AppMotion.fluidSpring) {
                        appPreferences.completeOnboarding()
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .task(priority: .utility) {
            await DatabaseManager.shared.loadIfNeeded()
        }
        .task(priority: .background) {
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            await premiumAccess.refreshEntitlements()
            await DailyQuoteNotificationService.shared.configureOnLaunch()
        }
        .task(priority: .background) {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            ScripturePassageStore.shared.scheduleReferencedLoad()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task(priority: .background) {
                await premiumAccess.refreshEntitlements()
                await DailyQuoteNotificationService.shared.refreshSchedule()
            }
        }
    }
}
