//
//  TripStreakTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  No third trip in a row (the owner, 2026-12-19). The rule is three small
//  functions; the walk below composes them exactly as `ExplorationService.
//  rollStep` and its two callers do — the trip is the last bucket, the roll's
//  ceiling stops short of it after the cap, the count moves on the outcome — and
//  rolls a million steps of the shipped fresh-ground row to prove that two come
//  and three never do.
//

import XCTest
import ROIContent
import ROISim

final class TripStreakTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shippedExploration() throws -> ExplorationTuningDTO {
        try XCTUnwrap(ContentLoader.load(from: Self.contentRoot).tuning?.exploration)
    }

    // MARK: - The rule

    func testTheCapAllowsTwoAndRefusesTheThird() {
        XCTAssertTrue(TripStreak.allows(after: 0, cap: 2))
        XCTAssertTrue(TripStreak.allows(after: 1, cap: 2))
        XCTAssertFalse(TripStreak.allows(after: 2, cap: 2))
        XCTAssertFalse(TripStreak.allows(after: 3, cap: 2), "a count past the cap (an older row) refuses too")
    }

    func testNoCapIsNoLimit() {
        XCTAssertTrue(TripStreak.allows(after: 10, cap: nil))
    }

    func testTheCountGrowsOnATripAndEndsOnAnythingElse() {
        XCTAssertEqual(TripStreak.next(0, tripped: true), 1)
        XCTAssertEqual(TripStreak.next(1, tripped: true), 2)
        XCTAssertEqual(TripStreak.next(2, tripped: false), 0)
        XCTAssertEqual(TripStreak.next(-3, tripped: true), 1, "a corrupt count starts again from none")
    }

    /// The trip is the last bucket: refused, the roll stops where it begins.
    func testTheCeilingStopsShortOfTheTripOnlyWhenRefused() {
        XCTAssertEqual(TripStreak.rollCeiling(total: 100, beforeTrip: 95, tripAllowed: true), 100)
        XCTAssertEqual(TripStreak.rollCeiling(total: 100, beforeTrip: 95, tripAllowed: false), 95)
        XCTAssertEqual(TripStreak.rollCeiling(total: 100, beforeTrip: -1, tripAllowed: false), 0,
                       "never a negative range — the caller answers a quiet step")
    }

    // MARK: - The shipped number

    /// The owner's word: «2 можливо, але 3 вже забагато».
    func testTheShippedCapIsTwo() throws {
        XCTAssertEqual(try shippedExploration().tripMaxInARow, 2)
    }

    // MARK: - A walk, composed as the game composes it

    /// A million steps on the shipped fresh-ground row with the shipped cap: two
    /// in a row happen, three never do, and the trip keeps nearly its whole
    /// share (the steps it gives up are only those right after a pair).
    func testAMillionStepsNeverRollThreeInARow() throws {
        let exploration = try shippedExploration()
        let row = try XCTUnwrap(exploration.weightTiers.first { $0.priorVisits == 0 })
        XCTAssertGreaterThan(row.trip, 0, "the fresh row must carry a trip for this to prove anything")
        let total = exploration.eventWeightTotal
        let beforeTrip = total - row.trip

        var rng = SplitMix64(seed: 20261219)
        var streak = 0, longest = 0, pairs = 0, trips = 0
        let steps = 1_000_000
        for _ in 0..<steps {
            let ceiling = TripStreak.rollCeiling(
                total: total, beforeTrip: beforeTrip,
                tripAllowed: TripStreak.allows(after: streak, cap: exploration.tripMaxInARow))
            let roll = Int.random(in: 0..<ceiling, using: &rng)
            let tripped = roll >= beforeTrip
            streak = TripStreak.next(streak, tripped: tripped)
            if tripped { trips += 1 }
            if streak == 2 { pairs += 1 }
            longest = max(longest, streak)
        }
        XCTAssertEqual(longest, 2)
        XCTAssertGreaterThan(pairs, 0)
        let share = Double(trips) / Double(steps)
        XCTAssertEqual(share, Double(row.trip) / Double(total), accuracy: 0.002)
    }

    /// The negative: the same walk without the cap meets three — so the test
    /// above passes because of the rule, not because three are too rare to see.
    func testWithoutTheCapThreeDoCome() throws {
        let exploration = try shippedExploration()
        let row = try XCTUnwrap(exploration.weightTiers.first { $0.priorVisits == 0 })
        let total = exploration.eventWeightTotal
        let beforeTrip = total - row.trip

        var rng = SplitMix64(seed: 20261219)
        var streak = 0, longest = 0
        for _ in 0..<1_000_000 {
            let ceiling = TripStreak.rollCeiling(
                total: total, beforeTrip: beforeTrip,
                tripAllowed: TripStreak.allows(after: streak, cap: nil))
            let tripped = Int.random(in: 0..<ceiling, using: &rng) >= beforeTrip
            streak = TripStreak.next(streak, tripped: tripped)
            longest = max(longest, streak)
        }
        XCTAssertGreaterThanOrEqual(longest, 3)
    }
}
