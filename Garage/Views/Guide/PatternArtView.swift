import SwiftUI

/// One of six vector pattern illustrations (`Pattern<Name>` in the asset catalog).
struct PatternArtView: View {
    let pattern: MovementPattern
    var size: CGFloat = 96

    var body: some View {
        Image(Self.assetName(for: pattern))
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .foregroundStyle(GarageTheme.steelBright)
            .padding(size * 0.14)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(GarageTheme.charcoalMid.opacity(0.8))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                            .stroke(GarageTheme.divider, lineWidth: 1)
                    )
            )
            .accessibilityLabel("\(pattern.label) pattern illustration")
    }

    static func assetName(for pattern: MovementPattern) -> String {
        "Pattern" + pattern.rawValue.prefix(1).uppercased() + pattern.rawValue.dropFirst()
    }
}

#Preview {
    HStack {
        ForEach(MovementPattern.allCases) { PatternArtView(pattern: $0, size: 56) }
    }
    .padding()
    .garageScreen()
}
