//
//  ShiftDecreesPastInserts.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 14.11.2026.
//
//  2026-11-14, `king.md` §6: four decrees were INSERTED into the King's chain —
//  «Добра земля» (L6), «Отрута на ліки» (L9), «Повні засіки» (L14) and
//  «Взірцеве господарство» (L22) — and it grew from 39 to 43.
//
//  `KingProgress` stores a POSITION, so every player standing past an
//  insertion would find themselves on the decree before the one they held.
//  `ReseatDecreesById` is the wrong shape for an insertion: it seats a player
//  on the first decree of the new order they never had — the inserted one —
//  and then walks them through every decree after it once more, the events
//  redone and the states paid twice. The owner's call instead (§6.2.6): a
//  player past a new decree SKIPS it. So each row is re-seated on the decree it
//  holds, wherever that decree sits now (`KingChainReseat.positionKeepingDecree`):
//  - the counter stays — it was counting for the same decree;
//  - `ready_notified_index` is moved the same way, so a decree the watchman
//    announced is not announced a second time, and a stale marker keeps
//    pointing at the decree it named;
//  - a finished chain stays finished (39 → 43).
//
//  Two decrees kept their place but changed their ASK (§6.2), and for them the
//  counter and the marker would lie (the review of 2026-11-15):
//  - «Руки майстра» asked one thing crafted and now asks 5 iron smelted. A row
//    that met the old ask stays DONE (the owner, as for «Виплавка»): its counter
//    is set to the new target, so what was announced as ready is ready. Below
//    the old ask the counter is 0 and stays 0 — a craft is not a smelt.
//  - «Камінь і залізо» is a live read of the shelf (10 🔩 → 20 🪨 + 8 🟤), so
//    nothing can be kept done; its marker is let go, so meeting the new ask is
//    announced instead of swallowed by the old announcement.
//
//  Read off the Pi on 2026-11-14 (§6.5): old index 0–16 stay, 17–20 move +1
//  (2 rows), 21–28 +2 (8), 29–37 +3 (4), the finished row 39 → 43.
//
//  `oldOrder` is a fact about the chain as it stood before this commit, which
//  is why it is a literal. The new order is the chain loaded on this boot, and
//  the migration REFUSES to run against a chain that is not the old one with
//  decrees added: recorded against the wrong content it would never run again.
//  It asks only when there are rows to seat — a fresh database runs every
//  migration before anyone plays, and a later chain must not stop its boot.
//
//  Verify the TABLE afterwards: `SELECT decree_index, count(*) FROM
//  king_progress GROUP BY 1 ORDER BY 1` against the same query before the
//  restart.
//

import Fluent
import Foundation
import SQLKit

struct ShiftDecreesPastInserts: AsyncMigration {
    enum ShiftError: Error, CustomStringConvertible {
        case notSQL(driver: String)
        case unexpectedChain(String)

        var description: String {
            switch self {
            case .notSQL(let driver): return "ShiftDecreesPastInserts: not an SQL database (\(driver))"
            case .unexpectedChain(let why): return "ShiftDecreesPastInserts: \(why) — boot with the 2026-11-14 king.json"
            }
        }
    }

    /// The chain as it stood before 2026-11-14, position by position.
    static let oldOrder = [
        "king.step_out", "king.first_blood", "king.present_yourself", "king.honest_scales",
        "king.work_will_be_found", "king.deeper_in", "king.catch_by_weight", "king.forest_feeds",
        "king.worthy_steward", "king.own_home", "king.fire_in_the_hearth", "king.first_ground",
        "king.harvest", "king.while_youre_away", "king.stone_and_iron", "king.sharp_edge",
        "king.full_storeroom", "king.strength_of_a_steward", "king.second_step", "king.more_on_the_shoulders",
        "king.hands_of_a_master", "king.maturity", "king.tempered_steel", "king.third_step",
        "king.science_of_battle", "king.first_technique", "king.travelling_sack", "king.tempered_will",
        "king.fourth_step", "king.stewards_train", "king.the_lists", "king.forged_facets",
        "king.seasoned_steward", "king.fifth_step", "king.the_wildwood", "king.right_hand_of_the_crown",
        "king.sixth_step", "king.royal_steel", "king.pillar_of_the_crown"
    ]

    /// The two decrees whose ask changed in place, and the old ask's target.
    static let smeltDecree = "king.hands_of_a_master"
    static let oldSmeltTarget = 1
    static let stoneDecree = "king.stone_and_iron"

    private struct Row: Decodable {
        let id: UUID
        let decree_index: Int
        let ready_notified_index: Int?
        let counter: Int
    }

    func prepare(on database: any Database) async throws {
        let newOrder = KingCatalog.chain.map(\.id)
        // One transaction, because a shift is not idempotent: a row already moved
        // reads as an OLD position on a second pass and moves again. Fluent records
        // a migration only after `prepare` returns and wraps nothing itself.
        try await database.transaction { tx in
            guard let sql = tx as? any SQLDatabase else {
                throw ShiftError.notSQL(driver: "\(type(of: tx))")
            }
            let rows = try await sql.raw("SELECT id, decree_index, ready_notified_index, counter FROM king_progress")
                .all(decoding: Row.self)
            // A database with no player yet — a fresh one boots every migration in
            // one batch, before anyone has played — has nothing to seat. The check
            // below is about ROWS: asked of an empty table it would only stop a
            // later boot whose chain has moved on (the review of 2026-11-15).
            guard !rows.isEmpty else {
                tx.logger.info("ShiftDecreesPastInserts: no player rows, nothing to move")
                return
            }
            // The old chain, in its order, with decrees added and none taken away —
            // or this is not the change the literal above describes.
            let old = Set(Self.oldOrder)
            let kept = newOrder.filter(old.contains)
            guard kept == Self.oldOrder else {
                throw ShiftError.unexpectedChain("the loaded chain drops or reorders a decree of the old one")
            }
            guard newOrder.count > Self.oldOrder.count else {
                throw ShiftError.unexpectedChain("the loaded chain adds no decree (\(newOrder.count) of \(Self.oldOrder.count))")
            }
            guard let smeltTarget = KingCatalog.chain.first(where: { $0.id == Self.smeltDecree })?
                    .conditions.first(where: { $0.kind == .smeltIron })?.target else {
                throw ShiftError.unexpectedChain("«Руки майстра» does not ask for iron smelted")
            }
            var moved = 0
            for row in rows {
                let seat = KingChainReseat.positionKeepingDecree(row.decree_index,
                                                                 oldOrder: Self.oldOrder, newOrder: newOrder)
                var marker = row.ready_notified_index.map {
                    KingChainReseat.positionKeepingDecree($0, oldOrder: Self.oldOrder, newOrder: newOrder)
                }
                var counter = row.counter
                let held = Self.oldOrder.indices.contains(row.decree_index) ? Self.oldOrder[row.decree_index] : nil
                if held == Self.smeltDecree, counter >= Self.oldSmeltTarget {
                    counter = smeltTarget
                } else if held == Self.stoneDecree, marker == seat {
                    marker = nil
                }
                guard seat != row.decree_index || marker != row.ready_notified_index || counter != row.counter else { continue }
                try await sql.raw("""
                    UPDATE king_progress SET decree_index = \(bind: seat), ready_notified_index = \(bind: marker),
                        counter = \(bind: counter)
                    WHERE id = \(bind: row.id)
                    """).run()
                moved += 1
                let skipped = KingChainReseat.skipped(row.decree_index, oldOrder: Self.oldOrder, newOrder: newOrder)
                let kept = counter != row.counter ? ", «Руки майстра» kept done at \(counter)" : ""
                let freed = held == Self.stoneDecree && marker != row.ready_notified_index ? ", «Камінь і залізо» marker let go" : ""
                tx.logger.info("ShiftDecreesPastInserts: \(row.decree_index) → \(seat)\(skipped.isEmpty ? "" : ", skips \(skipped.joined(separator: ", "))")\(kept)\(freed)")
            }
            tx.logger.info("ShiftDecreesPastInserts: \(moved) of \(rows.count) player(s) moved")
        }
    }

    func revert(on database: any Database) async throws {
        // Nothing to restore: the old positions are not kept, and a revert of the
        // content would need its own migration in the other direction.
    }
}
