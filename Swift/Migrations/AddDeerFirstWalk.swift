//
//  AddDeerFirstWalk.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  Adds `event_deer.first_walk_id` — the game day's first active walk that
//  looked for the deer (2026-12-06, the owner: «не в перший похід та 1 з 10
//  походів»). The deer is never out on that walk; on the others it is out on
//  `deer.walkChance` of them (`DeerMath.isOut`). Nullable, nothing backfilled:
//  the next read of a new game day clears it and the next walk sets it.
//

import Fluent

struct AddDeerFirstWalk: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("event_deer")
            .field("first_walk_id", .uuid)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("event_deer")
            .deleteField("first_walk_id")
            .update()
    }
}
