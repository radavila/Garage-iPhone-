import Charts
import SwiftUI

/// One movement: a chart over time (estimated 1RM, top set, best reps, or time), its records, and the last 10 logs.
struct MovementDetailView: View {
    let detail: ProgressMovementDetail
    let gymNames: [String: String]
    let filterLabel: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.row.movementName)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("\(detail.row.pattern.capitalized) · \(filterLabel)")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                }

                chartCard

                PRBoardRowView(row: detail.row, showsChevron: false)

                VStack(alignment: .leading, spacing: 10) {
                    ProgressSectionTitle(title: "Recent logs", detail: "Newest first, up to \(ProgressService.recentLimit).")
                    ForEach(detail.recent) { entry in
                        NavigationLink(value: ProgressRoute.session(entry.sessionId)) {
                            recentRow(entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .garageScrollContent()
        }
        .garageScreen()
        .navigationTitle(detail.row.movementName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(GarageTheme.charcoal, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .accessibilityIdentifier("progress-movement-detail")
    }

    @ViewBuilder
    private var chartCard: some View {
        ProgressCard {
            if let metric = detail.metric, !detail.points.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(metric.label.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GarageTheme.mutedText)
                    Spacer()
                    if let last = detail.points.last {
                        Text(detail.valueText(last.value))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(GarageTheme.primaryText)
                    }
                }

                Chart(detail.points) { point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value(metric.label, point.value)
                    )
                    .foregroundStyle(GarageTheme.steelBright)
                    .interpolationMethod(.monotone)

                    PointMark(
                        x: .value("Date", point.date),
                        y: .value(metric.label, point.value)
                    )
                    .foregroundStyle(point.isEstimated ? GarageTheme.mutedText : GarageTheme.steelBright)
                    .symbol(point.isEstimated ? .square : .circle)
                    .symbolSize(point.isEstimated ? 36 : 48)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(GarageTheme.divider)
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(GarageTheme.divider)
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(axisText(number, metric: metric))
                                    .foregroundStyle(GarageTheme.secondaryText)
                            }
                        }
                    }
                }
                .frame(height: 200)
                .accessibilityLabel("\(metric.label) over time")
                .accessibilityIdentifier("progress-movement-chart")

                Text(caption(metric))
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            } else {
                Text("Log loads, reps, or times for this movement to see a chart.")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
        }
    }

    private func axisText(_ value: Double, metric: ProgressMetric) -> String {
        switch metric {
        case .time: return SetNumberFormat.clock(Int(value))
        default: return SetNumberFormat.number(value.rounded())
        }
    }

    private func caption(_ metric: ProgressMetric) -> String {
        var text: String
        switch metric {
        case .estimatedOneRepMax:
            text = "Estimated from your best set each session: load × (1 + reps ÷ 30), with reps in reserve added when you logged effort. An estimate, not a tested max."
        case .topSetLoad:
            text = "Heaviest completed set each session, in \(detail.unit.rawValue)."
        case .bestReps:
            text = "Most reps in one set each session."
        case .time:
            text = "Fastest time each session; lower is faster."
        }
        if detail.points.contains(where: \.isEstimated) {
            text += " Square points are read from older notes."
        }
        return text
    }

    private func recentRow(_ entry: ProgressMovementEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(ProgressFormat.day(entry.date)) · \(ProgressService.gymLabel(entry.gymId, gymNames: gymNames))")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
                HStack(spacing: 6) {
                    Text(entry.summary.isEmpty ? "No sets logged" : entry.summary)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(entry.summary.isEmpty ? GarageTheme.mutedText : .white)
                    if entry.isFromNotes { FromNotesBadge() }
                    if entry.isAdapted { AdaptedBadge(wasName: nil) }
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GarageTheme.mutedText)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(GarageTheme.divider).frame(height: 1)
        }
    }
}
