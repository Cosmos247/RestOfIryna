//
//  CreateGuildHouse.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The guild's house (`content/spec/spec-guild-house.md` §10): the house's level
//  and the tag's unique key on `guilds`, and five small tables — the two heaps,
//  who gave how much, the pot, the week's size and the week's work. Everything
//  hangs on the guild and goes with it.
//
//  A guild from before starts at level 1 with an empty site. It keeps its
//  members and its vault, over the level's room if it had more; it only cannot
//  add to them. A tag the owner had given by hand gets its key; of two alike the
//  older keeps it.
//

import Fluent
import Foundation
import SQLKit

struct CreateGuildHouse: AsyncMigration {

    enum HouseError: Error, CustomStringConvertible {
        case notSQL(driver: String)
        var description: String {
            switch self {
            case .notSQL(let driver): return "CreateGuildHouse needs a SQL database, got \(driver)"
            }
        }
    }

    private struct TagRow: Decodable { let id: UUID; let tag: String }

    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            // `throw`, not `return`: skipping would record the tables as made.
            guard let sql = tx as? any SQLDatabase else { throw HouseError.notSQL(driver: "\(type(of: tx))") }

            try await sql.raw("ALTER TABLE guilds ADD COLUMN house_level BIGINT NOT NULL DEFAULT 1").run()
            try await sql.raw("ALTER TABLE guilds ADD COLUMN tag_key TEXT").run()

            var taken = Set<String>()
            for row in try await sql.raw("SELECT id, tag FROM guilds WHERE tag <> '' ORDER BY created_at, id").all(decoding: TagRow.self) {
                let key = GuildTag.uniqueKey(row.tag)
                guard !key.isEmpty, taken.insert(key).inserted else { continue }
                try await sql.raw("UPDATE guilds SET tag_key = \(bind: key) WHERE id = \(bind: row.id)").run()
            }
            try await sql.raw("CREATE UNIQUE INDEX guilds_tag_key_unique ON guilds (tag_key)").run()

            try await tx.schema("guild_heaps").id()
                .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
                .field("heap", .string, .required)
                .field("item_id", .string, .required)
                .field("quantity", .int, .required)
                .unique(on: "guild_id", "heap", "item_id")
                .create()
            try await tx.schema("guild_gifts").id()
                .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
                .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
                .field("worth", .int, .required)
                .unique(on: "guild_id", "user_id")
                .create()
            try await tx.schema("guild_pots").id()
                .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
                .field("recipe_id", .string, .required)
                .field("portions", .int, .required)
                .field("portions_left", .int, .required)
                .field("cooked", .bool, .required, .sql(.default(false)))
                .unique(on: "guild_id")
                .create()
            try await tx.schema("guild_weeks").id()
                .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
                .field("week_stamp", .string, .required)
                .field("members", .int, .required)
                .unique(on: "guild_id", "week_stamp")
                .create()
            try await tx.schema("guild_work").id()
                .field("guild_id", .uuid, .required, .references("guilds", "id", onDelete: .cascade))
                .field("week_stamp", .string, .required)
                .field("task", .string, .required)
                .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
                .field("amount", .int, .required)
                .field("claimed", .bool, .required, .sql(.default(false)))
                .unique(on: "guild_id", "week_stamp", "task", "user_id")
                .create()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.transaction { tx in
            for table in ["guild_work", "guild_weeks", "guild_pots", "guild_gifts", "guild_heaps"] {
                try await tx.schema(table).delete()
            }
            guard let sql = tx as? any SQLDatabase else { throw HouseError.notSQL(driver: "\(type(of: tx))") }
            try await sql.raw("ALTER TABLE guilds DROP COLUMN IF EXISTS tag_key").run()
            try await sql.raw("ALTER TABLE guilds DROP COLUMN IF EXISTS house_level").run()
        }
    }
}
