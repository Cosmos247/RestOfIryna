//
//  InventoryEntry.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.04.2026.
//
//  One row per item stack per user. Stackable items are merged into a single
//  row by the `add` helper; non-stackable items (gear) occupy a row each.
//

import Fluent
import Foundation

/// The per-instance state a gear row carries that its item id does NOT imply:
/// upgrade tier, wear and enchant. It exists as a VALUE so a piece can move
/// between the backpack and the warehouse without the move resetting it — a
/// warehouse round-trip used to hand back a fresh 30/30 unenchanted piece,
/// which repaired worn armor for free (undoing the max shave that is the only
/// reason gear wears out at all) and burned the enchant without a word.
/// `TradeService` never had the problem: it reassigns the row's owner instead
/// of re-creating it, which is the same rule stated a different way.
public struct GearState: Sendable, Equatable {
    public var tier: Int
    public var durability: Int
    public var maxDurability: Int
    public var enchantLevel: Int

    public init(tier: Int, durability: Int, maxDurability: Int, enchantLevel: Int) {
        self.tier = tier
        self.durability = durability
        self.maxDurability = maxDurability
        self.enchantLevel = enchantLevel
    }

    /// What a brand-new row of `itemId` is stamped with: tier 1, full
    /// durability, no enchant. The durability is the ITEM's
    /// (`GearConditionService.startingDurability(for:)`) — 0/0 for anything a
    /// fight does not wear. Until 2026-10-05 it was one tuning number for every
    /// row, so this took no item; a piece's durability can now differ from the
    /// next one's, and a row cannot be stamped without knowing which it is.
    public static func fresh(for itemId: String) -> GearState {
        let start = GearConditionService.startingDurability(for: itemId)
        return GearState(tier: 1, durability: start, maxDurability: start, enchantLevel: 0)
    }
}

final public class InventoryEntry: Model, @unchecked Sendable {
    public static let schema = "inventory"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    @Field(key: "item_id")
    public var itemId: String

    @Field(key: "quantity")
    public var quantity: Int

    /// When non-nil, this stack is equipped to the named EquipmentSlot (raw value).
    /// Nil means the item is just carried in the backpack.
    @Field(key: "equipped_slot")
    public var equippedSlot: String?

    /// Upgrade tier for items that participate in `WeaponUpgradeCatalog` —
    /// the three class starter weapons. Defaults to 1 for every row, so
    /// non-tiered items just ignore the column. Bumped by `WeaponUpgradeService`
    /// when the player upgrades the weapon at the Workshop.
    @Field(key: "tier")
    public var tier: Int

    /// Phase 6.5 — gear durability. Drains with every fight (see
    /// `GearConditionService`) for armor and the main-hand weapon. At 0: armor is
    /// "broken" (no stats), the weapon keeps half its stats. Repair restores full
    /// at the Master — armor's `maxDurability` is shaved 1 each time (it wears
    /// out), the weapon's max holds (per-tier 30→180, never shaved). `init`
    /// stamps the item's own starting durability (`GearState.fresh(for:)`) —
    /// the item's `maxDurability`, a weapon's tier 1, and 0/0 for rows nothing
    /// wears; a weapon's ceiling then moves with its tier.
    /// Other rows never drain.
    @Field(key: "durability")
    public var durability: Int

    @Field(key: "max_durability")
    public var maxDurability: Int

    /// Phase 6.5 — permanent armor enchant level (0…`MasterCatalog.enchantCap`).
    /// Scales every stat the piece carries by `1 + 4% × level` (Phase 6) —
    /// a percentage of the item's own budget, never flat points. Bought at the
    /// Master for silver + materials. Weapons stay at 0 (gem inlay later).
    @Field(key: "enchant_level")
    public var enchantLevel: Int

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    public var updatedAt: Date?

    public init() {}

    public init(userID: UUID, itemId: String, quantity: Int, carrying state: GearState? = nil) {
        let state = state ?? .fresh(for: itemId)
        self.$user.id = userID
        self.itemId = itemId
        self.quantity = quantity
        self.tier = state.tier
        self.durability = state.durability
        self.maxDurability = state.maxDurability
        self.enchantLevel = state.enchantLevel
    }

    /// This row's per-instance state as a value, so it can be handed to the
    /// warehouse table and back without a reset.
    public var gearState: GearState {
        get { GearState(tier: tier, durability: durability, maxDurability: maxDurability, enchantLevel: enchantLevel) }
        set {
            tier = newValue.tier
            durability = newValue.durability
            maxDurability = newValue.maxDurability
            enchantLevel = newValue.enchantLevel
        }
    }
}

// MARK: - Errors

public enum InventoryError: Error, Sendable {
    case unknownItem(String)
    case userNotPersisted
    case inventoryFull
}

// MARK: - Helpers (add / remove / has / list)

extension InventoryEntry {
    /// Per-user backpack slot cap. Driven by `User.bagTier` via `BagCatalog`
    /// — T1 starts at 25, T6 caps at 85. Each unit takes a slot (`bread × 50`
    /// occupies 50). Equipped gear rows don't count — they're "on the body"
    /// rather than in the bag.
    public static func slotCap(for user: User) -> Int {
        return BagCatalog.capForTier(user.bagTier)
    }

    /// Total units in the user's backpack (sum of `quantity` across all
    /// non-equipped rows). Per-unit accounting was the deliberate switch on
    /// 2026-05-12 — one stack-row used to be one slot; now `flour × 8` costs
    /// 8 slots, matching most RPG inventory feels.
    public static func slotsUsed(for user: User, on db: any Database) async throws -> Int {
        guard let userId = user.id else { return 0 }
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .all()
        return rows.filter { $0.equippedSlot == nil }.reduce(0) { $0 + $1.quantity }
    }

    /// The bag's free room in units — the cap less what is used, never below
    /// zero. The one reading behind every «вільно N» (2026-11-04, the players'
    /// ask: the bag screen, the trail bag, the warehouse's «взяти в сумку» and
    /// the trader's «купити» questions) and behind the two refusals that answer
    /// those questions, so a prompt and the refusal under it quote one number.
    /// A developer's bag has no real ceiling; this still reads the cap.
    public static func freeSlots(used: Int, for user: User) -> Int {
        max(0, slotCap(for: user) - used)
    }

    /// `freeSlots(used:for:)` for a screen that has not counted the bag itself.
    public static func freeSlots(for user: User, on db: any Database) async throws -> Int {
        freeSlots(used: try await slotsUsed(for: user, on: db), for: user)
    }

    /// True if adding `quantity` units of the item would fit. Per-unit
    /// counting means stackable and non-stackable items follow the same
    /// rule: `used + quantity <= cap`. Developer accounts always accept.
    public static func canAccept(_ itemId: String, quantity: Int = 1, for user: User, on db: any Database) async throws -> Bool {
        guard quantity > 0 else { return true }
        guard ItemCatalog.find(itemId) != nil, user.id != nil else { return false }

        // Dev bypass: cap is still shown in UI but never enforced.
        if user.isDeveloper { return true }

        let used = try await slotsUsed(for: user, on: db)
        return used + quantity <= slotCap(for: user)
    }

    /// How many of `quantity` units `add` would accept right now — all of
    /// them, some, or none. The same arithmetic as `add`'s own guard (units,
    /// `used + n <= cap`, developers unbounded), so `add(itemId, quantity:
    /// unitsThatFit(…))` can never throw `.inventoryFull` for want of room.
    ///
    /// For a find that is LOST when it does not fit (the forest's foraging and
    /// kill drops): asking `canAccept` for the whole pile turned one free slot
    /// and a find of two into nothing picked and the slot still free.
    public static func unitsThatFit(_ itemId: String, upTo quantity: Int, for user: User, on db: any Database) async throws -> Int {
        guard quantity > 0 else { return 0 }
        guard ItemCatalog.find(itemId) != nil, user.id != nil else { return 0 }
        if user.isDeveloper { return quantity }

        let used = try await slotsUsed(for: user, on: db)
        return min(quantity, max(0, slotCap(for: user) - used))
    }

    /// Add an item to a user's inventory. Stackable items merge into an existing row;
    /// non-stackable items create a new row per unit. Throws `InventoryError.inventoryFull`
    /// if the slot cap would be exceeded — caller must surface that to the UI.
    /// Developer accounts skip the cap check entirely.
    ///
    /// `carrying` stamps the per-instance state onto every row this call
    /// CREATES (a stackable merge has no new row to stamp). Pass it whenever
    /// the unit is coming back from somewhere it was stored rather than being
    /// minted — otherwise a worn, enchanted piece returns as a fresh one. Nil
    /// mints: `GearState.fresh(for:)`, the item's own starting durability.
    public static func add(_ itemId: String, quantity: Int = 1, to user: User, on db: any Database,
                           carrying state: GearState? = nil) async throws {
        guard quantity > 0 else { return }
        guard let item = ItemCatalog.find(itemId) else {
            throw InventoryError.unknownItem(itemId)
        }
        guard let userId = user.id else {
            throw InventoryError.userNotPersisted
        }

        // Per-unit cap check — same rule for stackable and non-stackable.
        // Devs bypass: count grows past cap and UI just shows the overflow.
        if !user.isDeveloper {
            let used = try await slotsUsed(for: user, on: db)
            guard used + quantity <= slotCap(for: user) else { throw InventoryError.inventoryFull }
        }

        if item.stackable {
            if let existing = try await InventoryEntry.query(on: db)
                .filter(\.$user.$id, .equal, userId)
                .filter(\.$itemId, .equal, itemId)
                .first() {
                existing.quantity += quantity
                try await existing.save(on: db)
                return
            }
            try await InventoryEntry(userID: userId, itemId: itemId, quantity: quantity, carrying: state).save(on: db)
        } else {
            // Non-stackable — each unit is its own row.
            for _ in 0..<quantity {
                try await InventoryEntry(userID: userId, itemId: itemId, quantity: 1, carrying: state).save(on: db)
            }
        }
    }

    /// Remove `quantity` of an item from inventory. Returns `false` if the user
    /// doesn't have enough — in that case nothing is changed.
    @discardableResult
    public static func remove(_ itemId: String, quantity: Int = 1, from user: User, on db: any Database) async throws -> Bool {
        guard quantity > 0 else { return true }
        guard let userId = user.id else { return false }

        let available = try await totalQuantity(of: itemId, for: userId, on: db)
        guard available >= quantity else { return false }

        var remaining = quantity
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId, .equal, itemId)
            .sort(\.$createdAt, .ascending)
            .all()

        for row in rows {
            if remaining == 0 { break }
            if row.quantity <= remaining {
                remaining -= row.quantity
                try await row.delete(on: db)
            } else {
                row.quantity -= remaining
                remaining = 0
                try await row.save(on: db)
            }
        }
        return true
    }

    /// What a death takes: every backpack row EXCEPT the bound class weapon.
    ///
    /// Equipped gear always survived a death. The hole was the starter weapon
    /// sitting in the bag rather than on the body: it is bound on every other
    /// path — the warehouse answers `.notTransferable`, a trade skips it, the
    /// market and the guild vault take stackables only — and it is granted once
    /// at registration with no shop selling a second one. So a death that ate
    /// the only copy in existence destroyed it permanently, and one tap on
    /// «❌ Зняти» plus one bad step was the whole distance between a worn
    /// weapon and a character who can never be armed again. Reported
    /// 2026-09-17 by the account it happened to; the 09-08 dump still had the
    /// row (`gear.simple_bow`, main_hand, 9/30) that is no longer anywhere.
    ///
    /// Both death paths call THIS one — the active walk and the passive report
    /// — for the reason every funnel in this codebase exists: a wipe each
    /// caller filters for itself is a wipe one caller forgets to filter.
    ///
    /// Returns WHAT it destroyed (2026-09-27), not how many rows: the death
    /// screen names the loss instead of saying "the forest took everything".
    /// One line per item and tier, largest loss first.
    ///
    /// Which rows go is `isTakenByDeath`, which the forest edge asks too
    /// (2026-10-22): the armour it warns about is exactly the armour this takes.
    ///
    /// Сонна настоянка (2026-11-07): under its ward a death takes nothing and
    /// spends the ward. It lives here for the same reason the wipe does, so no
    /// caller can forget it; the caller saves `user`, as it does for the HP.
    ///
    /// The Compass (2026-12-17, `spec-compass.md` §3.1): what a death takes is
    /// laid on `km` — the stash a walk with a Compass finds — instead of being
    /// destroyed, in ONE transaction with the delete. `km` is nil for a death
    /// that leaves no stash (a holiday's manor has no km of the forest), and no
    /// default: each caller says which it is. A warded death or an empty bag
    /// leaves the older stash as it was.
    @discardableResult
    public static func wipeOnDeath(for user: User, km: Int?, on db: any Database) async throws -> DeathWipeResult {
        if user.sleepWard {
            user.sleepWard = false
            return DeathWipeResult(lost: [], warded: true)
        }
        guard let userId = user.id else { return DeathWipeResult(lost: [], warded: false) }
        return try await db.transaction { tx in
            let rows = try await InventoryEntry.query(on: tx)
                .filter(\.$user.$id, .equal, userId)
                .all()
            let taken = rows.filter(\.isTakenByDeath)
            if let km {
                try await DeathStashService.lay(taken, km: km, userId: userId, on: tx)
            }
            for row in taken {
                try await row.delete(on: tx)
            }
            return DeathWipeResult(lost: losses(of: taken), warded: false)
        }
    }

    /// What a death did to the bag: what it took, and whether the ward stopped it.
    public struct DeathWipeResult: Sendable {
        public let lost: [DeathLoss]
        public let warded: Bool
    }

    /// What a death would take right now, named the way the death screen will
    /// name it — the manor's gate asks before the player steps in (2026-10-29).
    public static func deathPreview(for user: User, on db: any Database) async throws -> [DeathLoss] {
        guard let userId = user.id else { return [] }
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .all()
        return losses(of: rows.filter(\.isTakenByDeath))
    }

    /// One line per item and tier, largest loss first — the wipe's report and
    /// its preview, so the two cannot list one bag two ways.
    private static func losses(of rows: [InventoryEntry]) -> [DeathLoss] {
        var lost: [String: DeathLoss] = [:]
        for row in rows {
            let key = "\(row.itemId)#\(row.tier)"
            let prior = lost[key]?.quantity ?? 0
            lost[key] = DeathLoss(itemId: row.itemId, tier: row.tier, quantity: prior + row.quantity)
        }
        return lost.values.sorted {
            if $0.quantity != $1.quantity { return $0.quantity > $1.quantity }
            if $0.itemId != $1.itemId { return $0.itemId < $1.itemId }
            return $0.tier < $1.tier
        }
    }

    /// Whether a death takes this row (`DeathWipe.takes`): not worn, and not
    /// the bound class weapon. `wipeOnDeath` and the forest edge's warning both
    /// ask it.
    public var isTakenByDeath: Bool {
        DeathWipe.takes(isWorn: equippedSlot != nil, isBoundWeapon: WeaponUpgradeCatalog.isUpgradable(itemId))
    }

    /// One line of what a death took. The tier rides along because an item id
    /// alone cannot name a row (`CLAUDE.md` § the weapon ladder).
    public struct DeathLoss: Sendable, Equatable {
        public let itemId: String
        public let tier: Int
        public let quantity: Int
    }

    /// True if the user has at least `quantity` of the item.
    public static func has(_ itemId: String, quantity: Int = 1, user: User, on db: any Database) async throws -> Bool {
        guard let userId = user.id else { return false }
        let total = try await totalQuantity(of: itemId, for: userId, on: db)
        return total >= quantity
    }

    /// Total quantity of a specific item across all rows for a user.
    public static func totalQuantity(of itemId: String, for userId: UUID, on db: any Database) async throws -> Int {
        let rows = try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$itemId, .equal, itemId)
            .all()
        return rows.reduce(0) { $0 + $1.quantity }
    }

    /// All inventory rows for a user (unordered).
    public static func list(for user: User, on db: any Database) async throws -> [InventoryEntry] {
        guard let userId = user.id else { return [] }
        return try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .all()
    }
}
