import SwiftUI

struct WatchTodayView: View {
    @EnvironmentObject private var store: WatchSessionStore
    @Binding var path: NavigationPath

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header

                if let workout = store.payload.workout {
                    sessionBlock(workout)
                } else {
                    emptyState
                }

                if let status = store.statusMessage {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.accentBright)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .background(WatchTheme.background)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("SWEAT BUDDY")
                .font(WatchTheme.display(14, weight: .heavy))
                .tracking(0.8)
                .foregroundStyle(WatchTheme.accentBright)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            if let gym = store.payload.activeGymName {
                Label(gym, systemImage: "mappin.and.ellipse")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(WatchTheme.secondaryText)
                    .labelStyle(.titleAndIcon)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sweat Buddy\(store.payload.activeGymName.map { ", \($0)" } ?? "")")
    }

    @ViewBuilder
    private func sessionBlock(_ workout: WatchWorkoutPayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(workout.title.uppercased())
                .font(WatchTheme.display(18, weight: .bold))
                .foregroundStyle(WatchTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text(workout.summaryLine)
                .font(.caption2)
                .foregroundStyle(WatchTheme.secondaryText)
        }

        if workout.isRestDay {
            Label("Rest day", systemImage: "moon.zzz")
                .font(.caption.weight(.semibold))
                .foregroundStyle(WatchTheme.primaryText)
        } else {
            if let warmup = workout.warmup, !workout.isCompleted, warmup.isOpen || warmup.status == "completed" {
                warmUpCard(warmup)
            }

            if let conditioning = workout.conditioning, !workout.isCompleted {
                conditioningCard(conditioning)
            }

            if let guided = workout.guided, !workout.isCompleted {
                guidedCard(guided)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(workout.slots) { slot in
                    slotRow(slot)
                }
            }

            actions(for: workout)
        }
    }

    private func warmUpCard(_ warmup: WatchWarmUpPayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WARM-UP · ~\(warmup.estimatedMinutes) MIN")
                .font(WatchTheme.display(13, weight: .heavy))
                .foregroundStyle(WatchTheme.primaryText)
            ForEach(warmup.items) { item in
                Button {
                    store.toggleWarmUp(itemId: item.id)
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.done ? WatchTheme.success : WatchTheme.secondaryText)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WatchTheme.primaryText)
                            Text(item.prescription)
                                .font(.caption2)
                                .foregroundStyle(WatchTheme.secondaryText)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if warmup.isOpen {
                Button("Skip") { store.skipWarmUp() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WatchTheme.accentBright)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(WatchTheme.accent)
        )
    }

    private func conditioningCard(_ timer: WatchConditioningPayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(timer.modeLabel.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(WatchTheme.secondaryText)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if timer.countsDown, let endsAt = timer.clockEndsAt, endsAt > context.date {
                    Text(timerInterval: context.date...endsAt, countsDown: true)
                        .font(WatchTheme.display(28, weight: .bold).monospacedDigit())
                        .foregroundStyle(WatchTheme.accentBright)
                } else if !timer.countsDown, let started = timer.clockStartedAt {
                    Text(timerInterval: started...started.addingTimeInterval(24 * 60 * 60), countsDown: false)
                        .font(WatchTheme.display(28, weight: .bold).monospacedDigit())
                        .foregroundStyle(WatchTheme.accentBright)
                } else if let score = timer.scoreLine {
                    Text(score)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WatchTheme.primaryText)
                }
            }
            Text("\(timer.completedRounds) rounds")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(WatchTheme.secondaryText)
            if timer.canRoundDone {
                Button {
                    store.roundDone()
                } label: {
                    Text("Round done")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(WatchTheme.cardFill)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(WatchTheme.cardBorder, lineWidth: 1))
        )
    }

    /// Guided mirror: current slot, set n of m, rest countdown, and **Set done**.
    private func guidedCard(_ guided: WatchGuidedPayload) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(guided.currentSlotPosition). \(guided.movementName)")
                .font(.caption.weight(.bold))
                .foregroundStyle(WatchTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(setLine(guided))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(WatchTheme.secondaryText)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                if guided.phase == "finished" {
                    Label("All sets done", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WatchTheme.success)
                } else if guided.isResting, let endsAt = guided.restEndsAt, endsAt > context.date {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("Rest")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WatchTheme.primaryText)
                        Text(timerInterval: context.date...endsAt, countsDown: true)
                            .font(WatchTheme.display(22, weight: .bold).monospacedDigit())
                            .foregroundStyle(WatchTheme.accentBright)
                    }
                    .accessibilityElement(children: .combine)
                } else if guided.isResting {
                    Text("Rest done")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WatchTheme.primaryText)
                }
            }

            if guided.setId != nil {
                Button {
                    store.completeSet()
                } label: {
                    Text("Set done")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
                .accessibilityLabel("Set done, set \(guided.setIndex + 1) of \(guided.setCount)")
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(WatchTheme.cardFill)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(WatchTheme.cardBorder, lineWidth: 1))
        )
    }

    private func setLine(_ guided: WatchGuidedPayload) -> String {
        let set = "Set \(guided.setIndex + 1) of \(guided.setCount)"
        guard let detail = guided.setDetail else { return set }
        return "\(set) · \(detail)"
    }

    private func slotRow(_ slot: WatchSlotPayload) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(slot.position). \(slot.movementName)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WatchTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text(slot.prescription)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(WatchTheme.primaryText)
            }
            if let adapted = slot.adaptedLabel {
                Text(adapted)
                    .font(.caption2)
                    .foregroundStyle(WatchTheme.steel)
            } else {
                Text(slot.pattern)
                    .font(.caption2)
                    .foregroundStyle(WatchTheme.mutedText)
            }
            if let cue = slot.cue {
                Text(cue)
                    .font(.caption2)
                    .italic()
                    .foregroundStyle(WatchTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let lastTime = slot.lastTime {
                Text(lastTime)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(WatchTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func actions(for workout: WatchWorkoutPayload) -> some View {
        if workout.isCompleted {
            VStack(alignment: .leading, spacing: 4) {
                Label("Completed", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WatchTheme.success)
                if let score = workout.loggedScore, score > 0 {
                    Text("Score \(score)")
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.secondaryText)
                }
                if let durationLine = watchDurationLine(workout) {
                    Text(durationLine)
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.secondaryText)
                }
            }
            .padding(.top, 4)
        } else {
            if !store.isSessionStarted {
                Button {
                    store.startSession()
                } label: {
                    Text("Start")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
                .accessibilityLabel("Start session")
            } else {
                Label("In progress", systemImage: "figure.strengthtraining.traditional")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WatchTheme.primaryText)
            }

            Button {
                path.append(WatchRoute.logScore)
            } label: {
                Text("Complete")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(WatchTheme.steelBright)
            .accessibilityLabel("Complete session")

            Button {
                store.openFullLogOnPhone()
            } label: {
                Text("Full log on iPhone")
                    .frame(maxWidth: .infinity)
            }
            .font(.caption2)
            .buttonStyle(.plain)
            .foregroundStyle(WatchTheme.secondaryText)
            .accessibilityLabel("Open full log on iPhone")
            .accessibilityHint("Hands off to the phone Log screen for per-slot details.")
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No session yet")
                .font(.headline)
                .foregroundStyle(WatchTheme.primaryText)
            Text("Open Sweat Buddy on iPhone to sync today’s plan.")
                .font(.caption2)
                .foregroundStyle(WatchTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    private func watchDurationLine(_ workout: WatchWorkoutPayload) -> String? {
        guard let seconds = workout.durationSeconds else { return nil }
        let minutes = seconds / 60
        let remainder = seconds % 60
        let duration: String
        if minutes >= 1 {
            duration = remainder == 0 ? "\(minutes) min" : "\(minutes) min \(remainder) s"
        } else {
            duration = "\(seconds) s"
        }
        if let timeDomain = workout.timeDomain, !timeDomain.isEmpty {
            return "\(duration) · \(timeDomain)"
        }
        return duration
    }
}
