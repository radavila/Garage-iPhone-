import SwiftUI

/// Logged sessions newest first, grouped by Monday week.
struct ProgressHistorySection: View {
    let groups: [ProgressWeekGroup]
    let gymNames: [String: String]
    let now: Date
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProgressSectionTitle(title: "History", detail: "Tap a session to see its slots and sets.")

            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(ProgressFormat.weekTitle(group.weekStart, now: now, calendar: calendar).uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.mutedText)
                        .padding(.top, 4)

                    ForEach(group.sessions) { session in
                        NavigationLink(value: ProgressRoute.session(session.id)) {
                            ProgressHistoryRow(session: session, gymName: ProgressService.gymLabel(session.gymId, gymNames: gymNames))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("progress-session-\(session.id)")
                    }
                }
            }
        }
    }
}

struct ProgressHistoryRow: View {
    let session: ProgressSession
    let gymName: String

    private var meta: String {
        var parts = [ProgressFormat.day(session.loggedAt), gymName]
        if let duration = ProgressFormat.duration(session.durationSeconds) { parts.append(duration) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let lines = ProgressService.topLines(session)
        let hidden = session.slots.filter { !$0.summary.isEmpty }.count - lines.count
        ProgressCard {
            HStack(alignment: .firstTextBaseline) {
                Text(session.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.mutedText)
            }
            Text(meta)
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)

            if lines.isEmpty {
                Text("No sets logged")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(lines) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(line.movementName)
                                .font(.subheadline)
                                .foregroundStyle(GarageTheme.steelBright)
                            Text(line.summary)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(GarageTheme.primaryText)
                                .lineLimit(1)
                            if line.isFromNotes { FromNotesBadge() }
                        }
                    }
                    if hidden > 0 {
                        Text("+\(hidden) more")
                            .font(.caption)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
