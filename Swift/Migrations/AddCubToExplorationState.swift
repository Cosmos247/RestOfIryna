//
//  AddCubToExplorationState.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  Adds three nullable columns to `exploration_state` for the wolf cub on a walk
//  (`content/spec/event-christmas-2026.md` §4.1, §4.6):
//  - `cub_offer_km` — the km where the find's message («🐾 Забрати додому»)
//    stands open under the step;
//  - `cub_offer_message_id` — that message, so the next step can close it;
//  - `cub_chased` — the chase-off (once a walk): nil, the cub cannot chase in
//    the fight standing now; false, it can (stamped when the fight begins, for
//    the fight's synchronous keyboard); true, it has chased on this walk.
//
//  Nullable with no default: a walk in flight when this ships has no find open
//  and has chased nothing, which is exactly what nil says. No row is rewritten.
//

import Fluent

struct AddCubToExplorationState: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .field("cub_offer_km", .int)
            .field("cub_offer_message_id", .int)
            .field("cub_chased", .bool)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("exploration_state")
            .deleteField("cub_offer_km")
            .deleteField("cub_offer_message_id")
            .deleteField("cub_chased")
            .update()
    }
}
