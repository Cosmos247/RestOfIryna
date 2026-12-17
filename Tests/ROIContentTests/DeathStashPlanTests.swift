//
//  DeathStashPlanTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass's stash (2026-12-17, `content/spec/spec-compass.md` §3.4): the
//  list's order, «📥 Взяти все, що влізе» against a bag with so much room — the
//  spec's own example, 20 things and 13 places — and the buttons' data, each
//  failing on purpose. The shelf entry: priced, not a hire.
//

import XCTest
@testable import ROIContent

final class DeathStashPlanTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func line(_ id: String, _ itemId: String, _ quantity: Int, gear: Bool = false) -> DeathStashPlan.Line {
        DeathStashPlan.Line(id: id, itemId: itemId, quantity: quantity, isGear: gear)
    }

    // MARK: - The order

    func testGearComesFirstThenTheLargerPilesThenTheId() {
        let lines = [line("a", "food.bread", 3), line("b", "gear.jacket", 1, gear: true),
                     line("c", "mat.hide", 9), line("d", "food.apple", 3), line("e", "gear.boots", 1, gear: true)]
        XCTAssertEqual(DeathStashPlan.ordered(lines).map(\.id), ["e", "b", "c", "d", "a"])
    }

    // MARK: - Take all that fits

    /// §3.4's example: 20 things in the stash, 13 places free — the two pieces
    /// first, then the piles in order until the room is gone; the rest stays.
    func testTakeAllFillsTheRoomInTheListsOrder() {
        let lines = [line("meat", "food.meat", 12), line("hide", "mat.hide", 6),
                     line("jacket", "gear.jacket", 1, gear: true), line("boots", "gear.boots", 1, gear: true)]
        let plan = DeathStashPlan.takeAll(lines, free: 13)
        XCTAssertEqual(plan.map(\.id), ["boots", "jacket", "meat"])
        XCTAssertEqual(plan.map(\.take), [1, 1, 11])
        XCTAssertEqual(plan.reduce(0) { $0 + $1.take }, 13)
    }

    func testAFullBagTakesNothingAndADevelopersBagTakesEverything() {
        let lines = [line("meat", "food.meat", 12), line("jacket", "gear.jacket", 1, gear: true)]
        XCTAssertTrue(DeathStashPlan.takeAll(lines, free: 0).isEmpty)
        XCTAssertEqual(DeathStashPlan.takeAll(lines, free: nil).map(\.take), [1, 12])
        XCTAssertEqual(DeathStashPlan.takeAll(lines, free: 100).map(\.take), [1, 12])
        XCTAssertTrue(DeathStashPlan.takeAll([line("x", "food.meat", 0)], free: 5).isEmpty)
    }

    // MARK: - Leaving the km (2026-12-18)

    /// The Compass is spent only for a stash the walk opened; walked past
    /// unopened — nil on a walk from before the column, or false — it stays.
    func testOnlyAnOpenedStashSpendsTheCompass() {
        XCTAssertTrue(DeathStashPlan.spendsOnLeaving(opened: true))
        XCTAssertFalse(DeathStashPlan.spendsOnLeaving(opened: false))
        XCTAssertFalse(DeathStashPlan.spendsOnLeaving(opened: nil))
    }

    // MARK: - The buttons

    func testEveryButtonReadsBackAndFitsTelegram() {
        let row = UUID().uuidString
        for (action, km) in [(DeathStashPlan.Action.open, 14), (.takeAll, 49), (.take(rowId: row), 120)] {
            let data = DeathStashPlan.data(action, km: km)
            XCTAssertLessThanOrEqual(data.utf8.count, 64, data)
            XCTAssertEqual(DeathStashPlan.parse(data)?.action, action)
            XCTAssertEqual(DeathStashPlan.parse(data)?.km, km)
        }
    }

    func testAnotherShapeIsNotAStashButton() {
        for data in ["explore:cub:take:3", "explore:stash:", "explore:stash:open", "explore:stash:open:x",
                     "explore:stash:t:14", "explore:stash:t:14:", "explore:stash:all:14:extra", "explore:stash:eat:14"] {
            XCTAssertNil(DeathStashPlan.parse(data), data)
        }
    }

    // MARK: - The shelf

    func testTheShippedCompassIsAPricedEntryNotAHire() throws {
        let bundle = try ContentLoader.load(from: Self.contentRoot)
        let compass = try XCTUnwrap(bundle.treasury?.items.first { $0.kind == "compass" })
        XCTAssertGreaterThan(compass.price, 0)
        XCTAssertFalse(TreasuryKind.compass.isHire)
        XCTAssertNil(TreasuryKind.compass.renames)
        let issues = ContentValidator.validate(bundle).issues.filter { $0.rule.hasPrefix("treasury.") }
        XCTAssertEqual(issues.map(\.rule), [])
    }
}
