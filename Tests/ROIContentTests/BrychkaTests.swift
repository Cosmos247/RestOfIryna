//
//  BrychkaTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Brychka (2026-12-17, `content/spec/spec-brychka.md`): the crossing's
//  order, the one clock with the fast part first — the spec's own examples —
//  and every validator rule it added, each failing on purpose.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class BrychkaTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shipped() throws -> ContentBundle { try ContentLoader.load(from: Self.contentRoot) }

    /// The shipped bundle with only the stable and the Chancellery swapped. The
    /// Skakun (2026-12-17) is left out of both: its rules read the Brychka's
    /// numbers, and `SkakunTests` measures them.
    private func bundle(brychka: ZlatnykHireDTO?, items: [TreasuryItemDTO]? = nil) throws -> ContentBundle {
        let s = try shipped()
        let stable = try XCTUnwrap(s.stable)
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, recipes: s.recipes,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            treasury: TreasuryFileDTO(items: (items ?? (s.treasury?.items ?? [])).filter { $0.kind != "skakun" }),
            stable: StableFileDTO(horse: stable.horse, wagon: stable.wagon, brychka: brychka),
            tuning: s.tuning, contentHash: "test")
    }

    private func rules(_ bundle: ContentBundle) -> [String] {
        ContentValidator.validate(bundle).issues.map(\.rule)
            .filter { $0.hasPrefix("stable.") || $0.hasPrefix("treasury.") }
    }

    private let day = 1440
    private func lengths(_ prices: [(Int, Int)]) -> [ZlatnykHireLengthDTO] {
        prices.map { ZlatnykHireLengthDTO(minutes: $0.0, zlatnyks: $0.1) }
    }

    // MARK: - The road

    /// The wagon riding along with its Brychka part running sets the 1:00;
    /// without the wagon the Brychka is nothing; the plain wagon and the Rysak
    /// keep their order (`spec-brychka.md` §3.3).
    func testTheCrossingTakesTheBrychkaOnlyWhenItRidesAlong() {
        let road = 120.0, wagon = 180.0, horse = 90.0, brychka = 60.0
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: true, horse: horse, brychka: brychka), 60)
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, horse: horse, brychka: brychka), 90)
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, horse: nil, brychka: brychka), 120)
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: true, horse: horse, brychka: nil), 180)
        // Never longer than the road, whatever the data says.
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: true, brychka: 500), 120)
    }

    // MARK: - One clock, the fast part first

    func testABrychkaOnARunningSilverWagonRunsFirstAndLosesNoHour() {
        let d0 = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ n: Double) -> Date { d0.addingTimeInterval(n * 86_400) }
        // Silver until day 3, a 7-day Brychka bought on day 1 → fast until 8, the wagon until 10.
        let hired = WagonMath.fastHire(clockEnd: day(3), fastUntil: nil, now: day(1), adding: 7 * 86_400)
        XCTAssertEqual(hired.fastUntil, day(8))
        XCTAssertEqual(hired.clockEnd, day(10))
        // A 1-day silver hire bought during a Brychka that ends on day 7 → a plain wagon on day 7–8.
        XCTAssertEqual(WagonMath.end(after: day(7), now: day(2), adding: 86_400), day(8))
    }

    func testABrychkaOnNoWagonOrARunOutOneStartsNowAndAnotherAddsToItsEnd() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let week: TimeInterval = 7 * 86_400
        let fresh = WagonMath.fastHire(clockEnd: nil, fastUntil: nil, now: now, adding: week)
        XCTAssertEqual(fresh.fastUntil, now.addingTimeInterval(week))
        XCTAssertEqual(fresh.clockEnd, fresh.fastUntil)
        let ranOut = WagonMath.fastHire(clockEnd: now.addingTimeInterval(-60), fastUntil: now.addingTimeInterval(-60),
                                        now: now, adding: week)
        XCTAssertEqual(ranOut.fastUntil, now.addingTimeInterval(week))
        XCTAssertEqual(ranOut.clockEnd, now.addingTimeInterval(week))
        // A second Brychka while the first runs: both grow by its length; the
        // wagon never ends before the Brychka.
        let more = WagonMath.fastHire(clockEnd: fresh.clockEnd, fastUntil: fresh.fastUntil, now: now, adding: week)
        XCTAssertEqual(more.fastUntil, now.addingTimeInterval(2 * week))
        XCTAssertGreaterThanOrEqual(more.clockEnd, more.fastUntil)
    }

    // MARK: - The data

    func testTheShippedBrychkaIsCleanAndFastest() throws {
        let s = try shipped()
        let brychka = try XCTUnwrap(s.stable?.brychka)
        XCTAssertEqual(rules(s), [])
        XCTAssertLessThan(brychka.travelSeconds, try XCTUnwrap(s.stable?.horse.travelSeconds))
        XCTAssertEqual(brychka.lengths.map(\.minutes), [day, 7 * day])   // the owner's day and week (the month dropped 12-17)
        XCTAssertEqual(s.treasury?.items.first { $0.kind == "brychka" }?.price, 0)  // its lengths price it
    }

    func testABrychkaNotFasterThanTheRysakIsRefused() throws {
        let s = try shipped()
        let horse = try XCTUnwrap(s.stable?.horse.travelSeconds)
        for seconds in [horse, horse + 30, 0] {
            XCTAssertEqual(rules(try bundle(brychka: ZlatnykHireDTO(travelSeconds: seconds,
                                                                 lengths: lengths([(day, 10), (7 * day, 50)])))),
                           ["stable.brychka_not_fastest"], "\(seconds) s")
        }
    }

    func testTheBrychkasLengthsFollowTheStablesRules() throws {
        func refused(_ prices: [(Int, Int)]) throws -> [String] {
            rules(try bundle(brychka: ZlatnykHireDTO(travelSeconds: 60, lengths: lengths(prices))))
        }
        XCTAssertEqual(try refused([]), ["stable.brychka_no_lengths"])
        XCTAssertEqual(try refused([(day, 0)]), ["stable.brychka_length_not_positive"])
        XCTAssertEqual(try refused([(7 * day, 50), (day, 60)]), ["stable.brychka_length_not_longer"])
        XCTAssertEqual(try refused([(day, 10), (7 * day, 10)]), ["stable.brychka_longer_not_pricier"])
        XCTAssertEqual(try refused([(day, 10), (7 * day, 70)]), ["stable.brychka_longer_not_cheaper_per_minute"])
        XCTAssertEqual(try refused([(day, 10), (7 * day, 50), (30 * day, 150)]), [])
    }

    /// A hire carries no price of its own, and a hire nothing prices is refused.
    func testAHireEntryIsPricedByItsLengthsAlone() throws {
        let s = try shipped()
        let others = (s.treasury?.items ?? []).filter { $0.kind != "brychka" }
        let priced = try bundle(brychka: s.stable?.brychka,
                                items: others + [TreasuryItemDTO(id: "brychka", kind: "brychka", price: 20)])
        XCTAssertEqual(rules(priced), ["treasury.hire_has_price"])
        let unpriced = try bundle(brychka: nil, items: others + [TreasuryItemDTO(id: "brychka", kind: "brychka", price: 0)])
        XCTAssertEqual(rules(unpriced), ["treasury.hire_without_lengths"])
        // Every other entry still needs a price.
        let free = try bundle(brychka: s.stable?.brychka,
                              items: [TreasuryItemDTO(id: "class_change", kind: "class_change", price: 0)])
        XCTAssertEqual(rules(free), ["treasury.price_not_positive"])
    }

    /// A file entry without a price decodes as 0 — the hire's shape.
    func testAnEntryWithoutAPriceDecodesAsZero() throws {
        let json = #"{"items":[{"id":"brychka","kind":"brychka"},{"id":"class_change","kind":"class_change","price":100}]}"#
        let file = try JSONDecoder().decode(TreasuryFileDTO.self, from: Data(json.utf8))
        XCTAssertEqual(file.items.map(\.price), [0, 100])
        XCTAssertTrue(TreasuryKind.brychka.isHire)
        XCTAssertFalse(TreasuryKind.classChange.isHire)
        XCTAssertNil(TreasuryKind.brychka.renames)
    }
}
