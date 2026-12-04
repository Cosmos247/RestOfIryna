//
//  CreateStarPayments.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 04.12.2026.
//
//  The ledger of zlatnyks bought for Telegram Stars (`spec-stars.md` §4.7) and
//  the balance a wipe carries over (§4.8). Two new tables, no row rewritten:
//  nothing has been sold for stars before them.
//
//  **Neither table is keyed by the player's UUID, and neither cascades with
//  the player.** A wipe deletes `users`; real money must not go with it. Each
//  row names the Telegram account instead, and both tables are in
//  `WipeForRebalance.preserved`.
//
//  `charge_id` is UNIQUE: Telegram's `telegram_payment_charge_id`, and the
//  ledger's guard against a payment update delivered twice (a restart between
//  the payment and the poll's next offset) — the insert that finds it already
//  there credits nothing (`StarShopService.credit`).
//

import Fluent

struct CreateStarPayments: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("star_payments")
            .id()
            .field("telegram_id", .int64, .required)
            .field("charge_id", .string, .required)
            .field("stars", .int, .required)
            .field("zlatnyks", .int, .required)
            .field("created_at", .datetime, .required)
            .field("refunded_at", .datetime)
            .unique(on: "charge_id")
            .create()

        // What a wipe carries over to a re-registered account: its unspent
        // zlatnyks, one row an account, claimed and deleted at registration's
        // end (`StarShopService.claimCarryover`).
        try await database.schema("zlatnyk_carryover")
            .field("telegram_id", .int64, .identifier(auto: false))
            .field("zlatnyks", .int, .required)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("zlatnyk_carryover").delete()
        try await database.schema("star_payments").delete()
    }
}
