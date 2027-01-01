import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Portable coach plan import — paste JSON or pick a file, preview, then confirm.
/// Never wipes local data by default; conflicts skip or replace per policy.
struct CoachImportView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var pasteText = ""
    @State private var policy: CoachImportService.ConflictPolicy = .skipExisting
    @State private var preview: CoachImportService.Preview?
    @State private var applyResult: CoachImportService.ApplyResult?
    @State private var errorMessage: String?
    @State private var isImporterPresented = false
    @State private var isBusy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Coach import")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Paste a Sweat Buddy coach JSON plan or import a `.json` file. Local data is kept by default — preview conflicts, then confirm. Health data is never imported.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            TextEditor(text: $pasteText)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(GarageTheme.primaryText)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(GarageTheme.charcoal.opacity(0.75))
                )
                .accessibilityLabel("Coach import JSON")

            HStack(spacing: 10) {
                Button {
                    isImporterPresented = true
                } label: {
                    labelChip(title: "Choose file", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.plain)

                Button {
                    pasteText = CoachImportView.sampleSnippet
                    errorMessage = nil
                    applyResult = nil
                    preview = nil
                } label: {
                    labelChip(title: "Load sample", systemImage: "text.insert")
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("If something already exists")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GarageTheme.steelBright)
                ForEach(CoachImportService.ConflictPolicy.allCases) { option in
                    Button {
                        policy = option
                        preview = nil
                        applyResult = nil
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: policy == option ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(
                                    policy == option ? GarageTheme.success : GarageTheme.mutedText
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.label)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(GarageTheme.primaryText)
                                Text(option.detail)
                                    .font(.caption)
                                    .foregroundStyle(GarageTheme.secondaryText)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                    .accessibilityAddTraits(policy == option ? .isSelected : [])
                }
            }

            Button {
                runPreview()
            } label: {
                Text(isBusy ? "Working…" : "Preview import")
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
            .accessibilityLabel("Preview import")

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let preview {
                previewBlock(preview)
            }

            if let applyResult {
                resultBlock(applyResult)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(GarageTheme.divider, lineWidth: 1)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(GarageTheme.charcoalMid.opacity(0.55))
                )
        )
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.json, .text, .plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                loadFile(url)
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func previewBlock(_ preview: CoachImportService.Preview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(preview.document.sourceLabel?.nilIfEmpty ?? "Import preview")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)

            Text(summaryLine(for: preview))
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)

            ForEach(preview.items.prefix(12)) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: icon(for: item.outcome))
                        .foregroundStyle(GarageTheme.steelBright)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                        Text(item.detail)
                            .font(.caption2)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }
            }
            if preview.items.count > 12 {
                Text("+\(preview.items.count - 12) more rows in this plan…")
                    .font(.caption2)
                    .foregroundStyle(GarageTheme.mutedText)
            }

            Button {
                confirmImport(preview.document)
            } label: {
                Text(confirmTitle(for: preview))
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
            .disabled(isBusy || (preview.insertWorkoutCount + preview.replaceWorkoutCount + preview.insertGymCount + preview.replaceGymCount) == 0)
            .accessibilityLabel("Confirm import")
        }
        .padding(.top, 4)
    }

    private func resultBlock(_ result: CoachImportService.ApplyResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Import finished")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.steelBright)
            Text("Workouts +\(result.insertedWorkouts) / replaced \(result.replacedWorkouts) / skipped \(result.skippedWorkouts). Gyms +\(result.insertedGyms) / replaced \(result.replacedGyms) / skipped \(result.skippedGyms).")
                .font(.caption)
                .foregroundStyle(GarageTheme.secondaryText)
            if !result.warnings.isEmpty {
                Text(result.warnings.prefix(3).joined(separator: " "))
                    .font(.caption2)
                    .foregroundStyle(GarageTheme.mutedText)
            }
        }
    }

    private func labelChip(title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(GarageTheme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(GarageTheme.controlBorder, lineWidth: 1)
            )
    }

    private func runPreview() {
        isBusy = true
        defer { isBusy = false }
        applyResult = nil
        do {
            let document = try CoachImportService.parse(jsonString: pasteText)
            preview = try CoachImportService.preview(
                document: document,
                policy: policy,
                context: modelContext
            )
            errorMessage = nil
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
        }
    }

    private func confirmImport(_ document: CoachImportDocument) {
        isBusy = true
        defer { isBusy = false }
        do {
            applyResult = try CoachImportService.apply(
                document: document,
                policy: policy,
                context: modelContext
            )
            preview = try CoachImportService.preview(
                document: document,
                policy: policy,
                context: modelContext
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) else {
                throw CoachImportService.ParseError.invalidEncoding
            }
            pasteText = text
            errorMessage = nil
            applyResult = nil
            preview = nil
            runPreview()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func summaryLine(for preview: CoachImportService.Preview) -> String {
        "Workouts: +\(preview.insertWorkoutCount), replace \(preview.replaceWorkoutCount), skip \(preview.skipWorkoutCount). Gyms: +\(preview.insertGymCount), replace \(preview.replaceGymCount), skip \(preview.skipGymCount)."
    }

    private func confirmTitle(for preview: CoachImportService.Preview) -> String {
        let actions = preview.insertWorkoutCount + preview.replaceWorkoutCount
            + preview.insertGymCount + preview.replaceGymCount
        if actions == 0 {
            return "Nothing to import"
        }
        return "Confirm import (\(actions))"
    }

    private func icon(for outcome: CoachImportService.PreviewItem.Outcome) -> String {
        switch outcome {
        case .willInsert: return "plus.circle"
        case .willReplace: return "arrow.triangle.2.circlepath"
        case .willSkip: return "minus.circle"
        case .warning: return "exclamationmark.triangle"
        }
    }

    /// Tiny inline sample — full example lives in `docs/examples/coach-import-sample.json`.
    static let sampleSnippet = """
    {
      "format": "garage.coach.import",
      "version": 1,
      "sourceLabel": "Sample coach week",
      "workouts": [
        {
          "title": "Lower Power",
          "scheduledDate": "2026-12-02",
          "estimatedMinutes": 45,
          "methodologyKey": "power",
          "slots": [
            { "position": 1, "movementKey": "back_squat", "prescription": "5×3 @ RPE 8" },
            { "position": 2, "movementKey": "romanian_deadlift", "prescription": "3×8" },
            { "position": 3, "movementKey": "row", "prescription": "1000 m" }
          ]
        }
      ],
      "gyms": [
        {
          "name": "Coach Travel Box",
          "templateKey": "hotel_gym",
          "isDefault": false
        }
      ]
    }
    """
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

#Preview {
    ScrollView {
        CoachImportView()
            .padding()
    }
    .garageScreen()
    .modelContainer(try! GarageModelContainer.make(inMemory: true))
}
