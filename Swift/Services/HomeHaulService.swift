//
//  HomeHaulService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  «📦 Викласти на склад» under a return's «Принесено:» (2026-12-19, a
//  player's ask; the owner's picks: exactly the list, on both returns — the
//  walk's door and the 🏕 report — and a death under Сонна настоянка, under
//  the label «📦 Викласти на склад»).
//
//  A return OFFERS its list in three steps, so a message that never arrives
//  takes nothing away (the audit, 2026-12-19): `offer` writes the new row
//  beside any older one (its id rides on the button); `settle`, once the
//  message is out, stamps its id and deletes every older offer of the player,
//  handing back their messages for their buttons to be taken away; `discard`
//  drops the new row when the send failed — the older offer and its button
//  stand. So a player holds ONE settled offer, the latest return's.
//
//  The tap (`put`) moves the list in one transaction with the row's delete —
//  `WarehouseService.deposit(listed:for:on:)`, which reads what the bag still
//  holds and the room left — so a second tap finds nothing to repeat. Where
//  the player stands is the caller's question (the warehouse is at the manor).
//

import Fluent
import Foundation

public enum HomeHaulService {

    /// Write `lines` as a new offer beside any older one; its id is the
    /// button's. Nil for an empty list — such a return carries no button and
    /// leaves the previous offer standing.
    public static func offer(_ lines: [HomeHaulMath.Line], text: String, for user: User,
                             on db: any Database) async throws -> UUID? {
        let lines = lines.filter { $0.quantity > 0 }
        guard let userId = user.id, !lines.isEmpty else { return nil }
        let row = HomeHaul(userID: userId, lines: lines, text: text)
        try await row.save(on: db)
        return try row.requireID()
    }

    /// The offer's message is out: stamp its id and delete every other offer
    /// of the player. Returns the messages whose buttons now act on nothing.
    public static func settle(_ id: UUID, messageId: Int, for user: User, on db: any Database) async throws -> [Int] {
        guard let userId = user.id else { return [] }
        return try await db.transaction { tx in
            try await HomeHaul.query(on: tx)
                .filter(\.$id, .equal, id)
                .set(\.$messageId, to: messageId)
                .update()
            let older = try await HomeHaul.query(on: tx)
                .filter(\.$user.$id, .equal, userId)
                .filter(\.$id, .notEqual, id)
                .all()
            let messages = older.compactMap(\.messageId)
            if !older.isEmpty {
                try await HomeHaul.query(on: tx).filter(\.$id ~~ older.compactMap(\.id)).delete()
            }
            return messages
        }
    }

    /// The offer's message never went out: drop the row, and the older offer
    /// keeps its button.
    public static func discard(_ id: UUID, on db: any Database) async throws {
        try await HomeHaul.query(on: db).filter(\.$id, .equal, id).delete()
    }

    public enum Outcome: Sendable {
        /// No such offer of this player's: a newer return replaced it, or a
        /// tap already moved it. Nothing moved.
        case stale
        /// Nothing listed is in the bag any more. The offer is closed.
        case nothingLeft
        /// Something listed is in the bag, and the warehouse has no room for
        /// any of it. The offer stands.
        case full(used: Int, cap: Int)
        /// Moved, and the offer closed — `partial` when the warehouse filled
        /// before the list ended (the rest stays in the bag). `text` is the
        /// message as it was sent, for the answer to edit.
        case stashed(moved: Int, partial: Bool, used: Int, cap: Int, text: String)
    }

    /// The tap: move the offer's list into the warehouse.
    public static func put(_ id: UUID, for user: User, on db: any Database) async throws -> Outcome {
        guard let userId = user.id else { return .stale }
        return try await db.transaction { tx in
            guard let row = try await HomeHaul.query(on: tx)
                .filter(\.$id, .equal, id)
                .filter(\.$user.$id, .equal, userId)
                .first() else { return .stale }
            guard let lines = row.lines else {
                try await row.delete(on: tx)
                return .stale
            }
            let result = try await WarehouseService.deposit(listed: lines, for: user, on: tx)
            if result.plan.moves.isEmpty {
                if result.plan.left.isEmpty {
                    try await row.delete(on: tx)
                    return .nothingLeft
                }
                return .full(used: result.used, cap: result.cap)
            }
            try await row.delete(on: tx)
            return .stashed(moved: result.plan.moved, partial: !result.plan.left.isEmpty,
                            used: result.used, cap: result.cap, text: row.text)
        }
    }
}
