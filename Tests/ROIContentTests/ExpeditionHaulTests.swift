//
//  ExpeditionHaulTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.10.2026.
//
//  What an active walk brings home (2026-10-23): what went into the bag, less
//  what was eaten of it, in item-id order; silver apart; what the bag refused
//  never counted.
//

import XCTest
@testable import ROIContent

final class ExpeditionHaulTests: XCTestCase {

    private func pairs(_ haul: ExpeditionHaul) -> [String] {
        haul.brought.map { "\($0.itemId)×\($0.quantity)" }
    }

    /// The approved sample: two berries found and one eaten, two nuts, a
    /// boar's meat and hide, a pine beam; the pebbles did not fit.
    func testTheApprovedSample() {
        var haul = ExpeditionHaul()
        haul.take("food.forest_berries", quantity: 2)
        haul.take("mat.pine_lumber", quantity: 1)
        haul.take("food.forest_nuts", quantity: 2)
        haul.eat("food.forest_berries")
        haul.take("food.raw_meat", quantity: 1)
        haul.take("mat.hide", quantity: 1)
        haul.take("mat.river_pebble", quantity: 0)
        haul.findSilver(5)

        XCTAssertEqual(pairs(haul), ["food.forest_berries×1", "food.forest_nuts×2", "food.raw_meat×1",
                                     "mat.hide×1", "mat.pine_lumber×1"])
        XCTAssertEqual(haul.silver, 5)
        XCTAssertFalse(haul.isEmptyHanded)
    }

    /// Food from home eaten on the road nets against the same item found, and
    /// eating more than was found never prints a negative or a zero.
    func testEatingMoreThanWasFoundLeavesTheItemOut() {
        var haul = ExpeditionHaul()
        haul.take("food.forest_berries", quantity: 1)
        haul.eat("food.forest_berries")
        haul.eat("food.forest_berries")
        haul.eat("food.duck_egg")
        XCTAssertEqual(pairs(haul), [])
        XCTAssertTrue(haul.isEmptyHanded)
    }

    /// Silver alone is not empty-handed.
    func testSilverAloneIsNotEmptyHanded() {
        var haul = ExpeditionHaul()
        haul.findSilver(2)
        XCTAssertEqual(pairs(haul), [])
        XCTAssertFalse(haul.isEmptyHanded)
    }

    /// A refused find and a zero coin roll leave the haul as it was — the case
    /// that must fail if `take` counted what was found rather than taken.
    func testWhatTheBagRefusedIsNeverCounted() {
        var haul = ExpeditionHaul()
        haul.take("mat.river_pebble", quantity: 0)
        haul.take("mat.river_pebble", quantity: -1)
        haul.findSilver(0)
        XCTAssertEqual(haul, ExpeditionHaul())
        XCTAssertTrue(haul.isEmptyHanded)
    }

    /// The row stores it as JSON; a round trip keeps every count.
    func testItSurvivesTheRow() throws {
        var haul = ExpeditionHaul()
        haul.take("food.forest_nuts", quantity: 2)
        haul.eat("food.forest_nuts")
        haul.drop("mat.river_pebble", quantity: 3)
        haul.findSilver(10)
        haul.gainXP(340)
        let data = try JSONEncoder().encode(haul)
        XCTAssertEqual(try JSONDecoder().decode(ExpeditionHaul.self, from: data), haul)
    }

    /// Thrown away on the walk is not brought home (2026-11-01): it nets out by
    /// item, like a meal — a pebble carried from home thrown away against a
    /// pebble found included.
    func testThrownAwayIsNotBroughtHome() {
        var haul = ExpeditionHaul()
        haul.take("mat.river_pebble", quantity: 5)
        haul.take("mat.iron", quantity: 1)
        haul.drop("mat.river_pebble", quantity: 3)
        haul.drop("mat.clay", quantity: 2)
        XCTAssertEqual(pairs(haul), ["mat.iron×1", "mat.river_pebble×2"])
        haul.drop("mat.river_pebble", quantity: 4)
        XCTAssertEqual(pairs(haul), ["mat.iron×1"])
    }

    /// The card's «До повної снаги (N)» eats N at once and nets out N.
    func testSeveralEatenAtOnce() {
        var haul = ExpeditionHaul()
        haul.take("food.forest_berries", quantity: 9)
        haul.eat("food.forest_berries", quantity: 5)
        haul.eat("food.forest_berries", quantity: 0)
        XCTAssertEqual(pairs(haul), ["food.forest_berries×4"])
    }

    /// A haul written before `dropped` existed — a walk in progress across the
    /// restart that ships it — still decodes, with nothing thrown away.
    func testAHaulFromBeforeTheDiscardStillDecodes() throws {
        let old = #"{"taken":{"food.forest_nuts":2},"eaten":{"food.forest_nuts":1},"silver":4}"#
        let haul = try JSONDecoder().decode(ExpeditionHaul.self, from: Data(old.utf8))
        XCTAssertEqual(pairs(haul), ["food.forest_nuts×1"])
        XCTAssertEqual(haul.silver, 4)
        XCTAssertEqual(haul.dropped, [:])
    }

    /// The walk's XP (2026-12-17): what each grant landed, summed; nothing for
    /// a grant of nothing; and a walk that only fought is not empty-handed.
    func testTheWalksXPIsSummedAndIsNotEmptyHanded() {
        var haul = ExpeditionHaul()
        haul.gainXP(40)
        haul.gainXP(0)
        haul.gainXP(-5)
        haul.gainXP(300)
        XCTAssertEqual(haul.xp, 340)
        XCTAssertTrue(haul.brought.isEmpty)
        XCTAssertFalse(haul.isEmptyHanded)
        XCTAssertTrue(ExpeditionHaul().isEmptyHanded)
    }

    /// A haul written before the XP existed — a walk in progress across the
    /// restart that ships it — decodes with none.
    func testAHaulFromBeforeTheXPStillDecodes() throws {
        let old = #"{"taken":{},"eaten":{},"dropped":{},"spent":{},"silver":0}"#
        let haul = try JSONDecoder().decode(ExpeditionHaul.self, from: Data(old.utf8))
        XCTAssertEqual(haul.xp, 0)
        XCTAssertTrue(haul.isEmptyHanded)
    }

    // MARK: - The report's own numbers (2026-12-23)

    /// The owner's sample: a step is one event, a fight one more at its end,
    /// hunger beside them and never among them.
    func testTheReportCountsStepsFightsAndHungerApart() throws {
        var haul = ExpeditionHaul(start: .init(hp: 95, vigor: 110))
        for event in [WalkEvent.nothing, .loot, .loot, .herb, .won, .won, .fled, .trip, .deer] { haul.meet(event) }
        haul.starve(hpLost: 0)
        haul.starve(hpLost: 4)
        haul.starve(hpLost: 5)
        XCTAssertEqual(haul.events, ["nothing": 1, "loot": 2, "herb": 1, "encounter_won": 2, "encounter_fled": 1, "trip": 1, "deer": 1])
        XCTAssertEqual(haul.events.values.reduce(0, +), 9)
        XCTAssertEqual(haul.starvationSteps, 2, "a step that cost nothing is not a hungry one")
        XCTAssertEqual(haul.starvationHpLost, 9)
        // It lives on the walk's row as JSON between two taps.
        let back = try JSONDecoder().decode(ExpeditionHaul.self, from: JSONEncoder().encode(haul))
        XCTAssertEqual(back, haul)
        XCTAssertEqual(back.start, .init(hp: 95, vigor: 110))
    }

    /// A walk in flight at the restart carries the older JSON: it decodes, keeps
    /// its finds, and has no start — which is what sends it to the older lines.
    func testAWalkBegunBeforeTheReportStillComesHome() throws {
        let old = #"{"taken":{"mat.hide":2},"eaten":{"food.forest_nuts":1},"dropped":{},"spent":{},"silver":5,"xp":71}"#
        let haul = try JSONDecoder().decode(ExpeditionHaul.self, from: Data(old.utf8))
        XCTAssertNil(haul.start)
        XCTAssertEqual(haul.events, [:])
        XCTAssertEqual(pairs(haul), ["mat.hide×2"])
        XCTAssertEqual(haul.xp, 71)
    }

    /// Every row of «Події в поході» has its words in both languages, an icon
    /// first, and the 🏕 report's stored buckets keep their names.
    func testEveryEventHasItsWords() throws {
        XCTAssertEqual(WalkEvent.allCases.prefix(5).map(\.rawValue), ["nothing", "loot", "herb", "silver", "encounter_won"])
        XCTAssertEqual(WalkEvent.lost.rawValue, "encounter_lost")
        XCTAssertEqual(WalkEvent.trip.rawValue, "trip")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for locale in ["uk", "en"] {
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf:
                root.appendingPathComponent("Localizations/\(locale).json")))
            for event in WalkEvent.allCases {
                let words = try XCTUnwrap(table[event.labelKey], "\(locale) \(event.labelKey)")
                XCTAssertFalse(try XCTUnwrap(words.first).isLetter, "\(locale) \(event.rawValue): the icon leads")
            }
            XCTAssertNotNil(table["exploration.walk.report.title"], locale)
            XCTAssertEqual(table["exploration.walk.report.drunk"]?.contains("%{items}"), true, locale)
        }
    }
}
