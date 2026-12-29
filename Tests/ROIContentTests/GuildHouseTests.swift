//
//  GuildHouseTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The guild's house (`content/spec/spec-guild-house.md`): the owner's table on
//  the shipped content, each rule failing on its mistake, and the arithmetic of
//  the heap, the week and the tag.
//

import XCTest
@testable import ROIContent

final class GuildHouseTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.root.appendingPathComponent("content/data"))
    }

    // MARK: - The owner's numbers

    func testTheShippedHouseIsTheOwners() throws {
        let guild = try XCTUnwrap(try shipped().guild)
        XCTAssertEqual([guild.foundLevelGate, guild.foundCost, guild.joinLevelGate, guild.tagLength], [10, 3000, 10, 3])
        XCTAssertEqual(guild.levels.map(\.memberCap), [12, 14, 16, 18, 20])
        XCTAssertEqual(guild.levels.map(\.vaultUnitCap), [1000, 1200, 1400, 1600, 1800])
        XCTAssertEqual(guild.levels.map(\.maxOfficers), [2, 2, 2, 2, 2], "two at every level, the owner's word")
        XCTAssertEqual(guild.levels.map { $0.cost?.silver }, [nil, 2000, 6000, 12000, 24000])
        XCTAssertEqual(guild.levels.map { $0.cost?.inputs.map { "\($0.itemId)×\($0.quantity)" } ?? [] },
                       [[], ["mat.pine_lumber×1000", "mat.river_pebble×600", "mat.hide×200"],
                        ["mat.pine_lumber×3000", "mat.river_pebble×2000", "mat.iron×150"],
                        ["mat.pine_lumber×6000", "mat.river_pebble×4000", "mat.clay×250"],
                        ["mat.pine_lumber×12000", "mat.river_pebble×8000", "mat.iron×600"]])
        XCTAssertEqual([guild.tableLevel, guild.boardLevel, guild.potPortions], [2, 3, 10])
        XCTAssertEqual(guild.tasks.map { "\($0.id)×\($0.share)" }, ["hunt×200", "paths×300", "jobs×10"])
        XCTAssertEqual([guild.taskCapShares, guild.taskSilver], [2, 50])
    }

    func testTheLadderIsReadByLevel() throws {
        let guild = try XCTUnwrap(try shipped().guild)
        XCTAssertEqual([0, 1, 2, 5, 9].map { guild.house(at: $0)?.memberCap }, [12, 12, 14, 20, 20], "clamped at both ends")
        XCTAssertEqual([1, 2, 4, 5, 0].map { guild.costAbove($0)?.silver }, [2000, 6000, 24000, nil, nil])
    }

    // MARK: - The rules

    private func rules(_ change: (GuildFileDTO) -> GuildFileDTO) throws -> [String] {
        let s = try shipped()
        let guild = try XCTUnwrap(s.guild)
        let bundle = ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
            recipes: s.recipes, rarities: s.rarities, budget: s.budget, starterRecipeIds: s.starterRecipeIds,
            weaponLadders: s.weaponLadders, bags: s.bags, estateUpgrades: s.estateUpgrades, guild: change(guild),
            tuning: s.tuning, contentHash: "test")
        return Array(Set(ContentValidator.validate(bundle, localizations: nil).issues.map(\.rule)
            .filter { $0.hasPrefix("guild.") })).sorted()
    }

    private func file(_ g: GuildFileDTO, join: Int? = nil, levels: [GuildLevelDTO]? = nil, table: Int? = nil, tag: Int? = nil,
                      portions: Int? = nil, tasks: [GuildTaskDTO]? = nil, cap: Int? = nil, silver: Int? = nil) -> GuildFileDTO {
        GuildFileDTO(foundCost: g.foundCost, foundLevelGate: g.foundLevelGate, joinLevelGate: join ?? g.joinLevelGate,
                     nameMinLength: g.nameMinLength, nameMaxLength: g.nameMaxLength,
                     tagLength: tag ?? g.tagLength, levels: levels ?? g.levels, tableLevel: table ?? g.tableLevel,
                     boardLevel: g.boardLevel, potPortions: portions ?? g.potPortions, tasks: tasks ?? g.tasks,
                     taskCapShares: cap ?? g.taskCapShares, taskSilver: silver ?? g.taskSilver)
    }

    func testEachRuleFailsOnItsMistake() throws {
        XCTAssertEqual(try rules { $0 }, [])
        XCTAssertEqual(try rules { self.file($0, join: 11) }, ["guild.join_gate"])
        XCTAssertEqual(try rules { self.file($0, table: 6) }, ["guild.room_level"])
        XCTAssertEqual(try rules { self.file($0, tag: 0) }, ["guild.tag_length"])
        XCTAssertEqual(try rules { self.file($0, portions: 0) }, ["guild.pot_portions"])
        XCTAssertEqual(try rules { self.file($0, cap: 0) }, ["guild.task_cap"])
        XCTAssertEqual(try rules { self.file($0, silver: 0) }, ["guild.task_silver"])
        XCTAssertEqual(try rules { self.file($0, tasks: [GuildTaskDTO(id: "raids", share: 1)]) }, ["guild.task_unknown"])
        XCTAssertEqual(try rules { self.file($0, tasks: [GuildTaskDTO(id: "hunt", share: 0)]) }, ["guild.task_share"])
        XCTAssertEqual(try rules { self.file($0, tasks: [GuildTaskDTO(id: "hunt", share: 1), GuildTaskDTO(id: "hunt", share: 2)]) },
                       ["guild.task_twice"])
    }

    func testALevelIsBuiltAndNeverShrinks() throws {
        let plank = MaterialCostDTO(itemId: "mat.pine_lumber", quantity: 5)
        func second(_ members: Int, _ inputs: [MaterialCostDTO]?, _ silver: Int = 5) -> (GuildFileDTO) -> GuildFileDTO {
            { g in
                self.file(g, levels: [g.levels[0], GuildLevelDTO(memberCap: members, maxOfficers: 3, vaultUnitCap: 1200,
                                                                 cost: inputs.map { GuildCostDTO(inputs: $0, silver: silver) }),
                                      GuildLevelDTO(memberCap: 16, maxOfficers: 4, vaultUnitCap: 1400, cost: g.levels[2].cost)])
            }
        }
        XCTAssertEqual(try rules(second(13, [plank])), [])
        XCTAssertEqual(try rules(second(9, [plank])), ["guild.level_shrinks"])
        XCTAssertEqual(try rules(second(13, nil)), ["guild.level_cost"], "nothing to fill")
        XCTAssertEqual(try rules(second(13, [])), ["guild.level_cost"])
        XCTAssertEqual(try rules(second(13, [plank], 0)), ["guild.level_cost"])
        XCTAssertEqual(try rules(second(13, [plank, plank])), ["guild.level_cost"], "named twice")
        XCTAssertEqual(try rules(second(13, [MaterialCostDTO(itemId: "gear.forester_hood", quantity: 1)])), ["guild.level_cost"])
        XCTAssertEqual(try rules { g in
            self.file(g, levels: [GuildLevelDTO(memberCap: 10, maxOfficers: 2, vaultUnitCap: 1000, cost: g.levels[1].cost)] + g.levels.dropFirst())
        }, ["guild.level_cost"], "the founding is the first level's price")
    }

    // MARK: - The heap

    func testAHeapTakesNoMoreThanIsMissingOrHeld() {
        XCTAssertEqual(GuildHeapMath.accepts(offered: 38, held: 38, have: 640, need: 1000), 38)
        XCTAssertEqual(GuildHeapMath.accepts(offered: 500, held: 500, have: 640, need: 1000), 360, "the last piece")
        XCTAssertEqual(GuildHeapMath.accepts(offered: 50, held: 38, have: 0, need: 1000), 38)
        XCTAssertEqual(GuildHeapMath.accepts(offered: 5, held: 5, have: 1000, need: 1000), 0)
        XCTAssertEqual(GuildHeapMath.accepts(offered: 5, held: 5, have: 1200, need: 1000), 0, "a price a reload lowered")
        XCTAssertEqual(GuildHeapMath.accepts(offered: -3, held: 5, have: 0, need: 10), 0)
        XCTAssertTrue(GuildHeapMath.isFull([(10, 10), (12, 10)]))
        XCTAssertFalse(GuildHeapMath.isFull([(10, 10), (9, 10)]))
        XCTAssertEqual(GuildHeapMath.worth(quantity: 10, unitPrice: 4), 40)
        XCTAssertEqual(GuildHeapMath.worth(quantity: 10, unitPrice: nil), 10, "silver, and what nobody sells")
    }

    // MARK: - The tasks

    func testATaskIsCommon() {
        let hunt = GuildTaskMath(share: 200, capShares: 2, members: 16)
        XCTAssertEqual([hunt.target, hunt.half], [3200, 100])
        XCTAssertEqual(hunt.counted(7000), 400, "one hunter counts for two shares, whatever they made")
        XCTAssertFalse(hunt.isDone([7000]))
        XCTAssertFalse(hunt.isDone(Array(repeating: 7000, count: 7)))
        XCTAssertTrue(hunt.isDone(Array(repeating: 7000, count: 8)), "half of the guild is enough")
        let done = Array(repeating: 400, count: 8)
        XCTAssertTrue(hunt.earns(mine: 100, all: done + [100]))
        XCTAssertFalse(hunt.earns(mine: 99, all: done + [99]))
        XCTAssertFalse(hunt.earns(mine: 400, all: [400]), "the guild has not finished")
        XCTAssertEqual(GuildTaskMath(share: 5, capShares: 2, members: 1).half, 3, "half of an odd share, up")
        XCTAssertEqual(GuildTaskMath(share: 10, capShares: 2, members: 0).target, 10, "never a target of nothing")
    }

    func testTheWeekRunsFromMonday() {
        // 28 December 2026 is a Monday; the stamp is the game day's, which turns at noon.
        XCTAssertEqual(GuildWeek.stamp(ofDay: "2026-12-28"), "2026-12-28")
        XCTAssertEqual(GuildWeek.stamp(ofDay: "2026-12-27"), "2026-12-21", "Sunday, and Monday before noon")
        XCTAssertEqual(GuildWeek.stamp(ofDay: "2027-01-03"), "2026-12-28", "across the year")
        XCTAssertEqual(GuildWeek.stamp(ofDay: "2027-01-04"), "2027-01-04")
        XCTAssertEqual(GuildWeek.previous("2027-01-04"), "2026-12-28")
        XCTAssertEqual(["2026-12-28", "2026-12-31", "2027-01-03"].map(GuildWeek.daysLeft(fromDay:)), [6, 3, 0])
        XCTAssertNil(GuildWeek.stamp(ofDay: "noon"))
    }

    // MARK: - The tag

    func testATagIsThreeLetters() {
        XCTAssertEqual(GuildTag.read("ввк", length: 3), "ВВК")
        XCTAssertEqual(GuildTag.read(" [їжа] ", length: 3), "ЇЖА")
        XCTAssertEqual(GuildTag.read("Fox", length: 3), "FOX")
        for bad in ["", "вв", "ввкк", "в к", "вв1", "в-к", "🐺вк", "ыыы", "<b>"] {
            XCTAssertNil(GuildTag.read(bad, length: 3), bad)
        }
        XCTAssertEqual(GuildTag.uniqueKey("BBK"), GuildTag.uniqueKey("ВВК"), "Latin look-alikes are one tag")
        XCTAssertNotEqual(GuildTag.uniqueKey("ВВК"), GuildTag.uniqueKey("ВОК"))
    }
    // MARK: - The emblem (2026-12-29)

    func testAnEmblemIsOneEmoji() {
        for good in ["🐺", " 🐉 ", "❤️", "🐻‍❄️", "🇺🇦", "👊🏽", "🎲"] {
            XCTAssertEqual(GuildEmblem.read(good), good.trimmingCharacters(in: .whitespaces), good)
        }
        XCTAssertEqual(GuildEmblem.read("❤"), "❤️", "sent without the mark that draws it as a picture")
        for bad in ["", "🐺🐺", "🐺 Вовки", "В", "7", "#", ":)", "🐺.", "<b>"] {
            XCTAssertNil(GuildEmblem.read(bad), bad)
        }
        XCTAssertEqual(GuildEmblem.uniqueKey("❤"), GuildEmblem.uniqueKey("❤️"))
        XCTAssertEqual(GuildEmblem.uniqueKey("👊🏽"), GuildEmblem.uniqueKey("👊"), "a skin tone makes no new emblem")
        XCTAssertNotEqual(GuildEmblem.uniqueKey("🐻"), GuildEmblem.uniqueKey("🐻‍❄️"))
        XCTAssertFalse(GuildEmblem.uniqueKey("👊🏽").isEmpty)
    }

    func testAGuildsNameTakesNoEmoji() {
        func check(_ name: String, _ emoji: Bool) -> PlayerNameRules.Violation? { PlayerNameRules.violation(of: name, length: 3...24, emoji: emoji) }
        XCTAssertNil(check("Вовки", false))
        XCTAssertNil(check("Дар'я", false))
        XCTAssertEqual(check("🐺 Вовки", false), .invalidCharacters)
        XCTAssertEqual(check("Вовки 🐺", false), .invalidCharacters)
        XCTAssertNil(check("🐺 Вовки", true), "a nickname and an estate keep theirs")
    }
}
