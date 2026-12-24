//
//  ForestWinterTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.12.2026.
//
//  Winter in the forest (`content/spec/spec-winter-forest.md`): the window
//  across the year end, the meetings' share of a step, the beast the hunter
//  names, the haul's roast, the carter's pay — and every validator rule the
//  winter block added, each provoked on its own (a rule that cannot fail is
//  not coverage).
//

import XCTest
@testable import ROIContent
import ROISim

final class ForestWinterTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private let kyiv = "Europe/Kyiv"

    private static let roasts = [CampfireRoastDTO(input: "food.raw_meat", output: "food.roasted_meat"),
                                 CampfireRoastDTO(input: "food.potato", output: "food.baked_potato")]

    private func window(_ from: String = "12-01", _ to: String = "03-01") -> WinterTuningDTO {
        WinterTuningDTO(from: from, to: to,
                        campfire: CampfireTuningDTO(weight: 2, roastMax: 3, roasts: Self.roasts),
                        sled: SledTuningDTO(weight: 2, vigorCost: 2, silver: 15, emptyPurseOneIn: 3))
    }

    /// An instant given as Kyiv wall-clock time.
    private func kyivTime(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: kyiv)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: - The window

    func testMonthDayReadsOnlyRealDays() {
        XCTAssertEqual(ForestWinter.monthDay("12-01")?.month, 12)
        XCTAssertEqual(ForestWinter.monthDay("03-01")?.day, 1)
        XCTAssertNotNil(ForestWinter.monthDay("02-29"))
        for bad in ["13-01", "02-30", "00-10", "1-01", "12/01", "12-1", "", "ab-cd", "04-31"] {
            XCTAssertNil(ForestWinter.monthDay(bad), bad)
        }
    }

    /// The shipped window, at its edges, read in Kyiv: from 1 Dec 00:00 up to
    /// 1 Mar 00:00, across the year end.
    func testTheWindowWrapsTheYearEnd() {
        let w = window()
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2026, 11, 30, 23, 59), window: w, timeZoneId: kyiv))
        XCTAssertTrue(ForestWinter.isWinter(at: kyivTime(2026, 12, 1, 0, 0), window: w, timeZoneId: kyiv))
        XCTAssertTrue(ForestWinter.isWinter(at: kyivTime(2026, 12, 31, 23, 59), window: w, timeZoneId: kyiv))
        XCTAssertTrue(ForestWinter.isWinter(at: kyivTime(2027, 1, 15, 12, 0), window: w, timeZoneId: kyiv))
        XCTAssertTrue(ForestWinter.isWinter(at: kyivTime(2027, 2, 28, 23, 59), window: w, timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2027, 3, 1, 0, 0), window: w, timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2027, 7, 15, 12, 0), window: w, timeZoneId: kyiv))
    }

    /// 1 Dec 00:30 in Kyiv is still 30 Nov in UTC: the zone is the game's, not
    /// the server's.
    func testTheWindowIsReadInTheGamesZone() {
        let instant = kyivTime(2026, 12, 1, 0, 30)
        XCTAssertTrue(ForestWinter.isWinter(at: instant, window: window(), timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: instant, window: window(), timeZoneId: "UTC"))
    }

    func testAWindowInsideTheYearAndTheBrokenOnes() {
        let spring = window("03-01", "06-01")
        XCTAssertTrue(ForestWinter.isWinter(at: kyivTime(2027, 4, 1), window: spring, timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2027, 6, 1), window: spring, timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2027, 1, 1), window: spring, timeZoneId: kyiv))
        // Empty, unreadable and absent windows are never winter.
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2026, 12, 15), window: window("12-01", "12-01"), timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2026, 12, 15), window: window("12-1", "03-01"), timeZoneId: kyiv))
        XCTAssertFalse(ForestWinter.isWinter(at: kyivTime(2026, 12, 15), window: nil, timeZoneId: kyiv))
    }

    // MARK: - The meetings

    func testAMeetingComesOnceAWalkAndOnlyInWinter() {
        XCTAssertEqual(ForestWinter.available(isWinter: false, met: []), [])
        XCTAssertEqual(ForestWinter.available(isWinter: true, met: []), [.campfire, .sled])
        XCTAssertEqual(ForestWinter.available(isWinter: true, met: [.campfire]), [.sled])
        XCTAssertEqual(ForestWinter.available(isWinter: true, met: [.campfire, .sled]), [])
    }

    func testTheMeetingsWeighOnlyWhileTheyCanCome() {
        let w = window()
        XCTAssertTrue(ForestWinter.meetingWeights(available: [.campfire, .sled], tuning: w) == (2, 2))
        XCTAssertTrue(ForestWinter.meetingWeights(available: [.sled], tuning: w) == (0, 2))
        XCTAssertTrue(ForestWinter.meetingWeights(available: [], tuning: w) == (0, 0))
        XCTAssertTrue(ForestWinter.meetingWeights(available: [.campfire, .sled], tuning: nil) == (0, 0))
    }

    func testTheRowRemembersWhatTheWalkMet() {
        XCTAssertEqual(ForestWinter.decodeMet(nil), [])
        XCTAssertEqual(ForestWinter.decodeMet(ForestWinter.encodeMet([.sled, .campfire])), [.campfire, .sled])
        XCTAssertEqual(ForestWinter.encodeMet([.sled, .campfire]), "campfire,sled")
        XCTAssertNil(ForestWinter.encodeMet([]))
        // A meeting retired from the code cannot strand a row.
        XCTAssertEqual(ForestWinter.decodeMet("campfire,wolfpack"), [.campfire])
    }

    // MARK: - The beast the hunter names

    func testTheHunterNamesTheNextBandDeeper() {
        let bands: [(id: String, range: ClosedRange<Int>, weight: Double)] = [
            ("viper", 1...4, 1), ("eagle", 3...7, 1), ("boar", 6...10, 1),
            ("fox", 9...13, 1), ("lynx", 9...13, 3), ("bear", 46...49, 1)
        ]
        XCTAssertEqual(ForestWinter.nextBand(after: 1, bands: bands), "eagle")
        XCTAssertEqual(ForestWinter.nextBand(after: 6, bands: bands), "lynx",
                       "a tie on the start goes to the heavier spawn weight")
        XCTAssertEqual(ForestWinter.nextBand(after: 20, bands: bands), "bear")
        XCTAssertNil(ForestWinter.nextBand(after: 46, bands: bands), "past the last band he goes no deeper")
    }

    /// The shipped roster: at km 11 the next band is the moose's (the spec's
    /// played sample).
    func testTheShippedSampleNamesTheMoose() throws {
        let bundle = try ContentLoader.load(from: Self.contentRoot)
        let bands = bundle.enemies.compactMap { enemy -> (id: String, range: ClosedRange<Int>, weight: Double)? in
            guard let range = enemy.depth?.closedRange, range != 0...0 else { return nil }
            return (enemy.id, range, 1)
        }
        XCTAssertEqual(ForestWinter.nextBand(after: 11, bands: bands), "enemy.wild_moose")
    }

    // MARK: - The haul

    func testTheRoastLeavesTheHaulAndItsMealJoinsIt() {
        var haul = ExpeditionHaul()
        haul.take("food.raw_meat", quantity: 3)
        haul.spend("food.raw_meat", quantity: 2)
        haul.take("food.roasted_meat", quantity: 2)
        let brought = Dictionary(uniqueKeysWithValues: haul.brought.map { ($0.itemId, $0.quantity) })
        XCTAssertEqual(brought["food.raw_meat"], 1)
        XCTAssertEqual(brought["food.roasted_meat"], 2)
        // Meat carried from home and roasted on the walk names nothing.
        var carried = ExpeditionHaul()
        carried.spend("food.raw_meat", quantity: 2)
        XCTAssertTrue(carried.brought.isEmpty)
    }

    func testAHaulWrittenBeforeTheRoastStillDecodes() throws {
        let old = #"{"taken":{"food.potato":1},"eaten":{},"dropped":{},"silver":4}"#
        let haul = try JSONDecoder().decode(ExpeditionHaul.self, from: Data(old.utf8))
        XCTAssertEqual(haul.brought.first?.quantity, 1)
        XCTAssertEqual(haul.silver, 4)
    }

    // MARK: - The shipped numbers and the carter's pay

    func testTheShippedWinterIsTheOwnersAndValidates() throws {
        let bundle = try ContentLoader.load(from: Self.contentRoot)
        let winter = try XCTUnwrap(bundle.tuning?.exploration.winter)
        XCTAssertEqual(winter.from, "12-01")
        XCTAssertEqual(winter.to, "03-01")
        // 1 of 100 each since 2026-12-06 (the owner: «трохи зменши»; 2 before).
        XCTAssertEqual(winter.campfire.weight, 1)
        XCTAssertEqual(winter.campfire.roastMax, 3, "the owner, 2026-12-24 (2 before)")
        XCTAssertEqual(winter.campfire.roasts, Self.roasts, "the meat first, then the potato")
        XCTAssertEqual(winter.sled.weight, 1)
        XCTAssertEqual(winter.sled.vigorCost, 2)
        XCTAssertEqual(winter.sled.silver, 15)
        XCTAssertEqual(winter.sled.emptyPurseOneIn, 3)
        let errors = ContentValidator.validate(bundle).errors.filter { $0.rule.contains("winter") }
        XCTAssertTrue(errors.isEmpty, "\(errors.map(\.message))")
    }

    // MARK: - The embers (2026-12-24)

    /// Three portions a fire, of everything together, in any order of taps.
    func testTheEmbersTakeThreePortionsInAll() {
        let fire = window().campfire, meat = "food.raw_meat", potato = "food.potato"
        func counts(_ roasted: [CampfireMath.Roasted], _ held: [String: Int]) -> [Int] {
            CampfireMath.choices(roasted, held: held, fire: fire).map(\.count)
        }
        XCTAssertEqual(counts([], [meat: 2, potato: 5]), [2, 3], "the owner's sample")
        XCTAssertEqual(counts([], [meat: 12]), [3])
        XCTAssertEqual(counts([], [potato: 1]), [1], "a potato alone is a roast, not a talk")
        XCTAssertEqual(counts([], [:]), [], "nothing raw: the hunter only talks")
        let once = CampfireMath.adding(2, of: meat, to: [])
        XCTAssertEqual(CampfireMath.left(once, fire: fire), 1)
        XCTAssertEqual(counts(once, [meat: 0, potato: 5]), [1])
        XCTAssertEqual(counts(once, [meat: 0, potato: 0]), [], "embers left, nothing to put on them")
        let full = CampfireMath.adding(1, of: potato, to: once)
        XCTAssertEqual(counts(full, [meat: 9, potato: 9]), [], "the fire is done, whatever the bag holds")
        XCTAssertEqual(full.map(\.input), [meat, potato], "the newest last: its line heads the receipts")
        XCTAssertEqual(CampfireMath.adding(1, of: meat, to: full), [.init(input: potato, count: 1), .init(input: meat, count: 3)])
    }

    /// A tap roasts what its button shows, once: the second of a double tap, an
    /// older button and a bag that moved all roast nothing.
    func testATapRoastsWhatItsButtonShowsAndOnlyOnce() {
        let fire = window().campfire, meat = "food.raw_meat", potato = "food.potato"
        func tap(_ input: String, _ shown: Int, _ before: Int, _ roasted: [CampfireMath.Roasted], _ held: [String: Int]) -> Int? {
            CampfireMath.tap(input: input, shown: shown, before: before, roasted: roasted, held: held, fire: fire)?.count
        }
        XCTAssertEqual(tap(meat, 1, 0, [], [meat: 5, potato: 5]), nil, "the button showed 3")
        XCTAssertEqual(tap(meat, 3, 0, [], [meat: 5, potato: 5]), 3)
        // Meat ×1, then the same button again with a second meat in the bag, and the potato's first button.
        let once = CampfireMath.adding(1, of: meat, to: [])
        XCTAssertNil(tap(meat, 1, 0, once, [meat: 1, potato: 5]), "the double tap: the button knew no roast before it")
        XCTAssertNil(tap(potato, 3, 0, once, [potato: 5]), "drawn before the meat: three no longer fit")
        XCTAssertEqual(tap(potato, 2, 1, once, [potato: 5]), 2, "the redrawn one")
        XCTAssertNil(tap(potato, 2, 1, once, [potato: 1]), "one was thrown away since")
        XCTAssertNil(tap("food.duck_egg", 1, 0, [], ["food.duck_egg": 4]), "he does not roast it")
        let full = CampfireMath.adding(2, of: potato, to: once)
        for (input, shown) in [(meat, 1), (potato, 2), (potato, 3)] {
            XCTAssertNil(tap(input, shown, 3, full, [meat: 9, potato: 9]), "no embers left")
        }
    }

    /// What the fire roasted rides in the offer's own column, and an offer
    /// written before 2026-12-24 — the bare kind — still reads.
    func testTheRoastedRideInTheOffer() {
        let roasted = [CampfireMath.Roasted(input: "food.raw_meat", count: 2), .init(input: "food.potato", count: 1)]
        XCTAssertEqual(CampfireMath.encode(roasted), "campfire:food.raw_meat=2,food.potato=1")
        XCTAssertEqual(CampfireMath.decode(CampfireMath.encode(roasted)), roasted)
        XCTAssertEqual(CampfireMath.encode([]), "campfire")
        for raw in [nil, "campfire", "sled", "sled:food.potato=1"] { XCTAssertEqual(CampfireMath.decode(raw), []) }
        XCTAssertEqual(ForestWinter.offerKind("campfire:food.potato=1"), .campfire)
        XCTAssertEqual(ForestWinter.offerKind("sled"), .sled)
        XCTAssertNil(ForestWinter.offerKind(nil))
        XCTAssertNil(ForestWinter.offerKind("wolfpack:1"))
    }

    /// Every button fits Telegram's 64 bytes, at the deepest km a walk reaches.
    func testTheFiresButtonsFit() throws {
        let winter = try XCTUnwrap(try ContentLoader.load(from: Self.contentRoot).tuning?.exploration.winter)
        for roast in winter.campfire.roasts {
            XCTAssertLessThan("explore:fire:9999:\(winter.campfire.roastMax):\(roast.input):9".utf8.count, 64, roast.input)
        }
    }

    func testTheCarterPaysLikeAJob() throws {
        let tuning = try XCTUnwrap(try ContentLoader.load(from: Self.contentRoot).tuning)
        let sled = try XCTUnwrap(tuning.exploration.winter?.sled)
        let rewards = tuning.economy.questRewards
        func pay(_ level: Int) -> Int {
            WinterMath.sledPay(level: level, sled: sled, silverPerLevel: rewards.silverPerLevel,
                               xpExponent: rewards.xpExponent, pool: tuning.progression.vigorPool)
        }
        XCTAssertEqual([pay(1), pay(10), pay(20), pay(40)], [15, 17, 19, 24])
        XCTAssertEqual(WinterMath.paidShare(sled), 2.0 / 3.0, accuracy: 1e-9)
    }

    func testThePurseIsEmptyOnOneRollInN() {
        let sled = SledTuningDTO(weight: 2, vigorCost: 2, silver: 15, emptyPurseOneIn: 3)
        XCTAssertEqual((0..<3).filter { WinterMath.purseIsEmpty(roll: $0, sled: sled) }, [0])
        let never = SledTuningDTO(weight: 2, vigorCost: 2, silver: 15, emptyPurseOneIn: 0)
        XCTAssertFalse(WinterMath.purseIsEmpty(roll: 0, sled: never))
        XCTAssertEqual(WinterMath.paidShare(never), 1)
    }

    func testAMeetingComesInAboutTwoWalksOfThree() {
        XCTAssertEqual(WinterMath.chancePerWalk(weight: 2, total: 100, steps: 50), 0.636, accuracy: 0.001)
        XCTAssertEqual(WinterMath.chancePerWalk(weight: 0, total: 100, steps: 50), 0)
    }

    // MARK: - Every validator rule fires

    /// The shipped bundle with `winter` in place of its own.
    private func shipped(winter: WinterTuningDTO?) throws -> ContentBundle {
        let s = try ContentLoader.load(from: Self.contentRoot)
        let t = try XCTUnwrap(s.tuning)
        let e = t.exploration
        let exploration = ExplorationTuningDTO(eventWeightTotal: e.eventWeightTotal,
                                               tripDamagePercent: e.tripDamagePercent,
                                               weightTiers: e.weightTiers, passive: e.passive,
                                               silverDenominations: e.silverDenominations, winter: winter)
        return ContentBundle(
            manifest: s.manifest, items: s.items, enemies: s.enemies, recipes: s.recipes,
            starterRecipeIds: s.starterRecipeIds, weaponLadders: s.weaponLadders,
            weaponDurabilityByTier: s.weaponDurabilityByTier,
            bags: s.bags, estateUpgrades: s.estateUpgrades, plots: s.plots,
            tuning: TuningBundleDTO(combat: t.combat, vigor: t.vigor, exploration: exploration,
                                    progression: t.progression, economy: t.economy, time: t.time),
            contentHash: "test")
    }

    private func winterRules(_ winter: WinterTuningDTO?) throws -> [String] {
        ContentValidator.validate(try shipped(winter: winter)).errors.map(\.rule).filter { $0.contains("winter") }
    }

    func testTheShippedWindowTripsNoRule() throws {
        XCTAssertEqual(try winterRules(window()), [])
        XCTAssertEqual(try winterRules(nil), [], "no winter is a good bundle")
    }

    func testAWindowThatCannotBeReadIsRefused() throws {
        XCTAssertTrue(try winterRules(window("12-32", "03-01")).contains("tuning.exploration.winter_date"))
        XCTAssertTrue(try winterRules(window("12-01", "3-1")).contains("tuning.exploration.winter_date"))
        XCTAssertTrue(try winterRules(window("12-01", "12-01")).contains("tuning.exploration.winter_date"))
    }

    func testMeetingsThatOutweighTheFindsAreRefused() throws {
        // The shipped table's smallest find weight is 10 (the worn ground's, 2026-12-22).
        let heavy = WinterTuningDTO(from: "12-01", to: "03-01",
                                    campfire: CampfireTuningDTO(weight: 5, roastMax: 2, roasts: Self.roasts),
                                    sled: SledTuningDTO(weight: 6, vigorCost: 2, silver: 15, emptyPurseOneIn: 3))
        XCTAssertTrue(try winterRules(heavy).contains("tuning.exploration.winter_weight"))
        let fits = WinterTuningDTO(from: "12-01", to: "03-01",
                                   campfire: CampfireTuningDTO(weight: 5, roastMax: 2, roasts: Self.roasts),
                                   sled: SledTuningDTO(weight: 5, vigorCost: 2, silver: 15, emptyPurseOneIn: 3))
        XCTAssertFalse(try winterRules(fits).contains("tuning.exploration.winter_weight"))
    }

    func testABrokenFireIsRefused() throws {
        let noRoast = WinterTuningDTO(from: "12-01", to: "03-01",
                                      campfire: CampfireTuningDTO(weight: 2, roastMax: 0, roasts: Self.roasts),
                                      sled: window().sled)
        XCTAssertTrue(try winterRules(noRoast).contains("tuning.exploration.winter_roast"))
        let unknown = WinterTuningDTO(from: "12-01", to: "03-01",
                                      campfire: CampfireTuningDTO(weight: 2, roastMax: 2, roasts: [CampfireRoastDTO(input: "food.raw_meat",
                                                                                            output: "food.smoked_eel")]),
                                      sled: window().sled)
        XCTAssertTrue(try winterRules(unknown).contains("tuning.exploration.winter_roast"))
        for roasts in [[], [Self.roasts[0], Self.roasts[0]]] {
            let broken = WinterTuningDTO(from: "12-01", to: "03-01",
                                         campfire: CampfireTuningDTO(weight: 2, roastMax: 3, roasts: roasts), sled: window().sled)
            XCTAssertTrue(try winterRules(broken).contains("tuning.exploration.winter_roast"), "\(roasts.count) roasts")
        }
    }

    func testABrokenSledIsRefused() throws {
        for sled in [SledTuningDTO(weight: 2, vigorCost: 0, silver: 15, emptyPurseOneIn: 3),
                     SledTuningDTO(weight: 2, vigorCost: 2, silver: 0, emptyPurseOneIn: 3),
                     SledTuningDTO(weight: 2, vigorCost: 2, silver: 15, emptyPurseOneIn: 1)] {
            let w = WinterTuningDTO(from: "12-01", to: "03-01", campfire: window().campfire, sled: sled)
            XCTAssertTrue(try winterRules(w).contains("tuning.exploration.winter_sled"), "\(sled)")
        }
        let never = WinterTuningDTO(from: "12-01", to: "03-01", campfire: window().campfire,
                                    sled: SledTuningDTO(weight: 2, vigorCost: 2, silver: 15, emptyPurseOneIn: 0))
        XCTAssertFalse(try winterRules(never).contains("tuning.exploration.winter_sled"), "0 = never empty")
    }

    /// A winter line missing from one locale is an error; the same bundle with
    /// no winter asks for none of them.
    func testEveryWinterLineIsRequiredOnlyWhileThereIsAWinter() throws {
        var full: [String: String] = [:]
        for key in WinterKeys.required(for: window()) { full[key] = "x" }
        var short = full
        short.removeValue(forKey: WinterKeys.sledEmptyPurse)
        func missing(_ bundle: ContentBundle, _ uk: [String: String]) -> [String] {
            ContentValidator.validate(bundle, localizations: LocaleIndex(tables: ["en": full, "uk": uk]))
                .errors.filter { $0.rule == "locale.key.missing" && $0.message.contains("exploration.winter") }
                .map(\.message)
        }
        XCTAssertEqual(missing(try shipped(winter: window()), short),
                       ["missing key \"\(WinterKeys.sledEmptyPurse)\""])
        XCTAssertEqual(missing(try shipped(winter: window()), full), [])
        XCTAssertEqual(missing(try shipped(winter: nil), [:]), [])
    }

    /// The shipped locale files carry every winter line in both languages.
    func testTheShippedLocalesCarryEveryWinterLine() throws {
        let root = Self.contentRoot.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Localizations")
        for locale in ["uk", "en"] {
            let data = try Data(contentsOf: root.appendingPathComponent("\(locale).json"))
            let table = try JSONDecoder().decode([String: String].self, from: data)
            for key in WinterKeys.required(for: window()) {
                XCTAssertNotNil(table[key], "\(locale) lacks \(key)")
            }
        }
    }
}
