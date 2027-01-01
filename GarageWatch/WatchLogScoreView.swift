import SwiftUI

/// Wrist-friendly session score entry. Per-slot loads stay on iPhone Log.
/// The score is optional: it starts blank, and 0 saves as unscored.
struct WatchLogScoreView: View {
    @EnvironmentObject private var store: WatchSessionStore
    @Binding var path: NavigationPath
    @State private var scoreValue = 0.0

    private var score: Int { Int(scoreValue.rounded()) }

    private var scoreText: String { score > 0 ? "\(score)" : "—" }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("Session score (optional)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WatchTheme.secondaryText)
                    .multilineTextAlignment(.center)

                Text(scoreText)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(WatchTheme.primaryText)
                    .focusable(true)
                    .digitalCrownRotation(
                        $scoreValue,
                        from: 0,
                        through: 100,
                        by: 1,
                        sensitivity: .medium,
                        isContinuous: false,
                        isHapticFeedbackEnabled: true
                    )
                    .accessibilityLabel(score > 0 ? "Session score \(score)" : "No session score")

                HStack {
                    Button {
                        scoreValue = max(0, scoreValue - 1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .accessibilityLabel("Decrease score")

                    Button {
                        scoreValue = min(100, scoreValue + 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Increase score")
                }

                Button {
                    store.completeSimple(score: score)
                    path = NavigationPath()
                } label: {
                    Text("Save")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
                .accessibilityLabel("Save session")

                Button("Cancel") {
                    path = NavigationPath()
                }
                .font(.caption2)
                .foregroundStyle(WatchTheme.secondaryText)
            }
            .padding(.horizontal, 4)
        }
        .background(WatchTheme.background)
        .navigationTitle("Log")
        .navigationBarTitleDisplayMode(.inline)
    }
}
