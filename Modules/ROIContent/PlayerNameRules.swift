//
//  PlayerNameRules.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.10.2026.
//
//  What a player may call themselves (registration step 2) and their estate
//  (step 6): Latin or Ukrainian letters, digits, single spaces — and, since
//  2026-10-11 (the owner's call), an apostrophe INSIDE a word. Ukrainian spells
//  with it, so «Дар'я» and «Солов'їний гай» were refused as "symbols" until
//  then, under a message that told the player to use letters only.
//
//  An apostrophe stands between two letters, never at an edge, beside a space
//  or a digit, or twice in a row. Keyboards send three different characters
//  for it — ' (U+0027), ʼ (U+02BC, the orthographic one) and ’ (U+2019, iOS
//  smart punctuation) — so all three are accepted and every name is STORED
//  with U+0027, the form the game's own Ukrainian copy uses. The guild
//  invite's lookup compares strings, so it normalizes what the player typed
//  the same way: «Дар’я» typed finds «Дар'я» stored.
//
//  Every allowed character is plain text inside Telegram's HTML parse mode
//  (only `<`, `>` and `&` need escaping there), so a name is still safe in an
//  `.html` message unescaped.
//
//  2026-12-06 (the owner, `content/spec/spec-names.md`): Latin letters with
//  diacritics; a hyphen and an underscore between two letters (the underscore
//  between digits too) and a dot after a letter, each as an apostrophe is;
//  one emoji before the name and one after it, outside its length; nicknames
//  unique by `uniqueKey`; the guild's name under the same rule. No word filter
//  — the owner declined it for a rule that deletes the account.
//
//  The rule lives here, in pure Foundation, so registration and the guild
//  lookup ask one function each and the tests can reach it — the reason
//  `FortuneStage` lives in this module too.
//

import Foundation

public enum PlayerNameRules {
    /// Why a name was refused. The checks run in this order, so a name with
    /// two faults is refused for the first.
    public enum Violation: Sendable, Equatable {
        case edgeSpace
        case consecutiveSpaces
        case tooShort
        case tooLong
        case invalidCharacters
    }

    /// Registration step 2.
    public static let nicknameLength = 2...20
    /// Registration step 6.
    public static let estateNameLength = 2...30

    /// The joiners besides the apostrophe (2026-12-06): each stands between
    /// two letters — the underscore between letters or digits — and the dot
    /// after a letter, before a letter or a space.
    static let hyphen: Character = "-"
    static let underscore: Character = "_"
    static let dot: Character = "."

    /// The one apostrophe a stored name carries.
    public static let storedApostrophe: Character = "'"
    /// Every apostrophe a keyboard sends for it.
    public static let apostrophes: Set<Character> = ["'", "\u{02BC}", "\u{2019}"]

    private static let digits: Set<Character> = Set("0123456789")
    private static let latin: Set<Character> = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let ukrainian: Set<Character> = Set("АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвгґдеєжзиіїйклмнопрстуфхцчшщьюя")

    /// The name as it is stored and as it is looked up: composed (a letter and
    /// its accent typed apart become one character), and every apostrophe form
    /// U+0027. Nothing else changes.
    public static func normalized(_ text: String) -> String {
        String(text.precomposedStringWithCanonicalMapping.map { apostrophes.contains($0) ? storedApostrophe : $0 })
    }

    /// Nil when `text` is a valid name whose core — the name without the emoji
    /// at its ends — has a length in `length`. `emoji: false` allows none at all: a
    /// guild's emoji is its emblem (the owner, 2026-12-29).
    public static func violation(of text: String, length: ClosedRange<Int>, emoji: Bool = true) -> Violation? {
        if text.first?.isWhitespace == true || text.last?.isWhitespace == true { return .edgeSpace }
        if text.contains("  ") { return .consecutiveSpaces }
        let characters = emoji ? core(of: text) : Array(text)
        // The characters first (the review of 2026-12-06): «🐺🔥🐻» is refused for
        // what it holds, not as too short.
        for (index, character) in characters.enumerated() {
            if character == " " || digits.contains(character) || isLetter(character) { continue }
            let before = index > 0 ? characters[index - 1] : nil
            let after = index < characters.count - 1 ? characters[index + 1] : nil
            func letter(_ c: Character?) -> Bool { c.map(isLetter) ?? false }
            func letterOrDigit(_ c: Character?) -> Bool { c.map { isLetter($0) || digits.contains($0) } ?? false }
            if apostrophes.contains(character) || character == hyphen, letter(before), letter(after) { continue }
            if character == underscore, letterOrDigit(before), letterOrDigit(after) { continue }
            if character == dot, letter(before), letter(after) || after == " " { continue }
            return .invalidCharacters
        }
        if characters.count < length.lowerBound { return .tooShort }
        if characters.count > length.upperBound { return .tooLong }
        return nil
    }

    /// The core as a string — the name a hint builds on: «Вовк 7» from
    /// «🐺 Вовк» (2026-12-16, the registration's «taken» line), never «🐺 Вовк 7»,
    /// which the rule refuses (an emoji stands only at an end).
    public static func coreName(_ text: String) -> String {
        String(core(of: text))
    }

    /// The Telegram profile's first name as registration offers it on a button
    /// (2026-12-16, the owner's pick): trimmed, normalized as it would be
    /// stored, and only if it passes the nickname's rule. Nil otherwise — no
    /// button. Whether another player holds it is the database's question.
    public static func profileOffer(_ firstName: String?) -> String? {
        guard let raw = firstName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let name = normalized(raw)
        return violation(of: name, length: nicknameLength) == nil ? name : nil
    }

    /// The name without one emoji at its start and one at its end, and the one
    /// space that may part each from it.
    static func core(of text: String) -> [Character] {
        var characters = Array(text)
        if let first = characters.first, isEmoji(first) {
            characters.removeFirst()
            if characters.first == " " { characters.removeFirst() }
        }
        if let last = characters.last, isEmoji(last) {
            characters.removeLast()
            if characters.last == " " { characters.removeLast() }
        }
        return characters
    }

    /// An emoji a name may carry at an end: one grapheme drawn as a picture,
    /// and a well-formed one (the review of 2026-12-06):
    /// - not a letter or a digit dressed as one — 🅰 🆎 Ⓐ ℹ ™, a lone 🇦, a
    ///   keycap, an ASCII character with the emoji selector (8️, #️): those spell
    ///   words or pass for part of the name;
    /// - a flag is exactly two regional indicators;
    /// - anything else is a picture followed only by the emoji selector, a skin
    ///   tone, a zero-width joiner and the next picture, or — after 🏴 alone —
    ///   tag characters: at most `maxEmojiScalars`, so no mark-stacked or
    ///   endless joined "emoji" can carry a name past its length.
    static func isEmoji(_ character: Character) -> Bool {
        let scalars = Array(character.unicodeScalars)
        guard let first = scalars.first, scalars.count <= maxEmojiScalars, !first.isASCII else { return false }
        if scalars.contains(where: { letterLike($0) }) { return false }
        let indicators = scalars.filter { (0x1F1E6...0x1F1FF).contains($0.value) }.count
        if indicators > 0 { return indicators == 2 && scalars.count == 2 }
        func picture(_ s: Unicode.Scalar) -> Bool { s.properties.isEmoji && !s.isASCII && !letterLike(s) }
        guard picture(first) else { return false }
        let selector: UInt32 = 0xFE0F, joiner: UInt32 = 0x200D
        var index = 1
        while index < scalars.count {
            let s = scalars[index]
            if s.value == selector || s.properties.isEmojiModifier {
                index += 1
            } else if s.value == joiner, index + 1 < scalars.count, picture(scalars[index + 1]) {
                index += 2
            } else if first.value == 0x1F3F4, (0xE0020...0xE007F).contains(s.value) {
                index += 1
            } else {
                return false
            }
        }
        // A picture drawn as text by default (❤, ©) needs the selector.
        return first.properties.isEmojiPresentation || scalars.count > 1
    }

    /// The longest emoji a name takes: a couple with two skin tones is ten.
    static let maxEmojiScalars = 10

    /// Letters and digits dressed as pictures: the enclosed alphanumerics (🅰
    /// 🆎 🆗 🈁 …), the circled letters (Ⓐ), ℹ, ™ and the keycap's ring.
    private static func letterLike(_ s: Unicode.Scalar) -> Bool {
        let v = s.value
        return (0x1F100...0x1F1E5).contains(v) || (0x1F200...0x1F2FF).contains(v) || (0x2460...0x24FF).contains(v)
            || v == 0x2139 || v == 0x2122 || v == 0x20E3
    }

    /// The key stored beside a nickname (`users.nickname_key`, 2026-12-06), or
    /// nil for no nickname and for one whose key is empty — so the UNIQUE index
    /// never meets two empty keys.
    public static func storedKey(_ nickname: String?) -> String? {
        guard let nickname else { return nil }
        let key = uniqueKey(nickname)
        return key.isEmpty ? nil : key
    }

    /// The keys a table of nicknames gets when the column is first filled
    /// (`AddNicknameKey`, 2026-12-06): each row its `storedKey`, held by the
    /// FIRST row that reads as it — `rows` come oldest first. Two players who
    /// share a key from before nicknames were unique leave the younger without
    /// one, so the UNIQUE index can stand; the younger's name is untouched.
    public static func keyHolders<ID: Hashable>(_ rows: [(id: ID, nickname: String)]) -> [ID: String] {
        var taken = Set<String>()
        var out: [ID: String] = [:]
        for row in rows {
            guard let key = storedKey(row.nickname), taken.insert(key).inserted else { continue }
            out[row.id] = key
        }
        return out
    }

    /// What makes two nicknames one (2026-12-06, the owner: nicknames are
    /// unique): the core without case, accents, spaces or joiners, and a Latin
    /// letter or a digit shaped like a Cyrillic letter read as it — so «Вовк»,
    /// «вовк», «🐺 Вовк», «Во-вк», «Bовк» (a Latin B) and «Вoвк» (a Latin o)
    /// are one name. The accent fold also reads й as и and ї as і («Йосип» =
    /// «Иосип»), pinned by the tests; ł ø đ ı ĸ, which have no accent to fold,
    /// are read as l o d i к.
    public static func uniqueKey(_ text: String) -> String {
        let core = String(core(of: normalized(text)))
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
        let shapes: [Character: Character] = [
            "a": "а", "c": "с", "e": "е", "o": "о", "p": "р", "x": "х", "y": "у",
            "k": "к", "m": "м", "t": "т", "h": "н", "b": "в", "i": "і",
            "ł": "l", "ø": "о", "đ": "d", "ı": "і", "ĸ": "к", "0": "о", "3": "з",
        ]
        let dropped: Set<Character> = [" ", storedApostrophe, hyphen, underscore, dot]
        return String(core.compactMap { dropped.contains($0) ? nil : (shapes[$0] ?? $0) })
    }

    private static func isLetter(_ character: Character) -> Bool {
        latin.contains(character) || ukrainian.contains(character) || isLatinWithDiacritic(character)
    }

    /// A Latin letter with a diacritic (2026-12-06): the Latin-1 Supplement and
    /// Latin Extended-A letters — é ü ñ ø ł ś č ő … — composed into one scalar
    /// by `normalized`; × and ÷ are not letters.
    private static func isLatinWithDiacritic(_ character: Character) -> Bool {
        guard character.unicodeScalars.count == 1, let value = character.unicodeScalars.first?.value else { return false }
        if (0xC0...0xFF).contains(value) { return value != 0xD7 && value != 0xF7 }
        return (0x100...0x17F).contains(value)
    }
}
