//
//  AddRegistrationNudge.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The stalled registration's one reminder (2026-12-16, the owner's picks after
//  the day's read, `RegistrationNudge`):
//  - `users.registration_step_at` — when the current registration step began,
//    written by `User.setRegistrationStep` with every move;
//  - `users.registration_nudged_at` — when the reminder went, written by the
//    watchman before its push, so it goes once.
//
//  Every account already standing in registration gets its creation as the
//  step's start (the owner: «Так, усім» — the 30 who stood there on 12-16 are
//  reminded after the deploy). A registered account keeps nil: it is owed
//  nothing. One transaction, so a throw leaves neither column half-filled.
//

import Fluent
import SQLKit

struct AddRegistrationNudge: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            try await tx.schema("users")
                .field("registration_step_at", .datetime)
                .field("registration_nudged_at", .datetime)
                .update()
            guard let sql = tx as? any SQLDatabase else { return }
            try await sql.raw("""
                UPDATE users SET registration_step_at = created_at
                 WHERE registration_step < \(literal: User.registrationDoneStep)
                """).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema("users")
            .deleteField("registration_step_at")
            .deleteField("registration_nudged_at")
            .update()
    }
}
