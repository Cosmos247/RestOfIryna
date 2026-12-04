//
//  EventCub.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  A player's wolf cub (`content/spec/event-christmas-2026.md`, part 1): one row
//  per player per holiday, made when «🐾 Забрати додому» is tapped on the walk.
//  Not an item, so a death never touches it.
//
//  The row keeps what the stage and the light are derived from, and nothing
//  else: the game day it was found (its own schedule is read from that,
//  `GameEvent.cubSchedule`), its «🤍 Турбота», and the game days it was last fed
//  and stroked (each once a game day). The stage is never stored.
//
//  `event_id` is in `LiveReferenceQuery` (unlike `event_blood`'s): while cubs
//  live, a `/reload` must not drop the holiday from under them.
//

import Fluent
import Foundation

public final class EventCub: Model, @unchecked Sendable {
    public static let schema = "event_cubs"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    @Field(key: "event_id")
    public var eventId: String

    /// The game day of the find (`GameDay.stamp`).
    @Field(key: "found_day")
    public var foundDay: String

    /// «🤍 Турбота»: a feeding and a stroke add one each; the finale turns it
    /// into 🌟 one for one (part 2).
    @Field(key: "care")
    public var care: Int

    /// The game days of the last feeding and the last stroke.
    @OptionalField(key: "fed_day")
    public var fedDay: String?

    @OptionalField(key: "stroked_day")
    public var strokedDay: String?

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    public var updatedAt: Date?

    public init() {}

    public init(userId: UUID, eventId: String, foundDay: String) {
        self.$user.id = userId
        self.eventId = eventId
        self.foundDay = foundDay
        self.care = 0
    }

    /// The player's cub for `eventId`, or nil.
    public static func find(for user: User, eventId: String, on db: any Database) async throws -> EventCub? {
        guard let userId = user.id else { return nil }
        return try await EventCub.query(on: db)
            .filter(\.$user.$id == userId)
            .filter(\.$eventId == eventId)
            .first()
    }

    /// The cub is taken home: a row stamped with `day`. False when the player
    /// already had one — a second tap, or another walk's find in between. The
    /// unique index (`user_id`, `event_id`) is the last word.
    @discardableResult
    public static func adopt(by user: User, eventId: String, day: String, on db: any Database) async throws -> Bool {
        guard let userId = user.id else { return false }
        if try await find(for: user, eventId: eventId, on: db) != nil { return false }
        do {
            try await EventCub(userId: userId, eventId: eventId, foundDay: day).save(on: db)
            return true
        } catch {
            if try await find(for: user, eventId: eventId, on: db) != nil { return false }
            throw error
        }
    }
}
