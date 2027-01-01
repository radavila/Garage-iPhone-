import Charts
import SwiftUI

/// Average RPE by Monday week (line) and by movement (bars). Uses logged effort only.
struct EffortTrendChart: View {
    let weeks: [ProgressRPEWeek]
    let movements: [ProgressRPEMovement]

    private var plottedWeeks: [ProgressRPEWeek] {
        weeks.filter { $0.average != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressSectionTitle(
                title: "Effort trend",
                detail: "Average RPE by week and by movement. Only sets with logged effort count."
            )

            ProgressCard {
                if plottedWeeks.isEmpty && movements.isEmpty {
                    Text("No effort logged in this range.")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                } else {
                    if !plottedWeeks.isEmpty {
                        Text("BY WEEK")
                            .font(GarageTheme.eyebrow(11))
                            .tracking(1.3)
                            .foregroundStyle(GarageTheme.mutedText)
                        Chart(plottedWeeks) { week in
                            LineMark(
                                x: .value("Week", week.weekStart, unit: .weekOfYear),
                                y: .value("RPE", week.average ?? 0)
                            )
                            .foregroundStyle(GarageTheme.accentBright)
                            .interpolationMethod(.linear)
                            PointMark(
                                x: .value("Week", week.weekStart, unit: .weekOfYear),
                                y: .value("RPE", week.average ?? 0)
                            )
                            .foregroundStyle(GarageTheme.accentBright)
                        }
                        .chartYScale(domain: 1...10)
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .weekOfYear, count: max(1, plottedWeeks.count / 4))) { _ in
                                AxisGridLine().foregroundStyle(GarageTheme.divider)
                                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                                    .foregroundStyle(GarageTheme.secondaryText)
                            }
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading, values: [2, 4, 6, 8, 10]) { _ in
                                AxisGridLine().foregroundStyle(GarageTheme.divider)
                                AxisValueLabel().foregroundStyle(GarageTheme.secondaryText)
                            }
                        }
                        .frame(height: 180)
                        .accessibilityLabel("Average RPE by week")
                        .accessibilityIdentifier("progress-rpe-week-chart")
                    }

                    if !movements.isEmpty {
                        Text("BY MOVEMENT")
                            .font(GarageTheme.eyebrow(11))
                            .tracking(1.3)
                            .foregroundStyle(GarageTheme.mutedText)
                            .padding(.top, plottedWeeks.isEmpty ? 0 : 8)
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(movements) { row in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(row.movementName)
                                            .font(GarageTheme.body(13, weight: .semibold))
                                            .foregroundStyle(GarageTheme.primaryText)
                                        Spacer()
                                        Text(String(format: "%.1f", row.average))
                                            .font(GarageTheme.body(13))
                                            .foregroundStyle(GarageTheme.secondaryText)
                                    }
                                    GeometryReader { geo in
                                        let fraction = max(0, min(1, (row.average - 1) / 9))
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(GarageTheme.progressTrack)
                                            Capsule()
                                                .fill(GarageTheme.accentBright)
                                                .frame(width: geo.size.width * fraction)
                                        }
                                    }
                                    .frame(height: 10)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(row.movementName), average RPE \(String(format: "%.1f", row.average))")
                            }
                        }
                        .accessibilityIdentifier("progress-rpe-movement-chart")
                    }
                }
            }
        }
    }
}
