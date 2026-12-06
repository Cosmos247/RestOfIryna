//
//  NameService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  Nicknames are unique (2026-12-06, the owner, `content/spec/spec-names.md`
//  §4): two names are one when `PlayerNameRules.uniqueKey` reads them the same —
//  case, the emoji at the ends, accents, spaces, joiners and Latin letters shaped
//  like Cyrillic ones make no new name. Registration asks before it saves a
//  nickname, `/rename` before it writes one, and the two lookups by nickname —
//  the guild's invite and the carols' search — find the player by the same key.
//
//  The key is stored (`users.nickname_key`, `AddNicknameKey`, later the same
//  day) under a UNIQUE index, so the database refuses the second of two
//  registrations that both read "free" — the check here is the polite answer,
//  the index the guarantee. A lookup reads the rows holding the key, plus the
//  few nicknames left WITHOUT one: a younger player who shared a key with an
//  older one before nicknames were unique (the wipe ends them).
//

import Fluent
import Foundation

enum NameService {

    /// The ids of every player whose nickname reads as `name`, oldest first.
    static func holders(of name: String, on db: any Database) async throws -> [UUID] {
        guard let key = PlayerNameRules.storedKey(name) else { return [] }
        let rows = try await User.query(on: db)
            .filter(\.$nickname != nil)
            .group(.or) { group in
                group.filter(\.$nicknameKey == key).filter(\.$nicknameKey == nil)
            }
            .field(\.$id).field(\.$nickname).field(\.$nicknameKey)
            .sort(\.$createdAt).sort(\.$id)   // the migration's order, ties included
            .all()
        return rows.compactMap { row in
            // A keyless row is read the way the key would have been.
            let rowKey = row.nicknameKey ?? PlayerNameRules.storedKey(row.nickname)
            return rowKey == key ? row.id : nil
        }
    }

    /// Whether another player — anyone but `userId` — already holds `name`.
    static func isTaken(_ name: String, except userId: UUID?, on db: any Database) async throws -> Bool {
        try await holders(of: name, on: db).contains { $0 != userId }
    }

    /// The player whose nickname reads as `name`, if any.
    static func player(named name: String, on db: any Database) async throws -> User? {
        guard let id = try await holders(of: name, on: db).first else { return nil }
        return try await User.find(id, on: db)
    }

    /// Whether `error` is the database refusing a nickname key another player
    /// holds — the index's answer to a race the check above lost. Broad on
    /// purpose: the Postgres driver reports every SQLSTATE 23xxx as a constraint
    /// failure, and the one a nickname save can meet is this index (its callers
    /// change nothing else). Not narrowed to the index's name until a live
    /// database has shown which error type carries it.
    static func isTakenByIndex(_ error: any Error) -> Bool {
        (error as? any DatabaseError)?.isConstraintFailure ?? false
    }
}
