//
//  EventHolidayRows.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  Part 2 of the 2026 Christmas event (`content/spec/event-christmas-2026-part2.md`):
//  the light ledger, the deer's day, the hosts' windows and the carols. One
//  table each, every one per player (or per carol) and per holiday, cascading
//  with the player and listed in `WipeForRebalance.playerTables`. `event_id` in
//  each is history, like the flask's: a holiday dropped from `events.json`
//  blocks no `/reload` with these rows (the cub's row is the live one).
//

import Fluent
import Foundation
import SQLKit

/// A player's 🌟 for a holiday: the carols, the bows and, at the farewell, the
/// cub's care. Added to by `add`, never set.
public final class EventLight: Model, @unchecked Sendable {
    public static let schema = "event_light"

    @ID(key: .id) public var id: UUID?
    @Parent(key: "user_id") public var user: User
    @Field(key: "event_id") public var eventId: String
    @Field(key: "total") public var total: Int
    @Timestamp(key: "created_at", on: .create) public var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) public var updatedAt: Date?

    public init() {}

    public init(userId: UUID, eventId: String, total: Int) {
        self.$user.id = userId
        self.eventId = eventId
        self.total = total
    }

    public static func total(userId: UUID, eventId: String, on db: any Database) async throws -> Int {
        try await EventLight.query(on: db).filter(\.$user.$id == userId).filter(\.$eventId == eventId)
            .first()?.total ?? 0
    }

    /// Add `amount` and return the new total — one statement on an existing
    /// row, so two writers (a carol and a bow) never lose each other's light.
    @discardableResult
    public static func add(_ amount: Int, userId: UUID, eventId: String, on db: any Database) async throws -> Int {
        if amount == 0 { return try await total(userId: userId, eventId: eventId, on: db) }
        if try await EventLight.query(on: db).filter(\.$user.$id == userId).filter(\.$eventId == eventId)
            .first() == nil {
            do {
                try await EventLight(userId: userId, eventId: eventId, total: 0).save(on: db)
            } catch {
                // The unique index refused a row another write made in between.
            }
        }
        if let sql = db as? any SQLDatabase {
            try await sql.raw("UPDATE event_light SET total = total + \(bind: amount) WHERE user_id = \(bind: userId) AND event_id = \(bind: eventId)").run()
        } else if let row = try await EventLight.query(on: db).filter(\.$user.$id == userId)
            .filter(\.$eventId == eventId).first() {
            row.total += amount
            try await row.save(on: db)
        }
        return try await total(userId: userId, eventId: eventId, on: db)
    }
}

/// A player's deer for a holiday: today's km and how today ended; whether it
/// was shot (never again this holiday); whether a sale from the warehouse
/// waits to be noticed at the manor.
public final class EventDeer: Model, @unchecked Sendable {
    public static let schema = "event_deer"

    @ID(key: .id) public var id: UUID?
    @Parent(key: "user_id") public var user: User
    @Field(key: "event_id") public var eventId: String
    /// The game day the km was drawn for (`GameDay.stamp`).
    @Field(key: "day") public var day: String
    @Field(key: "km") public var km: Int
    /// `DeerOutcome` raw value, nil while the deer is still out today.
    @OptionalField(key: "outcome") public var outcome: String?
    @Field(key: "shot") public var shot: Bool
    /// The antler went from the warehouse and the manor has not said so yet.
    @Field(key: "sale_note") public var saleNote: Bool
    /// The game day's first active walk that looked for the deer — never met on
    /// it (2026-12-06). Cleared with each new day's km.
    @OptionalField(key: "first_walk_id") public var firstWalkId: UUID?
    @Timestamp(key: "created_at", on: .create) public var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) public var updatedAt: Date?

    public init() {}

    public init(userId: UUID, eventId: String, day: String, km: Int) {
        self.$user.id = userId
        self.eventId = eventId
        self.day = day
        self.km = km
        self.outcome = nil
        self.shot = false
        self.saleNote = false
    }

    public var dayOutcome: DeerOutcome? { outcome.flatMap(DeerOutcome.init(rawValue:)) }
}

/// A host's window: the kutia left in the bowl and the carols it took today.
public final class EventWindow: Model, @unchecked Sendable {
    public static let schema = "event_windows"

    @ID(key: .id) public var id: UUID?
    @Parent(key: "user_id") public var user: User
    @Field(key: "event_id") public var eventId: String
    /// Kutia left; the window shines while it is above 0.
    @Field(key: "portions") public var portions: Int
    /// The game day `carols_today` counts.
    @Field(key: "day") public var day: String
    @Field(key: "carols_today") public var carolsToday: Int
    @Timestamp(key: "created_at", on: .create) public var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) public var updatedAt: Date?

    public init() {}

    public init(userId: UUID, eventId: String, portions: Int, day: String) {
        self.$user.id = userId
        self.eventId = eventId
        self.portions = portions
        self.day = day
        self.carolsToday = 0
    }

    /// The carols it took on game day `today`.
    public func carols(on today: String) -> Int { day == today ? carolsToday : 0 }
}

/// One carol: who sang under whose window, which plot it lifted, and how its
/// reward stands — the host's message, and when the caroler was paid.
public final class EventCarol: Model, @unchecked Sendable {
    public static let schema = "event_carols"

    public enum Status: String, Sendable {
        /// On the road there.
        case going
        /// Sung; the caroler's reward waits — since 2026-12-20 only a carol
        /// whose payment failed at the carol, which 12:00 pays.
        case pending
        /// Sung and paid at the carol (2026-12-20, the owner).
        case sung
        /// The host's answers until 2026-12-20 — kept for the rows they wrote.
        case thanked, gifted
        /// Paid at 12:00 (or at the farewell) with no answer.
        case auto
        /// The window went dark on the way: no carol.
        case missed
    }

    @ID(key: .id) public var id: UUID?
    @Field(key: "event_id") public var eventId: String
    @Parent(key: "caroler_id") public var caroler: User
    @Parent(key: "host_id") public var host: User
    /// The game day of the carol.
    @Field(key: "day") public var day: String
    @Field(key: "plot_slot") public var plotSlot: Int
    @Field(key: "status") public var status: String
    /// The host's question, written until 2026-12-20 (the host's buttons
    /// went then); read only to close an old one at 12:00.
    @OptionalField(key: "host_message_id") public var hostMessageId: Int?
    @OptionalField(key: "credited_at") public var creditedAt: Date?
    @Timestamp(key: "created_at", on: .create) public var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) public var updatedAt: Date?

    public init() {}

    public init(eventId: String, carolerId: UUID, hostId: UUID, day: String, plotSlot: Int) {
        self.eventId = eventId
        self.$caroler.id = carolerId
        self.$host.id = hostId
        self.day = day
        self.plotSlot = plotSlot
        self.status = Status.going.rawValue
    }

    public var carolStatus: Status { Status(rawValue: status) ?? .missed }
}
