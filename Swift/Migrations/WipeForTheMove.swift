//
//  WipeForTheMove.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  The wipe before the Christmas event, on the move to `@artania_gamebot`
//  (Mon 14.12 at 20:00 Kyiv — `referrals.json` → `opensAt` is that moment; the
//  owner, 2026-12-06). It lived on a branch of its own until the move (the
//  owner's pick over a `.env` switch): like every migration it runs at the
//  first boot of a build that holds it, against whatever database that boot
//  reaches. **The move came 2026-12-15 19:58 onto a FRESH database** (a Hetzner
//  server), so there it found nothing to wipe and the three old balances were
//  carried by hand. **On `main` since 2026-12-16**: recorded in production and
//  in `artania_test`, a no-op on an empty database — and a WIPE of any
//  populated database that lacks it. Never point a build at the Pi's
//  `ArtaniaDB`, the old game's only copy.
//
//  ONE transaction, in this order:
//    1. every player's unspent zlatnyks — hand-credited or bought — into
//       `zlatnyk_carryover`, ADDED to a row already there (a purchase that
//       found no player row, `spec-stars.md` §4.6); `StarShopService
//       .claimCarryover` pays it back at the end of the next registration;
//    2. `TRUNCATE` of `WipeForRebalance.playerTables`;
//    3. the database asked which tables exist, and every one outside
//       `WipeForRebalance.preserved` must hold no row — or the whole thing
//       rolls back, the carry-over included, and the boot stops naming the
//       table. A wipe that copies the zlatnyks and then fails must not copy
//       them twice on the next boot, which is why this one, unlike Phase 11's,
//       is a transaction.
//
//  Kept: `allowed_users` (who may play), `star_payments` (the ledger),
//  `zlatnyk_carryover`, `referral_codes`, Fluent's own tables. **Never a hand
//  truncate in DBeaver instead** (the owner, 2026-12-04): it copies nothing.
//  On a fresh database it does nothing, in the same batch as the creates.
//

import Fluent
import Foundation
import Logging
import SQLKit

struct WipeForTheMove: AsyncMigration {
    enum WipeError: Error, CustomStringConvertible, LocalizedError {
        case notEmpty(table: String, rows: Int64)
        case notSQL(driver: String)

        var description: String {
            switch self {
            case .notEmpty(let table, let rows):
                return """
                WipeForTheMove: `\(table)` still holds \(rows) row(s) after the wipe — nothing was wiped and no \
                zlatnyk was carried (one transaction). Add it to `WipeForRebalance.playerTables` if it is player \
                state, or to `preserved` if it is not, and boot again.
                """
            case .notSQL(let driver):
                return "WipeForTheMove: `\(driver)` is not an SQL database — refusing rather than recording a wipe that did nothing."
            }
        }
        var errorDescription: String? { description }
    }

    private struct Count: Decodable { let n: Int64 }
    private struct Carried: Decodable { let players: Int64; let zlatnyks: Int64 }
    private struct Table: Decodable { let table_name: String }

    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            guard let sql = tx as? any SQLDatabase else {
                throw WipeError.notSQL(driver: "\(type(of: tx))")
            }
            let logger = tx.logger

            // 1. The zlatnyks, before anything is taken.
            // `sum` of a bigint is NUMERIC in Postgres: cast, or the decode fails
            // and the boot stops (the 12-06 rehearsal caught it).
            let carried = try await sql.raw("""
                SELECT count(*) AS players, coalesce(sum(zlatnyks), 0)::bigint AS zlatnyks
                FROM users WHERE zlatnyks > 0
                """).first(decoding: Carried.self)
            try await sql.raw("""
                INSERT INTO zlatnyk_carryover (telegram_id, zlatnyks)
                SELECT telegram_id, zlatnyks FROM users WHERE zlatnyks > 0
                ON CONFLICT (telegram_id) DO UPDATE SET zlatnyks = zlatnyk_carryover.zlatnyks + EXCLUDED.zlatnyks
                """).run()

            // Counted before, for the log: after the truncate there is nothing to count.
            var removed: [(String, Int64)] = []
            for table in WipeForRebalance.playerTables {
                let rows = try await count(table, on: sql)
                if rows > 0 { removed.append((table, rows)) }
            }

            // 2. One statement, so the order between the tables does not matter.
            try await sql.raw("TRUNCATE TABLE \(idents: WipeForRebalance.playerTables, joinedBy: ", ") CASCADE").run()

            // 3. The schema, not the list, is the judge of what is left.
            let tables = try await sql.raw("""
                SELECT table_name FROM information_schema.tables
                WHERE table_schema = current_schema() AND table_type = 'BASE TABLE'
                """).all(decoding: Table.self).map(\.table_name)
            for table in tables where !WipeForRebalance.preserved.contains(table) {
                let rows = try await count(table, on: sql)
                guard rows == 0 else { throw WipeError.notEmpty(table: table, rows: rows) }
            }

            let summary = removed.isEmpty ? "nothing" : removed.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
            logger.warning("""
                WipeForTheMove: removed \(summary); carried \(carried?.zlatnyks ?? 0) zlatnyk(s) of \
                \(carried?.players ?? 0) player(s) into zlatnyk_carryover
                """)
        }
    }

    func revert(on database: any Database) async throws {
        // Nothing here can be resurrected.
    }

    private func count(_ table: String, on sql: any SQLDatabase) async throws -> Int64 {
        try await sql.raw("SELECT count(*) AS n FROM \(ident: table)").first(decoding: Count.self)?.n ?? 0
    }
}
