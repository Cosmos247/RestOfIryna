//
//  GiftCommand.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  The developer's gifts (2026-12-19, the owner's ask and picks):
//    /silver <amount> <nick>          — silver on the player's balance;
//    /give <count> <item id> <nick>   — an item onto the player's warehouse;
//    /items <word>                    — the item ids that match a word.
//  A nickname may hold spaces and digits, so the number comes first and the
//  nick is everything after it (after the id, for /give). Pure Foundation, so
//  the parsing is pinned by tests; the bot's side is `GiftScreen`.
//

import Foundation

public enum GiftCommand {

    /// The most one /silver may credit — a guard against a slipped finger
    /// the preview might not catch; the preview asks first anyway.
    public static let maxSilver = 1_000_000
    /// The most one /give may hand over; no warehouse holds more than 2,000.
    public static let maxCount = 2_000

    public struct Silver: Equatable, Sendable {
        public let amount: Int
        public let nick: String
    }

    public struct Give: Equatable, Sendable {
        public let count: Int
        public let itemId: String
        public let nick: String
    }

    /// What follows the command word: «/silver 500 Teren» → "500 Teren".
    /// «/silver@bot 500 Teren» drops the bot's name with the command.
    public static func arguments(of text: String) -> String {
        let parts = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        return parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
    }

    /// "500 Teren" → 500 for «Teren»; nil without a positive whole amount
    /// within `maxSilver` or without a nick.
    public static func silver(_ arguments: String) -> Silver? {
        let parts = arguments.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, let amount = Int(parts[0]), (1...maxSilver).contains(amount) else { return nil }
        let nick = String(parts[1]).trimmingCharacters(in: .whitespaces)
        return nick.isEmpty ? nil : Silver(amount: amount, nick: nick)
    }

    /// "3 food.hunters_stew Teren" → 3 of that id for «Teren»; nil without a
    /// positive whole count within `maxCount`, an id or a nick.
    public static func give(_ arguments: String) -> Give? {
        let parts = arguments.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count == 3, let count = Int(parts[0]), (1...maxCount).contains(count) else { return nil }
        let nick = String(parts[2]).trimmingCharacters(in: .whitespaces)
        return nick.isEmpty ? nil : Give(count: count, itemId: String(parts[1]), nick: nick)
    }
}
