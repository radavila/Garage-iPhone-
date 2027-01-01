import SwiftUI
import SwiftData

struct WeekMethodologySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [UserSettings]
    let workout: Workout

    @State private var pending: TrainingMethodology?
    @State private var confirm = false
    @State private var useDefault = false

    private var settingsLabel: String {
        settings.first?.methodology.label ?? TrainingMethodology.default.label
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(workout.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("This workout can use one methodology. Settings stays \(settingsLabel).")
                        .font(.footnote)
                        .foregroundStyle(GarageTheme.secondaryText)

                    Button {
                        useDefault = true
                        pending = nil
                        confirm = true
                    } label: {
                        optionRow(
                            title: "Use Settings default",
                            selected: workout.methodologySourceValue == .settings
                        )
                    }
                    .buttonStyle(.plain)

                    ForEach(TrainingMethodology.allCases) { option in
                        Button {
                            useDefault = false
                            pending = option
                            confirm = true
                        } label: {
                            optionRow(
                                title: option.label,
                                selected: workout.methodologySourceValue == .override && workout.methodology == option
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .garageScrollContent()
            }
            .garageScreen()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
            .confirmationDialog(
                "Replace this day’s slots?",
                isPresented: $confirm,
                titleVisibility: .visible
            ) {
                Button("Replace session") {
                    try? WorkoutRebuildService.setMethodologyOverride(
                        workout: workout,
                        methodology: useDefault ? nil : pending,
                        context: modelContext
                    )
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This rebuilds the incomplete session from the chosen methodology, fitness level, and active gym.")
            }
        }
    }

    private func optionRow(title: String, selected: Bool) -> some View {
        HStack {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(GarageTheme.primaryText)
            Spacer()
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(GarageTheme.steelBright)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? GarageTheme.steelAccent.opacity(0.22) : GarageTheme.charcoalMid.opacity(0.55))
        )
    }
}
