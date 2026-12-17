//
//  CharterRename.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The Chancellery's two rename charters (2026-12-16, the owner's quizzes,
//  `content/spec/spec-chancellery.md`): «📜 Грамота про зміну імені» and
//  «📜 Грамота про зміну назви маєтку». What the player typed is read here —
//  the name rule, the current name, a reply-keyboard label — and the stamp
//  the seal's button carries is made here, in pure Foundation, so the tests
//  reach both. Whether another player holds a nickname is the database's
//  question (`NameService`, the UNIQUE index), asked by `RenameService`.
//

import Foundation

public enum CharterRename {

    /// Which name a charter rewrites.
    public enum Target: String, Sendable, CaseIterable {
        case nickname
        case estateName

        /// The same lengths registration asks (`PlayerNameRules`).
        public var length: ClosedRange<Int> {
            switch self {
            case .nickname:   return PlayerNameRules.nicknameLength
            case .estateName: return PlayerNameRules.estateNameLength
            }
        }
    }

    /// What a typed answer is.
    public enum Verdict: Sendable, Equatable {
        /// A name the charter may write, normalized as it will be stored.
        case accepted(String)
        /// Refused by the name rule — answered with registration's own line.
        case violation(PlayerNameRules.Violation)
        /// Exactly the name held now: nothing to buy. The same unique key
        /// spelled otherwise («вовк» → «🐺 Вовк») is a rename and is accepted.
        case unchanged
        /// The label of a reply-keyboard button, which the name rule would
        /// pass («🏰 Маєток»): a tap, not an answer. The caller lets it fall
        /// through to the screen's usual handling, and the question stays open
        /// — the 12-15 estate step took a fight button as a name.
        case buttonLabel
    }

    /// Reads `typed` as the answer to a charter's question. `buttonLabels` are
    /// the reply-keyboard labels of every locale, compared as sent.
    public static func read(_ typed: String, current: String?, target: Target,
                            buttonLabels: Set<String>) -> Verdict {
        let raw = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if buttonLabels.contains(raw) || buttonLabels.contains(typed) { return .buttonLabel }
        let name = PlayerNameRules.normalized(typed)
        if let violation = PlayerNameRules.violation(of: name, length: target.length) {
            return .violation(violation)
        }
        if name == current { return .unchanged }
        return .accepted(name)
    }

    /// Eight hex digits naming a name exactly (FNV-1a over its UTF-8), for the
    /// seal's callback: the name itself — twenty letters and two emoji — does
    /// not fit Telegram's 64 bytes. A stamp only has to tell the name the
    /// preview showed from another one, never to be read back.
    public static func stamp(_ name: String?) -> String {
        var hash: UInt32 = 0x811C_9DC5
        for byte in (name ?? "").utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x0100_0193
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: 8 - hex.count) + hex
    }

    /// The seal's callback: `treasury:rename_ok:<item>:<old>:<new>:<price>` —
    /// the entry, the name the preview started from, the name it showed and
    /// the price it quoted. At most 60 bytes with the longest id the shelf has
    /// (`estate_name_change`) and a four-digit price.
    public static func sealData(itemId: String, old: String?, new: String, price: Int) -> String {
        "treasury:rename_ok:\(itemId):\(stamp(old)):\(stamp(new)):\(price)"
    }

    /// The seal's callback read back; nil for any other shape.
    public static func parseSeal(_ data: String) -> (itemId: String, old: String, new: String, price: Int)? {
        let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 6, parts[0] == "treasury", parts[1] == "rename_ok", let price = Int(parts[5]) else { return nil }
        return (parts[2], parts[3], parts[4], price)
    }
}
