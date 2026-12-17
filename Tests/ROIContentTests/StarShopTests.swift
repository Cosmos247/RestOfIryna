//
//  StarShopTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 04.12.2026.
//
//  Zlatnyks for Telegram Stars (`spec-stars.md`): the shipped shop is the one
//  the owner picked on 2026-12-04, every validator rule fails on the one
//  mistake it exists for, and the invoice's payload names exactly the pack and
//  the price a button showed — and nothing a hand could type around it.
//

import XCTest
@testable import ROIContent

final class StarShopTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.contentRoot)
    }

    /// The shipped bundle with only the shop swapped.
    private func bundle(_ shop: StarShopDTO?) throws -> ContentBundle {
        let s = try shipped()
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, recipes: s.recipes,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            treasury: TreasuryFileDTO(items: s.treasury?.items ?? [], stars: shop),
            tuning: s.tuning, contentHash: "test")
    }

    private func rules(_ shop: StarShopDTO?) throws -> [String] {
        ContentValidator.validate(try bundle(shop)).issues.map(\.rule).filter { $0.hasPrefix("stars.") }
    }

    private func shop(_ packs: [Int], rate: Int = 5, terms: Int = 1) -> StarShopDTO {
        StarShopDTO(packs: packs, starsPerZlatnyk: rate, termsVersion: terms)
    }

    // MARK: - The owner's shop

    /// `spec-stars.md` §2.1–2.2: 5 ⭐ a zlatnyk, packs of 20 / 50 / 100 / 200.
    func testShippedShopIsTheOwnersPick() throws {
        let stars = try XCTUnwrap(try shipped().treasury?.stars)
        XCTAssertEqual(stars.packs, [20, 50, 100, 200])
        XCTAssertEqual(stars.packs.map(stars.stars(for:)), [100, 250, 500, 1000])
        // 2 since 2026-12-06: the closure and the age points joined the text
        // (`spec-stars.md` §5.2), so whoever accepted version 1 is asked again.
        XCTAssertEqual(stars.termsVersion, 2)
        XCTAssertEqual(try rules(stars), [])
    }

    /// The class change costs 250 ⭐ through zlatnyks: 50 🟡 since the owner's
    /// prices of 2026-12-17 (100 🟡, 500 ⭐, before).
    func testClassChangeCostsTwoHundredFiftyStars() throws {
        let s = try shipped()
        let stars = try XCTUnwrap(s.treasury?.stars)
        let classChange = try XCTUnwrap(s.treasury?.items.first { $0.kind == TreasuryKind.classChange.rawValue })
        XCTAssertEqual(stars.stars(for: classChange.price), 250)
    }

    // MARK: - Every rule, failing on purpose

    func testMissingShopWarns() throws {
        let report = ContentValidator.validate(try bundle(nil))
        XCTAssertEqual(report.issues.filter { $0.rule == "stars.no_shop" }.map(\.severity), [.warning])
    }

    func testFreeZlatnykIsRefused() throws {
        XCTAssertEqual(try rules(shop([20], rate: 0)), ["stars.rate_not_positive"])
        XCTAssertEqual(try rules(shop([20], rate: -5)), ["stars.rate_not_positive"])
    }

    func testTermsVersionStartsAtOne() throws {
        XCTAssertEqual(try rules(shop([20], terms: 0)), ["stars.terms_version_not_positive"])
    }

    func testEmptyShopIsRefused() throws {
        XCTAssertEqual(try rules(shop([])), ["stars.no_packs"])
    }

    func testEmptyPackIsRefused() throws {
        XCTAssertEqual(try rules(shop([0, 20])), ["stars.pack_not_positive"])
    }

    func testPacksOutOfOrderOrRepeatedAreRefused() throws {
        XCTAssertEqual(try rules(shop([50, 20])), ["stars.packs_not_ascending"])
        XCTAssertEqual(try rules(shop([20, 20, 50])), ["stars.packs_not_ascending"])
        XCTAssertEqual(try rules(shop([1, 2, 3])), [], "ascending, each once, is clean")
    }

    // MARK: - What is on sale

    /// A button or an invoice drawn before a `/reload` must not sell at the old
    /// price, nor a pack the shop no longer lists.
    func testSellsOnlyTheListedPackAtTheCurrentPrice() {
        let now = shop([20, 50, 100, 200])
        XCTAssertTrue(now.sells(zlatnyks: 100, forStars: 500))
        XCTAssertFalse(now.sells(zlatnyks: 100, forStars: 400), "the old price")
        XCTAssertFalse(now.sells(zlatnyks: 30, forStars: 150), "a pack not listed")
        XCTAssertFalse(shop([20, 50, 100, 200], rate: 6).sells(zlatnyks: 100, forStars: 500), "the rate moved")
    }

    // MARK: - The payload

    func testPayloadRoundTrips() {
        let offer = StarPackOffer(zlatnyks: 100, stars: 500)
        XCTAssertEqual(offer.payload, "zl:100:500")
        XCTAssertEqual(StarPackOffer(payload: offer.payload), offer)
        XCTAssertEqual(StarPackOffer(callbackTail: Substring(offer.callbackTail)), offer)
    }

    func testMalformedPayloadIsRefused() {
        for bad in ["", "zl", "zl:100", "zl:100:500:1", "xx:100:500", "zl:-100:500", "zl:+100:500",
                    "zl:0:500", "zl:100:0", "zl:1e2:500", "zl:١٠٠:500", "zl: 100:500",
                    "zl:99999999999999999999999:5"] {
            XCTAssertNil(StarPackOffer(payload: bad), "\"\(bad)\"")
        }
        XCTAssertNil(StarPackOffer(callbackTail: "100"))
        XCTAssertNil(StarPackOffer(callbackTail: "100:500:1"))
    }

    /// Telegram caps callback data at 64 bytes; the longest `stars:` button
    /// carries the largest pack.
    func testLongestCallbackFitsTelegram() throws {
        let stars = try XCTUnwrap(try shipped().treasury?.stars)
        let largest = try XCTUnwrap(stars.packs.max())
        let offer = StarPackOffer(zlatnyks: largest, stars: stars.stars(for: largest))
        XCTAssertLessThanOrEqual("stars:terms:\(stars.termsVersion):\(offer.callbackTail)".utf8.count, 64)
    }
}
