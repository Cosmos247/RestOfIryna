//
//  CapitalDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Wire format for the five capital institutions — `trader.json`,
//  `tavern.json`, `market.json`, `guild.json` and `arena.json`. They share one
//  file because they are one thing: every entry in `CapitalController.Location`
//  that carries tunable numbers.
//
//  Two shapes live here, and they are validated differently:
//
//  * **Record files** (trader, tavern) are ordered arrays. Order is gameplay —
//    it decides the menu the player scrolls — so nothing sorts them.
//  * **Scalar files** (market, guild, arena) are flat tuning constants with no
//    array to be empty. That is why every field below is decoded with `decode`
//    and never `decodeIfPresent`: a missing `memberCap` has to fail the boot,
//    because silently falling back to 20 is exactly the invisible balance drift
//    this pipeline exists to prevent. The hand-written `init(from:)` stays
//    anyway so that introducing a default later is a deliberate edit rather
//    than an accident of synthesis (see `ContentDTOTests`).
//
//  `ArenaCatalog.leagueKey` is the one real table here. It ships as a hardcoded
//  `switch`; written down as ascending bands it becomes checkable, and the
//  migration digest replays it across honor 0…2000 to prove the two agree.
//

import Foundation

// MARK: - Trader

/// One row of the capital trader's book. Two asymmetric packets: what the
/// trader pays the player, and what the trader charges them.
///
/// The second is optional (2026-11-12): a row without it is something the
/// trader BUYS and never sells — the iron ingot, which the owner took off his
/// shelf so it is made in the workshop. Both fields or neither; the validator
/// refuses half a packet.
public struct TraderListingDTO: Codable, Sendable, Equatable {
    public let itemId: String
    public let sellPacketQty: Int
    public let sellPacketSilver: Int
    public let buyPacketQty: Int?
    public let buyPacketSilver: Int?

    /// True when the trader sells this to the player.
    public var sold: Bool { buyPacketQty != nil && buyPacketSilver != nil }

    public init(itemId: String,
                sellPacketQty: Int, sellPacketSilver: Int,
                buyPacketQty: Int?, buyPacketSilver: Int?) {
        self.itemId = itemId
        self.sellPacketQty = sellPacketQty
        self.sellPacketSilver = sellPacketSilver
        self.buyPacketQty = buyPacketQty
        self.buyPacketSilver = buyPacketSilver
    }

    private enum CodingKeys: String, CodingKey {
        case itemId, sellPacketQty, sellPacketSilver, buyPacketQty, buyPacketSilver
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemId           = try c.decode(String.self, forKey: .itemId)
        sellPacketQty    = try c.decode(Int.self, forKey: .sellPacketQty)
        sellPacketSilver = try c.decode(Int.self, forKey: .sellPacketSilver)
        buyPacketQty     = try c.decodeIfPresent(Int.self, forKey: .buyPacketQty)
        buyPacketSilver  = try c.decodeIfPresent(Int.self, forKey: .buyPacketSilver)
    }
}

/// Top-level shape of `trader.json`.
public struct TraderFileDTO: Codable, Sendable {
    /// Display order, preserved verbatim — materials first, then food, rare
    /// items at the end of their block.
    public let listings: [TraderListingDTO]

    public init(listings: [TraderListingDTO]) {
        self.listings = listings
    }

    private enum CodingKeys: String, CodingKey { case listings }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        listings = try c.decode([TraderListingDTO].self, forKey: .listings)
    }
}

// MARK: - Tavern

public struct TavernFoodDTO: Codable, Sendable, Equatable {
    public let itemId: String
    /// Silvers the player pays to receive one of this dish into their bag.
    public let priceSilver: Int

    public init(itemId: String, priceSilver: Int) {
        self.itemId = itemId
        self.priceSilver = priceSilver
    }

    private enum CodingKeys: String, CodingKey { case itemId, priceSilver }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemId      = try c.decode(String.self, forKey: .itemId)
        priceSilver = try c.decode(Int.self, forKey: .priceSilver)
    }
}

/// Top-level shape of `tavern.json`.
public struct TavernFileDTO: Codable, Sendable {
    /// Menu order, ascending by price so it reads cheap → premium.
    public let food: [TavernFoodDTO]
    /// Shared wager tiers across dice and darts — one mental model for both.
    public let wagerTiers: [Int]

    public init(food: [TavernFoodDTO], wagerTiers: [Int]) {
        self.food = food
        self.wagerTiers = wagerTiers
    }

    private enum CodingKeys: String, CodingKey { case food, wagerTiers }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        food       = try c.decode([TavernFoodDTO].self, forKey: .food)
        wagerTiers = try c.decode([Int].self, forKey: .wagerTiers)
    }
}

// MARK: - Market

/// Top-level shape of `market.json`.
public struct MarketFileDTO: Codable, Sendable {
    /// Flat silver charged when a lot is created. Non-refundable — the
    /// market's silver sink and the soft cap on spam listings.
    public let listingFee: Int
    /// Maximum simultaneous active lots per seller.
    public let maxActiveLots: Int

    public init(listingFee: Int, maxActiveLots: Int) {
        self.listingFee = listingFee
        self.maxActiveLots = maxActiveLots
    }

    private enum CodingKeys: String, CodingKey { case listingFee, maxActiveLots }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        listingFee    = try c.decode(Int.self, forKey: .listingFee)
        maxActiveLots = try c.decode(Int.self, forKey: .maxActiveLots)
    }
}

// MARK: - Guild

/// What raising the house to a level takes: one heap everybody adds to.
public struct GuildCostDTO: Codable, Sendable, Equatable {
    public let inputs: [MaterialCostDTO]
    public let silver: Int

    public init(inputs: [MaterialCostDTO], silver: Int) {
        self.inputs = inputs
        self.silver = silver
    }
}

/// One level of the guild's house. The first comes with the founding and has
/// no `cost`; every later one must have it.
public struct GuildLevelDTO: Codable, Sendable, Equatable {
    public let memberCap: Int
    /// Deputies. The leader is separate and never counted here.
    public let maxOfficers: Int
    /// Total units the shared vault holds across all item rows.
    public let vaultUnitCap: Int
    public let cost: GuildCostDTO?

    public init(memberCap: Int, maxOfficers: Int, vaultUnitCap: Int, cost: GuildCostDTO? = nil) {
        self.memberCap = memberCap
        self.maxOfficers = maxOfficers
        self.vaultUnitCap = vaultUnitCap
        self.cost = cost
    }
}

/// A task of the week: which one (`GuildTaskKind`), and one member's share.
public struct GuildTaskDTO: Codable, Sendable, Equatable {
    public let id: String
    public let share: Int

    public init(id: String, share: Int) {
        self.id = id
        self.share = share
    }

    public var kind: GuildTaskKind? { GuildTaskKind(rawValue: id) }
}

/// Top-level shape of `guild.json` (`spec-guild-house.md`). The role model
/// (`GuildRole` and its permissions) deliberately stays in Swift: it is a DB raw
/// value plus authorization logic, not content.
public struct GuildFileDTO: Codable, Sendable {
    /// Silver burned to found a guild — not seeded into the treasury.
    public let foundCost: Int
    public let foundLevelGate: Int
    /// The player level an invitation asks for.
    public let joinLevelGate: Int
    /// Cosmetic emblem used when the founder doesn't pick one.
    public let defaultEmblem: String
    public let nameMinLength: Int
    public let nameMaxLength: Int
    /// Letters in the tag beside a member's name.
    public let tagLength: Int
    /// The house, level 1 first.
    public let levels: [GuildLevelDTO]
    /// The house level the common table opens at, and the board of tasks.
    public let tableLevel: Int
    public let boardLevel: Int
    /// Portions in one pot.
    public let potPortions: Int
    public let tasks: [GuildTaskDTO]
    /// The most one member counts for in a task, in shares.
    public let taskCapShares: Int
    /// What a finished task pays each member who did half of a share.
    public let taskSilver: Int

    public init(foundCost: Int, foundLevelGate: Int, joinLevelGate: Int, defaultEmblem: String,
                nameMinLength: Int, nameMaxLength: Int, tagLength: Int, levels: [GuildLevelDTO],
                tableLevel: Int, boardLevel: Int, potPortions: Int, tasks: [GuildTaskDTO],
                taskCapShares: Int, taskSilver: Int) {
        self.foundCost = foundCost
        self.foundLevelGate = foundLevelGate
        self.joinLevelGate = joinLevelGate
        self.defaultEmblem = defaultEmblem
        self.nameMinLength = nameMinLength
        self.nameMaxLength = nameMaxLength
        self.tagLength = tagLength
        self.levels = levels
        self.tableLevel = tableLevel
        self.boardLevel = boardLevel
        self.potPortions = potPortions
        self.tasks = tasks
        self.taskCapShares = taskCapShares
        self.taskSilver = taskSilver
    }

    /// The house at `level`, clamped into the ladder: a level the content no
    /// longer has reads as its top one.
    public func house(at level: Int) -> GuildLevelDTO? {
        levels.isEmpty ? nil : levels[min(max(1, level), levels.count) - 1]
    }

    /// What the next level takes, nil at the top.
    public func costAbove(_ level: Int) -> GuildCostDTO? {
        level >= 1 && level < levels.count ? levels[level].cost : nil
    }
}

// MARK: - Arena

/// One rung of the Honor ladder. `fromHonor` is the INCLUSIVE lower bound; the
/// band runs until the next one starts. Named `fromHonor` rather than
/// `minHonor` so it never reads as `ArenaFileDTO.minHonor`, which is the
/// rating floor and a different number entirely.
public struct ArenaLeagueDTO: Codable, Sendable, Equatable {
    public let fromHonor: Int
    /// Localization key stem under `arena.league.*`.
    public let key: String

    public init(fromHonor: Int, key: String) {
        self.fromHonor = fromHonor
        self.key = key
    }

    private enum CodingKeys: String, CodingKey { case fromHonor, key }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fromHonor = try c.decode(Int.self, forKey: .fromHonor)
        key       = try c.decode(String.self, forKey: .key)
    }
}

/// How one round of the duel plays (2026-10-03). The duel is a cycle — Attack
/// beats a technique, a technique breaks a Defend, a Defend parries an Attack —
/// because with two blind choices one of them always dominates whatever the
/// numbers: every brace that was measured was either never worth taking or
/// always worth taking. These are the arena's OWN numbers: the forest's Defend
/// reads `combat.json` → `defendChipFraction` — the parry, the knife and the
/// spark all scale it, and Iron Bulwark is sized against it — so the arena
/// could not tune it without moving them.
///
/// A Defend parries an Attack WHOLE since 2026-11-15 (the owner: Attack was the
/// most profitable choice), chosen or forced, so the old `blockFraction` — the
/// share it stopped, 0.65 — is gone from the file: a parry is a rule of the
/// cycle, like a technique that cannot miss a defender, not a number.
public struct ArenaDuelDTO: Codable, Sendable, Equatable {
    /// A chosen Defend's answer to the Attack it parried, as a fraction of a
    /// clean hit through armour — 1.0 since 2026-11-15, a whole ordinary blow.
    /// A forced Defend parries and answers nothing.
    public let riposteFraction: Double
    /// A chosen Defend's chip when the other side defended too.
    public let chipFraction: Double
    /// A technique that meets a Defend lands as an ordinary blow times this.
    /// It can crit, so above 1 its crit would out-hit an ordinary one.
    public let techniqueMultiplier: Double

    public init(riposteFraction: Double, chipFraction: Double, techniqueMultiplier: Double) {
        self.riposteFraction = riposteFraction
        self.chipFraction = chipFraction
        self.techniqueMultiplier = techniqueMultiplier
    }

    private enum CodingKeys: String, CodingKey {
        case riposteFraction, chipFraction, techniqueMultiplier
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        riposteFraction     = try c.decode(Double.self, forKey: .riposteFraction)
        chipFraction        = try c.decode(Double.self, forKey: .chipFraction)
        techniqueMultiplier = try c.decode(Double.self, forKey: .techniqueMultiplier)
    }
}

/// Top-level shape of `arena.json`.
///
/// The four `TimeInterval` fields are `Double` on the wire. `45` and `45.0`
/// decode to the same value, and the migration digest interpolates them as
/// strings — so the JSON may hold either form without moving the digest.
public struct ArenaFileDTO: Codable, Sendable {
    /// Silver wager tiers. Both fighters put up the same stake; pot = 2 × stake.
    public let stakeTiers: [Int]
    /// King's tithe on the pot — burned silver, the Arena's sink.
    public let tithePercent: Int
    public let startingHonor: Int
    /// ELO K-factor: how far one result can move the rating.
    public let honorKFactor: Double
    /// Rating floor. Honor never drops below this.
    public let minHonor: Int
    public let turnSeconds: Double
    public let maxMissedTurns: Int
    public let challengeTTL: Double
    public let lobbyTTL: Double
    public let sweepInterval: Double
    public let dailyFightCap: Int
    /// The round's rules — block, riposte, chip, the technique's blow.
    public let duel: ArenaDuelDTO
    /// Ascending by `fromHonor`; the validator enforces both the order and that
    /// the first band starts at or below `minHonor`, which is what makes every
    /// reachable rating land in a band.
    public let leagues: [ArenaLeagueDTO]

    public init(stakeTiers: [Int], tithePercent: Int, startingHonor: Int, honorKFactor: Double,
                minHonor: Int, turnSeconds: Double, maxMissedTurns: Int, challengeTTL: Double,
                lobbyTTL: Double, sweepInterval: Double, dailyFightCap: Int,
                duel: ArenaDuelDTO, leagues: [ArenaLeagueDTO]) {
        self.stakeTiers = stakeTiers
        self.tithePercent = tithePercent
        self.startingHonor = startingHonor
        self.honorKFactor = honorKFactor
        self.minHonor = minHonor
        self.turnSeconds = turnSeconds
        self.maxMissedTurns = maxMissedTurns
        self.challengeTTL = challengeTTL
        self.lobbyTTL = lobbyTTL
        self.sweepInterval = sweepInterval
        self.dailyFightCap = dailyFightCap
        self.duel = duel
        self.leagues = leagues
    }

    private enum CodingKeys: String, CodingKey {
        case stakeTiers, tithePercent, startingHonor, honorKFactor, minHonor
        case turnSeconds, maxMissedTurns, challengeTTL, lobbyTTL, sweepInterval
        case dailyFightCap, duel, leagues
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stakeTiers     = try c.decode([Int].self, forKey: .stakeTiers)
        tithePercent   = try c.decode(Int.self, forKey: .tithePercent)
        startingHonor  = try c.decode(Int.self, forKey: .startingHonor)
        honorKFactor   = try c.decode(Double.self, forKey: .honorKFactor)
        minHonor       = try c.decode(Int.self, forKey: .minHonor)
        turnSeconds    = try c.decode(Double.self, forKey: .turnSeconds)
        maxMissedTurns = try c.decode(Int.self, forKey: .maxMissedTurns)
        challengeTTL   = try c.decode(Double.self, forKey: .challengeTTL)
        lobbyTTL       = try c.decode(Double.self, forKey: .lobbyTTL)
        sweepInterval  = try c.decode(Double.self, forKey: .sweepInterval)
        dailyFightCap  = try c.decode(Int.self, forKey: .dailyFightCap)
        duel           = try c.decode(ArenaDuelDTO.self, forKey: .duel)
        leagues        = try c.decode([ArenaLeagueDTO].self, forKey: .leagues)
    }
}
