//
//  WarehouseService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 21.04.2026.
//
//  Move items between the backpack (`InventoryEntry`) and the estate warehouse
//  (`WarehouseEntry`). Each call transfers exactly one unit — the UI triggers
//  the service on every tap of the deposit/withdraw button.
//
//  For gear, deposits pick the first UNEQUIPPED row — you can't move worn armor
//  to storage without unequipping it first.
//

import Fluent
import Foundation

public enum WarehouseService {

    // MARK: - Phase 5.3c — capacity by estate tier

    /// How many TOTAL UNITS the warehouse can hold at the given estate level
    /// (per-unit accounting since 2026-05-12 — was per-row before, which
    /// turned the warehouse into an infinite buffer per item id). Scaled
    /// ×4 from the original [50,100,…,500] table because the old numbers
    /// only made sense when one entry was an arbitrary stack. Estates past
    /// the table cap at the top tier (T7=2000). Existing rows beyond the
    /// new cap stay readable; only deposits refuse until space is freed.
    public static func capForLevel(_ estateLevel: Int) -> Int {
        let capTable = Catalogs.current.tuningProgression.warehouseCapByEstateLevel
        let idx = max(0, estateLevel - 1)
        return capTable[min(idx, capTable.count - 1)]
    }

    /// Total units in the warehouse (sum of `quantity` across all rows).
    /// Per-unit accounting symmetric with `InventoryEntry.slotsUsed`.
    public static func slotsUsed(for user: User, on db: any Database) async throws -> Int {
        guard let userId = user.id else { return 0 }
        let rows = try await WarehouseEntry.query(on: db).filter(\.$user.$id, .equal, userId).all()
        return rows.reduce(0) { $0 + $1.quantity }
    }

    /// What a bulk deposit actually did.
    ///
    /// `moved == 0` used to be the whole answer, and it reads as two opposite
    /// situations: the bag holds nothing of this category, or it holds plenty
    /// and the warehouse has no room. The player was told the first while
    /// looking at the second (reported 2026-09-10), so the reason travels with
    /// the count now.
    public struct DepositAllResult: Sendable {
        public let moved: Int
        /// The cap is what stopped it: something eligible was still in the bag
        /// with nowhere to go. True on a partial move as well as on a refusal.
        public let cappedOut: Bool
        /// A tiered weapon was passed over. It shows on the category screen as
        /// a bag-side row, so a refusal that blamed the bag for being empty
        /// would contradict what the player is looking at.
        public let skippedUntransferable: Bool
        public let used: Int
        public let cap: Int
    }

    public enum DepositResult: Sendable {
        case success
        case nothingToDeposit
        /// Item is in `WeaponUpgradeCatalog`. The warehouse has carried tier
        /// since 2026-09-15, so this is now the design rule it always also was
        /// — the King's weapon stays with the player — and no longer a fence
        /// around a missing column. Returned so the UI can say "weapons stay
        /// with you" rather than refuse without a reason.
        case notTransferable
        /// Phase 5.3c — warehouse is at its `capForLevel(estateLevel)` and the
        /// deposit would create a new row. Stackable items merging into an
        /// existing row do NOT trigger this — only new rows do. Withdraw
        /// something or upgrade the estate to make room.
        case warehouseFull
    }

    public enum WithdrawResult: Sendable {
        case success
        case nothingToWithdraw
        case inventoryFull
    }

    /// Outcome of a bulk-withdraw. Carries the limiting value so the UI can
    /// surface specific messaging ("Not enough. You have N", "Won't fit —
    /// room for K"). Symmetric: both failure cases tell the player exactly
    /// what's blocking the transfer without a follow-up query.
    public enum WithdrawNResult: Sendable {
        case success
        case notEnoughInWarehouse(available: Int)
        case inventoryFull(free: Int)
    }

    /// Outcome of a bulk-deposit. Mirrors `WithdrawNResult` but flipped —
    /// source is the bag, destination is the warehouse.
    public enum DepositNResult: Sendable {
        case success
        case notEnoughInBag(available: Int)
        case warehouseFull(free: Int)
        /// Item lives in `WeaponUpgradeCatalog` and stays with the player —
        /// same design rule the single-unit `deposit` returns as
        /// `notTransferable`. The `[✏️ N]` flow only renders for stackable
        /// items so this case is defensive; surface as a modal alert if hit.
        case notTransferable
    }

    /// Move one unit of the item from the player's backpack to the warehouse.
    /// Returns `.nothingToDeposit` if there's no unequipped row to take from,
    /// `.warehouseFull` if the warehouse is at unit cap — with no exemption for
    /// developer accounts since 2026-09-09, as the code below says.
    ///
    /// `entryId` names the exact gear row the player tapped (2026-09-27). It
    /// never falls back to another copy: a row that is gone or worn means
    /// nothing to deposit, not "some other hood".
    @discardableResult
    public static func deposit(itemId: String, entryId: UUID? = nil, for user: User, on db: any Database) async throws -> DepositResult {
        guard ItemCatalog.find(itemId) != nil, let userId = user.id else { return .nothingToDeposit }

        // Tiered weapons stay with the player. The storage table carries tier
        // now, so nothing technical stops it — this is the design rule the old
        // comment leaned on ("by design these weapons stay with the player
        // anyway") standing on its own.
        if WeaponUpgradeCatalog.isUpgradable(itemId) {
            return .notTransferable
        }

        // Oldest first, like `InventoryEntry.remove` and `withdraw`. Two hoods
        // at 5/17 and 30/30 are no longer interchangeable, so WHICH one this
        // takes has to be an answer rather than whatever the heap returned.
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId, .equal, itemId)
            .sort(\.$createdAt, .ascending)
            .all()

        // Pick the first unequipped row — equipped gear is not transferable —
        // or exactly the row the player named.
        let unworn = rows.filter { $0.equippedSlot == nil }
        let picked: InventoryEntry?
        if let entryId {
            picked = unworn.first { $0.id == entryId }
        } else {
            picked = unworn.first
        }
        guard let source = picked else { return .nothingToDeposit }

        // Per-unit cap check (2026-05-12). Stackable merges no longer get a
        // free pass — every deposited unit eats one slot. The developer
        // account is NOT exempt (2026-09-09): an unlimited warehouse on the
        // one account that plays the game most is how a ceiling stops being
        // tested by the person who owns it.
        let used = try await slotsUsed(for: user, on: db)
        if used >= capForLevel(user.estateLevel) {
            return .warehouseFull
        }

        // Tier, wear and enchant travel with the unit. Storage used to drop
        // them, which turned a round-trip into a free repair and burned the
        // enchant (reported 2026-09-15).
        let state = source.gearState
        let item = ItemCatalog.find(itemId)!
        if item.stackable {
            if source.quantity <= 1 {
                try await source.delete(on: db)
            } else {
                source.quantity -= 1
                try await source.save(on: db)
            }
        } else {
            try await source.delete(on: db)
        }

        try await WarehouseEntry.add(itemId, quantity: 1, to: user, on: db, carrying: state)
        return .success
    }

    /// Move every unequipped unit of the given category from the backpack to the
    /// warehouse in one shot. Equipped gear is skipped — to dump worn armor the
    /// player must unequip it first. Returns what moved AND why it stopped, so
    /// a refusal can name the cap instead of blaming the bag.
    @discardableResult
    public static func depositAll(category: ItemType, for user: User, on db: any Database) async throws -> DepositAllResult {
        let cap = capForLevel(user.estateLevel)
        guard let userId = user.id else {
            return DepositAllResult(moved: 0, cappedOut: false, skippedUntransferable: false, used: 0, cap: cap)
        }

        // Oldest first, so a sweep the cap cuts short leaves the SAME pieces
        // behind twice running — with per-instance state on gear rows, "some of
        // them moved" is otherwise an arbitrary answer.
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .sort(\.$createdAt, .ascending)
            .all()

        // Per-unit usage tracker (2026-05-12). The last allowed stack is
        // partially filled rather than skipped, so a 10-unit hide row hitting
        // a 6-unit free cap dumps 6 and leaves 4 behind. No developer
        // exemption since 2026-09-09.
        var used = try await slotsUsed(for: user, on: db)

        var movedUnits = 0
        var cappedOut = false
        var skippedUntransferable = false
        for row in rows {
            guard let item = ItemCatalog.find(row.itemId), item.type == category else { continue }
            guard row.equippedSlot == nil else { continue }
            // Tiered weapons stay with the player — see `deposit` for the why.
            // Recorded rather than merely skipped: an unequipped one is listed
            // on the screen the player just tapped, so the refusal has to name
            // this reason instead of falling through to "your bag has none".
            if WeaponUpgradeCatalog.isUpgradable(row.itemId) {
                skippedUntransferable = true
                continue
            }

            let qty = row.quantity
            let state = row.gearState
            let canMove = min(qty, max(0, cap - used))
            // Anything eligible that does not fit — wholly or partly — is the
            // cap talking, and the caller has to be able to say so.
            if canMove < qty { cappedOut = true }
            guard canMove > 0 else { continue }

            // Drain the source row by canMove (delete if fully drained).
            if canMove >= qty {
                try await row.delete(on: db)
            } else {
                row.quantity = qty - canMove
                try await row.save(on: db)
            }

            // Non-stackable categories (gear) ALWAYS produce one warehouse
            // row per unit through `WarehouseEntry.add` (it's already
            // stackable-aware). We just pass the moved count.
            try await WarehouseEntry.add(row.itemId, quantity: canMove, to: user, on: db, carrying: state)
            used += canMove
            movedUnits += canMove
        }
        return DepositAllResult(moved: movedUnits, cappedOut: cappedOut,
                                skippedUntransferable: skippedUntransferable, used: used, cap: cap)
    }

    /// What a listed deposit did: the plan it wrote and the room after it.
    public struct DepositListedResult: Sendable {
        public let plan: HomeHaulMath.Plan
        public let used: Int
        public let cap: Int
    }

    /// Put a return's «Принесено» list into the warehouse (2026-12-19,
    /// «📦 Викласти на склад»): each listed item as far as the bag still holds
    /// it and the warehouse has room, in the list's order — `HomeHaulMath.plan`,
    /// computed here from this call's own reads, so the plan and the write are
    /// one arithmetic. Worn rows and ladder weapons are never counted, as in
    /// `depositAll`; rows go oldest first and carry their `GearState`. Run it
    /// inside a transaction: it reads, then drains and adds.
    public static func deposit(listed: [HomeHaulMath.Line], for user: User, on db: any Database) async throws -> DepositListedResult {
        let cap = capForLevel(user.estateLevel)
        guard let userId = user.id else {
            return DepositListedResult(plan: HomeHaulMath.Plan(moves: [], left: []), used: 0, cap: cap)
        }
        let wanted = Set(listed.map(\.itemId))
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId ~~ Array(wanted))
            .sort(\.$createdAt, .ascending)
            .all()
            .filter { $0.equippedSlot == nil && !WeaponUpgradeCatalog.isUpgradable($0.itemId)
                && ItemCatalog.find($0.itemId) != nil }
        var inBag: [String: Int] = [:]
        for row in rows { inBag[row.itemId, default: 0] += row.quantity }
        var used = try await slotsUsed(for: user, on: db)
        let plan = HomeHaulMath.plan(listed: listed, inBag: inBag, room: cap - used)

        for move in plan.moves {
            var need = move.quantity
            for row in rows where row.itemId == move.itemId && need > 0 && row.quantity > 0 {
                let take = min(row.quantity, need)
                let state = row.gearState
                if take >= row.quantity {
                    try await row.delete(on: db)
                    row.quantity = 0    // a line listed twice must not find it again
                } else {
                    row.quantity -= take
                    try await row.save(on: db)
                }
                try await WarehouseEntry.add(move.itemId, quantity: take, to: user, on: db, carrying: state)
                need -= take
            }
            used += move.quantity - need
        }
        return DepositListedResult(plan: plan, used: used, cap: cap)
    }

    /// Move one unit of the item from the warehouse to the player's backpack.
    /// `.nothingToWithdraw` if the warehouse has zero of it; `.inventoryFull` if
    /// the backpack can't fit another row. Both failure modes leave state unchanged —
    /// the source row is only touched after the inventory side is pre-flighted.
    /// `entryId` names the exact gear row (2026-09-27), with no fallback to
    /// another copy — see `deposit`.
    @discardableResult
    public static func withdraw(itemId: String, entryId: UUID? = nil, for user: User, on db: any Database) async throws -> WithdrawResult {
        guard let item = ItemCatalog.find(itemId), let userId = user.id else { return .nothingToWithdraw }

        // Preflight: make sure the backpack can accept one more.
        guard try await InventoryEntry.canAccept(itemId, quantity: 1, for: user, on: db) else {
            return .inventoryFull
        }

        // Oldest row first, matching `WarehouseEntry.remove`. With per-instance
        // state on the row this is now observable — which piece comes back is
        // an answer, not an accident.
        let rows = try await WarehouseEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId, .equal, itemId)
            .sort(\.$createdAt, .ascending)
            .all()

        let picked: WarehouseEntry?
        if let entryId {
            picked = rows.first { $0.id == entryId }
        } else {
            picked = rows.first
        }
        guard let source = picked else { return .nothingToWithdraw }
        let state = source.gearState

        if item.stackable {
            if source.quantity <= 1 {
                try await source.delete(on: db)
            } else {
                source.quantity -= 1
                try await source.save(on: db)
            }
        } else {
            try await source.delete(on: db)
        }

        // Withdrawn items land in the backpack unequipped — player must go equip
        // them — and in exactly the condition they were stored in.
        try await InventoryEntry.add(itemId, quantity: 1, to: user, on: db, carrying: state)
        return .success
    }

    /// What putting a piece on straight from the warehouse did.
    public enum WearResult: Sendable {
        /// On. `stored` is the item that was in its slot and now lies on the
        /// warehouse in its stead — nil when the slot was empty.
        case worn(stored: String?)
        /// The row is gone (moved, taken apart) or cannot be worn: the list is
        /// the answer.
        case gone
    }

    /// Thrown inside `wear`'s transaction, which rolls it back.
    public enum WearError: Error {
        case notTransferable(String)
    }

    /// Put a piece on straight from the warehouse (2026-11-01, the owner's
    /// pick): the piece that was in its slot lies down on the warehouse IN ITS
    /// STEAD, so neither store needs room — the bag sees neither, and the
    /// warehouse holds as many units as before (one fewer when the slot was
    /// empty). One transaction: the two trade places, or nothing moves. Each
    /// keeps its tier, wear and enchant (`carrying:`), because a row that is
    /// re-created forgets everything it is not handed. Armour only in practice:
    /// a class weapon never reaches the warehouse, and a slot holding one is
    /// refused rather than storing it.
    public static func wear(warehouseRowId: UUID, for user: User, on db: any Database) async throws -> WearResult {
        guard let userId = user.id else { return .gone }
        let result: WearResult
        do {
            result = try await db.transaction { tx -> WearResult in
                guard let source = try await WarehouseEntry.query(on: tx)
                        .filter(\.$user.$id, .equal, userId)
                        .filter(\.$id, .equal, warehouseRowId)
                        .first(),
                      let item = ItemCatalog.find(source.itemId), let slot = item.slot else { return .gone }
                let state = source.gearState
                // Compared in memory, as `EquipmentService.equip` does: the
                // column is optional, and more than one stray occupant of a
                // slot is cleared the same way.
                let replaced = try await InventoryEntry.query(on: tx)
                    .filter(\.$user.$id, .equal, userId)
                    .all()
                    .filter { $0.equippedSlot == slot.rawValue }
                var stored: String?
                for row in replaced {
                    if WeaponUpgradeCatalog.isUpgradable(row.itemId) {
                        throw WearError.notTransferable(row.itemId)
                    }
                    try await WarehouseEntry.add(row.itemId, quantity: 1, to: user, on: tx, carrying: row.gearState)
                    stored = row.itemId
                    try await row.delete(on: tx)
                }
                if source.quantity > 1 {
                    source.quantity -= 1
                    try await source.save(on: tx)
                } else {
                    try await source.delete(on: tx)
                }
                let worn = InventoryEntry(userID: userId, itemId: item.id, quantity: 1, carrying: state)
                worn.equippedSlot = slot.rawValue
                try await worn.save(on: tx)
                return .worn(stored: stored)
            }
        } catch is WearError {
            return .gone
        }
        if case .worn = result {
            try await EquipmentService.recomputeBonuses(for: user, on: db)
            try await user.saveAndCache(in: db)
        }
        return result
    }

    /// Move `quantity` units of the item from the warehouse to the backpack
    /// in one shot. Fails atomically if the warehouse doesn't have enough or
    /// the backpack can't fit — both failure cases carry the limiting number
    /// so the caller can render a precise message. Caller is responsible for
    /// ensuring `quantity > 0`; the function treats `<= 0` as a no-op success.
    @discardableResult
    public static func withdrawN(itemId: String, quantity: Int, for user: User, on db: any Database) async throws -> WithdrawNResult {
        guard quantity > 0 else { return .success }
        guard ItemCatalog.find(itemId) != nil, let userId = user.id else {
            return .notEnoughInWarehouse(available: 0)
        }

        // Source preflight — refuse if warehouse can't cover the request.
        let available = try await WarehouseEntry.totalQuantity(of: itemId, for: userId, on: db)
        guard available >= quantity else {
            return .notEnoughInWarehouse(available: available)
        }

        // Destination preflight — refuse if backpack can't fit. Dev accounts
        // bypass the cap, mirroring `InventoryEntry.add` semantics. Anyone else
        // is told the number the take question quoted, «(вільно N)» (2026-11-04).
        let free = user.isDeveloper ? Int.max : try await InventoryEntry.freeSlots(for: user, on: db)
        guard free >= quantity else {
            return .inventoryFull(free: free)
        }

        // A non-stackable unit IS its row, tier and wear and enchant included,
        // so it moves through the single-unit path — the by-id bulk transfer
        // below would hand back N fresh pieces. The N-button only renders on
        // stackables today; routing instead of refusing keeps that a UI choice
        // rather than a rule this service quietly depends on.
        if let item = ItemCatalog.find(itemId), !item.stackable {
            for _ in 0..<quantity {
                switch try await withdraw(itemId: itemId, for: user, on: db) {
                case .success:
                    continue
                case .nothingToWithdraw:
                    let left = try await WarehouseEntry.totalQuantity(of: itemId, for: userId, on: db)
                    return .notEnoughInWarehouse(available: left)
                case .inventoryFull:
                    // The number «(вільно N)» quoted in the question (2026-11-04).
                    return .inventoryFull(free: try await InventoryEntry.freeSlots(for: user, on: db))
                }
            }
            return .success
        }

        // Both sides cleared — perform the transfer. `remove` already returns
        // `false` only when the available count drops below the request, but
        // we've already preflighted so a `false` here would be a race we can't
        // realistically resolve; treat it as the same insufficiency.
        let removed = try await WarehouseEntry.remove(itemId, quantity: quantity, from: user, on: db)
        guard removed else {
            let afterRace = try await WarehouseEntry.totalQuantity(of: itemId, for: userId, on: db)
            return .notEnoughInWarehouse(available: afterRace)
        }
        try await InventoryEntry.add(itemId, quantity: quantity, to: user, on: db)
        return .success
    }

    /// Move `quantity` units of the item from the backpack to the warehouse
    /// in one shot. Mirror of `withdrawN`. Atomic preflight: bag has at least
    /// `quantity` (counting only unequipped rows — equipped gear is "on the
    /// body" and not transferable, same rule as single-unit `deposit`), and
    /// warehouse has free slots for `quantity` units — with no developer
    /// exemption since 2026-09-09, as the code below says.
    @discardableResult
    public static func depositN(itemId: String, quantity: Int, for user: User, on db: any Database) async throws -> DepositNResult {
        guard quantity > 0 else { return .success }
        guard ItemCatalog.find(itemId) != nil, let userId = user.id else {
            return .notEnoughInBag(available: 0)
        }

        // Tiered weapons stay with the player — same design rule as `deposit`.
        // The N-flow button only renders on stackable items so this is a
        // defensive guard — keeps the service honest if a stale callback
        // ever reaches it.
        if WeaponUpgradeCatalog.isUpgradable(itemId) {
            return .notTransferable
        }

        // Source preflight — count only unequipped rows (gear that's worn
        // can't be deposited even if stackable in theory; safer to scope to
        // unequipped, matching single-unit `deposit` behaviour).
        let bagRows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId, .equal, itemId)
            .all()
        let available = bagRows.filter { $0.equippedSlot == nil }.reduce(0) { $0 + $1.quantity }
        guard available >= quantity else {
            return .notEnoughInBag(available: available)
        }

        // Destination preflight — refuse if the warehouse would overflow its
        // per-tier cap. No developer exemption (2026-09-09).
        let cap = capForLevel(user.estateLevel)
        let used = try await slotsUsed(for: user, on: db)
        let free = max(0, cap - used)
        guard free >= quantity else {
            return .warehouseFull(free: free)
        }

        // Non-stackables move one row at a time so their state travels with
        // them — mirror of `withdrawN`, and the same reasoning.
        if let item = ItemCatalog.find(itemId), !item.stackable {
            for _ in 0..<quantity {
                switch try await deposit(itemId: itemId, for: user, on: db) {
                case .success:
                    continue
                case .nothingToDeposit:
                    let bagNow = try await InventoryEntry.query(on: db)
                        .filter(\.$user.$id, .equal, userId)
                        .filter(\.$itemId, .equal, itemId)
                        .all()
                    return .notEnoughInBag(available: bagNow.filter { $0.equippedSlot == nil }.reduce(0) { $0 + $1.quantity })
                case .warehouseFull:
                    let usedNow = try await slotsUsed(for: user, on: db)
                    return .warehouseFull(free: max(0, cap - usedNow))
                case .notTransferable:
                    return .notTransferable
                }
            }
            return .success
        }

        // Both sides cleared — drain the bag, fill the warehouse. Same race
        // caveat as `withdrawN`: if a parallel update drains the bag between
        // preflight and `remove`, we report the post-race count.
        let removed = try await InventoryEntry.remove(itemId, quantity: quantity, from: user, on: db)
        guard removed else {
            let afterRace = try await InventoryEntry.totalQuantity(of: itemId, for: userId, on: db)
            return .notEnoughInBag(available: afterRace)
        }
        try await WarehouseEntry.add(itemId, quantity: quantity, to: user, on: db)
        return .success
    }
}
