//
//  KingChainTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 21.09.2026.
//
//  Every rule in `validateKingChain` gets its failing case here, in the same
//  commit as the rule. A checker nobody has watched fail is a checker that
//  cannot fail — the reachability rule proved a scroll existed rather than
//  that a player could hold one, and it took months to notice.
//
//  Two of these were live defects before they were tests: `plot_type_unknown`
//  caught `"training"` where the game says `"training_ground"` on the very
//  first run against the shipped file, and `vigor_over_pool` is the rule the
//  2026-09-20 design draft broke three times.
//

import XCTest
@testable import ROIContent

final class KingChainTests: XCTestCase {

    // MARK: - Fixtures

    private func roast() -> ItemDTO {
        ItemDTO(id: "food.roasted_meat", type: "food", tier: 1, stackable: true,
                effects: [ItemEffectDTO(kind: .restoreVigor, amount: 14)], icon: "🍗")
    }

    private func lumber() -> ItemDTO {
        ItemDTO(id: "mat.pine_lumber", type: "material", tier: 1, stackable: true, icon: "🪵")
    }

    private func decree(
        _ id: String = "king.x",
        level: Int = 4,
        conditions: [KingConditionDTO] = [KingConditionDTO(kind: .reachKm, target: 3)],
        reward: KingRewardDTO = KingRewardDTO(vigor: 25)
    ) -> KingDecreeDTO {
        KingDecreeDTO(id: id, level: level, conditions: conditions, reward: reward)
    }

    /// `withGround` adds a two-level Training Ground and the technique floors
    /// it teaches at (10 and 11, the shipped pair) — everything else leaves both
    /// out, so the ground's rule stays silent.
    private func bundle(_ decrees: [KingDecreeDTO], withTuning: Bool = true,
                        withGround: Bool = false, weaponGate: Int? = nil,
                        plots: PlotFileDTO = PlotFileDTO(types: [PlotTypeDTO(type: "farm", icon: "🌾")]),
                        recipes: [RecipeDTO] = [])
        -> ContentBundle {
        ContentBundle(
            manifest: ManifestDTO(schemaVersion: ContentSchema.current),
            items: [roast(), lumber()],
            enemies: [], recipes: recipes, starterRecipeIds: [],
            weaponLadders: [WeaponLadderDTO(
                itemId: "gear.rusty_sword",
                tiers: [WeaponUpgradeStepDTO(tier: 2, requiredPlayerLevel: weaponGate,
                                             stats: GearStatsDTO(attack: 5), inputs: [])])],
            bags: BagFileDTO(maxTier: 3, capacities: [25, 35, 45],
                             progression: []),
            estateUpgrades: EstateUpgradeFileDTO(
                maxTier: 3, plotSlotsByTier: [0, 1, 2],
                progression: [EstateUpgradeStepDTO(toTier: 2, requiredPlayerLevel: 4),
                              EstateUpgradeStepDTO(toTier: 3, requiredPlayerLevel: 7)]),
            plots: plots,
            king: KingFileDTO(decrees: decrees),
            trainingGround: withGround ? TrainingGroundFileDTO(levels: [
                TrainingGroundLevelDTO(level: 1, technique: "special_atk", silverCost: 150, inputs: []),
                TrainingGroundLevelDTO(level: 2, technique: "special_def", silverCost: 400, inputs: [])
            ]) : nil,
            tuning: withTuning ? tuning(withGround: withGround) : nil,
            contentHash: "test")
    }

    private func report(_ decrees: [KingDecreeDTO], withTuning: Bool = true) -> ContentReport {
        ContentValidator.validate(bundle(decrees, withTuning: withTuning))
    }

    /// Only the chain's own rules. The fixture bundle has no classes, no
    /// technique table and one plot type, so it legitimately trips a dozen
    /// unrelated rules — asserting on `hasErrors` would test those instead.
    private func kingIssues(_ decrees: [KingDecreeDTO]) -> [ContentIssue] {
        report(decrees).issues.filter { $0.rule.hasPrefix("king.") }
    }

    private func assertRule(_ rule: String, _ decrees: [KingDecreeDTO],
                            file: StaticString = #filePath, line: UInt = #line) {
        let found = report(decrees)
        XCTAssertTrue(found.errors.contains { $0.rule == rule },
                      "expected \(rule), got \(found.errors.map(\.rule))", file: file, line: line)
    }

    // MARK: - The shape holds

    func testAWellFormedChainIsClean() {
        let chain = [
            decree("king.a", level: 1, conditions: [KingConditionDTO(kind: .reachKm, target: 3)],
                   reward: KingRewardDTO(vigor: 25)),
            decree("king.b", level: 4, conditions: [KingConditionDTO(kind: .playerLevel, target: 4)],
                   reward: KingRewardDTO(vigor: 30,
                                         food: KingFoodRewardDTO(itemId: "food.roasted_meat", quantity: 2))),
            decree("king.c", level: 4, conditions: [KingConditionDTO(kind: .estateTier, target: 2)],
                   reward: KingRewardDTO(vigor: 60)),
        ]
        let found = kingIssues(chain)
        XCTAssertTrue(found.isEmpty, "clean chain produced: \(found.map(\.rule))")
    }

    /// Derived from the conditions, never authored — a second discriminator
    /// beside them is a field that can disagree with them.
    func testLevelDecreeIsDerivedFromItsConditions() {
        XCTAssertTrue(decree(conditions: [KingConditionDTO(kind: .playerLevel, target: 4)]).isLevelDecree)
        XCTAssertFalse(decree(conditions: [KingConditionDTO(kind: .estateTier, target: 2)]).isLevelDecree)
        // The finale asks for two things; one of them is a level, so it counts.
        XCTAssertTrue(decree(level: 25, conditions: [KingConditionDTO(kind: .playerLevel, target: 25),
                                                     KingConditionDTO(kind: .bagTier, target: 3)]).isLevelDecree)
    }

    // MARK: - Every rule's failing case

    /// The one the shipped file actually broke on its first run.
    func testUnknownPlotTypeIsAnError() {
        assertRule("king.plot_type_unknown",
                   [decree(conditions: [KingConditionDTO(kind: .claimPlot, plotType: "training")])])
    }

    /// Every estate starts with its granted plot (2026-11-01), so a decree
    /// that asks for it is done the moment it opens.
    func testADecreeAskingForTheGrantedPlotIsAnError() {
        let plots = PlotFileDTO(types: [
            PlotTypeDTO(type: "hazel", icon: "🌳",
                        levels: [PlotLevelDTO(yield: [MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 5)])],
                        granted: true),
            PlotTypeDTO(type: "farm", icon: "🌾")
        ])
        let asksForHazel = [decree(conditions: [KingConditionDTO(kind: .claimPlot, plotType: "hazel")])]
        XCTAssertTrue(ContentValidator.validate(bundle(asksForHazel, plots: plots)).errors
            .contains { $0.rule == "king.plot_type_granted" })
        let asksForFarm = [decree(conditions: [KingConditionDTO(kind: .claimPlot, plotType: "farm")])]
        XCTAssertFalse(ContentValidator.validate(bundle(asksForFarm, plots: plots)).errors
            .contains { $0.rule == "king.plot_type_granted" })
    }

    /// The grant clamps to the pool, so anything above it is a number the
    /// player is shown and never receives.
    func testVigorAboveThePoolIsAnError() {
        // Level 4 pool is 100 + 5×4 = 120.
        assertRule("king.vigor_over_pool", [decree(level: 4, reward: KingRewardDTO(vigor: 300))])
    }

    func testVigorNearThePoolIsAWarning() {
        let found = kingIssues([decree(level: 4, reward: KingRewardDTO(vigor: 100))])
        XCTAssertEqual(found.map(\.rule), ["king.vigor_near_pool"])
        XCTAssertEqual(found.first?.severity, .warning)
    }

    /// 2026-09-21, the owner's call: an unpaid step is a screen the player taps
    /// through for nothing, so the chain does not carry one.
    func testADecreeThatPaysNothingIsAnError() {
        assertRule("king.empty_reward", [decree(reward: KingRewardDTO())])
    }

    func testADecreeWithNoConditionIsAnError() {
        assertRule("king.no_conditions", [decree(conditions: [])])
    }

    /// The array order is the order the player walks it.
    func testAChainThatStepsBackwardsIsAnError() {
        assertRule("king.chain_out_of_order",
                   [decree("king.a", level: 7), decree("king.b", level: 4)])
    }

    func testALevelDecreeMustAgreeWithItsOwnLevel() {
        assertRule("king.level_decree_disagrees",
                   [decree(level: 4, conditions: [KingConditionDTO(kind: .playerLevel, target: 7)])])
    }

    /// Filed below the level the estate tier itself requires, the decree could
    /// never be completed where it sits.
    func testAnEstateTierBeforeItsOwnGateIsAnError() {
        assertRule("king.estate_tier_before_its_gate",
                   [decree(level: 2, conditions: [KingConditionDTO(kind: .estateTier, target: 2)])])
    }

    /// The Training Ground's twin of the estate rule. «Наука бою» and «Перший
    /// прийом» sat at level 9 against a floor of 10 for a day with nothing to
    /// say so: building the ground is buying its first level, and no technique
    /// can be learned below the lowest floor the ground teaches.
    func testATrainingGroundDecreeBelowItsFloorIsAnError() {
        for kind in [KingConditionDTO.Kind.buildTrainingGround, .learnTechnique] {
            let found = ContentValidator.validate(bundle(
                [decree(level: 9, conditions: [KingConditionDTO(kind: kind)])], withGround: true))
            XCTAssertTrue(found.errors.contains { $0.rule == "king.technique_before_its_floor" },
                          "\(kind.rawValue) at level 9: got \(found.errors.map(\.rule))")
        }
    }

    /// At the floor itself the decree can be met, and must pass.
    func testATrainingGroundDecreeAtItsFloorIsClean() {
        for kind in [KingConditionDTO.Kind.buildTrainingGround, .learnTechnique] {
            let found = ContentValidator.validate(bundle(
                [decree(level: 10, conditions: [KingConditionDTO(kind: kind)])], withGround: true))
            XCTAssertFalse(found.issues.contains { $0.rule == "king.technique_before_its_floor" },
                           "\(kind.rawValue) at level 10")
        }
    }

    func testTiersOutsideTheirLaddersAreErrors() {
        assertRule("king.estate_tier_out_of_range",
                   [decree(level: 9, conditions: [KingConditionDTO(kind: .estateTier, target: 9)])])
        assertRule("king.weapon_tier_out_of_range",
                   [decree(conditions: [KingConditionDTO(kind: .weaponTier, target: 5)])])
        assertRule("king.bag_tier_out_of_range",
                   [decree(conditions: [KingConditionDTO(kind: .bagTier, target: 6)])])
    }

    /// The twin of `king.estate_tier_before_its_gate`. Its absence is how
    /// «Гострий край» shipped at level 4 asking for a rung no level-4 player
    /// could buy (`spec-items.md` §9.1).
    func testWeaponDecreeBelowItsGateIsAnError() {
        let early = ContentValidator.validate(bundle(
            [decree(level: 4, conditions: [KingConditionDTO(kind: .weaponTier, target: 2)])], weaponGate: 5))
        XCTAssertTrue(early.errors.contains { $0.rule == "king.weapon_tier_before_its_gate" })
        let onTime = ContentValidator.validate(bundle(
            [decree(level: 5, conditions: [KingConditionDTO(kind: .weaponTier, target: 2)])], weaponGate: 5))
        XCTAssertFalse(onTime.issues.contains { $0.rule == "king.weapon_tier_before_its_gate" })
    }

    /// The four rules that had no failing case until the 2026-10-04 audit found
    /// them — the header of this file promised one for every rule.
    func testLevelBelowOneIsAnError() {
        assertRule("king.level_below_one", [decree(level: 0)])
    }

    func testNegativeRewardIsAnError() {
        assertRule("king.reward_negative", [decree(reward: KingRewardDTO(vigor: 25, silver: -10))])
    }

    func testFoodRewardWithoutAQuantityIsAnError() {
        assertRule("king.reward_food_quantity",
                   [decree(reward: KingRewardDTO(vigor: 25,
                                                 food: KingFoodRewardDTO(itemId: "food.roasted_meat", quantity: 0)))])
    }

    func testMaterialWithoutAQuantityIsAnError() {
        assertRule("king.material_quantity",
                   [decree(conditions: [KingConditionDTO(
                       kind: .warehouseMaterials,
                       materials: [MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 0)])])])
    }

    // MARK: - Iron, ore and plot levels (2026-11-14, `king.md` §6)

    private func ladder(_ levels: Int) -> [PlotLevelDTO] {
        (1...levels).map { _ in PlotLevelDTO(yield: [MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 5)]) }
    }

    /// A built farm of three levels beside a granted hazel of six, so an
    /// untyped decree is held to the BUILT ladder and a named one to its own.
    private var leveledPlots: PlotFileDTO {
        PlotFileDTO(types: [PlotTypeDTO(type: "farm", icon: "🌾", levels: ladder(3)),
                            PlotTypeDTO(type: "hazel", icon: "🌳", levels: ladder(6), granted: true)])
    }

    private func recipe(_ category: String) -> RecipeDTO {
        RecipeDTO(id: "recipe.\(category)", category: category,
                  inputs: [RecipeIngredientDTO(itemId: "mat.pine_lumber", quantity: 1)],
                  output: RecipeIngredientDTO(itemId: "mat.pine_lumber", quantity: 1))
    }

    private func chainRules(_ decrees: [KingDecreeDTO], plots: PlotFileDTO? = nil,
                            recipes: [RecipeDTO] = []) -> [String] {
        ContentValidator.validate(bundle(decrees, plots: plots ?? leveledPlots, recipes: recipes))
            .errors.map(\.rule).filter { $0.hasPrefix("king.") }
    }

    /// Level 1 is where every plot starts, so it asks nothing; above the
    /// ladder it can never be met. Untyped, the ceiling is the BUILT ladder —
    /// the granted hazel's six levels do not lift it.
    func testAPlotLevelOutsideItsLadderIsAnError() {
        let rule = "king.plot_level_out_of_range"
        for target in [1, 4] {
            XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: target)])])
                .contains(rule), "untyped target \(target)")
        }
        for target in [2, 3] {
            XCTAssertFalse(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: target)])])
                .contains(rule), "untyped target \(target)")
        }
        // A named type is held to its own ladder.
        XCTAssertFalse(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 3, plotType: "farm")])])
            .contains(rule))
        XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 4, plotType: "farm")])])
            .contains(rule))
    }

    /// `plot_level` counts BUILT plots (`king.md` §6.4): named, the granted hazel
    /// would be counted after all — refused, as `claim_plot` refuses it.
    func testAPlotLevelOnTheGrantedTypeIsAnError() {
        let rule = "king.plot_type_granted"
        XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 2, plotType: "hazel")])])
            .contains(rule))
        XCTAssertFalse(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 2, plotType: "farm")])])
            .contains(rule))
        XCTAssertFalse(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 2)])])
            .contains(rule), "untyped already leaves the hazel out")
    }

    /// `plot_level` reads a plot type, so naming one is not a foreign field —
    /// but an unknown one is still an error.
    func testAPlotLevelDecreeMayNameItsType() {
        let named = chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 2, plotType: "farm")])])
        XCTAssertFalse(named.contains("king.plot_type_unused"), "got \(named)")
        XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel, target: 2, plotType: "orchard")])])
            .contains("king.plot_type_unknown"))
    }

    /// The smelt stands in the workshop, and the fixture's workshop (estate T3,
    /// `EstateTierGates.workshop`) is bought at player level 7.
    func testASmeltDecreeBelowTheWorkshopIsAnError() {
        let smelt = [KingConditionDTO(kind: .smeltIron, target: 5)]
        let furnace = [recipe("furnace")]
        XCTAssertTrue(chainRules([decree(level: 6, conditions: smelt)], recipes: furnace)
            .contains("king.smelt_before_the_workshop"))
        XCTAssertFalse(chainRules([decree(level: 7, conditions: smelt)], recipes: furnace)
            .contains("king.smelt_before_the_workshop"))
    }

    /// A smelt or a brew counts what one category of recipe makes; with none of
    /// that category the decree waits forever.
    func testAnAskNoRecipeMakesIsAnError() {
        let kitchenOnly = [recipe("kitchen")]
        XCTAssertTrue(chainRules([decree(level: 8, conditions: [KingConditionDTO(kind: .smeltIron, target: 5)])],
                                 recipes: kitchenOnly).contains("king.ask_without_a_recipe"))
        XCTAssertTrue(chainRules([decree(level: 9, conditions: [KingConditionDTO(kind: .brewTincture)])],
                                 recipes: kitchenOnly).contains("king.ask_without_a_recipe"))
        XCTAssertFalse(chainRules([decree(level: 8, conditions: [KingConditionDTO(kind: .smeltIron, target: 5)])],
                                  recipes: [recipe("furnace")]).contains("king.ask_without_a_recipe"))
        XCTAssertFalse(chainRules([decree(level: 9, conditions: [KingConditionDTO(kind: .brewTincture)])],
                                  recipes: [recipe("tincture")]).contains("king.ask_without_a_recipe"))
    }

    /// The smelt is counted, the brew is a one-shot — and the counted kinds
    /// need their target as every other counted kind does.
    func testTheNewKindsCountAsTheyShould() {
        XCTAssertTrue(chainRules([decree(level: 8, conditions: [KingConditionDTO(kind: .smeltIron)])],
                                 recipes: [recipe("furnace")]).contains("king.condition_target_missing"))
        XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(kind: .plotLevel)])])
            .contains("king.condition_target_missing"))
        XCTAssertTrue(chainRules([decree(level: 9, conditions: [KingConditionDTO(kind: .brewTincture, target: 1)])],
                                 recipes: [recipe("tincture")]).contains("king.condition_target_unused"))
    }

    /// Since 2026-11-14 a field another kind reads is refused on EVERY kind; a
    /// `claim_plot` carrying materials used to pass, because only the kinds
    /// without a case of their own were asked.
    func testAClaimCarryingMaterialsIsAnError() {
        XCTAssertTrue(chainRules([decree(conditions: [KingConditionDTO(
            kind: .claimPlot, materials: [MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 1)])])])
            .contains("king.materials_unused"))
    }

    func testEncodingKeepsAPlotLevelsType() throws {
        let data = try JSONEncoder().encode(KingConditionDTO(kind: .plotLevel, target: 4, plotType: "farm"))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("farm") && text.contains("4"), text)
    }

    // MARK: - Re-seating a chain that gained decrees (2026-11-14)

    /// `a b c d` → `a x b c y d`: every player keeps the decree they hold, so a
    /// player past an insertion skips it, and nobody walks a passed decree again.
    func testAnInsertionKeepsEveryPlayerOnTheirOwnDecree() {
        let old = ["a", "b", "c", "d"], new = ["a", "x", "b", "c", "y", "d"]
        XCTAssertEqual((0..<old.count).map { KingChainReseat.positionKeepingDecree($0, oldOrder: old, newOrder: new) },
                       [0, 2, 3, 5])
        XCTAssertEqual(KingChainReseat.skipped(0, oldOrder: old, newOrder: new), [])
        XCTAssertEqual(KingChainReseat.skipped(1, oldOrder: old, newOrder: new), ["x"])
        XCTAssertEqual(KingChainReseat.skipped(3, oldOrder: old, newOrder: new), ["x", "y"])
        // Finished stays finished, whatever was added.
        XCTAssertEqual(KingChainReseat.positionKeepingDecree(4, oldOrder: old, newOrder: new), 6)
        // The other shape would have walked the same player through b and c again.
        XCTAssertEqual(KingChainReseat.position(3, oldOrder: old, newOrder: new), 1)
    }

    /// A decree the new order dropped falls back to `position`, which never
    /// skips one.
    func testADroppedDecreeFallsBackToTheNoSkipSeat() {
        let old = ["a", "b", "c"], new = ["a", "x", "c"]
        XCTAssertEqual(KingChainReseat.positionKeepingDecree(1, oldOrder: old, newOrder: new),
                       KingChainReseat.position(1, oldOrder: old, newOrder: new))
    }

    // MARK: - Re-seating a reordered chain

    /// `a b c d e` → `a c d b e`: `b` moved later. Nobody skips a decree, and a
    /// player who had passed `b` meets it once more.
    func testReseatNeverSkipsADecree() {
        let old = ["a", "b", "c", "d", "e"], new = ["a", "c", "d", "b", "e"]
        for position in 0...old.count {
            let seat = KingChainReseat.position(position, oldOrder: old, newOrder: new)
            let done = Set(old.prefix(position))
            // Everything before the new seat was done under the old order.
            XCTAssertTrue(new.prefix(seat).allSatisfy(done.contains), "position \(position)")
        }
        XCTAssertEqual(KingChainReseat.position(1, oldOrder: old, newOrder: new), 1)   // on b → on c, b still ahead
        XCTAssertEqual(KingChainReseat.position(2, oldOrder: old, newOrder: new), 1)   // on c → on c
        XCTAssertEqual(KingChainReseat.askedAgain(2, oldOrder: old, newOrder: new), ["b"])
        XCTAssertEqual(KingChainReseat.position(4, oldOrder: old, newOrder: new), 4)   // on e → on e
        XCTAssertEqual(KingChainReseat.askedAgain(4, oldOrder: old, newOrder: new), [])
    }

    func testFinishedChainStaysFinishedUnlessADecreeIsNew() {
        XCTAssertEqual(KingChainReseat.position(3, oldOrder: ["a", "b", "c"], newOrder: ["a", "c", "b"]), 3)
        XCTAssertEqual(KingChainReseat.position(3, oldOrder: ["a", "b", "c"], newOrder: ["a", "x", "b", "c"]), 1)
    }

    func testUnknownMaterialAndEmptyMaterialsAreErrors() {
        assertRule("king.material_unknown",
                   [decree(conditions: [KingConditionDTO(
                       kind: .warehouseMaterials,
                       materials: [MaterialCostDTO(itemId: "mat.ghost", quantity: 5)])])])
        assertRule("king.materials_empty",
                   [decree(conditions: [KingConditionDTO(kind: .warehouseMaterials)])])
    }

    func testFoodRewardMustBeFood() {
        assertRule("king.reward_food_unknown",
                   [decree(reward: KingRewardDTO(food: KingFoodRewardDTO(itemId: "food.ghost", quantity: 1)))])
        assertRule("king.reward_food_not_food",
                   [decree(reward: KingRewardDTO(food: KingFoodRewardDTO(itemId: "mat.pine_lumber", quantity: 1)))])
    }

    /// A counted kind without its target would complete on the first tick; a
    /// one-shot kind carrying one reads as a threshold nothing enforces.
    func testTargetPresenceMustMatchTheKind() {
        assertRule("king.condition_target_missing",
                   [decree(conditions: [KingConditionDTO(kind: .reachKm)])])
        assertRule("king.condition_target_unused",
                   [decree(conditions: [KingConditionDTO(kind: .cookDish, target: 3)])])
    }

    func testFieldsThatBelongToAnotherKindAreErrors() {
        assertRule("king.plot_type_unused",
                   [decree(conditions: [KingConditionDTO(kind: .cookDish, plotType: "farm")])])
        assertRule("king.materials_unused",
                   [decree(conditions: [KingConditionDTO(
                       kind: .cookDish,
                       materials: [MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 1)])])])
    }

    func testDuplicateDecreeIdIsAnError() {
        assertRule("identity.duplicate_id", [decree("king.a"), decree("king.a")])
    }

    // MARK: - The keys the palace card prints

    /// Required only since the palace screen landed (2026-09-21). Both of
    /// these fire against a locale table that is missing exactly one key,
    /// which is the only way to know the rule is wired at all.
    func testAMissingDecreeNameIsAnError() {
        let decrees = [decree("king.a", conditions: [KingConditionDTO(kind: .cookDish)])]
        let locales = LocaleIndex(tables: [
            "en": ["king.a.desc": "d", "king.cond.cook_dish": "c"],
            "uk": ["king.a.desc": "д", "king.cond.cook_dish": "к"],
        ])
        let found = ContentValidator.validate(bundle(decrees), localizations: locales)
        let missing = found.errors.filter { $0.rule == "locale.key.missing" && $0.id == "king.a" }
        XCTAssertEqual(missing.count, 2, "expected en + uk, got \(missing.map(\.file))")
        XCTAssertTrue(missing.allSatisfy { $0.message.contains("king.a.name") })
    }

    func testAMissingConditionLabelIsAnError() {
        let decrees = [decree("king.a", conditions: [KingConditionDTO(kind: .claimPlot, plotType: "farm")])]
        let locales = LocaleIndex(tables: [
            "en": ["king.a.name": "n", "king.a.desc": "d"],
            "uk": ["king.a.name": "н", "king.a.desc": "д"],
        ])
        let found = ContentValidator.validate(bundle(decrees), localizations: locales)
        XCTAssertTrue(found.errors.contains {
            $0.rule == "locale.key.missing" && $0.message.contains("king.cond.claim_plot.farm")
        }, "got \(found.errors.map(\.message))")
    }

    // MARK: - Wire format

    /// An unknown kind FAILS rather than defaulting: a silently dropped
    /// condition turns a decree into one that completes itself.
    func testUnknownConditionKindFailsToDecode() {
        let json = Data("""
        {"decrees":[{"id":"king.x","level":1,
          "conditions":[{"kind":"solve_a_riddle"}],"reward":{"vigor":10}}]}
        """.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(KingFileDTO.self, from: json))
    }

    /// Encoding writes only the half that belongs to the kind, so a decree file
    /// round-trips without growing null fields on every row.
    func testEncodingOmitsFieldsTheKindDoesNotUse() throws {
        let encoder = ContentLoader.makeEncoder()
        let oneShot = try encoder.encode(KingConditionDTO(kind: .cookDish))
        XCTAssertFalse(String(decoding: oneShot, as: UTF8.self).contains("target"))
        let counted = try encoder.encode(KingConditionDTO(kind: .reachKm, target: 3))
        XCTAssertFalse(String(decoding: counted, as: UTF8.self).contains("materials"))
        let reward = try encoder.encode(KingRewardDTO(vigor: 25))
        let text = String(decoding: reward, as: UTF8.self)
        XCTAssertFalse(text.contains("silver"))
        XCTAssertFalse(text.contains("food"))
    }

    /// The pool curve has ONE implementation, and the validator reads it rather
    /// than keeping a second copy of `100 + 5 × level`.
    func testPoolCurveIsSharedWithProgression() {
        let pool = VigorPoolDTO(base: 100, perLevel: 5)
        XCTAssertEqual(pool.maxVigor(at: 1), 105)
        XCTAssertEqual(pool.maxVigor(at: 25), 225)
        XCTAssertEqual(pool.maxVigor(at: 0), 100)
    }

    // MARK: - Tuning fixture

    /// Only `progression.vigorPool` is read by these rules, but
    /// `TuningBundleDTO` is all-or-nothing, so the rest is filled with the
    /// shipped values and never consulted.
    private func tuning(withGround: Bool = false) -> TuningBundleDTO {
        TuningBundleDTO(
            combat: CombatTuningDTO(
                hitChance: HitChanceDTO(base: 85, min: 40, max: 95),
                curves: CombatCurvesDTO(
                    mitigation: MitigationCurveDTO(cap: 0.70, kBase: 46.65, kPerLevel: 8.017),
                    dodge: RatingCurveDTO(scale: 55, kBase: 43.32, kPerLevel: 3.682),
                    crit: RatingCurveDTO(scale: 50, kBase: 51.89, kPerLevel: 3.213),
                    accuracy: RatingCurveDTO(scale: 30, kBase: 33.38, kPerLevel: 1.457)),
                levelDiff: LevelDiffDTO(perLevel: 0.06, min: 0.25, max: 2.5),
                estateScaling: EstateScalingDTO(perTier: 0.1),
                critMultiplier: 1.5, variance: VarianceDTO(min: 0.9, max: 1.1),
                defendChipFraction: 0.3, trainingDummyEnemyId: "enemy.x",
                techniques: withGround
                    ? [TechniqueTuningDTO(kind: "special_atk", requiredLevel: 10, secondUseAtLevel: 17),
                       TechniqueTuningDTO(kind: "special_def", requiredLevel: 11, secondUseAtLevel: 20)]
                    : [],
                stances: StanceSectionDTO(durationRounds: 3, defaultActivationVigor: 4, byId: []),
                specialAttack: [],
                specialDefense: SpecialDefenseSectionDTO(
                    effectPersistRounds: 1, ironBulwarkChipFraction: 0.5,
                    shadowVeilDodgeMultiplier: 2.0, shadowVeilChipFraction: 0.15,
                    mirrorWardReflectFraction: 0.5, byClass: []),
                flee: FleeSectionDTO(maxFailures: 4, byClass: []),
                defend: DefendTuningDTO(archerChipMultiplier: 0.5, archerDodgeMultiplier: 1.5,
                                        mageBarrierDamageFraction: 0.4, mageChipMultiplier: 0.5)),
            vigor: VigorTuningDTO(
                drain: VigorDrainDTO(walkRoom: 2, walkRoomDoubleSpeed: 4, combatRound: 2,
                                     combatAttack: 2, combatDefend: 1, combatFlee: 3, idle: 0),
                starvation: StarvationDTO(statPenalty: 0.25, hpDrainPercent: 0.05),
                healing: HealingTuningDTO(regenPerMinute: 0.1, maxIdleMinutes: 1440)),
            exploration: ExplorationTuningDTO(
                eventWeightTotal: 100, tripDamagePercent: 0.05,
                weightTiers: [EventWeightTierDTO(priorVisits: 0, nothing: 5, loot: 45,
                                                 encounter: 40, trip: 10)],
                passive: PassiveExpeditionTuningDTO(xpMultiplier: 0.7, lootMultiplier: 1.0,
                                                    freshStepCount: 1,
                                                    weights: EventWeightsDTO(nothing: 25, loot: 45,
                                                                             encounter: 20, trip: 10))),
            progression: ProgressionTuningDTO(
                maxLevel: 40,
                xpCurve: XPCurveDTO(coefficient: 11.4, exponent: 3.30, floorPerLevel: 120),
                mobXP: MobXPDTO(coefficient: 13, exponent: 1.55),
                xpLevelDiff: XPLevelDiffDTO(perLevel: 0.08, min: 0.10, max: 1.00),
                statGrowth: StatGrowthDTO(hpPerLevel: 0.056, attackPerLevel: 0.1,
                                          ratingPerLevel: 0.085),
                vigorPool: VigorPoolDTO(base: 100, perLevel: 5),
                classes: [], warehouseCapByEstateLevel: [200]),
            economy: EconomyTuningDTO(
                gear: GearEconomyDTO(repairMaxShave: 1, salvageFraction: 0.5,
                                     wearBudget: WearBudgetDTO(victory: 1, defeat: 3, flee: 2)),
                questRewards: QuestRewardTuningDTO(silverPerLevel: 0.015, xpExponent: 1.25)),
            time: TimeTuningDTO(
                scale: 1,
                gameTime: GameTimeDTO(
                    travelMinutes: 2,
                    passiveExpedition: PassiveExpeditionTimeDTO(unitsPerStep: 5, secondsPerUnit: 60),
                    plotIntervalSeconds: 3600,
                    plotSweeper: PlotSweeperDTO(intervalDivisor: 12, minSeconds: 60)),
                realTime: RealTimeDTO(tradeLobbyTTL: 180, tradeSessionTTL: 300,
                                      tradeSweepInterval: 30, tavernDeletableAfter: 86460,
                                      tavernSweepInterval: 1800, dayRolloverHour: 12,
                                      dayTimeZoneId: "Europe/Kyiv")))
    }
}
