//
//  DeathStashService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass's stash (2026-12-17, `content/spec/spec-compass.md`): the last
//  death's bag on the km where the player fell, and the Compass count that
//  finds it.
//
//  - `lay` is called by `InventoryEntry.wipeOnDeath` ALONE, inside its
//    transaction: the rows a death takes move here instead of being destroyed,
//    replacing whatever an older death left (§3.1).
//  - `take` / `takeAll` move rows back into the bag on the walk that found the
//    stash, each in ONE transaction, the fit asked of the bag's own writer
//    (`InventoryEntry.unitsThatFit`, then `add` carrying the row's state).
//  - `end` is the leaving of the km (§3.5): the stash goes with whatever is
//    left in it, and one Compass with it — one transaction.
//
//  The Compass count is `users.compasses`, deliberately NOT a field of `User`
//  (as `zlatnyks` is not): it moves only in single statements here.
//

import Fluent
import Foundation
import SQLKit

public enum DeathStashService {

    // MARK: - Reading

    public static func stash(for userId: UUID, on db: any Database) async throws -> DeathStash? {
        try await DeathStash.query(on: db).filter(\.$user.$id, .equal, userId).first()
    }

    public static func items(of stash: DeathStash, on db: any Database) async throws -> [DeathStashItem] {
        guard let id = stash.id else { return [] }
        return try await DeathStashItem.query(on: db).filter(\.$stash.$id, .equal, id).all()
    }

    /// The stash's rows as the plan sees them.
    public static func lines(_ items: [DeathStashItem]) -> [DeathStashPlan.Line] {
        items.compactMap { item in
            guard let id = item.id else { return nil }
            let stackable = ItemCatalog.find(item.itemId)?.stackable ?? true
            return DeathStashPlan.Line(id: id.uuidString, itemId: item.itemId, quantity: item.quantity, isGear: !stackable)
        }
    }

    // MARK: - The death

    /// A death's bag laid on its km (§3.1): the older stash goes, and every row
    /// the death took is copied with its `GearState`. Nothing when nothing was
    /// taken — an empty bag leaves the older stash as it was. Run inside the
    /// wipe's own transaction, before the rows are deleted.
    static func lay(_ rows: [InventoryEntry], km: Int, userId: UUID, on db: any Database) async throws {
        guard !rows.isEmpty else { return }
        if let old = try await stash(for: userId, on: db) {
            try await DeathStashItem.query(on: db).filter(\.$stash.$id, .equal, try old.requireID()).delete()
            try await old.delete(on: db)
        }
        let stash = DeathStash(userID: userId, km: km)
        try await stash.save(on: db)
        let stashId = try stash.requireID()
        for row in rows where row.quantity > 0 {
            try await DeathStashItem(stashID: stashId, from: row).save(on: db)
        }
    }

    // MARK: - The find

    public enum TakeResult: Sendable {
        /// Units of a row moved into the bag.
        case took(itemId: String, tier: Int, units: Int)
        /// The bag holds none of it; `free` places are left.
        case noRoom(free: Int)
        /// The row is no longer in the stash.
        case gone
    }

    /// One row of the list, as many units as fit (§3.4), in ONE transaction.
    public static func take(rowId: UUID, stashId: UUID, for user: User, on db: any Database) async throws -> TakeResult {
        try await db.transaction { tx in
            guard let row = try await DeathStashItem.find(rowId, on: tx), row.$stash.id == stashId, row.quantity > 0 else {
                return .gone
            }
            let units = try await InventoryEntry.unitsThatFit(row.itemId, upTo: row.quantity, for: user, on: tx)
            guard units > 0 else { return .noRoom(free: try await InventoryEntry.freeSlots(for: user, on: tx)) }
            try await move(row, units: units, to: user, on: tx)
            return .took(itemId: row.itemId, tier: row.tier, units: units)
        }
    }

    /// «📥 Взяти все, що влізе» (§3.4): the list's order, as many units of each
    /// row as the bag still holds, in ONE transaction. What it moved, by row.
    public static func takeAll(stashId: UUID, for user: User,
                               on db: any Database) async throws -> [(itemId: String, units: Int)] {
        try await db.transaction { tx in
            let rows = try await DeathStashItem.query(on: tx).filter(\.$stash.$id, .equal, stashId).all()
            let free: Int? = user.isDeveloper ? nil : try await InventoryEntry.freeSlots(for: user, on: tx)
            let byId = Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.id.map { ($0.uuidString, row) } })
            var moved: [(itemId: String, units: Int)] = []
            for step in DeathStashPlan.takeAll(lines(rows), free: free) {
                guard let row = byId[step.id] else { continue }
                // The writer's own check, asked again: the plan and the bag
                // cannot disagree, but a unit `add` refuses must not throw the tap.
                let units = try await InventoryEntry.unitsThatFit(row.itemId, upTo: step.take, for: user, on: tx)
                guard units > 0 else { continue }
                try await move(row, units: units, to: user, on: tx)
                moved.append((row.itemId, units))
            }
            return moved
        }
    }

    /// `units` of a stash row into the bag, carrying its state; the row shrinks
    /// or goes.
    private static func move(_ row: DeathStashItem, units: Int, to user: User, on db: any Database) async throws {
        try await InventoryEntry.add(row.itemId, quantity: units, to: user, on: db, carrying: row.gearState)
        if units >= row.quantity {
            try await row.delete(on: db)
        } else {
            row.quantity -= units
            try await row.save(on: db)
        }
    }

    // MARK: - Leaving the km

    public enum Leaving: Sendable, Equatable {
        /// The stash was opened: it ended with `left` units in it, and a Compass was spent.
        case ended(left: Int)
        /// Walked past unopened: the stash and the Compass both stay.
        case passed
        /// No stash was there to end.
        case nothing
    }

    /// The walk leaves the find's km (2026-12-18): `end` only for a stash the
    /// walk opened (`DeathStashPlan.spendsOnLeaving`), nothing at all otherwise.
    public static func leave(for userId: UUID, opened: Bool?, on db: any Database) async throws -> Leaving {
        guard DeathStashPlan.spendsOnLeaving(opened: opened) else { return .passed }
        guard let left = try await end(for: userId, on: db) else { return .nothing }
        return .ended(left: left)
    }

    /// The walk left the stash's km after the find (§3.5): the stash goes with
    /// what is left in it, and one Compass is spent — ONE transaction. Returns
    /// the units left behind, or nil when there was no stash to end.
    @discardableResult
    public static func end(for userId: UUID, on db: any Database) async throws -> Int? {
        try await db.transaction { tx in
            guard let stash = try await stash(for: userId, on: tx) else { return nil }
            let left = try await items(of: stash, on: tx).reduce(0) { $0 + $1.quantity }
            try await DeathStashItem.query(on: tx).filter(\.$stash.$id, .equal, try stash.requireID()).delete()
            try await stash.delete(on: tx)
            _ = try await CompassService.spendOne(of: userId, on: tx)
            return left
        }
    }
}

/// The Compasses a player holds — `users.compasses`, never a field of `User`.
public enum CompassService {

    /// What the database holds now — 0 for a missing row or a non-SQL driver.
    public static func count(of userId: UUID, on db: any Database) async throws -> Int {
        guard let sql = db as? any SQLDatabase else { return 0 }
        let row = try await sql.raw("SELECT compasses FROM users WHERE id = \(bind: userId)").first()
        return try row?.decode(column: "compasses", as: Int.self) ?? 0
    }

    /// One Compass spent, in one statement, only while one is held.
    @discardableResult
    static func spendOne(of userId: UUID, on db: any Database) async throws -> Bool {
        guard let sql = db as? any SQLDatabase else { return false }
        let row = try await sql.raw("""
            UPDATE users SET compasses = compasses - 1
            WHERE id = \(bind: userId) AND compasses > 0
            RETURNING compasses
            """).first()
        return row != nil
    }

    public enum BuyResult: Sendable {
        case bought(held: Int, balanceLeft: Int)
        case notEnough(have: Int, need: Int)
        /// The count is no longer the one the question saw: the second of a
        /// double tap, or a question left in chat. Nothing is spent.
        case stale
    }

    private enum Rollback: Error { case stale, short }

    /// Buy one Compass (§3.2), in ONE transaction: the count raised only from
    /// what the question saw (`seenHeld`), so a double tap buys one; the
    /// zlatnyks; the purchase log. A balance that does not cover it rolls the
    /// count back with it.
    public static func buy(item: TreasuryItemDTO, seenHeld: Int, for user: User,
                           on db: any Database) async throws -> BuyResult {
        let userId = try user.requireID()
        do {
            let outcome = try await db.transaction { tx -> (held: Int, left: Int) in
                guard let sql = tx as? any SQLDatabase,
                      let row = try await sql.raw("""
                          UPDATE users SET compasses = compasses + 1
                          WHERE id = \(bind: userId) AND compasses = \(bind: seenHeld)
                          RETURNING compasses
                          """).first() else { throw Rollback.stale }
                let held = try row.decode(column: "compasses", as: Int.self)
                guard let left = try await ZlatnykService.spend(item.price, from: userId, on: tx) else { throw Rollback.short }
                try await ZlatnykPurchase(userId: userId, telegramId: user.telegramId, nickname: user.nickname,
                                          itemId: item.id, price: item.price, detail: "compass → \(held) held",
                                          balanceAfter: left).save(on: tx)
                return (held, left)
            }
            appState?.logger.info("[TREASURY] compass by \(user.telegramId), 🟡 \(item.price); \(outcome.held) held")
            return .bought(held: outcome.held, balanceLeft: outcome.left)
        } catch Rollback.stale {
            return .stale
        } catch Rollback.short {
            let have = (try? await ZlatnykService.balance(of: userId, on: db)) ?? 0
            return .notEnough(have: have, need: item.price)
        }
    }
}
