import SwiftUI

/// Compact coal / orange tokens for the Watch companion (matches phone language, adapted).
enum WatchTheme {
    static let backgroundColor = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x14 / 255)
    static let cardFill = Color(red: 0x22 / 255, green: 0x21 / 255, blue: 0x1f / 255)
    static let cardBorder = Color(red: 0x35 / 255, green: 0x34 / 255, blue: 0x2f / 255)
    static let controlBorder = Color(red: 0x4a / 255, green: 0x4a / 255, blue: 0x45 / 255)
    static let primaryText = Color(red: 0xf5 / 255, green: 0xf2 / 255, blue: 0xee / 255)
    static let accent = Color(red: 0xe8 / 255, green: 0x3e / 255, blue: 0x08 / 255)
    static let accentBright = Color(red: 0xff / 255, green: 0x6a / 255, blue: 0x33 / 255)
    static let success = Color(red: 0x9e / 255, green: 0xd6 / 255, blue: 0x9e / 255)
    static let progressTrack = Color(red: 0x33 / 255, green: 0x33 / 255, blue: 0x33 / 255)

    static let charcoal = backgroundColor
    static let steel = primaryText.opacity(0.60)
    static let steelBright = primaryText
    static let steelAccent = accent
    static let secondaryText = primaryText.opacity(0.60)
    static let mutedText = primaryText.opacity(0.50)

    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        let name = weight == .heavy || weight == .black ? "BarlowCondensed-ExtraBold" : "BarlowCondensed-Bold"
        return .custom(name, size: size)
    }

    static func body(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .medium: name = "Barlow-Medium"
        case .semibold: name = "Barlow-SemiBold"
        case .bold: name = "Barlow-Bold"
        case .heavy, .black: name = "Barlow-ExtraBold"
        default: name = "Barlow-Regular"
        }
        return .custom(name, size: size)
    }

    static var background: some View {
        backgroundColor.ignoresSafeArea()
    }
}
