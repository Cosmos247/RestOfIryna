//
//  CreateDeathStashes.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass (2026-12-17, `content/spec/spec-compass.md`):
//  - `death_stashes` — the last death's bag, one a player, on the km where
//    they fell; `death_stash_items` — its rows, each with its `GearState`. Both
//    cascade with the player and are listed in `WipeForRebalance.playerTables`;
//    the items' ids are read by `LiveReferenceQuery`.
//  - `users.compasses` — how many Compasses a player holds. Deliberately NOT a
//    field of `User` (as the zlatnyks are not): the purchase raises it and the
//    stash's end lowers it, each in one statement (`CompassService`).
//  - `exploration_state.stash_offer_km` / `stash_offer_message_id` — the find
//    on the walk, so a restart between the find and the next step keeps it.
//
//  New tables and nullable or defaulted columns only: no row is rewritten.
//  One transaction all the same, so a throw halfway cannot leave a table that
//  the next boot's second try would trip over.
//

import Fluent
import SQLKit

struct CreateDeathStashes: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.transaction { db in
            try await db.schema("death_stashes")
                .id()
                .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
                .field("km", .int, .required)
                .field("created_at", .datetime)
                .unique(on: "user_id")
                .create()
            try await db.schema("death_stash_items")
                .id()
                .field("stash_id", .uuid, .required, .references("death_stashes", "id", onDelete: .cascade))
                .field("item_id", .string, .required)
                .field("quantity", .int, .required)
                .field("tier", .int, .required)
                .field("durability", .int, .required)
                .field("max_durability", .int, .required)
                .field("enchant_level", .int, .required)
                .create()
            try await db.schema("users")
                .field("compasses", .int, .required, .sql(.default(0)), .sql(.check(SQLRaw("compasses >= 0"))))
                .update()
            try await db.schema("exploration_state")
                .field("stash_offer_km", .int)
                .field("stash_offer_message_id", .int)
                .update()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.transaction { db in
            try await db.schema("exploration_state")
                .deleteField("stash_offer_km")
                .deleteField("stash_offer_message_id")
                .update()
            try await db.schema("users").deleteField("compasses").update()
            try await db.schema("death_stash_items").delete()
            try await db.schema("death_stashes").delete()
        }
    }
}
