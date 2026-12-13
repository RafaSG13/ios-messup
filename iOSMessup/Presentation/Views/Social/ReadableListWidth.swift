//
//  ReadableListWidth.swift
//  iOSMessup
//

import SwiftUI

// MARK: - ReadableListWidthModifier

/// Keeps a list's content to a readable column on wide screens (iPad, landscape) by growing the horizontal content
/// margins; on a phone the margins stay at zero.
private struct ReadableListWidthModifier: ViewModifier {
    private static let maxContentWidth: CGFloat = 640
    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                margin = max(0, (width - Self.maxContentWidth) / 2)
            }
    }
}

extension View {
    /// Limits a `List`'s content width to a readable column on wide screens.
    func readableListWidth() -> some View {
        modifier(ReadableListWidthModifier())
    }
}
