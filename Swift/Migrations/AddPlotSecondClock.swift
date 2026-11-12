//
//  AddPlotSecondClock.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 12.11.2026.
//
//  `plots.second_harvested_at` (2026-11-12, `spec-progression.md` §9.4): the
//  plot's second stream — the mine's ore — grows on a clock of its own, so a
//  harvest keeps its part-grown unit as it keeps the main stream's (the owner's
//  «Окремий годинник»). One nullable column, no rows touched: NULL follows
//  `last_harvested_at`, so every plot reads exactly as it did. A binary from
//  before it never selects the column, so it ignores it.
//
//  `PlantHazel`, registered earlier, inserts through the `Plot` model, and
//  Fluent's create on SQL names every field — this column included. It is safe
//  only because no database with players is missing `PlantHazel` (the Pi and
//  `roi_test` both ran it; a fresh database has nobody to plant for).
//

import Fluent

struct AddPlotSecondClock: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("plots")
            .field("second_harvested_at", .datetime)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("plots")
            .deleteField("second_harvested_at")
            .update()
    }
}
