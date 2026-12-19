//
//  TripStreak.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  No third trip in a row (the owner, 2026-12-19: «Треба заборонити 3 поспіль.
//  2 можливо, але 3 вже забагато»). The root — in winter the ice — is rolled
//  afresh on every step, so before this nothing stopped a run of three or four.
//  `tuning/exploration.json` → `tripMaxInARow` is the cap; a step that follows
//  that many trips rolls among the OTHER buckets only, so the trip's share goes
//  to them in proportion and nothing else changes its odds against the rest.
//
//  The active walk keeps the count on its row (`exploration_state.trip_streak`),
//  the 🏕 run in its running report: both ask this one rule, and a new way to
//  walk must carry a count of its own and ask it too.
//

import Foundation

public enum TripStreak {

    /// Whether a step may roll the trip after `streak` trips straight before it.
    /// A nil cap is no cap — a bundle that predates the knob.
    public static func allows(after streak: Int, cap: Int?) -> Bool {
        guard let cap else { return true }
        return streak < cap
    }

    /// The count a step leaves behind: one more after a trip, none after anything
    /// else — a fight, a find, a quiet step, a meeting.
    public static func next(_ streak: Int, tripped: Bool) -> Int {
        tripped ? Swift.max(0, streak) + 1 : 0
    }

    /// The top of the step's roll. The trip is the LAST bucket of
    /// `ExplorationService.rollStep`, so rolling below the sum of the buckets in
    /// front of it leaves the trip out and keeps every other bucket's share of
    /// the rest. Allowed, the whole range as before.
    public static func rollCeiling(total: Int, beforeTrip: Int, tripAllowed: Bool) -> Int {
        tripAllowed ? total : Swift.max(0, beforeTrip)
    }
}
