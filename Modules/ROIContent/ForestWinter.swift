//
//  ForestWinter.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.12.2026.
//
//  Winter in the forest (`content/spec/spec-winter-forest.md`): the window that
//  says when it is winter, the two meetings' share of a step, the beast the
//  hunter names, and every locale key winter prints. Foundation-only, so the
//  validator, the simulator's tables and the bot read one implementation.
//
//  Winter changes no number of the trip or the silver find — only their words
//  (§2.2, §2.5). The hunter's fire and the trader's sled are new step events,
//  each taken from the finds, each at most once a walk, the active walk only.
//

import Foundation

/// A meeting a winter step can roll. The raw value is what the walk's row stores.
public enum WinterMeeting: String, Sendable, CaseIterable {
    case campfire
    case sled
}

public enum ForestWinter {

    // MARK: - The window

    /// `MM-dd` → (month, day), or nil for anything that is not a real day of a
    /// leap year. Feb 29 is a real day; a window starting on it simply never
    /// opens in a common year, which the validator does not forbid.
    public static func monthDay(_ text: String) -> (month: Int, day: Int)? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
              let month = Int(parts[0]), let day = Int(parts[1]),
              (1...12).contains(month) else { return nil }
        let daysInMonth = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
        guard (1...daysInMonth).contains(day) else { return nil }
        return (month, day)
    }

    /// True while `date`, read in `timeZoneId`, falls inside the window: from
    /// `from`'s 00:00 up to (not including) `to`'s 00:00. A window whose `from`
    /// comes after its `to` in the calendar wraps the year end (Dec → Mar).
    /// A malformed or empty window (`from == to`) is never winter — the
    /// validator refuses both, and a bad bundle must not turn the forest white
    /// all year.
    public static func isWinter(at date: Date, window: WinterTuningDTO?, timeZoneId: String) -> Bool {
        guard let window,
              let from = monthDay(window.from), let to = monthDay(window.to) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneId) ?? TimeZone(secondsFromGMT: 0)!
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        let now = month * 100 + day
        let start = from.month * 100 + from.day
        let end = to.month * 100 + to.day
        if start == end { return false }
        if start < end { return now >= start && now < end }
        return now >= start || now < end
    }

    // MARK: - The meetings' share of a step

    /// What each meeting weighs on this step: its tuned weight when it can
    /// still come this walk, else 0. Both come out of the find bucket, so the
    /// caller takes `campfire + sled` from `loot` (§3.4–3.5). Nil tuning or a
    /// walk outside winter (`available` empty) weighs nothing.
    public static func meetingWeights(available: Set<WinterMeeting>,
                                      tuning: WinterTuningDTO?) -> (campfire: Int, sled: Int) {
        guard let tuning else { return (0, 0) }
        return (available.contains(.campfire) ? max(0, tuning.campfire.weight) : 0,
                available.contains(.sled) ? max(0, tuning.sled.weight) : 0)
    }

    /// The meetings a walk can still meet: every one not yet met, in winter
    /// only. `met` is what the walk's row remembers.
    public static func available(isWinter: Bool, met: Set<WinterMeeting>) -> Set<WinterMeeting> {
        guard isWinter else { return [] }
        return Set(WinterMeeting.allCases).subtracting(met)
    }

    /// The walk row's stored set (`"campfire,sled"`) and back. Unknown names
    /// are dropped, so a meeting retired from the code cannot strand a row.
    public static func decodeMet(_ raw: String?) -> Set<WinterMeeting> {
        Set((raw ?? "").split(separator: ",").compactMap { WinterMeeting(rawValue: String($0)) })
    }

    public static func encodeMet(_ met: Set<WinterMeeting>) -> String? {
        met.isEmpty ? nil : met.map(\.rawValue).sorted().joined(separator: ",")
    }

    /// The meeting a walk row's open offer names: the part before the colon —
    /// a fire writes what it has roasted after it (`CampfireMath.encode`).
    public static func offerKind(_ raw: String?) -> WinterMeeting? {
        raw.flatMap { WinterMeeting(rawValue: String($0.prefix { $0 != ":" })) }
    }

    // MARK: - The beast the hunter names

    /// The creature of the next band deeper than `km`: of every spawning band
    /// that STARTS deeper than `km`, the one starting nearest; on a tie, the
    /// heavier spawn weight, then the first listed. Nil past the last band —
    /// the hunter then says he goes no deeper.
    public static func nextBand(after km: Int,
                                bands: [(id: String, range: ClosedRange<Int>, weight: Double)]) -> String? {
        var best: (id: String, start: Int, weight: Double)?
        for band in bands where band.range.lowerBound > km {
            let start = band.range.lowerBound
            if let current = best {
                if start < current.start || (start == current.start && band.weight > current.weight) {
                    best = (band.id, start, band.weight)
                }
            } else {
                best = (band.id, start, band.weight)
            }
        }
        return best?.id
    }
}

/// The hunter's embers (2026-12-24, `spec-winter-forest.md` §2.19): so many
/// portions a fire, of whatever he roasts, in as many taps as the player likes.
/// What this fire has roasted stands on the walk's row, so a second tap or an
/// old button can never take more than the embers hold.
public enum CampfireMath {

    /// So much of one thing roasted at this fire.
    public struct Roasted: Equatable, Sendable {
        public let input: String
        public let count: Int

        public init(input: String, count: Int) {
            self.input = input
            self.count = count
        }
    }

    /// One button: a roast and how many units of it fit.
    public struct Choice: Equatable, Sendable {
        public let roast: CampfireRoastDTO
        public let count: Int
    }

    public static func total(_ roasted: [Roasted]) -> Int {
        roasted.reduce(0) { $0 + $1.count }
    }

    /// The portions the embers still hold.
    public static func left(_ roasted: [Roasted], fire: CampfireTuningDTO) -> Int {
        max(0, fire.roastMax - total(roasted))
    }

    /// The buttons: everything he roasts that the bag holds, each as many as
    /// the embers still take. Empty when there is nothing to roast or no embers.
    public static func choices(_ roasted: [Roasted], held: [String: Int], fire: CampfireTuningDTO) -> [Choice] {
        let left = left(roasted, fire: fire)
        return fire.roasts.compactMap { roast in
            let count = min(left, held[roast.input] ?? 0)
            return count > 0 ? Choice(roast: roast, count: count) : nil
        }
    }

    /// What a tap on a button roasts: the choice as it stands now, if the button
    /// still shows it — its count, and how much had been roasted before it. Nil
    /// for the second of a double tap, a button from before another roast, and a
    /// bag that moved: the caller redraws and takes nothing.
    public static func tap(input: String, shown: Int, before: Int, roasted: [Roasted], held: [String: Int],
                           fire: CampfireTuningDTO) -> Choice? {
        guard total(roasted) == before else { return nil }
        return choices(roasted, held: held, fire: fire).first { $0.roast.input == input && $0.count == shown }
    }

    /// `roasted` with one more tap in it, the newest last.
    public static func adding(_ count: Int, of input: String, to roasted: [Roasted]) -> [Roasted] {
        let before = roasted.first { $0.input == input }?.count ?? 0
        return roasted.filter { $0.input != input } + [Roasted(input: input, count: before + count)]
    }

    /// The walk row's open offer: `campfire`, then
    /// `campfire:food.raw_meat=2,food.potato=1` once something was roasted.
    public static func encode(_ roasted: [Roasted]) -> String {
        let kind = WinterMeeting.campfire.rawValue
        guard !roasted.isEmpty else { return kind }
        return kind + ":" + roasted.map { "\($0.input)=\($0.count)" }.joined(separator: ",")
    }

    public static func decode(_ raw: String?) -> [Roasted] {
        guard let raw, ForestWinter.offerKind(raw) == .campfire,
              let colon = raw.firstIndex(of: ":") else { return [] }
        return raw[raw.index(after: colon)...].split(separator: ",").compactMap { part in
            let pair = part.split(separator: "=")
            guard pair.count == 2, let count = Int(pair[1]), count > 0 else { return nil }
            return Roasted(input: String(pair[0]), count: count)
        }
    }
}

/// Every locale key winter prints. The validator requires exactly this list
/// while `tuning/exploration.json` carries a winter, and the bot renders
/// through the same names, so a key cannot be required and never printed
/// (`CLAUDE.md`). The screen that prints each is named beside it.
public enum WinterKeys {

    // The walk's step card (`ExplorationController.narrateOutcome`).

    /// The trip's winter lines (§3.2), each with the emoji the code prepends.
    public static let trips: [(key: String, icon: String)] = [
        ("exploration.winter.trip.1", "🧊"),
        ("exploration.winter.trip.2", "🧊")
    ]
    /// The silver find's winter lines (§3.3).
    public static let silver: [(key: String, icon: String)] = [
        ("exploration.winter.silver.1", "❄️"),
        ("exploration.winter.silver.2", "🌲")
    ]
    /// The fire (§3.4): the step's line, then the beast ahead or the hunter's
    /// «no deeper».
    public static let campfire = "exploration.winter.campfire"
    public static let campfireBeast = "exploration.winter.campfire.beast"
    public static let campfireNoBeast = "exploration.winter.campfire.no_beast"
    /// The sled (§3.5): the step's line.
    public static let sled = "exploration.winter.sled"

    // The meeting's own message under the step (`ExplorationController+Winter`).

    /// The hunter's offer (`%{n}` portions, by count), the line of what the
    /// embers still take (`%{n}`), and the line the message reads once the walk
    /// has moved on (also the stale tap's alert).
    public static let campfireOffer = "exploration.winter.campfire.offer"
    public static let campfireMore = "exploration.winter.campfire.more"
    /// A roast's own verb on its button and its line after the tap, by what
    /// goes into the fire: meat is fried, a potato is baked.
    public static func campfireButton(_ input: String) -> String { "exploration.winter.campfire.button.\(input)" }
    public static func campfireDone(_ input: String) -> String { "exploration.winter.campfire.done.\(input)" }
    public static let campfireLeft = "exploration.winter.campfire.left"
    /// The carter's call, the button's verb, the two endings, the message once
    /// passed by, and the stale tap's alert.
    public static let sledOffer = "exploration.winter.sled.offer"
    public static let sledButton = "exploration.winter.sled.button"
    public static let sledHelped = "exploration.winter.sled.helped"
    public static let sledEmptyPurse = "exploration.winter.sled.empty_purse"
    public static let sledPassed = "exploration.winter.sled.passed"
    public static let sledLeft = "exploration.winter.sled.left"

    // The 🏕 report's events row (`PassiveExpeditionService`).

    public static let passiveTrip = "exploration.winter.passive.trip"

    /// Every key above — what the validator requires in both locales, with
    /// each of the fire's roasts.
    public static func required(for winter: WinterTuningDTO) -> [String] {
        trips.map(\.key) + silver.map(\.key) + [
            campfire, campfireBeast, campfireNoBeast, sled,
            campfireOffer, campfireMore, campfireLeft,
            sledOffer, sledButton, sledHelped, sledEmptyPurse, sledPassed, sledLeft,
            passiveTrip
        ] + winter.campfire.roasts.flatMap { [campfireButton($0.input), campfireDone($0.input)] }
    }
}
