//
//  RepairMathTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  The Master's prices for a repair (`RepairMath`): the owner's halving of
//  2026-12-23 on the shipped data, and the edges of the arithmetic.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class RepairMathTests: XCTestCase {

    private func shipped() throws -> (master: MasterFileDTO, items: [String: ItemDTO], ladder: [Int]) {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let bundle = try ContentLoader.load(from: root.appendingPathComponent("content/data"))
        let content = GameContent(bundle)
        return (try XCTUnwrap(content.master), content.itemsById, bundle.weaponDurabilityByTier)
    }

    /// Half of what every repair cost until 2026-12-23: the set from zero 405,
    /// the weapon a silver a point.
    func testTheShippedPricesAreHalfOfWhatTheyWere() throws {
        let (master, items, ladder) = try shipped()
        let fromZero = try master.armorForSale.map { listing -> Int in
            let start = try XCTUnwrap(items[listing.itemId]?.maxDurability)
            return RepairMath.armour(price: listing.priceSilver, fraction: master.repairCostFraction,
                                     missing: start, startingDurability: start)
        }
        XCTAssertEqual(fromZero, [25, 40, 63, 75])
        XCTAssertEqual(ladder.map { RepairMath.weapon(missing: $0, perPoint: master.weaponRepairPerPoint) },
                       [15, 20, 25, 35, 50, 60, 70, 80, 90])
    }

    /// The owner asked it on 2026-12-23: a repair shaves the maximum, and the
    /// price of a POINT stays — a jerkin worn down to 30 pays for 30 points.
    func testAPointCostsTheSameOnAWornDownPiece() {
        func jerkin(_ missing: Int) -> Int {
            RepairMath.armour(price: 300, fraction: 0.25, missing: missing, startingDurability: 50)
        }
        XCTAssertEqual([50, 44, 30, 10].map(jerkin), [75, 66, 45, 15])
    }

    func testNothingMissingIsFreeAndAnythingElseCostsAtLeastOne() {
        for missing in [-5, 0] {
            XCTAssertEqual(RepairMath.armour(price: 100, fraction: 0.25, missing: missing, startingDurability: 50), 0)
            XCTAssertEqual(RepairMath.weapon(missing: missing, perPoint: 0.5), 0)
        }
        XCTAssertEqual(RepairMath.armour(price: 100, fraction: 0.25, missing: 1, startingDurability: 50), 1)
        XCTAssertEqual(RepairMath.weapon(missing: 1, perPoint: 0.1), 1)
        XCTAssertEqual(RepairMath.armour(price: 100, fraction: 0.25, missing: 4, startingDurability: 0), 100,
                       "no starting durability must not divide by zero")
    }
}
