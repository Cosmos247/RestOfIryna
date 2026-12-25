//
//  ThanksBook.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  The one thing the chat bot writes: `chat_thanks`, a row a thanks
//  (`spec-chat-bot.md` §3.8). Its database role may add rows there and change none.
//

import Fluent
import FluentPostgresDriver
import Foundation
import ROIContent
import SQLKit

struct ThanksBook: Sendable {
    let db: any Database

    struct Noted: Decodable, Sendable {
        let nickname: String
        /// Theirs in all, this one with them.
        let count: Int
    }

    /// Thanks from one person to another for `message`. nil when it does not count: one
    /// of the two does not play, this message has that person's thanks already, or they
    /// thanked the same player less than `ChatThanks.pause` ago. One statement: the
    /// primary key is what refuses a second thanks for a message. The count adds one
    /// because a statement does not see the row it has just written.
    func note(from: Int64, to: Int64, message: Int, at date: Date) async throws -> Noted? {
        guard from != to, let sql = db as? any SQLDatabase else { return nil }
        let pausedSince = date.addingTimeInterval(-ChatThanks.pause)
        return try await sql.raw("""
            WITH added AS (
                INSERT INTO chat_thanks (from_telegram_id, message_id, to_telegram_id, created_at)
                SELECT \(bind: from)::BIGINT, \(bind: message)::BIGINT, \(bind: to)::BIGINT, \(bind: date)::TIMESTAMPTZ
                WHERE EXISTS (SELECT 1 FROM chat_cards WHERE telegram_id = \(bind: from))
                  AND EXISTS (SELECT 1 FROM chat_cards WHERE telegram_id = \(bind: to))
                  AND NOT EXISTS (SELECT 1 FROM chat_thanks
                                  WHERE from_telegram_id = \(bind: from) AND to_telegram_id = \(bind: to)
                                    AND created_at > \(bind: pausedSince))
                ON CONFLICT DO NOTHING
                RETURNING to_telegram_id
            )
            SELECT COALESCE(c.nickname, '—') AS nickname,
                   (SELECT COUNT(*) FROM chat_thanks t WHERE t.to_telegram_id = added.to_telegram_id) + 1 AS count
            FROM added JOIN chat_cards c ON c.telegram_id = added.to_telegram_id
            """).first(decoding: Noted.self)
    }
}
