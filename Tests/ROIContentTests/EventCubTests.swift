//
//  EventCubTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The Christmas event's wolf cub (`content/spec/event-christmas-2026.md`): the
//  shipped block is the signed-off one, each find day's schedule is the spec's
//  §5 table, the find rolls and its guarantee hold, the window counts game days
//  the way the bot does, every cub rule fails on the mistake it exists for, a
//  holiday without a manor asks for no manor text, and Велесова ніч is untouched.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class EventCubTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private static let localeRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Localizations")

    private func shipped() throws -> ContentBundle {
        try ContentLoader.load(from: Self.contentRoot)
    }

    private func christmas() throws -> EventDTO {
        try XCTUnwrap(try shipped().events?.events.first { $0.id == "christmas_2026" })
    }

    private func bundle(_ events: [EventDTO]) throws -> ContentBundle {
        let s = try shipped()
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, enemyArchetypes: s.enemyArchetypes,
            recipes: s.recipes, rarities: s.rarities, budget: s.budget,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            events: EventFileDTO(events: events),
            tuning: s.tuning, contentHash: "test")
    }

    private func rules(_ events: [EventDTO], locales: LocaleIndex? = nil) throws -> [String] {
        ContentValidator.validate(try bundle(events), localizations: locales).issues
            .map(\.rule)
            .filter { $0.hasPrefix("event.") }
    }

    /// The Christmas event with its cub block changed.
    private func with(_ cub: EventCubDTO?, endsAt: String? = nil, base: EventDTO) -> EventDTO {
        EventDTO(id: base.id, preludeAt: base.preludeAt, opensAt: base.opensAt, endsAt: endsAt ?? base.endsAt,
                 artFrom: base.artFrom, entranceKm: base.entranceKm, creatureLevelOffset: base.creatureLevelOffset,
                 creatures: base.creatures, rooms: base.rooms, notices: base.notices, rollovers: base.rollovers,
                 finds: base.finds, rewards: base.rewards, cub: cub)
    }

    private func cub(_ base: EventCubDTO, itemId: String? = nil, minKm: Int? = nil, maxKm: Int? = nil,
                     findChance: Double? = nil, stageStarts: [Int]? = nil, portions: [Int]? = nil,
                     stepLineChance: Double? = nil, chaseXpShare: Double? = nil) -> EventCubDTO {
        EventCubDTO(itemId: itemId ?? base.itemId, minKm: minKm ?? base.minKm, maxKm: maxKm ?? base.maxKm,
                    findChance: findChance ?? base.findChance, stageStarts: stageStarts ?? base.stageStarts,
                    portions: portions ?? base.portions, stepLineChance: stepLineChance ?? base.stepLineChance,
                    chaseXpShare: chaseXpShare ?? base.chaseXpShare)
    }

    // MARK: - The shipped holiday

    func testShippedCubIsTheSignedOffOne() throws {
        let event = try christmas()
        XCTAssertFalse(event.hasManor)
        // The dates the owner set on 2026-12-20 (postponed a year on 12-17, then set): opens two days later than
        // designed, closes two days later, so the 19 game days and the cub's [2, 9, 17] stand.
        XCTAssertEqual(event.opensAt, "2026-12-20T12:00:00+02:00")
        XCTAssertEqual(event.endsAt, "2027-01-08T12:00:00+02:00")
        let cub = try XCTUnwrap(event.cub)
        XCTAssertEqual(cub.itemId, "food.raw_meat")
        XCTAssertEqual([cub.minKm, cub.maxKm], [1, 5])
        XCTAssertEqual(cub.findChance, 0.13)
        XCTAssertEqual(cub.stageStarts, [2, 5, 17], "the owner, 2026-12-22: a teen on 25.12 (29.12 before)")
        XCTAssertEqual(cub.portions, [1, 2, 2, 3])
        XCTAssertEqual(cub.stepLineChance, 0.2)
        XCTAssertEqual(cub.chaseXpShare, 0.25)
        XCTAssertEqual(event.notices.map(\.id), ["snow", "deer", "star", "farewell"])
        XCTAssertEqual(event.notices.last?.kind, EventNoticeKind.farewell.rawValue)
    }

    // MARK: - Part 2: the carols and the deer

    func testShippedCarolsAndDeerAreTheDecidedOnes() throws {
        let event = try christmas()
        let carols = try XCTUnwrap(event.carols)
        XCTAssertEqual(carols.startsAt, "2026-12-24T17:00:00+02:00", "«Святвечір» keeps its evening")
        XCTAssertEqual(carols.bowlInputs.map(\.itemId), ["food.forest_nuts", "food.forest_berries"])
        XCTAssertEqual(carols.bowlInputs.map(\.count), [3, 3])
        XCTAssertEqual([carols.bowlPortions, carols.windowDailyCarols, carols.carolerDailyCarols], [3, 3, 3])
        XCTAssertEqual(carols.bonusHours, 2)
        XCTAssertEqual([carols.carolerLight, carols.hostLight], [1, 1])
        XCTAssertEqual(carols.roadSeconds, 30, "the owner, 2026-12-06: 30 s each way")
        let deer = try XCTUnwrap(event.deer)
        XCTAssertEqual(deer.startsAt, "2026-12-20T17:00:00+02:00", "the owner, 2026-12-20: the deer from the first evening, its own notice")
        let notices = Dictionary(uniqueKeysWithValues: event.notices.map { ($0.id, $0.at) })
        XCTAssertEqual(notices["deer"], deer.startsAt, "the deer is announced the moment it starts")
        XCTAssertEqual([deer.minKm, deer.minTopKm, deer.farBeyond, deer.bowLight, deer.antlerPrice], [2, 5, 5, 5, 100])
        XCTAssertEqual(deer.trackChance, 0.42, "the owner, 2026-12-24: 0.25 of the quiet steps was 15% of all of them")
        // A step that brings a beast opens the fight and prints no tracks, so the
        // chance is of the quiet steps: with the beasts of a new km it makes one step in four.
        let fresh = try XCTUnwrap(GameContent(try shipped()).tuning?.exploration.weightTiers.first { $0.priorVisits == 0 })
        XCTAssertEqual(deer.trackChance * (1 - Double(fresh.encounter) / 100), 0.25, accuracy: 0.01)
        XCTAssertEqual(deer.walkChance, 0.25, "the owner, 2026-12-22: one walk in four (1 in 5, 1 in 8, 1 in 10 before), never the day's first")
        XCTAssertEqual(deer.leftWalkChance, 0.5, "the owner, 2026-12-21: one walk in two once it was left standing")
        XCTAssertEqual(DeerMath.walkChance(leftToday: true, deer: deer), 0.5)
        XCTAssertEqual(DeerMath.walkChance(leftToday: false, deer: deer), 0.25)
        XCTAssertEqual(deer.maxTopKm, 20, "the owner, 2026-12-21: the deer no deeper than km 20")
        XCTAssertFalse(DeerOutcome.left.endsDay, "a deer left standing stays out on its km (2026-12-21)")
        XCTAssertTrue(DeerOutcome.bowed.endsDay && DeerOutcome.shot.endsDay)
        let items = try shipped().items
        let kutia = try XCTUnwrap(items.first { $0.id == "food.kutia" })
        XCTAssertEqual(kutia.effects.map(\.amount), [20, 10])
        XCTAssertNotNil(items.first { $0.id == deer.antlerItemId })
    }

    /// The carols' lines corrected before their first evening (2026-12-24, the owner).
    func testCarolLinesSayWhatIsTrue() throws {
        for language in ["uk", "en"] {
            let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Localizations/\(language).json")
            let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            let keys = EventKeys("christmas_2026")
            func line(_ key: String) throws -> String { try XCTUnwrap(raw[key] as? String, key) }
            XCTAssertTrue(try line(keys.carolRow).hasPrefix("%{nick}"), "the list opens with the player, then the manor")
            XCTAssertTrue(try line(keys.carolRow).contains("%{estate}"))
            let road = try line(keys.carolRoadLeft)
            XCTAssertTrue(road.contains("%{estate}") && road.contains("%{time}"))
            XCTAssertNotEqual(try line(keys.carolWindowTaken), try line(keys.carolNoWindows))
            XCTAssertTrue(try line(keys.windowEmptyDone).contains("12:00") && line(keys.windowDoneToday).contains("12:00"))
            XCTAssertFalse(try line(keys.windowEmpty).contains("12:00") || line(keys.windowEmptyAgain).contains("12:00"))
            // The star's notice walks the player by the buttons' own names, and
            // its numbers are the bowl's.
            let star = try line(keys.notice("star"))
            for path in [["commands.estate"], ["commands.capital", "capital.button.street.castle", "capital.button.palace"]] {
                XCTAssertTrue(star.contains(try path.map(line).joined(separator: " → ") + " → "), "\(language) \(path)")
            }
            XCTAssertTrue(star.contains("→ 🕯 " + (try line(keys.windowButton)) + "."))
            XCTAssertTrue(star.contains("→ 🌟 " + (try line(keys.carolButton)) + "."))
            XCTAssertTrue(star.contains("🥣 " + (try line("item.food.kutia"))))
            let items = try shipped().items
            for input in try XCTUnwrap(try christmas().carols).bowlInputs {
                let icon = try XCTUnwrap(items.first { $0.id == input.itemId }?.icon)
                XCTAssertTrue(star.contains("\(input.count) \(icon)"), "\(language) \(input.itemId)")
            }
            XCTAssertTrue(star.contains(language == "uk" ? "до трьох колядок" : "Up to three carols"))
            XCTAssertEqual(try christmas().carols?.carolerDailyCarols, 3, "the notice says three in words")
            // Popups: Telegram refuses one over 200 UTF-16 units.
            for key in [keys.carolRoadLeft, keys.carolWindowTaken, keys.windowDoneToday] { XCTAssertLessThan(try line(key).utf16.count, 140) }
        }
        let carols = try XCTUnwrap(try christmas().carols)
        XCTAssertEqual(carols.bowlPortions, carols.windowDailyCarols,
                       "a bowl is a day's carolers, so a window is lit once a game day (`canLight`)")
    }

    /// One lighting a game day (2026-12-24, the owner), whatever 12:00 found in the bowl.
    func testAWindowIsLitOnceADay() throws {
        let carols = try XCTUnwrap(try christmas().carols)
        let cap = carols.windowDailyCarols
        XCTAssertTrue(CarolMath.canLight(portions: 0, carolsToday: 0, dailyCarols: cap))
        XCTAssertFalse(CarolMath.canLight(portions: 1, carolsToday: 0, dailyCarols: cap), "it shines")
        XCTAssertFalse(CarolMath.canLight(portions: 0, carolsToday: cap, dailyCarols: cap), "the day's carolers have been")
        for left in 0...carols.bowlPortions {
            var portions = left, sung = 0, lit = 0
            // A host who lights whenever the button stands, carolers who come whenever they may.
            for _ in 0..<20 {
                if CarolMath.canLight(portions: portions, carolsToday: sung, dailyCarols: cap) {
                    portions = carols.bowlPortions
                    lit += 1
                }
                if portions > 0, sung < cap { portions -= 1; sung += 1 }
            }
            XCTAssertEqual(sung, cap, "\(left) left: the day's carolers all sing")
            XCTAssertEqual(lit, left == cap ? 0 : 1, "\(left) left at 12:00")
        }
    }

    /// The carols' bonus after a stream's count, on the card and in the list (2026-12-24).
    func testTheCarolMarkStandsOnlyOverABonus() {
        XCTAssertEqual(CarolMath.bonusMark(8), " · 🎶 +8")
        XCTAssertEqual(CarolMath.bonusMark(0), "", "a plot nobody caroled keeps its row")
    }

    func testDeerKmRangeAndTracks() throws {
        let deer = try XCTUnwrap(try christmas().deer)
        XCTAssertEqual(DeerMath.kmRange(deepestKm: 0, deer: deer), 2...5, "a newcomer looks on km 2–5")
        XCTAssertEqual(DeerMath.kmRange(deepestKm: 40, deer: deer), 2...20, "capped at km 20 (2026-12-21)")
        XCTAssertEqual(DeerMath.kmRange(deepestKm: 15, deer: deer), 2...15)
        XCTAssertEqual(DeerMath.kmRange(deepestKm: 20, deer: deer), 2...20)
        XCTAssertEqual(DeerMath.track(km: 3, deerKm: 4, deer: deer), .close)
        XCTAssertEqual(DeerMath.track(km: 3, deerKm: 5, deer: deer), .near)
        XCTAssertEqual(DeerMath.track(km: 3, deerKm: 8, deer: deer), .near)
        XCTAssertEqual(DeerMath.track(km: 3, deerKm: 9, deer: deer), .far)
        XCTAssertNil(DeerMath.track(km: 5, deerKm: 5, deer: deer), "not ahead")
        XCTAssertNil(DeerMath.track(km: 7, deerKm: 5, deer: deer))
    }

    /// The deer on a walk (2026-12-06): never the day's first walk, whatever
    /// the chance; then about one walk in ten, the same answer for one walk
    /// every time it is asked.
    func testDeerIsOutOnAboutOneWalkInTenButNeverTheFirst() {
        var rng = SystemRandomNumberGenerator()
        let walks = (0..<20_000).map { _ in UUID(uuid: (UInt8.random(in: 0...255, using: &rng), UInt8.random(in: 0...255, using: &rng),
            UInt8.random(in: 0...255, using: &rng), UInt8.random(in: 0...255, using: &rng), UInt8.random(in: 0...255, using: &rng),
            UInt8.random(in: 0...255, using: &rng), UInt8.random(in: 0...255, using: &rng), UInt8.random(in: 0...255, using: &rng),
            0, 0, 0, 0, 0, 0, 0, 0)) }
        XCTAssertTrue(walks.allSatisfy { !DeerMath.isOut(walkId: $0, firstWalkOfDay: true, chance: 1) })
        XCTAssertTrue(walks.allSatisfy { DeerMath.isOut(walkId: $0, firstWalkOfDay: false, chance: 1) })
        XCTAssertTrue(walks.allSatisfy { !DeerMath.isOut(walkId: $0, firstWalkOfDay: false, chance: 0) })
        let share = Double(walks.filter { DeerMath.isOut(walkId: $0, firstWalkOfDay: false, chance: 0.1) }.count)
            / Double(walks.count)
        XCTAssertEqual(share, 0.1, accuracy: 0.01)
        for walk in walks.prefix(50) {
            XCTAssertEqual(DeerMath.isOut(walkId: walk, firstWalkOfDay: false, chance: 0.1),
                           DeerMath.isOut(walkId: walk, firstWalkOfDay: false, chance: 0.1))
        }
    }

    /// «+2 hours» is what two hours grow: the spec's «18/18 · 🎶 +7».
    func testCarolBonusIsTwoHoursOfGrowth() {
        XCTAssertEqual(CarolMath.bonus(capacity: 18, hours: 2, hourSeconds: 3600, fillSeconds: 5 * 3600), 7)
        XCTAssertEqual(CarolMath.bonus(capacity: 5, hours: 2, hourSeconds: 3600, fillSeconds: 5 * 3600), 2)
        XCTAssertEqual(CarolMath.bonus(capacity: 30, hours: 2, hourSeconds: 3600, fillSeconds: 5 * 3600), 12)
        XCTAssertEqual(CarolMath.bonus(capacity: 6, hours: 2, hourSeconds: 3600, fillSeconds: 5 * 3600), 2)
    }

    func testPartTwoRulesFail() throws {
        let base = try christmas()
        let carols = try XCTUnwrap(base.carols)
        let deer = try XCTUnwrap(base.deer)
        func with(carols c: EventCarolsDTO? = nil, deer d: EventDeerDTO? = nil) -> EventDTO {
            EventDTO(id: base.id, preludeAt: base.preludeAt, opensAt: base.opensAt, endsAt: base.endsAt,
                     entranceKm: nil, creatureLevelOffset: 0, creatures: [], rooms: [], notices: base.notices,
                     rollovers: [], cub: base.cub, carols: c ?? carols, deer: d ?? deer)
        }
        func c(startsAt: String? = nil, inputs: [EventRewardItemDTO]? = nil, portions: Int? = nil,
               hours: Double? = nil, kutia: String? = nil, road: Int? = nil) -> EventCarolsDTO {
            EventCarolsDTO(startsAt: startsAt ?? carols.startsAt, bowlInputs: inputs ?? carols.bowlInputs,
                           bowlPortions: portions ?? carols.bowlPortions, windowDailyCarols: carols.windowDailyCarols,
                           carolerDailyCarols: carols.carolerDailyCarols, bonusHours: hours ?? carols.bonusHours,
                           kutiaItemId: kutia ?? carols.kutiaItemId, carolerLight: carols.carolerLight,
                           hostLight: carols.hostLight, roadSeconds: road ?? carols.roadSeconds)
        }
        func d(minKm: Int? = nil, bow: Int? = nil, antler: String? = nil, track: Double? = nil,
               walk: Double? = nil, cap: Int?? = nil, leftWalk: Double?? = nil) -> EventDeerDTO {
            EventDeerDTO(startsAt: deer.startsAt, minKm: minKm ?? deer.minKm, minTopKm: deer.minTopKm,
                         trackChance: track ?? deer.trackChance, walkChance: walk ?? deer.walkChance,
                         farBeyond: deer.farBeyond, bowLight: bow ?? deer.bowLight,
                         antlerItemId: antler ?? deer.antlerItemId, antlerPrice: deer.antlerPrice,
                         maxTopKm: cap ?? deer.maxTopKm, leftWalkChance: leftWalk ?? deer.leftWalkChance)
        }
        XCTAssertTrue(try rules([with(carols: c(startsAt: "2027-02-01T12:00:00+02:00"))]).contains("event.part_starts_outside"))
        XCTAssertTrue(try rules([with(deer: d(cap: 4))]).contains("event.deer_km_range"), "a cap below minTopKm (5)")
        XCTAssertFalse(try rules([with(deer: d(cap: 5))]).contains("event.deer_km_range"))
        XCTAssertFalse(try rules([with(deer: d(cap: .some(nil)))]).contains("event.deer_km_range"), "no cap is allowed")
        XCTAssertTrue(try rules([with(deer: d(leftWalk: 0))]).contains("event.deer_walk_chance"), "a left deer's share above 0")
        XCTAssertTrue(try rules([with(deer: d(leftWalk: 1.5))]).contains("event.deer_walk_chance"), "at most 1")
        XCTAssertFalse(try rules([with(deer: d(leftWalk: .some(nil)))]).contains("event.deer_walk_chance"), "absent reads walkChance")
        XCTAssertTrue(try rules([with(carols: c(road: 0))]).contains("event.carols_road"))
        XCTAssertFalse(try rules([with(carols: c(road: 30))]).contains("event.carols_road"))
        XCTAssertTrue(try rules([with(carols: c(inputs: [EventRewardItemDTO(itemId: "food.nothing", count: 3)]))])
            .contains("event.carols_bowl_input"))
        XCTAssertTrue(try rules([with(carols: c(portions: 0))]).contains("event.carols_counts"))
        XCTAssertTrue(try rules([with(carols: c(hours: 0))]).contains("event.carols_pays_nothing"))
        XCTAssertTrue(try rules([with(carols: c(kutia: "food.nothing"))]).contains("event.carols_unknown_item"))
        XCTAssertTrue(try rules([with(deer: d(minKm: 0))]).contains("event.deer_km_range"))
        XCTAssertTrue(try rules([with(deer: d(bow: 0))]).contains("event.deer_bow_pays_nothing"))
        XCTAssertTrue(try rules([with(deer: d(antler: "mat.nothing"))]).contains("event.deer_antler"))
        XCTAssertTrue(try rules([with(deer: d(track: 2))]).contains("event.deer_tracks"))
        XCTAssertTrue(try rules([with(deer: d(walk: 0))]).contains("event.deer_walk_chance"))
        XCTAssertTrue(try rules([with(deer: d(walk: 1.5))]).contains("event.deer_walk_chance"))
        XCTAssertFalse(try rules([with(deer: d(walk: 0.1))]).contains("event.deer_walk_chance"))
        XCTAssertEqual(try rules([with()]), [])
    }

    func testPartTwoKeysAreRequiredWithTheirBlocks() throws {
        let event = try christmas()
        let keys = EventKeys(event.id)
        let required = Set(EventKeys.required(for: event, at: 0).map(\.key))
        XCTAssertTrue(required.contains(keys.carolHostCame))
        XCTAssertTrue(required.contains(keys.deerScene))
        XCTAssertTrue(required.contains(keys.farewellTotal))
        XCTAssertFalse(required.contains(keys.notice("farewell")), "the farewell's text is each reader's own")
        let bare = EventDTO(id: event.id, preludeAt: event.preludeAt, opensAt: event.opensAt, endsAt: event.endsAt,
                            entranceKm: nil, creatureLevelOffset: 0, creatures: [], rooms: [],
                            notices: [event.notices[0]], rollovers: [], cub: event.cub)
        let bareKeys = Set(EventKeys.required(for: bare, at: 0).map(\.key))
        XCTAssertFalse(bareKeys.contains(keys.carolHostCame))
        XCTAssertFalse(bareKeys.contains(keys.deerScene))
        XCTAssertFalse(bareKeys.contains(keys.farewellTotal))
    }

    func testShippedEventsAreClean() throws {
        let locales = try LocaleIndex(rootPath: Self.localeRoot.path)
        let s = try shipped()
        XCTAssertEqual(try rules(s.events?.events ?? [], locales: locales), [])
    }

    func testTheWindowIsNineteenGameDays() throws {
        let event = try christmas()
        let window = try XCTUnwrap(GameDayIndex.window(opens: try XCTUnwrap(EventClock.date(event.opensAt)),
                                                       ends: try XCTUnwrap(EventClock.date(event.endsAt)),
                                                       rolloverHour: 12, timeZoneId: "Europe/Kyiv"))
        XCTAssertEqual(window.first, "2026-12-20")
        XCTAssertEqual(window.days, 19)
        XCTAssertEqual(GameDayIndex.days(from: "2026-12-18", to: "2027-01-05"), 18)
        XCTAssertEqual(GameDayIndex.label("2026-12-18", plus: 17), "4.01")
    }

    // MARK: - The schedule (spec §5)

    /// Every row of the signed-off table: the find day → puppy, teen, young wolf.
    func testScheduleMatchesTheSpec() {
        let rows: [(found: Int, starts: [Int?])] = [
            (0, [0, 2, 9, 17]),     // 18.12 → 20.12 · 27.12 · 4.01
            (3, [3, 5, 11, 17]),    // 21.12 → 23.12 · 29.12 · 4.01
            (7, [7, 8, 13, 18]),    // 25.12 → 26.12 · 31.12 · 5.01
            (10, [10, 11, 14, 18]), // 28.12 → 29.12 · 1.01 · 5.01
            (13, [13, 14, 16, 18]), // 31.12 → 1.01 · 3.01 · 5.01
            (15, [15, 16, 17, 18]), // 2.01 → 3.01 · 4.01 · 5.01
            (16, [nil, 16, 17, 18]), // 3.01: found a puppy
            (17, [nil, nil, 17, 18]), // 4.01: found a teen
            (18, [nil, nil, nil, 18]), // 5.01: found a young wolf
        ]
        for row in rows {
            let plan = CubMath.schedule(foundDay: row.found, windowDays: 19, fullStarts: [2, 9, 17])
            XCTAssertEqual(plan.starts, row.starts, "found on day \(row.found)")
        }
    }

    func testEveryFindDayKeepsEachStageADayAndEndsByTheLast() {
        for found in 0..<19 {
            let plan = CubMath.schedule(foundDay: found, windowDays: 19, fullStarts: [2, 9, 17])
            let days = plan.starts.compactMap { $0 }
            XCTAssertEqual(days, days.sorted(), "found \(found)")
            XCTAssertEqual(Set(days).count, days.count, "a stage of no days, found \(found)")
            XCTAssertLessThanOrEqual(days.last ?? 0, 18)
            XCTAssertEqual(plan.stage(onDay: 18), .wolf, "every cub is a young wolf on the last day, found \(found)")
            XCTAssertEqual(plan.stage(onDay: found), plan.firstStage)
        }
    }

    func testStageReadsTheDayAndNewsSkipsTheFind() {
        let plan = CubMath.schedule(foundDay: 0, windowDays: 19, fullStarts: [2, 9, 17])
        XCTAssertEqual(plan.stage(onDay: 1), .blind)
        XCTAssertEqual(plan.stage(onDay: 2), .pup)
        XCTAssertEqual(plan.stage(onDay: 8), .pup)
        XCTAssertEqual(plan.stage(onDay: 9), .teen)
        XCTAssertEqual(plan.stage(onDay: 17), .wolf)
        XCTAssertNil(plan.stageStarting(onDay: 0))
        XCTAssertEqual(plan.stageStarting(onDay: 9), .teen)
        let late = CubMath.schedule(foundDay: 16, windowDays: 19, fullStarts: [2, 9, 17])
        XCTAssertEqual(late.firstStage, .pup)
        XCTAssertNil(late.stageStarting(onDay: 16), "the find's own day is the find's news")
    }

    /// 38 of raw meat (46 before 2026-12-22) and 38 🤍 for a cub found on the first day and fed daily.
    func testTheCareOfTheFullHoliday() throws {
        let cub = try XCTUnwrap(try christmas().cub)
        let plan = CubMath.schedule(foundDay: 0, windowDays: 19, fullStarts: cub.stageStarts)
        let meat = (0..<19).reduce(0) { $0 + cub.portion(plan.stage(onDay: $1)) }
        XCTAssertEqual(meat, 38)
        XCTAssertEqual(19 * 2, 38)
    }

    /// Found on the first day it is a teen on Christmas morning, 25.12, and every
    /// later find still gives each stage a day of its own.
    func testTheShippedCubIsATeenOnChristmasDay() throws {
        let cub = try XCTUnwrap(try christmas().cub)
        XCTAssertEqual(GameDayIndex.label("2026-12-20", plus: cub.stageStarts[1]), "25.12")
        for found in 0..<19 {
            let starts = CubMath.schedule(foundDay: found, windowDays: 19, fullStarts: cub.stageStarts).starts.compactMap { $0 }
            XCTAssertEqual(starts, Array(Set(starts)).sorted(), "day \(found)")
            XCTAssertLessThan(try XCTUnwrap(starts.last), 19, "day \(found)")
        }
    }

    /// A quarter of the kill's XP (the owner, 2026-12-22), as he was shown it, and
    /// never the whole: fighting must stay the better pay.
    func testAChasedBeastPaysAQuarterOfItsKill() throws {
        let block = try XCTUnwrap(try christmas().cub)
        for (full, want) in [(13, 3), (110, 28), (160, 40), (210, 53), (270, 68), (330, 83), (0, 0)] {
            XCTAssertEqual(CubMath.chaseXP(ofKill: full, cub: block), want, "\(full)")
        }
        let silent = EventCubDTO(itemId: block.itemId, minKm: 1, maxKm: 5, findChance: 0.13, stageStarts: [2, 5, 17],
                                 portions: [1, 2, 2, 3], stepLineChance: 0.2)
        XCTAssertEqual(CubMath.chaseXP(ofKill: 160, cub: silent), 0, "no share, no XP")
        let base = try christmas()
        for share in [1.0, 1.5, -0.1] {
            XCTAssertTrue(try rules([with(cub(block, chaseXpShare: share), base: base)]).contains("event.cub_chase_xp"), "\(share)")
        }
    }

    /// The button in «🏠 Дім» (the owner, 2026-12-23): the meat until it is fed, the
    /// heart until it is stroked, nothing once both are done — and yesterday's
    /// care, or a stroke before the meal, does not take the meat away.
    func testTheButtonMarksWhatTodaysCareStillWaitsFor() {
        let today = "2026-12-23", yesterday = "2026-12-22"
        func mark(_ fed: String?, _ stroked: String?) -> String? {
            CubMath.careMark(fedDay: fed, strokedDay: stroked, today: today)
        }
        XCTAssertEqual(mark(nil, nil), "🥩", "a cub just found")
        XCTAssertEqual(mark(yesterday, yesterday), "🥩", "a new game day")
        XCTAssertEqual(mark(nil, today), "🥩", "stroked, still hungry")
        XCTAssertEqual(mark(today, nil), "🤍")
        XCTAssertEqual(mark(today, yesterday), "🤍")
        XCTAssertNil(mark(today, today))
    }

    // MARK: - The find

    func testTheFindRollsOnKmOneToFiveAndTheLastStepHomeIsSure() throws {
        let cub = try XCTUnwrap(try christmas().cub)
        XCTAssertTrue(CubMath.findsCub(km: 3, homeward: false, roll: 0.12, cub: cub))
        XCTAssertFalse(CubMath.findsCub(km: 3, homeward: false, roll: 0.13, cub: cub))
        XCTAssertFalse(CubMath.findsCub(km: 6, homeward: false, roll: 0, cub: cub), "never past km 5")
        XCTAssertFalse(CubMath.findsCub(km: 0, homeward: true, roll: 0, cub: cub))
        XCTAssertTrue(CubMath.findsCub(km: 1, homeward: true, roll: 0.99, cub: cub), "the guarantee")
        XCTAssertFalse(CubMath.findsCub(km: 1, homeward: false, roll: 0.99, cub: cub), "going out it only rolls")
        XCTAssertFalse(CubMath.findsCub(km: 2, homeward: true, roll: 0.99, cub: cub))
    }

    // MARK: - The validator

    func testCubRulesFail() throws {
        let base = try christmas()
        let block = try XCTUnwrap(base.cub)
        func failing(_ c: EventCubDTO, endsAt: String? = nil) throws -> [String] {
            try rules([with(c, endsAt: endsAt, base: base)])
        }
        XCTAssertTrue(try failing(cub(block, itemId: "food.nothing")).contains("event.cub_unknown_item"))
        XCTAssertTrue(try failing(cub(block, minKm: 0)).contains("event.cub_km_range"))
        XCTAssertTrue(try failing(cub(block, minKm: 5, maxKm: 4)).contains("event.cub_km_range"))
        XCTAssertTrue(try failing(cub(block, findChance: 0)).contains("event.cub_find_chance"))
        XCTAssertTrue(try failing(cub(block, findChance: 1)).contains("event.cub_find_chance"))
        XCTAssertTrue(try failing(cub(block, stepLineChance: 1.5)).contains("event.cub_step_line_chance"))
        XCTAssertTrue(try failing(cub(block, portions: [1, 2, 3])).contains("event.cub_portions"))
        XCTAssertTrue(try failing(cub(block, portions: [1, 0, 3, 3])).contains("event.cub_portions"))
        XCTAssertTrue(try failing(cub(block, stageStarts: [2, 9])).contains("event.cub_stage_starts"))
        XCTAssertTrue(try failing(cub(block, stageStarts: [9, 2, 17])).contains("event.cub_stage_starts"))
        XCTAssertTrue(try failing(cub(block, stageStarts: [0, 9, 17])).contains("event.cub_stage_starts"))
        XCTAssertTrue(try failing(cub(block, stageStarts: [2, 9, 19])).contains("event.cub_stage_starts"),
                      "the young wolf after the last day")
        // Three days after the opening, whatever the opening is (it moved on 2026-12-17).
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "Europe/Kyiv")
        let short = formatter.string(from: try XCTUnwrap(EventClock.date(base.opensAt)).addingTimeInterval(3 * 86_400))
        XCTAssertTrue(try failing(block, endsAt: short).contains("event.cub_window_short"), short)
        XCTAssertEqual(try failing(block), [])
    }

    func testManorPartsWithoutAnEntranceAreRefused() throws {
        let base = try christmas()
        let veles = try XCTUnwrap(try shipped().events?.events.first { $0.id == "veles_night_2026" })
        let stray = EventDTO(id: base.id, preludeAt: base.preludeAt, opensAt: base.opensAt, endsAt: base.endsAt,
                             entranceKm: nil, creatureLevelOffset: 0, creatures: veles.creatures, rooms: [],
                             notices: base.notices, rollovers: [], cub: base.cub)
        XCTAssertTrue(try rules([stray]).contains("event.manor_parts_without_entrance"))
    }

    // MARK: - The keys

    func testAHolidayWithoutAManorAsksForNoManorText() throws {
        let event = try christmas()
        let keys = EventKeys.required(for: event, at: 0).map(\.key)
        let manor = EventKeys(event.id)
        XCTAssertFalse(keys.contains(manor.entrance))
        XCTAssertFalse(keys.contains(manor.palaceStory))
        XCTAssertFalse(keys.contains(manor.welcomeTail))
        XCTAssertTrue(keys.contains(manor.notice("snow")))
        XCTAssertTrue(Set(manor.cubKeys).isSubset(of: Set(keys)))
        // Every stage, both nouns, every step line.
        XCTAssertEqual(manor.cubKeys.count, Set(manor.cubKeys).count)
        XCTAssertEqual(manor.cubKeys.count, 14 + 2 * (5 + EventKeys.cubStepLineCount) + 4 * 4 + 3 * 2)
    }

    func testCubKeysAreRequiredOnlyWithTheBlock() throws {
        let event = try christmas()
        let without = with(nil, base: event)
        let keys = EventKeys.required(for: without, at: 0).map(\.key)
        XCTAssertFalse(keys.contains(EventKeys(event.id).cubFindScene))
    }

    func testVelesStillAsksForItsWholeManor() throws {
        let veles = try XCTUnwrap(try shipped().events?.events.first { $0.id == "veles_night_2026" })
        XCTAssertTrue(veles.hasManor)
        XCTAssertNil(veles.cub)
        let keys = EventKeys.required(for: veles, at: 0).map(\.key)
        XCTAssertTrue(keys.contains(EventKeys(veles.id).entrance))
        XCTAssertTrue(keys.contains(EventKeys(veles.id).palaceStory))
    }

    func testAMissingCubLineIsRefused() throws {
        let locales = try LocaleIndex(rootPath: Self.localeRoot.path)
        let event = try christmas()
        let renamed = EventDTO(id: "christmas_2099", preludeAt: event.preludeAt, opensAt: event.opensAt,
                               endsAt: event.endsAt, entranceKm: nil, creatureLevelOffset: 0, creatures: [], rooms: [],
                               notices: [], rollovers: [], cub: event.cub)
        let issues = ContentValidator.validate(try bundle([renamed]), localizations: locales).issues
            .filter { $0.rule == "locale.key.missing" && $0.message.contains("event.christmas_2099.cub.") }
        XCTAssertFalse(issues.isEmpty, "a holiday's cub with no text is refused")
    }
}
