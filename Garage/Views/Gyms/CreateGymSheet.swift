import SwiftUI
import SwiftData

struct CreateGymSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var onCreated: ((Gym) -> Void)?

    @State private var selectedTemplate: GymTemplateKey = .fullGarageGym
    @State private var name: String = GymTemplateKey.fullGarageGym.label

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Text("Choose a template")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.secondaryText)

                VStack(spacing: 0) {
                    ForEach(GymTemplateKey.allCases) { template in
                        Button {
                            selectedTemplate = template
                            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || GymTemplateKey.allCases.map(\.label).contains(name) {
                                name = template.label
                            }
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(selectedTemplate == template ? GarageTheme.steelBright : Color.clear)
                                    .frame(width: 3, height: 22)

                                Text(template.label)
                                    .font(.body.weight(selectedTemplate == template ? .semibold : .regular))
                                    .foregroundStyle(
                                        selectedTemplate == template ? .white : GarageTheme.secondaryText
                                    )
                                Spacer()
                            }
                            .padding(.vertical, 12)
                            .overlay(alignment: .bottom) {
                                if selectedTemplate == template {
                                    Rectangle()
                                        .fill(GarageTheme.steelAccent.opacity(0.7))
                                        .frame(height: 1)
                                        .padding(.leading, 15)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Name")
                        .font(.caption)
                        .foregroundStyle(GarageTheme.mutedText)
                    TextField("Gym name", text: $name)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(GarageTheme.charcoalMid)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(GarageTheme.divider, lineWidth: 1)
                                )
                        )
                        .foregroundStyle(GarageTheme.primaryText)
                }

                GaragePrimaryButton(title: "Create gym") {
                    create()
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .garageScreen()
            .navigationTitle("New gym")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(GarageTheme.steelBright)
                }
            }
            .toolbarBackground(GarageTheme.charcoal.opacity(0.95), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? selectedTemplate.label : trimmed
        do {
            let gym = try GymFactory.insertNewGym(
                name: finalName,
                template: selectedTemplate,
                context: modelContext
            )
            onCreated?(gym)
            dismiss()
        } catch {
            dismiss()
        }
    }
}
