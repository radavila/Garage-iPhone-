import SwiftUI

struct GarageWordmark: View {
    var size: CGFloat = 44

    var body: some View {
        Text("Sweat Buddy")
            .font(.system(size: size, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .tracking(-1.0)
            .minimumScaleFactor(0.55)
            .lineLimit(1)
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .accessibilityLabel("Sweat Buddy")
            .accessibilityAddTraits(.isHeader)
    }
}

struct GarageSectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 34, weight: .bold, design: .default))
                .foregroundStyle(.white)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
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
                .foregroundStyle(GarageTheme.steel)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(GarageTheme.charcoalMid.opacity(0.55))
                )
        )
    }
}

struct GaragePrimaryButton: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(GarageTheme.steelAccent)
                )
        }
        .buttonStyle(.plain)
    }
}
