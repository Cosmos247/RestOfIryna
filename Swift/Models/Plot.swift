//
//  Plot.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.04.2026.
//
//  Phase 5.1: per-user estate plot. One row per claimed slot. Production is
//  derived lazily from the plot's clocks — the time grown since
//  `lastHarvestedAt` (and, for a second stream, since `secondHarvestedAt`)
//  against what a full holds at the plot's level (`PlotLevels`, 2026-11-11) —
//  so we never store an accumulator that could drift. The `notifiedFull`
//  flag stops the background ticker from spamming the same "ready to
//  harvest" push every minute once a plot reaches its cap; it's reset on
//  harvest.
//

import Fluent
import Foundation

public final class Plot: Model, @unchecked Sendable {
    public static let schema = "plots"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    /// Stable per-user index. Slot count is gated on `User.estateLevel` —
    /// see `PlotService.slotsForLevel(_:)`. Slots are addressed 0-based, and
    /// slot 0 is the hazel's every estate starts with (2026-11-01,
    /// `GrantedPlot.slotIndex`).
    @Field(key: "slot_index")
    public var slotIndex: Int

    /// Maps to a `PlotType` enum raw value (`farm` / `forest` / `mine` / `coop`,
    /// and the granted `hazel`).
    @Field(key: "plot_type")
    public var plotType: String

    /// The plot's LEVEL since 2026-11-11 (`spec-progression.md` §9) — the
    /// column kept its name; 1 for every plot built before levels existed.
    @Field(key: "tier")
    public var tier: Int

    /// The main stream's clock: production accumulates from this timestamp. A
    /// harvest sets it back to keep the part-grown unit (`PlotLevels.kept`),
    /// not to "now".
    @Field(key: "last_harvested_at")
    public var lastHarvestedAt: Date

    /// The second stream's own clock — the mine's ore (2026-11-12, the owner's
    /// «Окремий годинник», `AddPlotSecondClock`). Nil follows `lastHarvestedAt`:
    /// every plot until its first harvest with a second stream, and every plot
    /// that has only one.
    @OptionalField(key: "second_harvested_at")
    public var secondHarvestedAt: Date?

    /// Units above capacity the Christmas carols lifted the plot by, per stream
    /// (2026-12-03, `event-christmas-2026-part2.md`): added by an atomic `+=`
    /// from the caroler's side, taken whole by a harvest. Nil is none.
    @OptionalField(key: "carol_bonus")
    public var carolBonus: Int?

    @OptionalField(key: "carol_bonus_second")
    public var carolBonusSecond: Int?

    /// Set true by the background ticker when this plot first reaches its
    /// cap; reset to false on harvest. Prevents repeat "ready" notifications.
    @Field(key: "notified_full")
    public var notifiedFull: Bool

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    public var updatedAt: Date?

    public init() {}

    public init(userID: UUID, slotIndex: Int, plotType: String, tier: Int = 1, lastHarvestedAt: Date = Date()) {
        self.$user.id = userID
        self.slotIndex = slotIndex
        self.plotType = plotType
        self.tier = tier
        self.lastHarvestedAt = lastHarvestedAt
        self.notifiedFull = false
    }
}

// MARK: - Queries

extension Plot {
    /// All plots a user owns, sorted by slot index.
    public static func list(for user: User, on db: any Database) async throws -> [Plot] {
        guard let userId = user.id else { return [] }
        return try await Plot.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .sort(\.$slotIndex, .ascending)
            .all()
    }

    /// Lookup by slot. Used to validate a tap targets an actually-claimed slot.
    public static func find(slot: Int, for user: User, on db: any Database) async throws -> Plot? {
        guard let userId = user.id else { return nil }
        return try await Plot.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$slotIndex, .equal, slot)
            .first()
    }

    /// Cross-player query used by the background production ticker — returns
    /// every plot whose `notifiedFull` is still false. Plots already marked
    /// full are excluded so the ticker stays cheap as the playerbase grows.
    public static func allUnfull(on db: any Database) async throws -> [Plot] {
        return try await Plot.query(on: db)
            .filter(\.$notifiedFull, .equal, false)
            .with(\.$user)
            .all()
    }
}
