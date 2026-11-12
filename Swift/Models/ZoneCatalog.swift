//
//  ZoneCatalog.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 31.08.2026.
//
//  Façade over `content/data/zones.json` (Phase 8E — was two Swift arrays and a
//  nested ternary inside `ExplorationService.rollLoot`). They were the last
//  content left in code after Phase 3 emptied every catalog, and Phase 8E is
//  what forced them out: with Vigor no longer regenerating, what the trail
//  hands out is part of the food economy rather than flavour between fights.
//
//  Selection is a weighted walk in DECLARATION ORDER, exactly as the shipped
//  `pickWeighted` did, so a seeded replay of the old arrays and the new file
//  agree draw for draw. The loader never sorts and neither does this.
//

import Foundation

/// One entry in a zone's foraging pool.
public struct ForageEntry: Sendable {
    public let itemId: String
    public let weight: Int
    /// How many units one find hands over (`ForageEntryDTO.quantityRange`):
    /// 1–2 unless the entry names its own — the ore's 2–4 since 2026-11-13.
    /// The herb event does not read it; it hands over one plant.
    public let quantity: ClosedRange<Int>

    public init(itemId: String, weight: Int,
                quantity: ClosedRange<Int> = ForageEntryDTO.defaultQuantity) {
        self.itemId = itemId
        self.weight = weight
        self.quantity = quantity
    }
}

/// A depth band and what can be found in it.
public struct Zone: Sendable {
    public let id: String
    public let depthRange: ClosedRange<Int>
    /// Also answers for every km past the forest's horizon (`ForestHorizon`) —
    /// the deep wood from 2026-10-20, the 41–49 band since 2026-10-23.
    public let beyondHorizon: Bool
    public let forage: [ForageEntry]

    public init(id: String, depthRange: ClosedRange<Int>, beyondHorizon: Bool = false,
                forage: [ForageEntry]) {
        self.id = id
        self.depthRange = depthRange
        self.beyondHorizon = beyondHorizon
        self.forage = forage
    }
}

public enum ZoneCatalog {
    public static var all: [Zone] { Catalogs.current.zones }

    /// The zone covering `kmDepth`, or nil where nothing does.
    ///
    /// Declaration order decides an overlap, matching the shipped ternary:
    /// `kmDepth <= 2 ? shallow : (kmDepth <= 5 ? mixed : deep)` picked the
    /// FIRST matching band, so a file that overlaps behaves the way the code
    /// did rather than the way a `last` would.
    ///
    /// Past the horizon the zone marked `beyondHorizon` answers — the same rule
    /// `EnemyCatalog.pickFor` asks, so the find goes on wherever the encounter does.
    public static func zone(forDepth kmDepth: Int) -> Zone? {
        let km = max(1, kmDepth)
        // One read, as in `pickFor`: the zones and the horizon from one snapshot.
        let content = Catalogs.current
        return content.zones.first {
            ForestHorizon.covers($0.depthRange, beyondHorizon: $0.beyondHorizon,
                                 km: km, horizon: content.forestHorizon)
        }
    }

    /// Weighted forage roll for a depth: the ENTRY, so the caller rolls how
    /// many from the entry's own range (2026-11-13). Nil when no zone covers it
    /// or the pool is empty — the caller reports the gap rather than
    /// substituting a default, which is the lesson `pickFor`'s `?? all.first`
    /// taught: a silent fallback turns missing content into a wrong item forever.
    public static func rollForage(atDepth kmDepth: Int) -> ForageEntry? {
        var generator = SystemRandomNumberGenerator()
        return rollForage(atDepth: kmDepth, using: &generator)
    }

    /// Seedable variant — the digest replays this, so the game and the replay
    /// cannot execute different selection logic.
    public static func rollForage<G: RandomNumberGenerator>(atDepth kmDepth: Int,
                                                            using generator: inout G) -> ForageEntry? {
        guard let pool = zone(forDepth: kmDepth)?.forage else { return nil }
        return pick(from: pool, using: &generator)
    }

    /// Weighted plant for a step's herb event (2026-11-05, `spec-bestiary.md`
    /// §16): one pool for the whole forest, so the depth does not enter. Nil
    /// when the pool is empty — the validator refuses weights that roll the
    /// event with nothing to find.
    public static func rollHerb() -> String? {
        var generator = SystemRandomNumberGenerator()
        return rollHerb(using: &generator)
    }

    /// Seedable variant — the digest replays this one too.
    public static func rollHerb<G: RandomNumberGenerator>(using generator: inout G) -> String? {
        pick(from: Catalogs.current.herbs, using: &generator)?.itemId
    }

    /// The one weighted walk both pools roll through: declaration order, each
    /// weight subtracted in turn, so a reordered pool changes every seeded draw.
    private static func pick<G: RandomNumberGenerator>(from pool: [ForageEntry],
                                                        using generator: inout G) -> ForageEntry? {
        guard !pool.isEmpty else { return nil }
        let total = pool.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return nil }
        var roll = Int.random(in: 1...total, using: &generator)
        for entry in pool {
            let w = max(0, entry.weight)
            if roll <= w { return entry }
            roll -= w
        }
        return pool.last
    }
}
