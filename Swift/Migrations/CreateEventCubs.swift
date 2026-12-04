//
//  CreateEventCubs.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The event_cubs table: one row per player per holiday, the wolf cub they took
//  home (`EventCub`, `content/spec/event-christmas-2026.md`). A new table and
//  nothing else. Cascades with the player, like every per-player table, and is
//  listed in `WipeForRebalance.playerTables`.
//

import Fluent

struct CreateEventCubs: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("event_cubs")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("event_id", .string, .required)
            .field("found_day", .string, .required)
            .field("care", .int, .required)
            .field("fed_day", .string)
            .field("stroked_day", .string)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "user_id", "event_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("event_cubs").delete()
    }
}
