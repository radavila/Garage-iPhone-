import SwiftUI
import SwiftData

/// Shared “Generate week” control for Week and More — preview + confirm before writes.
struct GenerateWeekSection: View {
    @Environment(\.modelContext) private var modelContext
    var compact: Bool = false

    @State private var preview: WeekPlanGenerator.Preview?
    @State private var result: WeekPlanGenerator.ApplyResult?
    @State private var errorMessage: String?
    @State private var showConfirm = false
    @State private var isBusy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !compact {
                Text("Generate week")
                    .font(.headline)
                    .foregroundStyle(GarageTheme.primaryText)
                Text("Build this week’s prescribed sessions from Settings methodology, fitness level, active gym equipment, and recent logged results. Per-day methodology overrides stay. Completed days stay put. Adaptation still happens on Today.")
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)
            }

            Button {
                preparePreview()
            } label: {
                Text(compact ? "Generate week" : (isBusy ? "Working…" : "Preview generation"))
                    .font(GarageTheme.body(16, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: GarageTheme.buttonRadius, style: .continuous)
                            .fill(GarageTheme.accent)
                    )
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityLabel("Generate week")

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }

            if let preview, !compact {
                previewBlock(preview)
            }

            if let result {
                Text("Updated \(result.refreshed + result.inserted) day(s) for \(result.methodologyLabel)\(result.gymName.map { " · \($0)" } ?? ""). Kept \(result.keptCompleted) completed.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
        }
        .padding(compact ? 0 : 16)
        .background {
            if compact {
                Color.clear
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(GarageTheme.divider, lineWidth: 1)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(GarageTheme.charcoalMid.opacity(0.55))
                    )
            }
        }
        .confirmationDialog(
            "Generate this week?",
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button("Generate week") {
                runGenerate()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let preview {
                Text(confirmMessage(for: preview))
            }
        }
    }

    @ViewBuilder
    private func previewBlock(_ preview: WeekPlanGenerator.Preview) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(preview.methodology.label) · \(preview.fitnessLevel.label)\(preview.gymName.map { " · \($0)" } ?? "")")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)

            Text("Refresh \(preview.refreshCount) · insert \(preview.insertCount) · keep completed \(preview.keepCompletedCount)")
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(preview.days) { day in
                HStack(alignment: .top, spacing: 8) {
                    Text(day.dayLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GarageTheme.steelBright)
                        .frame(width: 28, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                        Text(day.detail)
                            .font(.caption2)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }
            }

            ForEach(preview.notes, id: \.self) { note in
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(GarageTheme.mutedText)
            }

            Button {
                showConfirm = true
            } label: {
                Text(confirmButtonTitle(for: preview))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(GarageTheme.charcoal.opacity(0.95))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(GarageTheme.divider, lineWidth: 1)
                            )
                    )
            }
            .buttonStyle(.plain)
            .disabled(preview.refreshCount + preview.insertCount == 0)
            .accessibilityLabel("Confirm generate week")
        }
    }

    private func preparePreview() {
        isBusy = true
        defer { isBusy = false }
        result = nil
        do {
            try? WeekPlanSeeder.ensureCurrentWeek(context: modelContext)
            preview = try WeekPlanGenerator.preview(context: modelContext)
            errorMessage = nil
            if compact {
                showConfirm = true
            }
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
        }
    }

    private func runGenerate() {
        isBusy = true
        defer { isBusy = false }
        do {
            result = try WeekPlanGenerator.generateCurrentWeek(context: modelContext)
            preview = try WeekPlanGenerator.preview(context: modelContext)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmMessage(for preview: WeekPlanGenerator.Preview) -> String {
        "Refreshes \(preview.refreshCount) incomplete day(s) and inserts \(preview.insertCount) empty day(s). Keeps \(preview.keepCompletedCount) completed session(s) and their results."
    }

    private func confirmButtonTitle(for preview: WeekPlanGenerator.Preview) -> String {
        let n = preview.refreshCount + preview.insertCount
        if n == 0 { return "Nothing to generate" }
        return "Confirm generate (\(n) days)"
    }
}

#Preview {
    ScrollView {
        GenerateWeekSection()
            .padding()
    }
    .garageScreen()
    .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
