//
//  Guild.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.06.2026.
//
//  Phase 7.1 — a player guild, founded and managed at the capital Guildhall.
//  Membership lives on the `User` row (`guild_id` + `guild_role`) so "what guild
//  am I in" is a single field read; the roster is a `User` query by `guild_id`.
//  This file is the guild record itself + read helpers. `GuildService` owns the
//  found / join / leave / kick / disband transactions.
//

import Fluent
import Foundation

final public class Guild: Model, @unchecked Sendable {
    public static let schema = "guilds"

    @ID(key: .id)
    public var id: UUID?

    /// Unique display name.
    @Field(key: "name")
    public var name: String

    /// Short tag shown as `[TAG]` next to the name.
    @Field(key: "tag")
    public var tag: String

    /// The emoji before the name, the founder's own pick, for good
    /// (`GuildEmblem`, `spec-guild-house.md` §12).
    @Field(key: "emblem")
    public var emblem: String

    /// What makes the emblem unique (`GuildEmblem.uniqueKey`), under a UNIQUE index.
    @OptionalField(key: "emblem_key")
    public var emblemKey: String?

    /// The founder / current leader. Exactly one per guild.
    @Parent(key: "leader_id")
    public var leader: User

    /// What makes the tag unique (`GuildTag.uniqueKey`), under a UNIQUE index:
    /// the index is the judge, a refused save is a taken tag. Nil without a tag.
    @OptionalField(key: "tag_key")
    public var tagKey: String?

    /// The house (2026-12-27, `spec-guild-house.md`): 1 from the founding on.
    /// Raised by `GuildHouseService` alone.
    @Field(key: "house_level")
    public var houseLevel: Int

    /// Shared silver pool (deposits + what the house is built from). Distinct from
    /// the item vault (`GuildVaultEntry`).
    @Field(key: "treasury")
    public var treasury: Int

    @OptionalField(key: "motto")
    public var motto: String?

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    public var updatedAt: Date?

    public init() {}

    public init(name: String, tag: String, emblem: String, leaderID: UUID, treasury: Int = 0, motto: String? = nil) {
        self.name = name
        self.tag = tag
        self.tagKey = tag.isEmpty ? nil : GuildTag.uniqueKey(tag)
        self.houseLevel = 1
        self.emblem = emblem
        self.emblemKey = GuildEmblem.uniqueKey(emblem)
        self.$leader.id = leaderID
        self.treasury = treasury
        self.motto = motto
    }
}

// MARK: - Read helpers

extension Guild {
    public static func find(id: UUID, on db: any Database) async throws -> Guild? {
        try await Guild.query(on: db).filter(\.$id, .equal, id).first()
    }

    /// Case-insensitive name lookup — used to reject duplicate names on found.
    /// The guild of exactly this name, case aside. The pattern is escaped
    /// (the review of 2026-12-06): a guild name may hold `_` now, and an
    /// unescaped one is ILIKE's any-one-character, so «A_b» found «Axb».
    public static func named(_ name: String, on db: any Database) async throws -> Guild? {
        try await Guild.query(on: db)
            .filter(\.$name, .custom("ILIKE"), likeEscaped(name))
            .first()
    }

    /// `text` as a literal ILIKE pattern: `\`, `%` and `_` escaped with the
    /// default escape character.
    static func likeEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    /// The tags of these guilds, for a page of players (a rating's rows).
    static func tags(of ids: Set<UUID>, on db: any Database) async throws -> [UUID: String] {
        guard !ids.isEmpty else { return [:] }
        return try await Guild.query(on: db).filter(\.$id ~~ Array(ids)).all()
            .reduce(into: [:]) { out, guild in if let id = guild.id { out[id] = guild.tag } }
    }

    /// The house as the content has it at this guild's level.
    var house: GuildLevelDTO { GuildCatalog.house(at: houseLevel) }

    /// Every guild, newest first — powers the browse/join list.
    public static func all(on db: any Database) async throws -> [Guild] {
        try await Guild.query(on: db).sort(\.$createdAt, .descending).all()
    }

    /// The roster — all users whose `guild_id` points here.
    public func members(on db: any Database) async throws -> [User] {
        guard let id else { return [] }
        return try await User.query(on: db).filter(\.$guild.$id, .equal, id).all()
    }

    public func memberCount(on db: any Database) async throws -> Int {
        guard let id else { return 0 }
        return try await User.query(on: db).filter(\.$guild.$id, .equal, id).count()
    }

    /// Current officer count — gates the house's `maxOfficers` on promotion.
    public func officerCount(on db: any Database) async throws -> Int {
        guard let id else { return 0 }
        return try await User.query(on: db)
            .filter(\.$guild.$id, .equal, id)
            .filter(\.$guildRole, .equal, GuildRole.officer.rawValue)
            .count()
    }
}
