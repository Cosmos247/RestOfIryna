//
//  HelpTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  The player's guide (`content/spec/spec-help.md`), drawn page by page on the
//  shipped content and the shipped locales: nothing left unfilled, nothing
//  Telegram would refuse, and the numbers really the content's. The sentences
//  that claim something in WORDS («вдвічі дорожче», «третя — потрійний») cannot
//  follow the data, so each of those is pinned here: the tuning that breaks one
//  fails a test that names the sentence.
//

import XCTest
@testable import ROIContent
import ROISim

final class HelpTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func bundle() throws -> ContentBundle {
        try ContentLoader.load(from: Self.root.appendingPathComponent("content/data"))
    }

    private func table(_ locale: String) throws -> [String: String] {
        let url = Self.root.appendingPathComponent("Localizations/\(locale).json")
        return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    }

    /// The bot's voice without Lingo. `missed` collects every key the locale has
    /// no text for, which Lingo would print raw.
    private final class Reader {
        let table: [String: String]
        let locale: String
        let gender: String
        var missed: Set<String> = []

        init(_ table: [String: String], locale: String, gender: String = "m") {
            self.table = table
            self.locale = locale
            self.gender = gender
        }

        func text(_ key: String) -> String {
            let form = HelpPages.genderedKeys.contains(key) && locale == "uk" ? "\(key).\(gender)" : key
            guard let value = table[form] else { missed.insert(form); return form }
            return value
        }

        var voice: HelpBook.Voice {
            HelpBook.Voice(
                text: { self.text($0) },
                counted: { key, count in
                    self.text(self.locale == "uk" ? "\(key).\(UkrainianPlural.form(for: count).rawValue)" : key)
                },
                time: { "⏱\($0)" },
                decimalSeparator: self.locale == "uk" ? "," : "."
            )
        }
    }

    private func book(_ reader: Reader, _ content: GameContent) throws -> HelpBook {
        try XCTUnwrap(HelpBook(content: content, passiveMinutes: [30, 60, 90], noteCapacity: 3, voice: reader.voice))
    }

    /// Every page of the guide under the path its button carries — every part
    /// of a list on several pages too (`help:<section>:<topic>:<part>`).
    private func pages(_ book: HelpBook) -> [(path: String, text: String)] {
        [("", book.menu())] + HelpPages.sections.flatMap { section in
            [(section.id, book.page(section))]
                + section.topics.flatMap { topic -> [(path: String, text: String)] in
                    let parts = book.parts(section, topic: topic)
                    guard !parts.isEmpty else { return [("\(section.id):\(topic)", book.page(section, topic: topic))] }
                    return parts.indices.map { ("\(section.id):\(topic):\($0)", book.page(section, topic: topic, part: $0)) }
                }
        }
    }

    // MARK: - Every page, both languages

    func testEveryPageIsFilledAndTelegramTakesIt() throws {
        let content = GameContent(try bundle())
        for (locale, gender) in [("uk", "m"), ("uk", "f"), ("en", "m")] {
            let reader = Reader(try table(locale), locale: locale, gender: gender)
            for (path, text) in pages(try book(reader, content)) {
                XCTAssertEqual(HelpBook.unfilled(in: text), [], "\(locale) \(path)")
                XCTAssertFalse(text.contains("Optional("), "\(locale) \(path)")
                XCTAssertLessThanOrEqual(text.utf16.count, 4096, "\(locale) \(path)")
                XCTAssertFalse(text.contains("\n\n\n"), "\(locale) \(path): an empty list leaves a gap")
                // Telegram refuses the whole message over one stray `<` or `&`.
                // A link is the one other tag (the game's chat, 2026-12-15):
                // an https address an href can hold, every one closed.
                let links = text.components(separatedBy: "<a href=\"").count - 1
                XCTAssertEqual(links, text.components(separatedBy: "</a>").count - 1, "\(locale) \(path): an unclosed link")
                // Italics since 2026-12-19: a long list's second line.
                let bare = text.replacingOccurrences(of: "<b>", with: "").replacingOccurrences(of: "</b>", with: "")
                    .replacingOccurrences(of: "<i>", with: "").replacingOccurrences(of: "</i>", with: "")
                    .replacingOccurrences(of: "<a href=\"https://[^\"<>&\\s]+\">", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "</a>", with: "")
                XCTAssertFalse(bare.contains("<") || bare.contains(">") || bare.contains("&"), "\(locale) \(path)")
                XCTAssertEqual(text.components(separatedBy: "<b>").count,
                               text.components(separatedBy: "</b>").count, "\(locale) \(path)")
                XCTAssertEqual(text.components(separatedBy: "<i>").count,
                               text.components(separatedBy: "</i>").count, "\(locale) \(path)")
            }
            XCTAssertEqual(reader.missed, [], locale)
        }
    }

    /// The game's chat (2026-12-15): one address for the square's «Чат гри» and
    /// the «report» page, the same in both languages, a Telegram link an href
    /// can hold — and never the placeholder it was written with.
    func testTheGameChatIsOneAddress() throws {
        let url = try XCTUnwrap(try table("uk")["chat.url"])
        XCTAssertEqual(try table("en")["chat.url"], url)
        XCTAssertTrue(url.hasPrefix("https://t.me/"), url)
        XCTAssertFalse(url.contains("PASTE"), "chat.url is still the placeholder: put the chat's address in")
        XCTAssertNil(url.rangeOfCharacter(from: CharacterSet(charactersIn: "\"<>&").union(.whitespacesAndNewlines)), url)
        for locale in ["uk", "en"] {
            XCTAssertEqual(try table(locale)["help.report.body"]?.contains("<a href=\"{=chat.url}\">"), true, locale)
            // The screens' last line (`ChatLink`): the address rides in as a value.
            XCTAssertEqual(try table(locale)["capital.chat_link"]?.hasPrefix("<a href=\"%{url}\">"), true, locale)
        }
    }

    /// «⚖️ Правила гри» (2026-12-15): the owner's telegra.ph page, the same
    /// address in both languages — or none yet, and then no button.
    func testTheRulesAreOneAddressOrNone() throws {
        let url = try XCTUnwrap(try table("uk")["rules.url"])
        XCTAssertEqual(try table("en")["rules.url"], url)
        if !url.isEmpty {
            XCTAssertTrue(url.hasPrefix("https://telegra.ph/"), url)
            XCTAssertNil(url.rangeOfCharacter(from: CharacterSet(charactersIn: "\"<>&").union(.whitespacesAndNewlines)), url)
        }
        for locale in ["uk", "en"] { XCTAssertNotNil(try table(locale)["help.button.rules"], locale) }
    }

    /// Telegram caps callback data at 64 bytes, and a path is also how a tap
    /// finds its page, so no two pages may share one.
    func testEveryButtonReachesItsOwnPage() {
        let paths = HelpPages.sections.flatMap { section in
            ["help:\(section.id)"] + section.topics.map { "help:\(section.id):\($0)" }
        }
        XCTAssertEqual(Set(paths).count, paths.count)
        for path in paths { XCTAssertLessThanOrEqual(path.utf8.count, 64, path) }
        for section in HelpPages.sections { XCTAssertEqual(HelpPages.section(section.id), section) }
        XCTAssertNil(HelpPages.section("gone"))
    }

    // MARK: - The numbers follow the content

    private func edited(_ file: String, _ edit: (inout [String: Any]) -> Void) throws -> GameContent {
        let source = Self.root.appendingPathComponent("content/data")
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("help-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: source, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let url = copy.appendingPathComponent(file)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        edit(&json)
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        return GameContent(try ContentLoader.load(from: copy))
    }

    func testAChangedPriceChangesThePage() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        let market = try XCTUnwrap(HelpPages.section("players"))
        let before = try book(reader, GameContent(try bundle())).page(market, topic: "market")
        let after = try book(reader, try edited("market.json") { $0["listingFee"] = 777 }).page(market, topic: "market")
        XCTAssertFalse(before.contains("777"))
        XCTAssertTrue(after.contains("🪙 777"), after)
    }

    func testAFewNumbersReadOffTheShippedContent() throws {
        let content = GameContent(try bundle())
        let reader = Reader(try table("uk"), locale: "uk")
        let pages = Dictionary(uniqueKeysWithValues: pages(try book(reader, content)).map { ($0.path, $0.text) })
        // The beasts stand on several pages since 2026-12-19: read them all.
        let forest = pages.filter { $0.key.hasPrefix("forest:beasts:") }.map(\.value).joined(separator: "\n")
        XCTAssertFalse(forest.isEmpty)
        for enemy in content.enemies where (enemy.depth?.max ?? 0) > 0 {
            XCTAssertTrue(forest.contains("<b>\(reader.text(enemy.nameKey))</b> · рівень \(enemy.level)\n<i>"), enemy.id)
            XCTAssertTrue(forest.contains("📖 \(enemy.xpReward) ·"), enemy.id)
        }
        // The dummy and the registration dog are not met in the forest.
        XCTAssertFalse(forest.contains(reader.text("enemy.training_dummy")))
        let vigor = try XCTUnwrap(pages["character:vigor"])
        XCTAssertTrue(vigor.contains("• 🌰 Лісові горіхи — 5"), vigor)
        XCTAssertFalse(vigor.contains("Кутя"), "a holiday's dish is not an everyday food")
        // The gear sheet's rule, quoted with its own numbers.
        let wear = try XCTUnwrap(pages["gear:wear"])
        XCTAssertTrue(wear.contains("перемога — 1 очко з шансом 50%, втеча — 1, смерть — 2"), wear)
        // The repair's two rates come from the data since 2026-12-23.
        XCTAssertTrue(wear.contains("• зброя — 🪙 0,5 за очко міцності;\n• броня — 25% її ціни за повний ремонт."), wear)
    }

    /// The King's ration (2026-12-22) under the full prices, in the game's own
    /// rounding — and no trace of it once the tuning carries none.
    func testTheRationStandsUnderThePrices() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        func vigor(_ content: GameContent) throws -> String {
            try XCTUnwrap(pages(try book(reader, content)).first { $0.path == "character:vigor" }?.text)
        }
        let fed = try vigor(GameContent(try bundle()))
        XCTAssertTrue(fed.contains("Доки маєток не виросте до 3-го рівня"), fed)
        XCTAssertTrue(fed.contains("крок — 1, атака — 1, втеча — 2, для Мага — 3."), fed)
        XCTAssertTrue(fed.contains("на цю ціну.\n\n<b>Звідки взяти</b>"), fed)
        let bare = try vigor(try edited("tuning/vigor.json") { $0["ration"] = nil })
        XCTAssertFalse(bare.contains("пайок"), bare)
        XCTAssertTrue(bare.contains("вдвічі більше.\n\n<b>Звідки взяти</b>"), bare)
    }

    /// The XP of an outgrown beast (2026-12-25) under «Рівні», one line under the
    /// beasts — and no trace of either once the rule is off.
    func testTheOutgrownBeastsRuleStandsWhereXPIsExplained() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        func texts(_ content: GameContent) throws -> (levels: String, beasts: String) {
            let all = pages(try book(reader, content))
            return (try XCTUnwrap(all.first { $0.path == "character:levels" }?.text),
                    try XCTUnwrap(all.first { $0.path.hasPrefix("forest:beasts:") }?.text))
        }
        let on = try texts(GameContent(try bundle()))
        XCTAssertTrue(on.levels.contains("різниця до 5 рівнів досвіду не зменшує. Кожен рівень понад це забирає 5%, але менше ніж 70% не буде."), on.levels)
        XCTAssertTrue(on.beasts.contains("📖 — повний досвід."), on.beasts)
        let off = try texts(try edited("tuning/progression.json") {
            var gap = $0["xpLevelDiff"] as? [String: Any]
            gap?["perLevel"] = 0.0
            $0["xpLevelDiff"] = gap
        })
        XCTAssertTrue(off.levels.contains("більше за нього досвіду.\n\nСмерть досвіду не забирає."), off.levels)
        XCTAssertFalse(off.beasts.contains("повний досвід"), off.beasts)
    }

    /// «Тут звір удома. Далі вглиб він теж трапляється, тільки рідше.» — under
    /// every page of the beasts while the rule is on (2026-12-29), no trace of it off.
    func testTheBeastsHomeStandsUnderEveryPage() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        func beasts(_ content: GameContent) throws -> [String] {
            pages(try book(reader, content)).filter { $0.path.hasPrefix("forest:beasts") }.map(\.text)
        }
        let line = "Тут звір удома. Далі вглиб він теж трапляється, тільки рідше."
        let on = try beasts(GameContent(try bundle()))
        XCTAssertGreaterThan(on.count, 1)
        for page in on { XCTAssertTrue(page.contains("\n\n\(line)\n\n📖"), page) }
        for page in try beasts(try edited("tuning/exploration.json") { $0["roaming"] = ["each": 0.0, "most": 0.0] }) {
            XCTAssertFalse(page.contains("удома"), page)
        }
    }

    /// The rest at the estate (the owner's, 2026-12-22: 10 → 15 minutes). The
    /// guide prints the whole time from the rate, so a rate rounded carelessly
    /// (0.067) reads «14хв 56сек» there while the profile says 15. The reader
    /// here prints seconds; `Countdown` reads 900 as «15хв».
    func testTheRestReadsFifteenWholeMinutes() throws {
        let content = GameContent(try bundle())
        let reader = Reader(try table("uk"), locale: "uk")
        let page = try XCTUnwrap(pages(try book(reader, content)).first { $0.path == "character:health" }?.text)
        XCTAssertTrue(page.contains("7% щохвилини, з нуля до повного за ⏱900."), page)
        let rate = try XCTUnwrap(content.tuning).vigor.healing.regenPerMinute
        let seconds = try XCTUnwrap(HealingMath.secondsToFull(hp: 0, maxHp: 271, regenPerMinute: rate, elapsedSeconds: 0))
        XCTAssertEqual(HealingMath.minutesToFull(seconds: seconds), 15)
    }

    // MARK: - Lists on several pages (2026-12-19, the owner's picks)

    /// «🐾 Звірі» by the forest's bands: a beast on the page of the band its
    /// ground starts in, each exactly once, the last page «від N км».
    func testTheBeastsArePagedByTheForestsBands() throws {
        let content = GameContent(try bundle())
        let reader = Reader(try table("uk"), locale: "uk")
        let book = try book(reader, content)
        let forest = try XCTUnwrap(HelpPages.section("forest"))
        let labels = book.parts(forest, topic: "beasts")
        XCTAssertEqual(labels, ["1–10 км", "11–20 км", "21–30 км", "від 31 км"])
        let pages = labels.indices.map { book.page(forest, topic: "beasts", part: $0) }
        let bands = try XCTUnwrap(content.zones?.zones).map(\.depth).sorted { $0.min < $1.min }
        for enemy in content.enemies where (enemy.depth?.max ?? 0) > 0 {
            let line = "<b>\(reader.text(enemy.nameKey))</b> · рівень \(enemy.level)\n"
            let on = pages.indices.filter { pages[$0].contains(line) }
            XCTAssertEqual(on.count, 1, "\(enemy.id) stands on \(on)")
            let band = bands.lastIndex { $0.min <= (enemy.depth?.min ?? 0) } ?? 0
            XCTAssertEqual(on.first, Swift.min(band, labels.count - 1), enemy.id)
        }
        for (index, page) in pages.enumerated() {
            XCTAssertTrue(page.hasPrefix("<b>🐾 Звірі · \(labels[index])</b>\n\n"), page)
            XCTAssertTrue(page.contains("Крамар їх не купує"), "the trophies' note stands on every page")
            XCTAssertNil(page.range(of: "</i>\n[^\n]", options: .regularExpression), "a blank line after every beast")
        }
    }

    /// «🏡 Рівні маєтку» five to a page — «потім буде більше рівнів маєтку» —
    /// every level once, the intro on every page.
    func testTheEstateLevelsComeFiveToAPage() throws {
        let content = GameContent(try bundle())
        let reader = Reader(try table("uk"), locale: "uk")
        let book = try book(reader, content)
        let estate = try XCTUnwrap(HelpPages.section("estate"))
        XCTAssertEqual(content.estateUpgrades.maxTier, 7, "the labels below are the shipped seven levels'")
        let labels = book.parts(estate, topic: "levels")
        XCTAssertEqual(labels, ["рівні 1–5", "рівні 6–7"])
        let pages = labels.indices.map { book.page(estate, topic: "levels", part: $0) }
        for tier in 1...content.estateUpgrades.maxTier {
            let name = "<b>\(tier). \(reader.text("estate.tier.\(tier).name"))</b>"
            XCTAssertEqual(pages.filter { $0.contains(name) }.count, 1, name)
            XCTAssertTrue(pages[(tier - 1) / 5].contains(name), name)
        }
        for page in pages { XCTAssertTrue(page.contains("Маєток розбудовують"), "the intro stands on every page") }
        // The title says «рівні» once; the arrows carry the word.
        XCTAssertTrue(pages[0].hasPrefix("<b>🏡 Рівні маєтку · 1–5</b>\n\n"), pages[0])
        XCTAssertTrue(pages[1].hasPrefix("<b>🏡 Рівні маєтку · 6–7</b>\n\n"), pages[1])
    }

    /// A page that holds one level is «рівень N»; a button past the end opens
    /// the last page and a negative one the first; a short topic has no pages.
    func testPagingEdges() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        let six = try edited("estate_upgrades.json") { json in
            json["maxTier"] = 6
            json["progression"] = (json["progression"] as? [[String: Any]])?.filter { ($0["toTier"] as? Int ?? 0) <= 6 }
            json["plotSlotsByTier"] = (json["plotSlotsByTier"] as? [Int]).map { Array($0.prefix(6)) }
        }
        let estate = try XCTUnwrap(HelpPages.section("estate"))
        XCTAssertEqual(try book(reader, six).parts(estate, topic: "levels"), ["рівні 1–5", "рівень 6"])

        let book = try book(reader, GameContent(try bundle()))
        let forest = try XCTUnwrap(HelpPages.section("forest"))
        let last = book.parts(forest, topic: "beasts").count - 1
        XCTAssertEqual(book.page(forest, topic: "beasts", part: 99), book.page(forest, topic: "beasts", part: last))
        XCTAssertEqual(book.page(forest, topic: "beasts", part: -1), book.page(forest, topic: "beasts", part: 0))
        XCTAssertEqual(book.parts(forest, topic: "death"), [])
        XCTAssertEqual(book.page(forest, topic: "death", part: 3), book.page(forest, topic: "death"))
    }

    /// The review of 2026-12-19: a forest whose bands hold no beast that spawns —
    /// content the validator only warns about — has no parts, and its page
    /// draws without one instead of reading parts[-1].
    func testABeastlessForestDrawsItsPage() throws {
        let reader = Reader(try table("uk"), locale: "uk")
        let beastless = try edited("enemies.json") { json in
            json["enemies"] = (json["enemies"] as? [[String: Any]])?.map { enemy in
                var copy = enemy
                copy["depth"] = ["min": 0, "max": 0]
                copy["beyondHorizon"] = false
                return copy
            }
        }
        let book = try book(reader, beastless)
        let forest = try XCTUnwrap(HelpPages.section("forest"))
        XCTAssertEqual(book.parts(forest, topic: "beasts"), [])
        XCTAssertTrue(book.page(forest, topic: "beasts", part: 2).hasPrefix("<b>🐾 Звірі</b>\n\n"))
    }

    /// Checks the checker: a placeholder nothing answers is reported, whichever
    /// of the two spellings it wears.
    func testAnUnknownPlaceholderIsReported() throws {
        var table = try table("uk")
        table["help.report.body"] = "Напишіть {nobody} або %{noone}"
        let reader = Reader(table, locale: "uk")
        let report = try XCTUnwrap(HelpPages.section("report"))
        let text = try book(reader, GameContent(try bundle())).page(report)
        XCTAssertEqual(HelpBook.unfilled(in: text), ["nobody", "noone"])
    }

    // MARK: - The validator

    func testTheValidatorRequiresEveryPage() throws {
        let content = try bundle()
        var uk = try table("uk")
        let en = try table("en")
        func missing(_ uk: [String: String]) -> [String] {
            ContentValidator.validate(content, localizations: LocaleIndex(tables: ["en": en, "uk": uk]))
                .errors.filter { $0.path == "help" }.map(\.message)
        }
        XCTAssertEqual(missing(uk), [])
        uk.removeValue(forKey: "help.capital.tarot.body")
        XCTAssertEqual(missing(uk), ["missing key \"help.capital.tarot.body\""])
        // The governor's page stands on both forms, not on one.
        uk = try table("uk")
        uk.removeValue(forKey: "help.forest.expedition.body.f")
        XCTAssertEqual(missing(uk), ["missing key \"help.forest.expedition.body\""])
    }

    // MARK: - What the guide says in words

    /// «Продає вдвічі дорожче, ніж купує.»
    func testTheTraderSellsAtTwiceHisPrice() throws {
        for listing in try XCTUnwrap(bundle().trader).listings {
            guard let silver = listing.buyPacketSilver, let quantity = listing.buyPacketQty else { continue }
            XCTAssertEqual(silver * listing.sellPacketQty, 2 * listing.sellPacketSilver * quantity, listing.itemId)
        }
    }

    /// «Дорогою додому звірі трапляються навіть частіше, а знахідок менше … з
    /// третього разу звірів там не буде, а знахідок стане вдвічі менше».
    func testTheWalkHomeAndTheWornGround() throws {
        let tiers = try XCTUnwrap(bundle().tuning).exploration.weightTiers.sorted { $0.priorVisits < $1.priorVisits }
        XCTAssertEqual(tiers.map(\.priorVisits), [0, 1, 2])
        XCTAssertGreaterThan(tiers[1].encounter, tiers[0].encounter)
        XCTAssertLessThan(tiers[1].loot, tiers[0].loot)
        XCTAssertEqual(tiers[2].encounter, 0)
        XCTAssertEqual(Double(tiers[0].loot) / Double(tiers[2].loot), 5, accuracy: 0.3)
    }

    /// «руди, глини, картоплі та яєць глибше більше. Глина рідкісна всюди, а з
    /// трав найрідкісніша сон-трава».
    func testTheFindsByDepth() throws {
        let zones = try XCTUnwrap(bundle().zones)
        func share(_ zone: ZoneDTO, _ id: String) -> Double {
            Double(zone.forage.first { $0.itemId == id }?.weight ?? 0) / Double(zone.forage.map(\.weight).reduce(0, +))
        }
        let first = try XCTUnwrap(zones.zones.first), last = try XCTUnwrap(zones.zones.last)
        for id in ["mat.iron_ore", "mat.clay", "food.potato", "food.duck_egg"] {
            XCTAssertGreaterThan(share(last, id), share(first, id), id)
        }
        for zone in zones.zones {
            XCTAssertEqual(zone.forage.min { $0.weight < $1.weight }?.itemId, "mat.clay", zone.id)
            XCTAssertEqual(Set(zone.forage.map(\.itemId)), Set(first.forage.map(\.itemId)), zone.id)
        }
        XCTAssertEqual(zones.herbs.min { $0.weight < $1.weight }?.itemId, "mat.herb_pasque_flower")
    }

    /// «Лицар — найбільше здоров'я й захист … Лучник — найкраща влучність та
    /// ухилення … Маг — найвища атака й крит, зате найменше здоров'я. Найлегше
    /// тікає з бою.»
    func testTheClassesAreWhatTheGuideCallsThem() throws {
        let tuning = try XCTUnwrap(bundle().tuning)
        func best(_ value: (ClassStartDTO) -> Int) -> String? {
            tuning.progression.classes.max { value($0) < value($1) }?.characterClass
        }
        XCTAssertEqual(best(\.hp), "warrior")
        XCTAssertEqual(best(\.defense), "warrior")
        XCTAssertEqual(best(\.accuracy), "archer")
        XCTAssertEqual(best(\.dodge), "archer")
        XCTAssertEqual(best(\.attack), "mage")
        XCTAssertEqual(best(\.crit), "mage")
        XCTAssertEqual(best { -$0.hp }, "mage")
        XCTAssertEqual(tuning.combat.flee.byClass.max { $0.chance < $1.chance }?.characterClass, "mage")
    }

    /// «друга коштує подвійний набір матеріалів, третя — потрійний і так далі»,
    /// and every level of the estate brings one more plot and a bigger store.
    func testTheEstateGrowsAsTheGuideSays() throws {
        let bundle = try bundle()
        let build = try XCTUnwrap(bundle.plots?.build)
        XCTAssertEqual(build.multiplierByPlotNumber, Array(1...build.multiplierByPlotNumber.count))
        XCTAssertFalse(build.firstPlotLeavesOut.isEmpty)
        let slots = bundle.estateUpgrades.plotSlotsByTier
        XCTAssertEqual(slots, Array(slots[0]..<(slots[0] + slots.count)))
        let caps = try XCTUnwrap(bundle.tuning).progression.warehouseCapByEstateLevel
        XCTAssertEqual(caps, Array(Set(caps)).sorted())
        // «Перше розширення … далі по одному з кожним рівнем маєтку.»
        let bags = bundle.bags.progression.map(\.requiredEstateLevel)
        XCTAssertEqual(bags, Array(bags[0]..<(bags[0] + bags.count)))
    }

    /// «Майстер — досвідом, Шинкар — снагою і рецептами, Ворожка — снагою …
    /// Крамар платить лише сріблом», and all four in silver.
    func testWhoPaysWithWhat() throws {
        let bundle = try bundle()
        let pools = Dictionary(uniqueKeysWithValues: try XCTUnwrap(bundle.quests).pools.map { ($0.npc, $0.quests) })
        XCTAssertEqual(Set(pools.keys), ["trader", "master", "tavern", "fortune"])
        for (npc, quests) in pools {
            for quest in quests {
                XCTAssertGreaterThan(quest.reward.silver, 0, quest.id)
                XCTAssertEqual(quest.reward.xp > 0, npc == "master", quest.id)
                XCTAssertEqual(quest.reward.vigor > 0, ["tavern", "fortune"].contains(npc), quest.id)
            }
        }
        XCTAssertEqual(Set(bundle.recipeUnlocks.map(\.npc)), ["tavern"])
    }

    /// «За златники там можна змінити клас … Там само можна змінити ім'я … і назву
    /// маєтку … А ще там наймають бричку … Або скакуна … Срібло, їжу чи
    /// спорядження за них не продають.» (the rename charters joined on 2026-12-16,
    /// `spec-chancellery.md`; the Brychka on 2026-12-17, `spec-brychka.md`; the
    /// Skakun the same day, `spec-skakun.md`).
    func testZlatnyksBuyTheClassTheTwoNamesTheBrychkaAndTheSkakunAlone() throws {
        XCTAssertEqual(try XCTUnwrap(bundle().treasury).items.map(\.kind),
                       [TreasuryKind.classChange, .nameChange, .estateNameChange, .brychka, .skakun, .compass].map(\.rawValue))
    }

    /// «Кровна жага … дії коштують більше снаги», the other two do not; what each
    /// stance raises is what its line names.
    func testTheStances() throws {
        let stances = Dictionary(uniqueKeysWithValues:
            try XCTUnwrap(bundle().tuning).combat.stances.byId.map { ($0.characterClass, $0) })
        for cls in ["warrior", "mage"] {
            let stance = try XCTUnwrap(stances[cls])
            XCTAssertGreaterThan(stance.attackMultiplier, 1, cls)
            XCTAssertGreaterThan(stance.defenseMultiplier, 1, cls)
            XCTAssertEqual(stance.vigorMultiplier > 1, cls == "warrior", cls)
        }
        let archer = try XCTUnwrap(stances["archer"])
        for value in [archer.attackMultiplier, archer.critMultiplier, archer.accuracyMultiplier, archer.dodgeMultiplier] {
            XCTAssertGreaterThan(value, 1)
        }
        XCTAssertEqual(archer.vigorMultiplier, 1)
    }
}
