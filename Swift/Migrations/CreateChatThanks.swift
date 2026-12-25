//
//  CreateChatThanks.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  `chat_thanks` (2026-12-25, `spec-chat-bot.md` §3.8): who thanked whom in the
//  players' group, and for which message there. The primary key IS the rule «one
//  person thanks for one message once». Written by the chat bot alone, which may add rows and
//  read them, and nothing more; the game only makes the table.
//
//  Keyed by Telegram account, never by the player row: thanks are a person's, not
//  a character's, so a wipe leaves them (`WipeForRebalance.preserved`).
//
//  The GRANT is given here where the chat bot's role exists (the server); on a
//  database without it there is nobody to give it to.
//

import Fluent
import SQLKit

struct CreateChatThanks: AsyncMigration {
    enum NotSQL: Error { case driver(String) }

    /// The chat bot's role (`spec-chat-bot.md` §5).
    private static let role = "artania_chat"

    func prepare(on database: any Database) async throws {
        try await database.transaction { database in
            guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
            try await sql.raw("""
                CREATE TABLE chat_thanks (
                    from_telegram_id BIGINT NOT NULL,
                    message_id BIGINT NOT NULL,
                    to_telegram_id BIGINT NOT NULL,
                    created_at TIMESTAMPTZ NOT NULL,
                    PRIMARY KEY (from_telegram_id, message_id),
                    CHECK (from_telegram_id <> to_telegram_id)
                )
                """).run()
            try await sql.raw("CREATE INDEX idx_chat_thanks_to ON chat_thanks (to_telegram_id)").run()
            if try await sql.raw("SELECT 1 FROM pg_roles WHERE rolname = \(bind: Self.role)").first() != nil {
                try await sql.raw("GRANT SELECT, INSERT ON chat_thanks TO \(ident: Self.role)").run()
            } else {
                database.logger.warning("CreateChatThanks: no role \(Self.role) here, so nobody was given the table")
            }
        }
    }

    func revert(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { throw NotSQL.driver("\(type(of: database))") }
        try await sql.raw("DROP TABLE IF EXISTS chat_thanks").run()
    }
}
