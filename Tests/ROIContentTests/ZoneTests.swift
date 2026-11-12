//
//  ZoneTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 31.08.2026.
//
//  Phase 8E moved the foraging pools out of `ExplorationService` and into
//  `zones.json`, which made them the last content to leave Swift — and made
//  them checkable. The rules here are the ones that would otherwise fail
//  silently: a pool nobody can roll, an item that does not exist, a band the
//  file forgot.
//
//  The migration's equivalence was proved separately, by replaying the shipped
//  arrays out of git against the new file for km 1–40 (identical, including
//  weight and ORDER — the roll walks the array, so order is behaviour).
//

import XCTest
@testable import ROIContent

final class ZoneTests: XCTestCase {

    private func item(_ id: String) -> ItemDTO {
        ItemDTO(id: id, type: "material", tier: 1, stackable: true)
    }

    private func zone(_ id: String, _ min: Int, _ max: Int,
                      _ forage: [(String, Int)]) -> ZoneDTO {
        ZoneDTO(id: id, depth: IntRangeDTO(min: min, max: max),
                forage: forage.map { ForageEntryDTO(itemId: $0.0, weight: $0.1) })
    }

    private func bundle(_ zones: [ZoneDTO], items: [ItemDTO]? = nil,
                        enemies: [EnemyDTO] = [], herbs: [ForageEntryDTO] = []) -> ContentBundle {
        ContentBundle(
            manifest: ManifestDTO(schemaVersion: ContentSchema.current),
            items: items ?? [item("mat.pine_lumber"), item("food.forest_berries")],
            enemies: enemies, enemyArchetypes: [],
            recipes: [], starterRecipeIds: [],
            zones: ZoneFileDTO(zones: zones, herbs: herbs),
            contentHash: "test")
    }

    private func assertRule(_ rule: String, _ bundle: ContentBundle,
                            severity: ContentIssue.Severity = .error,
                            file: StaticString = #filePath, line: UInt = #line) {
        let report = ContentValidator.validate(bundle)
        let matching = (severity == .error ? report.errors : report.warnings)
        XCTAssertTrue(matching.contains { $0.rule == rule },
                      "expected \"\(rule)\", got \(matching.map(\.rule))", file: file, line: line)
    }

    // MARK: - The fixture is clean

    func testWellFormedZonesProduceNoZoneErrors() {
        let report = ContentValidator.validate(
            bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10), ("food.forest_berries", 4)])]))
        let zoneErrors = report.errors.filter { $0.rule.hasPrefix("zone.") }
        XCTAssertTrue(zoneErrors.isEmpty, "clean zones produced: \(zoneErrors.map(\.rule))")
    }

    // MARK: - Pools

    func testUnknownForageItemIsAnError() {
        assertRule("zone.unknown_item",
                   bundle([zone("zone.thicket", 1, 5, [("mat.unobtanium", 10)])]))
    }

    /// A zero weight is not "rare", it is unreachable — the roll subtracts
    /// weights and can never land on it. Content nobody will ever see.
    func testZeroWeightIsAnError() {
        assertRule("zone.weight_range",
                   bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10),
                                                       ("food.forest_berries", 0)])]))
    }

    func testEmptyPoolIsAnError() {
        assertRule("zone.pool_empty", bundle([zone("zone.thicket", 1, 5, [])]))
    }

    func testDuplicateForageEntryIsAnError() {
        assertRule("identity.duplicate_id",
                   bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10),
                                                       ("mat.pine_lumber", 5)])]))
    }

    func testDuplicateZoneIdIsAnError() {
        assertRule("identity.duplicate_id",
                   bundle([zone("zone.a", 1, 2, [("mat.pine_lumber", 10)]),
                           zone("zone.a", 3, 4, [("mat.pine_lumber", 10)])]))
    }

    // MARK: - Depth

    func testInvertedDepthIsAnError() {
        assertRule("zone.depth_inverted",
                   bundle([zone("zone.thicket", 9, 2, [("mat.pine_lumber", 10)])]))
    }

    func testDepthStartingBelowKmOneIsAnError() {
        assertRule("zone.depth_range",
                   bundle([zone("zone.thicket", 0, 5, [("mat.pine_lumber", 10)])]))
    }

    /// The gap is a WARNING, not an error: the roll honestly returns nothing
    /// there, which is a content hole rather than a broken file. It is walked
    /// to the deepest km an enemy can spawn at, because the two tables describe
    /// the same wilderness.
    func testAGapBelowTheEnemyHorizonWarns() {
        let deepEnemy = EnemyDTO(id: "enemy.x", tier: 1, icon: "🐗", xpReward: 1,
                                 stats: EnemyStatsDTO(hp: 10, attack: 1, defense: 1),
                                 depth: IntRangeDTO(min: 1, max: 12), level: 1,
                                 archetype: "trash")
        assertRule("zone.depth_gap",
                   bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10)])],
                          enemies: [deepEnemy]),
                   severity: .warning)
    }

    func testFullCoverageDoesNotWarn() {
        let enemy = EnemyDTO(id: "enemy.x", tier: 1, icon: "🐗", xpReward: 1,
                             stats: EnemyStatsDTO(hp: 10, attack: 1, defense: 1),
                             depth: IntRangeDTO(min: 1, max: 6), level: 1, archetype: "trash")
        let report = ContentValidator.validate(
            bundle([zone("zone.thicket", 1, 3, [("mat.pine_lumber", 10)]),
                    zone("zone.deepwood", 4, 6, [("mat.pine_lumber", 10)])],
                   enemies: [enemy]))
        XCTAssertFalse(report.warnings.contains { $0.rule == "zone.depth_gap" })
    }

    // MARK: - The shipped forest

    /// The repository's own content directory, found from this file.
    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    /// No material is locked to a depth since 2026-10-23 (the owner's call):
    /// five 10-km bands, each holding all eight, the weights shifting as the
    /// forest deepens. Clay is the rarest at every depth, exactly half of the
    /// ore (of iron until 2026-11-13, whose weights the ore took), and both
    /// grow band on band.
    func testTheShippedForestForagesEveryMaterialAtEveryDepth() throws {
        let zones = try XCTUnwrap(ContentLoader.load(from: Self.contentRoot).zones?.zones)
        XCTAssertEqual(zones.map(\.depth.min), [1, 11, 21, 31, 41])
        XCTAssertEqual(zones.map(\.depth.max), [10, 20, 30, 40, 49])
        let deepest = try XCTUnwrap(zones.last)
        XCTAssertEqual(zones.filter(\.beyondHorizon).map(\.id), [deepest.id])

        let materials = Set(zones[0].forage.map(\.itemId))
        XCTAssertEqual(materials.count, 8)
        var shallowerOre = 0, shallowerClay = 0
        for zone in zones {
            XCTAssertEqual(Set(zone.forage.map(\.itemId)), materials, zone.id)
            let weight = Dictionary(uniqueKeysWithValues: zone.forage.map { ($0.itemId, $0.weight) })
            let ore = try XCTUnwrap(weight["mat.iron_ore"]), clay = try XCTUnwrap(weight["mat.clay"])
            XCTAssertEqual(clay * 2, ore, "\(zone.id): clay is half of the ore")
            XCTAssertEqual(weight.values.filter { $0 <= clay }.count, 1, "\(zone.id): clay alone is the rarest")
            XCTAssertGreaterThan(ore, shallowerOre, zone.id)
            XCTAssertGreaterThan(clay, shallowerClay, zone.id)
            shallowerOre = ore
            shallowerClay = clay
        }
    }

    /// The owner, 2026-11-13: the forest yields ore, never iron — iron comes
    /// from the workshop's smelt (4 ore + 2 boards). The ore took iron's
    /// weights as they were and hands over 2–4 a find; nothing else in the
    /// pool names a quantity, so every other find stays at 1–2.
    func testTheForestYieldsOreAtIronsOldWeightsTwoToFourAFind() throws {
        let zones = try XCTUnwrap(ContentLoader.load(from: Self.contentRoot).zones?.zones)
        for zone in zones {
            XCTAssertFalse(zone.forage.contains { $0.itemId == "mat.iron" }, "\(zone.id) forages iron")
        }
        let ore = zones.compactMap { $0.forage.first { $0.itemId == "mat.iron_ore" } }
        XCTAssertEqual(ore.map(\.weight), [6, 12, 18, 24, 30])
        XCTAssertEqual(ore.map(\.quantityRange), Array(repeating: 2...4, count: zones.count))
        for zone in zones {
            for entry in zone.forage where entry.itemId != "mat.iron_ore" {
                XCTAssertNil(entry.quantity, "\(zone.id): \(entry.itemId) names a quantity")
                XCTAssertEqual(entry.quantityRange, 1...2)
            }
        }
    }

    // MARK: - What one find hands over

    /// Absent is the roll every find made before 2026-11-13; named, it is read
    /// as written. The mean is what `OpeningLedger` counts a find at.
    func testAFindHandsOverItsOwnQuantityOrOneToTwo() throws {
        let plain = try JSONDecoder().decode(ForageEntryDTO.self,
                                             from: Data(#"{"itemId":"food.forest_berries","weight":4}"#.utf8))
        XCTAssertNil(plain.quantity)
        XCTAssertEqual(plain.quantityRange, 1...2)
        XCTAssertEqual(plain.meanQuantity, 1.5)
        let ore = try JSONDecoder().decode(ForageEntryDTO.self,
                                           from: Data(#"{"itemId":"mat.iron_ore","quantity":{"max":4,"min":2},"weight":6}"#.utf8))
        XCTAssertEqual(ore.quantityRange, 2...4)
        XCTAssertEqual(ore.meanQuantity, 3)
        // Encoded back, an entry without a quantity writes none — the house file
        // keeps its other 35 entries as they were.
        let encoded = String(decoding: try JSONEncoder().encode(plain), as: UTF8.self)
        XCTAssertFalse(encoded.contains("quantity"), encoded)
    }

    func testAWellFormedFindQuantityIsClean() {
        let report = ContentValidator.validate(bundle([ZoneDTO(
            id: "zone.thicket", depth: IntRangeDTO(min: 1, max: 5),
            forage: [ForageEntryDTO(itemId: "mat.pine_lumber", weight: 10,
                                    quantity: IntRangeDTO(min: 2, max: 4))])]))
        XCTAssertTrue(report.errors.filter { $0.rule.hasPrefix("zone.") }.isEmpty,
                      "\(report.errors.map(\.rule))")
    }

    func testAnInvertedFindQuantityIsRefused() {
        assertRule("zone.forage_quantity_range", bundle([ZoneDTO(
            id: "zone.thicket", depth: IntRangeDTO(min: 1, max: 5),
            forage: [ForageEntryDTO(itemId: "mat.pine_lumber", weight: 10,
                                    quantity: IntRangeDTO(min: 4, max: 2))])]))
    }

    func testAFindThatCanHandOverNothingIsRefused() {
        assertRule("zone.forage_quantity_range", bundle([ZoneDTO(
            id: "zone.thicket", depth: IntRangeDTO(min: 1, max: 5),
            forage: [ForageEntryDTO(itemId: "mat.pine_lumber", weight: 10,
                                    quantity: IntRangeDTO(min: 0, max: 2))])]))
    }

    /// A plant is picked one at a time (the owner's sample, 2026-11-05), so a
    /// range on a herb entry would be a number nothing reads.
    func testAHerbWithAQuantityIsRefused() {
        let herbs = [ForageEntryDTO(itemId: "food.forest_berries", weight: 4,
                                    quantity: IntRangeDTO(min: 1, max: 3))]
        assertRule("zone.herb_quantity_unread",
                   bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10)])], herbs: herbs))
        let plain = [ForageEntryDTO(itemId: "food.forest_berries", weight: 4)]
        let report = ContentValidator.validate(
            bundle([zone("zone.thicket", 1, 5, [("mat.pine_lumber", 10)])], herbs: plain))
        XCTAssertFalse(report.errors.contains { $0.rule == "zone.herb_quantity_unread" })
    }
}
