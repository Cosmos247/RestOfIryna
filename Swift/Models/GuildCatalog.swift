//
//  GuildCatalog.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.06.2026.
//
//  Façade over `content/data/guild.json` (Phase 3B — was eight Swift constants)
//  plus the role model for the capital Guildhall.
//
//  `GuildRole` deliberately does NOT move to data: it is a raw value persisted
//  in `User.guildRole` and a set of authorization predicates, so it is code that
//  the database schema depends on, not content a balance pass would edit.
//

import Foundation

public enum GuildCatalog {
    private static var file: GuildFileDTO { Catalogs.current.guild }

    /// The house at `level` (2026-12-27): its members, officers and vault. The
    /// fallback is for a compiler that cannot know the validator refuses an
    /// empty ladder.
    static func house(at level: Int) -> GuildLevelDTO {
        file.house(at: level) ?? GuildLevelDTO(memberCap: 1, maxOfficers: 0, vaultUnitCap: 1)
    }
    /// What the level above `level` is built of, nil at the top.
    static func costAbove(_ level: Int) -> GuildCostDTO? { file.costAbove(level) }

    /// The player level an invitation asks for.
    public static var joinLevelGate: Int { file.joinLevelGate }
    /// Letters in the tag beside a member's name.
    public static var tagLength: Int { file.tagLength }

    /// The house level the common table opens at, and the pot's portions.
    public static var tableLevel: Int { file.tableLevel }
    public static var potPortions: Int { file.potPortions }

    /// The board of tasks: its house level, the tasks in the file's order, what
    /// one member counts for at most, in shares, and what a finished task pays.
    public static var boardLevel: Int { file.boardLevel }
    static var tasks: [(kind: GuildTaskKind, share: Int)] { file.tasks.compactMap { task in task.kind.map { ($0, task.share) } } }
    public static var taskCapShares: Int { file.taskCapShares }
    public static var taskSilver: Int { file.taskSilver }

    /// Flat silver cost to found a guild — a silver sink, paid from the leader's
    /// balance and burned, NOT seeded into the guild treasury.
    public static var foundCost: Int { Catalogs.current.guild.foundCost }
    /// Minimum player level required to found a guild.
    public static var foundLevelGate: Int { Catalogs.current.guild.foundLevelGate }
    /// Default cosmetic emblem when the founder doesn't pick one.
    public static var defaultEmblem: String { Catalogs.current.guild.defaultEmblem }

    /// Guild-name validation bounds (mirrors the registration nickname rules).
    public static var nameMinLength: Int { Catalogs.current.guild.nameMinLength }
    public static var nameMaxLength: Int { Catalogs.current.guild.nameMaxLength }
}

/// A member's standing inside their guild. Stored as the raw value in
/// `User.guildRole`; nil whenever the player isn't in a guild.
public enum GuildRole: String, Sendable, CaseIterable {
    case leader
    case officer
    case member

    /// Leader + officers may invite, kick lower ranks, and withdraw from the vault.
    public var canManageMembers: Bool { self == .leader || self == .officer }
    /// Withdraw permission mirrors management (user rule: only leader + deputies).
    public var canWithdrawVault: Bool { self == .leader || self == .officer }
}
