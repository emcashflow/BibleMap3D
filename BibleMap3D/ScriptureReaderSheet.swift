//
//  ScriptureReaderSheet.swift
//  BibleMap3D
//
//  Draggable bottom sheet for fullscreen or split scripture reading.
//

import SwiftUI
import UIKit

// MARK: - Detent

enum ScriptureReaderDetent: Equatable {
    case minimized
    case compact
    case expanded

    func height(in totalHeight: CGFloat) -> CGFloat {
        switch self {
        case .minimized:
            return 72
        case .compact:
            return totalHeight * 0.36
        case .expanded:
            return totalHeight * 0.93
        }
    }

    var nextHigher: ScriptureReaderDetent {
        switch self {
        case .minimized: return .compact
        case .compact: return .expanded
        case .expanded: return .expanded
        }
    }

    var nextLower: ScriptureReaderDetent {
        switch self {
        case .minimized: return .minimized
        case .compact: return .minimized
        case .expanded: return .compact
        }
    }
}

// MARK: - Slidable Panel

struct SlidableScriptureReaderPanel: View {
    let totalHeight: CGFloat
    @Binding var detent: ScriptureReaderDetent

    let linkedReferences: [ScriptureReference]
    var journeyReferences: [ScriptureReference] = []
    var journeyCheckpointReference: ScriptureReference? = nil
    @Binding var scrollCommand: ScriptureScrollCommand?
    @Binding var highlightedReference: ScriptureReference?
    var onVerseTapped: (ScriptureReference) -> Void
    var onScrollRequested: (ScriptureReference) -> Void

    @State private var dragHeight: CGFloat?
    @State private var isDragging = false
    @State private var gestureStartDetent: ScriptureReaderDetent?

    private var compactHeight: CGFloat {
        ScriptureReaderDetent.compact.height(in: totalHeight)
    }

    private var expandedHeight: CGFloat {
        ScriptureReaderDetent.expanded.height(in: totalHeight)
    }

    private var minimizedHeight: CGFloat {
        ScriptureReaderDetent.minimized.height(in: totalHeight)
    }

    private var restingHeight: CGFloat {
        detent.height(in: totalHeight)
    }

    private var displayedHeight: CGFloat {
        dragHeight ?? restingHeight
    }

    private var panelCornerRadius: CGFloat {
        if isDragging {
            let progress = (displayedHeight - minimizedHeight) / max(expandedHeight - minimizedHeight, 1)
            return 20 * (1 - progress)
        }
        return detent == .expanded ? 0 : 20
    }

  /// How much of the panel top can initiate a drag (handle + header when compact).
    private var dragCaptureHeight: CGFloat {
        switch detent {
        case .minimized:
            return displayedHeight
        case .compact:
            return 80
        case .expanded:
            return 40
        }
    }

    private let snapSpring = Animation.spring(response: 0.36, dampingFraction: 0.84)
    private let crossoverRatio: CGFloat = 0.30
    private let flingVelocityThreshold: CGFloat = 220

    var body: some View {
        VStack(spacing: 0) {
            sheetDragHandle

            ScriptureReaderView(
                linkedReferences: linkedReferences,
                journeyReferences: journeyReferences,
                journeyCheckpointReference: journeyCheckpointReference,
                scrollCommand: $scrollCommand,
                highlightedReference: $highlightedReference,
                isMinimized: detent == .minimized,
                onVerseTapped: onVerseTapped,
                onScrollRequested: onScrollRequested,
                onHeaderTapped: expandForReading
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: displayedHeight, alignment: .top)
        .clipped()
        .frame(maxWidth: .infinity)
        .background {
            VisualEffectBlur(style: .systemChromeMaterial)
        }
        .clipShape(RoundedRectangle(cornerRadius: panelCornerRadius, style: .continuous))
        .overlay {
            if panelCornerRadius > 0 {
                RoundedRectangle(cornerRadius: panelCornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            }
        }
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: dragCaptureHeight)
                .contentShape(Rectangle())
                .gesture(sheetDragGesture)
        }
        .shadow(
            color: .black.opacity(detent == .expanded ? 0.28 : 0.12),
            radius: detent == .expanded ? 18 : 8,
            y: detent == .expanded ? -6 : -2
        )
        .animation(isDragging ? nil : snapSpring, value: detent)
        .animation(isDragging ? nil : snapSpring, value: displayedHeight)
        .onChange(of: detent) { _, _ in
            dragHeight = nil
            gestureStartDetent = nil
        }
    }

    private var sheetDragHandle: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(.secondary.opacity(isDragging ? 0.75 : 0.5))
                .frame(width: isDragging ? 44 : 36, height: 4)
                .padding(.top, detent == .minimized ? 6 : 8)
        }
        .frame(height: detent == .minimized ? 22 : 28)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            toggleDetent()
        }
    }

    private var sheetDragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if gestureStartDetent == nil {
                    gestureStartDetent = detent
                }
                isDragging = true
                let proposed = restingHeight - value.translation.height
                dragHeight = min(max(proposed, minimizedHeight), expandedHeight)
            }
            .onEnded { value in
                isDragging = false
                let current = dragHeight ?? restingHeight
                let startDetent = gestureStartDetent ?? detent
                gestureStartDetent = nil

                let target = resolveSnapTarget(
                    from: startDetent,
                    currentHeight: current,
                    verticalVelocity: value.velocity.height
                )

                if target != detent {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }

                withAnimation(snapSpring) {
                    detent = target
                }
                dragHeight = nil
            }
    }

    private func resolveSnapTarget(
        from startDetent: ScriptureReaderDetent,
        currentHeight: CGFloat,
        verticalVelocity: CGFloat
    ) -> ScriptureReaderDetent {
        if verticalVelocity < -flingVelocityThreshold {
            return startDetent.nextHigher
        }
        if verticalVelocity > flingVelocityThreshold {
            return startDetent.nextLower
        }

        switch startDetent {
        case .minimized:
            let toCompact = minimizedHeight + (compactHeight - minimizedHeight) * crossoverRatio
            guard currentHeight >= toCompact else { return .minimized }
            let toExpanded = compactHeight + (expandedHeight - compactHeight) * crossoverRatio
            return currentHeight >= toExpanded ? .expanded : .compact

        case .compact:
            let toExpanded = compactHeight + (expandedHeight - compactHeight) * crossoverRatio
            if currentHeight >= toExpanded { return .expanded }
            let toMinimized = compactHeight - (compactHeight - minimizedHeight) * crossoverRatio
            if currentHeight <= toMinimized { return .minimized }
            return .compact

        case .expanded:
            let toCompact = expandedHeight - (expandedHeight - compactHeight) * crossoverRatio
            guard currentHeight <= toCompact else { return .expanded }
            let toMinimized = compactHeight - (compactHeight - minimizedHeight) * crossoverRatio
            return currentHeight <= toMinimized ? .minimized : .compact
        }
    }

    private func toggleDetent() {
        let target: ScriptureReaderDetent
        switch detent {
        case .minimized: target = .compact
        case .compact: target = .expanded
        case .expanded: target = .compact
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(snapSpring) {
            detent = target
        }
    }

    private func expandForReading() {
        if detent == .minimized {
            withAnimation(snapSpring) {
                detent = .compact
            }
        }
    }
}

// MARK: - Expand Helper

extension ScriptureReaderDetent {
    mutating func expandForReading() {
        if self == .minimized {
            self = .compact
        }
    }

    mutating func expandForScriptureNavigation() {
        if self == .minimized {
            self = .compact
        }
    }
}
