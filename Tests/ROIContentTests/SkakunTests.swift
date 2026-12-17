//
//  SkakunTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Skakun (2026-12-17, `content/spec/spec-skakun.md`): the crossing's order
//  with it — never the wagon's pace, that is the Brychka — the one horse clock
//  with the fast part first (the spec's own example), and every validator rule
//  it added, each failing on purpose: faster than the Rysak, never faster than
//  the Brychka, cheaper than the Brychka at every length both sell.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class SkakunTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private func shipped() throws -> ContentBundle { try ContentLoader.load(from: Self.contentRoot) }

    /// The shipped bundle with only the stable's two zlatnyk hires and the
    /// Chancellery swapped.
    private func bundle(skakun: ZlatnykHireDTO?, brychka: ZlatnykHireDTO? = nil, keepShippedBrychka: Bool = true,
                        items: [TreasuryItemDTO]? = nil) throws -> ContentBundle {
        let s = try shipped()
        let stable = try XCTUnwrap(s.stable)
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, recipes: s.recipes,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            treasury: TreasuryFileDTO(items: items ?? (s.treasury?.items ?? [])),
            stable: StableFileDTO(horse: stable.horse, wagon: stable.wagon,
                                  brychka: brychka ?? (keepShippedBrychka ? stable.brychka : nil), skakun: skakun),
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

    /// The Skakun sets the 1:00 alone and comes before the Rysak; a wagon riding
    /// along sets its own pace over it, and only the Brychka speeds the wagon
    /// (`spec-skakun.md` §3.1).
    func testTheSkakunRidesAloneAndNeverSpeedsTheWagon() {
        let road = 120.0, wagon = 180.0, horse = 90.0, brychka = 60.0, skakun = 60.0
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, horse: horse, skakun: skakun), 60)
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, horse: nil, skakun: skakun), 60)
        // The plain wagon riding along: 3:00, the Skakun or not.
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: true, horse: horse, skakun: skakun), 180)
        // The Brychka riding along: its own 1:00.
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: true, horse: horse,
                                          brychka: brychka, skakun: skakun), 60)
        // The Rysak alone keeps its 1:30; no hire, the road.
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, horse: horse, skakun: nil), 90)
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false), 120)
        // Never longer than the road, whatever the data says.
        XCTAssertEqual(WagonMath.crossing(road: road, wagon: wagon, ridesAlong: false, skakun: 500), 120)
    }

    // MARK: - One clock, the fast part first

    /// §3.2's example: a Rysak until 15:00 and a 1-day Skakun bought at 13:00 →
    /// the Skakun until 13:00 tomorrow, the Rysak for two hours after it.
    func testASkakunOnARunningRysakRunsFirstAndLosesNoHour() {
        let thirteen = Date(timeIntervalSince1970: 1_800_000_000)
        let fifteen = thirteen.addingTimeInterval(2 * 3600)
        let hired = WagonMath.fastHire(clockEnd: fifteen, fastUntil: nil, now: thirteen, adding: 86_400)
        XCTAssertEqual(hired.fastUntil, thirteen.addingTimeInterval(86_400))
        XCTAssertEqual(hired.clockEnd, fifteen.addingTimeInterval(86_400))
        // A silver Rysak bought during it goes onto the clock alone: after the Skakun.
        XCTAssertEqual(WagonMath.end(after: hired.clockEnd, now: thirteen, adding: 3600),
                       hired.clockEnd.addingTimeInterval(3600))
    }

    // MARK: - The data

    func testTheShippedSkakunIsCleanAsFastAsTheBrychkaAndCheaper() throws {
        let s = try shipped()
        let skakun = try XCTUnwrap(s.stable?.skakun)
        let brychka = try XCTUnwrap(s.stable?.brychka)
        XCTAssertEqual(rules(s), [])
        XCTAssertEqual(skakun.travelSeconds, brychka.travelSeconds)             // «також бігає за хвилину»
        XCTAssertLessThan(skakun.travelSeconds, try XCTUnwrap(s.stable?.horse.travelSeconds))
        XCTAssertEqual(skakun.lengths.map(\.minutes), [day, 7 * day])  // the owner's day and week (the month dropped 12-17)
        for length in skakun.lengths {                                         // «дешевше ніж бричка»
            let same = try XCTUnwrap(brychka.lengths.first { $0.minutes == length.minutes })
            XCTAssertLessThan(length.zlatnyks, same.zlatnyks, "\(length.minutes) min")
        }
        XCTAssertEqual(s.treasury?.items.first { $0.kind == "skakun" }?.price, 0)  // its lengths price it
    }

    func testASkakunNotFasterThanTheRysakIsRefused() throws {
        let horse = try XCTUnwrap(try shipped().stable?.horse.travelSeconds)
        for seconds in [horse, horse + 30, 0] {
            // Without the Brychka, so its own rule stays silent.
            XCTAssertEqual(rules(try bundle(skakun: ZlatnykHireDTO(travelSeconds: seconds, lengths: lengths([(day, 5)])),
                                            keepShippedBrychka: false,
                                            items: (try shipped().treasury?.items ?? []).filter { $0.kind != "brychka" })),
                           ["stable.skakun_not_faster_than_rysak"], "\(seconds) s")
        }
    }

    func testASkakunFasterThanTheBrychkaIsRefusedAndAnEqualOneIsNot() throws {
        let brychka = try XCTUnwrap(try shipped().stable?.brychka)
        let prices = lengths([(day, 5), (7 * day, 30), (30 * day, 90)])
        XCTAssertEqual(rules(try bundle(skakun: ZlatnykHireDTO(travelSeconds: brychka.travelSeconds - 1, lengths: prices))),
                       ["stable.skakun_faster_than_brychka"])
        XCTAssertEqual(rules(try bundle(skakun: ZlatnykHireDTO(travelSeconds: brychka.travelSeconds, lengths: prices))), [])
    }

    func testASkakunNotCheaperThanTheBrychkaAtALengthIsRefused() throws {
        let brychka = ZlatnykHireDTO(travelSeconds: 60, lengths: lengths([(day, 10), (7 * day, 50), (30 * day, 150)]))
        func refused(_ prices: [(Int, Int)]) throws -> [String] {
            rules(try bundle(skakun: ZlatnykHireDTO(travelSeconds: 60, lengths: lengths(prices)), brychka: brychka))
        }
        XCTAssertEqual(try refused([(day, 10), (7 * day, 30), (30 * day, 90)]), ["stable.skakun_not_cheaper_than_brychka"])
        XCTAssertEqual(try refused([(day, 9), (7 * day, 49), (30 * day, 150)]), ["stable.skakun_not_cheaper_than_brychka"])
        XCTAssertEqual(try refused([(day, 9), (7 * day, 49), (30 * day, 149)]), [])
        // A length the Brychka does not sell has nothing to be cheaper than.
        XCTAssertEqual(try refused([(60, 2), (day, 5)]), [])
    }

    func testTheSkakunsLengthsFollowTheStablesRules() throws {
        func refused(_ prices: [(Int, Int)]) throws -> [String] {
            rules(try bundle(skakun: ZlatnykHireDTO(travelSeconds: 60, lengths: lengths(prices))))
        }
        XCTAssertEqual(try refused([]), ["stable.skakun_no_lengths"])
        XCTAssertEqual(try refused([(day, 0)]), ["stable.skakun_length_not_positive"])
        XCTAssertEqual(try refused([(7 * day, 30), (day, 8)]), ["stable.skakun_length_not_longer"])
        XCTAssertEqual(try refused([(day, 5), (7 * day, 5)]), ["stable.skakun_longer_not_pricier"])
        XCTAssertEqual(try refused([(day, 5), (7 * day, 40)]), ["stable.skakun_longer_not_cheaper_per_minute"])
        XCTAssertEqual(try refused([(day, 5), (7 * day, 30), (30 * day, 90)]), [])
    }

    /// A Skakun entry carries no price of its own, and one nothing prices is refused.
    func testASkakunEntryIsPricedByItsLengthsAlone() throws {
        let s = try shipped()
        let others = (s.treasury?.items ?? []).filter { $0.kind != "skakun" }
        let priced = try bundle(skakun: s.stable?.skakun,
                                items: others + [TreasuryItemDTO(id: "skakun", kind: "skakun", price: 20)])
        XCTAssertEqual(rules(priced), ["treasury.hire_has_price"])
        let unpriced = try bundle(skakun: nil, items: others + [TreasuryItemDTO(id: "skakun", kind: "skakun", price: 0)])
        XCTAssertEqual(rules(unpriced), ["treasury.hire_without_lengths"])
        XCTAssertTrue(TreasuryKind.skakun.isHire)
        XCTAssertNil(TreasuryKind.skakun.renames)
    }
}
