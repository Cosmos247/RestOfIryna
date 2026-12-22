//
//  CreateTavernRecords.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  `tavern_records` (2026-12-22, `spec-chat-bot.md` §3.2): a player's wins,
//  losses, streaks and silver at dice and darts, which the game settled and
//  forgot until now. A new table only — nothing can be counted back, everyone starts from 0.
//

import Fluent

struct CreateTavernRecords: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("tavern_records")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("game", .string, .required)
            .field("wins", .int, .required)
            .field("losses", .int, .required)
            .field("streak", .int, .required)
            .field("best_streak", .int, .required)
            .field("silver_won", .int, .required)
            .field("silver_lost", .int, .required)
            .unique(on: "user_id", "game")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("tavern_records").delete()
    }
}
