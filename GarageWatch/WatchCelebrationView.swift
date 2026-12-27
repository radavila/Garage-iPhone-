import SwiftUI
import WatchKit

/// Compact Watch finish after a session is saved. Exit is Completed only.
struct WatchCelebrationView: View {
    let workout: WatchWorkoutPayload
    var gymName: String?
    var onCompleted: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var headlineFocused: Bool
    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("SWEAT BUDDY")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(WatchTheme.steelBright)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(WatchTheme.steelBright)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                    .opacity(appeared || reduceMotion ? 1 : 0)
                    .accessibilityHidden(true)

                Text("Session complete")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .accessibilityFocused($headlineFocused)
                    .accessibilityAddTraits(.isHeader)

                Text("You logged today’s session.")
                    .font(.caption2)
                    .foregroundStyle(WatchTheme.secondaryText)
                    .multilineTextAlignment(.center)

                Text(workout.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let score = workout.loggedScore, score > 0 {
                    Text("Score \(score)")
                        .font(.caption)
                        .foregroundStyle(WatchTheme.steelBright)
                }

                if let gymName, !gymName.isEmpty {
                    Text(gymName)
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.secondaryText)
                }

                Button(action: onCompleted) {
                    Text("Completed")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
                .accessibilityLabel("Completed")
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
            .opacity(appeared || reduceMotion ? 1 : 0)
        }
        .background(WatchTheme.background)
        .onAppear {
            headlineFocused = true
            playHapticIfAllowed()
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.easeOut(duration: 0.22)) {
                    appeared = true
                }
            }
        }
    }

    private func playHapticIfAllowed() {
        guard !reduceMotion else { return }
        WKInterfaceDevice.current().play(.click)
    }
}
