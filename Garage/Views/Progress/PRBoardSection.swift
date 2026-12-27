import SwiftUI

/// Personal records per movement: best load, estimated 1RM (barbell only), most reps at a load, fastest time.
struct PRBoardSection: View {
    let rows: [ProgressBoardRow]
    let previewCount: Int
    @Binding var showAll: Bool

    private var visibleRows: [ProgressBoardRow] {
        showAll ? rows : Array(rows.prefix(previewCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressSectionTitle(
                title: "PR board",
                detail: "Your bests per movement. Estimated 1RM uses barbell sets of 1–10 reps."
            )

            if rows.isEmpty {
                Text("No loads, reps, or times to compare yet.")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.secondaryText)
            }

            ForEach(visibleRows) { row in
                NavigationLink(value: ProgressRoute.movement(row.movementKey)) {
                    PRBoardRowView(row: row)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("progress-record-\(row.movementKey)")
            }

            if rows.count > previewCount {
                Button(showAll ? "Show fewer" : "Show all \(rows.count) movements") {
                    withAnimation(.easeInOut(duration: 0.2)) { showAll.toggle() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
            }
        }
    }
}

struct PRBoardRowView: View {
    let row: ProgressBoardRow

    private var cells: [(label: String, value: ProgressRecordValue)] {
        var list: [(String, ProgressRecordValue)] = []
        if let value = row.bestLoad { list.append(("Best load", value)) }
        if let value = row.bestOneRepMax { list.append(("Est. 1RM", value)) }
        if let value = row.mostReps { list.append((row.bestLoad == nil ? "Most reps" : "Reps at best", value)) }
        if let value = row.fastestTime { list.append(("Fastest", value)) }
        return list
    }

    var body: some View {
        ProgressCard {
            HStack(alignment: .firstTextBaseline) {
                Text(row.movementName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(row.pattern.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(ProgressPalette.color(for: row.pattern))
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.mutedText)
            }

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(cells, id: \.label) { cell in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cell.label.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GarageTheme.mutedText)
                        Text(cell.value.text)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                        if cell.value.isEstimated {
                            FromNotesBadge()
                        }
                    }
                }
            }

            Text("Last logged \(ProgressFormat.shortDay(row.lastLogged)) · \(row.entryCount) \(row.entryCount == 1 ? "log" : "logs")")
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the movement chart and recent logs.")
    }
}
