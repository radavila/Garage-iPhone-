import SwiftUI

struct GarageWordmark: View {
    var size: CGFloat = 44

    var body: some View {
        Text("SWEAT BUDDY")
            .font(GarageTheme.display(size, weight: .heavy))
            .foregroundStyle(GarageTheme.primaryText)
            .tracking(size * 0.04)
            .minimumScaleFactor(0.55)
            .lineLimit(1)
            .accessibilityLabel("Sweat Buddy")
            .accessibilityAddTraits(.isHeader)
    }
}

struct GarageSectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(GarageTheme.display(30, weight: .heavy))
                .foregroundStyle(GarageTheme.primaryText)
                .tracking(0.4)
            if let subtitle {
                Text(subtitle)
                    .font(GarageTheme.body(14))
                    .foregroundStyle(GarageTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GarageEmptyState: View {
    let title: String
    let message: String
    var systemImage: String = "square.dashed"

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(GarageTheme.accentBright)
            Text(title.uppercased())
                .font(GarageTheme.display(22, weight: .bold))
                .foregroundStyle(GarageTheme.primaryText)
            Text(message)
                .font(GarageTheme.body(14))
                .foregroundStyle(GarageTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .garageCard()
    }
}

struct GaragePrimaryButton: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(GarageTheme.body(16, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                        .fill(GarageTheme.accent)
                )
        }
        .buttonStyle(.plain)
    }
}

struct GarageGhostButton: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(GarageTheme.body(16, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                        .stroke(GarageTheme.controlBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
