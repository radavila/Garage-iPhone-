import SwiftUI

/// Key-success screen shown only after Completed, and only when a new record was set.
struct NewBestView: View {
    let snapshot: CelebrationSnapshot
    var durationSeconds: Int?
    var timeDomain: String?
    var onCompleted: () -> Void

    @AccessibilityFocusState private var headlineFocused: Bool

    var body: some View {
        ZStack {
            GarageBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GarageWordmark()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)

                    Text("NEW BEST")
                        .font(GarageTheme.display(30, weight: .heavy))
                        .foregroundStyle(GarageTheme.primaryText)
                        .frame(maxWidth: .infinity)
                        .accessibilityFocused($headlineFocused)
                        .accessibilityAddTraits(.isHeader)

                    if let durationLine = SessionDurationFormat.line(seconds: durationSeconds, timeDomain: timeDomain) {
                        HStack(spacing: 6) {
                            Text(durationLine)
                                .font(.subheadline)
                                .foregroundStyle(GarageTheme.secondaryText)
                            if timeDomain?.isEmpty == false {
                                GlossaryInfoButton(termKey: "time_domain")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(snapshot.records) { record in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(GarageTheme.primaryText)
                                Text("\(record.newValue) · was \(record.previousBest)")
                                    .font(.subheadline)
                                    .foregroundStyle(GarageTheme.steelBright)
                            }
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(record.title), new best \(record.newValue), previous best \(record.previousBest)")

                            if record.id != snapshot.records.last?.id {
                                Divider().overlay(GarageTheme.divider)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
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
        }
    }
}
