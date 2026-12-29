//
//  GuildRequestService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  Requests to join a guild (`content/spec/spec-guild-house.md` §14): a player
//  asks from the list of guilds, the leader or an officer answers. The place
//  itself is given by `GuildService.seat`, as an invitation's is. Bot I/O stays
//  in the controller.
//

import Fluent
import Foundation
import SQLKit

enum GuildRequestService {

    static func request(of user: User, on db: any Database) async throws -> GuildRequest? {
        guard let userId = user.id else { return nil }
        return try await GuildRequest.query(on: db).filter(\.$user.$id == userId).first()
    }

    /// The guild's requests, the oldest first, with who sent them.
    static func waiting(for guildId: UUID, on db: any Database) async throws -> [GuildRequest] {
        try await GuildRequest.query(on: db).filter(\.$guild.$id == guildId).with(\.$user).sort(\.$createdAt).sort(\.$id).all()
    }

    static func count(for guildId: UUID, on db: any Database) async throws -> Int {
        try await GuildRequest.query(on: db).filter(\.$guild.$id == guildId).count()
    }

    // MARK: - The player's side

    enum ApplyResult: Sendable {
        /// `managers`: the leader and the officers, to be told.
        case applied(id: UUID, managers: [User])
        case alreadyApplied
        case alreadyInGuild
        case levelTooLow(need: Int)
        case full(cap: Int)
        case gone
    }

    private struct IdRow: Decodable { let id: UUID }

    /// One statement: a request to another guild takes the first one's place, a
    /// second tap for the same guild writes nothing.
    static func apply(to guildId: UUID, by user: User, on db: any Database) async throws -> ApplyResult {
        guard user.$guild.id == nil, let userId = user.id else { return .alreadyInGuild }
        guard let guild = try await Guild.find(id: guildId, on: db) else { return .gone }
        if user.level < GuildCatalog.joinLevelGate { return .levelTooLow(need: GuildCatalog.joinLevelGate) }
        if try await guild.memberCount(on: db) >= guild.house.memberCap { return .full(cap: guild.house.memberCap) }
        guard let sql = db as? any SQLDatabase else { throw GuildHouseService.HouseError.notSQL }
        guard let row = try await sql.raw("""
            INSERT INTO guild_requests (id, guild_id, user_id, created_at)
            VALUES (gen_random_uuid(), \(bind: guildId), \(bind: userId), now())
            ON CONFLICT (user_id) DO UPDATE SET id = EXCLUDED.id, guild_id = EXCLUDED.guild_id, created_at = EXCLUDED.created_at
            WHERE guild_requests.guild_id <> EXCLUDED.guild_id
            RETURNING id
            """).first(decoding: IdRow.self) else { return .alreadyApplied }
        let managers = try await guild.members(on: db).filter { ($0.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member).canManageMembers }
        return .applied(id: row.id, managers: managers)
    }

    static func withdraw(from guildId: UUID, by user: User, on db: any Database) async throws {
        guard let userId = user.id else { return }
        try await GuildRequest.query(on: db).filter(\.$user.$id == userId).filter(\.$guild.$id == guildId).delete()
    }

    /// The player stands in a guild now, by whichever way.
    static func clear(for userId: UUID, on db: any Database) async throws {
        try await GuildRequest.query(on: db).filter(\.$user.$id == userId).delete()
    }

    // MARK: - The guild's side

    enum Decision: Sendable {
        case accepted(User, Guild)
        case declined(User, Guild)
        /// Answered by another, taken back, or the player is in a guild already.
        case gone
        case full(cap: Int)
        case notPermitted
    }

    static func decide(_ requestId: UUID, accept: Bool, by actor: User, on db: any Database) async throws -> Decision {
        guard let guildId = actor.$guild.id, (actor.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member).canManageMembers else {
            return .notPermitted
        }
        guard let request = try await GuildRequest.query(on: db).filter(\.$id == requestId).filter(\.$guild.$id == guildId).with(\.$user).first(),
              let guild = try await Guild.find(id: guildId, on: db) else { return .gone }
        let player = await GuildService.live(request.user)

        guard accept else {
            // Two managers at once: the one whose statement took the row has answered.
            guard let sql = db as? any SQLDatabase else { throw GuildHouseService.HouseError.notSQL }
            let mine = try await sql.raw("DELETE FROM guild_requests WHERE id = \(bind: requestId) RETURNING id").first(decoding: IdRow.self)
            return mine == nil ? .gone : .declined(player, guild)
        }
        switch try await GuildService.seat(player, in: guildId, answering: requestId, on: db) {
        case .seated:        return .accepted(player, guild)
        case .full(let cap): return .full(cap: cap)
        case .gone:          return .gone
        case .taken:
            try await clear(for: try player.requireID(), on: db)
            return .gone
        }
    }
}
