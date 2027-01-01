import SwiftUI

/// Read-only view of one logged session: slots, sets, Adapted marks, and the scaling line.
struct SessionDetailView: View {
    let session: ProgressSession
    let gymNames: [String: String]
    let effortScale: EffortScale

    private var meta: [String] {
        var parts = [
            session.loggedAt.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()),
            ProgressService.gymLabel(session.gymId, gymNames: gymNames),
        ]
        if let duration = ProgressFormat.duration(session.durationSeconds) { parts.append(duration) }
        return parts
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(session.title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text(meta.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.secondaryText)
                    if session.score > 0 {
                        Text("Score \(session.score)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                    }
                    if let conditioning = session.conditioningLine {
                        Text(conditioning)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                    }
                    if let scaling = session.scalingLine {
                        Text(scaling)
                            .font(.footnote)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                    if let warmUp = session.warmUpLine {
                        Text(warmUp)
                            .font(.footnote)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }

                ForEach(session.slots.sorted { $0.position < $1.position }) { slot in
                    slotCard(slot)
                }

                if !session.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ProgressCard {
                        Text("NOTES")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GarageTheme.mutedText)
                        Text(session.notes)
                            .font(.subheadline)
                            .foregroundStyle(GarageTheme.primaryText)
                    }
                }

                Text("Past results are view-only.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }
            .garageScrollContent()
        }
        .garageScreen()
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(GarageTheme.charcoal, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .accessibilityIdentifier("progress-session-detail")
    }

    private func slotCard(_ slot: ProgressSlot) -> some View {
        let effective = slot.effective
        return ProgressCard {
            HStack(alignment: .firstTextBaseline) {
                Text("\(slot.position). \(slot.movementName)")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                Spacer()
                Text(slot.pattern.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(ProgressPalette.color(for: slot.pattern))
            }
            if slot.isAdapted {
                AdaptedBadge(wasName: slot.plannedMovementName)
            }

            if effective.isEstimated {
                if slot.summary.isEmpty {
                    Text("No sets logged")
                        .font(.subheadline)
                        .foregroundStyle(GarageTheme.mutedText)
                } else {
                    HStack(spacing: 8) {
                        Text(slot.summary)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(GarageTheme.primaryText)
                        FromNotesBadge()
                    }
                    Text("Logged as text before set-level logging. Records and charts read it as an estimate.")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.secondaryText)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(effective.sets.enumerated()), id: \.element.id) { index, set in
                        HStack(spacing: 10) {
                            Text("Set \(index + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(GarageTheme.mutedText)
                                .frame(width: 44, alignment: .leading)
                            Text(ProgressFormat.setLine(set, effortScale: effortScale))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(GarageTheme.primaryText)
                        }
                    }
                }
            }

            if !slot.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(slot.notes)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
        }
    }
}
