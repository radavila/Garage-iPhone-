import SwiftUI

/// Short confirmation after a session is saved from Log.
struct WorkoutLoggedCelebrationView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72, weight: .semibold))
                    .foregroundStyle(GarageTheme.steelBright)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.45)
                    .opacity(appeared || reduceMotion ? 1 : 0)

                Text("Session logged")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .opacity(appeared || reduceMotion ? 1 : 0)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(GarageTheme.charcoalMid.opacity(0.94))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(GarageTheme.divider, lineWidth: 1)
                    )
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Session logged")
        .onTapGesture {
            onFinished()
        }
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                    appeared = true
                }
            }
        }
        .task {
            let delay: UInt64 = reduceMotion ? 900_000_000 : 1_400_000_000
            try? await Task.sleep(nanoseconds: delay)
            onFinished()
        }
    }
}

#Preview {
    WorkoutLoggedCelebrationView {}
}
