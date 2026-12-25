//
//  ChatGreetingTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//

import XCTest
@testable import ROIContent
import ROISim

final class ChatGreetingTests: XCTestCase {

    private static let noon = 12

    /// The owner's ten texts (2026-12-25), from the real `uk.json`.
    func testTheTenTextsAreTheOwners() throws {
        let words = try Self.words("uk")
        let beginner = Self.card(level: 3, km: 4)
        let veteran = Self.card(level: 17, km: 10)
        let walker = Self.card(level: 9, km: 34)
        func text(_ card: GovernorCard?, members: Int? = 61, hour: Int = ChatGreetingTests.noon) -> String {
            Self.choose(card, members: members, hour: hour).text(words)
        }
        let plain = Set((0..<40).map { Self.choose(nil, hour: Self.noon, seed: $0).text(words) })
        XCTAssertEqual(plain, [
            "👋 Вітаємо в чаті Артанії, <b>Олег</b>! Тут гомонять намісники: радяться, торгуються й хизуються здобиччю.",
            "📜 Писар вмочує перо й виводить новий рядок: «<b>Олег</b>». Вітаємо в чаті Артанії! Питайте сміливо, тут люблять давати поради.",
            "🏰 Варта біля брами киває: «Проходьте, <b>Олег</b>, тут свої». Вітаємо в чаті Артанії!",
        ])
        XCTAssertEqual(text(beginner), "🌱 Вітаємо, <b>Олег</b>! Про маєток «Вербівка» тут уже чули. "
            + "Перші дні в Артанії найважчі, тож питайте: підкажемо.")
        XCTAssertEqual(text(veteran), "⚔️ Розступіться, намісники: <b>Олег</b>, рівень 17! "
            + "Вітаємо в чаті, тут є з ким помірятися походами.")
        XCTAssertEqual(text(walker), "🌲 <b>Олег</b> знає ліс аж до 34 км. Вітаємо в чаті! "
            + "Такі розповіді тут слухають до ранку.")
        XCTAssertEqual(text(nil, hour: 23), "🌙 Столиця спить, а брама чату відчинена. Вітаємо, <b>Олег</b>! "
            + "Хтось із намісників точно ще сидить біля вогню.")
        XCTAssertEqual(text(nil, hour: 7), "🌅 Півні ще не докричали, а в чаті вже нове ім'я. Доброго ранку, <b>Олег</b>!")
        XCTAssertEqual(text(nil, members: 100), "🎉 Заходить <b>Олег</b>, і нас у чаті вже 100! Вітаємо!")
        XCTAssertEqual(ChatGreeting.several(["Олег", "Ірина", "Тарас"]).text(words),
                       "👥 Біля брами одразу кілька нових облич: <b>Олег</b>, <b>Ірина</b>, <b>Тарас</b>. Вітаємо в чаті Артанії!")
    }

    /// Fails on a text a language lacks, a value it does not print and a bare placeholder.
    func testEveryTextIsInBothLanguages() throws {
        for language in ["uk", "en"] {
            let words = try Self.words(language)
            var seen: Set<ChatGreeting.Kind> = [.several]
            _ = ChatGreeting.several(["Олег", "Ірина"]).text(words)
            for card in [nil, Self.card(level: 1, km: 0), Self.card(level: 17, km: 34)] {
                for (hour, members) in [(Self.noon, 61), (0, 61), (5, 61), (Self.noon, 150)] {
                    for seed in 0..<20 {
                        let greeting = Self.choose(card, members: members, hour: hour, seed: UInt64(seed))
                        _ = greeting.text(words)
                        seen.insert(greeting.kind)
                    }
                }
            }
            XCTAssertEqual(seen, Set(ChatGreeting.Kind.allCases), language)
        }
    }

    /// The group's round number, then the player, then the hour, then any.
    func testTheMostParticularCircumstanceSpeaks() {
        let veteran = Self.card(level: 17, km: 10)
        XCTAssertEqual(Self.choose(veteran, members: 100, hour: 0).kind, .round)
        XCTAssertEqual(Self.choose(veteran, members: 101, hour: 0).kind, .veteran)
        XCTAssertEqual(Self.choose(nil, members: 101, hour: 0).kind, .night)
        XCTAssertEqual(Self.choose(nil, members: nil, hour: 0).kind, .night)
        XCTAssertEqual(Self.choose(nil, members: 0, hour: 0).kind, .night)
        // Neither new nor strong nor far: greeted like anybody.
        XCTAssertTrue([.chat, .scribe, .guards].contains(Self.choose(Self.card(level: 9, km: 24), hour: Self.noon).kind))
    }

    func testTheBounds() {
        func kinds(level: Int, km: Int) -> Set<ChatGreeting.Kind> {
            Set((0..<40).map { Self.choose(Self.card(level: level, km: km), hour: 0, seed: $0).kind })
        }
        XCTAssertEqual(kinds(level: 5, km: 0), [.beginner])
        XCTAssertEqual(kinds(level: 6, km: 24), [.night])
        XCTAssertEqual(kinds(level: 14, km: 25), [.farWalker])
        XCTAssertEqual(kinds(level: 15, km: 24), [.veteran])
        XCTAssertEqual(kinds(level: 15, km: 25), [.veteran, .farWalker])
        let byHour = (0..<24).map { Self.choose(nil, hour: $0).kind }
        for hour in 0..<24 {
            switch hour {
            case 23, 0...4: XCTAssertEqual(byHour[hour], .night, "\(hour)")
            case 5...8: XCTAssertEqual(byHour[hour], .morning, "\(hour)")
            default: XCTAssertTrue([.chat, .scribe, .guards].contains(byHour[hour]), "\(hour)")
            }
        }
    }

    /// A text just said gives way to the next circumstance.
    func testNeverTheSameTextTwiceInARow() {
        let beginner = Self.card(level: 2, km: 1)
        XCTAssertEqual(Self.choose(beginner, hour: 0, last: .beginner).kind, .night)
        XCTAssertEqual(Self.choose(Self.card(level: 20, km: 40), hour: 0, last: .veteran).kind, .farWalker)
        for card in [nil, beginner, Self.card(level: 20, km: 40)] {
            for hour in [0, 6, Self.noon] {
                var last: ChatGreeting.Kind?
                for seed in 0..<50 {
                    let kind = Self.choose(card, members: 100, hour: hour, last: last, seed: UInt64(seed)).kind
                    XCTAssertNotEqual(kind, last)
                    last = kind
                }
            }
        }
    }

    /// Telegram refuses a message whose name was taken for markup.
    func testNamesAreEscaped() throws {
        let words = try Self.words("uk")
        XCTAssertTrue(ChatGreeting.several(["<A&B>", "Ірина"]).text(words).contains("<b>&lt;A&amp;B&gt;</b>, <b>Ірина</b>"))
        var card = Self.card(level: 1, km: 0)
        card.estateName = "A & B"
        var random = SplitMix64(seed: 1)
        let text = ChatGreeting.choose(for: .init(name: "<i>", card: card), members: nil, at: Self.at(Self.noon), last: nil,
                                       using: &random).text(words)
        XCTAssertTrue(text.contains("<b>&lt;i&gt;</b>") && text.contains("«A &amp; B»"), text)
    }

    // MARK: - Helpers

    private static func choose(_ card: GovernorCard?, members: Int? = 61, hour: Int, last: ChatGreeting.Kind? = nil,
                               seed: UInt64 = 1) -> ChatGreeting {
        var random = SplitMix64(seed: seed)
        return .choose(for: .init(name: "Олег", card: card), members: members, at: at(hour), last: last, using: &random)
    }

    /// `hour` in Kyiv on a winter day (UTC+2).
    private static func at(_ hour: Int) -> Date {
        ISO8601DateFormatter().date(from: "2026-12-24T22:30:00Z")!.addingTimeInterval(Double(hour) * 3600)
    }

    private static func card(level: Int, km: Int) -> GovernorCard {
        GovernorCard(nickname: "Мур", gender: "m", characterClass: "mage", level: level, estateName: "Вербівка", estateLevel: 1,
                     guild: nil, deepestKm: km, forestFalls: 0, thanks: 0, honor: 1000, leagueKey: "arena.league.fighter", place: 1,
                     darts: TavernTally(), dice: TavernTally())
    }

    private static func words(_ language: String) throws -> ChatGreeting.Words {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let copy = try JSONDecoder().decode([String: String].self, from: Data(
            contentsOf: root.appendingPathComponent("Localizations/\(language).json")))
        return { key, values in
            guard var line = copy[key] else { XCTFail("no \(key) in \(language).json"); return key }
            for (name, value) in values {
                XCTAssertTrue(line.contains("%{\(name)}"), "\(key) does not print \(name) in \(language)")
                line = line.replacingOccurrences(of: "%{\(name)}", with: value)
            }
            XCTAssertFalse(line.contains("%{"), line)
            return line
        }
    }
}
