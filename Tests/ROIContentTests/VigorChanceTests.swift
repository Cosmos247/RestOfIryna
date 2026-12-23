//
//  VigorChanceTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  A saving is a chance to spend nothing (`content/spec/spec-vigor-chance.md`).
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class VigorChanceTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// `runs` actions at `price`, by what luck did to each.
    private func roll(_ price: Int, spare: [Int], double: Int, runs: Int = 40_000)
    -> (mean: Double, spared: Double, plain: Double, doubled: Double) {
        var rng = SplitMix64(seed: 12_22)
        var sum = 0, spared = 0, plain = 0, doubled = 0
        for _ in 0..<runs {
            let charge = VigorMath.charge(price: price, spare: spare, double: double, using: &rng)
            sum += charge.amount
            switch charge.luck {
            case .spared:  spared += 1; XCTAssertEqual(charge.amount, 0)
            case .plain:   plain += 1; XCTAssertEqual(charge.amount, price)
            case .doubled: doubled += 1; XCTAssertEqual(charge.amount, price * 2)
            }
        }
        let n = Double(runs)
        return (Double(sum) / n, Double(spared) / n, Double(plain) / n, Double(doubled) / n)
    }

    /// The owner's table for an attack at 2.
    func testTheAverages() {
        XCTAssertEqual(VigorMath.average(price: 2, spare: [], double: 0), 2)
        XCTAssertEqual(VigorMath.average(price: 2, spare: [50], double: 0), 1, "a card")
        XCTAssertEqual(VigorMath.average(price: 2, spare: [50, 50], double: 0), 0.5, "two of 50%: 25% of the price")
        XCTAssertEqual(VigorMath.average(price: 2, spare: [25], double: 0), 1.5, "the tincture, 25% since 2026-12-23")
        XCTAssertEqual(VigorMath.average(price: 2, spare: [50, 25], double: 0), 0.75, "a card and the tincture")
        XCTAssertEqual(VigorMath.average(price: 2, spare: [], double: 50), 3, "the Devil")
        XCTAssertEqual(VigorMath.average(price: 2, spare: [25], double: 50), 2.25, "the tincture against the Devil")
        XCTAssertEqual(VigorMath.average(price: 1, spare: [50], double: 0), 0.5, "a Defend spares too now")
        XCTAssertEqual(VigorMath.average(price: 3, spare: [50], double: 0), 1.5, "a flee, half and not a third")
    }

    func testTheRollsLandOnTheAverages() {
        for (spare, double) in [([50], 0), ([50, 25], 0), ([], 50), ([25], 50)] {
            XCTAssertEqual(roll(2, spare: spare, double: double).mean,
                           VigorMath.average(price: 2, spare: spare, double: double), accuracy: 0.04, "\(spare) \(double)")
        }
    }

    /// The tincture is asked first, the Devil only about what it did not spare:
    /// 25% nothing, 37.5% the price, 37.5% twice.
    func testTheTinctureIsAskedBeforeTheDevil() {
        let out = roll(2, spare: [25], double: 50)
        XCTAssertEqual(out.spared, 0.25, accuracy: 0.01)
        XCTAssertEqual(out.plain, 0.375, accuracy: 0.01)
        XCTAssertEqual(out.doubled, 0.375, accuracy: 0.01)
    }

    func testNoChanceAndNoPriceRollNothing() {
        let plain = roll(2, spare: [], double: 0, runs: 200)
        XCTAssertEqual(plain.plain, 1)
        var rng = SplitMix64(seed: 1)
        XCTAssertEqual(VigorMath.charge(price: 0, spare: [50], double: 50, using: &rng),
                       VigorMath.Charge(amount: 0, luck: .plain), "a free action is not a lucky one")
    }

    /// The shipped cards read as chances: the Chariot and the Hanged Man spare,
    /// the Devil doubles, and nobody else touches Vigor.
    func testTheShippedCards() throws {
        let content = GameContent(try ContentLoader.load(from: Self.root.appendingPathComponent("content/data")))
        let cards = try XCTUnwrap(content.fortune).cards
        func ids(_ chance: (Double) -> Int) -> [String: Int] {
            cards.reduce(into: [:]) { out, card in
                let percent = chance(card.effect.vigorDrainMultiplier)
                if percent > 0 { out[card.id] = percent }
            }
        }
        XCTAssertEqual(ids(VigorMath.spareChance), ["7_chariot": 50, "12_hanged_man": 50])
        XCTAssertEqual(ids(VigorMath.doubleChance), ["15_devil": 50])
    }

    /// A road is planned with the Devil in it and no saver: 2 → 3, a ration's 1 → 2.
    func testARoadIsPlannedWithoutLuck() {
        XCTAssertEqual(VigorMath.plannedCost(price: 2, double: 0), 2)
        XCTAssertEqual(VigorMath.plannedCost(price: 2, double: 50), 3)
        XCTAssertEqual(VigorMath.plannedCost(price: 1, double: 50), 2)
    }

    /// Twice the price is the most a chance can cost.
    func testACardThatCostsMoreThanTwiceIsRefused() throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("chance-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: Self.root.appendingPathComponent("content/data"), to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let url = copy.appendingPathComponent("fortune.json")
        let shipped = try String(contentsOf: url, encoding: .utf8)
        let broken = shipped.replacingOccurrences(of: "\"vigorDrainMultiplier\" : 1.5", with: "\"vigorDrainMultiplier\" : 2.5")
        XCTAssertNotEqual(broken, shipped)
        try broken.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertTrue(ContentValidator.validate(try ContentLoader.load(from: copy)).errors
            .contains { $0.rule == "fortune.vigor_chance_range" })
    }

    /// Pacing over ground walked twice must not feed anyone, a card's 50% and the
    /// shipped tincture's chance at work together: a step costs more on average
    /// than what lies there raw is worth.
    func testWornGroundDoesNotPayForTheStep() throws {
        let bundle = try ContentLoader.load(from: Self.root.appendingPathComponent("content/data"))
        let content = GameContent(bundle)
        let tuning = try XCTUnwrap(content.tuning)
        let worn = try XCTUnwrap(tuning.exploration.weightTiers.first { $0.priorVisits == 2 })
        let bottle = try XCTUnwrap(content.itemsById["potion.thyme_strong"]?.effects.first { $0.kind == .vigorThrift }).amount
        let step = VigorMath.average(price: tuning.vigor.drain.walkRoom, spare: [50, bottle], double: 0)
        for zone in try XCTUnwrap(bundle.zones).zones {
            let total = Double(zone.forage.reduce(0) { $0 + $1.weight })
            let perFind = zone.forage.reduce(0.0) { sum, entry in
                let vigor = content.itemsById[entry.itemId]?.effects.filter { $0.kind == .restoreVigor }.reduce(0) { $0 + $1.amount } ?? 0
                return sum + Double(entry.weight) / total * Double(vigor) * 1.5   // 1–2 a find
            }
            XCTAssertLessThan(perFind * Double(worn.loot) / Double(tuning.exploration.eventWeightTotal), step, zone.id)
        }
    }
}
