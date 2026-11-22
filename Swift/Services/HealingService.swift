//
//  HealingService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.04.2026.
//
//  Lazy passive HP regeneration while the player is at the estate — and
//  nowhere else. Computed on interaction rather than by a background tick:
//  `tick` is called from `RouterStore.process` before every controller
//  dispatch, so the user always sees up-to-date HP in profile / status cards.
//
//  **Resting is a PLACE, not a pause between fights** (2026-09-10). Three
//  states suspend it and `canRest` names all three: an `ExplorationState` row
//  (the governor is in the forest), a `TravelState` row (on the road), and
//  `location == capital` (in town). Only the first was ever checked, so a
//  player healed through the whole walk to the capital and the whole stay
//  there — the manor's bed working from anywhere in the kingdom.
//
//  The road needs its own check rather than falling out of the other two:
//  `location` is not flipped until arrival, so someone walking to the capital
//  still reads as being at the estate. The caller queries the rows and passes
//  the answer, which is what keeps `tick` free of DB round-trips of its own.
//
//  Because the tick only runs on an interaction, the two ends of an
//  expedition are stamped explicitly instead: `suspendResting` when one
//  begins and `beginResting` when the player lands back home (walked back,
//  died, a passive report delivered by the scheduler, a travel arrival). A
//  passive run is exactly the case where the player taps nothing from
//  departure to return, so without those two stamps the clock would both
//  bank the whole run as idle time and then start counting only from the
//  first tap after coming home.
//
//  At max HP the clock is pinned to `now` on every tick — without that, if
//  the player took damage hours after reaching full HP, we'd mistakenly
//  credit them for the full idle window. Below it, a paying tick moves the
//  clock by the time the paid HP cost — to now only when it fills the pool or
//  passes the cap (2026-11-22, `HealingMath`): the fraction carries, so tapping
//  no longer slows the rest, and the profile's «відновиться за N хв» is the
//  same sum.
//

import Fluent
import Foundation

public enum HealingService {
    // `tuning/vigor.json` → `healing`. Resting lives in the vigor table on
    // purpose: HP regen and vigor regen are one recovery model, and splitting
    // them across two files is how the two halves drift apart.

    /// Fraction of `maxHp` restored per minute of eligible idle time.
    public static var regenPerMinute: Double { Catalogs.current.tuningVigor.healing.regenPerMinute }

    /// Cap on elapsed time credited in a single tick, to keep long-offline
    /// players from instantly topping up on their next hello.
    public static var maxIdleMinutes: Double { Catalogs.current.tuningVigor.healing.maxIdleMinutes }

    /// Start the rest clock now, unless it is already running. Call it at the
    /// moment the player lands back at the estate — a passive expedition
    /// finishing in the background, a travel arrival, walking home, dying.
    ///
    /// `tick` clears the clock for as long as the player is anywhere but the
    /// estate, and it only runs on interaction: without this the stretch
    /// between coming home and the player's next tap heals nothing, because
    /// that tap merely primes a nil clock. Priming only when the clock is nil
    /// is what makes it safe to call from anywhere — a running clock keeps its
    /// accrued time instead of being reset to zero.
    ///
    /// Returns true when it actually started the clock.
    @discardableResult
    public static func beginResting(_ user: User, on db: any Database) async throws -> Bool {
        guard user.lastHpTickAt == nil else { return false }
        user.lastHpTickAt = Date()
        try await user.saveAndCache(in: db)
        return true
    }

    /// Stop the rest clock. Call it when an expedition begins, so the stretch
    /// spent out on the trail cannot be credited later.
    ///
    /// `tick` does the same thing, but only on an interaction — and a passive
    /// expedition is precisely the case where the player taps nothing between
    /// leaving and coming back, which would leave the pre-departure stamp
    /// standing and refund the whole run's damage on their next tap.
    @discardableResult
    public static func suspendResting(_ user: User, on db: any Database) async throws -> Bool {
        guard user.lastHpTickAt != nil else { return false }
        user.lastHpTickAt = nil
        try await user.saveAndCache(in: db)
        return true
    }

    /// Whether the rest clock may run for this player right now.
    ///
    /// The estate is the only place that heals: not the wilderness, not the
    /// road, not the capital. Both flags are queried by the caller — the
    /// dispatcher already looks the rows up, and a sweep looks them up once
    /// for everybody — so this stays a pure decision with the rule in one
    /// readable line.
    public static func canRest(_ user: User, inExpedition: Bool, onTheRoad: Bool) -> Bool {
        guard inExpedition == false, onTheRoad == false else { return false }
        return user.location != TravelDestination.capital.rawValue
    }

    /// Apply idle-time HP regen. Writes the user back (via `saveAndCache`)
    /// whenever a field is touched, and notes a regen that reaches the maximum
    /// in `RestedToFull` for the watchman to announce. Returns amount of HP
    /// restored (0 if the player is away from the estate, already full, or not
    /// enough minutes have elapsed to round to a whole HP).
    ///
    /// `canRest` — the answer from the helper above. False clears the clock
    /// rather than merely skipping the credit, so idle time banked before the
    /// player left the manor cannot be spent on the way back.
    @discardableResult
    public static func tick(_ user: User, canRest: Bool, on db: any Database) async throws -> Int {
        let now = Date()

        // Away from the manor — clear the clock so banked idle time from
        // before leaving can't leak through.
        if canRest == false {
            if user.lastHpTickAt != nil {
                user.lastHpTickAt = nil
                try await user.saveAndCache(in: db)
            }
            return 0
        }

        // Full HP — pin the clock to `now` to prevent banked regen piling
        // up against future damage.
        if user.hp >= user.effectiveMaxHp {
            user.lastHpTickAt = now
            try await user.saveAndCache(in: db)
            return 0
        }

        // First damaged observation — prime the clock, no regen yet.
        guard let last = user.lastHpTickAt else {
            user.lastHpTickAt = now
            try await user.saveAndCache(in: db)
            return 0
        }

        // `HealingMath` pays whole HP and moves the clock by what they cost, so
        // the remainder carries to the next tick (2026-11-22): resetting it to
        // now on every tap healed a busy player up to nearly twice as slowly,
        // and the profile's timer reads the same sum.
        let rest = HealingMath.rest(hp: user.hp, maxHp: user.effectiveMaxHp, regenPerMinute: regenPerMinute,
                                    maxIdleMinutes: maxIdleMinutes, elapsedSeconds: now.timeIntervalSince(last))
        let restored = rest.restored

        // Too few seconds for a whole HP — keep the clock where it is so the
        // partial time isn't lost.
        guard restored > 0 else { return 0 }

        user.hp = min(user.effectiveMaxHp, user.hp + restored)
        // The advance is the whole elapsed time when the rest filled the pool or
        // passed the cap — the clock lands on now — and what the HP cost
        // otherwise. One rule, `HealingMath`'s, so nothing here decides it again.
        user.lastHpTickAt = last.addingTimeInterval(rest.clockAdvance)
        try await user.saveAndCache(in: db)
        // A rest that topped out is news whichever call computed it — the
        // watchman's sweep or the player's own tap — so the fact is recorded
        // here, where every fill happens, and the watchman announces it.
        if user.hp >= user.effectiveMaxHp, let id = user.id {
            await RestedToFull.shared.note(id)
        }
        return restored
    }
}

extension HealingService {
    /// Seconds until the rest fills the pool, for the profile's «відновиться за
    /// N хв» (2026-11-22, the players' ask); nil when the pool is full or the
    /// player is anywhere but the estate (the owner: nothing is shown away).
    /// Read after the dispatcher's `tick`, so the clock is primed and current;
    /// `HealingMath` is the arithmetic `tick` pays with.
    public static func secondsToFull(_ user: User, canRest: Bool, now: Date = Date()) -> Double? {
        guard canRest else { return nil }
        let elapsed = user.lastHpTickAt.map { now.timeIntervalSince($0) } ?? 0
        return HealingMath.secondsToFull(hp: user.hp, maxHp: user.effectiveMaxHp,
                                         regenPerMinute: regenPerMinute, elapsedSeconds: elapsed)
    }
}

/// The players whose rest at the estate topped out since the watchman last
/// asked (2026-10-08).
///
/// `HealingService.tick` runs before every dispatch, so a player who taps
/// around the estate while healing usually crosses the maximum on a tap of
/// their own — and «Ви повністю відпочили» used to come only from a fill the
/// watchman's sweep made itself, on the theory that a player who fills up
/// while tapping is looking at the number. Most estate screens show no HP; a
/// public-test player rested 21 → 95 and reported that nothing came. So the
/// tick notes every fill here and `RestNotificationService` announces them.
///
/// In memory on purpose: a restart forgets at most one sweep's fills, which
/// costs a notice, never a wrong one. A fill by food never passes through the
/// tick's regen, so it is never noted — it is not a rest.
public actor RestedToFull {
    public static let shared = RestedToFull()

    private var fills: Set<UUID> = []

    public func note(_ userId: UUID) {
        fills.insert(userId)
    }

    /// Every fill noted since the last call, cleared.
    public func takeAll() -> Set<UUID> {
        defer { fills.removeAll() }
        return fills
    }

    /// One player's fill, cleared. True when there was one.
    public func take(_ userId: UUID) -> Bool {
        fills.remove(userId) != nil
    }
}
