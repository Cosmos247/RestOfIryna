//
//  TreasuryDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.10.2026.
//
//  `treasury.json` — what the palace's Treasury sells for zlatnyks
//  (2026-10-11). An entry is a `kind` the binary knows how to carry out and a
//  price: the list and the prices are data, the kinds are code. The first
//  version sells one thing, the class change, on the owner's pick.
//

import Foundation

public struct TreasuryFileDTO: Codable, Sendable, Equatable {
    /// In the order the Treasury lists them.
    public let items: [TreasuryItemDTO]
    /// What zlatnyks cost in Telegram Stars (2026-12-04, `spec-stars.md`).
    /// Absent: the bot sells none, and «💛 Донат» keeps only its
    /// contact. Optional so the hand-built fixtures need not carry one.
    public let stars: StarShopDTO?

    public init(items: [TreasuryItemDTO], stars: StarShopDTO? = nil) {
        self.items = items
        self.stars = stars
    }
}

/// The zlatnyks «💛 Донат» sells for Telegram Stars (`spec-stars.md`
/// §2, the owner's quizzes of 2026-12-04).
///
/// A pack is a count of zlatnyks and its price is that count times ONE rate,
/// so a pack can never be cheaper per zlatnyk than another — «без знижки» is
/// the arithmetic, not a rule someone has to keep.
public struct StarShopDTO: Codable, Sendable, Equatable {
    /// The zlatnyks each pack gives, in the order the screen lists them.
    public let packs: [Int]
    /// The price of one zlatnyk in stars.
    public let starsPerZlatnyk: Int
    /// The version of the purchase terms. Raised, it asks every player to
    /// accept them again before the next purchase.
    public let termsVersion: Int

    public init(packs: [Int], starsPerZlatnyk: Int, termsVersion: Int) {
        self.packs = packs
        self.starsPerZlatnyk = starsPerZlatnyk
        self.termsVersion = termsVersion
    }

    /// What `zlatnyks` cost in stars.
    public func stars(for zlatnyks: Int) -> Int { zlatnyks * starsPerZlatnyk }

    /// Whether the pack a button or an invoice names is on sale NOW at the
    /// price it names — a `/reload` may have moved either since it was drawn.
    public func sells(zlatnyks: Int, forStars stars: Int) -> Bool {
        packs.contains(zlatnyks) && self.stars(for: zlatnyks) == stars
    }
}

/// What an invoice and the buttons before it carry: the pack and the price the
/// player was shown, `zl:<zlatnyks>:<stars>` — so the pre-checkout answer and
/// the payment act on what the screen showed, never on "the current pack".
public struct StarPackOffer: Sendable, Equatable {
    public let zlatnyks: Int
    public let stars: Int

    public init(zlatnyks: Int, stars: Int) {
        self.zlatnyks = zlatnyks
        self.stars = stars
    }

    /// The invoice payload (1–128 bytes for Telegram).
    public var payload: String { "zl:\(zlatnyks):\(stars)" }

    /// `zl:<zlatnyks>:<stars>` with both numbers positive, or nil.
    public init?(payload: String) {
        let parts = payload.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "zl" else { return nil }
        self.init(numbers: parts[1], parts[2])
    }

    /// `<zlatnyks>:<stars>` — the tail of a `stars:` button's callback.
    public init?(callbackTail tail: Substring) {
        let parts = tail.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        self.init(numbers: parts[0], parts[1])
    }

    public var callbackTail: String { "\(zlatnyks):\(stars)" }

    private init?(numbers zlatnyks: Substring, _ stars: Substring) {
        // Digits only: `Int("+5")` parses, and a payload is not a place for signs.
        guard zlatnyks.allSatisfy(\.isASCII), stars.allSatisfy(\.isASCII),
              zlatnyks.allSatisfy(\.isNumber), stars.allSatisfy(\.isNumber),
              let z = Int(zlatnyks), let s = Int(stars), z > 0, s > 0 else { return nil }
        self.zlatnyks = z
        self.stars = s
    }
}

public struct TreasuryItemDTO: Codable, Sendable, Equatable {
    /// Stable: the purchase log stores it, a button carries it
    /// (`treasury:item:<id>`), and `treasury.item.<id>` names it.
    public let id: String
    /// A `TreasuryKind` raw value — what buying it does.
    public let kind: String
    /// In zlatnyks. A hire (`TreasuryKind.isHire`: the Brychka, the Skakun) carries none
    /// in the file — its lengths do (`stable.json`), so the list and the card
    /// cannot disagree — and reads 0 here; the validator holds both sides.
    public let price: Int

    public init(id: String, kind: String, price: Int) {
        self.id = id
        self.kind = kind
        self.price = price
    }

    private enum CodingKeys: String, CodingKey { case id, kind, price }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(String.self, forKey: .kind)
        price = try c.decodeIfPresent(Int.self, forKey: .price) ?? 0
    }
}

/// What a Treasury entry can do. A kind is code: a new one needs its handler
/// before the validator lets a file name it.
public enum TreasuryKind: String, CaseIterable, Sendable {
    /// Rewrites the player's class: the class weapon is reforged at its tier
    /// and wear, and the stat line is recomputed (`ClassChangeService`).
    case classChange = "class_change"
    /// Rewrites the player's nickname (2026-12-16, `spec-chancellery.md`): the
    /// name typed, read by `CharterRename`, unique by `PlayerNameRules`'s key
    /// (`RenameService`).
    case nameChange = "name_change"
    /// Rewrites the estate's name (2026-12-16, `spec-chancellery.md`); estate
    /// names may repeat.
    case estateNameChange = "estate_name_change"
    /// Hires the Brychka (2026-12-17, `spec-brychka.md`): the wagon, faster,
    /// for a length bought in zlatnyks. Its prices are its lengths'.
    case brychka = "brychka"
    /// Hires the Skakun (2026-12-17, `spec-skakun.md`): the Rysak's row, as
    /// fast as the Brychka and carrying nothing. Its prices are its lengths'.
    case skakun = "skakun"
    /// Sells one Compass (2026-12-17, `spec-compass.md`): on a walk it finds the
    /// last death's bag on the km where the player fell. Priced by the entry.
    case compass = "compass"

    /// A hire is priced by its lengths, not by the entry.
    public var isHire: Bool { self == .brychka || self == .skakun }

    /// The name a rename charter rewrites; nil for any other kind.
    public var renames: CharterRename.Target? {
        switch self {
        case .classChange, .brychka, .skakun, .compass: return nil
        case .nameChange:            return .nickname
        case .estateNameChange:      return .estateName
        }
    }
}
