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
            return 84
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
    /// Space taken by trial banner, timeline, journey panel, etc. above this sheet.
    let reservedHeightAboveSheet: CGFloat
    @Binding var detent: ScriptureReaderDetent
    var onDisplayedHeightChange: ((CGFloat) -> Void)? = nil

    let linkedReferences: [ScriptureReference]
    var journeyReferences: [ScriptureReference] = []
    var journeyCheckpointReference: ScriptureReference? = nil
    @Binding var scrollCommand: ScriptureScrollCommand?
    @Binding var highlightedReference: ScriptureReference?
    var onVerseTapped: (ScriptureReference) -> Void
    var onScrollRequested: (ScriptureReference) -> Void

    @State private var dragHeight: CGFloat?
    @State private var dragStartHeight: CGFloat?
    @State private var isDragging = false
    @State private var lastReportedHeight: CGFloat?

    private var compactHeight: CGFloat {
        ScriptureReaderDetent.compact.height(in: totalHeight)
    }

    private var expandedHeight: CGFloat {
        ScriptureReaderDetent.expanded.height(in: totalHeight)
    }

    /// Caps sheet height so timeline/journey chrome above cannot be pushed off-screen.
    private var maximumSheetHeight: CGFloat {
        let available = totalHeight - reservedHeightAboveSheet
        return min(expandedHeight, max(minimizedHeight, available))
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

    private var isReaderMinimized: Bool {
        detent == .minimized || displayedHeight < compactHeight * 0.62
    }

    private var panelCornerRadius: CGFloat {
        if isDragging {
            let progress = (displayedHeight - minimizedHeight) / max(maximumSheetHeight - minimizedHeight, 1)
            return 20 * (1 - progress)
        }
        return 20
    }

    private var dragCaptureHeight: CGFloat {
        isReaderMinimized ? 26 : 40
    }

    private let snapSpring = Animation.spring(response: 0.38, dampingFraction: 0.86)
    private let flingVelocityThreshold: CGFloat = 450

    var body: some View {
        VStack(spacing: 0) {
            sheetDragHandle

            ScriptureReaderView(
                linkedReferences: linkedReferences,
                journeyReferences: journeyReferences,
                journeyCheckpointReference: journeyCheckpointReference,
                scrollCommand: $scrollCommand,
                highlightedReference: $highlightedReference,
                isMinimized: isReaderMinimized,
                onVerseTapped: onVerseTapped,
                onScrollRequested: onScrollRequested,
                onHeaderTapped: expandForReading
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollDisabled(isDragging)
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
        .shadow(
            color: .black.opacity(detent == .expanded ? 0.28 : 0.12),
            radius: detent == .expanded ? 18 : 8,
            y: detent == .expanded ? -6 : -2
        )
        .onChange(of: displayedHeight) { _, height in
            reportDisplayedHeight(height)
        }
    }

    private func reportDisplayedHeight(_ height: CGFloat) {
        if let lastReportedHeight, abs(lastReportedHeight - height) < 1, isDragging {
            return
        }
        lastReportedHeight = height
        onDisplayedHeightChange?(height)
    }

    private var sheetDragHandle: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(.secondary.opacity(isDragging ? 0.8 : 0.5))
                .frame(width: isDragging ? 44 : 36, height: 5)
                .padding(.top, 10)
        }
        .frame(height: dragCaptureHeight)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .highPriorityGesture(sheetDragGesture)
    }

    private var sheetDragGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                if dragStartHeight == nil {
                    dragStartHeight = restingHeight
                }
                isDragging = true

                let proposed = dragStartHeight! - value.translation.height
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    dragHeight = min(max(proposed, minimizedHeight), maximumSheetHeight)
                }
            }
            .onEnded { value in
                let startHeight = dragStartHeight ?? restingHeight
                let current = dragHeight ?? startHeight
                dragStartHeight = nil

                let isTap = abs(value.translation.height) < 8 && abs(value.velocity.height) < 120
                if isTap {
                    finishDrag(at: current, target: nextToggleDetent(from: detent), animateFrom: current)
                    return
                }

                let target = resolveSnapTarget(currentHeight: current, velocity: value.velocity.height)
                finishDrag(at: current, target: target, animateFrom: current)
            }
    }

    private func finishDrag(at currentHeight: CGFloat, target: ScriptureReaderDetent, animateFrom releaseHeight: CGFloat) {
        let targetHeight = target.height(in: totalHeight)
        let previousDetent = detent
        isDragging = false
        detent = target

        if target != previousDetent {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        if abs(releaseHeight - targetHeight) < 1 {
            dragHeight = nil
            return
        }

        dragHeight = releaseHeight
        withAnimation(snapSpring) {
            dragHeight = targetHeight
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            guard !isDragging else { return }
            dragHeight = nil
        }
    }

    private func resolveSnapTarget(currentHeight: CGFloat, velocity: CGFloat) -> ScriptureReaderDetent {
        if velocity < -flingVelocityThreshold {
            return nearestDetent(to: currentHeight).nextHigher
        }
        if velocity > flingVelocityThreshold {
            return nearestDetent(to: currentHeight).nextLower
        }
        return nearestDetent(to: currentHeight)
    }

    private func nearestDetent(to height: CGFloat) -> ScriptureReaderDetent {
        let candidates: [(ScriptureReaderDetent, CGFloat)] = [
            (.minimized, minimizedHeight),
            (.compact, compactHeight),
            (.expanded, maximumSheetHeight)
        ]
        return candidates.min(by: { abs($0.1 - height) < abs($1.1 - height) })!.0
    }

    private func nextToggleDetent(from detent: ScriptureReaderDetent) -> ScriptureReaderDetent {
        switch detent {
        case .minimized: return .compact
        case .compact: return .expanded
        case .expanded: return .compact
        }
    }

    private func expandForReading() {
        guard detent == .minimized else { return }
        finishDrag(at: minimizedHeight, target: .compact, animateFrom: minimizedHeight)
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
