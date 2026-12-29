//
//  Enemy.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 21.04.2026.
//
//  The bestiary's types and its catalog façade; the roster itself lives in
//  `content/data/enemies.json`. Enemies aren't persisted per-instance: an
//  encounter is rolled on demand by `ExplorationService.rollEncounter`, the
//  passive mode resolves it on the spot (`resolveAutobattle`), and an active
//  fight keeps only the creature's id and its HP left on the expedition row,
//  reading the rest back through `ExplorationState.combatEnemy(for:)`.
//
//  Since Phase 5 every stat below is GENERATED at design time from the enemy's
//  level and archetype, never hand-written: an enemy scaled to the player at
//  runtime would make each gear upgrade evaporate as it was equipped.
//
//  One multiplier is applied at runtime, and it reads the ESTATE, not the
//  player (2026-10-03, `spec-bestiary.md` §11): a creature that spawns fights
//  with HP and ATK × `1 + 0.10·(estate tier − 1)`. The tier is a building the
//  player chooses to raise, so nothing they equip or learn is cancelled by it.
//  `scaled(forEstateTier:)` is the only way in, and exactly two funnels call
//  it — `ExplorationService.rollEncounter`, where an encounter is born, and
//  `ExplorationState.combatEnemy(for:)`, where a fight in progress is read
//  back. The catalog itself (`find`, `pickFor`) stays the authored content.
//
//  Roster (2026-10-02, tier 2 — `spec-bestiary.md` §10): 14 spawnable animals
//  numbered 1–14, the number being the level, each in the band km 3N−3…3N+1,
//  plus the training dummy and the registration dog, which carry the `0…0`
//  depth and never spawn.
//   - Wild family (🐍 🦅 🐗 🫎 🦌 🦬 🐗 🐻 🐂): killable + cookable; drop raw meat
//     + hide. The viper and the eagle are the exception and drop nothing at all.
//   - Rabid family (🦊 🐈‍⬛ 🐺 🐺 🐻‍❄️): dangerous; meat is spoiled by the plague,
//     loot tables only yield hide.
//
//  Deep wilderness: the band rule ends the roster at km 43, and the rabid bear's
//  band is stretched to the zones' horizon at km 49 so no km of the Пуща rolls
//  an empty step — the rule's one exception, shrinking as №15–16 are authored.
//  The walk does not stop there, so the creatures marked `beyondHorizon` — the
//  rabid bear and the rabid pack — are at home on every km past it (2026-10-20;
//  until then km 50+ rolled no encounter at all, `ForestHorizon`).
//
//  A band is a home, not a wall (2026-12-29, `spec-bestiary.md` §18): each beast
//  whose band lies behind keeps a small share of the meetings on every later km
//  (`ForestMix`, `tuning/exploration.json` → `roaming`). `pickFor` still
//  returns nil wherever nothing answers instead of quietly handing back the
//  first enemy in the file. No boss archetype has a member yet.
//

import Foundation

// MARK: - Loot drop

public struct EnemyLootDrop: Sendable {
    public let itemId: String
    public let chance: Double   // 0.0 ... 1.0
    /// How many units the drop hands over — one number, or a range rolled
    /// evenly (`EnemyLootDropDTO.quantityRange`).
    public let quantity: ClosedRange<Int>

    public init(itemId: String, chance: Double, quantity: ClosedRange<Int> = 1...1) {
        self.itemId = itemId
        self.chance = chance
        self.quantity = quantity
    }
}

// MARK: - Archetype

/// The six design archetypes every enemy is generated from.
///
/// Stays in Swift rather than being a free string, for the same reason
/// `PlotType` does: the game branches on it, so an unrepresentable value has to
/// fail at load rather than at the first encounter. Unlike `PlotType` it is NOT
/// a database contract — nothing persists it — so renaming one is a content
/// migration, not a schema migration.
public enum EnemyArchetype: String, CaseIterable, Sendable {
    case trash
    case normal
    case skirmisher
    case brute
    case elite
    case boss
}

/// The design-time spec for an archetype. See `EnemyArchetypeDTO` for why
/// danger is stated per encounter and the three percentages are targets rather
/// than ratings.
public struct EnemyArchetypeSpec: Sendable {
    public let archetype: EnemyArchetype
    public let rounds: Double
    public let hpLossPercent: Double
    public let mitigationPercent: Double
    public let dodgePercent: Double
    public let critPercent: Double
    public let xpMultiplier: Double
    public let lootMultiplier: Double
    public let spawnWeight: Double
    /// Lowest monster level this archetype may be authored at. Enforced by the
    /// validator, not here: enemy stats are frozen at design time, so the only
    /// way to break the floor is to write the row.
    public let minLevel: Int

    public init(archetype: EnemyArchetype, rounds: Double, hpLossPercent: Double,
                mitigationPercent: Double, dodgePercent: Double, critPercent: Double,
                xpMultiplier: Double, lootMultiplier: Double,
                spawnWeight: Double, minLevel: Int) {
        self.archetype = archetype
        self.rounds = rounds
        self.hpLossPercent = hpLossPercent
        self.mitigationPercent = mitigationPercent
        self.dodgePercent = dodgePercent
        self.critPercent = critPercent
        self.xpMultiplier = xpMultiplier
        self.lootMultiplier = lootMultiplier
        self.spawnWeight = spawnWeight
        self.minLevel = minLevel
    }
}

// MARK: - Enemy

public struct Enemy: Sendable {
    public let id: String
    public let nameKey: String
    public let tier: Int
    /// Settable only so `scaled(forEstateTier:)` can copy the value and replace
    /// these two. Re-running the initialiser instead would hand back the
    /// defaults of any field added later — the way a re-created inventory row
    /// once handed back a factory-fresh item (`GearState`).
    public private(set) var hp: Int
    public private(set) var attack: Int
    public let defense: Int
    /// Combat ratings, fed through the same diminishing-returns curves as the
    /// player's. Before Phase 5 the enemy side of every roll passed literal
    /// `0/0/0`, which is why enemies never dodged, never crit and never missed.
    public let crit: Int
    public let dodge: Int
    public let accuracy: Int
    /// Monster level. Drives `levelDiff` on both damage and XP, so it is what
    /// makes out-levelling a zone feel like out-levelling a zone.
    public let level: Int
    public let archetype: EnemyArchetype
    /// Relative chance of being picked inside its depth band. Resolved at load
    /// from the archetype's default when the enemy does not state its own.
    public let spawnWeight: Double
    /// km range at which this enemy can appear during exploration rolls.
    public let depthRange: ClosedRange<Int>
    /// Also roams every km past the forest's horizon (`ForestHorizon`) — the
    /// rabid bear and the rabid pack since 2026-10-20.
    public let beyondHorizon: Bool
    public let lootTable: [EnemyLootDrop]
    public let icon: String
    /// XP awarded to the player on victory, BEFORE the level-gap scaling in
    /// `User.xpFromKill`. Generated at design time from
    /// `round(mobXP.coefficient · level^mobXP.exponent · archetype.xpMultiplier)`
    /// **then rounded to two significant figures** — 504 ships as 500, 1816 as
    /// 1800 — which is why `roi-content spec bestiary` prints a slightly
    /// different number from the one in `enemies.json` and neither is wrong.
    /// The rounding is a presentation decision taken 2026-09-14: a kill reads
    /// as a round reward rather than an arbitrary one. It is still SOLVED, not
    /// authored — same two inputs, one documented rounding step after them, so
    /// a new creature is derived the same way and never typed.
    /// Solved as a pair with the level curve — see `MobXPDTO`.
    /// The training dummy and the scripted registration dog award 0.
    public let xpReward: Int

    public init(
        id: String,
        nameKey: String,
        tier: Int,
        hp: Int,
        attack: Int,
        defense: Int,
        crit: Int = 0,
        dodge: Int = 0,
        accuracy: Int = 0,
        level: Int = 1,
        archetype: EnemyArchetype = .normal,
        spawnWeight: Double = 1,
        depthRange: ClosedRange<Int>,
        beyondHorizon: Bool = false,
        lootTable: [EnemyLootDrop],
        icon: String,
        xpReward: Int
    ) {
        self.id = id
        self.nameKey = nameKey
        self.tier = tier
        self.hp = hp
        self.attack = attack
        self.defense = defense
        self.crit = crit
        self.dodge = dodge
        self.accuracy = accuracy
        self.level = level
        self.archetype = archetype
        self.spawnWeight = spawnWeight
        self.depthRange = depthRange
        self.beyondHorizon = beyondHorizon
        self.lootTable = lootTable
        self.icon = icon
        self.xpReward = xpReward
    }

    /// False for the two creatures that carry the `0...0` depth — the training
    /// dummy and the registration dog — spelled exactly as the validator's
    /// depth coverage spells "spawnable".
    public var spawns: Bool { depthRange != 0...0 }

    /// This creature as it fights a player whose estate stands at `tier`: HP
    /// and ATK × `CombatService.estateScale(tier:)`, rounded by
    /// `CombatMath.scaled`, everything else as authored (`spec-bestiary.md`
    /// §11). A creature that never spawns is not the forest and comes back
    /// unchanged at every tier.
    ///
    /// Call it through one of the two funnels named in the file header, never
    /// beside them: a fight whose roll and whose read-back disagree draws the
    /// HP it started with over a maximum it never had.
    public func scaled(forEstateTier tier: Int) -> Enemy {
        guard spawns else { return self }
        let line = CombatMath.scaled(
            CombatantStats(level: level, maxHP: hp, attack: attack, defense: defense,
                           crit: crit, dodge: dodge, accuracy: accuracy),
            forEstateTier: tier, spec: Catalogs.current.tuningCombat.estateScaling)
        var copy = self
        copy.hp = line.maxHP
        copy.attack = line.attack
        return copy
    }
}

// MARK: - Catalog

/// Façade over the live content snapshot. The bestiary now lives in
/// `content/data/enemies.json`.
public enum EnemyCatalog {
    public static var all: [Enemy] { Catalogs.current.enemies }

    /// Design spec for an archetype. Non-optional in practice — `DomainContent`
    /// refuses a bundle missing any of the six — but returned as an Optional so
    /// the digest can print a gap rather than trap on one.
    public static func archetype(_ kind: EnemyArchetype) -> EnemyArchetypeSpec? {
        Catalogs.current.enemyArchetypes[kind]
    }

    /// Roll an enemy for the given depth. Delegates to the seedable overload so
    /// there is exactly one selection implementation — a second copy would be
    /// free to drift from the one the migration digest and the simulator
    /// replay.
    public static func pickFor(kmDepth: Int) -> Enemy? {
        var generator = SystemRandomNumberGenerator()
        return pickFor(kmDepth: kmDepth, using: &generator)
    }

    /// Seedable variant used by the content digest, which replays it with a
    /// fixed seed. Selection walks `all` in DECLARATION ORDER, so a reordered
    /// roster changes every encounter in the game even when every record stays
    /// byte-identical. That is why the loader never sorts.
    ///
    /// Weighted roll among whom `ForestMix` puts at `kmDepth`: the beasts whose
    /// band covers it, and since 2026-12-29 (`spec-bestiary.md` §18) a small
    /// share for each whose band lies behind. It returns
    /// the AUTHORED creature; the forest's strength is applied by the caller
    /// (`ExplorationService.rollEncounter`), never here, so the digest's
    /// `spawns` half stays a pure function of the roster.
    ///
    /// Two changes from the shipped implementation, both deliberate:
    ///
    /// 1. **Weighted, not uniform.** `randomElement()` made an elite exactly as
    ///    common as trash inside the same band, so rarity could only be
    ///    expressed by not writing the enemy down.
    /// 2. **`nil` on a gap, not `all.first`.** The old tail returned the FIRST
    ///    enemy in the file whenever no band matched — so every encounter past
    ///    km 35 was a wild boar, forever, and the deepest content in the game
    ///    was also its easiest. `rollEncounter` already treats nil as "no
    ///    encounter", so the call site was written for the honest answer all
    ///    along. A gap in coverage is now a validator finding instead of a
    ///    silently wrong monster.
    public static func pickFor<G: RandomNumberGenerator>(kmDepth: Int, using generator: inout G) -> Enemy? {
        let km = max(1, kmDepth)
        // One read: the roster and its horizon must come from the same
        // snapshot, or a `/reload` between two reads could pair them across.
        let content = Catalogs.current
        let beasts = content.enemies.map {
            ForestMix.Beast(band: $0.depthRange, beyondHorizon: $0.beyondHorizon, weight: $0.spawnWeight)
        }
        let weights = ForestMix.weights(of: beasts, km: km, horizon: content.forestHorizon,
                                        roaming: content.tuningExploration.roaming)
        let total = weights.reduce(0, +)
        // No weight at all: a km nobody lives at rolls no encounter. Locals who
        // are all weighted 0 are a content error the validator reports; a
        // uniform draw keeps the band alive in the meantime rather than
        // silently emptying it.
        guard total > 0 else {
            return zip(content.enemies, beasts)
                .filter { ForestMix.isLocal($1, km: km, horizon: content.forestHorizon) }
                .randomElement(using: &generator)?.0
        }
        var roll = Double.random(in: 0..<total, using: &generator)
        var last: Enemy?
        for (enemy, weight) in zip(content.enemies, weights) where weight > 0 {
            roll -= weight
            if roll < 0 { return enemy }
            last = enemy
        }
        // Unreachable except through floating-point drift at the very top of
        // the range; the last enemy met here is the correct answer there.
        return last
    }

    /// The AUTHORED creature for an id. A fight in progress must not read its
    /// creature from here — it goes through `ExplorationState.combatEnemy(for:)`,
    /// which applies the estate's strength the encounter was rolled with.
    public static func find(_ id: String) -> Enemy? {
        return Catalogs.current.enemiesById[id]
    }

    /// The creature of the next band deeper than `km` — the beast the hunter
    /// at a winter fire names (`spec-winter-forest.md` §3.4). AUTHORED, for its
    /// name and icon only: no screen names a creature's strength. Nil past the
    /// last band.
    public static func nextAhead(ofKm km: Int) -> Enemy? {
        let bands = Catalogs.current.enemies
            .filter(\.spawns)
            .map { (id: $0.id, range: $0.depthRange, weight: $0.spawnWeight) }
        return ForestWinter.nextBand(after: km, bands: bands).flatMap(find)
    }
}
