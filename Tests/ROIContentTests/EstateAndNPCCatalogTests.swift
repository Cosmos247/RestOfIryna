//
//  EstateAndNPCCatalogTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Locks the Phase 3C contract: Master, plots, fortune deck, quest pools.
//
//  Three properties in this batch cannot be seen by a round-trip and are the
//  reason most of these tests exist:
//
//  * a plot's ABSENT tuning is a value, not a gap — the DTO keeps it optional
//    even though every shipped type produces since the Training Ground
//    left the plots (2026-09-27);
//  * a fortune multiplier's no-op is 1.0, not 0, so "skip the default" cannot
//    be one condition across the effect struct;
//  * a quest objective is a tagged union whose unknown `kind` must FAIL rather
//    than decode into something completable.
//

import XCTest
@testable import ROIContent

final class EstateAndNPCCatalogTests: XCTestCase {

    // MARK: - Plot levels: absence is a value

    func testPlotRowWithoutLevelsProducesNothing() throws {
        let json = Data(#"{"type":"shrine","icon":"⛩"}"#.utf8)
        let row = try JSONDecoder().decode(PlotTypeDTO.self, from: json)
        XCTAssertTrue(row.levels.isEmpty, "no levels is how a non-producing plot is recognised")
        XCTAssertFalse(row.produces)
    }

    func testPlotLevelsSurviveTheRoundTrip() throws {
        let original = PlotFileDTO(types: [
            PlotTypeDTO(type: "farm", icon: "🌾",
                        levels: level("food.potato", 20) + [PlotLevelDTO(yield: [MaterialCostDTO(itemId: "food.potato", quantity: 24)],
                                                                          name: "homestead")]),
            PlotTypeDTO(type: "shrine", icon: "⛩")
        ], upgrade: PlotUpgradeRuleDTO(silverByStep: [50], recipesByStep: [2]), fillIntervals: 5)
        let encoder = ContentLoader.makeEncoder()
        let first = try encoder.encode(original)
        let decoded = try JSONDecoder().decode(PlotFileDTO.self, from: first)
        XCTAssertTrue(decoded.types[1].levels.isEmpty)
        XCTAssertEqual(decoded.types[0].levels[1].name, "homestead")
        XCTAssertEqual(decoded.fillIntervals, 5)
        XCTAssertEqual(try encoder.encode(decoded), first)
    }

    // MARK: - Fortune effect: per-field no-ops

    /// The trap this guards: treating 0 as "unset" for a multiplier would write
    /// nothing for a 1.0 and then decode a card that zeroes the stat it scales.
    func testFortuneMultipliersDefaultToOneNotZero() throws {
        let effect = try JSONDecoder().decode(FortuneEffectDTO.self, from: Data("{}".utf8))
        XCTAssertEqual(effect.xpMultiplier, 1.0)
        XCTAssertEqual(effect.lootChanceMultiplier, 1.0)
        XCTAssertEqual(effect.vigorDrainMultiplier, 1.0)
        XCTAssertEqual(effect.attackBonus, 0)
        XCTAssertFalse(effect.oneShotHpRestore)
    }

    func testFortuneEncoderOmitsNoOpsButKeepsRealValues() throws {
        let encoded = try ContentLoader.makeEncoder()
            .encode(FortuneEffectDTO(defenseBonus: -5, lootChanceMultiplier: 1.2))
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertTrue(text.contains("defenseBonus"))
        XCTAssertTrue(text.contains("lootChanceMultiplier"))
        XCTAssertFalse(text.contains("xpMultiplier"), "a 1.0 multiplier is a no-op and must not be written")
        XCTAssertFalse(text.contains("attackBonus"))
        XCTAssertFalse(text.contains("oneShotHpRestore"))
    }

    /// A negative bonus is meaningful data (half the deck is debuffs), so it
    /// must never be mistaken for an unset field.
    func testNegativeBonusesSurviveEncoding() throws {
        let original = FortuneEffectDTO(attackBonus: -10, defenseBonus: -10)
        let encoder = ContentLoader.makeEncoder()
        let decoded = try JSONDecoder().decode(FortuneEffectDTO.self, from: try encoder.encode(original))
        XCTAssertEqual(decoded, original)
    }

    // MARK: - Quest objective: tagged union

    func testDeliverObjectiveRoundTrips() throws {
        let json = Data(#"{"kind":"deliver","itemIds":["mat.hide"],"target":10}"#.utf8)
        let objective = try JSONDecoder().decode(QuestObjectiveDTO.self, from: json)
        XCTAssertEqual(objective.kind, .deliver)
        XCTAssertEqual(objective.itemIds, ["mat.hide"])
        XCTAssertEqual(objective.target, 10)
    }

    /// An unknown kind has to fail the load. Defaulting it would turn the job
    /// into one no hook site can ever tick.
    func testUnknownObjectiveKindFailsDecoding() {
        let json = Data(#"{"kind":"escort","target":1}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(QuestObjectiveDTO.self, from: json))
    }

    /// Each kind writes only its own half, so a deliver row carries no null
    /// `counter` and a counter row carries no empty `itemIds`.
    func testObjectiveEncodesOnlyItsOwnHalf() throws {
        let encoder = ContentLoader.makeEncoder()
        let deliver = String(decoding: try encoder.encode(
            QuestObjectiveDTO(kind: .deliver, itemIds: ["mat.hide"], target: 10)), as: UTF8.self)
        XCTAssertTrue(deliver.contains("itemIds"))
        XCTAssertFalse(deliver.contains("counter"))

        let counter = String(decoding: try encoder.encode(
            QuestObjectiveDTO(kind: .counter, counter: "beastKill", target: 5)), as: UTF8.self)
        XCTAssertTrue(counter.contains("beastKill"))
        XCTAssertFalse(counter.contains("itemIds"))
    }

    // MARK: - Fixtures

    private func bundle(master: MasterFileDTO? = nil, plots: PlotFileDTO? = nil,
                        fortune: FortuneFileDTO? = nil, quests: QuestFileDTO? = nil,
                        plotSlotsByTier: [Int] = []) -> ContentBundle {
        ContentBundle(
            manifest: ManifestDTO(schemaVersion: ContentSchema.current),
            items: [
                ItemDTO(id: "mat.hide", type: "material", tier: 1, stackable: true),
                ItemDTO(id: "food.potato", type: "food", tier: 1, stackable: true),
                ItemDTO(id: "gear.forester_hood", type: "gear", tier: 1, stackable: false, slot: "helmet",
                        maxDurability: 50)
            ],
            enemies: [], recipes: [], starterRecipeIds: [],
            estateUpgrades: EstateUpgradeFileDTO(maxTier: plotSlotsByTier.count, plotSlotsByTier: plotSlotsByTier,
                                                 progression: []),
            master: master, plots: plots, fortune: fortune, quests: quests,
            contentHash: "test"
        )
    }

    /// One enchant level, budgeted like the shipped ladder — item level 5 × the
    /// level — unless a test says otherwise.
    private func enchantStep(_ level: Int, silver: Int? = nil, itemLevel: Int? = nil) -> EnchantStepDTO {
        EnchantStepDTO(level: level, silver: silver ?? 40 * level, materialId: "mat.hide",
                       materialQty: 4 * level, itemLevel: itemLevel ?? 5 * level)
    }

    private func validMaster(cap: Int = 3, share: Double = 0.75,
                             steps: [EnchantStepDTO]? = nil) -> MasterFileDTO {
        MasterFileDTO(
            armorForSale: [MasterArmorListingDTO(itemId: "gear.forester_hood", priceSilver: 60)],
            repairCostFraction: 0.5,
            enchantCap: cap,
            enchantGrowthShare: share,
            enchantSteps: steps ?? (1...max(1, cap)).map { enchantStep($0) }
        )
    }

    /// Every type built from the fixture's two obtainable items (a plot's own
    /// output counts); the first plot leaves out the potato. The hazel stands
    /// first, granted rather than built, as in the shipped file (2026-11-01).
    private func allPlots(build: PlotBuildRuleDTO? = PlotBuildRuleDTO(firstPlotLeavesOut: ["food.potato"],
                                                                       multiplierByPlotNumber: [1, 2, 3]),
                          buildCost: [MaterialCostDTO] = [MaterialCostDTO(itemId: "mat.hide", quantity: 4),
                                                          MaterialCostDTO(itemId: "food.potato", quantity: 2)])
        -> PlotFileDTO {
        PlotFileDTO(types: [
            hazel(),
            PlotTypeDTO(type: "farm", icon: "🌾", levels: level("food.potato", 20), buildCost: buildCost),
            PlotTypeDTO(type: "forest", icon: "🪚", levels: level("mat.hide", 30), buildCost: buildCost),
            PlotTypeDTO(type: "mine", icon: "⛏", levels: level("mat.hide", 40), buildCost: buildCost),
            PlotTypeDTO(type: "coop", icon: "🐔", levels: level("food.potato", 12), buildCost: buildCost)
        ], build: build)
    }

    /// One level holding `quantity` of `itemId` a full (2026-11-11).
    private func level(_ itemId: String, _ quantity: Int) -> [PlotLevelDTO] {
        [PlotLevelDTO(yield: [MaterialCostDTO(itemId: itemId, quantity: quantity)])]
    }

    /// The plot every estate starts with, as the shipped file writes it.
    private func hazel(granted: Bool = true, buildCost: [MaterialCostDTO] = [],
                       levels: [PlotLevelDTO]? = nil) -> PlotTypeDTO {
        PlotTypeDTO(type: "hazel", icon: "🌳", levels: levels ?? level("food.potato", 5),
                    buildCost: buildCost, granted: granted)
    }

    private func rules(_ bundle: ContentBundle) -> Set<String> {
        Set(ContentValidator.validate(bundle).issues.map(\.rule))
    }

    // MARK: - Master rules

    /// The enchant is a ladder since 2026-10-06 (`spec-items.md` §11): a level
    /// carries a share of the budget curve's growth. At a share of zero the
    /// bench charges for nothing.
    func testEnchantWithNoEffectIsAnError() {
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 5, share: 0)))
            .contains("master.enchant_no_effect"))
    }

    /// Above 1 an enchanted piece outgrows the on-curve item of the level that
    /// opens it — the weapon ladder's own defect, before it was rebuilt.
    func testGrowthShareAboveOneIsAnError() {
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 5, share: 1.2)))
            .contains("master.enchant_growth_share"))
        XCTAssertFalse(rules(bundle(master: validMaster(cap: 5, share: 1.0)))
            .contains("master.enchant_growth_share"))
    }

    /// Item level 0 has no budget.
    func testEnchantItemLevelStartsAtOne() {
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 1, steps: [enchantStep(1, itemLevel: 0)])))
            .contains("master.enchant_item_level"))
        XCTAssertFalse(rules(bundle(master: validMaster(cap: 1))).contains("master.enchant_item_level"))
    }

    /// A level that budgets no higher than the last lifts nothing.
    func testEnchantLevelsMustClimb() {
        let flat = [enchantStep(1), enchantStep(2, itemLevel: 5)]
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 2, steps: flat)))
            .contains("master.enchant_item_level_not_ascending"))
        XCTAssertFalse(rules(bundle(master: validMaster(cap: 3)))
            .contains("master.enchant_item_level_not_ascending"))
    }

    /// The price is the only thing that holds an enchant level back
    /// (`spec-items.md` §11), so a price that falls opens the level above early.
    func testAnEnchantPriceThatFallsIsReported() {
        let falls = [enchantStep(1, silver: 200), enchantStep(2, silver: 150)]
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 2, steps: falls)))
            .contains("master.enchant_cost_drops"))
        XCTAssertFalse(rules(bundle(master: validMaster(cap: 3))).contains("master.enchant_cost_drops"))
    }

    /// `enchantStep` looks a level up by value, so a gap makes it unreachable.
    func testEnchantLevelGapIsAnError() {
        let steps = [enchantStep(1), enchantStep(3, silver: 90)]
        XCTAssertTrue(rules(bundle(master: validMaster(cap: 2, steps: steps)))
            .contains("master.levels_not_contiguous"))
    }

    /// Above 1.0 a full repair costs more than a new piece, so nobody repairs.
    func testRepairFractionAboveOneIsAnError() {
        let master = MasterFileDTO(armorForSale: [], repairCostFraction: 1.5, enchantCap: 1,
                                   enchantGrowthShare: 0.75,
                                   enchantSteps: [enchantStep(1)])
        XCTAssertTrue(rules(bundle(master: master)).contains("master.repair_fraction"))
    }

    /// A free weapon repair is a decision nobody has made, and a negative one pays.
    func testWeaponRepairRateMustBePositive() {
        for rate in [0, -0.5] {
            let master = MasterFileDTO(armorForSale: [], repairCostFraction: 0.5, enchantCap: 1,
                                       enchantGrowthShare: 0.75, enchantSteps: [enchantStep(1)],
                                       weaponRepairPerPoint: rate)
            XCTAssertTrue(rules(bundle(master: master)).contains("master.weapon_repair"), "\(rate)")
        }
    }

    func testArmorShopSellingANonGearItemIsAnError() {
        let master = MasterFileDTO(
            armorForSale: [MasterArmorListingDTO(itemId: "mat.hide", priceSilver: 60)],
            repairCostFraction: 0.5, enchantCap: 1, enchantGrowthShare: 0.75,
            enchantSteps: [enchantStep(1)])
        XCTAssertTrue(rules(bundle(master: master)).contains("master.not_gear"))
    }

    func testWellFormedMasterIsClean() {
        XCTAssertTrue(rules(bundle(master: validMaster())).isEmpty)
    }

    /// The lesson's fee (`spec-items.md` §9.4): zero is a free lesson, below
    /// zero the Master would pay the player to learn.
    func testNegativeLessonFeeIsAnError() {
        let master = MasterFileDTO(armorForSale: [], repairCostFraction: 0.5, enchantCap: 1,
                                   enchantGrowthShare: 0.75,
                                   enchantSteps: [enchantStep(1)],
                                   weaponLessonSilver: -1)
        XCTAssertTrue(rules(bundle(master: master)).contains("master.lesson_silver"))
    }

    // MARK: - Plot rules

    /// `PlotType` raw values are persisted in `Plot.plotType`, so a type the
    /// file forgets is a row the game can load but cannot describe.
    func testMissingPlotTypeIsAnError() {
        var types = allPlots().types
        types.removeAll { $0.type == "coop" }
        XCTAssertTrue(rules(bundle(plots: PlotFileDTO(types: types)))
            .contains("plot.type_missing"))
    }

    func testWellFormedPlotsAreClean() {
        XCTAssertTrue(rules(bundle(plots: allPlots())).isEmpty)
        XCTAssertTrue(rules(bundle(plots: allPlots(), plotSlotsByTier: [1, 2, 3])).isEmpty)
    }

    // MARK: - What a plot costs to build (2026-10-24)

    private func cost(_ itemId: String, _ quantity: Int) -> MaterialCostDTO {
        MaterialCostDTO(itemId: itemId, quantity: quantity)
    }

    /// A forgotten recipe or rule must not become a free plot.
    func testAPlotWithoutABuildCostOrRuleIsRefused() {
        XCTAssertTrue(rules(bundle(plots: allPlots(buildCost: []))).contains("plot.build_cost_missing"))
        XCTAssertTrue(rules(bundle(plots: allPlots(build: nil))).contains("plot.build_rule_missing"))
    }

    /// An item that does not exist, one nothing yields, a count below one, or
    /// the same item twice — each would leave a plot nobody can build or a
    /// claim that drains halfway.
    func testABuildCostTheGameCannotChargeIsRefused() {
        XCTAssertTrue(rules(bundle(plots: allPlots(buildCost: [cost("mat.nope", 1)])))
            .contains("reference.item.unknown"))
        // The hood exists, but this bundle sells it nowhere and drops it nowhere.
        XCTAssertTrue(rules(bundle(plots: allPlots(buildCost: [cost("gear.forester_hood", 1)])))
            .contains("plot.build_cost_unobtainable"))
        XCTAssertTrue(rules(bundle(plots: allPlots(buildCost: [cost("mat.hide", 0)])))
            .contains("ladder.quantity"))
        XCTAssertTrue(rules(bundle(plots: allPlots(buildCost: [cost("mat.hide", 2), cost("mat.hide", 3)])))
            .contains("plot.build_cost_duplicate"))
    }

    /// The table must price every plot an estate can own, never at nothing,
    /// and a later plot never cheaper than an earlier one.
    func testAMultiplierTableThatCannotPriceTheLadderIsRefused() {
        // Three slots to build at the top tier — four, less the hazel's — and
        // two prices: the third plot would repeat ×2.
        let short = PlotBuildRuleDTO(firstPlotLeavesOut: [], multiplierByPlotNumber: [1, 2])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: short), plotSlotsByTier: [1, 2, 3, 4]))
            .contains("plot.build_multiplier_short"))
        XCTAssertFalse(rules(bundle(plots: allPlots(build: short), plotSlotsByTier: [1, 2, 3]))
            .contains("plot.build_multiplier_short"))
        let zero = PlotBuildRuleDTO(firstPlotLeavesOut: [], multiplierByPlotNumber: [0, 1, 2])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: zero))).contains("plot.build_multiplier_non_positive"))
        let drops = PlotBuildRuleDTO(firstPlotLeavesOut: [], multiplierByPlotNumber: [1, 3, 2])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: drops))).contains("plot.build_multiplier_drops"))
        let flat = PlotBuildRuleDTO(firstPlotLeavesOut: [], multiplierByPlotNumber: [1, 1, 1])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: flat))).isEmpty, "a flat price is a legal choice")
    }

    /// Leaving out every material makes the first plot free; leaving out one
    /// no recipe asks for changes nothing and only warns.
    func testWhatTheFirstPlotLeavesOutIsChecked() {
        let everything = PlotBuildRuleDTO(firstPlotLeavesOut: ["mat.hide", "food.potato"], multiplierByPlotNumber: [1])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: everything))).contains("plot.build_first_plot_free"))
        let unknown = PlotBuildRuleDTO(firstPlotLeavesOut: ["mat.nope"], multiplierByPlotNumber: [1])
        XCTAssertTrue(rules(bundle(plots: allPlots(build: unknown))).contains("reference.item.unknown"))
        let unused = PlotBuildRuleDTO(firstPlotLeavesOut: ["gear.forester_hood"], multiplierByPlotNumber: [1])
        let report = ContentValidator.validate(bundle(plots: allPlots(build: unused)))
        XCTAssertTrue(report.warnings.contains { $0.rule == "plot.build_leaves_out_nothing" })
        XCTAssertTrue(report.errors.isEmpty, "\(report.errors.map(\.rule))")
    }

    // MARK: - The plot the estate grants (2026-11-01)

    /// The hazel is never built, so it has no price to forget — and the rule
    /// that refuses a free plot must not refuse it.
    func testAGrantedPlotNeedsNoBuildCost() {
        let report = ContentValidator.validate(bundle(plots: allPlots(), plotSlotsByTier: [1, 2, 3]))
        XCTAssertFalse(report.issues.contains { $0.rule == "plot.build_cost_missing" && $0.id == "hazel" })
        // Built, the same row is a free plot.
        var types = allPlots().types
        types[0] = hazel(granted: false)
        XCTAssertTrue(ContentValidator.validate(bundle(plots: PlotFileDTO(types: types, build: allPlots().build)))
            .issues.contains { $0.rule == "plot.build_cost_missing" && $0.id == "hazel" })
    }

    /// One slot for it; a price it would never be charged; a slot taken from
    /// every estate for nothing — each refused.
    func testAGrantedPlotIsHeldToItsRules() {
        var two = allPlots().types
        two[1] = PlotTypeDTO(type: "farm", icon: "🌾", levels: level("food.potato", 20), granted: true)
        XCTAssertTrue(rules(bundle(plots: PlotFileDTO(types: two, build: allPlots().build), plotSlotsByTier: [2, 3, 4]))
            .contains("plot.granted_more_than_one"))

        var priced = allPlots().types
        priced[0] = hazel(buildCost: [MaterialCostDTO(itemId: "mat.hide", quantity: 1)])
        XCTAssertTrue(rules(bundle(plots: PlotFileDTO(types: priced, build: allPlots().build)))
            .contains("plot.granted_has_build_cost"))

        var barren = allPlots().types
        barren[0] = hazel(levels: [])
        XCTAssertTrue(rules(bundle(plots: PlotFileDTO(types: barren, build: allPlots().build)))
            .contains("plot.granted_produces_nothing"))
    }

    /// The slot table counts the granted plot's slot, so tier 1 must hold it —
    /// the plot list draws only the slots a tier has.
    func testTierOneMustHoldTheGrantedPlot() {
        XCTAssertTrue(rules(bundle(plots: allPlots(), plotSlotsByTier: [0, 1, 2]))
            .contains("plot.granted_without_a_slot"))
        XCTAssertFalse(rules(bundle(plots: allPlots(), plotSlotsByTier: [1, 2, 3]))
            .contains("plot.granted_without_a_slot"))
    }

    /// Ukrainian agrees with the plot's own noun — «Шахта заповнена» but
    /// «Курник заповнений» — so every plot name declares its gender, in uk
    /// only. Missing, the ready notification falls back to masculine, which is
    /// wrong for three of the four producing plots.
    func testPlotWithoutADeclaredGenderWarns() {
        let report = ContentValidator.validate(bundle(plots: allPlots()),
                                               localizations: plotLocales(genders: ["farm": "f"]))
        XCTAssertTrue(report.issues.contains {
            $0.rule == "locale.plot_gender_missing" && $0.id == "mine"
        })
        XCTAssertFalse(report.issues.contains {
            $0.rule == "locale.plot_gender_missing" && $0.id == "farm"
        })
    }

    func testPlotGenderOutsideTheFourFormsIsAnError() {
        let report = ContentValidator.validate(
            bundle(plots: allPlots()),
            localizations: plotLocales(genders: ["farm": "f", "forest": "f", "mine": "f",
                                                 "coop": "ж"]))
        XCTAssertTrue(report.errors.contains {
            $0.rule == "locale.plot_gender_invalid" && $0.id == "coop"
        })
    }

    /// Name + desc in both locales (so the plain key check stays quiet), and
    /// whichever genders the caller wants declared, uk only.
    private func plotLocales(genders: [String: String]) -> LocaleIndex {
        let types = ["hazel", "farm", "forest", "mine", "coop"]
        var en: [String: String] = [:]
        var uk: [String: String] = [:]
        for t in types {
            en["plot.type.\(t).name"] = t
            en["plot.type.\(t).desc"] = t
            uk["plot.type.\(t).name"] = t
            uk["plot.type.\(t).desc"] = t
            if let g = genders[t] { uk["plot.type.\(t).gender"] = g }
        }
        return LocaleIndex(tables: ["en": en, "uk": uk])
    }

    // MARK: - Fortune rules

    /// The wheel rolls when either side is set, so setting one alone makes a
    /// 50/50 between that side and nothing — an authoring slip worth a warning.
    func testHalfConfiguredWheelIsAWarning() {
        let fortune = FortuneFileDTO(drawPrice: 10, dispelPrice: 30, secondDrawPrice: 20, buffDurationSeconds: 21600,
                                     cards: [FortuneCardDTO(id: "10_wheel",
                                                            effect: FortuneEffectDTO(randomSilverPositive: 30))])
        let report = ContentValidator.validate(bundle(fortune: fortune))
        XCTAssertTrue(report.warnings.contains { $0.rule == "fortune.half_wheel" })
    }

    /// The id becomes `Assets/capital/fortune/<id>.jpg`, so a separator would
    /// build a path outside the asset directory.
    func testUnsafeCardIdIsAnError() {
        let fortune = FortuneFileDTO(drawPrice: 10, dispelPrice: 30, secondDrawPrice: 20, buffDurationSeconds: 21600,
                                     cards: [FortuneCardDTO(id: "../secrets")])
        XCTAssertTrue(rules(bundle(fortune: fortune)).contains("fortune.unsafe_id"))
    }

    /// `FortuneService` subtracts the price, so a negative one would pay the
    /// player for the dispel or the second card.
    func testNegativeDispelAndSecondPricesAreErrors() {
        let fortune = FortuneFileDTO(drawPrice: 10, dispelPrice: -30, secondDrawPrice: -20, buffDurationSeconds: 21600,
                                     cards: [FortuneCardDTO(id: "0_fool")])
        let paths = ContentValidator.validate(bundle(fortune: fortune)).issues
            .filter { $0.rule == "fortune.negative_price" }.map(\.path)
        XCTAssertEqual(Set(paths), ["dispelPrice", "secondDrawPrice"])
    }

    func testZeroMultiplierIsAnError() {
        let fortune = FortuneFileDTO(drawPrice: 10, dispelPrice: 30, secondDrawPrice: 20, buffDurationSeconds: 21600,
                                     cards: [FortuneCardDTO(id: "0_fool",
                                                            effect: FortuneEffectDTO(xpMultiplier: 0))])
        XCTAssertTrue(rules(bundle(fortune: fortune)).contains("fortune.non_positive_multiplier"))
    }

    // MARK: - Quest rules

    private func pool(_ npc: String, _ ids: [String]) -> QuestPoolDTO {
        QuestPoolDTO(npc: npc, quests: ids.map {
            QuestDefDTO(id: $0,
                        objective: QuestObjectiveDTO(kind: .deliver, itemIds: ["mat.hide"], target: 3),
                        reward: QuestRewardDTO(silver: 60))
        })
    }

    private func allPools(_ overrides: [String: [String]] = [:]) -> QuestFileDTO {
        QuestFileDTO(pools: ["trader", "master", "tavern", "fortune"].map {
            pool($0, overrides[$0] ?? ["\($0).one", "\($0).two"])
        })
    }

    /// `daily` falls back to a synthetic zero-reward job on an empty pool
    /// rather than trapping, which would ship as a visible but unearnable board.
    func testEmptyPoolIsAnError() {
        XCTAssertTrue(rules(bundle(quests: allPools(["trader": []]))).contains("quest.pool_empty"))
    }

    func testMissingNPCPoolIsAnError() {
        let quests = QuestFileDTO(pools: [pool("trader", ["trader.one"]), pool("master", ["master.one"])])
        XCTAssertTrue(rules(bundle(quests: quests)).contains("quest.npc_missing"))
    }

    /// `find` is a global lookup and a stored row re-hydrates by id alone, so
    /// ids must be unique across every pool — not merely within one.
    func testDuplicateQuestIdAcrossDifferentPoolsIsAnError() {
        let quests = QuestFileDTO(pools: [
            pool("trader", ["shared.id"]), pool("master", ["shared.id"]), pool("tavern", ["tavern.one"])
        ])
        XCTAssertTrue(rules(bundle(quests: quests)).contains("identity.duplicate_id"))
    }

    func testUnknownCounterIsAnError() {
        let quests = QuestFileDTO(pools: [
            QuestPoolDTO(npc: "trader", quests: [
                QuestDefDTO(id: "trader.one",
                            objective: QuestObjectiveDTO(kind: .counter, counter: "fishCaught", target: 3),
                            reward: QuestRewardDTO(silver: 60))
            ]),
            pool("master", ["master.one"]), pool("tavern", ["tavern.one"])
        ])
        XCTAssertTrue(rules(bundle(quests: quests)).contains("enum.quest_counter.unknown"))
    }

    /// A counter job names its count on the board and in the journal, so its
    /// label must exist in both locales. Fired against a table holding the
    /// job's title and description and nothing else — the only way to know
    /// the rule is wired at all.
    func testAMissingCounterLabelIsAnError() {
        let quests = QuestFileDTO(pools: [
            QuestPoolDTO(npc: "trader", quests: [
                QuestDefDTO(id: "trader.one",
                            objective: QuestObjectiveDTO(kind: .counter, counter: "beastKill", target: 3),
                            reward: QuestRewardDTO(silver: 60))
            ])
        ])
        let present = ["quest.trader.board_title": "t", "quest.trader.one.title": "t", "quest.trader.one.desc": "d"]
        let missing = ContentValidator.validate(bundle(quests: quests),
                                                localizations: LocaleIndex(tables: ["en": present, "uk": present]))
            .errors.filter { $0.rule == "locale.key.missing" && $0.message.contains("quest.counter.beastKill") }
        XCTAssertEqual(missing.count, 2, "expected en + uk, got \(missing.map(\.file))")

        let labelled = present.merging(["quest.counter.beastKill": "k"]) { a, _ in a }
        XCTAssertFalse(ContentValidator.validate(bundle(quests: quests),
                                                 localizations: LocaleIndex(tables: ["en": labelled, "uk": labelled]))
            .errors.contains { $0.message.contains("quest.counter.") })
    }

    func testWellFormedQuestsAreClean() {
        XCTAssertTrue(rules(bundle(quests: allPools())).isEmpty)
    }

    /// The fortune teller is the fourth board since 2026-11-14
    /// (`spec-tinctures.md` §7): a file without her pool would leave her
    /// «📜 Замовлення» offering a synthetic job that pays nothing.
    func testTheFortuneTellerNeedsAPool() {
        let three = QuestFileDTO(pools: ["trader", "master", "tavern"].map { pool($0, ["\($0).one"]) })
        let found = ContentValidator.validate(bundle(quests: three)).errors
        XCTAssertTrue(found.contains { $0.rule == "quest.npc_missing" && $0.id == "fortune" },
                      "got \(found.map(\.rule))")
    }

    /// «Виплавка» counts the furnace's iron since 2026-11-14 and no job counts
    /// the ingot, so the old counter is a name no hook ticks any more; the two
    /// new ones are names a hook does tick.
    func testTheIngotCounterIsGoneAndTheNewOnesAreKnown() {
        func pools(counter: String) -> QuestFileDTO {
            QuestFileDTO(pools: [
                QuestPoolDTO(npc: "master", quests: [
                    QuestDefDTO(id: "master.one",
                                objective: QuestObjectiveDTO(kind: .counter, counter: counter, target: 2),
                                reward: QuestRewardDTO(silver: 30))
                ]),
                pool("trader", ["trader.one"]), pool("tavern", ["tavern.one"]), pool("fortune", ["fortune.one"])
            ])
        }
        XCTAssertTrue(rules(bundle(quests: pools(counter: "ironIngotForged"))).contains("enum.quest_counter.unknown"))
        for counter in ["ironSmelted", "tinctureBrewed"] {
            XCTAssertFalse(rules(bundle(quests: pools(counter: counter))).contains("enum.quest_counter.unknown"), counter)
        }
    }
}
