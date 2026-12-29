//
//  CreateGuildRequests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  Requests to join a guild (`content/spec/spec-guild-house.md` §14): one a
//  player, gone with the guild and with the player. Listed in
//  `WipeForRebalance.playerTables`.
//

import Fluent

struct CreateGuildRequests: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("guild_requests")
            .id()
            .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("created_at", .datetime)
            .unique(on: "user_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("guild_requests").delete()
    }
}
