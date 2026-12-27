//
//  GuildHouse.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  The rows of a guild's house (`content/spec/spec-guild-house.md`): what lies in
//  its two heaps, who gave how much, the pot, and the week's work. They are
//  written by single SQL statements under the guild's own row lock
//  (`GuildHouseService.locked`): two members add at the same moment, and a save
//  of a stale row would lose one of them. The models are for reading.
//

import Fluent
import Foundation

/// One material lying in a heap. `heap` is `GuildHeap.rawValue`; the site's
/// silver is a row of its own, `GuildHeap.silverId`.
final public class GuildHeapItem: Model, @unchecked Sendable {
    public static let schema = "guild_heaps"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Field(key: "heap")
    public var heap: String
    @Field(key: "item_id")
    public var itemId: String
    @Field(key: "quantity")
    public var quantity: Int

    public init() {}
}

/// What a member has given to the site being built, in silver's worth
/// (`GuildHeapMath.worth`) — for «Найбільше доклали» alone.
final public class GuildGift: Model, @unchecked Sendable {
    public static let schema = "guild_gifts"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Parent(key: "user_id")
    public var user: User
    @Field(key: "worth")
    public var worth: Int

    public init() {}
}

/// The pot on the guild's fire; no row is an empty one. While it fills, its
/// food is the `pot` heap; cooked, only the portions are left.
final public class GuildPot: Model, @unchecked Sendable {
    public static let schema = "guild_pots"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Field(key: "recipe_id")
    public var recipeId: String
    @Field(key: "portions")
    public var portions: Int
    @Field(key: "portions_left")
    public var portionsLeft: Int
    @Field(key: "cooked")
    public var cooked: Bool

    public init() {}
}

/// How many members the guild had when the week's targets were set — at the
/// week's first deed, or the first look at the board.
final public class GuildWeekRow: Model, @unchecked Sendable {
    public static let schema = "guild_weeks"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Field(key: "week_stamp")
    public var weekStamp: String
    @Field(key: "members")
    public var members: Int

    public init() {}
}

/// One member's work on one task of one week.
final public class GuildWork: Model, @unchecked Sendable {
    public static let schema = "guild_work"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Field(key: "week_stamp")
    public var weekStamp: String
    /// `GuildTaskKind.rawValue`.
    @Field(key: "task")
    public var task: String
    @Parent(key: "user_id")
    public var user: User
    @Field(key: "amount")
    public var amount: Int
    @Field(key: "claimed")
    public var claimed: Bool

    public init() {}
}

/// The two heaps of the house.
public enum GuildHeap: String, Sendable, CaseIterable {
    case site
    case pot

    /// The site's silver among the item ids. No content item is called so.
    public static let silverId = "silver"

    /// One letter for a callback, which has 64 bytes.
    public var slug: String { self == .site ? "s" : "p" }
    public static func from(slug: String) -> GuildHeap? { allCases.first { $0.slug == slug } }
}
