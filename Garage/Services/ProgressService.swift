import Foundation

// Progress tab rules over value snapshots, so they stay pure and testable. Android mirrors them in
// `Progress.kt`, and `ProgressParityTest` uses the same input tables as `ProgressServiceTests`.

struct ProgressSlot: Equatable, Identifiable {
    var id: String
    var position: Int
    var movementKey: String
    var movementName: String
    var pattern: String
    var plannedMovementKey: String? = nil
    var plannedMovementName: String? = nil
    var loadText: String = ""
    var notes: String = ""
    var sets: [SetEntry] = []

    var effective: EffectiveSets.Result { EffectiveSets.resolve(sets: sets, loadText: loadText) }

    /// Older rows have no planned key, so they are never marked Adapted.
    var isAdapted: Bool { plannedMovementKey.map { $0 != movementKey } ?? false }

    /// `3×5 @ 185 lb` from set rows, or the person's own text on older logs.
    var summary: String {
        let result = effective
        if result.isEstimated { return loadText.trimmingCharacters(in: .whitespacesAndNewlines) }
        return SetSummaryFormatter.summary(result.sets)
    }

    /// Shown with a **from notes** badge: an older log read from its free text.
    var isFromNotes: Bool { effective.isEstimated && !summary.isEmpty }
}

struct ProgressSession: Equatable, Identifiable {
    var id: String
    var workoutId: String
    var title: String
    var loggedAt: Date
    var gymId: String?
    var durationSeconds: Int? = nil
    var score: Int = 0
    var notes: String = ""
    var scalingLine: String? = nil
    var slots: [ProgressSlot] = []
    var warmUpStatus: String? = nil
    var warmUpJSON: String? = nil
    var conditioningMode: String? = nil
    var conditioningScore: String? = nil

    var conditioningLine: String? {
        guard let mode = conditioningMode.flatMap(ConditioningMode.init(rawValue:)),
              let score = conditioningScore, !score.isEmpty else { return nil }
        return "\(mode.label) · \(score)"
    }

    var warmUpLine: String? {
        guard let warmUpStatus else { return nil }
        let status = WarmUpStatus(rawValue: warmUpStatus) ?? .none
        if let log = WarmUpLog.decode(warmUpJSON), status == .completed || status == .partial {
            return "\(status.historyLine) · \(log.doneCount) of \(log.items.count)"
        }
        return status.historyLine
    }
}

struct ProgressPlannedDay: Equatable {
    var scheduledDate: Date
    var isRestDay: Bool
    var isCompleted: Bool
}

enum ProgressGymFilter: Hashable {
    case all
    case gym(String)
    /// Results whose gym has since been deleted.
    case deleted
    /// Older results saved before the active gym was recorded.
    case unknown

    func matches(_ gymId: String?, knownGymIds: Set<String>) -> Bool {
        switch self {
        case .all: return true
        case .gym(let id): return gymId == id
        case .deleted: return gymId.map { !knownGymIds.contains($0) } ?? false
        case .unknown: return gymId == nil
        }
    }
}

struct ProgressGymOption: Identifiable, Hashable {
    var filter: ProgressGymFilter
    var label: String
    var id: String { label }
}

enum ProgressRange: String, CaseIterable, Identifiable {
    case eightWeeks
    case sixMonths
    case all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .eightWeeks: return "8 weeks"
        case .sixMonths: return "6 months"
        case .all: return "All"
        }
    }

    /// Eight weeks is the current Monday week plus the seven before it.
    func start(now: Date, calendar: Calendar) -> Date? {
        switch self {
        case .eightWeeks:
            return calendar.date(byAdding: .day, value: -49, to: ProgressCalendar.weekStart(now, calendar: calendar))
        case .sixMonths:
            return calendar.date(byAdding: .month, value: -6, to: calendar.startOfDay(for: now))
        case .all:
            return nil
        }
    }
}

struct ProgressFilter: Equatable {
    var gym: ProgressGymFilter = .all
    var range: ProgressRange = .eightWeeks
    var pattern: MovementPattern? = nil
}

enum ProgressCalendar {
    /// Monday start of the week that holds `date`.
    static func weekStart(_ date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day)
        return calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: day) ?? day
    }
}

struct ProgressWeekGroup: Identifiable, Equatable {
    var weekStart: Date
    var sessions: [ProgressSession]
    var id: Date { weekStart }
}

struct ProgressRecordValue: Equatable {
    var text: String
    var isEstimated: Bool
    var date: Date
}

struct ProgressBoardRow: Identifiable, Equatable {
    var movementKey: String
    var movementName: String
    var pattern: String
    var isBarbell: Bool
    var bestLoad: ProgressRecordValue?
    var bestOneRepMax: ProgressRecordValue?
    var mostReps: ProgressRecordValue?
    var fastestTime: ProgressRecordValue?
    var lastLogged: Date
    var entryCount: Int

    var id: String { movementKey }

    var hasRecords: Bool {
        bestLoad != nil || bestOneRepMax != nil || mostReps != nil || fastestTime != nil
    }
}

enum ProgressMetric: String, Equatable {
    case estimatedOneRepMax
    case topSetLoad
    case bestReps
    case time

    var label: String {
        switch self {
        case .estimatedOneRepMax: return "Estimated 1RM"
        case .topSetLoad: return "Top set load"
        case .bestReps: return "Best reps"
        case .time: return "Time"
        }
    }
}

struct ProgressPoint: Identifiable, Equatable {
    var id: String
    var date: Date
    var value: Double
    var isEstimated: Bool
}

struct ProgressMovementEntry: Identifiable, Equatable {
    var id: String
    var sessionId: String
    var date: Date
    var gymId: String?
    var summary: String
    var isFromNotes: Bool
    var isAdapted: Bool
}

struct ProgressMovementDetail: Equatable {
    var row: ProgressBoardRow
    var metric: ProgressMetric?
    /// Unit of load metrics: the unit of the latest loaded set.
    var unit: WeightUnit
    /// Oldest first, for the chart.
    var points: [ProgressPoint]
    /// Newest first, at most `ProgressService.recentLimit`.
    var recent: [ProgressMovementEntry]

    func valueText(_ value: Double) -> String {
        switch metric {
        case .estimatedOneRepMax, .topSetLoad:
            return "\(SetNumberFormat.number(value.rounded())) \(unit.rawValue)"
        case .bestReps:
            return "\(Int(value)) reps"
        case .time:
            return SetNumberFormat.clock(Int(value))
        case nil:
            return SetNumberFormat.number(value)
        }
    }
}

struct ProgressVolumeWeek: Identifiable, Equatable {
    var weekStart: Date
    /// Completed sets per pattern raw value.
    var setsByPattern: [String: Int]
    var id: Date { weekStart }
    var total: Int { setsByPattern.values.reduce(0, +) }
}

struct ProgressRPEWeek: Identifiable, Equatable {
    var weekStart: Date
    /// Mean of logged RPE values that week. Nil when no set recorded effort.
    var average: Double?
    var setCount: Int
    var id: Date { weekStart }
}

struct ProgressRPEMovement: Identifiable, Equatable {
    var movementKey: String
    var movementName: String
    var average: Double
    var setCount: Int
    var id: String { movementKey }
}

struct ProgressWeekSummary: Equatable {
    var sessionsDone: Int
    var sessionsPlanned: Int
    var completedSets: Int
    /// Measured time on monostructural sets only; planned minutes never count.
    var conditioningMinutes: Int
}

struct ProgressTopLine: Equatable, Identifiable {
    var id: String
    var movementName: String
    var summary: String
    var isFromNotes: Bool
}

enum ProgressService {
    static let recentLimit = 10
    static let maxVolumeWeeks = 26
    private static let tolerance = 0.001

    // MARK: Filters

    static func apply(
        _ filter: ProgressFilter,
        to sessions: [ProgressSession],
        knownGymIds: Set<String>,
        now: Date,
        calendar: Calendar
    ) -> [ProgressSession] {
        let start = filter.range.start(now: now, calendar: calendar)
        return sessions.compactMap { session in
            guard filter.gym.matches(session.gymId, knownGymIds: knownGymIds) else { return nil }
            if let start, session.loggedAt < start { return nil }
            guard let pattern = filter.pattern else { return session }
            var copy = session
            copy.slots = session.slots.filter { $0.pattern == pattern.rawValue }
            return copy.slots.isEmpty ? nil : copy
        }
    }

    /// All gyms, every saved gym by name, then Deleted gym and Unknown gym when results need them.
    static func gymOptions(sessions: [ProgressSession], gymNames: [String: String]) -> [ProgressGymOption] {
        var options = [ProgressGymOption(filter: .all, label: "All gyms")]
        let named = gymNames.sorted {
            $0.value.localizedCaseInsensitiveCompare($1.value) == .orderedAscending
        }
        options += named.map { ProgressGymOption(filter: .gym($0.key), label: $0.value) }
        let known = Set(gymNames.keys)
        if sessions.contains(where: { ProgressGymFilter.deleted.matches($0.gymId, knownGymIds: known) }) {
            options.append(ProgressGymOption(filter: .deleted, label: "Deleted gym"))
        }
        if sessions.contains(where: { $0.gymId == nil }) {
            options.append(ProgressGymOption(filter: .unknown, label: "Unknown gym"))
        }
        return options
    }

    static func gymLabel(_ gymId: String?, gymNames: [String: String]) -> String {
        guard let gymId else { return "Unknown gym" }
        return gymNames[gymId] ?? "Deleted gym"
    }

    // MARK: History

    /// Newest week first; sessions newest first within each week.
    static func history(_ sessions: [ProgressSession], calendar: Calendar) -> [ProgressWeekGroup] {
        let grouped = Dictionary(grouping: sessions) { ProgressCalendar.weekStart($0.loggedAt, calendar: calendar) }
        return grouped
            .map { ProgressWeekGroup(weekStart: $0.key, sessions: $0.value.sorted { $0.loggedAt > $1.loggedAt }) }
            .sorted { $0.weekStart > $1.weekStart }
    }

    static func topLines(_ session: ProgressSession, limit: Int = 3) -> [ProgressTopLine] {
        session.slots
            .sorted { $0.position < $1.position }
            .filter { !$0.summary.isEmpty }
            .prefix(limit)
            .map { ProgressTopLine(id: $0.id, movementName: $0.movementName, summary: $0.summary, isFromNotes: $0.isFromNotes) }
    }

    // MARK: PR board

    private struct Entry {
        var slot: ProgressSlot
        var session: ProgressSession
        var sets: [SetEntry]
        var isEstimated: Bool
    }

    private static func entries(_ sessions: [ProgressSession]) -> [String: [Entry]] {
        var byMovement: [String: [Entry]] = [:]
        for session in sessions {
            for slot in session.slots {
                let effective = slot.effective
                byMovement[slot.movementKey, default: []].append(
                    Entry(slot: slot, session: session, sets: effective.sets, isEstimated: effective.isEstimated)
                )
            }
        }
        return byMovement.mapValues { $0.sorted { $0.session.loggedAt < $1.session.loggedAt } }
    }

    /// One row per performed movement, most recently logged first. Movements with nothing readable are left out.
    static func board(_ sessions: [ProgressSession], barbellKeys: Set<String>) -> [ProgressBoardRow] {
        entries(sessions)
            .compactMap { key, list in boardRow(key: key, entries: list, isBarbell: barbellKeys.contains(key)) }
            .filter(\.hasRecords)
            .sorted {
                if $0.lastLogged != $1.lastLogged { return $0.lastLogged > $1.lastLogged }
                return $0.movementName < $1.movementName
            }
    }

    private static func boardRow(key: String, entries: [Entry], isBarbell: Bool) -> ProgressBoardRow? {
        guard let latest = entries.last else { return nil }
        var row = ProgressBoardRow(
            movementKey: key,
            movementName: latest.slot.movementName,
            pattern: latest.slot.pattern,
            isBarbell: isBarbell,
            lastLogged: latest.session.loggedAt,
            entryCount: entries.count
        )

        var bestPounds: Double?
        var bestOneRepMaxPounds: Double?
        for entry in entries {
            if let top = heaviest(entry.sets), let pounds = top.loadPounds,
               pounds > (bestPounds ?? 0) + tolerance {
                bestPounds = pounds
                row.bestLoad = ProgressRecordValue(text: loadText(top), isEstimated: entry.isEstimated, date: entry.session.loggedAt)
            }
            if let estimate = OneRepMaxEstimator.best(entry.sets, isBarbell: isBarbell),
               estimate.pounds > (bestOneRepMaxPounds ?? 0) + tolerance {
                bestOneRepMaxPounds = estimate.pounds
                row.bestOneRepMax = ProgressRecordValue(text: estimate.text, isEstimated: entry.isEstimated, date: entry.session.loggedAt)
            }
        }

        row.mostReps = mostReps(entries, bestPounds: bestPounds)
        row.fastestTime = fastestTime(entries)
        return row
    }

    /// Most reps at the best load; for unloaded movements, most reps in one set.
    private static func mostReps(_ entries: [Entry], bestPounds: Double?) -> ProgressRecordValue? {
        var best: (reps: Int, value: ProgressRecordValue)?
        for entry in entries {
            let repSets = entry.sets.filter { $0.kind == .reps && ($0.reps ?? 0) > 0 }
            let candidates: [SetEntry]
            if let bestPounds {
                candidates = repSets.filter { ($0.loadPounds ?? -1) >= bestPounds - tolerance }
            } else {
                candidates = repSets.filter { $0.loadValue == nil }
            }
            guard let top = candidates.max(by: { ($0.reps ?? 0) < ($1.reps ?? 0) }), let reps = top.reps else { continue }
            guard reps > (best?.reps ?? 0) else { continue }
            let text = bestPounds == nil ? "\(reps) reps" : "\(reps) × \(loadText(top))"
            best = (reps, ProgressRecordValue(text: text, isEstimated: entry.isEstimated, date: entry.session.loggedAt))
        }
        return best?.value
    }

    private struct TimedEffort {
        var seconds: Int
        var meters: Double?
        var isEstimated: Bool
        var date: Date
    }

    /// Distance sets with a time, plus times read from older notes (which match any distance).
    private static func timedEfforts(_ entry: Entry) -> [TimedEffort] {
        entry.sets.compactMap { set in
            guard let seconds = set.durationSeconds, seconds > 0 else { return nil }
            switch set.kind {
            case .distance:
                return TimedEffort(seconds: seconds, meters: set.distanceMeters, isEstimated: entry.isEstimated, date: entry.session.loggedAt)
            case .time where entry.isEstimated:
                return TimedEffort(seconds: seconds, meters: nil, isEstimated: true, date: entry.session.loggedAt)
            default:
                return nil
            }
        }
    }

    /// Fastest time over the distance logged most recently.
    private static func fastestTime(_ entries: [Entry]) -> ProgressRecordValue? {
        let efforts = entries.flatMap(timedEfforts)
        guard let latest = efforts.last else { return nil }
        let comparable = efforts.filter { effort in
            guard let meters = latest.meters, let effortMeters = effort.meters else { return true }
            return abs(meters - effortMeters) < 1
        }
        var fastest: TimedEffort?
        for effort in comparable where effort.seconds < (fastest?.seconds ?? .max) {
            fastest = effort
        }
        guard let fastest else { return nil }
        var text = SetNumberFormat.clock(fastest.seconds)
        if let meters = fastest.meters ?? latest.meters {
            text += " · \(SetNumberFormat.distance(meters))"
        }
        return ProgressRecordValue(text: text, isEstimated: fastest.isEstimated, date: fastest.date)
    }

    // MARK: Movement detail

    static func detail(
        movementKey: String,
        sessions: [ProgressSession],
        barbellKeys: Set<String>
    ) -> ProgressMovementDetail? {
        guard let list = entries(sessions)[movementKey], !list.isEmpty else { return nil }
        let isBarbell = barbellKeys.contains(movementKey)
        guard let row = boardRow(key: movementKey, entries: list, isBarbell: isBarbell) else { return nil }

        let unit = list.reversed().lazy.compactMap { heaviest($0.sets)?.weightUnit }.first ?? .lb
        let metric = metric(for: list, isBarbell: isBarbell, pattern: row.pattern)
        let points: [ProgressPoint] = metric.map { metric in
            list.compactMap { entry in
                value(of: metric, entry: entry, isBarbell: isBarbell, unit: unit).map {
                    ProgressPoint(id: entry.slot.id, date: entry.session.loggedAt, value: $0, isEstimated: entry.isEstimated)
                }
            }
        } ?? []
        let recent = list.reversed().prefix(recentLimit).map { entry in
            ProgressMovementEntry(
                id: entry.slot.id,
                sessionId: entry.session.id,
                date: entry.session.loggedAt,
                gymId: entry.session.gymId,
                summary: entry.slot.summary,
                isFromNotes: entry.slot.isFromNotes,
                isAdapted: entry.slot.isAdapted
            )
        }
        return ProgressMovementDetail(row: row, metric: metric, unit: unit, points: points, recent: Array(recent))
    }

    /// Barbell lifts chart estimated 1RM, other loaded movements their top set, conditioning its time,
    /// and bodyweight movements their best reps.
    private static func metric(for entries: [Entry], isBarbell: Bool, pattern: String) -> ProgressMetric? {
        let sets = entries.flatMap(\.sets)
        if isBarbell, OneRepMaxEstimator.best(sets, isBarbell: true) != nil { return .estimatedOneRepMax }
        if heaviest(sets) != nil { return .topSetLoad }
        let hasTime = entries.contains { timeValue($0) != nil }
        if pattern == MovementPattern.monostructural.rawValue, hasTime { return .time }
        if sets.contains(where: { $0.kind == .reps && ($0.reps ?? 0) > 0 }) { return .bestReps }
        return hasTime ? .time : nil
    }

    private static func value(of metric: ProgressMetric, entry: Entry, isBarbell: Bool, unit: WeightUnit) -> Double? {
        switch metric {
        case .estimatedOneRepMax:
            return OneRepMaxEstimator.best(entry.sets, isBarbell: isBarbell).map { convert(pounds: $0.pounds, to: unit) }
        case .topSetLoad:
            return heaviest(entry.sets)?.loadPounds.map { convert(pounds: $0, to: unit) }
        case .bestReps:
            return entry.sets.filter { $0.kind == .reps }.compactMap(\.reps).filter { $0 > 0 }.max().map(Double.init)
        case .time:
            return timeValue(entry).map(Double.init)
        }
    }

    /// Fastest timed effort, else the total of timed sets (for example `15:00` easy).
    private static func timeValue(_ entry: Entry) -> Int? {
        if let fastest = timedEfforts(entry).map(\.seconds).min() { return fastest }
        let total = entry.sets.filter { $0.kind == .time }.compactMap(\.durationSeconds).reduce(0, +)
        return total > 0 ? total : nil
    }

    // MARK: Weekly volume

    /// Completed sets per pattern per Monday week, from the range start (or first log) to this week,
    /// at most `maxVolumeWeeks` weeks. Sets read from older notes count as estimates.
    static func weeklyVolume(
        _ sessions: [ProgressSession],
        start: Date?,
        now: Date,
        calendar: Calendar
    ) -> [ProgressVolumeWeek] {
        guard !sessions.isEmpty else { return [] }
        let current = ProgressCalendar.weekStart(now, calendar: calendar)
        let earliestLog = sessions.map(\.loggedAt).min() ?? now
        let from = ProgressCalendar.weekStart(start ?? earliestLog, calendar: calendar)
        let cap = calendar.date(byAdding: .day, value: -7 * (maxVolumeWeeks - 1), to: current) ?? current
        var week = max(from, cap)

        var weeks: [Date: [String: Int]] = [:]
        var order: [Date] = []
        while week <= current {
            weeks[week] = [:]
            order.append(week)
            guard let next = calendar.date(byAdding: .day, value: 7, to: week) else { break }
            week = next
        }
        for session in sessions {
            let bucket = ProgressCalendar.weekStart(session.loggedAt, calendar: calendar)
            guard weeks[bucket] != nil else { continue }
            for slot in session.slots {
                let count = slot.effective.sets.count
                guard count > 0 else { continue }
                weeks[bucket]?[slot.pattern, default: 0] += count
            }
        }
        return order.map { ProgressVolumeWeek(weekStart: $0, setsByPattern: weeks[$0] ?? [:]) }
    }

    // MARK: Effort trend

    /// Average logged RPE per Monday week, same window and cap as weekly volume.
    /// Sets without RPE, incomplete sets, and notes-only logs add nothing. No schema change.
    static func weeklyRPE(
        _ sessions: [ProgressSession],
        start: Date?,
        now: Date,
        calendar: Calendar
    ) -> [ProgressRPEWeek] {
        guard !sessions.isEmpty else { return [] }
        let current = ProgressCalendar.weekStart(now, calendar: calendar)
        let earliestLog = sessions.map(\.loggedAt).min() ?? now
        let from = ProgressCalendar.weekStart(start ?? earliestLog, calendar: calendar)
        let cap = calendar.date(byAdding: .day, value: -7 * (maxVolumeWeeks - 1), to: current) ?? current
        var week = max(from, cap)

        var totals: [Date: (sum: Double, count: Int)] = [:]
        var order: [Date] = []
        while week <= current {
            totals[week] = (0, 0)
            order.append(week)
            guard let next = calendar.date(byAdding: .day, value: 7, to: week) else { break }
            week = next
        }
        for session in sessions {
            let bucket = ProgressCalendar.weekStart(session.loggedAt, calendar: calendar)
            guard totals[bucket] != nil else { continue }
            for value in rpeValues(session) {
                totals[bucket]?.sum += value
                totals[bucket]?.count += 1
            }
        }
        return order.map { start in
            let bucket = totals[start] ?? (0, 0)
            let average = bucket.count == 0 ? nil : bucket.sum / Double(bucket.count)
            return ProgressRPEWeek(weekStart: start, average: average, setCount: bucket.count)
        }
    }

    /// Average logged RPE per performed movement, highest average first, then name.
    static func rpeByMovement(_ sessions: [ProgressSession]) -> [ProgressRPEMovement] {
        var totals: [String: (name: String, sum: Double, count: Int)] = [:]
        for session in sessions {
            for slot in session.slots {
                let values = slot.effective.sets.compactMap(\.rpe)
                guard !values.isEmpty else { continue }
                var bucket = totals[slot.movementKey] ?? (slot.movementName, 0, 0)
                bucket.name = slot.movementName
                bucket.sum += values.reduce(0, +)
                bucket.count += values.count
                totals[slot.movementKey] = bucket
            }
        }
        return totals.map { key, value in
            ProgressRPEMovement(
                movementKey: key,
                movementName: value.name,
                average: value.sum / Double(value.count),
                setCount: value.count
            )
        }
        .sorted {
            if $0.average != $1.average { return $0.average > $1.average }
            return $0.movementName < $1.movementName
        }
    }

    private static func rpeValues(_ session: ProgressSession) -> [Double] {
        session.slots.flatMap { $0.effective.sets }.compactMap(\.rpe)
    }

    // MARK: Summary

    static func weekSummary(
        sessions: [ProgressSession],
        planned: [ProgressPlannedDay],
        now: Date,
        calendar: Calendar
    ) -> ProgressWeekSummary {
        let start = ProgressCalendar.weekStart(now, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        let inWeek: (Date) -> Bool = { $0 >= start && $0 < end }

        let trainingDays = planned.filter { inWeek($0.scheduledDate) && !$0.isRestDay }
        let thisWeek = sessions.filter { inWeek($0.loggedAt) }
        let slots = thisWeek.flatMap(\.slots)
        let sets = slots.reduce(0) { $0 + $1.effective.sets.count }
        let seconds = slots
            .filter { $0.pattern == MovementPattern.monostructural.rawValue }
            .flatMap { $0.effective.sets }
            .compactMap(\.durationSeconds)
            .reduce(0, +)
        return ProgressWeekSummary(
            sessionsDone: trainingDays.filter(\.isCompleted).count,
            sessionsPlanned: trainingDays.count,
            completedSets: sets,
            conditioningMinutes: Int((Double(seconds) / 60).rounded())
        )
    }

    // MARK: Helpers

    static func heaviest(_ sets: [SetEntry]) -> SetEntry? {
        sets.filter { ($0.loadPounds ?? 0) > 0 }.max { ($0.loadPounds ?? 0) < ($1.loadPounds ?? 0) }
    }

    private static func loadText(_ set: SetEntry) -> String {
        "\(SetNumberFormat.number(set.loadValue ?? 0)) \(set.weightUnit.rawValue)"
    }

    private static func convert(pounds: Double, to unit: WeightUnit) -> Double {
        unit == .kg ? pounds / WeightUnit.poundsPerKilogram : pounds
    }
}
