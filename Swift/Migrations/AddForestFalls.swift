//
//  AddForestFalls.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  `users.forest_falls` (2026-12-25, `spec-chat-bot.md` §3.2): how many times a
//  player fell in the forest, for «🦵 Падінь у лісі» on the chat bot's card.
//  Everybody starts at 0: a walk's own count goes with its report, so there is
//  nothing to fill it from.
//
//  The view `chat_cards` gains the column too, so THIS file holds its current
//  text (`CreateChatCards` holds the first one). `CREATE OR REPLACE` takes a new
//  column at the END of the list only, and keeps the chat bot's GRANT.
//
//  One transaction: Fluent records a migration only after it returns, and half
//  of this one would stop the next boot on a column that is already there.
//

import Fluent
import SQLKit

struct AddForestFalls: AsyncMigration {
    enum NotSQL: Error { case driver(String) }

    func prepare(on database: any Database) async throws {
        try await database.transaction { database in
            guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
            try await database.schema("users")
                .field("forest_falls", .int, .required, .sql(.default(0)))
                .update()
            try await sql.raw("""
                CREATE OR REPLACE VIEW chat_cards AS
                SELECT u.telegram_id, u.nickname, u.gender, u.character_class, u.level,
                       u.estate_name, u.estate_level, u.deepest_km,
                       g.emblem AS guild_emblem, g.name AS guild_name,
                       a.honor,
                       RANK() OVER (ORDER BY u.level DESC, u.xp DESC) AS place,
                       COALESCE(t.wins, 0) AS darts_wins,
                       COALESCE(t.best_streak, 0) AS darts_best_streak,
                       COALESCE(t.silver_won, 0) AS darts_silver_won,
                       COALESCE(t.silver_lost, 0) AS darts_silver_lost,
                       COALESCE(d.wins, 0) AS dice_wins,
                       COALESCE(d.best_streak, 0) AS dice_best_streak,
                       COALESCE(d.silver_won, 0) AS dice_silver_won,
                       COALESCE(d.silver_lost, 0) AS dice_silver_lost,
                       u.forest_falls
                FROM users u
                LEFT JOIN guilds g ON g.id = u.guild_id
                LEFT JOIN arena_profiles a ON a.user_id = u.id
                LEFT JOIN tavern_records t ON t.user_id = u.id AND t.game = 'darts'
                LEFT JOIN tavern_records d ON d.user_id = u.id AND d.game = 'dice'
                WHERE u.registration_step = \(unsafeRaw: "\(User.registrationDoneStep)")
                """).run()
        }
    }

    /// The view goes first (it reads the column) and comes back as it was — without
    /// its GRANT, which has to be given again (`spec-chat-bot.md` §5).
    func revert(on database: any Database) async throws {
        try await database.transaction { database in
            guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
            try await sql.raw("DROP VIEW IF EXISTS chat_cards").run()
            try await database.schema("users").deleteField("forest_falls").update()
            try await CreateChatCards().prepare(on: database)
        }
    }
}
