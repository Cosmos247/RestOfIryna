//
//  ReferralTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 05.12.2026.
//
//  The invite-a-friend programme (`spec-referrals.md`): the shipped milestones
//  are the owner's, every `referral.*` rule fails on the one mistake it exists
//  for, the programme opens at its time and not before, and a code is exactly
//  what a link can carry.
//

import XCTest
@testable import ROIContent

final class ReferralTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.contentRoot)
    }

    private func bundle(_ file: ReferralFileDTO) throws -> ContentBundle {
        let s = try shipped()
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, recipes: s.recipes,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            referrals: file,
            tuning: s.tuning, contentHash: "test")
    }

    private func rules(_ file: ReferralFileDTO) throws -> [String] {
        ContentValidator.validate(try bundle(file)).issues.map(\.rule)
            .filter { $0.hasPrefix("referral.") || $0 == "identity.duplicate_id" }
    }

    private func milestone(_ level: Int, silver: Int = 100,
                           items: [EventRewardItemDTO] = [EventRewardItemDTO(itemId: "food.roasted_meat", count: 2)])
        -> ReferralMilestoneDTO {
        ReferralMilestoneDTO(level: level, silver: silver, items: items)
    }

    // MARK: - The owner's programme

    /// `spec-referrals.md` §2.2, §2.9 and §3: levels 5 / 10 / 20, 200 / 500 /
    /// 1,000 🪙 and the food the draft proposed and the owner signed off.
    func testShippedProgrammeIsTheOwnersPick() throws {
        let file = try XCTUnwrap(try shipped().referrals)
        XCTAssertEqual(file.milestones.map(\.level), [5, 10, 20])
        XCTAssertEqual(file.milestones.map(\.silver), [200, 500, 1000])
        XCTAssertEqual(file.milestones.map { $0.items.map(\.itemId) },
                       [["food.roasted_meat"], ["food.hunters_stew"], ["food.clay_baked_meat"]])
        XCTAssertEqual(file.milestones.map(\.units), [4, 2, 2])
        XCTAssertEqual(try rules(file), [])
    }

    // MARK: - Every rule, failing on purpose

    func testUnreadableTimeIsRefused() throws {
        XCTAssertEqual(try rules(ReferralFileDTO(opensAt: "18.12 at noon", milestones: [milestone(5)])),
                       ["referral.bad_time"])
    }

    func testMilestoneAtOneOrAboveTheCapIsRefused() throws {
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(1)])), ["referral.level_out_of_range"])
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(41)])), ["referral.level_out_of_range"])
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(40)])), [], "the cap itself is reachable")
    }

    func testMilestonesOutOfOrderAreRefused() throws {
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(10), milestone(5)])), ["referral.levels_not_ascending"])
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5), milestone(5)])), ["referral.levels_not_ascending"])
    }

    func testAMilestoneThatPaysNothingIsRefused() throws {
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, silver: 0, items: [])])), ["referral.pays_nothing"])
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, silver: 0)])), [], "food alone pays")
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, items: [])])), [], "silver alone pays")
    }

    func testNegativeSilverIsRefused() throws {
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, silver: -1)])), ["referral.silver_negative"])
    }

    func testUnknownGearOrEmptyItemIsRefused() throws {
        let unknown = EventRewardItemDTO(itemId: "food.dragon_steak", count: 1)
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, items: [unknown])])), ["referral.unknown_item"])

        let s = try shipped()
        let gear = try XCTUnwrap(s.items.first { $0.slot != nil })
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, items: [EventRewardItemDTO(itemId: gear.id, count: 1)])])),
                       ["referral.gear_item"])

        let none = EventRewardItemDTO(itemId: "food.roasted_meat", count: 0)
        XCTAssertEqual(try rules(ReferralFileDTO(milestones: [milestone(5, items: [none])])), ["referral.item_count"])
    }

    func testRepeatedItemIsRefused() throws {
        let meat = EventRewardItemDTO(itemId: "food.roasted_meat", count: 1)
        XCTAssertTrue(try rules(ReferralFileDTO(milestones: [milestone(5, items: [meat, meat])])).contains("identity.duplicate_id"))
    }

    func testEmptyProgrammeWarns() throws {
        let report = ContentValidator.validate(try bundle(ReferralFileDTO(milestones: [])))
        XCTAssertEqual(report.issues.filter { $0.rule == "referral.no_milestones" }.map(\.severity), [.warning])
    }

    // MARK: - When it opens

    func testOpensAtItsTimeAndNotBefore() throws {
        let file = ReferralFileDTO(opensAt: "2026-12-18T12:00:00+02:00", milestones: [milestone(5)])
        let open = try XCTUnwrap(EventClock.date("2026-12-18T12:00:00+02:00"))
        XCTAssertFalse(file.isOpen(at: open.addingTimeInterval(-1)))
        XCTAssertTrue(file.isOpen(at: open))
        XCTAssertTrue(ReferralFileDTO(milestones: [milestone(5)]).isOpen(at: .distantPast), "no time: always open")
        XCTAssertFalse(ReferralFileDTO(opensAt: "soon", milestones: [milestone(5)]).isOpen(at: .distantFuture),
                       "an unreadable time stays shut")
    }

    // MARK: - The code

    func testCodeIsWhatALinkCanCarry() {
        for _ in 0..<200 {
            let code = ReferralCode.make()
            XCTAssertEqual(ReferralCode.parse(code), code)
            XCTAssertEqual(code.count, 10)
            // Telegram's `start` parameter: A–Z, a–z, 0–9, _ and -, up to 64.
            XCTAssertTrue(code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") })
        }
    }

    func testForeignPayloadIsNotACode() {
        for bad in ["", "r_", "r_short", "r_toolong123", "r_ABCDEFGH", "x_k7q2m9xa", "k7q2m9xa", "r_k7q2m9x!",
                    "ABCDEFGHJKLMNPQR"] {
            XCTAssertNil(ReferralCode.parse(bad), "\"\(bad)\"")
        }
    }
}
