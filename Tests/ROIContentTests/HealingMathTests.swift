//
//  HealingMathTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.11.2026.
//
//  Resting at the estate (2026-11-22): the regen pays at the formula's rate
//  however often it is asked, and the profile's timer names the moment it
//  fills. The sample is the owner's: a level-12 warrior, 194 HP, home at 52,
//  10% of the pool a minute.
//

import XCTest
@testable import ROISim

final class HealingMathTests: XCTestCase {

    private let rate = 0.1, cap = 1440.0

    /// Ticks every `step` seconds the way `HealingService.tick` does — the clock
    /// moves by `clockAdvance` — and returns the second the pool fills at.
    private func fillTime(maxHp: Int, from hp: Int, step: Double) -> Double {
        var hp = hp, clock = 0.0, now = 0.0
        while hp < maxHp {
            now += step
            let rest = HealingMath.rest(hp: hp, maxHp: maxHp, regenPerMinute: rate,
                                        maxIdleMinutes: cap, elapsedSeconds: now - clock)
            hp += rest.restored
            clock += rest.clockAdvance
            XCTAssertLessThan(now, 3600, "never fills")
            if now >= 3600 { break }
        }
        return now
    }

    /// 142 HP at 19.4 a minute is 439.2 s. Every rhythm of taps lands within one
    /// step of it — the old reset-to-now took 450 s left alone and 710 s at a
    /// tap every five seconds.
    func testAnyRhythmOfTapsFillsAtTheFormulasMoment() {
        for step in [1.0, 5.0, 10.0, 60.0] {
            let filled = fillTime(maxHp: 194, from: 52, step: step)
            XCTAssertGreaterThanOrEqual(filled, 439.1, "step \(step)")
            XCTAssertLessThanOrEqual(filled, 439.2 + step, "step \(step)")
        }
    }

    func testAPartialRestCarriesItsRemainder() {
        // 5 s at 19.4 HP a minute earns 1.62 HP: one is paid, and the clock
        // moves by the 3.09 s that one cost, not by the whole 5.
        let rest = HealingMath.rest(hp: 52, maxHp: 194, regenPerMinute: rate, maxIdleMinutes: cap, elapsedSeconds: 5)
        XCTAssertEqual(rest.restored, 1)
        XCTAssertEqual(rest.clockAdvance, 60 / 19.4, accuracy: 1e-9)
    }

    func testTooShortARestPaysNothingAndKeepsTheClock() {
        let rest = HealingMath.rest(hp: 52, maxHp: 194, regenPerMinute: rate, maxIdleMinutes: cap, elapsedSeconds: 2)
        XCTAssertEqual(rest, HealingMath.Rest(restored: 0, clockAdvance: 0))
    }

    func testTheLastRestIsClampedAndTakesTheWholeTime() {
        let rest = HealingMath.rest(hp: 190, maxHp: 194, regenPerMinute: rate, maxIdleMinutes: cap, elapsedSeconds: 60)
        XCTAssertEqual(rest, HealingMath.Rest(restored: 4, clockAdvance: 60))
    }

    func testARestPastTheCapLosesTheExcess() {
        // A cap of one minute: three minutes away pay one minute and spend all three.
        let rest = HealingMath.rest(hp: 0, maxHp: 1000, regenPerMinute: 0.01, maxIdleMinutes: 1, elapsedSeconds: 180)
        XCTAssertEqual(rest, HealingMath.Rest(restored: 10, clockAdvance: 180))
    }

    func testTheTimerNamesTheMomentTheRestFills() {
        let seconds = HealingMath.secondsToFull(hp: 52, maxHp: 194, regenPerMinute: rate, elapsedSeconds: 0)
        XCTAssertEqual(seconds ?? -1, 142 / 19.4 * 60, accuracy: 1e-9)
        XCTAssertEqual(fillTime(maxHp: 194, from: 52, step: 0.5), seconds ?? -1, accuracy: 0.5)
        // Three minutes into the rest the timer has moved by three minutes.
        let later = HealingMath.secondsToFull(hp: 52, maxHp: 194, regenPerMinute: rate, elapsedSeconds: 180)
        XCTAssertEqual((seconds ?? 0) - (later ?? 0), 180, accuracy: 1e-9)
    }

    func testAFullOrUnhealablePoolHasNoTimer() {
        XCTAssertNil(HealingMath.secondsToFull(hp: 194, maxHp: 194, regenPerMinute: rate, elapsedSeconds: 0))
        XCTAssertNil(HealingMath.secondsToFull(hp: 52, maxHp: 194, regenPerMinute: 0, elapsedSeconds: 0))
    }

    /// The owner's minutes: rounded up, never zero.
    func testMinutesRoundUp() {
        XCTAssertEqual(HealingMath.minutesToFull(seconds: 439.2), 8)
        XCTAssertEqual(HealingMath.minutesToFull(seconds: 420), 7)
        XCTAssertEqual(HealingMath.minutesToFull(seconds: 3), 1)
        XCTAssertEqual(HealingMath.minutesToFull(seconds: 0), 1)
    }
}
