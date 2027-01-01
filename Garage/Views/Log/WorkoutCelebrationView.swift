import SwiftUI
import UIKit

/// Full-screen finish after a session is saved. Exit is Completed only.
struct WorkoutCelebrationView: View {
    let snapshot: CelebrationSnapshot
    var onCompleted: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headlineFocused: Bool
    @State private var appeared = false

    var body: some View {
        ZStack {
            GarageBackground()

            ScrollView {
                VStack(spacing: 18) {
                    GarageWordmark()
                        .padding(.top, 12)

                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 72, weight: .semibold))
                        .foregroundStyle(GarageTheme.success)
                        .scaleEffect(appeared || reduceMotion ? 1 : 0.45)
                        .opacity(appeared || reduceMotion ? 1 : 0)
                        .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("SESSION COMPLETE")
                            .font(GarageTheme.display(30, weight: .heavy))
                            .foregroundStyle(GarageTheme.primaryText)
                            .accessibilityFocused($headlineFocused)
                            .accessibilityAddTraits(.isHeader)

                        Text("You logged today’s session.")
                            .font(.subheadline)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                    .opacity(appeared || reduceMotion ? 1 : 0)

                    VStack(spacing: 6) {
                        Text("\(snapshot.title) · \(snapshot.weekday)")
                            .font(.headline)
                            .foregroundStyle(GarageTheme.primaryText)
                            .multilineTextAlignment(.center)

                        if snapshot.score > 0 {
                            Text("\(snapshot.score)")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .foregroundStyle(GarageTheme.primaryText)
                                .opacity(appeared || reduceMotion ? 1 : 0)
                            HStack(spacing: 6) {
                                Text("Session score")
                                    .font(.subheadline)
                                    .foregroundStyle(GarageTheme.secondaryText)
                                GlossaryInfoButton(termKey: "score")
                            }
                        }

                        if let gymName = snapshot.gymName {
                            Text(gymName)
                                .font(.subheadline)
                                .foregroundStyle(GarageTheme.secondaryText)
                        }

                        Text(snapshot.completedAt, style: .time)
                            .font(.caption)
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(summaryAccessibilityLabel)

                    if !snapshot.slots.isEmpty {
                        slotRecap
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            GaragePrimaryButton(title: "Completed", action: onCompleted)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(GarageTheme.charcoal.opacity(0.94))
                .accessibilityLabel("Completed")
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .onAppear {
            headlineFocused = true
            playHapticIfAllowed()
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    appeared = true
                }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                    appeared = true
                }
            }
        }
    }

    private var slotRecap: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(snapshot.slots) { slot in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(slot.position). \(slot.movementName)")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(GarageTheme.primaryText)
                        Spacer()
                        Text(slot.pattern.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GarageTheme.mutedText)
                    }
                    if !slot.loadText.isEmpty || !slot.notes.isEmpty {
                        Text(detailLine(for: slot))
                            .font(.subheadline)
                            .foregroundStyle(GarageTheme.secondaryText)
                    }
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(slotAccessibilityLabel(slot))

                if slot.id != snapshot.slots.last?.id {
                    Divider().overlay(GarageTheme.divider)
                }
            }
        }
    }

    private var summaryAccessibilityLabel: String {
        var parts = [
            "Session complete",
            "You logged today’s session.",
            snapshot.title,
            snapshot.weekday,
        ]
        if snapshot.score > 0 {
            parts.append("Session score \(snapshot.score)")
        }
        if let gymName = snapshot.gymName {
            parts.append(gymName)
        }
        parts.append(snapshot.completedAt.formatted(date: .omitted, time: .shortened))
        return parts.joined(separator: ", ")
    }

    private func detailLine(for slot: CelebrationSlot) -> String {
        [slot.loadText, slot.notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func slotAccessibilityLabel(_ slot: CelebrationSlot) -> String {
        var parts = ["\(slot.position). \(slot.movementName)", slot.pattern]
        let detail = detailLine(for: slot)
        if !detail.isEmpty { parts.append(detail) }
        return parts.joined(separator: ", ")
    }

    private func playHapticIfAllowed() {
        guard !reduceMotion else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
