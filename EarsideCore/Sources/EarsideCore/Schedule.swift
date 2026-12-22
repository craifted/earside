import Foundation

/// A daily time span, in minutes after midnight. `end < start` means it runs past midnight.
public struct TimeWindow: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var start: Int
    public var end: Int

    public init(id: UUID = UUID(), name: String, start: Int, end: Int) {
        self.id = id
        self.name = name
        self.start = start
        self.end = end
    }

    public func contains(minute: Int) -> Bool {
        if start == end { return true }
        return start < end ? (minute >= start && minute < end) : (minute >= start || minute < end)
    }

    public static func format(_ minute: Int) -> String {
        String(format: "%02d:%02d", (minute / 60) % 24, minute % 60)
    }

    public var label: String { "\(Self.format(start)) – \(Self.format(end))" }
}

public enum SessionLength: String, CaseIterable, Codable, Identifiable, Sendable {
    case min10, min20, min30, untilDone

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .min10: return "10 min"
        case .min20: return "20 min"
        case .min30: return "30 min"
        case .untilDone: return "Until done"
        }
    }

    /// nil = read every word once, however long that takes.
    public var seconds: TimeInterval? {
        switch self {
        case .min10: return 600
        case .min20: return 1200
        case .min30: return 1800
        case .untilDone: return nil
        }
    }
}

public struct ListeningSchedule: Codable, Equatable, Sendable {
    public var windows: [TimeWindow]
    /// Calendar weekdays (1 = Sunday … 7 = Saturday).
    public var weekdays: Set<Int>

    public init(windows: [TimeWindow], weekdays: Set<Int>) {
        self.windows = windows
        self.weekdays = weekdays
    }

    public static let standard = ListeningSchedule(
        windows: [TimeWindow(name: "Morning commute", start: 7 * 60 + 30, end: 9 * 60),
                  TimeWindow(name: "Evening walk", start: 18 * 60, end: 21 * 60)],
        weekdays: [2, 3, 4, 5, 6])

    public func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = parts.weekday, weekdays.contains(weekday) else { return false }
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return windows.contains { $0.contains(minute: minute) }
    }
}

/// Decides whether connecting headphones (or the Shortcuts automation) should start a session.
public struct AutoStartPolicy: Sendable {
    /// Ignore reconnects this soon after a session ended (flaky Bluetooth, case open/close).
    public var cooldown: TimeInterval = 5 * 60

    public init() {}

    public enum Decision: Equatable, Sendable {
        case start
        case skip(Reason)
    }

    public enum Reason: Equatable, Sendable {
        case disabled, alreadyPlaying, outsideActiveHours, stoppedForToday, justFinished, nothingToPlay
    }

    public func decide(now: Date, enabled: Bool, schedule: ListeningSchedule, isPlaying: Bool,
                       lastSessionEnd: Date?, stoppedForTodayOn: Date?, hasItems: Bool,
                       calendar: Calendar = .current) -> Decision {
        guard enabled else { return .skip(.disabled) }
        guard !isPlaying else { return .skip(.alreadyPlaying) }
        guard schedule.isActive(at: now, calendar: calendar) else { return .skip(.outsideActiveHours) }
        if let stopped = stoppedForTodayOn, calendar.isDate(stopped, inSameDayAs: now) {
            return .skip(.stoppedForToday)
        }
        if let end = lastSessionEnd, now.timeIntervalSince(end) < cooldown { return .skip(.justFinished) }
        guard hasItems else { return .skip(.nothingToPlay) }
        return .start
    }
}

/// Orders the listening queue: least-heard first, newer sources before older, source order within one.
public struct QueueEntry<ID: Hashable>: Sendable where ID: Sendable {
    public let id: ID
    public let heardCount: Int
    public let sourceDate: Date
    public let order: Int

    public init(id: ID, heardCount: Int, sourceDate: Date, order: Int) {
        self.id = id
        self.heardCount = heardCount
        self.sourceDate = sourceDate
        self.order = order
    }

    /// Place of each entry in the list as shown (newest source first, then reading order), from 1.
    /// Heard counts are ignored, so a word keeps its number from one session to the next.
    public static func listPositions(_ entries: [QueueEntry]) -> [ID: Int] {
        let sorted = entries.sorted { a, b in
            if a.sourceDate != b.sourceDate { return a.sourceDate > b.sourceDate }
            return a.order < b.order
        }
        return Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1.id, $0 + 1) })
    }

    public static func ordered(_ entries: [QueueEntry]) -> [ID] {
        entries.sorted { a, b in
            if a.heardCount != b.heardCount { return a.heardCount < b.heardCount }
            if a.sourceDate != b.sourceDate { return a.sourceDate > b.sourceDate }
            return a.order < b.order
        }.map(\.id)
    }
}
