import SwiftUI
import UIKit

/// Coal / molten-orange visual language from the Ferguson mockup (issue #33).
/// Dark-only. Later screens should read tokens and components from here.
enum GarageTheme {
    // MARK: Color tokens

    /// App background `#141414`.
    static let background = Color(hex: 0x141414)
    /// Card fill `#22211f`.
    static let cardFill = Color(hex: 0x22211f)
    /// Card border `#35342f`.
    static let cardBorder = Color(hex: 0x35342f)
    /// Plan / raised card fill `#2a2926`.
    static let raisedFill = Color(hex: 0x2a2926)
    /// Control border for chips, segments, and ghost buttons `#4a4a45`.
    static let controlBorder = Color(hex: 0x4a4a45)
    /// Primary text `#f5f2ee`.
    static let primaryText = Color(hex: 0xf5f2ee)
    /// Secondary text at 60% of primary (issue range 50–68%).
    static let secondaryText = Color(hex: 0xf5f2ee).opacity(0.60)
    /// Muted text at 50% of primary.
    static let mutedText = Color(hex: 0xf5f2ee).opacity(0.50)
    /// Single accent `#e83e08`.
    static let accent = Color(hex: 0xe83e08)
    /// Bright accent `#ff6a33` for highlights, progress fill, and the active tab.
    static let accentBright = Color(hex: 0xff6a33)
    /// Success / tick green `#9ed69e` — checkmarks and PR arrows only.
    static let success = Color(hex: 0x9ed69e)
    /// Progress track `#333333`.
    static let progressTrack = Color(hex: 0x333333)
    /// List dividers: white at 12%.
    static let divider = Color.white.opacity(0.12)
    /// Tab bar top border: white at 14%.
    static let tabBarBorder = Color.white.opacity(0.14)
    /// Active tab wash `rgba(255,77,18,0.14)` as written on the issue.
    static let tabWash = Color(red: 255 / 255, green: 77 / 255, blue: 18 / 255).opacity(0.14)

    // MARK: Legacy aliases (same call sites, new tokens)

    static let charcoal = background
    static let charcoalMid = cardFill
    static let steel = secondaryText
    static let steelBright = primaryText
    static let steelAccent = accent

    static let cardRadius: CGFloat = 16
    static let raisedRadius: CGFloat = 14
    static let buttonRadius: CGFloat = 12
    static let segmentRadius: CGFloat = 10
    static let tabRadius: CGFloat = 10
    static let chipRadius: CGFloat = 999
    static let roundDotSize: CGFloat = 34

    /// Flat coal background. No gradients or sheen.
    static var backgroundFill: Color { background }

    // MARK: Typography

    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        let name = weight == .heavy || weight == .black ? "BarlowCondensed-ExtraBold" : "BarlowCondensed-Bold"
        return .custom(name, size: size)
    }

    static func body(_ size: CGFloat = 14, weight: Font.Weight = .regular) -> Font {
        .custom(barlowName(weight), size: size)
    }

    static func eyebrow(_ size: CGFloat = 11) -> Font {
        .custom("Barlow-ExtraBold", size: size)
    }

    static func timer(_ size: CGFloat = 46) -> Font {
        .custom("BarlowCondensed-Bold", size: size).monospacedDigit()
    }

    static func stat(_ size: CGFloat = 31) -> Font {
        .custom("BarlowCondensed-Bold", size: size).monospacedDigit()
    }

    private static func barlowName(_ weight: Font.Weight) -> String {
        switch weight {
        case .medium: return "Barlow-Medium"
        case .semibold: return "Barlow-SemiBold"
        case .bold: return "Barlow-Bold"
        case .heavy, .black: return "Barlow-ExtraBold"
        default: return "Barlow-Regular"
        }
    }

    /// Tab bar, navigation bar, and control chrome. Safe to call more than once.
    static func applyChrome() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(GarageTheme.background)
        tab.shadowColor = UIColor.white.withAlphaComponent(0.14)
        let item = UITabBarItemAppearance()
        let muted = UIColor(GarageTheme.primaryText).withAlphaComponent(0.55)
        let active = UIColor(GarageTheme.accentBright)
        item.normal.iconColor = muted
        item.normal.titleTextAttributes = [
            .foregroundColor: muted,
            .font: UIFont(name: "Barlow-SemiBold", size: 10) ?? .systemFont(ofSize: 10, weight: .semibold),
        ]
        item.selected.iconColor = active
        item.selected.titleTextAttributes = [
            .foregroundColor: active,
            .font: UIFont(name: "Barlow-ExtraBold", size: 10) ?? .systemFont(ofSize: 10, weight: .heavy),
        ]
        tab.stackedLayoutAppearance = item
        tab.inlineLayoutAppearance = item
        tab.compactInlineLayoutAppearance = item
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
        UITabBar.appearance().tintColor = active
        UITabBar.appearance().unselectedItemTintColor = muted

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(GarageTheme.background)
        nav.titleTextAttributes = [
            .foregroundColor: UIColor(GarageTheme.primaryText),
            .font: UIFont(name: "BarlowCondensed-Bold", size: 20) ?? .systemFont(ofSize: 20, weight: .bold),
        ]
        nav.largeTitleTextAttributes = [
            .foregroundColor: UIColor(GarageTheme.primaryText),
            .font: UIFont(name: "BarlowCondensed-ExtraBold", size: 30) ?? .systemFont(ofSize: 30, weight: .heavy),
        ]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = UIColor(GarageTheme.accentBright)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

struct GarageBackground: View {
    var body: some View {
        GarageTheme.background
            .ignoresSafeArea()
    }
}

struct GarageScreen: ViewModifier {
    func body(content: Content) -> some View {
        ZStack {
            GarageBackground()
            content
        }
        .font(GarageTheme.body(15))
        .foregroundStyle(GarageTheme.primaryText)
        .tint(GarageTheme.accentBright)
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

    /// Flat card: fill `#22211f`, 1px `#35342f` border, radius 16. No gradient, no shadow.
    func garageCard(radius: CGFloat = GarageTheme.cardRadius) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(GarageTheme.cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(GarageTheme.cardBorder, lineWidth: 1)
                    )
            )
    }

    /// Raised / plan card: fill `#2a2926`, radius 14.
    func garageRaisedCard() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: GarageTheme.raisedRadius, style: .continuous)
                    .fill(GarageTheme.raisedFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: GarageTheme.raisedRadius, style: .continuous)
                            .stroke(GarageTheme.cardBorder, lineWidth: 1)
                    )
            )
    }
}

/// Uppercase condensed display title (~30pt).
struct GarageDisplayTitle: View {
    let text: String
    var size: CGFloat = 30

    var body: some View {
        Text(text.uppercased())
            .font(GarageTheme.display(size, weight: .heavy))
            .foregroundStyle(GarageTheme.primaryText)
            .tracking(0.4)
            .fixedSize(horizontal: false, vertical: true)
            .minimumScaleFactor(0.7)
    }
}

/// 10–12pt extra-bold uppercase eyebrow with ~0.12em tracking.
struct GarageEyebrow: View {
    let text: String
    var size: CGFloat = 11

    var body: some View {
        Text(text.uppercased())
            .font(GarageTheme.eyebrow(size))
            .tracking(size * 0.12)
            .foregroundStyle(GarageTheme.mutedText)
    }
}
