//
//  CreateHomeHauls.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  «📦 Викласти на склад» (2026-12-19): `home_hauls`, the list under the latest
//  return's button — cascading with the player, listed in
//  `WipeForRebalance.playerTables` (`HomeHaul`). No UNIQUE on `user_id`: a new
//  offer is written beside the older one and replaces it only once its message
//  is out (`HomeHaulService.settle`), so a send that fails takes nothing away.
//
//  A new table only: no row is rewritten.
//

import Fluent

struct CreateHomeHauls: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("home_hauls")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("items", .string, .required)
            .field("text", .string, .required)
            .field("message_id", .int)
            .field("created_at", .datetime)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("home_hauls").delete()
    }
}
