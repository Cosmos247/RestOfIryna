//
//  OutgrownBeastTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  What a beast pays and leaves once the player has outgrown it
//  (`spec-bestiary.md` §17, the owner's picks of 2026-12-25): the first 5 levels
//  of gap free, then −5% XP a level and never below 70%; from the moose on, raw
//  meat 1–2 pieces at 60% and hide at 40%. What is pinned here is what a later
//  edit could undo without noticing:
//
//  - nobody below level 7 meets the rule, whatever they hunt;
//  - at every player level a deeper beast still pays at least as much as a
//    shallower one, so depth goes on being what pays;
//  - the floor is a floor: past it nothing falls further, so the roster's end at
//    level 15 cannot wall the climb, as 8% a level down to a tenth once did;
//  - the boar and the fox, which newcomers hunt, keep their drops.
//

import XCTest
@testable import ROIContent
import ROISim

final class OutgrownBeastTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shipped() throws -> (beasts: [EnemyDTO], spec: XPLevelDiffDTO, maxLevel: Int) {
        let bundle = try ContentLoader.load(from: Self.contentRoot)
        let progression = try XCTUnwrap(bundle.tuning).progression
        return (bundle.enemies.filter { ($0.depth?.max ?? 0) > 0 }.sorted { $0.level < $1.level },
                progression.xpLevelDiff, progression.maxLevel)
    }

    private func xp(_ beast: EnemyDTO, at level: Int, _ spec: XPLevelDiffDTO) -> Int {
        ProgressionMath.xpFromKill(xpReward: beast.xpReward, monsterLevel: beast.level, playerLevel: level, spec: spec)
    }

    // MARK: - The rule

    func testFiveLevelsAreFreeThenFivePercentEachDownToTheFloor() throws {
        let spec = try shipped().spec
        for (gap, share) in [(-3, 1.0), (0, 1.0), (5, 1.0), (6, 0.95), (8, 0.85), (10, 0.75), (11, 0.70), (12, 0.70), (39, 0.70)] {
            XCTAssertEqual(ProgressionMath.xpMultiplier(playerLevel: 40, monsterLevel: 40 - gap, spec: spec),
                           share, accuracy: 0.0001, "gap \(gap)")
        }
    }

    /// A creature above the player spends no free levels: with room above 1 it
    /// pays more from its very first level, as it did before the free ones.
    func testABeastAboveThePlayerIsNotTouchedByTheFreeLevels() {
        let spec = XPLevelDiffDTO(perLevel: 0.1, freeLevels: 5, min: 0.5, max: 1.5)
        XCTAssertEqual(ProgressionMath.xpMultiplier(playerLevel: 10, monsterLevel: 12, spec: spec), 1.2, accuracy: 0.0001)
        XCTAssertEqual(ProgressionMath.xpMultiplier(playerLevel: 10, monsterLevel: 40, spec: spec), 1.5, accuracy: 0.0001)
    }

    /// The numbers shown to the owner before the pick.
    func testTheNumbersTheOwnerSaw() throws {
        let (beasts, spec, _) = try shipped()
        func paid(_ id: String, _ level: Int) throws -> Int {
            xp(try XCTUnwrap(beasts.first { $0.id == id }), at: level, spec)
        }
        XCTAssertEqual(try paid("enemy.wild_stag", 17), 158)
        XCTAssertEqual(try paid("enemy.wild_moose", 15), 128)
        XCTAssertEqual(try paid("enemy.rabid_bear", 20), 780)
        XCTAssertEqual(try paid("enemy.rabid_bear", 40), 546)
    }

    func testNobodyBelowLevelSevenMeetsTheRule() throws {
        let (beasts, spec, _) = try shipped()
        for level in 1...6 {
            for beast in beasts { XCTAssertEqual(xp(beast, at: level, spec), beast.xpReward, "\(beast.id) at \(level)") }
        }
        XCTAssertLessThan(ProgressionMath.xpMultiplier(playerLevel: 7, monsterLevel: 1, spec: spec), 1)
    }

    func testADeeperBeastPaysAtLeastAsMuchAtEveryLevel() throws {
        let (beasts, spec, maxLevel) = try shipped()
        for level in 1...maxLevel {
            for (shallower, deeper) in zip(beasts, beasts.dropFirst()) {
                XCTAssertLessThan(xp(shallower, at: level, spec), xp(deeper, at: level, spec),
                                  "\(shallower.id) against \(deeper.id) at level \(level)")
            }
        }
    }

    // MARK: - The drops

    func testTheDropsFromTheMooseOn() throws {
        let beasts = try shipped().beasts
        let meat = ["enemy.wild_moose", "enemy.wild_stag", "enemy.wild_buffalo",
                    "enemy.wild_tusker", "enemy.wild_bear", "enemy.wild_aurochs"]
        for beast in beasts where beast.level >= 6 {
            let hide = try XCTUnwrap(beast.loot.first { $0.itemId == "mat.hide" }, beast.id)
            XCTAssertEqual(hide.chance, 0.4, beast.id)
            let raw = beast.loot.first { $0.itemId == "food.raw_meat" }
            XCTAssertEqual(raw != nil, meat.contains(beast.id), beast.id)
            if let raw {
                XCTAssertEqual(raw.chance, 0.6, beast.id)
                XCTAssertEqual(raw.quantityRange, 1...2, beast.id)
                XCTAssertEqual(raw.meanQuantity, 1.5, beast.id)
            }
        }
        let boar = try XCTUnwrap(beasts.first { $0.id == "enemy.wild_boar" })
        XCTAssertEqual(boar.loot.prefix(2).map(\.chance), [0.7, 0.8])
        XCTAssertEqual(boar.loot.map(\.quantityRange), [1...1, 1...1, 1...1])
        XCTAssertEqual(beasts.first { $0.id == "enemy.rabid_fox" }?.loot.first?.chance, 0.7)
    }

    /// The file's three forms — a number, a range, nothing — and back again.
    func testAQuantityReadsAsANumberOrARange() throws {
        func read(_ quantity: String) throws -> EnemyLootDropDTO {
            try JSONDecoder().decode(EnemyLootDropDTO.self,
                                     from: Data("{\"itemId\": \"mat.hide\", \"chance\": 0.4\(quantity)}".utf8))
        }
        XCTAssertEqual(try read("").quantityRange, 1...1)
        XCTAssertEqual(try read(", \"quantity\": 2").quantityRange, 2...2)
        XCTAssertEqual(try read(", \"quantity\": {\"min\": 1, \"max\": 2}").quantityRange, 1...2)
        XCTAssertThrowsError(try read(", \"quantity\": \"two\""))
        for drop in [try read(", \"quantity\": 2"), try read(", \"quantity\": {\"min\": 1, \"max\": 2}")] {
            XCTAssertEqual(try JSONDecoder().decode(EnemyLootDropDTO.self, from: JSONEncoder().encode(drop)), drop)
        }
    }
}
