import SwiftUI

/// Gym, range, and pattern filters. They apply to the PR board, weekly volume, history, and movement detail.
struct ProgressFilterBar: View {
    @Binding var filter: ProgressFilter
    let gymOptions: [ProgressGymOption]

    private var gymLabel: String {
        gymOptions.first { $0.filter == filter.gym }?.label ?? "All gyms"
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Gym", selection: $filter.gym) {
                        ForEach(gymOptions) { option in
                            Text(option.label).tag(option.filter)
                        }
                    }
                } label: {
                    chip(systemImage: "mappin.and.ellipse", text: gymLabel, active: filter.gym != .all)
                }
                .accessibilityLabel("Gym filter, \(gymLabel)")
                .accessibilityIdentifier("progress-filter-gym")

                Menu {
                    Picker("Range", selection: $filter.range) {
                        ForEach(ProgressRange.allCases) { range in
                            Text(range.label).tag(range)
                        }
                    }
                } label: {
                    chip(systemImage: "calendar", text: filter.range.label, active: filter.range != .eightWeeks)
                }
                .accessibilityLabel("Range, \(filter.range.label)")
                .accessibilityIdentifier("progress-filter-range")

                Menu {
                    Picker("Pattern", selection: $filter.pattern) {
                        Text("All patterns").tag(MovementPattern?.none)
                        ForEach(MovementPattern.allCases) { pattern in
                            Text(pattern.label.capitalized).tag(MovementPattern?.some(pattern))
                        }
                    }
                } label: {
                    chip(
                        systemImage: "square.grid.2x2",
                        text: filter.pattern?.label.capitalized ?? "All patterns",
                        active: filter.pattern != nil
                    )
                }
                .accessibilityLabel("Pattern, \(filter.pattern?.label ?? "all patterns")")
                .accessibilityIdentifier("progress-filter-pattern")
            }
        }
    }

    private func chip(systemImage: String, text: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(active ? .white : GarageTheme.steelBright)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(active ? GarageTheme.steelAccent.opacity(0.55) : GarageTheme.charcoalMid.opacity(0.8))
                .overlay(Capsule().stroke(GarageTheme.divider, lineWidth: 1))
        )
    }
}
