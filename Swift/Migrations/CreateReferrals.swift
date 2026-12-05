//
//  CreateReferrals.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 05.12.2026.
//
//  The invite-a-friend programme (`spec-referrals.md`): three new tables, no
//  row rewritten — nobody has invited anyone before them.
//
//  Keyed by Telegram account, never by the player row: a code must outlive a
//  wipe (links are already posted in chats), and an invitation names two
//  accounts, either of which may be between a wipe and a registration.
//    - `referral_codes` — one code an account, never wiped
//      (`WipeForRebalance.preserved`);
//    - `referrals` — who invited whom, one row per invited account, written at
//      its first contact only;
//    - `referral_rewards` — one row per side per milestone reached. Its UNIQUE
//      key is the milestone's marker: the watchman's INSERT … ON CONFLICT DO
//      NOTHING RETURNING both detects a milestone and records it, so a second
//      sweep finds nothing new. Claimed by setting `claimed_at`.
//  The last two are game state and go with the game at a wipe.
//

import Fluent

struct CreateReferrals: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema("referral_codes")
            .field("telegram_id", .int64, .identifier(auto: false))
            .field("code", .string, .required)
            .field("created_at", .datetime, .required)
            .unique(on: "code")
            .create()

        try await database.schema("referrals")
            .field("referred_telegram_id", .int64, .identifier(auto: false))
            .field("referrer_telegram_id", .int64, .required)
            .field("created_at", .datetime, .required)
            .create()

        try await database.schema("referral_rewards")
            .id()
            .field("telegram_id", .int64, .required)
            .field("referred_telegram_id", .int64, .required)
            .field("level", .int, .required)
            .field("side", .string, .required)
            .field("created_at", .datetime, .required)
            .field("claimed_at", .datetime)
            .unique(on: "referred_telegram_id", "level", "side")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema("referral_rewards").delete()
        try await database.schema("referrals").delete()
        try await database.schema("referral_codes").delete()
    }
}
