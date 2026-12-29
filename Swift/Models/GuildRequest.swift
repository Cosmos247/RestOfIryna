//
//  GuildRequest.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  A player's own request to join a guild (`content/spec/spec-guild-house.md`
//  §14), waiting for its leader or an officer. One a player, held by a UNIQUE
//  `user_id`: a request to another guild takes the place of the first under a new
//  id, so the buttons sent about the old one find nothing. Gone once it is
//  answered, taken back, or the player stands in a guild.
//

import Fluent
import Foundation

final public class GuildRequest: Model, @unchecked Sendable {
    public static let schema = "guild_requests"

    @ID(key: .id)
    public var id: UUID?
    @Parent(key: "guild_id")
    public var guild: Guild
    @Parent(key: "user_id")
    public var user: User
    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    public init() {}
}
