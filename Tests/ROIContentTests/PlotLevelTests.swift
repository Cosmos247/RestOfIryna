//
//  PlotLevelTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.11.2026.
//
//  A plot's levels (2026-11-11, `spec-progression.md` §9): the owner's ladder as
//  shipped, the arithmetic every screen reads (`PlotLevels`), and every
//  validator rule the ladder brought, each failing on a copy of the shipped
//  content broken in a temporary directory.
//

import XCTest
@testable import ROIContent

final class PlotLevelTests: XCTestCase {

    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let contentRoot = repoRoot.appendingPathComponent("content/data")
    private static let localeRoot = repoRoot.appendingPathComponent("Localizations")

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.contentRoot)
    }

    private func plots() throws -> PlotFileDTO {
        try XCTUnwrap(try shipped().plots)
    }

    /// What a full holds at each level of `type`, "15 mat.river_pebble + 6 mat.iron_ore".
    private func ladder(_ type: String) throws -> [String] {
        let row = try XCTUnwrap(try plots().type(type))
        return row.levels.map { $0.yield.map { "\($0.quantity) \($0.itemId)" }.joined(separator: " + ") }
    }

    /// The shipped content copied to a temporary directory, its JSON edited, and
    /// loaded back through the real loader.
    private func broken(_ file: String, _ change: (inout [String: Any]) throws -> Void) throws -> ContentBundle {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("PlotLevelTests-\(UUID().uuidString)")
        try fm.copyItem(at: Self.contentRoot, to: dir)
        addTeardownBlock { try? fm.removeItem(at: dir) }
        let url = dir.appendingPathComponent(file)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        try change(&object)
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        return try ContentLoader.load(from: dir)
    }

    /// The shipped content copied once and several of its files edited — for a
    /// rule that needs two files to disagree (2026-11-12).
    private func broken(_ edits: [String: (inout [String: Any]) throws -> Void]) throws -> ContentBundle {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("PlotLevelTests-\(UUID().uuidString)")
        try fm.copyItem(at: Self.contentRoot, to: dir)
        addTeardownBlock { try? fm.removeItem(at: dir) }
        for (file, change) in edits {
            let url = dir.appendingPathComponent(file)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            try change(&object)
            try JSONSerialization.data(withJSONObject: object).write(to: url)
        }
        return try ContentLoader.load(from: dir)
    }

    /// Edits one type's row of `plots.json`.
    private func brokenPlot(_ type: String, _ change: @escaping (inout [String: Any]) -> Void) throws -> ContentBundle {
        try broken("plots.json") { object in
            var types = try XCTUnwrap(object["types"] as? [[String: Any]])
            let index = try XCTUnwrap(types.firstIndex { $0["type"] as? String == type })
            change(&types[index])
            object["types"] = types
        }
    }

    private func rules(_ bundle: ContentBundle, locales: LocaleIndex? = nil) -> [String] {
        ContentValidator.validate(bundle, localizations: locales).issues.map(\.rule)
    }

    // MARK: - The owner's ladder (2026-11-11)

    /// §9.3: level 1 half the 11-10 base but the lumberyard's, the farm and the
    /// coop at ¾ of the material plots' silver, the mine's ore 6 a level.
    func testTheShippedLadderIsTheOwners() throws {
        XCTAssertEqual(try ladder("hazel").map { $0.split(separator: " ")[0] }, ["5", "6", "7", "8", "9", "10"])
        XCTAssertEqual(try ladder("farm").map { $0.split(separator: " ")[0] }, ["5", "7", "9", "11", "13", "15"])
        XCTAssertEqual(try ladder("coop").map { $0.split(separator: " ")[0] }, ["5", "7", "9", "11", "13", "15"])
        XCTAssertEqual(try ladder("forest").map { $0.split(separator: " ")[0] }, ["15", "18", "21", "24", "27", "30"])
        XCTAssertEqual(try ladder("mine"), [
            "15 mat.river_pebble",
            "18 mat.river_pebble + 6 mat.iron_ore",
            "21 mat.river_pebble + 12 mat.iron_ore",
            "24 mat.river_pebble + 18 mat.iron_ore",
            "27 mat.river_pebble + 24 mat.iron_ore",
            "30 mat.river_pebble + 30 mat.iron_ore"
        ])
        XCTAssertEqual(try plots().fillIntervals, 5)
    }

    /// The names change every two levels; the mine's follow its ore.
    func testTheShippedNamesChangeWhereTheOwnerSaid() throws {
        let p = try plots()
        func names(_ type: String) throws -> [String] {
            let row = try XCTUnwrap(p.type(type))
            return (1...6).map { PlotLevels.nameSlug(row, level: $0) ?? "-" }
        }
        XCTAssertEqual(try names("mine"), ["-", "bloomery", "bloomery", "shaft", "shaft", "shaft"])
        XCTAssertEqual(try names("farm"), ["-", "-", "homestead", "homestead", "manor_farm", "manor_farm"])
        XCTAssertEqual(try names("hazel"), ["-", "-", "hazel_grove", "hazel_grove", "nut_orchard", "nut_orchard"])
    }

    /// The step's price: the build recipe × 2 · 4 · 6 · 8 · 10, the first step
    /// without clay and iron, and 50 · 200 · 450 · 800 · 1,250 silver; the hazel
    /// its own recipe and a fifth of the silver.
    func testTheShippedStepsAreTheOwners() throws {
        let p = try plots()
        func step(_ type: String, _ level: Int) throws -> String {
            let s = try XCTUnwrap(p.stepCost(for: type, toLevel: level))
            return s.inputs.map { "\($0.quantity) \($0.itemId)" }.joined(separator: ", ") + " · \(s.silver)"
        }
        XCTAssertEqual(try step("farm", 2), "20 mat.pine_lumber, 4 mat.hide, 6 food.potato · 50")
        XCTAssertEqual(try step("farm", 3), "40 mat.pine_lumber, 8 mat.hide, 4 mat.iron, 12 food.potato · 200")
        XCTAssertEqual(try step("mine", 6), "120 mat.pine_lumber, 30 mat.hide, 20 mat.iron, 10 mat.clay · 1250")
        XCTAssertEqual(try step("hazel", 2), "10 mat.pine_lumber, 10 mat.river_pebble · 10")
        XCTAssertEqual(try step("hazel", 6), "50 mat.pine_lumber, 50 mat.river_pebble · 250")
        XCTAssertNil(p.stepCost(for: "farm", toLevel: 1), "level 1 is built, never stepped to")
        XCTAssertNil(p.stepCost(for: "farm", toLevel: 7), "past the top there is no step")
    }

    /// 4 ore and 2 boards make an iron, and the trader deals in no ore (§9.2.12).
    func testTheFurnaceIsTheOwnersAndTheTraderTakesNoOre() throws {
        let bundle = try shipped()
        let furnace = bundle.recipes.filter { $0.category == "furnace" }
        XCTAssertEqual(furnace.map(\.id), ["recipe.smelt_iron"])
        XCTAssertEqual(furnace.first?.inputs.map { "\($0.quantity) \($0.itemId)" },
                       ["4 mat.iron_ore", "2 mat.pine_lumber"])
        XCTAssertEqual(furnace.first?.output.itemId, "mat.iron")
        XCTAssertFalse(try XCTUnwrap(bundle.trader).listings.contains { $0.itemId == "mat.iron_ore" })
    }

    /// The owner's 2026-11-12 changes: the ingot is 10 iron and 2 boards, made in
    /// the workshop beside the smelt (iron first on its list), and the trader
    /// only buys it.
    func testTheIngotIsTheOwnersAndTheTraderOnlyBuysIt() throws {
        let bundle = try shipped()
        let ingot = try XCTUnwrap(bundle.recipes.first { $0.id == "recipe.iron_ingot" })
        XCTAssertEqual(ingot.category, "forge")
        XCTAssertEqual(ingot.inputs.map { "\($0.quantity) \($0.itemId)" }, ["10 mat.iron", "2 mat.pine_lumber"])
        let workshop = bundle.recipes.filter { ["forge", "furnace"].contains($0.category) }.map(\.id)
        XCTAssertEqual(workshop, ["recipe.smelt_iron", "recipe.iron_ingot"])
        let row = try XCTUnwrap(try XCTUnwrap(bundle.trader).listings.first { $0.itemId == "mat.iron_ingot" })
        XCTAssertFalse(row.sold, "the trader no longer sells the ingot")
        XCTAssertNil(row.buyPacketSilver)
        XCTAssertEqual(row.sellPacketSilver, 120, "the owner's price: its parts are worth 104 to him, buying them costs 208")
        // A row he only buys is no way to come by the ingot: without its recipe,
        // a step that asks for one could never be paid.
        let noRecipe = try broken([
            "recipes.json": { object in
                let recipes = try XCTUnwrap(object["recipes"] as? [[String: Any]])
                object["recipes"] = recipes.filter { $0["id"] as? String != "recipe.iron_ingot" }
            },
            "plots.json": { object in
                var types = try XCTUnwrap(object["types"] as? [[String: Any]])
                let index = try XCTUnwrap(types.firstIndex { $0["type"] as? String == "hazel" })
                types[index]["upgradeRecipe"] = [["itemId": "mat.iron_ingot", "quantity": 1]]
                object["types"] = types
            }
        ])
        XCTAssertTrue(rules(noRecipe).contains("plot.upgrade_recipe_unobtainable"))
    }

    // MARK: - The growth (§9.4)

    /// A stream holding N a full grows one every fill ÷ N, rounded down.
    func testGrowthAtANonWholeRate() {
        let fill = 5.0 * 3600
        XCTAssertEqual([0.0, 1, 2, 3, 4, 5].map { PlotLevels.grown(quantity: 7, elapsed: $0 * 3600, fill: fill) },
                       [0, 1, 2, 4, 5, 7])
        XCTAssertEqual(PlotLevels.grown(quantity: 12, elapsed: 25 * 60, fill: fill), 1, "one every 25 minutes")
        XCTAssertEqual(PlotLevels.grown(quantity: 12, elapsed: 25 * 60 - 1, fill: fill), 0)
        XCTAssertEqual(PlotLevels.grown(quantity: 7, elapsed: 99 * 3600, fill: fill), 7, "capped at the full")
        XCTAssertEqual(PlotLevels.grown(quantity: 7, elapsed: -60, fill: fill), 0)
        XCTAssertEqual(PlotLevels.grown(quantity: 7, elapsed: 60, fill: 0), 0)
    }

    /// A partial harvest keeps the part-grown unit: 2 an hour taken at 1 h 20 min
    /// gives 2 and keeps the 20 minutes of the third.
    func testAPartialHarvestKeepsThePartGrownUnit() {
        let fill = 5.0 * 3600
        XCTAssertEqual(PlotLevels.leftover(quantities: [10], elapsed: 80 * 60, fill: fill), 20 * 60, accuracy: 0.001)
        // Re-growing from the kept time grants nothing twice.
        XCTAssertEqual(PlotLevels.grown(quantity: 10, elapsed: 20 * 60, fill: fill), 0)
        XCTAssertEqual(PlotLevels.grown(quantity: 10, elapsed: 30 * 60, fill: fill), 1, "the third, ten minutes later")
    }

    /// Streams that SHARE a clock keep the shorter leftover, so neither is
    /// granted a unit twice. 18 and 6 a full, taken at 70 minutes: 4 pebbles (3⅓
    /// minutes into the fifth) and 1 ore (20 minutes into the second). Shipped
    /// content never shares one since 2026-11-12 (two clocks, at most two
    /// streams), but the function's contract stands.
    func testTwoStreamsKeepTheShorterLeftover() {
        let fill = 5.0 * 3600
        let kept = PlotLevels.leftover(quantities: [18, 6], elapsed: 70 * 60, fill: fill)
        XCTAssertEqual(kept, 70 * 60 - 4 * fill / 18, accuracy: 0.001)
        XCTAssertEqual(PlotLevels.grown(quantity: 18, elapsed: kept, fill: fill), 0)
        XCTAssertEqual(PlotLevels.grown(quantity: 6, elapsed: kept, fill: fill), 0)
    }

    /// A full plot grows nothing, so it keeps nothing.
    func testAFullPlotKeepsNothing() {
        let fill = 5.0 * 3600
        XCTAssertEqual(PlotLevels.leftover(quantities: [10], elapsed: fill, fill: fill), 0)
        XCTAssertEqual(PlotLevels.leftover(quantities: [18, 6], elapsed: 9 * 3600, fill: fill), 0)
        let full = PlotLevels.kept([18, 6], elapsedMain: fill, elapsedSecond: 9 * 3600, fill: fill)
        XCTAssertEqual(full, PlotLevels.Kept(main: 0, second: 0))
    }

    // MARK: - Two clocks (2026-11-12, the owner's «Окремий годинник»)

    /// Harvests `quantities` after each of `intervals` (seconds) on the plot's
    /// two clocks, as `PlotService.harvest` does: what each stream gave, and
    /// what stands on the plot after the last one.
    private func harvests(_ quantities: [Int], every intervals: [Double],
                          fill: Double = 5 * 3600) -> (taken: [Int], standing: [Int]) {
        var main = 0.0, second = 0.0
        var taken = [Int](repeating: 0, count: quantities.count)
        for interval in intervals {
            main += interval
            second += interval
            let got = PlotLevels.amounts(quantities, elapsedMain: main, elapsedSecond: second, fill: fill)
            guard got.contains(where: { $0 > 0 }) else { continue }   // nothing to take: the harvest is refused
            for index in quantities.indices { taken[index] += got[index] }
            let kept = PlotLevels.kept(quantities, elapsedMain: main, elapsedSecond: second, fill: fill)
            main = kept.main
            second = kept.second ?? kept.main
        }
        return (taken, PlotLevels.amounts(quantities, elapsedMain: main, elapsedSecond: second, fill: fill))
    }

    /// The Рудня (18 🪨 + 6 🟤 a full) harvested every half hour for three hours
    /// gives its three ore — on one shared clock it gave none.
    func testTheOreKeepsItsOwnClock() {
        let result = harvests([18, 6], every: Array(repeating: 30 * 60, count: 6))
        XCTAssertEqual(result.taken, [10, 3])
    }

    /// Nothing a stream grows is lost, however often it is harvested: on every
    /// two-stream level of the shipped mine, what the harvests took plus what
    /// stands equals what grew, for both streams.
    func testTwoClocksLoseNothing() throws {
        let mine = try XCTUnwrap(try plots().type("mine"))
        var seed: UInt64 = 2026_11_12
        func next() -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int(seed >> 33)
        }
        for (index, level) in mine.levels.enumerated() where level.yield.count == 2 {
            // Whole seconds from a minute to four hours: a stream never reaches
            // its full, so the cap — which stops a full plot by design — never binds.
            let intervals = (0..<400).map { _ in Double(60 + next() % (4 * 3600 - 60)) }
            let quantities = level.yield.map(\.quantity)
            let result = harvests(quantities, every: intervals)
            let total = Int(intervals.reduce(0, +))
            for stream in quantities.indices {
                XCTAssertEqual(result.taken[stream] + result.standing[stream], quantities[stream] * total / (5 * 3600),
                               "level \(index + 1), stream \(stream)")
            }
        }
    }

    /// A harvest that takes nothing from the second stream leaves its clock where
    /// it was: the Рудня at 20 minutes on the main clock and 40 on the second
    /// gives one pebble and no ore, and the ore keeps all its 40 minutes.
    func testAnUntouchedSecondClockStays() {
        let fill = 5.0 * 3600
        XCTAssertEqual(PlotLevels.amounts([18, 6], elapsedMain: 20 * 60, elapsedSecond: 40 * 60, fill: fill), [1, 0])
        let kept = PlotLevels.kept([18, 6], elapsedMain: 20 * 60, elapsedSecond: 40 * 60, fill: fill)
        XCTAssertEqual(kept.main, 20 * 60 - fill / 18, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(kept.second), 40 * 60, accuracy: 0.001)
    }

    /// A one-stream level has no second clock: it follows the main one, which is
    /// where the ore a later level adds starts from.
    func testAOneStreamLevelHasNoSecondClock() {
        XCTAssertNil(PlotLevels.kept([15], elapsedMain: 70 * 60, elapsedSecond: 70 * 60, fill: 5 * 3600).second)
    }

    /// Past the top a plot reads its top; below 1 it reads level 1.
    func testARowIsClampedToTheLadder() throws {
        let row = try XCTUnwrap(try plots().type("farm"))
        XCTAssertEqual(PlotLevels.row(row, level: 0)?.yield.first?.quantity, 5)
        XCTAssertEqual(PlotLevels.row(row, level: 9)?.yield.first?.quantity, 15)
        XCTAssertNil(PlotLevels.row(PlotTypeDTO(type: "shrine", icon: "⛩"), level: 1))
    }

    // MARK: - The validator (each rule on a broken copy)

    func testTheShippedLadderIsValid() throws {
        let issues = ContentValidator.validate(try shipped(),
                                               localizations: try LocaleIndex(rootPath: Self.localeRoot.path)).issues
        XCTAssertTrue(issues.filter { $0.rule.hasPrefix("plot.") || $0.rule.hasPrefix("furnace.") }.isEmpty, "\(issues)")
    }

    func testAStreamThatShrinksIsRefused() throws {
        let bundle = try brokenPlot("mine") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[5]["yield"] = [["itemId": "mat.river_pebble", "quantity": 20], ["itemId": "mat.iron_ore", "quantity": 30]]
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_stream_drops"))
    }

    /// Two clocks, so at most two streams (2026-11-12).
    func testAThirdStreamIsRefused() throws {
        let bundle = try brokenPlot("mine") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[5]["yield"] = [["itemId": "mat.river_pebble", "quantity": 30], ["itemId": "mat.iron_ore", "quantity": 30],
                                  ["itemId": "mat.clay", "quantity": 3]]
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_streams_over_two"))
        XCTAssertFalse(rules(try shipped()).contains("plot.level_streams_over_two"))
    }

    func testAStreamThatDisappearsIsRefused() throws {
        let bundle = try brokenPlot("mine") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[5]["yield"] = [["itemId": "mat.river_pebble", "quantity": 30]]
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_stream_drops"))
    }

    func testAMainStreamThatChangesIsRefused() throws {
        let bundle = try brokenPlot("farm") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[2]["yield"] = [["itemId": "food.duck_egg", "quantity": 9], ["itemId": "food.potato", "quantity": 9]]
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_main_stream_changes"))
    }

    func testALevelThatYieldsNothingIsRefused() throws {
        let bundle = try brokenPlot("coop") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[3]["yield"] = [[String: Any]]()
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_yields_nothing"))
    }

    func testAMalformedNameIsRefused() throws {
        let bundle = try brokenPlot("farm") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[2]["name"] = "хутір!"
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.level_name_malformed"))
    }

    func testANameWithoutCopyIsRefused() throws {
        let bundle = try brokenPlot("farm") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[2]["name"] = "nowhere_in_the_locales"
            row["levels"] = levels
        }
        let found = rules(bundle, locales: try LocaleIndex(rootPath: Self.localeRoot.path))
        XCTAssertTrue(found.contains("locale.key.missing"))
        XCTAssertTrue(found.contains("locale.plot_gender_invalid"))
    }

    func testANeverBuiltTypeWithLevelsNeedsAnUpgradeRecipe() throws {
        let bundle = try brokenPlot("hazel") { row in row.removeValue(forKey: "upgradeRecipe") }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_recipe_missing"))
        // The build recipe's guards hold for it too (2026-11-12): a line listed
        // twice, and an item nothing yields.
        let twice = try brokenPlot("hazel") { row in
            row["upgradeRecipe"] = [["itemId": "mat.pine_lumber", "quantity": 5], ["itemId": "mat.pine_lumber", "quantity": 5]]
        }
        XCTAssertTrue(rules(twice).contains("plot.upgrade_recipe_duplicate"))
        let nowhere = try broken([
            "items.json": { object in
                var items = try XCTUnwrap(object["items"] as? [[String: Any]])
                items.append(["id": "mat.test_nowhere", "type": "material", "tier": 1, "stackable": true, "rarity": "common", "icon": "❔"])
                object["items"] = items
            },
            "plots.json": { object in
                var types = try XCTUnwrap(object["types"] as? [[String: Any]])
                let index = try XCTUnwrap(types.firstIndex { $0["type"] as? String == "hazel" })
                types[index]["upgradeRecipe"] = [["itemId": "mat.test_nowhere", "quantity": 1]]
                object["types"] = types
            }
        ])
        XCTAssertTrue(rules(nowhere).contains("plot.upgrade_recipe_unobtainable"))
        XCTAssertFalse(rules(try shipped()).contains { $0.hasPrefix("plot.upgrade_recipe_") })
    }

    func testLevelsWithoutAnUpgradeRuleAreRefused() throws {
        let bundle = try broken("plots.json") { $0.removeValue(forKey: "upgrade") }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_rule_missing"))
    }

    func testAFreeStepIsRefused() throws {
        let bundle = try broken("plots.json") { object in
            object["upgrade"] = ["silverByStep": [50, 0, 450, 800, 1250], "recipesByStep": [2, 4, 6, 8, 10]]
        }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_non_positive"))
    }

    func testAStepCheaperThanTheOneBeforeWarns() throws {
        let bundle = try broken("plots.json") { object in
            object["upgrade"] = ["silverByStep": [50, 200, 450, 800, 1250], "recipesByStep": [2, 4, 3, 8, 10]]
        }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_cost_drops"))
    }

    func testAFullHoldingNothingIsRefused() throws {
        let bundle = try brokenPlot("farm") { row in
            var levels = row["levels"] as! [[String: Any]]
            levels[1]["yield"] = [["itemId": "food.potato", "quantity": 0]]
            row["levels"] = levels
        }
        XCTAssertTrue(rules(bundle).contains("plot.capacity"))
    }

    func testAFreeStepOfATypesOwnSilverIsRefused() throws {
        let bundle = try brokenPlot("hazel") { row in row["upgradeSilver"] = [10, 40, 0, 160, 250] }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_silver_non_positive"))
        // An empty table would make every step free; a short one repeats its
        // last price (2026-11-12).
        XCTAssertTrue(rules(try brokenPlot("hazel") { row in row["upgradeSilver"] = [Int]() }).contains("plot.upgrade_silver_empty"))
        XCTAssertTrue(rules(try brokenPlot("hazel") { row in row["upgradeSilver"] = [10] }).contains("plot.upgrade_steps_short"))
        XCTAssertFalse(rules(try shipped()).contains("plot.upgrade_silver_empty"))
    }

    func testAnEmptyStepTableIsRefused() throws {
        let bundle = try broken("plots.json") { object in
            object["upgrade"] = ["silverByStep": [Int](), "recipesByStep": [2, 4, 6, 8, 10]]
        }
        XCTAssertTrue(rules(bundle).contains("plot.upgrade_rule_empty"))
    }

    func testAStepTableShorterThanTheLadderWarns() throws {
        let bundle = try broken("plots.json") { object in
            object["upgrade"] = ["silverByStep": [50, 200, 450, 800, 1250], "recipesByStep": [2, 4, 6]]
        }
        let report = ContentValidator.validate(bundle, localizations: nil)
        XCTAssertTrue(report.issues.contains { $0.rule == "plot.upgrade_steps_short" && $0.severity == .warning })
        XCTAssertFalse(try rules(shipped()).contains("plot.upgrade_steps_short"))
    }

    func testAZeroFillIsRefused() throws {
        let bundle = try broken("plots.json") { $0["fillIntervals"] = 0 }
        XCTAssertTrue(rules(bundle).contains("plot.fill_intervals"))
    }

    /// Since 2026-11-13 the forest yields the ore too, so the rule is anchored on
    /// what TAKES it (no recipe but the furnace's) rather than on "only a plot
    /// yields it", which the forest switched off. The boards the smelt burns are
    /// every kitchen's too, and he keeps trading them — the shipped file is clean.
    func testATraderRowForTheOreIsRefused() throws {
        let bundle = try broken("trader.json") { object in
            var listings = object["listings"] as! [[String: Any]]
            listings.append(["itemId": "mat.iron_ore", "buyPacketQty": 1, "buyPacketSilver": 2,
                             "sellPacketQty": 1, "sellPacketSilver": 1])
            object["listings"] = listings
        }
        XCTAssertTrue(rules(bundle).contains("trader.lists_furnace_only_input"))
        XCTAssertFalse(rules(try shipped()).contains("trader.lists_furnace_only_input"))
    }

    /// What the trader pays for the ingot may reach, never pass, what its
    /// recipe costs bought from him: 10 iron at 20 and 2 boards at 4 = 208.
    func testTheIngotNeverPaysMoreThanItsRecipeCostsFromTheTrader() throws {
        func priced(_ silver: Int) throws -> ContentBundle {
            try broken("trader.json") { object in
                var listings = object["listings"] as! [[String: Any]]
                let index = try XCTUnwrap(listings.firstIndex { $0["itemId"] as? String == "mat.iron_ingot" })
                listings[index]["sellPacketSilver"] = silver
                object["listings"] = listings
            }
        }
        XCTAssertFalse(rules(try shipped()).contains("trader.recipe_arbitrage"))
        XCTAssertFalse(rules(try priced(208)).contains("trader.recipe_arbitrage"), "even is no loop")
        XCTAssertTrue(rules(try priced(209)).contains("trader.recipe_arbitrage"))
    }

    /// Half a buy side is refused on the shipped file too.
    func testHalfABuySideIsRefused() throws {
        let bundle = try broken("trader.json") { object in
            var listings = object["listings"] as! [[String: Any]]
            let index = try XCTUnwrap(listings.firstIndex { $0["itemId"] as? String == "mat.iron_ingot" })
            listings[index]["buyPacketSilver"] = 200
            object["listings"] = listings
        }
        XCTAssertTrue(rules(bundle).contains("trader.buy_packet_half"))
    }

    /// The ore has two sources since 2026-11-13 — the mine and the forest — so
    /// the furnace goes cold only when both are gone. Either one alone lights it.
    func testAFurnaceInputNothingYieldsIsRefused() throws {
        func withoutOre(_ object: inout [String: Any]) {
            var types = object["types"] as! [[String: Any]]
            let index = types.firstIndex { $0["type"] as? String == "mine" }!
            var levels = types[index]["levels"] as! [[String: Any]]
            for i in levels.indices {
                let yield = levels[i]["yield"] as! [[String: Any]]
                levels[i]["yield"] = yield.filter { $0["itemId"] as? String != "mat.iron_ore" }
            }
            types[index]["levels"] = levels
            object["types"] = types
        }
        func forestWithoutOre(_ object: inout [String: Any]) {
            var zones = object["zones"] as! [[String: Any]]
            for i in zones.indices {
                let forage = zones[i]["forage"] as! [[String: Any]]
                zones[i]["forage"] = forage.filter { $0["itemId"] as? String != "mat.iron_ore" }
            }
            object["zones"] = zones
        }
        let neither = try broken(["plots.json": withoutOre, "zones.json": forestWithoutOre])
        XCTAssertTrue(rules(neither).contains("furnace.input_unobtainable"))
        XCTAssertFalse(rules(try broken("plots.json", withoutOre)).contains("furnace.input_unobtainable"),
                       "the forest alone still yields the ore")
        XCTAssertFalse(rules(try broken("zones.json", forestWithoutOre)).contains("furnace.input_unobtainable"),
                       "the mine alone still yields the ore")
    }
}
