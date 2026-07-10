//
//  TrialBannerView.swift
//  BibleMap3D
//
//  Compact reminder during the free trial period.
//

import SwiftUI

struct TrialBannerView: View {
    let daysRemaining: Int
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "gift.fill")
                    .foregroundStyle(.orange)
                Text("\(daysRemaining) day\(daysRemaining == 1 ? "" : "s") left in your free trial")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("Subscribe")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.orange)
            }
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, 8)
            .frostedPanel(cornerRadius: 12, material: .systemUltraThinMaterialDark)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    TrialBannerView(daysRemaining: 3, onTap: {})
        .padding()
        .preferredColorScheme(.dark)
}
