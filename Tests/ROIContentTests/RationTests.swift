//
//  RationTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  «🍞 Королівський пайок» (`content/spec/spec-ration.md`): half the Vigor while
//  the estate is on tiers 1–2, ended by its tier 3.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class RationTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The shipped content with one file edited in a scratch copy.
    private func bundle(_ file: String? = nil, _ edit: (inout [String: Any]) -> Void = { _ in }) throws -> ContentBundle {
        let source = Self.root.appendingPathComponent("content/data")
        guard let file else { return try ContentLoader.load(from: source) }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("ration-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: source, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let url = copy.appendingPathComponent(file)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        edit(&json)
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        return try ContentLoader.load(from: copy)
    }

    private func rules(_ ration: [String: Any]) throws -> [String] {
        ContentValidator.validate(try bundle("tuning/vigor.json") { $0["ration"] = ration }).errors.map(\.rule)
    }

    /// The owner's numbers, and where they end: the tier the workshop opens at.
    func testTheShippedRation() throws {
        let ration = try XCTUnwrap(try bundle().tuning?.vigor.ration)
        XCTAssertEqual(ration, RationTuningDTO(maxEstateTier: 2, percentOff: 50))
        XCTAssertEqual((1...7).filter { ration.covers(estateTier: $0) }, [1, 2])
    }

    /// Every price a young estate pays, and the discounts it can meet on top:
    /// rounded once, half up, and never to nothing.
    func testWhatEachActionCosts() {
        func cost(_ base: Double, _ percents: [Int] = [50]) -> Int { MealMath.discountedCost(base, percents: percents) }
        XCTAssertEqual(cost(2), 1, "a step, an attack")
        XCTAssertEqual(cost(1), 1, "a Defend")
        XCTAssertEqual(cost(3), 2, "a flee")
        XCTAssertEqual(cost(3) + cost(2), 3, "the mage's flee, two spends")
        XCTAssertEqual(cost(2, [50, 50]), 1, "Міцна on top moves no step")
        XCTAssertEqual(cost(3, [50, 50]), 1, "it does move a flee")
        XCTAssertEqual(cost(2 * 0.5), 1, "the Chariot on top moves no step")
        XCTAssertEqual(cost(2 * 1.5), 2, "the Devil still bites")
        XCTAssertEqual(cost(0), 0, "a free action stays free")
        XCTAssertEqual(cost(3, []), 3)
    }

    func testARationThatNeverEndsOrMovesNothingIsRefused() throws {
        for tier in [0, 7, 9] {
            XCTAssertTrue(try rules(["maxEstateTier": tier, "percentOff": 50]).contains("tuning.vigor.ration_tier"), "T\(tier)")
        }
        for percent in [0, 20, 100] {
            XCTAssertTrue(try rules(["maxEstateTier": 2, "percentOff": percent]).contains("tuning.vigor.ration_moves_nothing"), "\(percent)%")
        }
        XCTAssertFalse(try rules(["maxEstateTier": 2, "percentOff": 50]).contains { $0.hasPrefix("tuning.vigor.ration") })
    }

    /// Optional: no ration is the full price, and an older binary reads the file.
    func testTheRationIsOptional() throws {
        let without = try bundle("tuning/vigor.json") { $0["ration"] = nil }
        XCTAssertNil(without.tuning?.vigor.ration)
        XCTAssertFalse(ContentValidator.validate(without).hasErrors)
    }

    /// The same fight blow for blow, for about half the Vigor.
    func testTheRationChangesThePriceAndNotTheFight() throws {
        let content = GameContent(try bundle())
        let tuning = try XCTUnwrap(content.tuning)
        let viper = CombatantStats(level: 1, maxHP: 55, attack: 5, defense: 6, crit: 0, dodge: 0, accuracy: 0)
        let budget = try XCTUnwrap(content.budget)
        let player = try XCTUnwrap(ReferenceCharacter.build(characterClass: "warrior", level: 1, gearOffset: 0,
                                                            progression: tuning.progression, budget: budget,
                                                            rarities: content.rarities)).stats
        func fight(_ ration: RationTuningDTO?) -> FightOutcome {
            var rng = SplitMix64(seed: 7)
            return FightSimulator(combat: tuning.combat, vigor: tuning.vigor, ration: ration)
                .fight(player: player, characterClass: "warrior", enemy: viper, profile: .basic, using: &rng)
        }
        let full = fight(nil), fed = fight(tuning.vigor.ration)
        XCTAssertEqual(fed.rounds, full.rounds)
        XCTAssertEqual(fed.hpLost, full.hpLost)
        XCTAssertEqual(fed.vigorSpent * 2, full.vigorSpent)
    }

    /// What it is for: levels 1–3 no longer run dry at any depth a newcomer can
    /// hold (km 1 stood 286 short before it).
    func testTheOpeningFeedsItself() throws {
        let measured = try XCTUnwrap(OpeningLedger.measure(content: GameContent(try bundle()), runs: 8, seed: 99))
        for depth in measured.depths where depth.km <= 12 {
            XCTAssertGreaterThan(depth.net, 0, "km \(depth.km)")
        }
    }
}
