import SwiftData
import SwiftUI

/// More → Timer cues. Countdown, beeps, voice, and silent-switch behaviour.
struct TimerCueSettingsView: View {
    @Query private var settingsRows: [UserSettings]
    @Environment(\.modelContext) private var modelContext

    private var settings: TimerCueSettings {
        settingsRows.first?.timerCueSettings ?? .default
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Timer cues")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text("Countdown, beeps, and spoken cues for conditioning timers and timed sets. Music ducks while a cue plays. These settings stay on this device profile.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)

            toggle("Start countdown", isOn: settings.countdownEnabled) { value in
                update { $0.countdownEnabled = value }
            }
            if settings.countdownEnabled {
                HStack(spacing: 8) {
                    lengthChip(5)
                    lengthChip(10)
                }
            }
            toggle("Beeps", isOn: settings.beepsEnabled) { value in
                update { $0.beepsEnabled = value }
            }
            toggle("Voice cues", isOn: settings.voiceEnabled) { value in
                update { $0.voiceEnabled = value }
            }
            if settings.voiceEnabled {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Voice rate")
                        .font(GarageTheme.body(14, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Slider(
                        value: Binding(
                            get: { settings.voiceRate },
                            set: { value in update { $0.voiceRate = value } }
                        ),
                        in: 0.4...0.6
                    )
                    .tint(GarageTheme.accent)
                    .accessibilityLabel("Voice rate")
                }
            }
            toggle("Stay quiet when the silent switch is on", isOn: settings.respectSilentSwitch) { value in
                update { $0.respectSilentSwitch = value }
            }
            Text("On iPhone, lock-screen cues use playback audio, so this switch does not mute them. Turn beeps and voice off to silence cues. Android honors silent and vibrate.")
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)
        }
        .accessibilityIdentifier("timer-cue-settings")
    }

    private func lengthChip(_ seconds: Int) -> some View {
        let selected = settings.countdownSeconds == seconds
        return Button {
            update { $0.countdownSeconds = seconds }
        } label: {
            Text("\(seconds) s")
                .font(GarageTheme.body(13, weight: .semibold))
                .foregroundStyle(selected ? .white : GarageTheme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? GarageTheme.accent : Color.clear))
                .overlay(Capsule().stroke(selected ? GarageTheme.accent : GarageTheme.controlBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("timer-countdown-\(seconds)")
    }

    private func toggle(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: set)) {
            Text(title)
                .font(GarageTheme.body(15, weight: .semibold))
                .foregroundStyle(GarageTheme.primaryText)
        }
        .tint(GarageTheme.accent)
    }

    private func update(_ mutate: (inout TimerCueSettings) -> Void) {
        let row: UserSettings
        if let existing = settingsRows.first {
            row = existing
        } else {
            row = UserSettings()
            modelContext.insert(row)
        }
        var next = row.timerCueSettings
        mutate(&next)
        row.timerCueSettings = next
        try? modelContext.save()
    }
}
