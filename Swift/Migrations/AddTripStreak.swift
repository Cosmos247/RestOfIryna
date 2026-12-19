//
//  AddTripStreak.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  `exploration_state.trip_streak` (2026-12-19, the owner: no third trip in a
//  row): how many trips the active walk's last steps rolled straight, so the
//  next step can roll without one (`TripStreak`). One nullable column, no row
//  touched: nil reads as none, which is right for every walk under way — at
//  worst one of them may still meet a third root on the steps right after the
//  restart.
//

import Fluent

struct AddTripStreak: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .field("trip_streak", .int)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .deleteField("trip_streak")
            .update()
    }
}
