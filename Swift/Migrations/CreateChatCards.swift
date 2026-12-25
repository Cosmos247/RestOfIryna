//
//  CreateChatCards.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  `chat_cards` (2026-12-22, `spec-chat-bot.md` §3.1): a VIEW with one row a
//  registered player, holding what the chat bot's card shows and nothing else.
//  The bot's database role may read this view alone, so the game's tables stay
//  the game's own business.
//
//  `place` is the level board's rule — level, then XP, equal ones share a place
//  (`LevelStanding`, `LeaderboardService.levelView`). Change that rule and this
//  view changes with it, in a migration.
//
//  Postgres refuses to drop or retype a column a view reads: such a migration
//  drops this view first and creates it again. The view's CURRENT text is in
//  `AddForestFalls` (2026-12-25), which added a column to it.
//

import Fluent
import SQLKit

struct CreateChatCards: AsyncMigration {
    enum NotSQL: Error { case driver(String) }

    func prepare(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
        try await sql.raw("""
            CREATE VIEW chat_cards AS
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
                   COALESCE(d.silver_lost, 0) AS dice_silver_lost
            FROM users u
            LEFT JOIN guilds g ON g.id = u.guild_id
            LEFT JOIN arena_profiles a ON a.user_id = u.id
            LEFT JOIN tavern_records t ON t.user_id = u.id AND t.game = 'darts'
            LEFT JOIN tavern_records d ON d.user_id = u.id AND d.game = 'dice'
            WHERE u.registration_step = \(unsafeRaw: "\(User.registrationDoneStep)")
            """).run()
    }

    func revert(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
        try await sql.raw("DROP VIEW IF EXISTS chat_cards").run()
    }
}
