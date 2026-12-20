import SwiftUI

/// Compact charcoal / steel tokens for the Watch companion (matches phone language).
enum WatchTheme {
    static let charcoal = Color(red: 0.09, green: 0.10, blue: 0.11)
    static let steel = Color(red: 0.55, green: 0.60, blue: 0.66)
    static let steelBright = Color(red: 0.70, green: 0.75, blue: 0.82)
    static let steelAccent = Color(red: 0.45, green: 0.55, blue: 0.65)
    static let secondaryText = Color.white.opacity(0.55)
    static let mutedText = Color.white.opacity(0.40)

    static var background: some View {
        LinearGradient(
            colors: [
                Color(red: 0.16, green: 0.17, blue: 0.19),
                charcoal,
                Color(red: 0.06, green: 0.07, blue: 0.08),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
