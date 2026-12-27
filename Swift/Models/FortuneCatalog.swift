//
//  FortuneCatalog.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.05.2026.
//
//  Façade over `content/data/fortune.json` (Phase 3C — was a Swift array).
//  The 22 Major Arcana the Ворожка draws from. Each card carries:
//    • `id` — file-system-safe key matching `Assets/capital/fortune/<id>.jpg`
//      and the locale-key suffix (`fortune.card.<id>.name` / `.meaning`).
//    • `nameKey` / `meaningKey` — Lingo lookups. What the card DOES has no
//      key: `FortuneDisplay` prints it from `effect` (the hand-typed
//      `.buff_desc` went on 2026-10-04).
//    • `effect: FortuneEffect` — what actually happens when drawn. Every
//      duration effect lasts `buffDurationSeconds` (6 h in `fortune.json`).
//
//  `FortuneEffect` is a single struct with optional fields so a card sets
//  only what it cares about. The same struct serves stat bonuses,
//  multipliers, one-shot silver/HP/vigor/XP gifts, and random "wheel"
//  one-shots. Stat-bonus / multiplier fields are consulted lazily by
//  `User.activeFortuneEffect` (which returns nil once expired); one-shot
//  fields are applied at draw time by `FortuneService.draw`.
//

import Foundation

/// What a single tarot card does. All multiplier fields default to 1.0
/// (no-op); all bonus/one-shot fields default to 0 (no-op). Cards set
/// only the slice that matches their archetype.
public struct FortuneEffect: Sendable {
    // Stat additive bonuses (active for the card's window). Negative values
    // are debuffs.
    public let attackBonus: Int
    public let defenseBonus: Int
    public let critBonus: Int
    public let dodgeBonus: Int
    public let accuracyBonus: Int

    // Multipliers (active for the card's window). 1.0 = no-op.
    public let xpMultiplier: Double          // applied in User.grantXP
    public let lootChanceMultiplier: Double  // applied in ExplorationService.rollStep
    public let vigorDrainMultiplier: Double  // the average of a chance (`VigorMath`), rolled in VigorService.drain

    // One-shot effects applied immediately on draw. Don't depend on the
    // card's window — silver lands, HP restores, etc.
    public let oneShotSilver: Int              // positive = gift, negative = loss
    public let oneShotXpGain: Int
    public let oneShotHpRestore: Bool        // true = fully restore HP
    public let oneShotVigorRestore: Bool     // true = fully restore vigor

    // Wheel-style random one-shot: 50/50 between `randomSilverPositive`
    // (gift) and `randomSilverNegative` (loss). It rolls when EITHER is
    // non-zero (`FortuneService.draw`, `FortuneDisplay.wheelLine`); the
    // validator warns on a half wheel (`fortune.half_wheel`).
    public let randomSilverPositive: Int
    public let randomSilverNegative: Int

    public init(
        attackBonus: Int = 0,
        defenseBonus: Int = 0,
        critBonus: Int = 0,
        dodgeBonus: Int = 0,
        accuracyBonus: Int = 0,
        xpMultiplier: Double = 1.0,
        lootChanceMultiplier: Double = 1.0,
        vigorDrainMultiplier: Double = 1.0,
        oneShotSilver: Int = 0,
        oneShotXpGain: Int = 0,
        oneShotHpRestore: Bool = false,
        oneShotVigorRestore: Bool = false,
        randomSilverPositive: Int = 0,
        randomSilverNegative: Int = 0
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

    /// True if this effect carries ANY duration-based component (consulted
    /// at stat-computation time). Used by the UI to decide whether to
    /// render a countdown after the card is drawn — pure one-shots skip
    /// the countdown line.
    public var hasDurationEffect: Bool {
        return attackBonus != 0 || defenseBonus != 0 || critBonus != 0
            || dodgeBonus != 0 || accuracyBonus != 0
            || xpMultiplier != 1.0 || lootChanceMultiplier != 1.0
            || vigorDrainMultiplier != 1.0
    }
}

public struct FortuneCard: Sendable, FortuneOdds {
    public let id: String
    public let nameKey: String
    public let meaningKey: String
    public let effect: FortuneEffect
    /// The first player level that can draw it, and how it grows rare with the
    /// level (2026-12-27) — read through `FortuneCatalog.draw(atLevel:)`.
    public let minLevel: Int
    public let fade: FortuneFadeDTO?

    public init(id: String, effect: FortuneEffect, minLevel: Int = 1, fade: FortuneFadeDTO? = nil) {
        self.id = id
        self.nameKey     = "fortune.card.\(id).name"
        self.meaningKey  = "fortune.card.\(id).meaning"
        self.effect = effect
        self.minLevel = minLevel
        self.fade = fade
    }
}

public enum FortuneCatalog {
    /// Draw price in silvers. 10s matches the v2 economy's "small wager"
    /// scale (10/25/50 in tavern gambling).
    public static var drawPrice: Int { Catalogs.current.fortuneDrawPrice }

    /// «🕯 Відчарувати» — ends the free card's running effect early
    /// (2026-10-10). Only the free card, only a duration one: `FortuneStage`.
    public static var dispelPrice: Int { Catalogs.current.fortuneDispelPrice }

    /// The one second card a dispel opens, until the next free card. It is
    /// final — it cannot be dispelled.
    public static var secondDrawPrice: Int { Catalogs.current.fortuneSecondDrawPrice }

    /// Buff/debuff effect window — 6 hours in `fortune.json`. The fortune
    /// teller's price line prints it; the intro's hand-typed «шість годин»
    /// went on 2026-10-04. It is also the shortest wait for the next card —
    /// see `User.fortuneAvailableAt`, which replaced a flat 24 h cooldown on
    /// 2026-10-09.
    public static var buffDurationSeconds: TimeInterval { Catalogs.current.fortuneBuffDurationSeconds }

    /// What she buys from the player and what she pays for a unit, in her list's
    /// order (2026-12-23, `spec-teller-buys.md`). Read through `TownBuyer`.
    public static var buys: [FortuneBuyDTO] { Catalogs.current.fortuneBuys }

    /// All 22 Major Arcana, in traditional numbering (Fool = 0 through
    /// World = 21). The draw walks it in this order (`FortuneDeck.index`), so
    /// the ORDER decides which card a given roll returns — the loader never
    /// sorts it.
    ///
    /// Computed, never a `static let`. The old `lookup` here WAS a
    /// `private static let` reading `all`; once `all` reads the snapshot that
    /// would have run at type-init and trapped before `ContentBootstrap.load`.
    /// The dictionary lives in `DomainContent` now.
    public static var all: [FortuneCard] { Catalogs.current.fortuneCards }

    /// One card for a player of `level`, by the cards' weights at that level
    /// (`FortuneDeck`): no Devil or Death below their `minLevel`, the Vigor savers rare
    /// high up, the rest alike. Nil only for a deck with nothing to draw,
    /// which the validator refuses.
    public static func draw(atLevel level: Int) -> FortuneCard? {
        let cards = all
        let weights = FortuneDeck.weights(of: cards, atLevel: level)
        return FortuneDeck.index(weights: weights, roll: .random(in: 0..<1)).map { cards[$0] }
    }

    public static func find(_ cardId: String) -> FortuneCard? {
        return Catalogs.current.fortuneCardsById[cardId]
    }

    /// Asset path for a card's portrait. Caller passes the result to
    /// `sendCachedPhoto`. JPEG at 1280 on the long side, Telegram's own largest
    /// size, since 2026-12-05 (the owner's pick): the 3 MB PNGs were uploaded
    /// again on each card's first draw after every restart — the "slow card" —
    /// and were the art Telegram refused on 11-22.
    public static func assetPath(for cardId: String) -> String {
        return "\(projectPath)/Assets/capital/fortune/\(cardId).jpg"
    }
}
