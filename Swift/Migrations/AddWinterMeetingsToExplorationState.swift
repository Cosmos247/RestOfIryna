//
//  AddWinterMeetingsToExplorationState.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.12.2026.
//
//  Adds four nullable columns to `exploration_state` for winter's two meetings
//  on a walk (`content/spec/spec-winter-forest.md` §3.4–3.5):
//  - `winter_met` — the meetings this walk has met (each comes once a walk);
//  - `winter_offer` — the meeting whose message stands open under the step;
//  - `winter_offer_km` — the km it stands at;
//  - `winter_offer_message_id` — that message, so the next step can close it.
//
//  Nullable with no default: a walk in flight when this ships has met nothing
//  and has no meeting open, which is exactly what nil says. No row is rewritten.
//

import Fluent

struct AddWinterMeetingsToExplorationState: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .field("winter_met", .string)
            .field("winter_offer", .string)
            .field("winter_offer_km", .int)
            .field("winter_offer_message_id", .int)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .deleteField("winter_met")
            .deleteField("winter_offer")
            .deleteField("winter_offer_km")
            .deleteField("winter_offer_message_id")
            .update()
    }
}
