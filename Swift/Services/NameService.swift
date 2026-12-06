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
//  The key is computed in Swift, so a question reads every nickname: two
//  columns, a few thousand rows, asked at registration and by a typed lookup,
//  never on a tap's hot path. Today's table may hold two players under one key
//  (nothing enforced it before); the first found answers, and the wipe ends it.
//

import Fluent
import Foundation

enum NameService {

    /// The ids of every player whose nickname reads as `name`, oldest first.
    static func holders(of name: String, on db: any Database) async throws -> [UUID] {
        let key = PlayerNameRules.uniqueKey(name)
        guard !key.isEmpty else { return [] }
        let rows = try await User.query(on: db)
            .filter(\.$nickname != nil)
            .field(\.$id).field(\.$nickname)
            .sort(\.$createdAt)
            .all()
        return rows.compactMap { row in
            PlayerNameRules.uniqueKey(row.nickname ?? "") == key ? row.id : nil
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
}
