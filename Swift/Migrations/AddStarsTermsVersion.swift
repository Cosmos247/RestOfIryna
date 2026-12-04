//
//  AddStarsTermsVersion.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 04.12.2026.
//
//  Adds `users.stars_terms_version` — the version of the purchase terms the
//  player accepted with «✅ Погоджуюсь» (`spec-stars.md` §4.3). Nullable and
//  nothing backfilled: nobody has accepted them yet, and a player who has not
//  is asked before the first purchase.
//

import Fluent

struct AddStarsTermsVersion: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("users")
            .field("stars_terms_version", .int)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("users")
            .deleteField("stars_terms_version")
            .update()
    }
}
