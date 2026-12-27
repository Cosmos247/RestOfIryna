//
//  GuildTaskService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The tasks of the week on the guild's board (`content/spec/spec-guild-house.md`
//  §6): three at once, common to the guild, counted from what the game counts
//  already. `record` is the one funnel; each hook sits beside the counter that
//  passes through its site.
//
//  A week is Monday noon to Monday noon (`GuildWeek`). A finished task stays open
//  to its end, so whoever has not done half still can, and the silver waits for
//  one more week.
//

import Fluent
import Foundation
import SQLKit

enum GuildTaskService {

    static func week(now: Date = Date()) -> String { GuildWeek.stamp(ofDay: GameDay.stamp(now)) ?? "" }

    static func secondsUntilNextWeek(now: Date = Date()) -> Int {
        GameDay.secondsUntilNextRollover(from: now) + GuildWeek.daysLeft(fromDay: GameDay.stamp(now)) * 86_400
    }

    // MARK: - Counting

    /// `amount` of a member's work toward this week's task. A no-op for a player
    /// with no guild and for a house without the board. The week's first deed
    /// also fixes its size: the members the guild has then.
    static func record(_ kind: GuildTaskKind, amount: Int = 1, for user: User, on db: any Database) async throws {
        guard amount > 0, let guildId = user.$guild.id, let userId = user.id,
              GuildCatalog.tasks.contains(where: { $0.kind == kind }) else { return }
        guard let sql = db as? any SQLDatabase else { throw GuildHouseService.HouseError.notSQL }
        let week = week()
        try await sql.raw("""
            WITH house AS (
                SELECT id FROM guilds WHERE id = \(bind: guildId) AND house_level >= \(bind: GuildCatalog.boardLevel)
            ), opened AS (
                INSERT INTO guild_weeks (id, guild_id, week_stamp, members)
                SELECT gen_random_uuid(), house.id, \(bind: week)::TEXT, (SELECT count(*) FROM users WHERE users.guild_id = house.id) FROM house
                ON CONFLICT (guild_id, week_stamp) DO NOTHING
            )
            INSERT INTO guild_work (id, guild_id, week_stamp, task, user_id, amount, claimed)
            SELECT gen_random_uuid(), house.id, \(bind: week)::TEXT, \(bind: kind.rawValue)::TEXT, \(bind: userId)::UUID, \(bind: amount)::BIGINT, FALSE FROM house
            ON CONFLICT (guild_id, week_stamp, task, user_id) DO UPDATE SET amount = guild_work.amount + EXCLUDED.amount
            """).run()
    }

    // MARK: - The board

    struct Task: Sendable {
        let kind: GuildTaskKind
        let math: GuildTaskMath
        let total: Int
        let mine: Int
        let isDone: Bool
        let claimed: Bool
        /// Finished, half done by this member, and not taken yet.
        let pays: Bool
    }

    struct Board: Sendable {
        let tasks: [Task]
        /// What this week's finished tasks and last week's still owe the viewer.
        let owed: Int
        let owedLastWeek: Int
    }

    static func board(guild: Guild, viewer: User, on db: any Database, now: Date = Date()) async throws -> Board {
        guard let guildId = guild.id, let userId = viewer.id else { return Board(tasks: [], owed: 0, owedLastWeek: 0) }
        let this = week(now: now)
        // The first look at a new week fixes its size too, or the targets on the
        // board would move with every member until somebody did something.
        if let sql = db as? any SQLDatabase {
            try await sql.raw("""
                INSERT INTO guild_weeks (id, guild_id, week_stamp, members)
                SELECT gen_random_uuid(), \(bind: guildId)::UUID, \(bind: this)::TEXT, (SELECT count(*) FROM users WHERE guild_id = \(bind: guildId))
                ON CONFLICT (guild_id, week_stamp) DO NOTHING
                """).run()
        }
        let tasks = try await tasks(of: guildId, week: this, userId: userId, on: db)
        let last = try await GuildWeek.previous(this).asyncMap { try await self.tasks(of: guildId, week: $0, userId: userId, on: db) } ?? []
        return Board(tasks: tasks, owed: tasks.filter(\.pays).count * GuildCatalog.taskSilver,
                     owedLastWeek: last.filter(\.pays).count * GuildCatalog.taskSilver)
    }

    /// Empty for a week nobody opened.
    private static func tasks(of guildId: UUID, week: String, userId: UUID, on db: any Database) async throws -> [Task] {
        guard let row = try await GuildWeekRow.query(on: db)
            .filter(\.$guild.$id == guildId).filter(\.$weekStamp == week).first() else { return [] }
        let work = try await GuildWork.query(on: db).filter(\.$guild.$id == guildId).filter(\.$weekStamp == week).all()
        return GuildCatalog.tasks.map { task in
            let rows = work.filter { $0.task == task.kind.rawValue }
            let math = GuildTaskMath(share: task.share, capShares: GuildCatalog.taskCapShares, members: row.members)
            let amounts = rows.map(\.amount)
            let own = rows.first { $0.$user.id == userId }
            let claimed = own?.claimed ?? false
            return Task(kind: task.kind, math: math, total: math.total(amounts), mine: own?.amount ?? 0,
                        isDone: math.isDone(amounts), claimed: claimed,
                        pays: !claimed && math.earns(mine: own?.amount ?? 0, all: amounts))
        }
    }

    // MARK: - The reward

    private struct ClaimedRow: Decodable { let id: UUID }

    /// Everything owed for this week and the last, once: the mark is set only
    /// where it is still unset, in the transaction that pays. Returns the silver.
    static func claim(for user: User, on db: any Database, now: Date = Date()) async throws -> Int {
        guard let guildId = user.$guild.id, let userId = user.id else { return 0 }
        let this = week(now: now)
        let paid = try await GuildHouseService.locked(guildId, on: db) { tx, sql, _ -> (silver: Int, purse: Int)? in
            var count = 0
            for week in [this, GuildWeek.previous(this)].compactMap({ $0 }) {
                for task in try await tasks(of: guildId, week: week, userId: userId, on: tx) where task.pays {
                    count += try await sql.raw("""
                        UPDATE guild_work SET claimed = TRUE
                        WHERE guild_id = \(bind: guildId) AND week_stamp = \(bind: week) AND task = \(bind: task.kind.rawValue)
                          AND user_id = \(bind: userId) AND NOT claimed
                        RETURNING id
                        """).all(decoding: ClaimedRow.self).count
                }
            }
            guard count > 0 else { return nil }
            guard let row = try await User.find(userId, on: tx) else { throw GuildHouseService.HouseError.missingRow }
            row.silver += count * GuildCatalog.taskSilver
            try await row.save(on: tx)
            return (count * GuildCatalog.taskSilver, row.silver)
        } ?? nil
        guard let paid else { return 0 }
        user.silver = paid.purse
        try await user.saveAndCache(in: db)
        return paid.silver
    }
}

private extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async throws -> T) async rethrows -> T? {
        guard let self else { return nil }
        return try await transform(self)
    }
}
