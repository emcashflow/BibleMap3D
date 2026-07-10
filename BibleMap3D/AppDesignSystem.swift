//
//  AppDesignSystem.swift
//  BibleMap3D
//
//  Shared visual tokens — native materials, springs, and spacing.
//

import SwiftUI

// MARK: - Spacing

enum AppSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24

    static let screenHorizontal: CGFloat = 12
    static let panelPadding: CGFloat = 12
    static let chipHorizontal: CGFloat = 10
    static let chipVertical: CGFloat = 7
}

// MARK: - Motion

enum AppMotion {
    static let fluidSpring = Animation.spring(response: 0.44, dampingFraction: 0.86)
    static let snapSpring = Animation.spring(response: 0.36, dampingFraction: 0.84)
    static let gentleSpring = Animation.spring(response: 0.52, dampingFraction: 0.9)
    static let scopeEase = Animation.easeInOut(duration: 0.25)
}

// MARK: - Materials & Chrome

struct VisualEffectBlur: UIViewRepresentable {
    var style: UIBlurEffect.Style

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        uiView.effect = UIBlurEffect(style: style)
    }
}

extension View {
    func frostedPanel(
        cornerRadius: CGFloat = 14,
        material: UIBlurEffect.Style = .systemUltraThinMaterial,
        strokeOpacity: Double = 0.2
    ) -> some View {
        background {
            VisualEffectBlur(style: material)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(strokeOpacity), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }

    func chromeCapsule() -> some View {
        padding(.horizontal, AppSpacing.chipHorizontal)
            .padding(.vertical, AppSpacing.chipVertical)
            .background(.ultraThinMaterial, in: Capsule())
    }

    /// Minimum 44×44 pt tap target for map chrome icon buttons.
    func chromeIconButton() -> some View {
        frame(width: 44, height: 44)
            .contentShape(Capsule())
            .background(.ultraThinMaterial, in: Capsule())
    }

    func premiumLockBadge() -> some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill")
                .font(.caption2.weight(.bold))
            Text("Premium")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.orange.opacity(0.14), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.5)
        }
    }
}

// MARK: - Typography helpers

enum AppFont {
    static func panelTitle() -> Font { .caption.weight(.bold) }
    static func panelSubtitle() -> Font { .caption2.weight(.medium) }
    static func headline() -> Font { .subheadline.weight(.semibold) }
}
