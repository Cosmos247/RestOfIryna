//
//  PlotService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.04.2026.
//
//  Phase 5.1 plot helpers. Production is computed lazily from the plot's
//  clocks: since plots have levels (2026-11-11, `spec-progression.md` §9) a
//  stream holding N a full grows one unit every fill ÷ N (`PlotLevels.grown`),
//  capped at N — the main stream since `Plot.lastHarvestedAt`, a second one
//  (the mine's ore) since `Plot.secondHarvestedAt` (2026-11-12). Harvest moves
//  every stream's standing yield into the bag or the warehouse, sets each clock
//  back to keep its stream's part-grown unit (`PlotLevels.kept`), and clears
//  the `notifiedFull` flag so the background ticker can pick the plot up again.
//  `upgrade` raises a plot one level for its step's price
//  (`PlotCatalog.stepCost`) and touches neither clock; `Plot.tier` is the
//  plot's level.
//
//  `slotsForLevel(_:)` reads the ladder from `estate_upgrades.json` — 1 slot
//  at T1, then one more per tier to 7 at T7; slot 1 is the hazel every estate
//  starts with since 2026-11-01, so the slots a player builds on are still
//  0 … 6 (it read 0 … 6 itself until then). (This header described a
//  pre-5.3c design of "2 / 3 / 4 / 5 / 5 / 6 / 6, +1 every 4 levels" and a
//  "flat 5 override" for three phases after the code stopped doing any of
//  that; it was corrected in 8E, when the ladder became the daily Vigor
//  budget and therefore worth reading twice.)
//

import Fluent
import Foundation
import SQLKit

public enum PlotService {

    // MARK: - Slot count

    /// How many plot slots are unlocked at the given estate level.
    ///
    /// T1 has one, and it is not the player's: the wooden hut has cleared no
    /// land yet, but the hazel that grew there before it (2026-11-01) stands in
    /// slot 1 of every estate. The first slot a player builds on opens at T2
    /// (player level 4), one more per tier to 7 slots — 6 built — at T7. The
    /// table lives in `estate_upgrades.json` since Phase 8E: with Vigor no
    /// longer regenerating these slots are the player's daily budget, and a
    /// balance number that important cannot sit in a Swift literal the
    /// simulator has no way to read.
    ///
    /// Estates past the table's last entry get its final value, so the
    /// function stays total if the tier ladder ever extends. Existing players
    /// who have claimed plots beyond their current allowance keep them: the
    /// allowance only gates *new* claims via `claim(...)`, not the list
    /// returned by `Plot.list(...)`.
    public static func slotsForLevel(_ estateLevel: Int) -> Int {
        let table = EstateUpgradeCatalog.plotSlotsByTier
        guard let last = table.last else { return 0 }
        let idx = max(0, estateLevel - 1)
        return idx < table.count ? table[idx] : last
    }

    // MARK: - Production math

    /// What one stream of a plot holds right now, against its ceiling.
    public struct StreamState: Sendable, Equatable {
        public let itemId: String
        public let amount: Int
        public let capacity: Int
    }

    /// Every stream of the plot at its level, grown on its clock and capped
    /// (2026-11-11): a stream holding N a full grows one unit every fill ÷ N —
    /// `PlotLevels.grown`, never a whole rate an hour — the main stream since
    /// `lastHarvestedAt`, a second since `secondHarvestedAt` (2026-11-12,
    /// `PlotLevels.amounts`). Pure — no DB writes. Empty for a type that grows
    /// nothing.
    /// The Christmas carols' bonus above capacity, stream by stream
    /// (2026-12-03, `event-christmas-2026-part2.md`).
    public static func carolBonus(of plot: Plot) -> [Int] {
        [plot.carolBonus ?? 0, plot.carolBonusSecond ?? 0]
    }

    public static func streams(for plot: Plot, at now: Date = Date()) -> [StreamState] {
        guard let tuning = PlotCatalog.tuning(forRaw: plot.plotType, tier: plot.tier) else { return [] }
        let elapsed = clocks(of: plot, at: now)
        let amounts = PlotLevels.amounts(tuning.streams.map(\.capacity), elapsedMain: elapsed.main,
                                         elapsedSecond: elapsed.second, fill: tuning.fillSeconds)
        return zip(tuning.streams, amounts).map {
            StreamState(itemId: $0.itemId, amount: $1, capacity: $0.capacity)
        }
    }

    /// The growth standing on each of the plot's clocks at `now`, in seconds.
    /// A nil `secondHarvestedAt` follows the main clock — every plot until its
    /// first harvest with a second stream, and so also the ore a level adds,
    /// which starts from the main clock as an upgrade keeps it (§9.4).
    private static func clocks(of plot: Plot, at now: Date) -> (main: TimeInterval, second: TimeInterval) {
        (now.timeIntervalSince(plot.lastHarvestedAt),
         now.timeIntervalSince(plot.secondHarvestedAt ?? plot.lastHarvestedAt))
    }

    /// What the main stream holds — the number the list row leads with and the
    /// ready push waits on. 0 for a type that grows nothing.
    public static func accumulated(for plot: Plot, at now: Date = Date()) -> Int {
        streams(for: plot, at: now).first?.amount ?? 0
    }

    /// True when the plot's main stream has reached its cap — what the ready
    /// push and the list's mark follow. A second stream keeps its own clock
    /// (2026-11-12), so after a harvest of a plot that was not full it can fill
    /// a little before or after the main one; a full stream stops and waits,
    /// as a full plot always has (the owner's pick: the push comes when the
    /// pebble fills).
    public static func isFull(_ plot: Plot, at now: Date = Date()) -> Bool {
        guard let main = streams(for: plot, at: now).first else { return false }
        return main.amount >= main.capacity
    }

    // MARK: - Harvest

    /// One stream's take, for the banner: "✅ Ділянка 3 — +18 🪨, +6 🟤".
    public struct HarvestYield: Sendable {
        public let itemId: String
        public let amount: Int
    }

    /// Where the controller wants this harvest to land. Warehouse is
    /// uncapped; bag has slot-cap enforcement (with the usual dev bypass).
    public enum HarvestDestination: Sendable {
        case bag
        case warehouse
    }

    public enum HarvestResult: Sendable {
        case empty                                                                // nothing to take
        /// Every stream with something to take, the main one first.
        case success(yields: [HarvestYield], destination: HarvestDestination)
        /// Bag was the destination but the per-unit slot cap would have been
        /// exceeded. Plot timestamp NOT reset — the yield stays on the plot
        /// so the player can free a slot or retry with warehouse.
        case bagFull(yields: [HarvestYield], free: Int, need: Int)
        /// Warehouse was the destination and the estate's per-unit cap would
        /// have been exceeded. Same contract as `bagFull`: nothing moved, the
        /// plot's timestamp untouched, so the whole yield keeps standing where
        /// it grew.
        case warehouseFull(yields: [HarvestYield], free: Int, need: Int)
    }

    /// Move every stream's standing yield into the player's chosen destination.
    /// BOTH stores are capped: the bag by `InventoryEntry.slotCap`, the
    /// warehouse by `WarehouseService.capForLevel`. The harvest is all or
    /// nothing — a partial haul would leave a half-emptied plot beside a full
    /// store.
    ///
    /// On success the clocks are NOT simply reset to now (2026-11-11, the
    /// owner's pick): each keeps its stream's part-grown unit, set back by
    /// `PlotLevels.kept` — the main clock the main stream's, the second clock
    /// the second's (2026-11-12, «Окремий годинник»: on one shared clock the
    /// ore lost the rest of its unit at every harvest). A full stream grows
    /// nothing, so its clock restarts as it always did.
    @discardableResult
    public static func harvest(_ plot: Plot, to destination: HarvestDestination, for user: User, on db: any Database) async throws -> HarvestResult {
        guard let tuning = PlotCatalog.tuning(forRaw: plot.plotType, tier: plot.tier) else { return .empty }
        // One instant for the amounts and for the leftovers the clocks keep.
        let now = Date()
        let states = streams(for: plot, at: now)
        // The Christmas carols' bonus (2026-12-03), read fresh: another
        // player's carol may have added to it since this plot was loaded.
        let bonus = carolBonus(of: (try? await Plot.find(plot.id, on: db)) ?? plot)
        let yields = states.enumerated().map { index, state in
            HarvestYield(itemId: state.itemId, amount: state.amount + (index < bonus.count ? bonus[index] : 0))
        }.filter { $0.amount > 0 }
        guard !yields.isEmpty else { return .empty }
        let totalToAdd = yields.reduce(0) { $0 + $1.amount }

        switch destination {
        case .warehouse:
            // Same atomic preflight the bag has had since Phase 5.1: the plot
            // keeps the whole yield rather than half-filling the warehouse.
            let used = try await WarehouseService.slotsUsed(for: user, on: db)
            let free = max(0, WarehouseService.capForLevel(user.estateLevel) - used)
            if free < totalToAdd {
                return .warehouseFull(yields: yields, free: free, need: totalToAdd)
            }
            for yield in yields {
                try await WarehouseEntry.add(yield.itemId, quantity: yield.amount, to: user, on: db)
            }
        case .bag:
            // Bag is per-unit capped; a partial yield would leave a
            // half-harvested plot AND a full bag.
            let used = try await InventoryEntry.slotsUsed(for: user, on: db)
            let cap = InventoryEntry.slotCap(for: user)
            let free = max(0, cap - used)
            if !user.isDeveloper, free < totalToAdd {
                return .bagFull(yields: yields, free: free, need: totalToAdd)
            }
            for yield in yields {
                try await InventoryEntry.add(yield.itemId, quantity: yield.amount, to: user, on: db)
            }
        }

        let elapsed = clocks(of: plot, at: now)
        let kept = PlotLevels.kept(tuning.streams.map(\.capacity), elapsedMain: elapsed.main,
                                   elapsedSecond: elapsed.second, fill: tuning.fillSeconds)
        plot.lastHarvestedAt = now.addingTimeInterval(-kept.main)
        plot.secondHarvestedAt = kept.second.map { now.addingTimeInterval(-$0) }
        plot.notifiedFull = false
        try await plot.save(on: db)
        // The bonus taken leaves by one statement, so a carol landing between
        // the read and here keeps its own.
        if bonus.contains(where: { $0 > 0 }), let plotId = plot.id, let sql = db as? any SQLDatabase {
            let first = bonus.first ?? 0
            let second = bonus.count > 1 ? bonus[1] : 0
            try await sql.raw("""
                UPDATE plots SET carol_bonus = GREATEST(COALESCE(carol_bonus, 0) - \(bind: first), 0),
                  carol_bonus_second = GREATEST(COALESCE(carol_bonus_second, 0) - \(bind: second), 0)
                WHERE id = \(bind: plotId)
                """).run()
        }
        // A harvest leaves nothing behind that can be read later —
        // `lastHarvestedAt` starts at the moment the plot was claimed and is
        // reset by every harvest — so the King's decree has to be told here or
        // never.
        try? await KingService.record(.plotHarvested, for: user, on: db)
        return .success(yields: yields, destination: destination)
    }

    // MARK: - Upgrade (2026-11-11, `spec-progression.md` §9.5)

    public enum UpgradeResult: Sendable {
        /// The plot is not at the level its card showed — a double tap, or a
        /// card left in chat. Nothing is paid; the caller redraws.
        case stale
        /// The plot already stands at its type's top level.
        case topLevel
        /// The bag and the warehouse together hold less than the step costs.
        case missingMaterials(shortages: [CraftingService.Shortage])
        case notEnoughSilver(have: Int, need: Int)
        case success(newLevel: Int)
    }

    /// Raise `plot` one level. `seenLevel` is the level its card showed: the yes
    /// names it (`estate:plot:upok:<slot>:<type>:<level>`), so a second tap of the same
    /// button finds the plot one level higher and pays nothing — the 11-09 rule
    /// for every ladder. The price is `PlotCatalog.stepCost`; no player level or
    /// estate tier is asked, the price is the gate (the owner's rule).
    ///
    /// Paid in ONE transaction with the level, from the bag first and the
    /// warehouse for the rest — the claim's way — and the silver on a fresh row,
    /// as the fortune teller's brew pays its fee. Both of the plot's clocks are
    /// kept: the new level applies to the time already grown (§9.4).
    public static func upgrade(_ plot: Plot, seenLevel: Int, for user: User, on db: any Database) async throws -> UpgradeResult {
        let userId = try user.requireID()
        guard plot.tier == seenLevel else { return .stale }
        guard let type = PlotType(rawValue: plot.plotType),
              let step = PlotCatalog.stepCost(for: type, toLevel: plot.tier + 1) else { return .topLevel }

        let snapshot = try await CraftingService.stock(for: user, on: db)
        let shortages: [CraftingService.Shortage] = step.inputs.compactMap { input in
            let have = snapshot[input.itemId]?.total ?? 0
            guard have < input.quantity else { return nil }
            return CraftingService.Shortage(itemId: input.itemId, need: input.quantity, have: have)
        }
        if !shortages.isEmpty { return .missingMaterials(shortages: shortages) }
        guard user.silver >= step.silver else { return .notEnoughSilver(have: user.silver, need: step.silver) }

        let newLevel = plot.tier + 1
        let left = try await db.transaction { tx -> Int in
            for input in step.inputs {
                let fromBag = min(input.quantity, snapshot[input.itemId]?.bag ?? 0)
                if fromBag > 0, try await !InventoryEntry.remove(input.itemId, quantity: fromBag, from: user, on: tx) {
                    throw ClaimError.stockMoved(input.itemId)
                }
                let fromWarehouse = input.quantity - fromBag
                if fromWarehouse > 0, try await !WarehouseEntry.remove(input.itemId, quantity: fromWarehouse, from: user, on: tx) {
                    throw ClaimError.stockMoved(input.itemId)
                }
            }
            guard let row = try await User.find(userId, on: tx) else { throw ClaimError.stockMoved("silver") }
            row.silver -= step.silver
            try await row.save(on: tx)
            plot.tier = newLevel
            try await plot.save(on: tx)
            return row.silver
        }
        user.silver = left
        try await user.saveAndCache(in: db)
        return .success(newLevel: newLevel)
    }

    /// The journal note for raising a plot of `type` to `level` (2026-11-11):
    /// the type, the level, and how many plots of that type will stand at that
    /// level or above once this one does. A THING, never a row — done when the
    /// estate holds that many, whichever slots they are on.
    public static func levelNoteKey(for type: PlotType, toLevel level: Int, user: User,
                                    on db: any Database) async throws -> RecipeNote.Key {
        let already = try await Plot.list(for: user, on: db)
            .filter { $0.plotType == type.rawValue && $0.tier >= level }.count
        return .plotLevel(type.rawValue, level: level, count: already + 1)
    }

    // MARK: - The plot the estate grants (2026-11-01)

    /// True for the slot the granted plot stands in, while the content grants
    /// one. The claim refuses it whatever stands there: a built plot in it
    /// would leave the hazel with nowhere to stand.
    public static func isReserved(slot: Int) -> Bool {
        slot == GrantedPlot.slotIndex && PlotCatalog.grantedType != nil
    }

    /// Plant the granted plot in its slot if the slot is empty — the hazel every
    /// estate starts with, `spec-progression.md` §8. It is planted RIPE: its
    /// harvest clock is one full fill back, and `notifiedFull` is set, so the
    /// gift waits for the player instead of sending a push. Returns the plot it
    /// planted, or nil when there was nothing to plant (no granted type, a slot
    /// already standing, an account still registering).
    ///
    /// Idempotent, and called from two places: `completeRegistration`, where
    /// the estate is named, and `estatePlots`, which repairs an estate that
    /// lost it. `PlantHazel` planted every estate that existed on 2026-11-01.
    @discardableResult
    public static func plantGranted(for user: User, on db: any Database) async throws -> Plot? {
        guard let type = PlotCatalog.grantedType, let userId = user.id,
              user.registrationStep >= User.registrationDoneStep else { return nil }
        if try await Plot.find(slot: GrantedPlot.slotIndex, for: user, on: db) != nil { return nil }
        let ripeSince = Date().addingTimeInterval(-(PlotCatalog.secondsToFill(type) ?? 0))
        let plot = Plot(userID: userId, slotIndex: GrantedPlot.slotIndex, plotType: type.rawValue,
                        tier: 1, lastHarvestedAt: ripeSince)
        plot.notifiedFull = true
        try await plot.save(on: db)
        return plot
    }

    /// The estate's plots for a screen that lists them, the granted plot planted
    /// first if its slot is empty — so a player never meets a «➕ Ділянка 1» the
    /// claim refuses. The planting is best-effort: a failure leaves the list as
    /// it stands rather than throwing out of a callback, which would spin it.
    public static func estatePlots(for user: User, on db: any Database) async throws -> [Plot] {
        _ = try? await plantGranted(for: user, on: db)
        return try await Plot.list(for: user, on: db)
    }

    // MARK: - Claim

    public enum ClaimResult: Sendable {
        case slotOutOfRange    // slot >= slotsForLevel(user.estateLevel)
        case slotTaken         // user already has a plot at that slot
        /// The slot the granted plot stands in (`isReserved`) — never built on.
        case slotReserved
        /// A granted type — never built. No screen offers one; only a forged or
        /// stale callback can ask.
        case typeNotBuildable
        /// The bag and the warehouse together hold less than the plot costs —
        /// every short input named, for `RequirementLine.shortageModal`.
        case missingMaterials(shortages: [CraftingService.Shortage])
        case success(Plot)
    }

    /// What the player's NEXT plot of `type` costs (2026-10-24). Its number is
    /// the plots they BUILT plus one (`PlotBuildCost.nextPlotNumber`) — never
    /// the slot index, since a slot can be claimed out of order, and never the
    /// granted hazel, which they did not build. The build card and `claim` both
    /// ask here, so the card cannot quote a price the claim then disagrees with.
    public static func buildCost(of type: PlotType, for user: User, on db: any Database) async throws -> [MaterialCostDTO] {
        PlotCatalog.buildCost(for: type, plotNumber: try await nextPlotNumber(for: user, on: db))
    }

    /// N for the player's next plot — the plots they built, plus one. The one
    /// reading for the build card, the claim and the journal's plot notes.
    public static func nextPlotNumber(for user: User, on db: any Database) async throws -> Int {
        let owned = try await Plot.list(for: user, on: db).map(\.plotType)
        return PlotBuildCost.nextPlotNumber(ownedTypes: owned, granted: PlotCatalog.grantedRawValues)
    }

    /// The journal note for building a plot of `type` (2026-11-01): the type
    /// and how many of it the player owns once it stands. The build card asks
    /// "am I pinned?" with it and the «📌» writes it; the note is done once the
    /// estate holds that many (`RecipeNoteService.isOpen`), whichever slot it
    /// went to — and it stays open, repriced, when another type is built first.
    public static func noteKey(for type: PlotType, user: User, on db: any Database) async throws -> RecipeNote.Key {
        let owned = try await Plot.list(for: user, on: db).filter { $0.plotType == type.rawValue }.count
        return .plot(type.rawValue, count: owned + 1)
    }

    /// Claim an empty slot for `type`, paying its build cost from the bag first
    /// and the warehouse for the rest — the estate's policy, read from the same
    /// `CraftingService.stock` the card quotes. Slot index must be within the
    /// user's estate-level allowance (`slotsForLevel`) and not the granted
    /// plot's; the type must be one a player builds. Tier defaults to 1.
    @discardableResult
    public static func claim(slot: Int, type: PlotType, for user: User, on db: any Database) async throws -> ClaimResult {
        let allowance = slotsForLevel(user.estateLevel)
        guard slot >= 0, slot < allowance else { return .slotOutOfRange }
        guard let userId = user.id else { return .slotOutOfRange }
        guard !PlotCatalog.isGranted(type) else { return .typeNotBuildable }
        guard !isReserved(slot: slot) else { return .slotReserved }
        if let _ = try await Plot.find(slot: slot, for: user, on: db) {
            return .slotTaken
        }

        let inputs = try await buildCost(of: type, for: user, on: db)
        let snapshot = try await CraftingService.stock(for: user, on: db)
        let shortages: [CraftingService.Shortage] = inputs.compactMap { input in
            let have = snapshot[input.itemId]?.total ?? 0
            guard have < input.quantity else { return nil }
            return CraftingService.Shortage(itemId: input.itemId, need: input.quantity, have: have)
        }
        if !shortages.isEmpty {
            return .missingMaterials(shortages: shortages)
        }

        // One transaction, unlike the upgrades beside it: a plot can never be
        // rebuilt, so it is paid in full or not built at all — a drain that
        // outlived a failed insert would take the materials for land the player
        // does not get, and a store that no longer holds what the snapshot saw
        // would build the plot underpaid.
        let plot = Plot(userID: userId, slotIndex: slot, plotType: type.rawValue, tier: 1, lastHarvestedAt: Date())
        try await db.transaction { tx in
            for input in inputs {
                let fromInv = min(input.quantity, snapshot[input.itemId]?.bag ?? 0)
                if fromInv > 0, try await !InventoryEntry.remove(input.itemId, quantity: fromInv, from: user, on: tx) {
                    throw ClaimError.stockMoved(input.itemId)
                }
                let fromWH = input.quantity - fromInv
                if fromWH > 0, try await !WarehouseEntry.remove(input.itemId, quantity: fromWH, from: user, on: tx) {
                    throw ClaimError.stockMoved(input.itemId)
                }
            }
            try await plot.save(on: tx)
        }
        return .success(plot)
    }

    /// Thrown inside the claim's transaction, which rolls it back. Nothing but
    /// the player's own serialized taps moves their stock, so it should never
    /// fire; if it does, the tap is answered and logged and the next one reads
    /// a fresh snapshot.
    public enum ClaimError: Error {
        case stockMoved(String)
    }

}
