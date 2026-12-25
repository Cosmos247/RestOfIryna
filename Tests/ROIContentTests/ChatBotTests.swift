//
//  ChatBotTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//

import XCTest
@testable import ROIContent

final class ChatBotTests: XCTestCase {

    func testARoundMovesTheTally() {
        var tally = TavernTally()
        for round in [TavernTally.Round.win, .win, .tie, .win] { tally = tally.after(round, wager: 10) }
        XCTAssertEqual(tally, TavernTally(wins: 3, streak: 3, bestStreak: 3, silverWon: 30))
        tally = tally.after(.lose, wager: 50)
        XCTAssertEqual(tally, TavernTally(wins: 3, losses: 1, streak: 0, bestStreak: 3, silverWon: 30, silverLost: 50))
        tally = tally.after(.win, wager: 5)
        XCTAssertEqual(tally, TavernTally(wins: 4, losses: 1, streak: 1, bestStreak: 3, silverWon: 35, silverLost: 50))
    }

    /// The card drawn from the real `uk.json`, against the owner's sample.
    func testTheCardIsTheOwnersSample() throws {
        XCTAssertEqual(try Self.draw(Self.sample), """
            📜 <b>Картка намісниці</b>
            👤 <b>Ірина Чемерис</b> · 🏹 Лучник, рівень 5
            🏰 Маєток «Харків🌃», рівень 2
            🛡 Гільдія: поки немає

            ⚔️ <b>Подвиги</b>
            🌲 Найдальший похід: 8 км
            🦵 Падінь у лісі: 27
            🤝 Подяк: 12
            🎖 Честь: 1000 · ліга «Боєць»
            🏆 Місце в рейтингу: 51

            🍺 <b>У шинку</b>
            🎯 Влучанка: 13 перемог · серія 4
            🎲 Кості: 12 перемог · серія 3
            🪙 Виграно: 450 · програно: 300
            """)
    }

    func testTheCardOfAGuildMemberAndTheThreePlurals() throws {
        var card = Self.sample
        card.gender = nil
        card.characterClass = "mage"
        card.estateName = "A & B"
        card.guild = "🐺 Вовки"
        card.darts = TavernTally(wins: 21, bestStreak: 6)
        card.dice = TavernTally(wins: 2, bestStreak: 1)
        let text = try Self.draw(card)
        for line in ["<b>Картка намісника</b>", "🔮 Маг, рівень 5", "«A &amp; B»", "Гільдія: 🐺 Вовки",
                     "21 перемога · серія 6", "2 перемоги · серія 1", "Виграно: 0 · програно: 0"] {
            XCTAssertTrue(text.contains(line), "«\(line)» is not in:\n\(text)")
        }
    }

    private static let sample = GovernorCard(
        nickname: "Ірина Чемерис", gender: "f", characterClass: "archer", level: 5, estateName: "Харків🌃",
        estateLevel: 2, guild: nil, deepestKm: 8, forestFalls: 27, thanks: 12, honor: 1000, leagueKey: "arena.league.fighter", place: 51,
        darts: TavernTally(wins: 13, bestStreak: 4, silverWon: 250, silverLost: 100),
        dice: TavernTally(wins: 12, bestStreak: 3, silverWon: 200, silverLost: 200))

    /// Fails on a key `uk.json` lacks, a value no line prints and a placeholder left bare.
    private static func draw(_ card: GovernorCard) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let uk = try JSONDecoder().decode([String: String].self,
                                          from: Data(contentsOf: root.appendingPathComponent("Localizations/uk.json")))
        let text = card.text { key, values in
            guard var line = uk[key] else { XCTFail("no \(key) in uk.json"); return key }
            for (name, value) in values {
                XCTAssertTrue(line.contains("%{\(name)}"), "\(key) does not print \(name)")
                line = line.replacingOccurrences(of: "%{\(name)}", with: value)
            }
            return line
        }
        XCTAssertFalse(text.contains("%{"), text)
        return text
    }

    func testATagHoldsNoEmojiAndAtMostSixteenCharacters() {
        XCTAssertEqual(ChatTag.from(nickname: "Мур"), "Мур")
        XCTAssertEqual(ChatTag.from(nickname: "🐺 Вовк"), "Вовк")
        XCTAssertEqual(ChatTag.from(nickname: "Ірина Чемерис"), "Ірина Чемерис")
        XCTAssertEqual(ChatTag.from(nickname: "Абвгдежзиклмнопр"), "Абвгдежзиклмнопр")          // 16
        XCTAssertEqual(ChatTag.from(nickname: "Лицар Північного Лісу"), "Лицар Північного")     // 21 → a word off
        XCTAssertEqual(ChatTag.from(nickname: "Абвгдежзиклмнопрстуф"), "Абвгдежзиклмнопр")      // one word, 20 → cut
        XCTAssertNil(ChatTag.from(nickname: ""))
    }

    func testAMarketPostNeedsOneOfThreeTags() {
        for text in ["#продам глину, 10 шт по 5 срібла", "Доброго дня!\n#Куплю 3 шкури", "ПРОДАНО #продам шолом",
                     "#обмін дошки на глину", "#продам", "#терміново#куплю залізо"] {
            XCTAssertTrue(MarketRules.isListing(text), text)
        }
        for text in ["а скільки за шолом?", "продам шолом за 90", "#продамся 1", "# продам", "/card", ""] {
            XCTAssertFalse(MarketRules.isListing(text), text)
        }
        XCTAssertFalse(MarketRules.isListing(nil))
    }

    /// Every key the bot's sources name is in both languages.
    func testEveryKeyTheBotNamesExists() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("ChatBot")
        var keys: Set<String> = []
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: /"(chatbot\.[a-z_.]*[a-z])"/) { keys.insert(String(match.1)) }
        }
        XCTAssertTrue(keys.isSuperset(of: ["chatbot.start", "chatbot.cmd.card", "chatbot.card.unknown"]))
        for language in ["uk", "en"] {
            let copy = try JSONDecoder().decode([String: String].self, from: Data(
                contentsOf: root.appendingPathComponent("Localizations/\(language).json")))
            for key in keys { XCTAssertNotNil(copy[key], "\(key) is not in \(language).json") }
        }
    }

    func testACommandIsReadWithAndWithoutTheBotsName() {
        XCTAssertEqual(ChatCommand.parse("/card", botUsername: "ArtaniaChatBot"), .card)
        XCTAssertEqual(ChatCommand.parse("/card@artaniachatbot", botUsername: "ArtaniaChatBot"), .card)
        XCTAssertEqual(ChatCommand.parse("/Card please", botUsername: nil), .card)
        XCTAssertEqual(ChatCommand.parse("/start", botUsername: nil), .start)
    }

    func testTheWordAloneAsksForTheCard() {
        for text in ["картка", "Картка", "КАРТКА", " картка \n"] {
            XCTAssertEqual(ChatCommand.parse(text, botUsername: nil), .card, text)
        }
        for text in ["моя картка", "картка гарна", "де картка?", "картки", "#картка", "картка@ArtaniaChatBot", "/картка"] {
            XCTAssertNil(ChatCommand.parse(text, botUsername: "ArtaniaChatBot"), text)
        }
    }

    func testAnythingElseIsNotOurs() {
        XCTAssertNil(ChatCommand.parse("/card@artania_gamebot", botUsername: "ArtaniaChatBot"))
        XCTAssertNil(ChatCommand.parse("/card@ArtaniaChatBot", botUsername: nil))
        XCTAssertNil(ChatCommand.parse("card", botUsername: nil))
        XCTAssertNil(ChatCommand.parse("/cards", botUsername: nil))
        XCTAssertNil(ChatCommand.parse("дивіться: /card", botUsername: nil))
        XCTAssertNil(ChatCommand.parse("/", botUsername: nil))
        XCTAssertNil(ChatCommand.parse("", botUsername: nil))
        XCTAssertNil(ChatCommand.parse(nil, botUsername: nil))
    }
}
