//
//  DeathStash.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The last death's bag on the km where the player fell (2026-12-17,
//  `content/spec/spec-compass.md` §3.1): one stash a player, its rows each with
//  the `GearState` the bag row had, so a piece comes back as it went — the
//  wear, the enchant and the tier (`CLAUDE.md`: a transfer that re-creates a
//  row carries its state). Written only by `InventoryEntry.wipeOnDeath`,
//  emptied only on the walk that finds it with a Compass.
//

import Fluent
import Foundation

final public class DeathStash: Model, @unchecked Sendable {
    public static let schema = "death_stashes"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    /// The km where the player fell.
    @Field(key: "km")
    public var km: Int

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    public init() {}

    public init(userID: UUID, km: Int) {
        self.$user.id = userID
        self.km = km
    }
}

final public class DeathStashItem: Model, @unchecked Sendable {
    public static let schema = "death_stash_items"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "stash_id")
    public var stash: DeathStash

    @Field(key: "item_id")
    public var itemId: String

    @Field(key: "quantity")
    public var quantity: Int

    @Field(key: "tier")
    public var tier: Int

    @Field(key: "durability")
    public var durability: Int

    @Field(key: "max_durability")
    public var maxDurability: Int

    @Field(key: "enchant_level")
    public var enchantLevel: Int

    public init() {}

    /// A stash row made from a bag row the death took: its id, its count and
    /// its per-instance state.
    public init(stashID: UUID, from row: InventoryEntry) {
        self.$stash.id = stashID
        self.itemId = row.itemId
        self.quantity = row.quantity
        self.tier = row.tier
        self.durability = row.durability
        self.maxDurability = row.maxDurability
        self.enchantLevel = row.enchantLevel
    }

    /// The row's per-instance state, handed back to the bag with it.
    public var gearState: GearState {
        GearState(tier: tier, durability: durability, maxDurability: maxDurability, enchantLevel: enchantLevel)
    }
}
