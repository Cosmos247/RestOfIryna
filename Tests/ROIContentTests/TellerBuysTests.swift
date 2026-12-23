//
//  TellerBuysTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  What the fortune teller buys (`content/spec/spec-teller-buys.md`): the owner's
//  prices on the shipped bundle, the rules around them — each shown failing on a
//  list broken on purpose — and the guide's sentences about who takes a herb and
//  a trophy.
//
//  What this suite cannot reach: the list, the question and the sale live in the
//  bot target. `TODO.md` → the walk list carries them.
//

import XCTest
@testable import ROIContent
import ROISim

final class TellerBuysTests: XCTestCase {

    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.repoRoot.appendingPathComponent("content/data"))
    }

    /// The owner's prices (2026-12-23: the proposal of 12-21 whole, the claw
    /// derived from it), in the order her list shows them.
    func testThePricesAreTheOwners() throws {
        let buys = try XCTUnwrap(try shipped().fortune).buys
        XCTAssertEqual(buys.map { "\($0.itemId)@\($0.silver)" }, [
            "mat.herb_thyme@5", "mat.herb_st_johns_wort@7", "mat.herb_wormwood@10", "mat.herb_pasque_flower@20",
            "mat.trophy_venom@8", "mat.trophy_fang@8", "mat.trophy_feather@10", "mat.trophy_horn@12", "mat.trophy_claw@14"
        ])
    }

    /// «Зайві трави й трофеї Ворожка купує», «Крамар їх не купує»: she takes
    /// every herb, every trophy and every ingredient of her own, he takes none.
    func testSheTakesEveryHerbAndTrophyAndTheTraderNone() throws {
        let bundle = try shipped()
        let hers = Set(try XCTUnwrap(bundle.fortune).buys.map(\.itemId))
        let wild = Set(bundle.items.map(\.id).filter { $0.hasPrefix("mat.herb_") || $0.hasPrefix("mat.trophy_") })
        XCTAssertEqual(hers, wild)
        let brewed = Set(bundle.recipes.filter { $0.category == "tincture" }.flatMap { $0.inputs.map(\.itemId) })
        XCTAssertTrue(brewed.isSubset(of: hers))
        XCTAssertTrue(hers.isDisjoint(with: Set((bundle.trader?.listings ?? []).map(\.itemId))))
    }

    /// Her screens' lines stand in both languages, and the question about one
    /// unit names the thing and the price.
    func testHerLinesStandInBothLanguages() throws {
        for locale in ["uk", "en"] {
            let url = Self.repoRoot.appendingPathComponent("Localizations/\(locale).json")
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            for key in ["title", "body", "quote", "empty", "ask_one", "ask_one.tap", "button.sell_one"] {
                XCTAssertFalse((table["teller.\(key)"] ?? "").isEmpty, "\(locale) teller.\(key)")
            }
            let ask = try XCTUnwrap(table["teller.ask_one"])
            XCTAssertTrue(ask.contains("%{item}") && ask.contains("%{silver}"), locale)
        }
    }

    /// The shipped file with another list, through the real validator.
    private func rules(_ buys: [FortuneBuyDTO]) throws -> [String] {
        let s = try shipped()
        let f = try XCTUnwrap(s.fortune)
        let bundle = ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
            recipes: s.recipes, rarities: s.rarities, budget: s.budget, starterRecipeIds: s.starterRecipeIds,
            weaponLadders: s.weaponLadders, bags: s.bags, estateUpgrades: s.estateUpgrades, trader: s.trader,
            fortune: FortuneFileDTO(drawPrice: f.drawPrice, dispelPrice: f.dispelPrice, secondDrawPrice: f.secondDrawPrice,
                                    buffDurationSeconds: f.buffDurationSeconds, cards: f.cards, buys: buys),
            tuning: s.tuning, contentHash: "test")
        return ContentValidator.validate(bundle, localizations: nil).issues
            .filter { $0.file == "fortune.json" }.map(\.rule)
    }

    func testEachRuleFailsOnItsMistake() throws {
        let good = try XCTUnwrap(try shipped().fortune).buys
        XCTAssertEqual(try rules(good), [])
        XCTAssertEqual(try rules(good + [good[0]]).count, 1, "a repeat")
        XCTAssertEqual(try rules([.init(itemId: "mat.nope", silver: 5)]), ["reference.item.unknown"])
        XCTAssertEqual(try rules([.init(itemId: "mat.herb_thyme", silver: 0)]), ["fortune.buy_price"])
        // The trader sells clay at 24: she may match him, never beat him.
        XCTAssertEqual(try rules([.init(itemId: "mat.clay", silver: 24)]), [])
        XCTAssertEqual(try rules([.init(itemId: "mat.clay", silver: 25)]), ["fortune.buy_arbitrage"])
    }
}
