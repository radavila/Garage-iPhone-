import SwiftUI

/// Wrist-friendly session score entry. Per-slot loads stay on iPhone Log.
struct WatchLogScoreView: View {
    @EnvironmentObject private var store: WatchSessionStore
    @Binding var path: NavigationPath
    @State private var scoreValue = 87.0

    private var score: Int { Int(scoreValue.rounded()) }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("Session score")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WatchTheme.secondaryText)

                Text("\(score)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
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
                    .accessibilityLabel("Session score \(score)")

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
                .accessibilityLabel("Save session score")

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
