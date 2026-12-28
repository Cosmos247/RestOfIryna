//
//  ChatThanksTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//

import XCTest
@testable import ROIContent

final class ChatThanksTests: XCTestCase {

    func testTheWordsOfTheChat() {
        for text in ["дякую", "Дякую!", "ДЯКУЮ", "дякууую)", "Дякуюююю", "щиро дякую 🙏❤️", "Дякуємо🫶🏻", "дякуюємо тобі", "дяка",
                     "Ага\nДяк", "Мерсі", "спасибі", "Спасіба, друже", "за ремонт пасібачкі", "спс", "+, дякую",
                     "зрозумів,дякую", "Чи ні? Дякую!", "не бачив цього, дякую"] {
            XCTAssertTrue(ChatThanks.isThanks(text), text)
        }
        for text in ["ні, дякую", "Не дякую", "нє,  дякую", "не дякуй", "нема за що дякувати", "будемо вдячні за допомогу", "подяка",
                     "дякували вже", "запас", "🤝", ""] {
            XCTAssertFalse(ChatThanks.isThanks(text), text)
        }
        XCTAssertFalse(ChatThanks.isThanks(nil))
    }

    /// The stretch is counted in UTF-16, as Telegram counts it: an emoji is two.
    func testATagIsThankedInItsOwnLine() {
        func tag(_ text: String, _ name: String) -> String? {
            let place = (text as NSString).range(of: name)
            return ChatThanks.thankedTag(in: text, at: place.location, length: place.length)
        }
        XCTAssertEqual(tag("@mur дякую за залізо!", "@mur"), "@mur")
        XCTAssertEqual(tag("🤗❤️ дякую @Mur_1 ))", "@Mur_1"), "@Mur_1")
        XCTAssertEqual(tag("Привіт!\nвеличезне дякую, @mur\nДо завтра", "@mur"), "@mur")
        XCTAssertNil(tag("@mur\nне зрозумів, як діє прийом?\nДякую.", "@mur"))
        XCTAssertNil(tag("ні, дякую @mur", "@mur"))
        XCTAssertNil(ChatThanks.thankedTag(in: "дякую", at: 3, length: 9))
        XCTAssertNil(ChatThanks.thankedTag(in: nil, at: 0, length: 1))
    }

    /// Between the chat's own longest gap for one help and its shortest for two.
    func testThePauseTellsOneDeedFromTwo() {
        XCTAssertGreaterThan(ChatThanks.pause, 27 * 60)
        XCTAssertLessThan(ChatThanks.pause, 93 * 60)
    }

    /// The owner's line (2026-12-25), and the round numbers' own.
    func testTheLine() throws {
        for (language, plain, round) in [("uk", "🤝 <b>Мур</b>: +1 подяка · тепер 12", "🎉 <b>Мур</b>: +1 подяка · уже 25!"),
                                         ("en", "🤝 <b>Мур</b>: +1 thanks · now 12", "🎉 <b>Мур</b>: +1 thanks · 25 already!")] {
            let words = try Self.words(language)
            XCTAssertEqual(ChatThanks.text(nickname: "Мур", count: 12, words), plain)
            XCTAssertEqual(ChatThanks.text(nickname: "Мур", count: 25, words), round)
        }
        XCTAssertTrue(ChatThanks.text(nickname: "<A&B>", count: 1, try Self.words("uk")).contains("<b>&lt;A&amp;B&gt;</b>"))
        XCTAssertEqual((1...400).filter(ChatThanks.isRound), [10, 25, 50, 100, 200, 300, 400])
    }

    private static func words(_ language: String) throws -> GovernorCard.Words {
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
            return line
        }
    }
}
