//
//  AddWagonFastUntil.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  `wagons.fast_until` (2026-12-17, `content/spec/spec-brychka.md` §3.1): until
//  when the wagon is the Brychka — a mark on its one clock, written only by a
//  Brychka hire. One nullable column, no row touched: no wagon that exists was
//  ever the Brychka, which is what nil says.
//

import Fluent

struct AddWagonFastUntil: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("wagons")
            .field("fast_until", .datetime)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("wagons")
            .deleteField("fast_until")
            .update()
    }
}
