//
//  GuildRules.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The arithmetic of a guild's house (`content/spec/spec-guild-house.md`), with
//  no database: what a heap takes, who gave most, what counts toward a task of
//  the week, which week it is, and what a guild's tag and emblem may be.
//

import Foundation

/// The tasks of the week (§6). A code enum because each is a hook in the game;
/// its size is `guild.json` → `tasks`.
public enum GuildTaskKind: String, CaseIterable, Sendable, Codable {
    /// Beasts defeated, in the forest and in a 🏕 run.
    case hunt
    /// Kilometres walked in the forest, both kinds of walk.
    case paths
    /// Daily jobs turned in to any of the four boards.
    case jobs

    public var nameKey: String { "guild.task.\(rawValue)" }
}

/// One heap, everybody adds (§4, §5): the house's site and the pot alike.
public enum GuildHeapMath {

    /// What the heap takes of `offered`: no more than is missing, no more than
    /// the giver holds. A price lowered by a reload can leave a heap over-full;
    /// it then takes nothing.
    public static func accepts(offered: Int, held: Int, have: Int, need: Int) -> Int {
        max(0, min(offered, held, need - have))
    }

    /// What a gift is worth beside the others', in silver at the trader's price,
    /// so that boards, iron and coin can stand in one list of who gave most.
    public static func worth(quantity: Int, unitPrice: Int?) -> Int { quantity * max(1, unitPrice ?? 1) }

    public static func isFull(_ lines: [(have: Int, need: Int)]) -> Bool { lines.allSatisfy { $0.have >= $0.need } }
}

/// A task of the week as numbers (§6).
public struct GuildTaskMath: Sendable, Equatable {
    /// What is asked of one member.
    public let share: Int
    /// The most one member counts for, in shares.
    public let capShares: Int
    /// The members the guild had when the week's target was set.
    public let members: Int

    public init(share: Int, capShares: Int, members: Int) {
        self.share = share
        self.capShares = capShares
        self.members = members
    }

    public var target: Int { share * max(1, members) }
    /// Half of a share, rounded up: what earns the silver.
    public var half: Int { (share + 1) / 2 }

    /// What one member's work counts for. The cap is what makes a task common:
    /// the busiest player would close the hunt of sixteen alone in three days.
    public func counted(_ amount: Int) -> Int { min(max(0, amount), share * capShares) }

    public func total(_ amounts: [Int]) -> Int { amounts.reduce(0) { $0 + counted($1) } }

    public func isDone(_ amounts: [Int]) -> Bool { total(amounts) >= target }

    /// Whether `mine` earns the silver: the guild finished the task, and this
    /// member did at least half of a share.
    public func earns(mine: Int, all amounts: [Int]) -> Bool { mine >= half && isDone(amounts) }
}

/// The guild's week: Monday noon to Monday noon, on the game day's own clock.
public enum GuildWeek {

    /// The key of the week `dayStamp` (a `GameDay` stamp, `yyyy-MM-dd`) falls
    /// in: its Monday. The game day already turns at noon, so the week does too.
    public static func stamp(ofDay dayStamp: String) -> String? {
        guard let day = date(dayStamp) else { return nil }
        // 1 is Sunday in the Gregorian calendar, 2 Monday.
        let back = (calendar.component(.weekday, from: day) + 5) % 7
        return calendar.date(byAdding: .day, value: -back, to: day).map(text)
    }

    /// The week before `weekStamp`.
    public static func previous(_ weekStamp: String) -> String? {
        date(weekStamp).flatMap { calendar.date(byAdding: .day, value: -7, to: $0) }.map(text)
    }

    /// Whole days from `dayStamp` to the week's last day, 0 on Sunday's.
    public static func daysLeft(fromDay dayStamp: String) -> Int {
        guard let day = date(dayStamp) else { return 0 }
        return 6 - (calendar.component(.weekday, from: day) + 5) % 7
    }

    // Calendar days alone, so one fixed zone does: no hour is ever read here.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static func date(_ stamp: String) -> Date? {
        let parts = stamp.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func text(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// The three letters in brackets beside a member's name (§7).
public enum GuildTag {

    /// What was typed, as the tag it makes, or nil when it makes none: exactly
    /// `length` letters, Ukrainian or plain Latin, in capitals.
    public static func read(_ typed: String, length: Int) -> String? {
        let tag = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            .uppercased()
        guard tag.count == length, tag.allSatisfy(letters.contains) else { return nil }
        return tag
    }

    /// What makes two tags one: the nickname's own key, so a Latin «BBK» is the
    /// Cyrillic «ВВК».
    public static func uniqueKey(_ tag: String) -> String { PlayerNameRules.uniqueKey(tag) }

    private static let letters = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZАБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ")
}

/// The emblem before a guild's name (§12): one emoji of the founder's own, and no
/// two guilds have one alike.
public enum GuildEmblem {

    /// What was sent, as the emblem it makes, or nil when it is not exactly one emoji.
    public static func read(_ typed: String) -> String? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some keyboards send ❤ and ☀ without the selector that draws them as pictures.
        return [text, text + "\u{FE0F}"].first { $0.count == 1 && $0.allSatisfy(PlayerNameRules.isEmoji) }
    }

    /// What makes two emblems one: the picture, whatever its skin tone and however
    /// the keyboard marked it.
    public static func uniqueKey(_ emblem: String) -> String {
        String(String.UnicodeScalarView(emblem.unicodeScalars.filter { $0.value != 0xFE0F && !$0.properties.isEmojiModifier }))
    }
}
