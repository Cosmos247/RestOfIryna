//
//  HealingMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.11.2026.
//
//  Resting at the estate, as arithmetic: what a rest pays, how far the rest
//  clock moves for it, and how long is left until the pool is full.
//  `HealingService.tick` writes with it and the profile's «відновиться за N хв»
//  reads it, so the timer and the regen are one sum (2026-11-22, the players'
//  ask, the owner's picks).
//
//  **The clock moves by what was PAID.** A rest pays whole HP:
//  `floor(maxHp · regenPerMinute · minutes)`. Until 2026-11-22 every paying
//  tick then reset the clock to now and threw the fraction away, and a tick
//  runs on every tap and on the watchman's minute — so the more a player did at
//  the estate, the slower they healed. A warrior with 194 HP healing from 52
//  needed 7 min 19 s by the formula, 7½–8½ min left alone (by when the sweep
//  fell), 11 min 50 s tapping every five seconds and 14 min 12 s — 1.94 times —
//  every three; a timer computed from the formula would have lied to exactly
//  the players looking at it. Now the clock advances by the time the
//  paid HP cost and the remainder carries, so any rhythm of taps fills the pool
//  at the formula's moment.
//
//  Two cases still move the clock to now: a rest that tops the pool out (the
//  caller pins a full pool's clock anyway) and one longer than
//  `maxIdleMinutes`, whose excess is meant to be lost.
//
import Foundation

public enum HealingMath {

    /// What a rest of `elapsedSeconds` pays to a pool of `hp` / `maxHp`.
    public struct Rest: Equatable, Sendable {
        /// The HP the pool gains, already clamped to the maximum.
        public let restored: Int
        /// How far the rest clock moves, in seconds: the time the paid HP cost,
        /// or the whole elapsed time when the pool filled or the cap cut in.
        /// Zero when nothing was paid — the clock keeps running from where it was.
        public let clockAdvance: Double
    }

    /// A paying rest is at least one whole HP; a tiny epsilon keeps a clock
    /// that landed exactly on a boundary from flooring to the HP below it.
    private static let epsilon = 1e-9

    public static func rest(hp: Int, maxHp: Int, regenPerMinute: Double, maxIdleMinutes: Double,
                            elapsedSeconds: Double) -> Rest {
        let perMinute = Double(maxHp) * regenPerMinute
        guard hp < maxHp, perMinute > 0, elapsedSeconds > 0 else { return Rest(restored: 0, clockAdvance: 0) }
        let capped = elapsedSeconds > maxIdleMinutes * 60
        let minutes = Swift.min(maxIdleMinutes, elapsedSeconds / 60)
        let earned = Int((perMinute * minutes + epsilon).rounded(.down))
        guard earned > 0 else { return Rest(restored: 0, clockAdvance: 0) }
        let missing = maxHp - hp
        if earned >= missing || capped {
            return Rest(restored: Swift.min(earned, missing), clockAdvance: elapsedSeconds)
        }
        return Rest(restored: earned, clockAdvance: Double(earned) / perMinute * 60)
    }

    /// Seconds until the pool is full, counted from a clock that has already run
    /// `elapsedSeconds` unpaid; nil when it is full or nothing heals it. The
    /// moment is the one `rest` pays the last HP at — the screen shows when the
    /// regen arrives, not an estimate beside it.
    public static func secondsToFull(hp: Int, maxHp: Int, regenPerMinute: Double,
                                     elapsedSeconds: Double) -> Double? {
        let perMinute = Double(maxHp) * regenPerMinute
        guard hp < maxHp, perMinute > 0 else { return nil }
        let needed = Double(maxHp - hp) / perMinute * 60
        return Swift.max(0, needed - Swift.max(0, elapsedSeconds))
    }

    /// The profile's minutes (2026-11-22, the owner: no seconds): rounded UP,
    /// so a player who comes back when told finds the pool full — 7 min 20 s
    /// reads 8, the last seconds read 1.
    public static func minutesToFull(seconds: Double) -> Int {
        Swift.max(1, Int((seconds / 60 - epsilon).rounded(.up)))
    }
}
