//
//  TeachSmeltToWorkshopOwners.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  Since this build the workshop smelts only for who has learned it, and the
//  Master teaches it once the workshop stands (`content/spec/spec-master-smelts.md`
//  §8). Whoever stands at estate level 3 or above has been smelting at home all
//  along, so they count as taught — the owner's pick: nothing is taken away.
//
//  One statement, and a second run changes nothing: a row that is there stays.
//  Nobody can reach level 3 between the read and the write, because the bot is
//  not up yet. A fresh database has no accounts and gets no rows.
//
//  Verify the TABLE afterwards: `SELECT count(*) FROM learned_recipes WHERE
//  recipe_id = 'recipe.smelt_iron'` equals `SELECT count(*) FROM users WHERE
//  estate_level >= 3`, read before the first lesson is taken.
//

import Fluent
import Foundation
import SQLKit

struct TeachSmeltToWorkshopOwners: AsyncMigration {

    enum TeachError: Error, CustomStringConvertible {
        case notSQL(driver: String)
        var description: String {
            switch self {
            case .notSQL(let driver): return "TeachSmeltToWorkshopOwners needs a SQL database, got \(driver)"
            }
        }
    }

    private struct Row: Decodable { let user_id: UUID }

    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            // `throw`, not `return`: skipping would record it as done while the
            // workshops it exists for stand locked.
            guard let sql = tx as? any SQLDatabase else { throw TeachError.notSQL(driver: "\(type(of: tx))") }
            // Both literals on purpose: this is what the gate and the recipe were
            // on the day the lesson came, whatever the content says later.
            let taught = try await sql.raw("""
                INSERT INTO learned_recipes (id, user_id, recipe_id, learned_at)
                SELECT gen_random_uuid(), id, 'recipe.smelt_iron', now() FROM users WHERE estate_level >= 3
                ON CONFLICT (user_id, recipe_id) DO NOTHING
                RETURNING user_id
                """).all(decoding: Row.self)
            tx.logger.info("TeachSmeltToWorkshopOwners: \(taught.count) workshop owner(s) know the smelt")
        }
    }

    /// Nothing to undo: an older binary never asks for the row.
    func revert(on database: any Database) async throws {}
}
