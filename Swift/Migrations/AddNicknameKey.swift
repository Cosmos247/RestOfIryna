//
//  AddNicknameKey.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  Adds `users.nickname_key` — `PlayerNameRules.uniqueKey` of the nickname —
//  under a UNIQUE index (2026-12-06, the owner, `spec-names.md` §4). Nicknames
//  were unique by a check in code alone (`NameService`), so two registrations in
//  the same instant could both read "free" and both save; the index makes the
//  database the judge, and the second save fails as a taken name.
//
//  The column is filled for the players already there, oldest first
//  (`PlayerNameRules.keyHolders`): two who share a key from before nicknames
//  were unique leave the younger without one, so the index can stand on any
//  table — the Pi's before the wipe, an empty one after it, another bot's. The
//  younger keeps the name; a lookup by it finds the older, as it did before.
//
//  Only `id`, `nickname` and `created_at` are read, by SQL: a migration never
//  decodes whole `User`s (a later column would not exist yet on a fresh boot).
//  One transaction, as every migration that rewrites rows: Postgres DDL is
//  transactional, so a throw halfway leaves no column and nothing recorded.
//
//  **If what `uniqueKey` reads ever changes, the stored keys go stale**: the
//  change ships with a migration that recomputes the column the same way.
//

import Fluent
import Foundation
import SQLKit

struct AddNicknameKey: AsyncMigration {
    enum KeyError: Error, CustomStringConvertible {
        case notSQL(driver: String)
        var description: String {
            switch self {
            case .notSQL(let driver): return "AddNicknameKey: not an SQL database (\(driver))"
            }
        }
    }

    private struct Row: Decodable {
        let id: UUID
        let nickname: String
    }

    static let indexName = "users_nickname_key_unique"

    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            guard let sql = tx as? any SQLDatabase else {
                throw KeyError.notSQL(driver: "\(type(of: tx))")
            }
            try await sql.raw("ALTER TABLE users ADD COLUMN nickname_key TEXT").run()

            let rows = try await sql.raw("""
                SELECT id, nickname FROM users
                WHERE nickname IS NOT NULL
                ORDER BY created_at ASC NULLS LAST, id ASC
                """).all(decoding: Row.self)
            let held = PlayerNameRules.keyHolders(rows.map { (id: $0.id, nickname: $0.nickname) })
            for (id, key) in held {
                try await sql.raw("UPDATE users SET nickname_key = \(bind: key) WHERE id = \(bind: id)").run()
            }
            let keyless = rows.count - held.count
            if keyless > 0 {
                tx.logger.warning("AddNicknameKey: \(keyless) nickname(s) share a key with an older player — left without one")
            }
            tx.logger.info("AddNicknameKey: \(held.count) key(s) written")

            try await sql.raw("CREATE UNIQUE INDEX \(ident: Self.indexName) ON users (nickname_key)").run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.transaction { tx in
            guard let sql = tx as? any SQLDatabase else {
                throw KeyError.notSQL(driver: "\(type(of: tx))")
            }
            try await sql.raw("DROP INDEX IF EXISTS \(ident: Self.indexName)").run()
            try await sql.raw("ALTER TABLE users DROP COLUMN IF EXISTS nickname_key").run()
        }
    }
}
