//
//  ForestMix.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  Whom a km of the forest brings, and how often each of them (2026-12-29, the
//  owner: a beast has a first km and no last one; `spec-bestiary.md` §18).
//  Until then a km held only the one or two beasts whose band it lies in — km
//  20 the bison alone.
//
//  - The LOCALS are who answers for the km by `ForestHorizon.covers`: their own
//    band, or past the horizon the two marked beasts.
//  - The beasts BEHIND are those whose band ended before it. Each has
//    `roaming.each` of the meetings, together never more than `roaming.most`.
//  - The locals share what is left by their weights, as they share everything
//    where nobody is behind.
//
//  WHETHER a step brings a beast is not asked here: that is the step's own roll
//  (`tuning/exploration.json` → `weightTiers`, `passive.weights`).
//
//  A km without locals brings nobody, whoever is behind it: a hole in the bands
//  stays the hole the validator reports (`enemy.depth_gap`), instead of a
//  stretch where only vipers live.
//
//  One function, here, for the game's pick, the opening's ledger and the
//  printed table — the reason `ForestHorizon` is one function too.
//

import Foundation

public enum ForestMix {

    /// What the mix asks of a creature. A `0...0` band never spawns: the
    /// training dummy and the registration dog are neither local nor behind.
    public struct Beast: Sendable, Equatable {
        public let band: ClosedRange<Int>
        public let beyondHorizon: Bool
        public let weight: Double

        public init(band: ClosedRange<Int>, beyondHorizon: Bool, weight: Double) {
            self.band = band
            self.beyondHorizon = beyondHorizon
            self.weight = max(0, weight)
        }

        var spawns: Bool { band != 0...0 }
    }

    /// Whether `beast` lives at `km` — by its band, or past the horizon by its mark.
    public static func isLocal(_ beast: Beast, km: Int, horizon: Int?) -> Bool {
        beast.spawns && ForestHorizon.covers(beast.band, beyondHorizon: beast.beyondHorizon, km: km, horizon: horizon)
    }

    /// Whether the player has left the ground of `beast` behind.
    public static func isBehind(_ beast: Beast, km: Int, horizon: Int?) -> Bool {
        beast.spawns && beast.band.upperBound < km && !isLocal(beast, km: km, horizon: horizon)
    }

    /// The weight of every beast at `km`, in the order given: 0 is not met there.
    ///
    /// Where nobody is behind — or `each` is 0 — these are the locals' own
    /// weights, untouched, so the same roll picks the same beast it always did.
    /// Otherwise they are shares that sum to 1.
    public static func weights(of beasts: [Beast], km: Int, horizon: Int?, roaming: RoamingTuningDTO) -> [Double] {
        let locals = beasts.map { isLocal($0, km: km, horizon: horizon) ? $0.weight : 0 }
        let total = locals.reduce(0, +)
        let behind = beasts.map { isBehind($0, km: km, horizon: horizon) }
        let count = behind.count { $0 }
        // `total` 0 is a km without locals, or one whose every local is weighted
        // 0, which the validator refuses: both are left as they were.
        guard total > 0, count > 0, roaming.each > 0 else { return locals }
        let together = min(roaming.most, roaming.each * Double(count))
        return zip(locals, behind).map { $1 ? together / Double(count) : $0 / total * (1 - together) }
    }
}
