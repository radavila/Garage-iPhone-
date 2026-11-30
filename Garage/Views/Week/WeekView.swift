import SwiftUI

struct WeekView: View {
    private let dayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    private var todayIndex: Int {
        // Monday-first index matching the mockup strip
        let weekday = Calendar.current.component(.weekday, from: .now) // 1 = Sunday
        return (weekday + 5) % 7
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GarageWordmark()
                    .frame(maxWidth: .infinity)

                dayStrip

                GarageSectionHeader(title: "Week", subtitle: "This week")

                GarageEmptyState(
                    title: "Week plan coming soon",
                    message: "Planned sessions will show here as a calm day list. Build Today first, then Week + Log.",
                    systemImage: "calendar"
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .garageScreen()
    }

    private var dayStrip: some View {
        HStack(spacing: 0) {
            ForEach(Array(dayLetters.enumerated()), id: \.offset) { index, letter in
                VStack(spacing: 6) {
                    Text(letter)
                        .font(.subheadline.weight(index == todayIndex ? .bold : .medium))
                        .foregroundStyle(index == todayIndex ? GarageTheme.steelBright : GarageTheme.mutedText)
                    Rectangle()
                        .fill(index == todayIndex ? GarageTheme.steelAccent : Color.clear)
                        .frame(height: 2)
                        .padding(.horizontal, 6)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

#Preview {
    WeekView()
}
