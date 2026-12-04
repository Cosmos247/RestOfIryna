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
    /// The light a carol pays: the caroler (on the host's answer or at 12:00)
    /// and the host (at once).
    public let carolerLight: Int
    public let hostLight: Int

    public init(startsAt: String, bowlInputs: [EventRewardItemDTO], bowlPortions: Int, windowDailyCarols: Int,
                carolerDailyCarols: Int, bonusHours: Double, kutiaItemId: String, carolerLight: Int, hostLight: Int) {
        self.startsAt = startsAt
        self.bowlInputs = bowlInputs
        self.bowlPortions = bowlPortions
        self.windowDailyCarols = windowDailyCarols
        self.carolerDailyCarols = carolerDailyCarols
        self.bonusHours = bonusHours
        self.kutiaItemId = kutiaItemId
        self.carolerLight = carolerLight
        self.hostLight = hostLight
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
    /// The chance of a tracks line under a step while the deer is ahead.
    public let trackChance: Double
    /// Tracks read «far» beyond this many km, «near» from 2 to it, «close» at 1.
    public let farBeyond: Int
    /// The light a bow pays.
    public let bowLight: Int
    /// The antler a shot gives, and what the stranger of the sled pays for it.
    public let antlerItemId: String
    public let antlerPrice: Int

    public init(startsAt: String, minKm: Int, minTopKm: Int, trackChance: Double, farBeyond: Int, bowLight: Int,
                antlerItemId: String, antlerPrice: Int) {
        self.startsAt = startsAt
        self.minKm = minKm
        self.minTopKm = minTopKm
        self.trackChance = trackChance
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
    /// Left standing («🚶 Піти»), or its choice was walked past.
    case left
    /// The fight was lost or fled: gone till 12:00.
    case lost
}

public enum DeerMath {
    /// The range a day's km is drawn from: `minKm` … max(`minTopKm`, deepest).
    public static func kmRange(deepestKm: Int, deer: EventDeerDTO) -> ClosedRange<Int> {
        deer.minKm...max(deer.minTopKm, max(deer.minKm, deepestKm))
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
    public static func bonus(capacity: Int, hours: Double, hourSeconds: Double, fillSeconds: Double) -> Int {
        PlotLevels.grown(quantity: capacity, elapsed: hours * hourSeconds, fill: fillSeconds)
    }
}
