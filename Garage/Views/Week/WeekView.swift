import SwiftUI
import SwiftData

struct WeekView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workout.scheduledDate) private var workouts: [Workout]
    @Query private var settings: [UserSettings]
    @State private var selectedWorkout: Workout?

    private let dayLetters = ["M", "T", "W", "T", "F", "S", "S"]
    private let dayLabels = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]

    private var calendar: Calendar { .current }

    private var todayIndex: Int {
        let weekday = calendar.component(.weekday, from: .now) // 1 = Sunday
        return (weekday + 5) % 7
    }

    private var weekStart: Date {
        let today = calendar.startOfDay(for: .now)
        let weekday = calendar.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -daysFromMonday, to: today) ?? today
    }

    private var weekWorkouts: [Date: Workout] {
        let start = weekStart
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return [:] }
        let inWeek = workouts.filter { $0.scheduledDate >= start && $0.scheduledDate < end }
        return Dictionary(uniqueKeysWithValues: inWeek.map {
            (calendar.startOfDay(for: $0.scheduledDate), $0)
        })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GarageWordmark()
                    .frame(maxWidth: .infinity)

                dayStrip

                GarageSectionHeader(title: "Week", subtitle: "This week")

                GenerateWeekSection(compact: true)

                weekList
            }
            .garageScrollContent()
        }
        .garageScreen()
        .task {
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
        }
        .onChange(of: settings.first?.methodologyKey) { _, _ in
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
        }
        .sheet(item: $selectedWorkout) { workout in
            WeekMethodologySheet(workout: workout)
        }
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

    private var weekList: some View {
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                let workout = weekWorkouts[calendar.startOfDay(for: day)]
                weekRow(
                    label: dayLabels[offset],
                    workout: workout,
                    isToday: offset == todayIndex
                )
                if offset < 6 {
                    Divider().overlay(GarageTheme.divider)
                }
            }
        }
    }

    private func weekRow(label: String, workout: Workout?, isToday: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if isToday {
                RoundedRectangle(cornerRadius: 1)
                    .fill(GarageTheme.steelAccent)
                    .frame(width: 3, height: 28)
            } else {
                Color.clear.frame(width: 3, height: 28)
            }

            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isToday ? GarageTheme.steelBright : GarageTheme.steel)
                .frame(width: 36, alignment: .leading)

            if let workout {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(workout.title.uppercased())
                        .font(GarageTheme.display(20, weight: .bold))
                        .foregroundStyle(GarageTheme.primaryText)

                    if workout.isRestDay {
                        EmptyView()
                    } else if !workout.patternSummary.isEmpty {
                        Text("·")
                            .foregroundStyle(GarageTheme.mutedText)
                        Text(workout.patternSummary)
                            .font(.subheadline.italic())
                            .foregroundStyle(GarageTheme.secondaryText)
                    }

                    if workout.isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(GarageTheme.success)
                    }
                }
            } else {
                Text("—")
                    .font(.body)
                    .foregroundStyle(GarageTheme.mutedText)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .onTapGesture {
            if let workout, workout.canEditScale {
                selectedWorkout = workout
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel(day: label, workout: workout, isToday: isToday))
        .accessibilityHint(workout?.canEditScale == true ? "Sets this workout’s methodology." : "")
    }

    private func accessibilityLabel(day: String, workout: Workout?, isToday: Bool) -> String {
        var parts = [day]
        if isToday { parts.append("today") }
        if let workout {
            parts.append(workout.title)
            if !workout.patternSummary.isEmpty { parts.append(workout.patternSummary) }
            if workout.isCompleted { parts.append("completed") }
        } else {
            parts.append("no session")
        }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    WeekView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
