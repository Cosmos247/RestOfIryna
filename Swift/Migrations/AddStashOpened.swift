//
//  AddStashOpened.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 18.12.2026.
//
//  `exploration_state.stash_opened` (2026-12-18, `content/spec/spec-compass.md`
//  §2.5, amended): whether the walk OPENED the Compass's stash. Leaving its km
//  spends the Compass only then; a player who walks past without opening it
//  keeps the Compass and the stash. One nullable column, no row touched: nil
//  reads as «not opened», which is what every walk under way is.
//

import Fluent

struct AddStashOpened: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .field("stash_opened", .bool)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .deleteField("stash_opened")
            .update()
    }
}
