//
//  EventCub.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The wolf cub of the 2026 Christmas event (`content/spec/event-christmas-2026.md`,
//  part 1): a holiday's `cub` block, and the one reading of a cub's stage.
//
//  Every player finds a cub on km 1–5 of an active walk; it grows on its own
//  (care pays light, not growth), through four stages whose days are its OWN:
//  the days from its find to the holiday's close are split in proportion to the
//  full holiday (the owner, 2026-12-03). The schedule below is the one
//  implementation the card, the 12:00 line, the forest, the validator and
//  `roi-content spec events` all ask.
//

import Foundation

/// `events.json` → an event's `cub`. Optional: a holiday without one has no cub.
public struct EventCubDTO: Codable, Sendable, Equatable {
    /// The item a feeding takes (`food.raw_meat`).
    public let itemId: String
    /// The kilometres of an active walk on which a step can bring the cub (1…5).
    public let minKm: Int
    public let maxKm: Int
    /// The chance on each such step (0.13). The step that lands on `minKm`
    /// heading home brings it regardless (the guarantee).
    public let findChance: Double
    /// The game days, counted from the holiday's first, on which a cub found
    /// on that first day becomes a puppy, a teen and a young wolf (2, 5, 17 of
    /// 19). A later find gets the same shape compressed (`CubMath.schedule`).
    public let stageStarts: [Int]
    /// The meat a feeding takes at each stage: blind, puppy, teen, young wolf.
    public let portions: [Int]
    /// The chance of the cub's line under a step of an active walk, from the
    /// puppy stage (0.2 — about one step in five).
    public let stepLineChance: Double
    /// What a beast the cub chased off pays, as a share of its kill's XP
    /// (0.25 — 2026-12-22, the owner: so the chase-off's use is plain). Absent,
    /// nothing, as before.
    public let chaseXpShare: Double?

    public init(itemId: String, minKm: Int, maxKm: Int, findChance: Double, stageStarts: [Int], portions: [Int],
                stepLineChance: Double, chaseXpShare: Double? = nil) {
        self.itemId = itemId
        self.minKm = minKm
        self.maxKm = maxKm
        self.findChance = findChance
        self.stageStarts = stageStarts
        self.portions = portions
        self.stepLineChance = stepLineChance
        self.chaseXpShare = chaseXpShare
    }

    /// A feeding's meat at `stage`.
    public func portion(_ stage: CubStage) -> Int {
        portions.indices.contains(stage.rawValue) ? portions[stage.rawValue] : (portions.last ?? 1)
    }
}

/// The four stages. A stage is DERIVED from the find day and today, never stored.
public enum CubStage: Int, CaseIterable, Sendable, Comparable, Codable {
    case blind = 0, pup, teen, wolf

    public static func < (lhs: CubStage, rhs: CubStage) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The id inside its locale keys and its picture's file name.
    public var key: String {
        switch self {
        case .blind: return "blind"
        case .pup: return "pup"
        case .teen: return "teen"
        case .wolf: return "wolf"
        }
    }

    /// From the puppy on it walks with the player.
    public var walks: Bool { self >= .pup }
    /// From the teen on it chases a beast out of a fight, once a walk.
    public var chases: Bool { self >= .teen }
}

/// One cub's stages: the day (counted from the holiday's first game day) each
/// stage starts on. A stage it skipped (found with under four days left) has
/// no day.
public struct CubSchedule: Sendable, Equatable {
    public let foundDay: Int
    /// Indexed by `CubStage.rawValue`; nil for a skipped stage.
    public let starts: [Int?]

    public init(foundDay: Int, starts: [Int?]) {
        self.foundDay = foundDay
        self.starts = starts
    }

    /// The stage it is found at.
    public var firstStage: CubStage {
        CubStage.allCases.first { starts[$0.rawValue] != nil } ?? .wolf
    }

    /// The stage on game day `day` (a day before the find reads as the first).
    public func stage(onDay day: Int) -> CubStage {
        var current = firstStage
        for stage in CubStage.allCases {
            if let start = starts[stage.rawValue], start <= day { current = stage }
        }
        return current
    }

    /// The stage that begins on `day`, if one does — and not the find's own
    /// day, which is the find's news, not a stage's.
    public func stageStarting(onDay day: Int) -> CubStage? {
        guard day != foundDay else { return nil }
        return CubStage.allCases.first { starts[$0.rawValue] == day }
    }
}

public enum CubMath {
    /// The stages of a cub found on day `foundDay` of a holiday of
    /// `windowDays` game days, whose full schedule starts its puppy, teen and
    /// young wolf on `fullStarts` (2026-12-03, the owner: the days left are
    /// split proportionally). Each start is `round(R · start / windowDays)`
    /// days after the find, R the days left, then held strictly increasing,
    /// one day a stage at least, the young wolf on the last day at the latest.
    /// With fewer than four days left the first stages are skipped: three
    /// days — puppy, teen, wolf; two — teen, wolf; one — wolf.
    public static func schedule(foundDay: Int, windowDays: Int, fullStarts: [Int]) -> CubSchedule {
        let left = max(1, windowDays - foundDay)
        guard left >= 4, fullStarts.count == 3, windowDays > 0 else {
            let first = max(0, CubStage.allCases.count - min(left, CubStage.allCases.count))
            let starts: [Int?] = CubStage.allCases.map { stage in
                stage.rawValue >= first ? foundDay + (stage.rawValue - first) : nil
            }
            return CubSchedule(foundDay: foundDay, starts: starts)
        }
        var offsets = [0] + fullStarts.map { start in
            Int((Double(left) * Double(start) / Double(windowDays)).rounded())
        }
        for i in 1..<offsets.count {
            offsets[i] = max(offsets[i], offsets[i - 1] + 1)
        }
        for i in stride(from: offsets.count - 1, through: 1, by: -1) {
            let cap = i == offsets.count - 1 ? left - 1 : offsets[i + 1] - 1
            offsets[i] = min(offsets[i], cap)
        }
        return CubSchedule(foundDay: foundDay, starts: offsets.map { foundDay + $0 })
    }

    /// The XP of a beast the cub chased off, out of what its kill would pay:
    /// rounded half up, nothing without a share.
    public static func chaseXP(ofKill xp: Int, cub: EventCubDTO) -> Int {
        guard xp > 0, let share = cub.chaseXpShare, share > 0 else { return 0 }
        return Int((Double(xp) * share).rounded())
    }

    /// What today's care still waits for, as the mark after the cub's name in
    /// «🏠 Дім» (2026-12-23, the owner): 🥩 until it is fed, then 🤍 until it is
    /// stroked — the icon of the card's button that does it — and nil once both
    /// are done. It says nothing of the meat at hand: the card does.
    public static func careMark(fedDay: String?, strokedDay: String?, today: String) -> String? {
        if fedDay != today { return "🥩" }
        return strokedDay != today ? "🤍" : nil
    }

    /// Whether a step of an active walk that lands on `km` brings the cub.
    /// `homeward` is a step back towards the manor: on `minKm` it is the walk's
    /// last chance, so it brings the cub whatever the roll (the guarantee).
    public static func findsCub(km: Int, homeward: Bool, roll: Double, cub: EventCubDTO) -> Bool {
        guard km >= cub.minKm, km <= cub.maxKm else { return false }
        if homeward, km == cub.minKm { return true }
        return roll < cub.findChance
    }
}

/// Game days as `yyyy-MM-dd` keys — the app's `GameDay.stamp` — and the
/// distance between two of them. Calendar arithmetic on the DATE, never on
/// seconds: a Kyiv game day around a DST switch is 23 or 25 hours long.
public enum GameDayIndex {
    /// The key of the game day `date` falls in: the instant shifted back by
    /// `rolloverHour` hours, read as a date in `timeZoneId`. The same arithmetic
    /// as the app's `GameDay.stamp`, for the readers that live here (the
    /// validator, `spec events`).
    public static func stamp(_ date: Date, rolloverHour: Int, timeZoneId: String) -> String {
        let shifted = date.addingTimeInterval(-Double(rolloverHour) * 3600)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: timeZoneId) ?? TimeZone(identifier: "UTC")!
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: shifted)
    }

    /// Days from `from` to `to` (both keys); nil for a key that is not a date.
    public static func days(from: String, to: String) -> Int? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let a = formatter.date(from: from), let b = formatter.date(from: to) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.dateComponents([.day], from: a, to: b).day
    }

    /// «20.12» — the game day `days` after `stamp`, as a person reads a date.
    public static func label(_ stamp: String, plus days: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let start = formatter.date(from: stamp),
              let date = calendar.date(byAdding: .day, value: days, to: start) else { return "\(stamp)+\(days)" }
        formatter.dateFormat = "d.MM"
        return formatter.string(from: date)
    }

    /// A holiday's game days: the first one's key and how many there are —
    /// from the day `opens` falls in to the day the last second before `ends`
    /// falls in, both counted. Nil when the times are not dates or end first.
    public static func window(opens: Date, ends: Date, rolloverHour: Int, timeZoneId: String) -> (first: String, days: Int)? {
        guard ends > opens else { return nil }
        let first = stamp(opens, rolloverHour: rolloverHour, timeZoneId: timeZoneId)
        let last = stamp(ends.addingTimeInterval(-1), rolloverHour: rolloverHour, timeZoneId: timeZoneId)
        guard let span = days(from: first, to: last) else { return nil }
        return (first, span + 1)
    }
}
