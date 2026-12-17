//
//  AddHorseFastUntil.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  `horses.fast_until` (2026-12-17, `content/spec/spec-skakun.md` §3.2): until
//  when the hired horse is the Skakun — a mark on its one clock, written only
//  by a Skakun hire. One nullable column, no row touched: no horse that exists
//  was ever the Skakun, which is what nil says.
//

import Fluent

struct AddHorseFastUntil: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("horses")
            .field("fast_until", .datetime)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("horses")
            .deleteField("fast_until")
            .update()
    }
}
