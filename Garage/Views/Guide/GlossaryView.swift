import SwiftUI

/// More → Terms: the shared glossary.
struct GlossaryView: View {
    var catalog: MovementGuideCatalog = .shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(catalog.glossary) { term in
                        GlossaryTermRow(term: term)
                            .padding(.vertical, 14)
                        Divider().overlay(GarageTheme.divider)
                    }
                }
                .padding(20)
            }
            .garageScreen()
            .navigationTitle("Terms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct GlossaryTermRow: View {
    let term: GlossaryTerm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(term.term)
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text(term.definition)
                .font(.subheadline)
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Small ⓘ button that explains one glossary term in place.
struct GlossaryInfoButton: View {
    let termKey: String
    var catalog: MovementGuideCatalog = .shared
    @State private var isPresented = false

    var body: some View {
        if let term = catalog.term(termKey) {
            Button {
                isPresented = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(GarageTheme.steelBright)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("What is \(term.term)?")
            .sheet(isPresented: $isPresented) {
                GlossaryTermSheet(term: term)
            }
        }
    }
}

struct GlossaryTermSheet: View {
    let term: GlossaryTerm

    var body: some View {
        GlossaryTermRow(term: term)
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
            .garageScreen()
            .presentationDetents([.height(200)])
            .presentationDragIndicator(.visible)
    }
}
