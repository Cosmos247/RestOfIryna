//
//  HomeHaulMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  «📦 Викласти на склад» under a return's «Принесено:» (2026-12-19, a
//  player's ask; the owner's picks): the button puts EXACTLY the list the
//  message printed into the warehouse — not every material, not every dish —
//  on both returns, the walk's door and the 🏕 report.
//
//  The arithmetic of one tap, in units like every store's: each listed item
//  moves as far as the bag still holds it (eaten, sold or thrown away since, it
//  is simply not there) and the warehouse has room, in the list's order, the
//  last line cut short where the room runs out. Pure Foundation, so it is
//  pinned by tests; `WarehouseService.deposit(listed:for:on:)` computes it from
//  its own reads inside the transaction that writes it — the plan and the
//  write are one arithmetic (`CLAUDE.md`: a fit check matches the writer).
//

import Foundation

public enum HomeHaulMath {

    /// One «Принесено» row: an item and the count the message printed.
    public struct Line: Codable, Sendable, Equatable {
        public let itemId: String
        public let quantity: Int

        public init(itemId: String, quantity: Int) {
            self.itemId = itemId
            self.quantity = quantity
        }
    }

    /// What one tap does.
    public struct Plan: Sendable, Equatable {
        /// The units that go to the warehouse now, line by line, in the list's order.
        public let moves: [Line]
        /// Still listed AND still in the bag, but the warehouse had no room for it.
        public let left: [Line]

        public var moved: Int { moves.reduce(0) { $0 + $1.quantity } }

        public init(moves: [Line], left: [Line]) {
            self.moves = moves
            self.left = left
        }
    }

    /// - Parameters:
    ///   - listed: the list as the message printed it.
    ///   - inBag: the units of each item the bag can give — unworn, and never a
    ///     ladder weapon (those stay with the player).
    ///   - room: the warehouse's free units, `cap − used`; below zero is none.
    public static func plan(listed: [Line], inBag: [String: Int], room: Int) -> Plan {
        var room = max(0, room)
        var bag = inBag
        var moves: [Line] = []
        var left: [Line] = []
        for line in listed where line.quantity > 0 {
            let available = min(line.quantity, max(0, bag[line.itemId, default: 0]))
            guard available > 0 else { continue }
            let move = min(available, room)
            room -= move
            bag[line.itemId, default: 0] -= move
            if move > 0 { moves.append(Line(itemId: line.itemId, quantity: move)) }
            if available > move { left.append(Line(itemId: line.itemId, quantity: available - move)) }
        }
        return Plan(moves: moves, left: left)
    }

    /// The list as the row stores it (`home_hauls.items`).
    public static func encode(_ lines: [Line]) -> String {
        guard let data = try? JSONEncoder().encode(lines) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Nil for a value this build cannot read — the tap then treats the offer
    /// as gone, never as an empty list moved.
    public static func decode(_ json: String) -> [Line]? {
        try? JSONDecoder().decode([Line].self, from: Data(json.utf8))
    }
}
