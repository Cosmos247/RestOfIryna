//
//  FortuneDeckTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The tarot's odds by level (2026-12-27): no Devil and no Death below level 10, the two
//  cards that spare Vigor down to 2% together from level 20, everything else
//  alike. The numbers are the owner's picks and pinned here on the shipped deck.
//

import XCTest
@testable import ROIContent
import ROISim

final class FortuneDeckTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private let savers = ["7_chariot", "12_hanged_man"]
    private let late = ["13_death", "15_devil"]

    private func shipped() throws -> ContentBundle { try ContentLoader.load(from: Self.contentRoot) }
    private func deck() throws -> [FortuneCardDTO] { try XCTUnwrap(shipped().fortune).cards }

    private func saverChance(_ cards: [FortuneCardDTO], _ level: Int) -> Double {
        savers.reduce(0) { $0 + FortuneDeck.chance(of: $1, in: cards, atLevel: level) }
    }

    func testTheDevilAndDeathComeOnlyFromTen() throws {
        let cards = try deck()
        XCTAssertEqual(cards.filter { $0.minLevel > 1 }.map(\.id), late)
        for id in late {
            for level in 1...9 { XCTAssertEqual(FortuneDeck.chance(of: id, in: cards, atLevel: level), 0, "\(id) at \(level)") }
            XCTAssertEqual(FortuneDeck.chance(of: id, in: cards, atLevel: 10), 1.0 / 22, accuracy: 1e-9)
        }
        // The eighteen that do not fade share what the two leave.
        XCTAssertEqual(FortuneDeck.chance(of: "19_sun", in: cards, atLevel: 1), 20.0 / 22 / 18, accuracy: 1e-9)
    }

    /// The table the owner picked from (variant «Б»), to a tenth of a percent.
    func testTheVigorSaversGrowRare() throws {
        let cards = try deck()
        for (level, percent) in [(10, 9.1), (12, 7.7), (15, 5.7), (17, 4.2), (20, 2.0), (30, 2.0), (40, 2.0)] {
            XCTAssertEqual(saverChance(cards, level) * 100, percent, accuracy: 0.05, "level \(level)")
        }
        for level in 10..<20 { XCTAssertLessThan(saverChance(cards, level + 1), saverChance(cards, level)) }
    }

    /// «Не треба давати Колісниці чи повішеному збільшеного шансу» (the owner):
    /// what the Devil and Death leave a beginner goes past these two, so neither
    /// is ever likelier than one card in the whole deck.
    func testTheVigorSaversAreNeverLikelierThanTheyWere() throws {
        let cards = try deck()
        for id in savers {
            for level in 1...10 { XCTAssertEqual(FortuneDeck.chance(of: id, in: cards, atLevel: level), 1.0 / 22, accuracy: 1e-9, "\(id) at \(level)") }
            for level in 11...40 { XCTAssertLessThan(FortuneDeck.chance(of: id, in: cards, atLevel: level), 1.0 / 22, "\(id) at \(level)") }
        }
    }

    /// A deck with nobody to inherit is dealt by its own weights.
    func testADeckOfFadingCardsAlone() {
        let fade = FortuneFadeDTO(fromLevel: 10, toLevel: 20, weight: 0.2)
        let cards = [FortuneCardDTO(id: "a", fade: fade), .init(id: "b", minLevel: 5, fade: fade)]
        XCTAssertEqual(FortuneDeck.weights(of: cards, atLevel: 1), [1, 0])
        XCTAssertEqual(FortuneDeck.weights(of: cards, atLevel: 5), [1, 1])
    }

    /// Nothing else moves with the level: every other card weighs 1, the two
    /// that fill the pool at once too (asked, and left as they were).
    func testEveryOtherCardIsAlikeAtEveryLevel() throws {
        let cards = try deck()
        XCTAssertEqual(cards.count, 22)
        for card in cards where !(savers + late).contains(card.id) {
            for level in 1...40 { XCTAssertEqual(card.weight(atLevel: level), 1, "\(card.id) at \(level)") }
        }
        for level in 1...40 {
            XCTAssertEqual(cards.reduce(0) { $0 + FortuneDeck.chance(of: $1.id, in: cards, atLevel: level) }, 1, accuracy: 1e-9)
        }
    }

    /// The roll itself: many draws at a level give the chances above, and a
    /// card out of the deck never comes.
    func testTheRollFollowsTheWeights() throws {
        let cards = try deck()
        var rng = SplitMix64(seed: 27)
        let runs = 40_000
        for level in [5, 15, 25] {
            let weights = FortuneDeck.weights(of: cards, atLevel: level)
            var counts: [String: Int] = [:]
            for _ in 0..<runs {
                let index = try XCTUnwrap(FortuneDeck.index(weights: weights, roll: .random(in: 0..<1, using: &rng)))
                counts[cards[index].id, default: 0] += 1
            }
            for card in cards {
                XCTAssertEqual(Double(counts[card.id] ?? 0) / Double(runs),
                               FortuneDeck.chance(of: card.id, in: cards, atLevel: level), accuracy: 0.006, "\(card.id) at \(level)")
            }
            if level < 10 { for id in late { XCTAssertNil(counts[id], id) } }
        }
    }

    func testTheEdgesOfARoll() {
        let weights = [0, 1, 0, 0.5, 0]
        XCTAssertEqual(FortuneDeck.index(weights: weights, roll: 0), 1, "a card out of the deck is not the first")
        XCTAssertEqual(FortuneDeck.index(weights: weights, roll: 0.66), 1)
        XCTAssertEqual(FortuneDeck.index(weights: weights, roll: 0.67), 3)
        XCTAssertEqual(FortuneDeck.index(weights: weights, roll: 1), 3, "nor the last")
        XCTAssertNil(FortuneDeck.index(weights: [0, 0], roll: 0.5))
        XCTAssertNil(FortuneDeck.index(weights: [], roll: 0.5))
    }

    /// A card with neither field is written and read as it always was.
    func testTheWireForm() throws {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        XCTAssertEqual(try decoder.decode(FortuneCardDTO.self, from: Data(#"{"id":"x"}"#.utf8)), FortuneCardDTO(id: "x"))
        let plain = try XCTUnwrap(String(data: encoder.encode(FortuneCardDTO(id: "x")), encoding: .utf8))
        XCTAssertFalse(plain.contains("minLevel") || plain.contains("fade"))
        let card = FortuneCardDTO(id: "x", minLevel: 10, fade: .init(fromLevel: 10, toLevel: 20, weight: 0.2))
        XCTAssertEqual(try decoder.decode(FortuneCardDTO.self, from: encoder.encode(card)), card)
    }

    // MARK: - The validator

    private func rules(_ change: ([FortuneCardDTO]) -> [FortuneCardDTO]) throws -> [String] {
        let s = try shipped()
        let f = try XCTUnwrap(s.fortune)
        let bundle = ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
            recipes: s.recipes, rarities: s.rarities, budget: s.budget, starterRecipeIds: s.starterRecipeIds,
            weaponLadders: s.weaponLadders, bags: s.bags, estateUpgrades: s.estateUpgrades, trader: s.trader,
            fortune: FortuneFileDTO(drawPrice: f.drawPrice, dispelPrice: f.dispelPrice, secondDrawPrice: f.secondDrawPrice,
                                    buffDurationSeconds: f.buffDurationSeconds, cards: change(f.cards), buys: f.buys),
            tuning: s.tuning, contentHash: "test")
        return ContentValidator.validate(bundle, localizations: nil).issues
            .filter { $0.file == "fortune.json" }.map(\.rule)
    }

    func testEachRuleFailsOnItsMistake() throws {
        XCTAssertEqual(try rules { $0 }, [])
        func plus(_ card: FortuneCardDTO) throws -> [String] { try rules { $0 + [card] } }
        XCTAssertEqual(try plus(.init(id: "x", minLevel: 0)), ["fortune.min_level"])
        XCTAssertEqual(try plus(.init(id: "x", minLevel: 41)), ["fortune.min_level"])
        for fade in [FortuneFadeDTO(fromLevel: 0, toLevel: 20, weight: 0.2), .init(fromLevel: 20, toLevel: 20, weight: 0.2),
                     .init(fromLevel: 10, toLevel: 20, weight: 0), .init(fromLevel: 10, toLevel: 20, weight: 1.5)] {
            XCTAssertEqual(try plus(.init(id: "x", fade: fade)), ["fortune.fade_range"], "\(fade)")
        }
        XCTAssertEqual(try rules { _ in [.init(id: "x", minLevel: 5)] }, ["fortune.deck_empty_at_level"])
    }
}
