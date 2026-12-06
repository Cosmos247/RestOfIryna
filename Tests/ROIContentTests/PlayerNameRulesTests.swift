//
//  PlayerNameRulesTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.10.2026.
//
//  A nickname or an estate name may carry an apostrophe inside a word
//  (2026-10-11, the owner's call): all three keyboard forms are accepted and
//  stored as U+0027, and everything the rule refused before is still refused.
//

import XCTest
@testable import ROIContent

final class PlayerNameRulesTests: XCTestCase {

    private func check(_ text: String, _ length: ClosedRange<Int> = PlayerNameRules.estateNameLength) -> PlayerNameRules.Violation? {
        PlayerNameRules.violation(of: PlayerNameRules.normalized(text), length: length)
    }

    /// The names that were refused before the change, in every apostrophe form.
    func testAnApostropheInsideAWordIsAccepted() {
        for apostrophe in ["'", "\u{02BC}", "\u{2019}"] {
            XCTAssertNil(check("Дар\(apostrophe)я", PlayerNameRules.nicknameLength), apostrophe)
            XCTAssertNil(check("Солов\(apostrophe)їний гай"), apostrophe)
            XCTAssertNil(check("O\(apostrophe)Brien", PlayerNameRules.nicknameLength), apostrophe)
            // Unnormalized too: the rule itself knows every form.
            XCTAssertNil(PlayerNameRules.violation(of: "Мар\(apostrophe)яна", length: PlayerNameRules.nicknameLength), apostrophe)
        }
    }

    /// Every form is stored as U+0027, and nothing else in the name changes.
    func testEveryApostropheFormIsStoredAsOne() {
        XCTAssertEqual(PlayerNameRules.normalized("Дар'я"), "Дар'я")
        XCTAssertEqual(PlayerNameRules.normalized("Дар\u{02BC}я"), "Дар'я")
        XCTAssertEqual(PlayerNameRules.normalized("Дар\u{2019}я"), "Дар'я")
        XCTAssertEqual(PlayerNameRules.normalized("Солов\u{02BC}їний гай 7"), "Солов'їний гай 7")
        XCTAssertEqual(PlayerNameRules.normalized("Вишневий сад"), "Вишневий сад")
    }

    /// An apostrophe stands between two letters — never at an edge, beside a
    /// space or a digit, or twice in a row.
    func testAnApostropheMustSitBetweenTwoLetters() {
        for text in ["'Дарья", "Дарья'", "Дар''я", "Дар' я", "Дар 'я", "5'я", "Дар'5", "''"] {
            XCTAssertEqual(check(text), .invalidCharacters, text)
        }
        XCTAssertEqual(check("Дар\u{02BC}\u{2019}я"), .invalidCharacters, "two forms side by side are still two")
    }

    /// Everything refused before the apostrophe was allowed is still refused,
    /// for the same reason and in the same order.
    func testTheOtherRulesStillHold() {
        XCTAssertEqual(check(" Сад"), .edgeSpace)
        XCTAssertEqual(check("Сад "), .edgeSpace)
        XCTAssertEqual(check("Вишневий  сад"), .consecutiveSpaces)
        XCTAssertEqual(check("Я"), .tooShort)
        XCTAssertEqual(check(String(repeating: "я", count: 31)), .tooLong)
        XCTAssertEqual(check(String(repeating: "я", count: 21), PlayerNameRules.nicknameLength), .tooLong)
        for text in ["Дар'я!", "Сад.", "Ыгрок", "<b>Сад</b>", "Сад&Co"] {
            XCTAssertEqual(check(text), .invalidCharacters, text)
        }
        XCTAssertNil(check("Вишневий сад 2"))
    }

    // MARK: - 2026-12-06 (`spec-names.md`)

    /// The joiners: a hyphen between letters, an underscore between letters or
    /// digits, a dot after a letter before a letter or a space.
    func testTheJoinersStandBetween() {
        for text in ["Анна-Марія", "Сірий-Вовк", "Dark-Wood", "Dark_Knight", "Wolf_88", "Сад_1", "St. George", "O.Henry"] {
            XCTAssertNil(check(text), text)
        }
        for text in ["-Вовк", "Вовк-", "Во--вк", "Во- вк", "5-5", "_Вовк", "Вовк_", "Во__вк", ".Вовк", "Вовк.", "5.5", "Во.-вк"] {
            XCTAssertEqual(check(text), .invalidCharacters, text)
        }
    }

    /// Latin letters with diacritics, however the accent was typed; × and ÷ and
    /// every other script stay out.
    func testLatinWithDiacritics() {
        for text in ["Zoë", "José", "Łukasz", "Søren", "Čapek", "Ñandú"] {
            XCTAssertNil(check(PlayerNameRules.normalized(text)), text)
        }
        XCTAssertNil(check(PlayerNameRules.normalized("Jose\u{0301}")), "a decomposed é composes")
        for text in ["A×B", "Ωmega", "Ыгрок", "Ёлка"] {
            XCTAssertEqual(check(text), .invalidCharacters, text)
        }
    }

    /// One emoji at the start and one at the end, each with or without one
    /// space; none inside, never two at an end, never a letter dressed as one.
    func testAnEmojiAtEachEnd() {
        for text in ["🐺 Вовк", "🐺Вовк", "Вовк 🔥", "🐺 Вовк 🔥", "❤️ Дар'я", "Вовк 👍🏽", "🇺🇦 Козак", "Сад🌳"] {
            XCTAssertNil(check(text), text)
        }
        for text in ["Во🐺вк", "🐺🐺 Вовк", "Вовк 🔥🔥", "🅰 Вовк", "Ⓐ Вовк", "1️⃣ Вовк", "🇦 Вовк", "© Вовк"] {
            XCTAssertEqual(check(text), .invalidCharacters, text)
        }
        XCTAssertEqual(check("🐺"), .tooShort, "an emoji alone has no core")
        XCTAssertEqual(check("🐺 Я 🔥"), .tooShort, "the emoji are outside the length")
        let twenty = "🐺 " + String(repeating: "я", count: 20) + " 🔥"
        XCTAssertNil(check(twenty, PlayerNameRules.nicknameLength))
    }

    /// Two nicknames are one when they read the same: case, emoji, accents,
    /// spaces, joiners and Latin look-alikes make no new name.
    func testTheUniqueKey() {
        let key = PlayerNameRules.uniqueKey("Вовк")
        for same in ["вовк", "ВОВК", "🐺 Вовк", "Вовк 🔥", "Во-вк", "Во_вк", "Bовк", "Boвк"] {
            XCTAssertEqual(PlayerNameRules.uniqueKey(same), key, same)
        }
        for other in ["Вовкк", "Вовка", "Wolf"] {
            XCTAssertNotEqual(PlayerNameRules.uniqueKey(other), key, other)
        }
        XCTAssertEqual(PlayerNameRules.uniqueKey("Анна Марія"), PlayerNameRules.uniqueKey("Анна-Марія"))
        XCTAssertEqual(PlayerNameRules.uniqueKey("José"), PlayerNameRules.uniqueKey("Jose"))
        // The review of 2026-12-06: the look-alikes the accent fold cannot reach,
        // and what the fold does to й and ї, pinned.
        XCTAssertEqual(PlayerNameRules.uniqueKey("Вовĸ"), key)
        XCTAssertEqual(PlayerNameRules.uniqueKey("В0вк"), key)
        XCTAssertEqual(PlayerNameRules.uniqueKey("Łukasz"), PlayerNameRules.uniqueKey("Lukasz"))
        XCTAssertEqual(PlayerNameRules.uniqueKey("Søren"), PlayerNameRules.uniqueKey("Soren"))
        XCTAssertEqual(PlayerNameRules.uniqueKey("Йосип"), PlayerNameRules.uniqueKey("Иосип"))
        XCTAssertNotEqual(PlayerNameRules.uniqueKey("Lia"), PlayerNameRules.uniqueKey("Ila"), "l is not read as і")
    }

    /// The review of 2026-12-06: an end emoji is one well-formed picture — an
    /// ASCII character with the selector, a squared letter, ℹ or ™ is not one,
    /// and no joined or mark-stacked grapheme carries a name past its length.
    func testAnEmojiIsBoundedAndWellFormed() {
        for text in ["8\u{FE0F} Вовк", "Вовк 8\u{FE0F}", "#\u{FE0F} Вовк", "*\u{FE0F} Вовк", "1🏽 Вовк",
                     "🆎 Вовк", "🆗 Вовк", "🈁 Вовк", "ℹ\u{FE0F} Вовк", "™\u{FE0F} Вовк",
                     "🐺" + String(repeating: "\u{200D}🐺", count: 10) + " Вовк",
                     "🐺" + String(repeating: "\u{0301}", count: 50) + " Вовк",
                     "🐺\u{E0041}\u{E0042} Вовк"] {
            XCTAssertNotNil(check(text), text.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " "))
        }
        for text in ["👨\u{200D}👩\u{200D}👧\u{200D}👦 Родина", "👍🏿 Вовк", "©\u{FE0F} Вовк",
                     "🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F} Вовк"] {
            XCTAssertNil(check(text), text)
        }
        XCTAssertEqual(check("🐺🔥🐻"), .invalidCharacters, "an emoji inside is a character, not a length")
    }

    /// An apostrophe is one character of the length, whichever form was typed.
    func testAnApostropheCountsAsOneCharacter() {
        let twenty = "Мар\u{2019}" + String(repeating: "я", count: 16)
        XCTAssertEqual(twenty.count, 20)
        XCTAssertNil(check(twenty, PlayerNameRules.nicknameLength))
        XCTAssertEqual(check(twenty + "я", PlayerNameRules.nicknameLength), .tooLong)
        XCTAssertNil(check("Б'я", PlayerNameRules.nicknameLength))
    }

    /// The column's first fill (`AddNicknameKey`): the oldest holder of a key
    /// keeps it, a younger one reading the same gets none, every other name its
    /// own key — so the UNIQUE index can be built over any table.
    func testKeyHoldersKeepTheOldest() {
        let rows: [(id: Int, nickname: String)] = [
            (1, "Вовк"), (2, "Лис"), (3, "вовк 🐺"), (4, "Bовк"), (5, "Ведмідь"), (6, "лис")
        ]
        let held = PlayerNameRules.keyHolders(rows)
        XCTAssertEqual(held[1], PlayerNameRules.uniqueKey("Вовк"))
        XCTAssertEqual(held[2], PlayerNameRules.uniqueKey("Лис"))
        XCTAssertEqual(held[5], PlayerNameRules.uniqueKey("Ведмідь"))
        XCTAssertNil(held[3], "a younger «вовк 🐺» reads as the oldest «Вовк»")
        XCTAssertNil(held[4], "a Latin B reads as В")
        XCTAssertNil(held[6])
        XCTAssertEqual(held.count, 3)
        XCTAssertEqual(Set(held.values).count, held.count, "no key twice — the index must stand")
        XCTAssertNil(PlayerNameRules.storedKey(nil))
        XCTAssertNil(PlayerNameRules.storedKey("🐺"), "an empty key is stored as none")
    }

    /// The registration's lengths, as the refusal copy quotes them («мінімум 2
    /// символи», «максимум 20 / 30 символів»).
    func testTheRegistrationLengths() {
        XCTAssertEqual(PlayerNameRules.nicknameLength, 2...20)
        XCTAssertEqual(PlayerNameRules.estateNameLength, 2...30)
    }
}
