//
//  MasterSmeltTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  The Master smelts ore for silver (`content/spec/spec-master-smelts.md`): the
//  owner's price on the shipped data, the claims the copy makes in words («Чотири
//  грудки — один шматок», «брус не потрібен»), each rule shown failing, and what
//  the card's buttons carry.
//
//  What this suite cannot reach: the card and the smelt live in the bot target.
//  `TODO.md` → the walk list carries them.
//

import XCTest
@testable import ROIContent
import ROISim

final class MasterSmeltTests: XCTestCase {

    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.repoRoot.appendingPathComponent("content/data"))
    }

    private func smelt(_ bundle: ContentBundle) throws -> (dto: MasterSmeltDTO, recipe: RecipeDTO) {
        let dto = try XCTUnwrap(bundle.master?.smelt)
        return (dto, try XCTUnwrap(bundle.recipes.first { $0.id == dto.recipeId }))
    }

    /// Four lumps of ore and 10 silver for a piece, and no board — the words on
    /// his card and in the guide say the same.
    func testThePriceIsTheOwnersAndTheWordsAreTrue() throws {
        let (dto, recipe) = try smelt(try shipped())
        XCTAssertEqual(dto.silver, 10)
        let asked = recipe.inputs.filter { dto.asks(for: $0.itemId) }
        XCTAssertEqual(asked.map { "\($0.itemId)×\($0.quantity)" }, ["mat.iron_ore×4"])
        XCTAssertEqual(recipe.output.itemId, "mat.iron")
        XCTAssertEqual(recipe.output.quantity, 1)
        XCTAssertEqual(dto.leavesOut, ["mat.pine_lumber"])
        XCTAssertTrue(recipe.inputs.contains { $0.itemId == "mat.pine_lumber" }, "the workshop still burns boards")
    }

    /// He is cheaper than buying iron, and never cheaper than the trader pays.
    func testThePriceStandsBetweenTheTradersTwo() throws {
        let bundle = try shipped()
        let (dto, _) = try smelt(bundle)
        let iron = try XCTUnwrap(bundle.trader?.listings.first { $0.itemId == "mat.iron" })
        XCTAssertGreaterThanOrEqual(dto.silver, iron.sellPacketSilver)
        XCTAssertLessThan(dto.silver, try XCTUnwrap(iron.buyPacketSilver))
    }

    private func rules(_ dto: MasterSmeltDTO) throws -> [String] {
        let s = try shipped()
        let m = try XCTUnwrap(s.master)
        let bundle = ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
            recipes: s.recipes, rarities: s.rarities, budget: s.budget, starterRecipeIds: s.starterRecipeIds,
            weaponLadders: s.weaponLadders, bags: s.bags, estateUpgrades: s.estateUpgrades, trader: s.trader,
            master: MasterFileDTO(armorForSale: m.armorForSale, repairCostFraction: m.repairCostFraction, enchantCap: m.enchantCap,
                                  enchantGrowthShare: m.enchantGrowthShare, enchantSteps: m.enchantSteps,
                                  weaponLessonSilver: m.weaponLessonSilver, smelt: dto),
            tuning: s.tuning, contentHash: "test")
        return ContentValidator.validate(bundle, localizations: nil).issues.map(\.rule).filter { $0.hasPrefix("master.smelt") }
    }

    func testEachRuleFailsOnItsMistake() throws {
        func dto(_ recipe: String = "recipe.smelt_iron", _ leavesOut: [String] = ["mat.pine_lumber"], _ silver: Int = 10) -> MasterSmeltDTO {
            MasterSmeltDTO(recipeId: recipe, leavesOut: leavesOut, silver: silver)
        }
        XCTAssertEqual(try rules(dto()), [])
        XCTAssertEqual(try rules(dto("recipe.nope")), ["master.smelt_recipe"])
        XCTAssertEqual(try rules(dto("recipe.iron_ingot")), ["master.smelt_recipe"], "the anvil's, not the furnace's")
        XCTAssertEqual(try rules(dto("recipe.smelt_iron", ["mat.clay"])), ["master.smelt_leaves_out"])
        XCTAssertEqual(try rules(dto("recipe.smelt_iron", ["mat.pine_lumber", "mat.iron_ore"])), ["master.smelt_leaves_out"])
        XCTAssertEqual(try rules(dto("recipe.smelt_iron", ["mat.pine_lumber"], 9)), ["master.smelt_arbitrage"])
        XCTAssertEqual(Set(try rules(dto("recipe.smelt_iron", ["mat.pine_lumber"], 0))), ["master.smelt_arbitrage", "master.smelt_silver"])
        XCTAssertEqual(try rules(MasterSmeltDTO(recipeId: "recipe.smelt_iron", leavesOut: ["mat.pine_lumber"], silver: 10, lessonSilver: 0)),
                       ["master.smelt_lesson"])
    }

    // MARK: - The lesson (§8)

    /// One smelt by the workshop's own recipe, and 30 silver on top, the weapon
    /// lesson's fee.
    func testTheLessonIsOneSmeltAndHisFee() throws {
        let bundle = try shipped()
        let (dto, recipe) = try smelt(bundle)
        XCTAssertEqual(dto.lessonSilver, 30)
        XCTAssertEqual(dto.lessonSilver, bundle.master?.weaponLessonSilver)
        XCTAssertEqual(recipe.inputs.map { "\($0.itemId)×\($0.quantity)" }, ["mat.iron_ore×4", "mat.pine_lumber×2"])
        // The sample the owner approved, and the second tap of a double tap.
        let held = [CraftMath.Input(need: 4, bag: 18, warehouse: 0), CraftMath.Input(need: 2, bag: 6, warehouse: 0)]
        XCTAssertGreaterThanOrEqual(CraftMath.covered(inputs: held, silver: 140, fee: dto.lessonSilver), 1)
        XCTAssertEqual(CraftMath.covered(inputs: held, silver: 29, fee: dto.lessonSilver), 0)
    }

    /// The workshop smelts only what somebody teaches: a furnace recipe he does
    /// not name would stand locked for good.
    func testAFurnaceRecipeNobodyTeachesIsReported() throws {
        let s = try shipped()
        func unreachable(_ master: MasterFileDTO?) -> [String?] {
            let bundle = ContentBundle(
                manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
                recipes: s.recipes, rarities: s.rarities, budget: s.budget, starterRecipeIds: s.starterRecipeIds,
                recipeUnlocks: s.recipeUnlocks, weaponLadders: s.weaponLadders, bags: s.bags,
                estateUpgrades: s.estateUpgrades, master: master, tuning: s.tuning, contentHash: "test")
            return ContentValidator.validate(bundle, localizations: nil).issues
                .filter { $0.rule == "reachability.recipe.unreachable" }.map(\.id)
        }
        XCTAssertEqual(unreachable(s.master), [])
        XCTAssertEqual(unreachable(nil), ["recipe.smelt_iron"])
    }

    func testTheLessonsLinesStandInBothLanguages() throws {
        for locale in ["uk", "en"] {
            let url = Self.repoRoot.appendingPathComponent("Localizations/\(locale).json")
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            for key in ["capital.master.button.smelt_lesson", "capital.master.smelt_lesson.title", "capital.master.smelt_lesson.intro",
                        "capital.master.smelt_lesson.button", "capital.master.smelt_lesson.done", "furnace.alert.not_learned"] {
                XCTAssertFalse((table[key] ?? "").isEmpty, "\(locale) \(key)")
            }
            XCTAssertTrue(try XCTUnwrap(table["capital.master.smelt_lesson.learned"]).contains("%{workshop}"), locale)
            // The modal's cap, in the units Telegram counts.
            XCTAssertLessThanOrEqual(try XCTUnwrap(table["furnace.alert.not_learned"]).utf16.count, 200, locale)
        }
    }

    /// The sample the owner approved: 18 ore and 140 silver make four pieces,
    /// and the iron always fits, because four units leave for each that comes.
    func testTheCardOffersWhatTheOreAndThePurseCover() {
        let ore = [CraftMath.Input(need: 4, bag: 18, warehouse: 0)]
        XCTAssertEqual(CraftMath.covered(inputs: ore, silver: 140, fee: 10), 4)
        XCTAssertEqual(CraftMath.covered(inputs: ore, silver: 25, fee: 10), 2, "the purse is short")
        XCTAssertEqual(CraftMath.covered(inputs: [CraftMath.Input(need: 4, bag: 2, warehouse: 0)], silver: 100, fee: 10), 0,
                       "after «Усі» the ore is gone, so the second tap no longer matches")
        let full = CraftMath.Room(bagUsed: 25, bagCap: 25, bagUnbounded: false, warehouseUsed: 0, warehouseCap: 0)
        XCTAssertEqual(CraftMath.limit(inputs: ore, outputQuantity: 1, room: full), 4)
    }

    /// «Камінь і залізо» wants his ore on the shelf, and only a warehouse
    /// condition can: the card's ⚠️ for the open decree has a decree to name.
    func testADecreeWaitsForHisOreOnTheShelf() throws {
        let bundle = try shipped()
        let (dto, recipe) = try smelt(bundle)
        let ore = try XCTUnwrap(recipe.inputs.first { dto.asks(for: $0.itemId) }).itemId
        let decrees = try XCTUnwrap(bundle.king).decrees.filter { decree in
            decree.conditions.contains { $0.materials.contains { $0.itemId == ore } }
        }
        XCTAssertEqual(decrees.map(\.id), ["king.stone_and_iron"])
        XCTAssertTrue(decrees.allSatisfy { $0.conditions.allSatisfy { $0.materials.isEmpty || $0.kind == .warehouseMaterials } })
    }

    /// Every line of his stands in both languages, and the names ride in.
    func testHisLinesStandInBothLanguages() throws {
        for locale in ["uk", "en"] {
            let url = Self.repoRoot.appendingPathComponent("Localizations/\(locale).json")
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            for key in ["button.smelt", "smelt.words", "smelt.no_room"] {
                XCTAssertFalse((table["capital.master.\(key)"] ?? "").isEmpty, "\(locale) \(key)")
            }
            for key in ["not_the_job", "not_the_decree"] {
                XCTAssertTrue(try XCTUnwrap(table["capital.master.smelt.\(key)"]).contains("%{name}"), "\(locale) \(key)")
            }
            for (key, parts) in [("decree_shelf", ["name", "have", "need", "icon"]),
                                 ("done_wagon", ["qty", "icon", "name", "wagon_icon"]),
                                 ("done_split", ["qty", "icon", "name", "bag", "bag_icon", "wagon", "wagon_icon"])] {
                let line = try XCTUnwrap(table["capital.master.smelt.\(key)"])
                for part in parts { XCTAssertTrue(line.contains("%{\(part)}"), "\(locale) \(key) \(part)") }
            }
        }
    }
}
