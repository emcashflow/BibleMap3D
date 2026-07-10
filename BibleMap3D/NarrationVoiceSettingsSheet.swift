//
//  NarrationVoiceSettingsSheet.swift
//  BibleMap3D
//
//  Choose on-device vs OpenAI natural narration.
//

import SwiftUI
import AVFoundation

struct NarrationVoiceSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var preferences = NarrationPreferences.shared

    @State private var apiKeyDraft: String = ""
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    enginePicker
                    if preferences.engine == .openAI {
                        openAISection
                    } else {
                        systemTips
                    }
                }
                .padding(AppSpacing.md)
            }
            .navigationTitle("Narration Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                apiKeyDraft = preferences.openAIAPIKey
            }
        }
        .preferredColorScheme(.dark)
    }

    private var enginePicker: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Engine")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            ForEach(NarrationEngine.allCases) { engine in
                Button {
                    withAnimation(AppMotion.snapSpring) {
                        preferences.engine = engine
                    }
                } label: {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(engine.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(engine.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: preferences.engine == engine ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(preferences.engine == engine ? .orange : .secondary)
                    }
                    .padding(AppSpacing.sm)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(preferences.engine == engine ? Color.orange.opacity(0.12) : Color.white.opacity(0.05))
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frostedPanel(cornerRadius: 16)
    }

    private var openAISection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("OpenAI API Key")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                SecureField("sk-…", text: $apiKeyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .padding(AppSpacing.sm)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                Button("Save Key") {
                    let trimmed = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    preferences.openAIAPIKey = trimmed
                    if !trimmed.isEmpty {
                        preferences.engine = .openAI
                    }
                    JourneyNarrationVoice.resetVoiceCache()
                    statusMessage = preferences.hasOpenAIKey
                        ? "API key saved securely. Natural narration enabled."
                        : "Key cleared."
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

                Text("Your key stays on this device. Audio is cached after the first play.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("Voice")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                ForEach(OpenAINarrationVoice.allCases) { voice in
                    Button {
                        preferences.openAIVoice = voice
                    } label: {
                        HStack {
                            Text(voice.title)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: preferences.openAIVoice == voice ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(preferences.openAIVoice == voice ? .orange : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }

    private var systemTips: some View {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Bundled narration clips play instantly when included in the app.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Better On-Device Voices")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            Text("iOS ships with basic robotic voices. For free improvement, download Enhanced voices:")
            Text("Settings → Accessibility → Spoken Content → Voices → English → Alex (Enhanced)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Current voice: \(JourneyNarrationVoice.preferredVoice().name)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, AppSpacing.xs)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(AppSpacing.md)
        .frostedPanel(cornerRadius: 16)
    }
}

#Preview {
    NarrationVoiceSettingsSheet()
}
