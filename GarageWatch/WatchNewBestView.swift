import SwiftUI

/// Compact key-success screen after Watch Completed, only when a new record was set.
struct WatchNewBestView: View {
    let records: [WatchPersonalRecord]
    var durationSeconds: Int?
    var timeDomain: String?
    var onCompleted: () -> Void

    @AccessibilityFocusState private var headlineFocused: Bool

    private var topRecord: WatchPersonalRecord? {
        records.first(where: { $0.kind == "score" }) ?? records.first
    }

    private var extraCount: Int {
        max(0, records.count - 1)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("New best")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(WatchTheme.primaryText)
                    .accessibilityFocused($headlineFocused)
                    .accessibilityAddTraits(.isHeader)

                if let durationLine = durationLine {
                    Text(durationLine)
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.secondaryText)
                }

                if let topRecord {
                    Text(topRecord.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WatchTheme.primaryText)
                    Text("\(topRecord.newValue) · was \(topRecord.previousBest)")
                        .font(.caption2)
                        .foregroundStyle(WatchTheme.primaryText)
                        .accessibilityLabel("\(topRecord.title), new best \(topRecord.newValue), previous best \(topRecord.previousBest)")
                }

                if extraCount > 0 {
                    Text("\(extraCount) more")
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
            .padding(.bottom, 8)
        }
        .background(WatchTheme.background)
        .onAppear {
            headlineFocused = true
        }
    }

    private var durationLine: String? {
        guard let durationSeconds else { return nil }
        let minutes = durationSeconds / 60
        let remainder = durationSeconds % 60
        let duration: String
        if minutes >= 1 {
            duration = remainder == 0 ? "\(minutes) min" : "\(minutes) min \(remainder) s"
        } else {
            duration = "\(durationSeconds) s"
        }
        if let timeDomain, !timeDomain.isEmpty {
            return "\(duration) · \(timeDomain)"
        }
        return duration
    }
}
