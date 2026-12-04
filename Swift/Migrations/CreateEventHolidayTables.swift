//
//  CreateEventHolidayTables.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  Part 2 of the 2026 Christmas event (`event-christmas-2026-part2.md`): four new
//  tables — the light ledger, the deer, the windows, the carols — and the
//  columns the carols and the deer need on three existing ones:
//  - `plots.carol_bonus`, `plots.carol_bonus_second` — units above capacity a
//    carol lifted the plot by, per stream (null = none);
//  - `exploration_state.deer_fight` — the fight standing now guards the deer;
//    `deer_offer_message_id` — the choice's message under the fight's end;
//  - `travel_state.carol_id` — the carol a trip carries; `carol_leg` — `out` or
//    `back`.
//  New tables and nullable columns only: no row is rewritten.
//

import Fluent

struct CreateEventHolidayTables: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("event_light")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("event_id", .string, .required)
            .field("total", .int, .required)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "user_id", "event_id")
            .create()
        try await database.schema("event_deer")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("event_id", .string, .required)
            .field("day", .string, .required)
            .field("km", .int, .required)
            .field("outcome", .string)
            .field("shot", .bool, .required)
            .field("sale_note", .bool, .required)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "user_id", "event_id")
            .create()
        try await database.schema("event_windows")
            .id()
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("event_id", .string, .required)
            .field("portions", .int, .required)
            .field("day", .string, .required)
            .field("carols_today", .int, .required)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "user_id", "event_id")
            .create()
        try await database.schema("event_carols")
            .id()
            .field("event_id", .string, .required)
            .field("caroler_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("host_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("day", .string, .required)
            .field("plot_slot", .int, .required)
            .field("status", .string, .required)
            .field("host_message_id", .int)
            .field("credited_at", .datetime)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .create()
        try await database.schema("plots")
            .field("carol_bonus", .int)
            .field("carol_bonus_second", .int)
            .update()
        try await database.schema("exploration_state")
            .field("deer_fight", .bool)
            .field("deer_offer_message_id", .int)
            .field("deer_day", .string)
            .update()
        try await database.schema("travel_state")
            .field("carol_id", .uuid)
            .field("carol_leg", .string)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("travel_state").deleteField("carol_id").deleteField("carol_leg").update()
        try await database.schema("exploration_state").deleteField("deer_fight").deleteField("deer_offer_message_id")
            .deleteField("deer_day").update()
        try await database.schema("plots").deleteField("carol_bonus").deleteField("carol_bonus_second").update()
        try await database.schema("event_carols").delete()
        try await database.schema("event_windows").delete()
        try await database.schema("event_deer").delete()
        try await database.schema("event_light").delete()
    }
}
