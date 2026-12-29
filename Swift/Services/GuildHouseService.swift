//
//  GuildHouseService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The guild's house and its common table (`content/spec/spec-guild-house.md`
//  §4, §5): two heaps with one mechanic — any member adds, the last piece
//  finishes. The site raises the house by a level; the pot becomes portions.
//
//  Members act at the same moment, so everything that changes a guild runs under
//  a lock on its row (`locked`), reads what it needs inside, and writes by single
//  statements. Bot I/O stays in the controller.
//

import Fluent
import Foundation
import SQLKit

enum GuildHouseService {

    enum HouseError: Error { case notSQL, drainFailed(itemId: String), missingRow }

    // MARK: - The lock

    struct Locked: Sendable {
        let id: UUID
        let houseLevel: Int
        let treasury: Int
    }

    private struct GuildRow: Decodable { let house_level: Int; let treasury: Int }

    /// `body` with the guild's row held to the end of the transaction, so two
    /// members' taps run one after the other. Nil when the guild is gone.
    static func locked<T: Sendable>(
        _ guildId: UUID, on db: any Database,
        _ body: @escaping @Sendable (any Database, any SQLDatabase, Locked) async throws -> T
    ) async throws -> T? {
        try await db.transaction { tx in
            guard let sql = tx as? any SQLDatabase else { throw HouseError.notSQL }
            guard let row = try await sql.raw("SELECT house_level, treasury FROM guilds WHERE id = \(bind: guildId) FOR UPDATE")
                .first(decoding: GuildRow.self) else { return nil }
            return try await body(tx, sql, Locked(id: guildId, houseLevel: row.house_level, treasury: row.treasury))
        }
    }

    // MARK: - The heaps

    struct Line: Sendable {
        let itemId: String
        let have: Int
        let need: Int
        var missing: Int { max(0, need - have) }
    }

    /// The site of the next level and what lies there. Nil at the top of the
    /// ladder.
    struct Site: Sendable {
        let level: Int
        let lines: [Line]
        /// Everything is there: the leader or an officer raises the house (`raise`).
        var isGathered: Bool { GuildHeapMath.isFull(lines.map { ($0.have, $0.need) }) }
    }

    enum Finished: Sendable {
        case gathered(level: Int)
        case cooked(recipeId: String, portions: Int)
    }

    enum GiveResult: Sendable {
        case given(Int, finished: Finished?)
        /// None of it is missing any more, or the giver holds none.
        case nothing
        /// The heap is not there: the house grew, the pot was cooked or cancelled.
        case gone
        case notPermitted
    }

    static func site(of guild: Guild, on db: any Database) async throws -> Site? {
        guard let guildId = guild.id, let cost = GuildCatalog.costAbove(guild.houseLevel) else { return nil }
        return Site(level: guild.houseLevel + 1, lines: try await lines(of: .site, needs: needs(cost), guildId: guildId, on: db))
    }

    private static func needs(_ cost: GuildCostDTO) -> [(itemId: String, need: Int)] {
        cost.inputs.map { ($0.itemId, $0.quantity) } + [(GuildHeap.silverId, cost.silver)]
    }

    private static func needs(_ recipe: Recipe, portions: Int) -> [(itemId: String, need: Int)] {
        recipe.inputs.map { ($0.itemId, $0.quantity * portions) }
    }

    private static func lines(of heap: GuildHeap, needs: [(itemId: String, need: Int)], guildId: UUID,
                              on db: any Database) async throws -> [Line] {
        let rows = try await GuildHeapItem.query(on: db)
            .filter(\.$guild.$id == guildId).filter(\.$heap == heap.rawValue).all()
        let have = Dictionary(rows.map { ($0.itemId, $0.quantity) }, uniquingKeysWith: +)
        return needs.map { Line(itemId: $0.itemId, have: have[$0.itemId] ?? 0, need: $0.need) }
    }

    /// The open heap's lines inside the lock, nil when it is not open.
    private static func openLines(_ heap: GuildHeap, of guild: Locked, on tx: any Database) async throws -> [Line]? {
        switch heap {
        case .site:
            guard let cost = GuildCatalog.costAbove(guild.houseLevel) else { return nil }
            return try await lines(of: .site, needs: needs(cost), guildId: guild.id, on: tx)
        case .pot:
            guard let pot = try await GuildPot.query(on: tx).filter(\.$guild.$id == guild.id).first(), !pot.cooked,
                  let recipe = RecipeCatalog.find(pot.recipeId) else { return nil }
            return try await lines(of: .pot, needs: needs(recipe, portions: pot.portions), guildId: guild.id, on: tx)
        }
    }

    /// `quantity` of an item from the giver's bag and the wagon in town, no more
    /// than the heap lacks or the giver holds.
    static func give(_ itemId: String, quantity: Int, to heap: GuildHeap, by user: User,
                     on db: any Database) async throws -> GiveResult {
        guard let guildId = user.$guild.id, let userId = user.id, itemId != GuildHeap.silverId else { return .gone }
        let wagonInTown = try await WagonService.inTown(for: user, on: db)
        return try await locked(guildId, on: db) { tx, sql, guild -> GiveResult in
            guard let line = try await openLines(heap, of: guild, on: tx)?.first(where: { $0.itemId == itemId }) else { return .gone }
            let held = try await WagonService.townTotal(of: itemId, for: user, on: tx)
            let takes = GuildHeapMath.accepts(offered: quantity, held: held, have: line.have, need: line.need)
            guard takes > 0 else { return .nothing }
            guard try await WagonService.take(itemId, quantity: takes, from: user, wagonInTown: wagonInTown, on: tx) else {
                throw HouseError.drainFailed(itemId: itemId)
            }
            try await put(takes, of: itemId, on: heap, guildId: guildId, on: sql)
            if heap == .site {
                let worth = GuildHeapMath.worth(quantity: takes, unitPrice: TraderCatalog.find(itemId)?.buyPacketSilver)
                try await thank(userId, worth: worth, guildId: guildId, on: sql)
            }
            return .given(takes, finished: try await finish(heap, of: guild, on: tx, sql))
        } ?? .gone
    }

    /// Silver for the site: the giver's own, or the treasury's by the leader and
    /// the officers — nobody's gift, so it stands by no one in `guild_gifts`.
    static func giveSilver(_ amount: Int, fromTreasury: Bool, by user: User, on db: any Database) async throws -> GiveResult {
        guard let guildId = user.$guild.id, let userId = user.id else { return .gone }
        if fromTreasury, !(user.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member).canWithdrawVault { return .notPermitted }
        let done = try await locked(guildId, on: db) { tx, sql, guild -> (result: GiveResult, purse: Int?) in
            guard let line = try await openLines(.site, of: guild, on: tx)?.first(where: { $0.itemId == GuildHeap.silverId }) else {
                return (.gone, nil)
            }
            guard let row = try await User.find(userId, on: tx) else { throw HouseError.missingRow }
            let takes = GuildHeapMath.accepts(offered: amount, held: fromTreasury ? guild.treasury : row.silver,
                                              have: line.have, need: line.need)
            guard takes > 0 else { return (.nothing, nil) }
            if fromTreasury {
                try await sql.raw("UPDATE guilds SET treasury = treasury - \(bind: takes) WHERE id = \(bind: guildId)").run()
            } else {
                row.silver -= takes
                try await row.save(on: tx)
                try await thank(userId, worth: takes, guildId: guildId, on: sql)
            }
            try await put(takes, of: GuildHeap.silverId, on: .site, guildId: guildId, on: sql)
            return (.given(takes, finished: try await finish(.site, of: guild, on: tx, sql)), fromTreasury ? nil : row.silver)
        }
        if let purse = done?.purse {
            user.silver = purse
            try await user.saveAndCache(in: db)
        }
        return done?.result ?? .gone
    }

    private static func put(_ quantity: Int, of itemId: String, on heap: GuildHeap, guildId: UUID,
                            on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            INSERT INTO guild_heaps (id, guild_id, heap, item_id, quantity)
            VALUES (gen_random_uuid(), \(bind: guildId), \(bind: heap.rawValue), \(bind: itemId), \(bind: quantity))
            ON CONFLICT (guild_id, heap, item_id) DO UPDATE SET quantity = guild_heaps.quantity + EXCLUDED.quantity
            """).run()
    }

    /// What each member has given to the house, in silver's worth, over all its
    /// levels. **No screen reads it, on the owner's word** (2026-12-27): it is kept
    /// for a dispute, a reward or a board to come, and could not be counted later.
    private static func thank(_ userId: UUID, worth: Int, guildId: UUID, on sql: any SQLDatabase) async throws {
        try await sql.raw("""
            INSERT INTO guild_gifts (id, guild_id, user_id, worth)
            VALUES (gen_random_uuid(), \(bind: guildId), \(bind: userId), \(bind: worth))
            ON CONFLICT (guild_id, user_id) DO UPDATE SET worth = guild_gifts.worth + EXCLUDED.worth
            """).run()
    }

    /// The last piece: the site is gathered and waits for `raise`, or the pot is
    /// cooked. A full site takes nothing more, so it is gathered once.
    private static func finish(_ heap: GuildHeap, of guild: Locked, on tx: any Database, _ sql: any SQLDatabase) async throws -> Finished? {
        guard let lines = try await openLines(heap, of: guild, on: tx),
              GuildHeapMath.isFull(lines.map { ($0.have, $0.need) }) else { return nil }
        switch heap {
        case .site:
            return .gathered(level: guild.houseLevel + 1)
        case .pot:
            try await clear(.pot, guildId: guild.id, on: sql)
            guard let pot = try await GuildPot.query(on: tx).filter(\.$guild.$id == guild.id).first() else { return nil }
            try await sql.raw("UPDATE guild_pots SET cooked = TRUE, portions_left = portions WHERE guild_id = \(bind: guild.id)").run()
            return .cooked(recipeId: pot.recipeId, portions: pot.portions)
        }
    }

    enum RaiseResult: Sendable {
        case raised(level: Int)
        case notPermitted
        /// The house has grown already, or something is missing again.
        case stale
    }

    /// The house grows by a level and its site is bare again: a tap of the leader or
    /// an officer since 2026-12-29, the last gift itself before. `level` is what the
    /// button named, so the second tap of a double tap raises nothing.
    static func raise(to level: Int, by user: User, on db: any Database) async throws -> RaiseResult {
        guard let guildId = user.$guild.id else { return .stale }
        guard (user.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member).canManageMembers else { return .notPermitted }
        return try await locked(guildId, on: db) { tx, sql, guild -> RaiseResult in
            guard level == guild.houseLevel + 1, let lines = try await openLines(.site, of: guild, on: tx),
                  GuildHeapMath.isFull(lines.map { ($0.have, $0.need) }) else { return .stale }
            try await clear(.site, guildId: guildId, on: sql)
            try await sql.raw("UPDATE guilds SET house_level = house_level + 1 WHERE id = \(bind: guildId)").run()
            return .raised(level: level)
        } ?? .stale
    }

    private static func clear(_ heap: GuildHeap, guildId: UUID, on sql: any SQLDatabase) async throws {
        try await sql.raw("DELETE FROM guild_heaps WHERE guild_id = \(bind: guildId) AND heap = \(bind: heap.rawValue)").run()
    }

    // MARK: - The pot (§5)

    enum Pot: Sendable {
        case empty
        case filling(recipe: Recipe, portions: Int, lines: [Line])
        case ready(recipe: Recipe, left: Int, portions: Int)
    }

    static func pot(of guildId: UUID, on db: any Database) async throws -> Pot {
        guard let row = try await GuildPot.query(on: db).filter(\.$guild.$id == guildId).first(),
              let recipe = RecipeCatalog.find(row.recipeId) else { return .empty }
        if row.cooked { return .ready(recipe: recipe, left: row.portionsLeft, portions: row.portions) }
        return .filling(recipe: recipe, portions: row.portions,
                        lines: try await lines(of: .pot, needs: needs(recipe, portions: row.portions), guildId: guildId, on: db))
    }

    /// The dishes this player can put on the fire: their own kitchen's.
    static func dishes(for user: User, on db: any Database) async throws -> [Recipe] {
        let known = try await LearnedRecipe.allIds(for: user, on: db).union(RecipeCatalog.starterRecipeIds)
        return RecipeCatalog.recipes(in: .kitchen).filter { known.contains($0.id) }
    }

    enum StartResult: Sendable { case started, busy, gone, notLearned }

    static func start(_ recipe: Recipe, by user: User, on db: any Database) async throws -> StartResult {
        guard let guildId = user.$guild.id, recipe.category == .kitchen else { return .gone }
        guard try await LearnedRecipe.knows(recipe, for: user, on: db) else { return .notLearned }
        return try await locked(guildId, on: db) { tx, sql, guild -> StartResult in
            guard guild.houseLevel >= GuildCatalog.tableLevel else { return .gone }
            guard try await GuildPot.query(on: tx).filter(\.$guild.$id == guildId).count() == 0 else { return .busy }
            // A heap no pot owns could only be a leftover; the new pot starts bare.
            try await clear(.pot, guildId: guildId, on: sql)
            let portions = GuildCatalog.potPortions
            try await sql.raw("""
                INSERT INTO guild_pots (id, guild_id, recipe_id, portions, portions_left, cooked)
                VALUES (gen_random_uuid(), \(bind: guildId), \(bind: recipe.id), \(bind: portions), 0, FALSE)
                """).run()
            return .started
        } ?? .gone
    }

    enum CancelResult: Sendable { case cancelled, gone, notPermitted, noRoom(free: Int, need: Int) }

    /// The leader or an officer takes a filling pot off the fire; what is in it
    /// goes to the vault, whole or not at all.
    static func cancelPot(by user: User, on db: any Database) async throws -> CancelResult {
        guard let guildId = user.$guild.id else { return .gone }
        guard (user.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member).canManageMembers else { return .notPermitted }
        return try await locked(guildId, on: db) { tx, sql, guild -> CancelResult in
            guard let pot = try await GuildPot.query(on: tx).filter(\.$guild.$id == guildId).first(), !pot.cooked else { return .gone }
            let rows = try await GuildHeapItem.query(on: tx)
                .filter(\.$guild.$id == guildId).filter(\.$heap == GuildHeap.pot.rawValue).all()
            let units = rows.reduce(0) { $0 + $1.quantity }
            let free = GuildCatalog.house(at: guild.houseLevel).vaultUnitCap - (try await GuildVaultEntry.totalUnits(for: guildId, on: tx))
            guard units <= max(0, free) else { return .noRoom(free: max(0, free), need: units) }
            for row in rows { try await GuildVaultEntry.add(row.itemId, quantity: row.quantity, to: guildId, on: tx) }
            try await clear(.pot, guildId: guildId, on: sql)
            try await sql.raw("DELETE FROM guild_pots WHERE guild_id = \(bind: guildId)").run()
            return .cancelled
        } ?? .gone
    }

    enum LadleResult: Sendable {
        case ladled(recipe: Recipe)
        /// Neither the bag nor the wagon in town has room for one more unit.
        case noRoom(withWagon: Bool)
        /// The pot is empty, or another dish stands in it.
        case stale
    }

    /// One portion into the bag, as one unit of the dish — a tap a portion, as many
    /// as the player taps for (the owner, 2026-12-29). So the button counts nothing:
    /// two quick taps are two portions. It names the dish, and an old one finds
    /// another pot shut.
    static func ladle(_ recipeId: String, by user: User, on db: any Database) async throws -> LadleResult {
        guard let guildId = user.$guild.id, user.id != nil else { return .stale }
        let wagonInTown = try await WagonService.inTown(for: user, on: db)
        return try await locked(guildId, on: db) { tx, sql, _ -> LadleResult in
            guard let pot = try await GuildPot.query(on: tx).filter(\.$guild.$id == guildId).first(), pot.cooked, pot.recipeId == recipeId,
                  pot.portionsLeft > 0, let recipe = RecipeCatalog.find(recipeId) else { return .stale }
            let dish = recipe.output.itemId
            guard try await WagonService.plan(put: dish, quantity: 1, to: user, wagonInTown: wagonInTown, on: tx) != nil else {
                return .noRoom(withWagon: wagonInTown && WagonService.carries(dish))
            }
            if pot.portionsLeft == 1 {
                try await sql.raw("DELETE FROM guild_pots WHERE guild_id = \(bind: guildId)").run()
            } else {
                try await sql.raw("UPDATE guild_pots SET portions_left = portions_left - 1 WHERE guild_id = \(bind: guildId)").run()
            }
            _ = try await WagonService.put(dish, quantity: 1, to: user, wagonInTown: wagonInTown, on: tx)
            return .ladled(recipe: recipe)
        } ?? .stale
    }
}
