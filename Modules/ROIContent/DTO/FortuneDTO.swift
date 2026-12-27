//
//  FortuneDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Wire format for `content/data/fortune.json` — the 22 Major Arcana the
//  Ворожка draws from.
//
//  `FortuneEffectDTO` follows the `GearStatsDTO` pattern: every field carries a
//  no-op default and only the non-default ones are written. That is what keeps
//  22 cards × 14 fields from becoming 308 lines of zeros, and it is the RECORD
//  rule, not the scalar rule — a card that sets nothing is a legitimate card,
//  whereas a missing tuning scalar is a corrupt file.
//
//  The no-op value differs per field and that matters: additive bonuses default
//  to 0, multipliers to 1.0, flags to false. Encoding a multiplier only when it
//  differs from 1.0 (not from 0) is the whole reason this cannot be a single
//  generic "skip falsy" rule.
//
//  Card ORDER is preserved: `FortuneService.draw` picks with `randomElement()`,
//  so the array's order decides which card a given roll returns.
//
//  Locale keys (`fortune.card.<id>.name` / `.meaning`) and the
//  asset path (`Assets/capital/fortune/<id>.jpg`) both derive from `id`, so
//  neither is written into the file. The validator derives and checks the keys.
//

import Foundation

/// What one card does. Stat bonuses and multipliers run for the buff window;
/// one-shots land immediately at draw time.
public struct FortuneEffectDTO: Codable, Sendable, Equatable {
    public let attackBonus: Int
    public let defenseBonus: Int
    public let critBonus: Int
    public let dodgeBonus: Int
    public let accuracyBonus: Int

    public let xpMultiplier: Double
    public let lootChanceMultiplier: Double
    /// What a Vigor spend costs ON AVERAGE, played as a chance since 2026-12-22:
    /// 0.5 is 50% to spend nothing, 1.5 is 50% to spend twice (`VigorMath`).
    public let vigorDrainMultiplier: Double

    public let oneShotSilver: Int
    public let oneShotXpGain: Int
    public let oneShotHpRestore: Bool
    public let oneShotVigorRestore: Bool

    /// Wheel-style 50/50 swing. Both must be non-zero to activate.
    public let randomSilverPositive: Int
    public let randomSilverNegative: Int

    public init(
        attackBonus: Int = 0, defenseBonus: Int = 0, critBonus: Int = 0,
        dodgeBonus: Int = 0, accuracyBonus: Int = 0,
        xpMultiplier: Double = 1.0, lootChanceMultiplier: Double = 1.0,
        vigorDrainMultiplier: Double = 1.0,
        oneShotSilver: Int = 0, oneShotXpGain: Int = 0,
        oneShotHpRestore: Bool = false, oneShotVigorRestore: Bool = false,
        randomSilverPositive: Int = 0, randomSilverNegative: Int = 0
    ) {
        self.attackBonus = attackBonus
        self.defenseBonus = defenseBonus
        self.critBonus = critBonus
        self.dodgeBonus = dodgeBonus
        self.accuracyBonus = accuracyBonus
        self.xpMultiplier = xpMultiplier
        self.lootChanceMultiplier = lootChanceMultiplier
        self.vigorDrainMultiplier = vigorDrainMultiplier
        self.oneShotSilver = oneShotSilver
        self.oneShotXpGain = oneShotXpGain
        self.oneShotHpRestore = oneShotHpRestore
        self.oneShotVigorRestore = oneShotVigorRestore
        self.randomSilverPositive = randomSilverPositive
        self.randomSilverNegative = randomSilverNegative
    }

    private enum CodingKeys: String, CodingKey {
        case attackBonus, defenseBonus, critBonus, dodgeBonus, accuracyBonus
        case xpMultiplier, lootChanceMultiplier, vigorDrainMultiplier
        case oneShotSilver, oneShotXpGain, oneShotHpRestore, oneShotVigorRestore
        case randomSilverPositive, randomSilverNegative
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        attackBonus          = try c.decodeIfPresent(Int.self, forKey: .attackBonus)   ?? 0
        defenseBonus         = try c.decodeIfPresent(Int.self, forKey: .defenseBonus)  ?? 0
        critBonus            = try c.decodeIfPresent(Int.self, forKey: .critBonus)     ?? 0
        dodgeBonus           = try c.decodeIfPresent(Int.self, forKey: .dodgeBonus)    ?? 0
        accuracyBonus        = try c.decodeIfPresent(Int.self, forKey: .accuracyBonus) ?? 0
        xpMultiplier         = try c.decodeIfPresent(Double.self, forKey: .xpMultiplier)         ?? 1.0
        lootChanceMultiplier = try c.decodeIfPresent(Double.self, forKey: .lootChanceMultiplier) ?? 1.0
        vigorDrainMultiplier = try c.decodeIfPresent(Double.self, forKey: .vigorDrainMultiplier) ?? 1.0
        oneShotSilver        = try c.decodeIfPresent(Int.self, forKey: .oneShotSilver)  ?? 0
        oneShotXpGain        = try c.decodeIfPresent(Int.self, forKey: .oneShotXpGain)  ?? 0
        oneShotHpRestore     = try c.decodeIfPresent(Bool.self, forKey: .oneShotHpRestore)    ?? false
        oneShotVigorRestore  = try c.decodeIfPresent(Bool.self, forKey: .oneShotVigorRestore) ?? false
        randomSilverPositive = try c.decodeIfPresent(Int.self, forKey: .randomSilverPositive) ?? 0
        randomSilverNegative = try c.decodeIfPresent(Int.self, forKey: .randomSilverNegative) ?? 0
    }

    /// Only fields that differ from their no-op value are written. Note each
    /// group's no-op is different — 0 for bonuses, 1.0 for multipliers, false
    /// for flags — so this cannot collapse into one condition.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if attackBonus   != 0 { try c.encode(attackBonus,   forKey: .attackBonus) }
        if defenseBonus  != 0 { try c.encode(defenseBonus,  forKey: .defenseBonus) }
        if critBonus     != 0 { try c.encode(critBonus,     forKey: .critBonus) }
        if dodgeBonus    != 0 { try c.encode(dodgeBonus,    forKey: .dodgeBonus) }
        if accuracyBonus != 0 { try c.encode(accuracyBonus, forKey: .accuracyBonus) }
        if xpMultiplier         != 1.0 { try c.encode(xpMultiplier,         forKey: .xpMultiplier) }
        if lootChanceMultiplier != 1.0 { try c.encode(lootChanceMultiplier, forKey: .lootChanceMultiplier) }
        if vigorDrainMultiplier != 1.0 { try c.encode(vigorDrainMultiplier, forKey: .vigorDrainMultiplier) }
        if oneShotSilver != 0 { try c.encode(oneShotSilver, forKey: .oneShotSilver) }
        if oneShotXpGain != 0 { try c.encode(oneShotXpGain, forKey: .oneShotXpGain) }
        if oneShotHpRestore    { try c.encode(oneShotHpRestore,    forKey: .oneShotHpRestore) }
        if oneShotVigorRestore { try c.encode(oneShotVigorRestore, forKey: .oneShotVigorRestore) }
        if randomSilverPositive != 0 { try c.encode(randomSilverPositive, forKey: .randomSilverPositive) }
        if randomSilverNegative != 0 { try c.encode(randomSilverNegative, forKey: .randomSilverNegative) }
    }
}

/// A card that grows rare with the player's level (2026-12-27): it weighs 1 up
/// to `fromLevel`, then less with every level in a straight line, and `weight`
/// from `toLevel` on. Read by `FortuneDeck.weight`.
public struct FortuneFadeDTO: Codable, Sendable, Equatable {
    public let fromLevel: Int
    public let toLevel: Int
    public let weight: Double

    public init(fromLevel: Int, toLevel: Int, weight: Double) {
        self.fromLevel = fromLevel
        self.toLevel = toLevel
        self.weight = weight
    }
}

public struct FortuneCardDTO: Codable, Sendable, Equatable {
    /// Doubles as the locale-key suffix and the PNG filename, so it has to stay
    /// filesystem-safe.
    public let id: String
    public let effect: FortuneEffectDTO
    /// The first player level that can draw it; absent, 1 — everybody.
    public let minLevel: Int
    /// Absent, the card is as likely at level 40 as at `minLevel`.
    public let fade: FortuneFadeDTO?

    public init(id: String, effect: FortuneEffectDTO = FortuneEffectDTO(), minLevel: Int = 1, fade: FortuneFadeDTO? = nil) {
        self.id = id
        self.effect = effect
        self.minLevel = minLevel
        self.fade = fade
    }

    private enum CodingKeys: String, CodingKey { case id, effect, minLevel, fade }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id     = try c.decode(String.self, forKey: .id)
        // A card with no effect at all is legal data, not a corrupt row.
        effect = try c.decodeIfPresent(FortuneEffectDTO.self, forKey: .effect) ?? FortuneEffectDTO()
        minLevel = try c.decodeIfPresent(Int.self, forKey: .minLevel) ?? 1
        fade     = try c.decodeIfPresent(FortuneFadeDTO.self, forKey: .fade)
    }

    /// `minLevel` is written only when it says something, like the effect's fields.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(effect, forKey: .effect)
        if minLevel != 1 { try c.encode(minLevel, forKey: .minLevel) }
        try c.encodeIfPresent(fade, forKey: .fade)
    }
}

/// One thing the fortune teller buys from the player, and the silver she pays
/// for a unit (2026-12-23, `content/spec/spec-teller-buys.md`).
public struct FortuneBuyDTO: Codable, Sendable, Equatable {
    public let itemId: String
    public let silver: Int

    public init(itemId: String, silver: Int) {
        self.itemId = itemId
        self.silver = silver
    }
}

/// Top-level shape of `fortune.json`.
public struct FortuneFileDTO: Codable, Sendable {
    /// Draw price in silvers.
    public let drawPrice: Int
    /// What «🕯 Відчарувати» costs (2026-10-10): it ends the FREE card's running
    /// effect early, and only that card — a one-shot has already landed and the
    /// second card is final (`FortuneStage`).
    public let dispelPrice: Int
    /// The one second card a dispel opens, until the next free card. Dearer
    /// than the draw on the owner's word: it replaces a card, it is not a
    /// second daily buff.
    public let secondDrawPrice: Int
    /// Buff/debuff window. Matches the Ворожка's lore line. Also the shortest
    /// wait for the next card: one is drawn again at the later of this window's
    /// end and the next 12:00 rollover (2026-10-09), so the 24 h
    /// `cooldownSeconds` that sat here is gone.
    public let buffDurationSeconds: Double
    /// Traditional numbering, Fool (0) through World (21). Order is preserved
    /// because the draw indexes into this array (`FortuneDeck.index`).
    public let cards: [FortuneCardDTO]
    /// What she buys, in the order her list shows it: the herbs and the trophies
    /// of her tinctures, and the claw.
    public let buys: [FortuneBuyDTO]

    public init(drawPrice: Int, dispelPrice: Int, secondDrawPrice: Int,
                buffDurationSeconds: Double, cards: [FortuneCardDTO], buys: [FortuneBuyDTO] = []) {
        self.drawPrice = drawPrice
        self.dispelPrice = dispelPrice
        self.secondDrawPrice = secondDrawPrice
        self.buffDurationSeconds = buffDurationSeconds
        self.cards = cards
        self.buys = buys
    }

    private enum CodingKeys: String, CodingKey {
        case drawPrice, dispelPrice, secondDrawPrice, buffDurationSeconds, cards, buys
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        drawPrice           = try c.decode(Int.self, forKey: .drawPrice)
        // Required, like the draw price: a missing price is a corrupt file, and
        // defaulting it would sell the dispel at whatever the default said.
        dispelPrice         = try c.decode(Int.self, forKey: .dispelPrice)
        secondDrawPrice     = try c.decode(Int.self, forKey: .secondDrawPrice)
        buffDurationSeconds = try c.decode(Double.self, forKey: .buffDurationSeconds)
        cards               = try c.decode([FortuneCardDTO].self, forKey: .cards)
        // Required: a file without it would quietly close her purse.
        buys                = try c.decode([FortuneBuyDTO].self, forKey: .buys)
    }
}
