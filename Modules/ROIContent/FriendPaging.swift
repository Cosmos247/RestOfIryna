//
//  FriendPaging.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 20.12.2026.
//
//  «👥 Запросити друзів» lists EVERY friend (2026-12-20, a player's ask: «було
//  б добре мати можливість побачити усіх друзів… Варіант «…і ще 3» — так
//  собі»; the owner's pick): twenty a page, the newest first, arrows under the
//  list naming the neighbouring page's range — «◀️ 1–20», «21–40 ▶️» — as the
//  guide's long lists do, never round from the last to the first. Pages are
//  counted from 1. Pure Foundation, pinned by tests.
//

import Foundation

public enum FriendPaging {

    /// Friends on one page — the owner's pick.
    public static let pageSize = 20

    /// How many pages `friends` fill; never 0.
    public static func pageCount(friends: Int) -> Int {
        max(1, (friends + pageSize - 1) / pageSize)
    }

    /// The page shown for a requested one: a button left in chat may name a
    /// page the list no longer has, or a nonsense number.
    public static func clamp(_ requested: Int, friends: Int) -> Int {
        min(max(1, requested), pageCount(friends: friends))
    }

    /// Friends before `page` — the query's OFFSET.
    public static func offset(ofPage page: Int) -> Int {
        (max(1, page) - 1) * pageSize
    }

    /// «21–40», or «41–45» for a last page that is not full; «41» for one friend.
    public static func range(ofPage page: Int, friends: Int) -> String {
        let first = offset(ofPage: page) + 1
        let last = min(friends, offset(ofPage: page) + pageSize)
        return first >= last ? "\(first)" : "\(first)–\(last)"
    }
}
