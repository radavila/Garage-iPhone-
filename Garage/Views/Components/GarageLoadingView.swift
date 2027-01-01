import SwiftUI

/// Brand-first startup loading surface shown until the root UI is ready.
struct GarageLoadingView: View {
    @State private var wordmarkVisible = false
    @State private var pulse = false
    @State private var barProgress: CGFloat = 0.12

    var body: some View {
        ZStack {
            GarageBackground()

            VStack(spacing: 28) {
                Spacer()

                GarageWordmark(size: 44)
                    .opacity(wordmarkVisible ? 1 : 0)
                    .scaleEffect(wordmarkVisible ? 1 : 0.92)
                    .accessibilityLabel("Sweat Buddy")

                Text("Loading your training")
                    .font(GarageTheme.body(14))
                    .foregroundStyle(GarageTheme.secondaryText)
                    .opacity(wordmarkVisible ? 1 : 0)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GarageTheme.progressTrack)
                        .frame(width: 160, height: 3)
                    Capsule()
                        .fill(GarageTheme.accentBright.opacity(pulse ? 0.95 : 0.55))
                        .frame(width: 160 * barProgress, height: 3)
                }
                .opacity(wordmarkVisible ? 1 : 0)
                .accessibilityHidden(true)

                Spacer()
            }
            .padding(.horizontal, 32)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) {
                wordmarkVisible = true
            }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.easeInOut(duration: 1.15)) {
                barProgress = 0.86
            }
        }
    }
}

#Preview {
    GarageLoadingView()
}
