//
//  KeepSmeltJobsDone.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 14.11.2026.
//
//  2026-11-14, `king.md` §6.2.2 and §6.5: the Master's «Виплавка»
//  (`master.smelt`) stopped counting the forged ingot (target 1) and started
//  counting iron smelted from ore (target 2). A row's `progress` is a bare
//  number, so a job already DONE under the old ask — an ingot forged, 1/1,
//  announced as ready, not yet turned in — would read 1/2 after the restart.
//  Two such rows stood on the Pi when it was read. The owner: done stays done.
//
//  So every open `master.smelt` row that had reached the old target is set to
//  the new one. Nothing else is touched: a claimed row is history, an untaken
//  offer has nothing counted, and `ready_notified` already holds for these
//  rows, so the watchman does not announce them again.
//
//  It also clears `ready_notified` on every open «Ковальська руда»
//  (`master.ore`) row, whose ask moved from iron to ore the same day: one
//  announced ready under the iron would never be announced again (2026-11-22,
//  the owner's pick, added before the migration had run on the live game).
//
//  Idempotent by its own condition (`progress < target`), and still in one
//  transaction, as every migration that rewrites rows is. It refuses content
//  where «Виплавка» does not count `ironSmelted`: recorded against the wrong
//  content it would never run again. It asks only when an open row reached the
//  old target — a fresh database has none, and a later «Виплавка» must not stop
//  its boot.
//
//  Verify the TABLE afterwards: `SELECT progress, count(*) FROM quest_progress
//  WHERE quest_id = 'master.smelt' AND accepted AND NOT claimed GROUP BY 1`, and
//  `SELECT count(*) FROM quest_progress WHERE quest_id = 'master.ore' AND
//  accepted AND NOT claimed AND ready_notified` — 0 until the watchman's next
//  sweep finds the ore in someone's bag.
//

import Fluent
import Foundation
import SQLKit

struct KeepSmeltJobsDone: AsyncMigration {
    enum KeepError: Error, CustomStringConvertible {
        case notSQL(driver: String)
        case unexpectedJob

        var description: String {
            switch self {
            case .notSQL(let driver): return "KeepSmeltJobsDone: not an SQL database (\(driver))"
            case .unexpectedJob: return "KeepSmeltJobsDone: «master.smelt» does not count ironSmelted — boot with the 2026-11-14 quests.json"
            }
        }
    }

    /// The old ask: one ingot.
    static let oldTarget = 1

    func prepare(on database: any Database) async throws {
        try await database.transaction { tx in
            guard let sql = tx as? any SQLDatabase else {
                throw KeepError.notSQL(driver: "\(type(of: tx))")
            }
            struct Count: Decodable { let n: Int }
            // «Ковальська руда» asks ore where it asked iron (2026-11-14), and
            // nothing ever clears `ready_notified`: a row announced ready under
            // 8 🔩 would never be announced under 8 🟤. Cleared on every open row,
            // so the watchman asks again and tells the player once, when the ore
            // is really in the bag (2026-11-22, the owner's pick). Asks no
            // content, so it runs before the early return below.
            let ore = try await sql.raw("""
                SELECT count(*)::int AS n FROM quest_progress
                WHERE quest_id = 'master.ore' AND accepted AND NOT claimed AND ready_notified
                """).first(decoding: Count.self)?.n ?? 0
            try await sql.raw("""
                UPDATE quest_progress SET ready_notified = false
                WHERE quest_id = 'master.ore' AND accepted AND NOT claimed AND ready_notified
                """).run()
            tx.logger.info("KeepSmeltJobsDone: \(ore) open «Ковальська руда» row(s) to be announced again")
            // No open row that reached the old target — a fresh database, or
            // nobody mid-job — means nothing to keep, and the content check
            // below is about those rows: asked with none it would only stop a
            // later boot whose «Виплавка» has changed (the review of 2026-11-15).
            let open = try await sql.raw("""
                SELECT count(*)::int AS n FROM quest_progress
                WHERE quest_id = 'master.smelt' AND accepted AND NOT claimed
                  AND progress >= \(bind: Self.oldTarget)
                """).first(decoding: Count.self)?.n ?? 0
            guard open > 0 else {
                tx.logger.info("KeepSmeltJobsDone: no open «Виплавка» row at the old target, nothing to keep")
                return
            }
            guard let def = QuestCatalog.find("master.smelt"),
                  case .counter(.ironSmelted, let target) = def.objective,
                  target > Self.oldTarget else {
                throw KeepError.unexpectedJob
            }
            let before = try await sql.raw("""
                SELECT count(*)::int AS n FROM quest_progress
                WHERE quest_id = 'master.smelt' AND accepted AND NOT claimed
                  AND progress >= \(bind: Self.oldTarget) AND progress < \(bind: target)
                """).first(decoding: Count.self)?.n ?? 0
            try await sql.raw("""
                UPDATE quest_progress SET progress = \(bind: target)
                WHERE quest_id = 'master.smelt' AND accepted AND NOT claimed
                  AND progress >= \(bind: Self.oldTarget) AND progress < \(bind: target)
                """).run()
            tx.logger.info("KeepSmeltJobsDone: \(before) open «Виплавка» row(s) kept done at \(target)/\(target)")
        }
    }

    func revert(on database: any Database) async throws {
        // Nothing to restore: the rows were done under either ask.
    }
}
