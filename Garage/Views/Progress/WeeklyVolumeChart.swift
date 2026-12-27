import Charts
import SwiftUI

/// Completed sets per pattern per Monday week, as stacked bars.
struct WeeklyVolumeChart: View {
    let weeks: [ProgressVolumeWeek]
    let now: Date

    private struct Bar: Identifiable {
        var weekStart: Date
        var pattern: String
        var sets: Int
        var id: String { "\(weekStart.timeIntervalSince1970)-\(pattern)" }
    }

    private var bars: [Bar] {
        weeks.flatMap { week in
            MovementPattern.allCases.compactMap { pattern in
                guard let sets = week.setsByPattern[pattern.rawValue], sets > 0 else { return nil }
                return Bar(weekStart: week.weekStart, pattern: pattern.rawValue, sets: sets)
            }
        }
    }

    private var patternsShown: [MovementPattern] {
        let present = Set(bars.map(\.pattern))
        return MovementPattern.allCases.filter { present.contains($0.rawValue) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressSectionTitle(
                title: "Weekly volume",
                detail: "Completed sets per pattern, Monday to Sunday."
            )

            ProgressCard {
                if bars.isEmpty {
                    Text("No completed sets in this range.")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                } else {
                    Chart(bars) { bar in
                        BarMark(
                            x: .value("Week", bar.weekStart, unit: .weekOfYear),
                            y: .value("Sets", bar.sets)
                        )
                        .foregroundStyle(by: .value("Pattern", bar.pattern))
                    }
                    .chartForegroundStyleScale(
                        domain: patternsShown.map(\.rawValue),
                        range: patternsShown.map { ProgressPalette.color(for: $0.rawValue) }
                    )
                    .chartLegend(position: .bottom, alignment: .leading, spacing: 10)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .weekOfYear, count: max(1, weeks.count / 4))) { _ in
                            AxisGridLine().foregroundStyle(GarageTheme.divider)
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                                .foregroundStyle(GarageTheme.secondaryText)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine().foregroundStyle(GarageTheme.divider)
                            AxisValueLabel().foregroundStyle(GarageTheme.secondaryText)
                        }
                    }
                    .frame(height: 200)
                    .accessibilityLabel("Weekly completed sets by pattern")
                    .accessibilityIdentifier("progress-volume-chart")

                    if let latest = weeks.last {
                        Text("This week: \(latest.total) sets")
                            .font(.caption)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
            }
        }
    }
}
