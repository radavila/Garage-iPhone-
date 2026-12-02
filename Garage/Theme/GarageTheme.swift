import SwiftUI

/// Charcoal / steel visual language from Phase 0 mockups.
enum GarageTheme {
    static let charcoal = Color(red: 0.09, green: 0.10, blue: 0.11)
    static let charcoalMid = Color(red: 0.14, green: 0.15, blue: 0.17)
    static let steel = Color(red: 0.55, green: 0.60, blue: 0.66)
    static let steelBright = Color(red: 0.70, green: 0.75, blue: 0.82)
    static let steelAccent = Color(red: 0.45, green: 0.55, blue: 0.65)
    static let divider = Color.white.opacity(0.12)
    static let secondaryText = Color.white.opacity(0.55)
    static let mutedText = Color.white.opacity(0.40)

    static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.16, green: 0.17, blue: 0.19),
                charcoal,
                Color(red: 0.06, green: 0.07, blue: 0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct GarageBackground: View {
    var body: some View {
        ZStack {
            GarageTheme.backgroundGradient
            // Subtle steel sheen
            RadialGradient(
                colors: [
                    Color.white.opacity(0.06),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 420
            )
            // Fine grain overlay
            Rectangle()
                .fill(Color.white.opacity(0.015))
                .blendMode(.overlay)
        }
        .ignoresSafeArea()
    }
}

struct GarageScreen: ViewModifier {
    func body(content: Content) -> some View {
        ZStack {
            GarageBackground()
            content
        }
        .preferredColorScheme(.dark)
    }
}

extension View {
    func garageScreen() -> some View {
        modifier(GarageScreen())
    }

    /// Shared scroll chrome for phone layouts (Dynamic Island + tab bar / home indicator).
    func garageScrollContent() -> some View {
        self
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 56)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
