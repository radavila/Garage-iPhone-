import SwiftUI

/// One-line time and load fit after the Watch finish moment. Phone owns the evaluation.
struct WatchScalingView: View {
    let line: String
    var onCompleted: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Scaling")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(WatchTheme.primaryText)
                Text(line)
                    .font(.caption)
                    .foregroundStyle(WatchTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onCompleted) {
                    Text("Completed")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchTheme.steelAccent)
            }
            .padding(.horizontal, 4)
        }
        .background(WatchTheme.background)
    }
}
