//
//  DeathStashPlan.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass's stash, the pure half (2026-12-17, `content/spec/spec-compass.md`
//  §3.4): the order its list shows, how many units «📥 Взяти все, що влізе»
//  moves into a bag with so much room, and the list's buttons' data — so the
//  tests reach all three and the screen, the take and the parse cannot
//  disagree.
//
//  The room is the bag's own (`InventoryEntry.unitsThatFit`): units, one place
//  each, a developer's bag unbounded — the arithmetic the writer uses.
//

import Foundation

public enum DeathStashPlan {

    /// One stash row as the plan sees it. `id` names the row.
    public struct Line: Sendable, Equatable {
        public let id: String
        public let itemId: String
        public let quantity: Int
        /// A piece of gear — one row a unit, with its own wear.
        public let isGear: Bool

        public init(id: String, itemId: String, quantity: Int, isGear: Bool) {
            self.id = id
            self.itemId = itemId
            self.quantity = quantity
            self.isGear = isGear
        }
    }

    /// The list's order, which «Взяти все» walks too: gear first — a piece is
    /// what a full bag can least afford to leave — then the larger piles, then
    /// the item id, so two draws of one stash read alike.
    public static func ordered(_ lines: [Line]) -> [Line] {
        lines.sorted {
            if $0.isGear != $1.isGear { return $0.isGear }
            if $0.quantity != $1.quantity { return $0.quantity > $1.quantity }
            if $0.itemId != $1.itemId { return $0.itemId < $1.itemId }
            return $0.id < $1.id
        }
    }

    /// What «Взяти все, що влізе» moves: in the list's order, each line as many
    /// units as the room left still holds. `free` nil is a developer's bag —
    /// everything. Lines that get nothing are left out.
    public static func takeAll(_ lines: [Line], free: Int?) -> [(id: String, take: Int)] {
        var room = free
        var out: [(id: String, take: Int)] = []
        for line in ordered(lines) where line.quantity > 0 {
            let take = room.map { min($0, line.quantity) } ?? line.quantity
            guard take > 0 else { continue }
            out.append((line.id, take))
            room = room.map { $0 - take }
        }
        return out
    }

    // MARK: - Leaving the km

    /// Whether leaving the stash's km spends the Compass (2026-12-18, the owner's
    /// pick over spending on any find, on the first thing taken and on a «pass
    /// by» button): only when the stash was OPENED. Walked past unopened, the
    /// Compass and the stash both stay — the stash for a later walk.
    public static func spendsOnLeaving(opened: Bool?) -> Bool {
        opened == true
    }

    // MARK: - The buttons

    /// What a button of the find asks for.
    public enum Action: Sendable, Equatable {
        /// «🎒 Відкрити схованку».
        case open
        /// A line of the list: that row, as many units as fit.
        case take(rowId: String)
        /// «📥 Взяти все, що влізе».
        case takeAll
    }

    public static let prefix = "explore:stash:"

    /// The button's data: the km rides on every one, so a button from another
    /// km — another walk's — finds no stash there. A row id is a UUID: 55
    /// bytes with a two-digit km, under Telegram's 64.
    public static func data(_ action: Action, km: Int) -> String {
        switch action {
        case .open:               return "\(prefix)open:\(km)"
        case .take(let rowId):    return "\(prefix)t:\(km):\(rowId)"
        case .takeAll:            return "\(prefix)all:\(km)"
        }
    }

    /// The button read back; nil for anything else.
    public static func parse(_ data: String) -> (action: Action, km: Int)? {
        guard data.hasPrefix(prefix) else { return nil }
        let parts = data.dropFirst(prefix.count).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, let km = Int(parts[1]) else { return nil }
        switch (parts[0], parts.count) {
        case ("open", 2): return (.open, km)
        case ("all", 2):  return (.takeAll, km)
        case ("t", 3) where !parts[2].isEmpty: return (.take(rowId: parts[2]), km)
        default: return nil
        }
    }
}
