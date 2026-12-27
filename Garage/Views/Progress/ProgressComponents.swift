import SwiftUI

enum ProgressRoute: Hashable {
    case session(String)
    case movement(String)
}

/// Text formatting shared by the Progress screens.
enum ProgressFormat {
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func weekTitle(_ weekStart: Date, now: Date, calendar: Calendar) -> String {
        let current = ProgressCalendar.weekStart(now, calendar: calendar)
        if weekStart == current { return "This week" }
        if let last = calendar.date(byAdding: .day, value: -7, to: current), weekStart == last { return "Last week" }
        return "Week of \(shortDay(weekStart))"
    }

    static func duration(_ seconds: Int?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        return "\(max(1, Int((Double(seconds) / 60).rounded()))) min"
    }

    /// `185 lb × 5 · RIR 2`, `45 s`, `1000 m in 3:42`.
    static func setLine(_ set: SetEntry, effortScale: EffortScale) -> String {
        var text: String
        switch set.kind {
        case .reps:
            switch (set.loadValue, set.reps) {
            case let (load?, reps?): text = "\(SetNumberFormat.number(load)) \(set.weightUnit.rawValue) × \(reps)"
            case let (load?, nil): text = "\(SetNumberFormat.number(load)) \(set.weightUnit.rawValue)"
            case let (nil, reps?): text = "\(reps) reps"
            case (nil, nil): text = "–"
            }
        case .time:
            let seconds = set.durationSeconds ?? 0
            text = seconds < 60 ? "\(seconds) s" : SetNumberFormat.clock(seconds)
        case .distance:
            text = set.distanceMeters.map(SetNumberFormat.distance) ?? ""
            if let seconds = set.durationSeconds {
                text = text.isEmpty ? SetNumberFormat.clock(seconds) : "\(text) in \(SetNumberFormat.clock(seconds))"
            }
        }
        if effortScale != .off, let rpe = set.rpe {
            text += " · \(effortScale.label(forRPE: rpe))"
        }
        return text
    }
}

struct ProgressCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(GarageTheme.charcoalMid.opacity(0.45))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(GarageTheme.divider, lineWidth: 1)
                )
        )
    }
}

struct ProgressSectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(GarageTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Marks values read from older free-text logs.
struct FromNotesBadge: View {
    var body: some View {
        Text("from notes")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(GarageTheme.mutedText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().stroke(GarageTheme.divider, lineWidth: 1))
            .accessibilityLabel("Estimated from notes")
    }
}

struct AdaptedBadge: View {
    var wasName: String?

    var body: some View {
        Text(wasName.map { "Adapted · was \($0)" } ?? "Adapted")
            .font(.caption.weight(.medium))
            .foregroundStyle(GarageTheme.steelBright)
    }
}

enum ProgressPalette {
    static func color(for pattern: String) -> Color {
        switch MovementPattern(rawValue: pattern) {
        case .squat: return Color(red: 0.55, green: 0.68, blue: 0.86)
        case .hinge: return Color(red: 0.78, green: 0.62, blue: 0.45)
        case .press: return Color(red: 0.62, green: 0.78, blue: 0.62)
        case .pull: return Color(red: 0.74, green: 0.60, blue: 0.80)
        case .monostructural: return Color(red: 0.86, green: 0.52, blue: 0.50)
        case .core: return Color(red: 0.80, green: 0.78, blue: 0.52)
        case nil: return GarageTheme.steel
        }
    }
}
