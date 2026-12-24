//
//  EventCarolsDeer.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  Part 2 of the 2026 Christmas event (`content/spec/event-christmas-2026-part2.md`):
//  the carolers' and the wondrous deer's blocks in `events.json`, and the deer's
//  small maths — its km for a day and the tracks a step reads. The when and the
//  how-much are data, so `/reload` can move them; the words are Lingo.
//

import Foundation

/// `events.json` → an event's `carols`. Optional: a holiday without carols has none.
public struct EventCarolsDTO: Codable, Sendable, Equatable {
    /// When the star is lit and the windows may be lit (ISO 8601 with an offset).
    public let startsAt: String
    /// What a window's bowl takes, from the bag and the warehouse.
    public let bowlInputs: [EventRewardItemDTO]
    /// The kutia a bowl holds — one a carol.
    public let bowlPortions: Int
    /// Carols a window takes in a game day.
    public let windowDailyCarols: Int
    /// Carols a caroler makes in a game day.
    public let carolerDailyCarols: Int
    /// The hours of a plot's production a carol adds above its capacity.
    public let bonusHours: Double
    /// The dish a carol pays the caroler (`food.kutia`).
    public let kutiaItemId: String
    /// The light a carol pays, both at once: the caroler (with the kutia —
    /// on the host's answer or at 12:00 until 2026-12-20) and the host.
    public let carolerLight: Int
    public let hostLight: Int
    /// The caroler's road each way, in seconds — the same with the Rysak or the
    /// wagon (2026-12-06, the owner: 30, «з колядкою час летить»).
    public let roadSeconds: Int

    public init(startsAt: String, bowlInputs: [EventRewardItemDTO], bowlPortions: Int, windowDailyCarols: Int,
                carolerDailyCarols: Int, bonusHours: Double, kutiaItemId: String, carolerLight: Int, hostLight: Int,
                roadSeconds: Int) {
        self.startsAt = startsAt
        self.bowlInputs = bowlInputs
        self.bowlPortions = bowlPortions
        self.windowDailyCarols = windowDailyCarols
        self.carolerDailyCarols = carolerDailyCarols
        self.bonusHours = bonusHours
        self.kutiaItemId = kutiaItemId
        self.carolerLight = carolerLight
        self.hostLight = hostLight
        self.roadSeconds = roadSeconds
    }
}

/// `events.json` → an event's `deer`. Optional.
public struct EventDeerDTO: Codable, Sendable, Equatable {
    /// When the deer first comes (ISO 8601 with an offset).
    public let startsAt: String
    /// A day's km is drawn from `minKm` to the deepest km the player has
    /// banked, and at least to `minTopKm`.
    public let minKm: Int
    public let minTopKm: Int
    /// The deepest a day's km is drawn (2026-12-21, the owner: «обмежити
    /// максимальну дальність 20 км»); nil draws to the deepest banked.
    public let maxTopKm: Int?
    /// The chance of a tracks line under a step while the deer is ahead — of the
    /// steps without a fight, the only ones that are drawn (2026-12-24).
    public let trackChance: Double
    /// The share of a day's active walks the deer is out on, from the second
    /// walk on — the first walk after 12:00 never meets it (2026-12-06, the
    /// owner: «не в перший похід та 1 з 10 походів»; 1 in 8, then 1 in 5 on
    /// 2026-12-21: «1 до 5, якщо гравець ще не бачив оленя»).
    public let walkChance: Double
    /// The share once the player has left the deer standing that day (2026-12-21,
    /// the owner: «1 до 2, якщо гравець вже проходив повз оленя»); nil reads
    /// `walkChance`.
    public let leftWalkChance: Double?
    /// Tracks read «far» beyond this many km, «near» from 2 to it, «close» at 1.
    public let farBeyond: Int
    /// The light a bow pays.
    public let bowLight: Int
    /// The antler a shot gives, and what the stranger of the sled pays for it.
    public let antlerItemId: String
    public let antlerPrice: Int

    public init(startsAt: String, minKm: Int, minTopKm: Int, trackChance: Double, walkChance: Double, farBeyond: Int,
                bowLight: Int, antlerItemId: String, antlerPrice: Int, maxTopKm: Int? = nil, leftWalkChance: Double? = nil) {
        self.startsAt = startsAt
        self.minKm = minKm
        self.minTopKm = minTopKm
        self.maxTopKm = maxTopKm
        self.leftWalkChance = leftWalkChance
        self.trackChance = trackChance
        self.walkChance = walkChance
        self.farBeyond = farBeyond
        self.bowLight = bowLight
        self.antlerItemId = antlerItemId
        self.antlerPrice = antlerPrice
    }
}

/// What a step's tracks say about the deer ahead.
public enum DeerTrack: String, Sendable, CaseIterable {
    case far, near, close
}

/// How a deer's day ended (`event_deer.outcome`): nil while it is still out.
public enum DeerOutcome: String, Sendable, CaseIterable {
    /// Bowed to — the light paid.
    case bowed
    /// Shot — the antler taken; the deer never comes again this holiday.
    case shot
    /// Left standing («🚶 Піти»), or its choice was walked past. Since
    /// 2026-12-21 (the owner) NOT the day's end: the deer stays out on the same
    /// km for the rest of the game day — a new km at 12:00 as ever — and one
    /// walk never meets it twice (`ExplorationState.deerDay`).
    case left
    /// The fight was lost or fled: gone till 12:00. No longer written since the
    /// deer is met without a fight (2026-12-06); kept so a row from before
    /// still reads.
    case lost

    /// Whether the outcome ends the deer's day: every one but `left`
    /// (2026-12-21), after which the deer stays out on its km until 12:00.
    public var endsDay: Bool { self != .left }
}

public enum DeerMath {
    /// The range a day's km is drawn from: `minKm` … max(`minTopKm`, deepest),
    /// the top capped at `maxTopKm` (20 since 2026-12-21).
    public static func kmRange(deepestKm: Int, deer: EventDeerDTO) -> ClosedRange<Int> {
        let top = max(deer.minTopKm, max(deer.minKm, deepestKm))
        return deer.minKm...max(deer.minKm, deer.maxTopKm.map { min(top, $0) } ?? top)
    }

    /// The share of walks the deer is out on today: `leftWalkChance` once it was
    /// left standing (2026-12-21), else `walkChance`.
    public static func walkChance(leftToday: Bool, deer: EventDeerDTO) -> Double {
        leftToday ? (deer.leftWalkChance ?? deer.walkChance) : deer.walkChance
    }

    /// Whether the deer is out on one active walk (2026-12-06): never on the
    /// game day's first, then on `chance` of them — read off the walk's own id,
    /// so the tracks and the meeting of one walk always agree and nothing is
    /// stored for it.
    public static func isOut(walkId: UUID, firstWalkOfDay: Bool, chance: Double) -> Bool {
        guard !firstWalkOfDay else { return false }
        return unit(walkId) < chance
    }

    /// A walk's id as a number in 0..<1: the top 53 bits of its first 8 bytes.
    static func unit(_ id: UUID) -> Double {
        let b = id.uuid
        let bytes = [b.0, b.1, b.2, b.3, b.4, b.5, b.6, b.7]
        let value = bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        return Double(value >> 11) / Double(UInt64(1) << 53)
    }

    /// The tracks a step on `km` reads of a deer on `deerKm` — nil when the
    /// deer is not ahead.
    public static func track(km: Int, deerKm: Int, deer: EventDeerDTO) -> DeerTrack? {
        let distance = deerKm - km
        guard distance >= 1 else { return nil }
        if distance == 1 { return .close }
        return distance > deer.farBeyond ? .far : .near
    }
}

/// A plot's carol bonus: `hours` of its production — `hourSeconds` a game
/// hour, a full of `capacity` filling in `fillSeconds` — by the arithmetic a
/// plot grows by (`PlotLevels.grown`), so «+2 hours» is what two hours grow.
public enum CarolMath {
    /// Lit windows on one page of the palace's list (2026-12-24, the owner).
    public static let windowsPerPage = 10

    /// Whether a host may light the window now (2026-12-24, the owner: never a
    /// second time in a day): the bowl is empty and the window has not had its
    /// day's carols. A bowl holds a day's carolers, so that is one lighting a
    /// game day at most, whatever was left in the bowl at 12:00.
    public static func canLight(portions: Int, carolsToday: Int, dailyCarols: Int) -> Bool {
        portions <= 0 && carolsToday < dailyCarols
    }

    /// « · 🎶 +8» after a stream's count — the carols' bonus standing above the
    /// plot's own, on its card and in the list of plots alike (the list since
    /// 2026-12-24: a player whose plots held three carols saw nothing there).
    /// Empty without one.
    public static func bonusMark(_ amount: Int) -> String {
        amount > 0 ? " · 🎶 +\(amount)" : ""
    }

    public static func bonus(capacity: Int, hours: Double, hourSeconds: Double, fillSeconds: Double) -> Int {
        PlotLevels.grown(quantity: capacity, elapsed: hours * hourSeconds, fill: fillSeconds)
    }
}
