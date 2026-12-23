//
//  Recipe.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.05.2026.
//
//  Static crafting catalog used by the Workshop (Phase 5.2). Recipes live in
//  code, not the DB — same convention as `ItemCatalog` and `EnemyCatalog`.
//
//  Four categories:
//    🔥 Forge   — smelting / metalwork (Iron Lump → Iron Ingot)
//    🧵 Tannery — the Forester armour's PATTERNS: what each piece is made of.
//                 Nobody crafts armour since 2026-09-28 (the Master is the only
//                 source); salvage still reads these to know what a piece
//                 gives back, which is the whole reason they are kept.
//    🍳 Kitchen — cooked food (Phase 5.2.1, gated by per-user learned set)
//    🧪 Tincture — the fortune teller's: she brews them for a fee, from the bag
//                 alone, through `TinctureService`, never `CraftingService`.
//
//  All the others pull inputs from the player's inventory + warehouse pool
//  (inventory drained first to free slots) and deposit the output into the
//  inventory. See `CraftingService`.
//
//  Forge recipes are always available. Kitchen recipes are gated by
//  `LearnedRecipe`, and a player comes by one of two ways: it is in
//  `starterRecipeIds` (cookable from day one, no DB row), or an NPC teaches it
//  — the `unlocks` ladder below, paid out by that NPC's daily job. The
//  recipe-scroll artifacts this used to run on were deleted on 2026-09-18:
//  nothing ever granted one, so five dishes were unreachable for months.
//

import Foundation

// MARK: - Recipe Category

public enum RecipeCategory: String, Codable, CaseIterable, Sendable {
    case forge      // Smelting and metalwork
    case tannery    // Leather and hide
    case kitchen    // Cooked food: starter set ∪ what an NPC has taught
    case tincture   // The fortune teller's: she brews, in the capital (`TinctureService`)
    /// The furnace's smelt (2026-11-11, `spec-progression.md` §9.6): the mine's
    /// ore and boards into iron, made through the craft funnel in batches like
    /// the kitchen's. On the workshop's list beside the ingot since 2026-11-12,
    /// when the owner took away the furnace's own screen; the category keeps
    /// its words («🔥 Виплавити», «Виплавлено») and its batches.
    case furnace

    /// Whether the player can MAKE this. False for the tannery since
    /// 2026-09-28, on the owner's call: armour comes from the Master alone, and
    /// the patterns stay only so salvage knows what a piece is made of. Every
    /// craft path asks this — the workshop list, the recipe-detail callback (a
    /// stale button in chat must not open a craft screen) and
    /// `CraftingService.craft` itself, which is what the [Craft] callback reaches.
    public var isCraftable: Bool {
        switch self {
        case .forge, .kitchen, .furnace: return true
        // She brews them, from the bag, for a fee: `CraftingService.craft`
        // draws on the warehouse and charges nothing, so it refuses them.
        case .tannery, .tincture: return false
        }
    }

    /// The estate level the room that makes this opens at (`EstateTierGates`):
    /// the kitchen at T2, the workshop — the ingot and the furnace's smelt — at
    /// T3; nil for what no room of the estate makes. Every card and tap behind
    /// the room's door asks it (2026-12-06): the door was gated and the cards
    /// behind it were not, so an old card left in chat by the game before a
    /// wipe smelted ore at T1.
    public var roomTier: Int? {
        switch self {
        case .forge, .tannery, .furnace: return EstateTierGates.workshop
        case .kitchen:                   return EstateTierGates.kitchen
        case .tincture:                  return nil
        }
    }

    /// Recipes in this category require the player to learn them first — from
    /// the starter set or from an NPC. An unlearned dish is not listed; the
    /// smelt is (2026-12-23), and its button says who teaches it: the Master,
    /// once the workshop stands (`MasterSmeltService.lesson`).
    public var requiresLearning: Bool {
        switch self {
        case .forge, .tannery, .tincture: return false
        case .kitchen, .furnace:          return true
        }
    }

    /// The modal of a tap on a recipe not learned yet.
    public var notLearnedAlertKey: String {
        self == .furnace ? "furnace.alert.not_learned" : "kitchen.alert.not_learned"
    }

    /// Callback data for the "Back" button on a recipe-detail screen — sends
    /// the player back to the list view of the right room (Workshop or Kitchen).
    public var backCallbackData: String {
        switch self {
        case .forge, .tannery, .furnace: return "estate:home:workshop"
        case .kitchen:                   return "estate:home:kitchen"
        case .tincture:                  return "tincture:open"
        }
    }

    /// Locale key for the action verb on the detail screen's primary button —
    /// "Craft" in the Workshop, "Cook" in the Kitchen.
    public var actionButtonKey: String {
        switch self {
        case .forge, .tannery: return "workshop.detail.button.craft"
        case .kitchen:         return "kitchen.detail.button.cook"
        case .tincture:        return "tincture.button.brew"
        case .furnace:         return "furnace.detail.button.smelt"
        }
    }

    /// Locale key for the success status banner shown after a successful
    /// craft. "Crafted ..." for Workshop, "Cooked ..." for Kitchen — "forged"
    /// reads strangely for a kitchen pot, so the verb tracks the room.
    public var craftedAlertKey: String {
        switch self {
        case .forge, .tannery: return "workshop.alert.crafted"
        case .kitchen:         return "kitchen.alert.cooked"
        case .tincture:        return "tincture.brewed"
        case .furnace:         return "furnace.alert.smelted"
        }
    }

    /// Same banner for a craft that landed in the WAREHOUSE because the bag had
    /// no room. A sibling key rather than an interpolated destination: both
    /// templates already end in the place the item went, and a player reads the
    /// whole line, not a variable inside it.
    public var craftedToWarehouseAlertKey: String {
        switch self {
        case .forge, .tannery: return "workshop.alert.crafted_warehouse"
        case .kitchen:         return "kitchen.alert.cooked_warehouse"
        // The capital has no warehouse: a tincture goes to the bag or not at all.
        case .tincture:        return "tincture.brewed"
        case .furnace:         return "furnace.alert.smelted_warehouse"
        }
    }

    /// Whether a craft makes several at once from its card — the kitchen's
    /// «🍳 ×5» / «🍳 Усі (N)» (2026-11-04) and the furnace's «🔥 ×5» / «🔥 Усі (N)»
    /// (2026-11-11). The workshop makes one at a time.
    public var batches: Bool { self == .kitchen || self == .furnace }

    /// The icon a batch button leads with — prepended in Swift, because a
    /// two-unit emoji ahead of `%{count}` breaks Lingo's interpolation.
    public var batchIcon: String { self == .furnace ? "🔥" : "🍳" }

    /// The banner of a batch that split between the bag and the warehouse —
    /// the only craft that can.
    public var craftedSplitAlertKey: String {
        self == .furnace ? "furnace.alert.smelted_split" : "kitchen.alert.cooked_split"
    }
}

// MARK: - Ingredient / Output

public struct RecipeIngredient: Sendable {
    public let itemId: String
    public let quantity: Int

    public init(_ itemId: String, _ quantity: Int) {
        self.itemId = itemId
        self.quantity = quantity
    }
}

public struct RecipeOutput: Sendable {
    public let itemId: String
    public let quantity: Int

    public init(_ itemId: String, _ quantity: Int = 1) {
        self.itemId = itemId
        self.quantity = quantity
    }
}

// MARK: - Recipe

public struct Recipe: Sendable {
    public let id: String
    public let category: RecipeCategory
    public let inputs: [RecipeIngredient]
    public let output: RecipeOutput
    /// What the fortune teller charges; 0 everywhere else.
    public let silverFee: Int

    public init(id: String, category: RecipeCategory, inputs: [RecipeIngredient], output: RecipeOutput,
                silverFee: Int = 0) {
        self.id = id
        self.category = category
        self.inputs = inputs
        self.output = output
        self.silverFee = silverFee
    }
}

// MARK: - Catalog

/// Façade over the live content snapshot. Recipes and the starter set now live
/// in `content/data/recipes.json`.
public enum RecipeCatalog {
    public static var all: [Recipe] { Catalogs.current.recipes }

    /// Recipes a fresh player can cook without being taught them.
    public static var starterRecipeIds: Set<String> { Catalogs.current.starterRecipeIds }

    /// The rungs NPCs teach recipes along, in file order.
    public static var unlocks: [RecipeUnlockDTO] { Catalogs.current.recipeUnlocks }

    /// The recipe `npc` owes this player next, or nil when nothing is pending.
    ///
    /// Delegates to `RecipeUnlockDTO.next` rather than filtering here: the quest
    /// board quotes this before the player takes the job and the payout acts on
    /// it afterwards, so there is one implementation and no second reading.
    ///
    /// `known` is the player's `LearnedRecipe` set, which does NOT contain the
    /// starters — and does not need to. A starter on the ladder is a validator
    /// error, so a bundle carrying one never installs.
    public static func nextUnlock(npc: QuestNPC, estateTier: Int, known: Set<String>) -> RecipeUnlockDTO? {
        RecipeUnlockDTO.next(in: unlocks, npc: npc.rawValue, estateTier: estateTier, known: known)
    }

    public static func find(_ id: String) -> Recipe? {
        return Catalogs.current.recipesById[id]
    }

    public static func recipes(in category: RecipeCategory) -> [Recipe] {
        return all.filter { $0.category == category }
    }
}
