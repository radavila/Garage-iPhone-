import SwiftUI

/// One adapted slot on Today: position, rendered movement, Adapted mark or pattern, prescription, and a trailing actions menu.
struct TodaySlotRow: View {
    let slot: AdaptedSlot
    let guideContext: MovementGuideContext
    /// Why the slot was adapted; nil when the planned movement is kept.
    var adaptationNote: String?
    /// Session-only swap for this slot. Nil hides the action (rest day, completed session, no gym).
    var onEquipmentTaken: (() -> Void)? = nil

    @State private var presentedSheet: SlotRowSheet?
    @State private var showAdaptedReason = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Text("\(slot.position).")
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GarageTheme.steel)
                    .frame(width: 28, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(slot.renderedMovementName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GarageTheme.primaryText)

                    if let adaptedLabel = slot.adaptedLabel {
                        Button {
                            showAdaptedReason = true
                        } label: {
                            HStack(spacing: 4) {
                                Text(adaptedLabel)
                                Image(systemName: "info.circle")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GarageTheme.steelBright)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Explains why this slot was adapted.")
                    } else {
                        Text(slot.pattern)
                            .font(.caption)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                }

                Spacer(minLength: 8)

                Text(slot.prescription)
                    .font(.body.weight(.medium).monospacedDigit())
                    .foregroundStyle(GarageTheme.primaryText)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 140, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityText)

            actionsMenu
        }
        .padding(.vertical, 14)
        .alert(slot.reason == .takenThisSession ? "Swapped" : "Adapted", isPresented: $showAdaptedReason) {
            Button("Open guide") { presentedSheet = .guide }
            Button("OK", role: .cancel) {}
        } message: {
            Text(adaptationNote ?? slot.adaptedLabel ?? "")
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .guide:
                MovementGuideSheet(
                    movementKey: slot.renderedMovementKey,
                    context: guideContext,
                    adaptationNote: adaptationNote
                )
            case .term(let key):
                if let term = MovementGuideCatalog.shared.term(key) {
                    GlossaryTermSheet(term: term)
                }
            }
        }
    }

    private var actionsMenu: some View {
        Menu {
            Button {
                presentedSheet = .guide
            } label: {
                Label("Guide", systemImage: "book")
            }
            if slot.prescription.range(of: "RPE", options: .caseInsensitive) != nil {
                Button {
                    presentedSheet = .term("rpe")
                } label: {
                    Label("What is RPE?", systemImage: "info.circle")
                }
            }
            if let onEquipmentTaken {
                Button {
                    onEquipmentTaken()
                } label: {
                    Label("Equipment taken", systemImage: "hand.raised")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                .foregroundStyle(GarageTheme.steelBright)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Actions for \(slot.renderedMovementName)")
    }

    private var accessibilityText: String {
        var parts = [
            "\(slot.position). \(slot.renderedMovementName)",
            slot.prescription,
        ]
        if let adaptedLabel = slot.adaptedLabel {
            parts.append(adaptedLabel)
        } else {
            parts.append(slot.pattern)
        }
        return parts.joined(separator: ", ")
    }
}

private enum SlotRowSheet: Identifiable {
    case guide
    case term(String)

    var id: String {
        switch self {
        case .guide: return "guide"
        case .term(let key): return "term-\(key)"
        }
    }
}
