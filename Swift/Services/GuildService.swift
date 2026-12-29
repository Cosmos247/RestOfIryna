//
//  GuildService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.06.2026.
//
//  Phase 7.1 — the database side of guilds. Membership lives on the `User` row
//  (`guild_id` + `guild_role`), so these mutate both the `Guild` record and the
//  affected users. Bot I/O stays in the controller.
//
//  Since the house (2026-12-27, `spec-guild-house.md`) whatever two members can
//  change at once — the places, the vault, the treasury, the leader — runs under
//  the guild's row lock (`GuildHouseService.locked`), and another member's row is
//  changed through their live session (`live`). The house, the pot and the tasks
//  are `GuildHouseService` and `GuildTaskService`.
//

import Fluent
import Foundation

public enum GuildService {

    /// The member's session object when one is cached, the row otherwise:
    /// `saveAndCache` installs what it saved as the session, and a copy read
    /// from the table would undo the player's last tap.
    static func live(_ row: User) async -> User { await sessionCache.peek(telegramId: row.telegramId) ?? row }

    // MARK: - Found

    public enum FoundResult: Sendable {
        case success(guildId: UUID, name: String, tag: String)
        case alreadyInGuild
        case levelTooLow(need: Int)
        case notEnoughSilver(have: Int, need: Int)
        case nameTaken
        case tagTaken
        case emblemTaken
    }

    /// Found a new guild led by `user`. Charges `GuildCatalog.foundCost` (burned,
    /// not seeded into the treasury), creates the `Guild`, and stamps the leader's
    /// membership. The name is assumed pre-trimmed/validated by the caller, the
    /// tag and the emblem read by `GuildTag` and `GuildEmblem`; all three are unique,
    /// and the indexes are the judge when two founders send one at the same moment.
    public static func found(name: String, tag: String, emblem: String, for user: User, on db: any Database) async throws -> FoundResult {
        guard user.$guild.id == nil else { return .alreadyInGuild }
        guard let userId = user.id else { return .alreadyInGuild }
        if user.level < GuildCatalog.foundLevelGate {
            return .levelTooLow(need: GuildCatalog.foundLevelGate)
        }
        if user.silver < GuildCatalog.foundCost {
            return .notEnoughSilver(have: user.silver, need: GuildCatalog.foundCost)
        }
        if try await Guild.named(name, on: db) != nil {
            return .nameTaken
        }

        if try await tagIsTaken(tag, on: db) { return .tagTaken }
        if try await emblemIsTaken(emblem, on: db) { return .emblemTaken }

        let guild = Guild(name: name, tag: tag, emblem: emblem, leaderID: userId)
        do {
            try await guild.save(on: db)
        } catch {
            guard NameService.isTakenByIndex(error) else { throw error }
            if try await Guild.named(name, on: db) != nil { return .nameTaken }
            return try await tagIsTaken(tag, on: db) ? .tagTaken : .emblemTaken
        }
        guard let guildId = guild.id else { return .alreadyInGuild }

        user.silver -= GuildCatalog.foundCost
        user.$guild.id = guildId
        user.guildRole = GuildRole.leader.rawValue
        try await user.saveAndCache(in: db)
        try await GuildRequestService.clear(for: userId, on: db)

        return .success(guildId: guildId, name: name, tag: tag)
    }

    static func tagIsTaken(_ tag: String, except guildId: UUID? = nil, on db: any Database) async throws -> Bool {
        let holder = try await Guild.query(on: db).filter(\.$tagKey == GuildTag.uniqueKey(tag)).first()
        return holder != nil && holder?.id != guildId
    }

    static func emblemIsTaken(_ emblem: String, except guildId: UUID? = nil, on db: any Database) async throws -> Bool {
        let holder = try await Guild.query(on: db).filter(\.$emblemKey == GuildEmblem.uniqueKey(emblem)).first()
        return holder != nil && holder?.id != guildId
    }

    // MARK: - Leave

    public enum LeaveResult: Sendable {
        case left(guildName: String)
        case notInGuild
        case leaderMustDisband
    }

    /// A non-leader leaves their guild. The leader can't simply leave — they hand
    /// the guild over first (`handOver`), or disband it.
    public static func leave(user: User, on db: any Database) async throws -> LeaveResult {
        guard let guildId = user.$guild.id else { return .notInGuild }
        if user.guildRole == GuildRole.leader.rawValue { return .leaderMustDisband }

        let name = (try await Guild.find(id: guildId, on: db))?.name ?? "—"
        user.$guild.id = nil
        user.guildRole = nil
        try await user.saveAndCache(in: db)
        return .left(guildName: name)
    }

    // MARK: - Disband

    public enum DisbandResult: Sendable {
        case disbanded(guildName: String, memberCount: Int)
        case notInGuild
        case notLeader
    }

    /// The leader dissolves the guild: every member's membership is cleared, then
    /// the guild row is deleted (cascading its invites + vault rows away).
    public static func disband(user: User, on db: any Database) async throws -> DisbandResult {
        guard let guildId = user.$guild.id else { return .notInGuild }
        if user.guildRole != GuildRole.leader.rawValue { return .notLeader }
        guard let guild = try await Guild.find(id: guildId, on: db) else {
            // Row already gone — just clear the stale membership.
            user.$guild.id = nil
            user.guildRole = nil
            try await user.saveAndCache(in: db)
            return .notInGuild
        }

        let members = try await guild.members(on: db)
        for row in members {
            let member = await live(row)
            member.$guild.id = nil
            member.guildRole = nil
            try await member.saveAndCache(in: db)
        }
        try await guild.delete(on: db)
        return .disbanded(guildName: guild.name, memberCount: members.count)
    }

    // MARK: - Invite

    public enum InviteResult: Sendable {
        case invited(inviteeTelegramId: Int64, inviteeLocale: String, inviteeNick: String, guildName: String, guildTag: String, guildEmblem: String, inviterNick: String)
        case notPermitted
        case notInGuild
        case targetNotFound
        case targetSelf
        case targetInGuild
        case targetLevelTooLow(need: Int)
        case guildFull(cap: Int)
        case alreadyInvited
    }

    /// A leader/officer invites the player identified by `targetIdentifier`
    /// (a nickname or @username, case-insensitive). Writes a `GuildInvite`; the
    /// controller pushes the notice. The target accepts later from the Guildhall.
    public static func invite(targetIdentifier: String, by actor: User, on db: any Database) async throws -> InviteResult {
        guard let guildId = actor.$guild.id, let actorId = actor.id else { return .notInGuild }
        let actorRole = actor.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard actorRole.canManageMembers else { return .notPermitted }
        guard let guild = try await Guild.find(id: guildId, on: db) else { return .notInGuild }
        guard let target = try await findTarget(targetIdentifier, on: db), let targetId = target.id else { return .targetNotFound }
        if targetId == actorId { return .targetSelf }
        if target.$guild.id != nil { return .targetInGuild }
        if target.level < GuildCatalog.joinLevelGate { return .targetLevelTooLow(need: GuildCatalog.joinLevelGate) }
        if try await guild.memberCount(on: db) >= guild.house.memberCap { return .guildFull(cap: guild.house.memberCap) }
        if try await GuildInvite.exists(guildID: guildId, inviteeID: targetId, on: db) { return .alreadyInvited }

        try await GuildInvite(guildID: guildId, inviteeID: targetId, inviterID: actorId).save(on: db)
        return .invited(
            inviteeTelegramId: target.telegramId, inviteeLocale: target.locale, inviteeNick: target.nickname ?? "—",
            guildName: guild.name, guildTag: guild.tag, guildEmblem: guild.emblem, inviterNick: actor.nickname ?? "—"
        )
    }

    /// Resolve a target by @username first (more unique), then nickname — by
    /// the key that makes nicknames unique (2026-12-06, `NameService`): «вовк»,
    /// «Вовк 🐺» and «Дар’я» typed find «Вовк» and «Дар'я».
    static func findTarget(_ identifier: String, on db: any Database) async throws -> User? {
        let id = identifier.hasPrefix("@") ? String(identifier.dropFirst()) : identifier
        guard !id.isEmpty else { return nil }
        // Escaped (the review of 2026-12-06): a Telegram username holds `_`, and
        // so may a nickname now — unescaped it was a wildcard, and «Dark_Knight»
        // invited whoever's username matched «Dark?Knight».
        if let byName = try await User.query(on: db).filter(\.$userName, .custom("ILIKE"), Guild.likeEscaped(id)).first() {
            return byName
        }
        return try await NameService.player(named: id, on: db)
    }

    // MARK: - A place in the guild

    enum Seat: Sendable {
        case seated
        /// The player stands in a guild already.
        case taken
        case full(cap: Int)
        /// The guild is not there any more, or the request being answered is not.
        case gone
    }

    /// The one way into a guild, for an invitation and a request alike. The last
    /// place is counted under the guild's lock, and the player's own ROW says whether
    /// they are free: two guilds may take one player at the same moment, each under
    /// its own lock. Their invitations and their request go with it.
    static func seat(_ user: User, in guildId: UUID, answering requestId: UUID? = nil, on db: any Database) async throws -> Seat {
        guard let userId = user.id else { return .gone }
        let seat = try await GuildHouseService.locked(guildId, on: db) { tx, sql, locked -> Seat in
            if let requestId, try await GuildRequest.query(on: tx).filter(\.$id == requestId).count() == 0 { return .gone }
            let cap = GuildCatalog.house(at: locked.houseLevel).memberCap
            guard try await User.query(on: tx).filter(\.$guild.$id == guildId).count() < cap else { return .full(cap: cap) }
            let free = try await sql.raw("""
                UPDATE users SET guild_id = \(bind: guildId), guild_role = \(bind: GuildRole.member.rawValue)
                WHERE id = \(bind: userId) AND guild_id IS NULL RETURNING id
                """).first() != nil
            guard free else { return .taken }
            try await GuildInvite.clearAll(forInvitee: userId, on: tx)
            try await GuildRequestService.clear(for: userId, on: tx)
            return .seated
        } ?? .gone
        guard case .seated = seat else { return seat }
        // The row is written; the live session learns of it.
        user.$guild.id = guildId
        user.guildRole = GuildRole.member.rawValue
        try await user.saveAndCache(in: db)
        return .seated
    }

    // MARK: - Accept / decline invite

    public enum AcceptResult: Sendable {
        case joined(guildName: String, guildTag: String)
        case inviteGone
        case alreadyInGuild
        case levelTooLow(need: Int)
        case guildFull(cap: Int)
    }

    public static func acceptInvite(inviteId: UUID, user: User, on db: any Database) async throws -> AcceptResult {
        guard user.$guild.id == nil, let userId = user.id else { return .alreadyInGuild }
        guard let invite = try await GuildInvite.find(id: inviteId, on: db), invite.$invitee.id == userId else { return .inviteGone }
        let guildId = invite.$guild.id
        guard let guild = try await Guild.find(id: guildId, on: db) else {
            try await invite.delete(on: db)
            return .inviteGone
        }
        // An invitation sent before the gate, or to a character a wipe took.
        if user.level < GuildCatalog.joinLevelGate { return .levelTooLow(need: GuildCatalog.joinLevelGate) }

        switch try await seat(user, in: guildId, on: db) {
        case .seated:        break
        case .taken:         return .alreadyInGuild
        case .full(let cap): return .guildFull(cap: cap)
        case .gone:          return .inviteGone
        }
        return .joined(guildName: guild.name, guildTag: guild.tag)
    }

    public static func declineInvite(inviteId: UUID, user: User, on db: any Database) async throws {
        guard let userId = user.id else { return }
        if let invite = try await GuildInvite.find(id: inviteId, on: db), invite.$invitee.id == userId {
            try await invite.delete(on: db)
        }
    }

    // MARK: - Kick

    public enum KickResult: Sendable {
        case kicked(nick: String, telegramId: Int64, locale: String, guildName: String)
        case notPermitted
        case targetNotInGuild
        case cannotKickRank
    }

    /// Leader kicks officers + members; officers kick members only; nobody kicks
    /// the leader or themselves.
    public static func kick(targetUserId: UUID, by actor: User, on db: any Database) async throws -> KickResult {
        guard let guildId = actor.$guild.id, let actorId = actor.id else { return .notPermitted }
        let actorRole = actor.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard actorRole.canManageMembers else { return .notPermitted }
        if targetUserId == actorId { return .cannotKickRank }
        guard let row = try await User.find(targetUserId, on: db), row.$guild.id == guildId else { return .targetNotInGuild }
        let target = await live(row)

        let targetRole = target.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        if targetRole == .leader { return .cannotKickRank }
        if actorRole == .officer && targetRole == .officer { return .cannotKickRank }

        let guildName = (try await Guild.find(id: guildId, on: db))?.name ?? "—"
        let nick = target.nickname ?? "—"
        let tg = target.telegramId, loc = target.locale
        target.$guild.id = nil
        target.guildRole = nil
        try await target.saveAndCache(in: db)
        return .kicked(nick: nick, telegramId: tg, locale: loc, guildName: guildName)
    }

    // MARK: - Promote / demote (leader only)

    public enum RoleChangeResult: Sendable {
        // `gender`: the rank agrees with the one who bears it («хорунжий / хорунжа»).
        case promoted(nick: String, gender: String?, telegramId: Int64, locale: String, guildName: String)
        case demoted(nick: String, gender: String?, telegramId: Int64, locale: String, guildName: String)
        case notLeader
        case targetNotInGuild
        case officerCapReached(max: Int)
        case invalidTransition
    }

    public static func setOfficer(targetUserId: UUID, makeOfficer: Bool, by leader: User, on db: any Database) async throws -> RoleChangeResult {
        guard let guildId = leader.$guild.id, leader.guildRole == GuildRole.leader.rawValue else { return .notLeader }
        if targetUserId == leader.id { return .invalidTransition }
        guard let row = try await User.find(targetUserId, on: db), row.$guild.id == guildId else { return .targetNotInGuild }
        let target = await live(row)
        let targetRole = target.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        let guild = try await Guild.find(id: guildId, on: db)
        let guildName = guild?.name ?? "—"

        if makeOfficer {
            guard targetRole == .member else { return .invalidTransition }
            let officers = try await guild?.officerCount(on: db) ?? 0
            let cap = guild?.house.maxOfficers ?? 0
            if officers >= cap { return .officerCapReached(max: cap) }
            target.guildRole = GuildRole.officer.rawValue
            try await target.saveAndCache(in: db)
            return .promoted(nick: target.nickname ?? "—", gender: target.gender, telegramId: target.telegramId, locale: target.locale, guildName: guildName)
        } else {
            guard targetRole == .officer else { return .invalidTransition }
            target.guildRole = GuildRole.member.rawValue
            try await target.saveAndCache(in: db)
            return .demoted(nick: target.nickname ?? "—", gender: target.gender, telegramId: target.telegramId, locale: target.locale, guildName: guildName)
        }
    }

    // MARK: - Handing over (2026-12-27, `spec-guild-house.md` §8)

    public enum HandOverResult: Sendable {
        case handed(nick: String, telegramId: Int64, locale: String, guildName: String)
        case notLeader
        case targetNotInGuild
    }

    /// The leader gives the guild to a member. The old leader becomes an officer
    /// while there is room for one, otherwise a member.
    public static func handOver(to targetUserId: UUID, by leader: User, on db: any Database) async throws -> HandOverResult {
        guard let guildId = leader.$guild.id, leader.guildRole == GuildRole.leader.rawValue, targetUserId != leader.id else { return .notLeader }
        guard let row = try await User.find(targetUserId, on: db) else { return .targetNotInGuild }
        let target = await live(row)
        let before = (leader: leader.guildRole, target: target.guildRole)
        do {
            let name = try await GuildHouseService.locked(guildId, on: db) { tx, _, locked -> String? in
                guard target.$guild.id == guildId, let guild = try await Guild.find(id: guildId, on: tx) else { return nil }
                // Counted without the new leader, whose own place it may free.
                let officers = try await guild.members(on: tx)
                    .filter { $0.guildRole == GuildRole.officer.rawValue && $0.id != targetUserId }.count
                let room = officers < GuildCatalog.house(at: locked.houseLevel).maxOfficers
                guild.$leader.id = targetUserId
                target.guildRole = GuildRole.leader.rawValue
                leader.guildRole = (room ? GuildRole.officer : .member).rawValue
                try await guild.save(on: tx)
                try await target.save(on: tx)
                try await leader.save(on: tx)
                return guild.name
            } ?? nil
            guard let name else { return .targetNotInGuild }
            try await target.saveAndCache(in: db)
            try await leader.saveAndCache(in: db)
            return .handed(nick: target.nickname ?? "—", telegramId: target.telegramId, locale: target.locale, guildName: name)
        } catch {
            // Both are cached sessions: a role the transaction rolled back must
            // not be saved by the next tap.
            leader.guildRole = before.leader
            target.guildRole = before.target
            throw error
        }
    }

    // MARK: - Vault (stackables only)

    public enum DepositResult: Sendable {
        case deposited(itemId: String, quantity: Int)
        case notInGuild
        case notStackable
        case notEnoughInBag(have: Int)
        case vaultFull(free: Int)
    }

    /// Move `quantity` of a stackable item from the depositor's bag into the
    /// shared vault. Any member may deposit. Validate (stackable, owned, cap),
    /// then mutate. Gear is excluded — the vault row carries no enchant/durability.
    /// The hired wagon in town (2026-11-08) is the bag's second store: the bag
    /// first, the wagon for the rest.
    public static func depositToVault(itemId: String, quantity: Int, by user: User, on db: any Database) async throws -> DepositResult {
        guard let guildId = user.$guild.id, user.id != nil else { return .notInGuild }
        guard quantity > 0, let item = ItemCatalog.find(itemId), item.stackable else { return .notStackable }

        let wagonInTown = try await WagonService.inTown(for: user, on: db)
        let inBag = try await WagonService.townTotal(of: itemId, for: user, on: db)
        if inBag < quantity { return .notEnoughInBag(have: inBag) }

        return try await GuildHouseService.locked(guildId, on: db) { tx, _, locked -> DepositResult in
            let free = GuildCatalog.house(at: locked.houseLevel).vaultUnitCap - (try await GuildVaultEntry.totalUnits(for: guildId, on: tx))
            if quantity > free { return .vaultFull(free: max(0, free)) }
            guard try await WagonService.take(itemId, quantity: quantity, from: user, wagonInTown: wagonInTown, on: tx) else {
                return .notEnoughInBag(have: inBag)
            }
            try await GuildVaultEntry.add(itemId, quantity: quantity, to: guildId, on: tx)
            return .deposited(itemId: itemId, quantity: quantity)
        } ?? .notInGuild
    }

    public enum WithdrawResult: Sendable {
        case withdrawn(itemId: String, quantity: Int)
        case notInGuild
        case notPermitted
        case notEnoughInVault(have: Int)
        /// `withWagon`: the hired wagon in town was counted too (2026-11-08).
        case bagFull(free: Int, need: Int, withWagon: Bool)
    }

    /// Move `quantity` of an item from the vault into the withdrawer's bag.
    /// Leader + officers only. Validate (permission, stock, bag space), then mutate.
    public static func withdrawFromVault(itemId: String, quantity: Int, by user: User, on db: any Database) async throws -> WithdrawResult {
        guard let guildId = user.$guild.id else { return .notInGuild }
        let role = user.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard role.canWithdrawVault else { return .notPermitted }
        guard quantity > 0 else { return .notEnoughInVault(have: 0) }

        let inVault = try await GuildVaultEntry.totalQuantity(of: itemId, for: guildId, on: db)
        if inVault < quantity { return .notEnoughInVault(have: inVault) }

        // The bag first, the hired wagon in town for the rest (2026-11-08).
        let wagonInTown = try await WagonService.inTown(for: user, on: db)
        guard try await WagonService.plan(put: itemId, quantity: quantity, to: user, wagonInTown: wagonInTown, on: db) != nil else {
            let room = try await WagonService.room(for: itemId, user: user, wagonInTown: wagonInTown, on: db)
            return .bagFull(free: room.bagFree + room.wagonFree, need: quantity,
                            withWagon: wagonInTown && WagonService.carries(itemId))
        }

        return try await GuildHouseService.locked(guildId, on: db) { tx, _, _ -> WithdrawResult in
            guard try await GuildVaultEntry.remove(itemId, quantity: quantity, from: guildId, on: tx) else {
                return .notEnoughInVault(have: try await GuildVaultEntry.totalQuantity(of: itemId, for: guildId, on: tx))
            }
            _ = try await WagonService.put(itemId, quantity: quantity, to: user, wagonInTown: wagonInTown, on: tx)
            return .withdrawn(itemId: itemId, quantity: quantity)
        } ?? .notInGuild
    }

    // MARK: - Treasury (shared silver pool)

    public enum TreasuryDepositResult: Sendable {
        case deposited(amount: Int, balance: Int)
        case notInGuild
        case notEnoughSilver(have: Int)
    }

    /// Any member moves silver from their own balance into the guild treasury.
    public static func depositSilver(amount: Int, by user: User, on db: any Database) async throws -> TreasuryDepositResult {
        guard let guildId = user.$guild.id else { return .notInGuild }
        guard amount > 0, user.silver >= amount else { return .notEnoughSilver(have: user.silver) }
        guard let balance = try await moveSilver(amount, guildId: guildId, user: user, on: db) else { return .notInGuild }
        return .deposited(amount: amount, balance: balance)
    }

    public enum TreasuryWithdrawResult: Sendable {
        case withdrawn(amount: Int, balance: Int)
        case notInGuild
        case notPermitted
        case notEnoughTreasury(have: Int)
    }

    /// Leader + officers move silver from the treasury into their own balance.
    public static func withdrawSilver(amount: Int, by user: User, on db: any Database) async throws -> TreasuryWithdrawResult {
        guard let guildId = user.$guild.id else { return .notInGuild }
        let role = user.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard role.canWithdrawVault else { return .notPermitted }
        guard amount > 0 else { return .notEnoughTreasury(have: 0) }
        guard let balance = try await moveSilver(-amount, guildId: guildId, user: user, on: db) else { return .notInGuild }
        // Below zero is what it would have been: nothing moved.
        return balance < 0 ? .notEnoughTreasury(have: balance + amount) : .withdrawn(amount: amount, balance: balance)
    }

    /// `amount` from the player to the treasury, or back when negative, in one
    /// transaction. Returns the treasury after it — negative, with nothing moved,
    /// when it does not hold that much; nil when the guild is gone.
    private static func moveSilver(_ amount: Int, guildId: UUID, user: User, on db: any Database) async throws -> Int? {
        let before = user.silver
        do {
            let balance = try await GuildHouseService.locked(guildId, on: db) { tx, sql, locked -> Int in
                let balance = locked.treasury + amount
                guard balance >= 0 else { return balance }
                try await sql.raw("UPDATE guilds SET treasury = \(bind: balance) WHERE id = \(bind: guildId)").run()
                user.silver -= amount
                try await user.save(on: tx)
                return balance
            }
            if let balance, balance >= 0 { try await user.saveAndCache(in: db) }
            return balance
        } catch {
            user.silver = before
            throw error
        }
    }
}
