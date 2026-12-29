//
//  ContentValidator.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Pure, DB-free, Foundation-only. The same entry point runs at bot boot and in
//  the `roi-content validate` CLI, so a check can never be enforced in one and
//  skipped in the other.
//
//  Phase 0 covers identity, referential integrity, localization and the
//  time-scale guard. Budget-curve and economic-invariant rules land with the
//  tuning tables (Phase 4) and rarity/sets (Phase 6).
//

import Foundation

public enum ContentValidator {

    /// `strict` promotes every warning to an error. Release builds and CI run
    /// strict; local balance iteration does not.
    public static func validate(
        _ bundle: ContentBundle,
        localizations: LocaleIndex? = nil,
        strict: Bool = false
    ) -> ContentReport {
        var issues: [ContentIssue] = []

        issues += validateIdentity(bundle)
        issues += validateEnums(bundle)
        issues += validateReferences(bundle)
        issues += validateWeaponLadders(bundle)
        issues += validateDurability(bundle)
        issues += validateUpgradeLadders(bundle)
        issues += validateCapital(bundle)
        issues += validateEstateAndNPCs(bundle)
        issues += validateTime(bundle)
        issues += validateTuning(bundle)
        issues += validateBestiary(bundle)
        issues += validateZones(bundle)
        issues += validateBudget(bundle)
        issues += validateKingChain(bundle)
        issues += validateTrainingGround(bundle)
        issues += validateTreasury(bundle)
        issues += validateReferrals(bundle)
        issues += validateStable(bundle)
        issues += validateEvents(bundle)
        if let localizations {
            issues += validateLocalization(bundle, localizations)
        }

        if strict {
            issues = issues.map {
                $0.severity == .warning
                    ? ContentIssue(severity: .error, file: $0.file, path: $0.path, id: $0.id, rule: $0.rule, message: $0.message)
                    : $0
            }
        }
        return ContentReport(issues: issues)
    }

    // MARK: - Identity

    private static func validateIdentity(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []

        issues += duplicates(bundle.items.map(\.id), file: "items.json", collection: "items")
        issues += duplicates(bundle.enemies.map(\.id), file: "enemies.json", collection: "enemies")
        issues += duplicates(bundle.recipes.map(\.id), file: "recipes.json", collection: "recipes")

        for (index, item) in bundle.items.enumerated() {
            let path = "items[\(index)]"
            let isGear = item.type == "gear"

            if isGear && item.slot == nil {
                issues.append(.init(severity: .error, file: "items.json", path: path, id: item.id,
                                    rule: "identity.gear.missing_slot",
                                    message: "type is \"gear\" but no slot is set"))
            }
            if !isGear && item.slot != nil {
                issues.append(.init(severity: .error, file: "items.json", path: path, id: item.id,
                                    rule: "identity.slot.on_non_gear",
                                    message: "slot is set but type is \"\(item.type)\""))
            }
            // Gear carries per-row tier, durability and enchant level, so the
            // model requires exactly one inventory row per physical piece.
            if isGear && item.stackable {
                issues.append(.init(severity: .error, file: "items.json", path: path, id: item.id,
                                    rule: "identity.gear.stackable",
                                    message: "gear must not be stackable — per-row tier/durability/enchant assumes one row per piece"))
            }
            if item.tier < 0 {
                issues.append(.init(severity: .error, file: "items.json", path: path, id: item.id,
                                    rule: "identity.tier.negative",
                                    message: "tier must be >= 0, found \(item.tier)"))
            }
            for (effectIndex, effect) in item.effects.enumerated() where effect.amount <= 0 {
                issues.append(.init(severity: .warning, file: "items.json", path: "\(path).effects[\(effectIndex)]", id: item.id,
                                    rule: "identity.effect.non_positive",
                                    message: "\(effect.kind.rawValue) amount is \(effect.amount)"))
            }
            // A tincture's effects (2026-11-07). The bag's many-portion button
            // and the 🏕 governor read a food's flat numbers alone, so a share or
            // a ward on a dish would be a meal only half the game can see.
            for (effectIndex, effect) in item.effects.enumerated() {
                let tinctureOnly = effect.kind == .restoreVigorPercent || effect.kind == .restoreHPPercent
                    || effect.kind == .sleepWard || effect.kind == .vigorThrift
                if tinctureOnly && item.type != "potion" {
                    issues.append(.init(severity: .error, file: "items.json", path: "\(path).effects[\(effectIndex)]", id: item.id,
                                        rule: "tincture.effect_off_a_tincture",
                                        message: "\(effect.kind.rawValue) is a tincture's effect, and this item's type is \"\(item.type)\""))
                }
                if (effect.kind == .restoreVigorPercent || effect.kind == .restoreHPPercent),
                   !(1...100).contains(effect.amount) {
                    issues.append(.init(severity: .error, file: "items.json", path: "\(path).effects[\(effectIndex)]", id: item.id,
                                        rule: "tincture.percent_range",
                                        message: "\(effect.kind.rawValue) is a percentage of a pool, found \(effect.amount)"))
                }
                if effect.kind == .vigorThrift {
                    // A chance in percent: at 100 an hour of the forest is free.
                    if !(1...99).contains(effect.amount) {
                        issues.append(.init(severity: .error, file: "items.json", path: "\(path).effects[\(effectIndex)]", id: item.id,
                                            rule: "tincture.thrift_range",
                                            message: "vigor_thrift is a percent chance to spend nothing (1–99), found \(effect.amount)"))
                    }
                    if (effect.seconds ?? 0) <= 0 {
                        issues.append(.init(severity: .error, file: "items.json", path: "\(path).effects[\(effectIndex)]", id: item.id,
                                            rule: "tincture.thrift_no_duration",
                                            message: "vigor_thrift names how long it runs in seconds"))
                    }
                }
            }
        }

        for (index, enemy) in bundle.enemies.enumerated() {
            let path = "enemies[\(index)]"
            if let depth = enemy.depth, depth.closedRange == nil {
                issues.append(.init(severity: .error, file: "enemies.json", path: "\(path).depth", id: enemy.id,
                                    rule: "identity.range.inverted",
                                    message: "depth min \(depth.min) is greater than max \(depth.max)"))
            }
            if enemy.stats.hp <= 0 {
                issues.append(.init(severity: .error, file: "enemies.json", path: "\(path).stats.hp", id: enemy.id,
                                    rule: "identity.enemy.hp",
                                    message: "hp must be positive, found \(enemy.stats.hp)"))
            }
            for (lootIndex, drop) in enemy.loot.enumerated() {
                if drop.chance < 0 || drop.chance > 1 {
                    issues.append(.init(severity: .error, file: "enemies.json", path: "\(path).loot[\(lootIndex)]", id: enemy.id,
                                        rule: "identity.loot.chance_range",
                                        message: "chance \(drop.chance) is outside 0…1"))
                }
                if drop.quantity.min < 1 || drop.quantity.max < drop.quantity.min {
                    issues.append(.init(severity: .error, file: "enemies.json", path: "\(path).loot[\(lootIndex)]", id: enemy.id,
                                        rule: "identity.loot.quantity",
                                        message: "a drop would hand over \(drop.quantity.min)...\(drop.quantity.max) — both ends must be at least 1, the lower first"))
                }
            }
        }

        for (index, recipe) in bundle.recipes.enumerated() {
            let path = "recipes[\(index)]"
            if recipe.inputs.isEmpty {
                issues.append(.init(severity: .error, file: "recipes.json", path: path, id: recipe.id,
                                    rule: "identity.recipe.no_inputs",
                                    message: "recipe has no inputs"))
            }
            for (inputIndex, input) in recipe.inputs.enumerated() where input.quantity < 1 {
                issues.append(.init(severity: .error, file: "recipes.json", path: "\(path).inputs[\(inputIndex)]", id: recipe.id,
                                    rule: "identity.recipe.quantity",
                                    message: "quantity must be >= 1, found \(input.quantity)"))
            }
            if recipe.output.quantity < 1 {
                issues.append(.init(severity: .error, file: "recipes.json", path: "\(path).output", id: recipe.id,
                                    rule: "identity.recipe.quantity",
                                    message: "output quantity must be >= 1, found \(recipe.output.quantity)"))
            }
            // The fortune teller's recipes (2026-11-07): she alone charges, so a
            // fee anywhere else is a number nothing reads, and a tincture with
            // none would be brewed for free by an omission.
            if recipe.category == "tincture" {
                if recipe.silverFee == nil || (recipe.silverFee ?? 0) < 0 {
                    issues.append(.init(severity: .error, file: "recipes.json", path: path, id: recipe.id,
                                        rule: "tincture.fee_missing",
                                        message: "a tincture names what the fortune teller charges in silverFee"))
                }
                if let output = bundle.items.first(where: { $0.id == recipe.output.itemId }), output.type != "potion" {
                    issues.append(.init(severity: .error, file: "recipes.json", path: "\(path).output", id: recipe.id,
                                        rule: "tincture.output_not_a_tincture",
                                        message: "\(output.id) is a \(output.type); the bag lists tinctures under potion"))
                }
            } else if recipe.silverFee != nil {
                issues.append(.init(severity: .warning, file: "recipes.json", path: path, id: recipe.id,
                                    rule: "tincture.fee_unread",
                                    message: "only a tincture reads silverFee; the \(recipe.category) charges nothing"))
            }
        }

        return issues
    }

    /// Reported rather than trapped: `GameContent` de-duplicates with
    /// `uniquingKeysWith:` so a duplicate cannot crash the bot, but it must
    /// never reach `install` either.
    private static func duplicates(_ ids: [String], file: String, collection: String) -> [ContentIssue] {
        var seen: Set<String> = []
        var reported: Set<String> = []
        var issues: [ContentIssue] = []
        for (index, id) in ids.enumerated() {
            if seen.contains(id), !reported.contains(id) {
                reported.insert(id)
                issues.append(.init(severity: .error, file: file, path: "\(collection)[\(index)]", id: id,
                                    rule: "identity.duplicate_id",
                                    message: "id appears more than once"))
            }
            seen.insert(id)
        }
        return issues
    }

    // MARK: - Enumerated values

    /// DTOs decode `type`, `slot` and `category` as plain `String` on purpose —
    /// a tolerant decode lets the validator report a typo with the record's id
    /// instead of failing the whole file with a coding path. That tolerance is
    /// only safe because this pass checks the values against the domain enums.
    ///
    /// `EquipmentSlot` is the shared enum in `Vocabulary.swift` since Phase 8 —
    /// this pass and `validateBudget` used to carry their own transcription of
    /// its eight cases, which is one copy too many for a list the simulator
    /// also needs. `itemTypes` and `recipeCategories` are still transcribed:
    /// keep them in step with `ItemType` / `RecipeCategory` in `Swift/Models/`.
    private static let itemTypes: Set<String> = ["food", "material", "gear", "potion", "artifact"]
    private static let equipmentSlots: Set<String> = Set(EquipmentSlot.allCases.map(\.rawValue))
    private static let recipeCategories: Set<String> = ["forge", "tannery", "kitchen", "tincture", "furnace"]

    private static func validateEnums(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []

        for (index, item) in bundle.items.enumerated() {
            let path = "items[\(index)]"
            if !itemTypes.contains(item.type) {
                issues.append(.init(severity: .error, file: "items.json", path: "\(path).type", id: item.id,
                                    rule: "enum.item_type.unknown",
                                    message: "\"\(item.type)\" is not a valid type (expected one of: \(sorted(itemTypes)))"))
            }
            if let slot = item.slot, !equipmentSlots.contains(slot) {
                issues.append(.init(severity: .error, file: "items.json", path: "\(path).slot", id: item.id,
                                    rule: "enum.slot.unknown",
                                    message: "\"\(slot)\" is not a valid slot (expected one of: \(sorted(equipmentSlots)))"))
            }
            // An id whose prefix disagrees with its type is nearly always a
            // copy-paste, and it silently breaks the `gear.*` conventions the
            // inventory UI leans on.
            if let prefix = item.id.split(separator: ".").first.map(String.init),
               itemTypes.contains(prefix) || prefix == "mat",
               expectedType(forPrefix: prefix) != item.type {
                issues.append(.init(severity: .warning, file: "items.json", path: path, id: item.id,
                                    rule: "convention.id_prefix",
                                    message: "id prefix \"\(prefix)\" suggests type \"\(expectedType(forPrefix: prefix) ?? "?")\" but type is \"\(item.type)\""))
            }
        }

        for (index, recipe) in bundle.recipes.enumerated() where !recipeCategories.contains(recipe.category) {
            issues.append(.init(severity: .error, file: "recipes.json", path: "recipes[\(index)].category", id: recipe.id,
                                rule: "enum.recipe_category.unknown",
                                message: "\"\(recipe.category)\" is not a valid category (expected one of: \(sorted(recipeCategories)))"))
        }

        return issues
    }

    private static func expectedType(forPrefix prefix: String) -> String? {
        prefix == "mat" ? "material" : (itemTypes.contains(prefix) ? prefix : nil)
    }

    private static func sorted(_ set: Set<String>) -> String {
        set.sorted().joined(separator: ", ")
    }

    // MARK: - References

    private static func validateReferences(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let itemIds = Set(bundle.items.map(\.id))
        let recipeIds = Set(bundle.recipes.map(\.id))

        func requireItem(_ id: String, file: String, path: String, owner: String) {
            guard !itemIds.contains(id) else { return }
            issues.append(.init(severity: .error, file: file, path: path, id: owner,
                                rule: "reference.item.unknown",
                                message: "references unknown item \"\(id)\""))
        }

        for (index, enemy) in bundle.enemies.enumerated() {
            for (lootIndex, drop) in enemy.loot.enumerated() {
                requireItem(drop.itemId, file: "enemies.json", path: "enemies[\(index)].loot[\(lootIndex)]", owner: enemy.id)
            }
        }

        for (index, recipe) in bundle.recipes.enumerated() {
            for (inputIndex, input) in recipe.inputs.enumerated() {
                requireItem(input.itemId, file: "recipes.json", path: "recipes[\(index)].inputs[\(inputIndex)]", owner: recipe.id)
            }
            requireItem(recipe.output.itemId, file: "recipes.json", path: "recipes[\(index)].output", owner: recipe.id)
        }

        for (index, item) in bundle.items.enumerated() {
            guard let taught = item.teachesRecipe else { continue }
            if !recipeIds.contains(taught) {
                issues.append(.init(severity: .error, file: "items.json", path: "items[\(index)].teachesRecipe", id: item.id,
                                    rule: "reference.recipe.unknown",
                                    message: "teaches unknown recipe \"\(taught)\""))
            }
        }

        for (index, starter) in bundle.starterRecipeIds.enumerated() where !recipeIds.contains(starter) {
            issues.append(.init(severity: .error, file: "recipes.json", path: "starterRecipeIds[\(index)]", id: starter,
                                rule: "reference.recipe.unknown",
                                message: "starter recipe \"\(starter)\" does not exist"))
        }

        // A recipe nothing teaches and nothing starts with is unreachable
        // content. THREE sources count now, and the scroll branch carries the
        // lesson: this rule used to accept "some item has teachesRecipe" as a
        // source, so five scrolls that no drop, listing or recipe ever produced
        // kept five kitchen recipes looking reachable for months while no player
        // could learn any of them. Proving the scroll exists is not the question;
        // proving a player can come to hold it is. See `obtainableItemIds`.
        let obtainable = obtainableItemIds(bundle)
        let taughtRecipes = Set(bundle.items.filter { obtainable.contains($0.id) }.compactMap(\.teachesRecipe))
        let unlockedRecipes = Set(bundle.recipeUnlocks.map(\.recipeId))
        for (index, recipe) in bundle.recipes.enumerated() {
            let reachable = taughtRecipes.contains(recipe.id)
                || unlockedRecipes.contains(recipe.id)
                || bundle.starterRecipeIds.contains(recipe.id)
                || bundle.master?.smelt?.recipeId == recipe.id   // the Master's lesson (2026-12-23)
            if !reachable && ["kitchen", "furnace"].contains(recipe.category) {
                issues.append(.init(severity: .warning, file: "recipes.json", path: "recipes[\(index)]", id: recipe.id,
                                    rule: "reachability.recipe.unreachable",
                                    message: "\(recipe.category) recipe is not a starter, no NPC teaches it, and no obtainable scroll does"))
            }
        }

        // The unlock ladder. A rung below estate tier 2 would hand over a recipe
        // before the kitchen exists, and a rung naming a starter would pay for
        // something the player already has — both are refused rather than warned,
        // because `RecipeUnlockDTO.next` deliberately does not re-check either.
        let maxEstateTier = bundle.estateUpgrades.maxTier
        var seenRungs: Set<String> = []
        for (index, unlock) in bundle.recipeUnlocks.enumerated() {
            let path = "unlocks[\(index)]"
            if !recipeIds.contains(unlock.recipeId) {
                issues.append(.init(severity: .error, file: "recipes.json", path: path, id: unlock.recipeId,
                                    rule: "reference.recipe.unknown",
                                    message: "unlock teaches unknown recipe \"\(unlock.recipeId)\""))
            }
            if !questNPCs.contains(unlock.npc) {
                issues.append(.init(severity: .error, file: "recipes.json", path: path, id: unlock.recipeId,
                                    rule: "reference.npc.unknown",
                                    message: "unlock names unknown NPC \"\(unlock.npc)\""))
            }
            if unlock.minEstateTier < 2 || (maxEstateTier > 0 && unlock.minEstateTier > maxEstateTier) {
                issues.append(.init(severity: .error, file: "recipes.json", path: path, id: unlock.recipeId,
                                    rule: "range.unlock.estate_tier",
                                    message: "minEstateTier \(unlock.minEstateTier) is outside 2...\(maxEstateTier) — tier 1 has no kitchen"))
            }
            if bundle.starterRecipeIds.contains(unlock.recipeId) {
                issues.append(.init(severity: .error, file: "recipes.json", path: path, id: unlock.recipeId,
                                    rule: "conflict.unlock.starter",
                                    message: "recipe is already a starter, so the ladder would pay for what the player has"))
            }
            let rung = "\(unlock.npc)/\(unlock.recipeId)"
            if !seenRungs.insert(rung).inserted {
                issues.append(.init(severity: .warning, file: "recipes.json", path: path, id: unlock.recipeId,
                                    rule: "duplicate.unlock",
                                    message: "\(unlock.npc) owes this recipe twice — the higher rung can never pay out"))
            }
        }

        return issues
    }

    // MARK: - Weapon ladders

    private static func validateWeaponLadders(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let itemsById = Dictionary(bundle.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let file = "weapon_upgrades.json"
        var longestLadder = 0

        for (index, ladder) in bundle.weaponLadders.enumerated() {
            let path = "ladders[\(index)]"
            longestLadder = max(longestLadder, ladder.tiers.count)

            guard let item = itemsById[ladder.itemId] else {
                issues.append(.init(severity: .error, file: file, path: path, id: ladder.itemId,
                                    rule: "reference.item.unknown",
                                    message: "ladder references unknown item \"\(ladder.itemId)\""))
                continue
            }
            if item.type != "gear" || item.slot != "main_hand" {
                issues.append(.init(severity: .error, file: file, path: path, id: ladder.itemId,
                                    rule: "ladder.not_a_weapon",
                                    message: "ladder target must be gear in the main_hand slot"))
            }
            if ladder.tiers.isEmpty {
                issues.append(.init(severity: .error, file: file, path: path, id: ladder.itemId,
                                    rule: "ladder.empty",
                                    message: "ladder has no tiers"))
                continue
            }

            for (position, step) in ladder.tiers.enumerated() {
                let stepPath = "\(path).tiers[\(position)]"
                // The shipped catalog encodes tier purely as array position.
                // Writing it down is what lets an inserted or dropped step be
                // caught instead of silently shifting the whole ladder.
                if step.tier != position + 1 {
                    issues.append(.init(severity: .error, file: file, path: stepPath, id: ladder.itemId,
                                        rule: "ladder.tier_out_of_order",
                                        message: "step at position \(position) declares tier \(step.tier), expected \(position + 1)"))
                }
                if position == 0 && !step.inputs.isEmpty {
                    issues.append(.init(severity: .warning, file: file, path: stepPath, id: ladder.itemId,
                                        rule: "ladder.t1_has_cost",
                                        message: "tier 1 is the granted starter weapon and should cost nothing"))
                }
                for (inputIndex, input) in step.inputs.enumerated() {
                    if itemsById[input.itemId] == nil {
                        issues.append(.init(severity: .error, file: file, path: "\(stepPath).inputs[\(inputIndex)]", id: ladder.itemId,
                                            rule: "reference.item.unknown",
                                            message: "references unknown item \"\(input.itemId)\""))
                    }
                    if input.quantity < 1 {
                        issues.append(.init(severity: .error, file: file, path: "\(stepPath).inputs[\(inputIndex)]", id: ladder.itemId,
                                            rule: "ladder.quantity",
                                            message: "quantity must be >= 1, found \(input.quantity)"))
                    }
                }
                // An upgrade that makes a stat worse is a data entry slip: the
                // player spends materials and gets a weaker weapon.
                if position > 0 {
                    let previous = ladder.tiers[position - 1].stats
                    let pairs: [(String, Int, Int)] = [
                        ("attack", previous.attack, step.stats.attack),
                        ("defense", previous.defense, step.stats.defense),
                        ("crit", previous.crit, step.stats.crit),
                        ("dodge", previous.dodge, step.stats.dodge),
                        ("accuracy", previous.accuracy, step.stats.accuracy)
                    ]
                    for (stat, before, after) in pairs where after < before {
                        issues.append(.init(severity: .error, file: file, path: "\(stepPath).stats.\(stat)", id: ladder.itemId,
                                            rule: "ladder.stat_regression",
                                            message: "\(stat) drops from \(before) to \(after) on upgrade"))
                    }
                }
            }
        }

        if !bundle.weaponLadders.isEmpty && bundle.weaponDurabilityByTier.count < longestLadder {
            issues.append(.init(severity: .error, file: file, path: "durabilityByTier", id: nil,
                                rule: "ladder.durability_short",
                                message: "durabilityByTier has \(bundle.weaponDurabilityByTier.count) entries but the longest ladder is \(longestLadder) tiers"))
        }

        issues += validateWeaponGates(bundle)
        return issues
    }

    /// The weapon follows the PLAYER level (`spec-items.md` §9, 2026-10-04):
    /// every rung above the first carries the level it opens at. Before, the
    /// estate opened tier N at T N, and nothing here could see that the
    /// item-level-40 sword arrived at level 13.
    private static func validateWeaponGates(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let file = "weapon_upgrades.json"
        let maxLevel = bundle.tuning?.progression.maxLevel
        for (index, ladder) in bundle.weaponLadders.enumerated() {
            let path = "ladders[\(index)]"
            for (position, step) in ladder.tiers.enumerated() {
                let stepPath = "\(path).tiers[\(position)].requiredPlayerLevel"
                guard let level = step.requiredPlayerLevel else {
                    // A rung with no gate reads as level 1 (`gateLevel`), so it
                    // would sell the whole ladder to a new character.
                    if position > 0 {
                        issues.append(.init(severity: .error, file: file, path: stepPath, id: ladder.itemId,
                                            rule: "ladder.required_level_missing",
                                            message: "tier \(step.tier) has no requiredPlayerLevel — it would open at level 1"))
                    }
                    continue
                }
                if position == 0 && level != 1 {
                    issues.append(.init(severity: .error, file: file, path: stepPath, id: ladder.itemId,
                                        rule: "ladder.first_rung_gated",
                                        message: "tier 1 is the granted starter weapon and opens at level 1, not \(level)"))
                }
                if let maxLevel, level > maxLevel {
                    issues.append(.init(severity: .error, file: file, path: stepPath, id: ladder.itemId,
                                        rule: "ladder.gate_above_cap",
                                        message: "tier \(step.tier) opens at level \(level), above the level cap \(maxLevel) — nobody can reach it"))
                }
                if position > 0, let previous = ladder.tiers[position - 1].requiredPlayerLevel, level < previous {
                    issues.append(.init(severity: .error, file: file, path: stepPath, id: ladder.itemId,
                                        rule: "ladder.gate_regression",
                                        message: "tier \(step.tier) opens at level \(level), before tier \(step.tier - 1) at \(previous)"))
                }
            }
        }
        // The King asks for "weapon tier N" whatever the class, and the lesson
        // tells every class when the next reforge opens: one gate per tier.
        var byTier: [Int: (level: Int, itemId: String)] = [:]
        for ladder in bundle.weaponLadders {
            for step in ladder.tiers {
                guard let level = step.requiredPlayerLevel else { continue }
                if let seen = byTier[step.tier], seen.level != level {
                    issues.append(.init(severity: .error, file: file, path: "ladders", id: ladder.itemId,
                                        rule: "ladder.gates_disagree",
                                        message: "tier \(step.tier) opens at level \(level) here but at \(seen.level) on \(seen.itemId)"))
                } else {
                    byTier[step.tier] = (level, ladder.itemId)
                }
            }
        }
        return issues
    }

    // MARK: - Durability (2026-10-05)

    /// Every piece a fight wears has exactly ONE source for its durability: the
    /// item's own `maxDurability`, or — for a laddered weapon — the ladder's
    /// `durabilityByTier`. Until 2026-10-05 all armour shared
    /// `economy.gear.maxDurabilityStart`, and the starter weapon was stamped
    /// with the same number because nothing told the two apart; that only
    /// worked while the two happened to be 30.
    ///
    /// A missing number is not a style problem: `GearState.fresh(for:)` would
    /// stamp the piece 0/0, armour at 0 grants nothing, and
    /// `MasterCatalog.repairCost` divides by it.
    private static func validateDurability(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let file = "items.json"
        let laddered = Set(bundle.weaponLadders.map(\.itemId))
        let shave = bundle.tuning?.economy.gear.repairMaxShave

        for (index, item) in bundle.items.enumerated() {
            let path = "items[\(index)].maxDurability"
            let slot = item.slot.flatMap(EquipmentSlot.init(rawValue:))
            let wears = slot?.isDurable == true

            if laddered.contains(item.id) {
                if item.maxDurability != nil {
                    issues.append(.init(severity: .warning, file: file, path: path, id: item.id,
                                        rule: "durability.on_ladder",
                                        message: "a laddered weapon's durability is weapon_upgrades.json → durabilityByTier; this number is never read"))
                }
                continue
            }
            guard wears else {
                if item.maxDurability != nil {
                    issues.append(.init(severity: .warning, file: file, path: path, id: item.id,
                                        rule: "durability.not_worn",
                                        message: "nothing wears \(item.slot.map { "the \($0) slot" } ?? "an item that is not equipped"), so this number is never read"))
                }
                continue
            }
            guard let value = item.maxDurability else {
                issues.append(.init(severity: .error, file: file, path: path, id: item.id,
                                    rule: "durability.missing",
                                    message: "a fight wears the \(item.slot ?? "?") slot, but the item declares no maxDurability — it would start at 0/0, broken before its first fight"))
                continue
            }
            if value <= 0 {
                issues.append(.init(severity: .error, file: file, path: path, id: item.id,
                                    rule: "durability.non_positive",
                                    message: "maxDurability must be positive, found \(value) — MasterCatalog.repairCost divides by it"))
            } else if slot?.isArmor == true, let shave, value <= shave {
                issues.append(.init(severity: .error, file: file, path: path, id: item.id,
                                    rule: "durability.shave_destroys_gear",
                                    message: "a repair shave of \(shave) against a maxDurability of \(value) destroys the piece on its first repair"))
            }
        }
        return issues
    }

    // MARK: - Bag / estate ladders

    /// `BagCatalog.nextStep` and `EstateUpgradeCatalog.nextStep` index
    /// `progression[targetTier - 2]`, so a gap or a duplicate tier silently
    /// hands the player the wrong upgrade. The DTO writes `toTier` down; this
    /// is what makes writing it down worth anything.
    private static func validateUpgradeLadders(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let itemIds = Set(bundle.items.map(\.id))

        func checkCosts(_ inputs: [MaterialCostDTO], file: String, path: String, id: String?) {
            for (index, cost) in inputs.enumerated() {
                if !itemIds.contains(cost.itemId) {
                    issues.append(.init(severity: .error, file: file, path: "\(path).inputs[\(index)]", id: id,
                                        rule: "reference.item.unknown",
                                        message: "references unknown item \"\(cost.itemId)\""))
                }
                if cost.quantity < 1 {
                    issues.append(.init(severity: .error, file: file, path: "\(path).inputs[\(index)]", id: id,
                                        rule: "ladder.quantity",
                                        message: "quantity must be >= 1, found \(cost.quantity)"))
                }
            }
        }

        /// A ladder must run 2, 3, … maxTier with no gaps and no repeats.
        func checkContiguity(_ tiers: [Int], maxTier: Int, file: String) {
            let expected = Array(2...max(2, maxTier))
            if tiers != expected {
                issues.append(.init(severity: .error, file: file, path: "progression", id: nil,
                                    rule: "ladder.tiers_not_contiguous",
                                    message: "tiers \(tiers) must be exactly \(expected) — nextStep indexes by position"))
            }
        }

        // Bag
        let bagFile = "bags.json"
        let bags = bundle.bags
        if !bags.progression.isEmpty {
            checkContiguity(bags.progression.map(\.toTier), maxTier: bags.maxTier, file: bagFile)
            if bags.capacities.count < bags.maxTier {
                issues.append(.init(severity: .error, file: bagFile, path: "capacities", id: nil,
                                    rule: "ladder.capacities_short",
                                    message: "capacities has \(bags.capacities.count) entries but maxTier is \(bags.maxTier)"))
            }
            for (index, step) in bags.progression.enumerated() {
                let path = "progression[\(index)]"
                checkCosts(step.inputs, file: bagFile, path: path, id: "bag.t\(step.toTier)")
                // The ladder's capacity for a tier and the flat table read by
                // `capForTier` are two separate sources for one number.
                let tableIndex = step.toTier - 1
                if tableIndex >= 0, tableIndex < bags.capacities.count,
                   bags.capacities[tableIndex] != step.capacity {
                    issues.append(.init(severity: .error, file: bagFile, path: "\(path).capacity", id: "bag.t\(step.toTier)",
                                        rule: "ladder.capacity_disagrees",
                                        message: "step says \(step.capacity) but capacities[\(tableIndex)] says \(bags.capacities[tableIndex])"))
                }
                if step.capacity < 1 {
                    issues.append(.init(severity: .error, file: bagFile, path: "\(path).capacity", id: "bag.t\(step.toTier)",
                                        rule: "ladder.capacity", message: "capacity must be positive"))
                }
            }
            // Capacity must never shrink on upgrade.
            for pair in zip(bags.progression, bags.progression.dropFirst()) where pair.1.capacity < pair.0.capacity {
                issues.append(.init(severity: .error, file: bagFile, path: "progression", id: "bag.t\(pair.1.toTier)",
                                    rule: "ladder.capacity_regression",
                                    message: "capacity drops from \(pair.0.capacity) to \(pair.1.capacity) on upgrade"))
            }
        }

        // Estate
        let estateFile = "estate_upgrades.json"
        let estate = bundle.estateUpgrades
        if !estate.progression.isEmpty {
            checkContiguity(estate.progression.map(\.toTier), maxTier: estate.maxTier, file: estateFile)
            for (index, step) in estate.progression.enumerated() {
                let path = "progression[\(index)]"
                checkCosts(step.inputs, file: estateFile, path: path, id: "estate.t\(step.toTier)")
                if step.silverCost < 0 {
                    issues.append(.init(severity: .error, file: estateFile, path: "\(path).silverCost", id: "estate.t\(step.toTier)",
                                        rule: "ladder.negative_cost", message: "silverCost must not be negative"))
                }
            }
            // Later tiers must not unlock earlier than earlier ones.
            for pair in zip(estate.progression, estate.progression.dropFirst())
            where pair.1.requiredPlayerLevel < pair.0.requiredPlayerLevel {
                issues.append(.init(severity: .error, file: estateFile, path: "progression", id: "estate.t\(pair.1.toTier)",
                                    rule: "ladder.gate_regression",
                                    message: "required level drops from \(pair.0.requiredPlayerLevel) to \(pair.1.requiredPlayerLevel)"))
            }
        }

        // Plot slots by tier. Since Phase 8E these are the player's daily Vigor
        // budget rather than a convenience, so the ladder is held to the same
        // shape rules as the tiers it indexes.
        let slots = estate.plotSlotsByTier
        if slots.count != estate.maxTier {
            issues.append(.init(severity: .error, file: estateFile, path: "plotSlotsByTier", id: nil,
                                rule: "estate.slot_table_length",
                                message: "the table has \(slots.count) entries for \(estate.maxTier) tiers — it is indexed by `tier - 1`, so a short table silently caps the top tiers at the last value it does have"))
        }
        for (index, count) in slots.enumerated() where count < 0 {
            issues.append(.init(severity: .error, file: estateFile, path: "plotSlotsByTier[\(index)]", id: nil,
                                rule: "estate.slot_count_negative",
                                message: "plot slots must not be negative, found \(count)"))
        }
        // An upgrade that takes plots AWAY would strand claimed plots above the
        // new allowance — `Plot.list` keeps returning them while `claim` refuses.
        for (index, pair) in zip(slots, slots.dropFirst()).enumerated() where pair.1 < pair.0 {
            issues.append(.init(severity: .error, file: estateFile, path: "plotSlotsByTier[\(index + 1)]", id: nil,
                                rule: "estate.slot_count_regression",
                                message: "slots drop from \(pair.0) to \(pair.1) between tier \(index + 1) and \(index + 2)"))
        }

        return issues
    }

    // MARK: - Capital institutions

    /// Rules for `trader.json`, `tavern.json`, `market.json`, `guild.json` and
    /// `arena.json`. Each section is skipped when the file is absent, which only
    /// happens in a hand-built test fixture — `ContentLoader` always supplies
    /// all five and `DomainContent` throws on a nil.
    private static func validateCapital(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let itemIds = Set(bundle.items.map(\.id))

        /// Wager and stake ladders are player-facing button rows: a repeat would
        /// render two identical buttons, and a descent would read as a bug.
        func checkAscending(_ values: [Int], file: String, path: String, label: String) {
            if values.isEmpty {
                issues.append(.init(severity: .error, file: file, path: path, id: nil,
                                    rule: "tiers.empty", message: "\(label) is empty"))
            }
            for (index, value) in values.enumerated() where value < 1 {
                issues.append(.init(severity: .error, file: file, path: "\(path)[\(index)]", id: nil,
                                    rule: "tiers.non_positive", message: "\(label) entry is \(value)"))
            }
            for pair in zip(values, values.dropFirst()) where pair.1 <= pair.0 {
                issues.append(.init(severity: .error, file: file, path: path, id: nil,
                                    rule: "tiers.not_ascending",
                                    message: "\(label) must strictly ascend — \(pair.0) is followed by \(pair.1)"))
            }
        }

        func require(_ passed: Bool, _ severity: ContentIssue.Severity = .error,
                     file: String, path: String, rule: String, _ message: @autoclosure () -> String) {
            guard !passed else { return }
            issues.append(.init(severity: severity, file: file, path: path, id: nil,
                                rule: rule, message: message()))
        }

        // MARK: Trader
        if let trader = bundle.trader {
            let file = "trader.json"
            issues += duplicates(trader.listings.map(\.itemId), file: file, collection: "listings")
            for (index, row) in trader.listings.enumerated() {
                let path = "listings[\(index)]"
                if !itemIds.contains(row.itemId) {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "reference.item.unknown",
                                        message: "references unknown item \"\(row.itemId)\""))
                }
                // The buy side is optional since 2026-11-12 (a row the trader
                // only buys — the ingot), but never half of it.
                if (row.buyPacketQty == nil) != (row.buyPacketSilver == nil) {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "trader.buy_packet_half",
                                        message: "buyPacketQty and buyPacketSilver come together or not at all — a row without them is one the trader only buys"))
                }
                let quantitiesAreSane = row.sellPacketQty >= 1 && (row.buyPacketQty ?? 1) >= 1
                if !quantitiesAreSane {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "trader.packet_quantity",
                                        message: "packet quantities must be >= 1, found sell \(row.sellPacketQty) / buy \(row.buyPacketQty.map(String.init) ?? "—")"))
                }
                if row.sellPacketSilver < 0 || (row.buyPacketSilver ?? 0) < 0 {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "trader.negative_silver",
                                        message: "packet prices must not be negative"))
                }
                // The one economic invariant the shipped catalog upheld only by
                // convention: buying a unit must never cost less than selling it
                // pays, or the trader becomes an infinite silver faucet. Compared
                // by cross-multiplication so unequal packet sizes stay exact —
                // and gated on sane quantities, since a zero packet makes both
                // sides collapse to 0 and a negative one flips the comparison.
                // A broken row reports its own defect instead of a second,
                // confusing one on top.
                if quantitiesAreSane, let buyQty = row.buyPacketQty, let buySilver = row.buyPacketSilver,
                   row.sellPacketSilver * buyQty > buySilver * row.sellPacketQty {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "trader.arbitrage",
                                        message: "sells for \(row.sellPacketSilver)/\(row.sellPacketQty) but buys for \(buySilver)/\(buyQty) — a player could mint silver in a loop"))
                }
            }

            // The same loop one recipe long (2026-11-12, when the ingot left the
            // trader's shelf and its price rose): buying a recipe's inputs from
            // the trader, making it and selling it back must never pay. Every
            // item is priced at what it costs to come by through the trader —
            // his price when he sells it, else its cheapest craftable recipe
            // from such items — and an input with no such price (the mine's ore)
            // closes no loop, so its recipe is not judged.
            let soldPrice: [String: Double] = Dictionary(trader.listings.compactMap { row in
                guard let qty = row.buyPacketQty, let silver = row.buyPacketSilver, qty >= 1 else { return nil }
                return (row.itemId, Double(silver) / Double(qty))
            }, uniquingKeysWith: { first, _ in first })
            let craftable = bundle.recipes.filter { ["forge", "furnace", "kitchen"].contains($0.category) }
            var memo: [String: Double?] = [:]
            func acquisition(_ itemId: String, _ path: Set<String>) -> Double? {
                if let price = soldPrice[itemId] { return price }
                if let known = memo[itemId] { return known }
                guard !path.contains(itemId) else { return nil }
                let costs = craftable.filter { $0.output.itemId == itemId && $0.output.quantity >= 1 }.compactMap { recipe -> Double? in
                    var total = Double(recipe.silverFee ?? 0)
                    for input in recipe.inputs {
                        guard let unit = acquisition(input.itemId, path.union([itemId])) else { return nil }
                        total += unit * Double(input.quantity)
                    }
                    return total / Double(recipe.output.quantity)
                }
                let best = costs.min()
                memo[itemId] = best
                return best
            }
            for (index, recipe) in bundle.recipes.enumerated() where craftable.contains(where: { $0.id == recipe.id }) {
                guard let row = trader.listings.first(where: { $0.itemId == recipe.output.itemId }),
                      row.sellPacketQty >= 1, recipe.output.quantity >= 1 else { continue }
                var cost = Double(recipe.silverFee ?? 0)
                var closed = true
                for input in recipe.inputs {
                    guard let unit = acquisition(input.itemId, [recipe.output.itemId]) else { closed = false; break }
                    cost += unit * Double(input.quantity)
                }
                let paid = Double(row.sellPacketSilver) / Double(row.sellPacketQty) * Double(recipe.output.quantity)
                if closed, paid > cost {
                    issues.append(.init(severity: .error, file: "trader.json", path: "listings", id: recipe.output.itemId,
                                        rule: "trader.recipe_arbitrage",
                                        message: "pays \(Int(paid)) for what recipes[\(index)] (\(recipe.id)) makes from \(Int(cost)) bought from him — a player could mint silver in a loop"))
                }
            }
        }

        // MARK: Tavern
        if let tavern = bundle.tavern {
            let file = "tavern.json"
            issues += duplicates(tavern.food.map(\.itemId), file: file, collection: "food")
            for (index, dish) in tavern.food.enumerated() {
                let path = "food[\(index)]"
                if !itemIds.contains(dish.itemId) {
                    issues.append(.init(severity: .error, file: file, path: path, id: dish.itemId,
                                        rule: "reference.item.unknown",
                                        message: "references unknown item \"\(dish.itemId)\""))
                }
                if dish.priceSilver < 1 {
                    issues.append(.init(severity: .error, file: file, path: "\(path).priceSilver", id: dish.itemId,
                                        rule: "tavern.price",
                                        message: "price must be >= 1, found \(dish.priceSilver)"))
                }
            }
            checkAscending(tavern.wagerTiers, file: file, path: "wagerTiers", label: "wagerTiers")
        }

        // MARK: Market
        if let market = bundle.market {
            let file = "market.json"
            require(market.listingFee >= 0, file: file, path: "listingFee",
                    rule: "market.negative_fee", "listingFee must not be negative, found \(market.listingFee)")
            require(market.maxActiveLots >= 1, file: file, path: "maxActiveLots",
                    rule: "market.no_lots", "maxActiveLots must be >= 1 or nobody can list anything, found \(market.maxActiveLots)")
        }

        // MARK: Guild
        if let guild = bundle.guild {
            let file = "guild.json"
            require(!guild.levels.isEmpty, file: file, path: "levels",
                    rule: "guild.no_levels", "a guild with no level holds nobody")
            for (index, level) in guild.levels.enumerated() {
                let path = "levels[\(index)]"
                require(level.memberCap >= 1, file: file, path: "\(path).memberCap",
                        rule: "guild.member_cap", "memberCap must be >= 1, found \(level.memberCap)")
                require(level.maxOfficers >= 0, file: file, path: "\(path).maxOfficers",
                        rule: "guild.officers_negative", "maxOfficers must not be negative")
                // The leader is not an officer, so officers filling the cap means
                // a guild with deputies and no rank left to manage.
                require(level.maxOfficers < level.memberCap, file: file, path: "\(path).maxOfficers",
                        rule: "guild.officers_exceed_cap",
                        "maxOfficers \(level.maxOfficers) leaves no room under memberCap \(level.memberCap)")
                require(level.vaultUnitCap >= 1, file: file, path: "\(path).vaultUnitCap",
                        rule: "guild.vault_cap", "vaultUnitCap must be >= 1, found \(level.vaultUnitCap)")
                // The first level is the founding's, every later one is built: a
                // level with no price would stand empty for good, for its heap has
                // nothing to fill.
                if index == 0 {
                    require(level.cost == nil, file: file, path: "\(path).cost",
                            rule: "guild.level_cost", "the first level comes with the founding and takes nothing")
                    continue
                }
                let below = guild.levels[index - 1]
                require(level.memberCap >= below.memberCap && level.maxOfficers >= below.maxOfficers
                        && level.vaultUnitCap >= below.vaultUnitCap, file: file, path: path,
                        rule: "guild.level_shrinks", "a raised house may not hold less than the one below it")
                let inputs = level.cost?.inputs ?? []
                require(!inputs.isEmpty && inputs.allSatisfy { $0.quantity >= 1 } && (level.cost?.silver ?? 0) >= 1,
                        file: file, path: "\(path).cost", rule: "guild.level_cost",
                        "a level is built of materials and silver, each at least 1")
                require(Set(inputs.map(\.itemId)).count == inputs.count, file: file, path: "\(path).cost",
                        rule: "guild.level_cost", "a material is named twice")
                for input in inputs {
                    require(bundle.items.contains { $0.id == input.itemId && $0.stackable }, file: file, path: "\(path).cost",
                            rule: "guild.level_cost", "\"\(input.itemId)\" is no stackable item")
                }
            }
            for (path, opens) in [("tableLevel", guild.tableLevel), ("boardLevel", guild.boardLevel)] {
                require((1...max(1, guild.levels.count)).contains(opens), file: file, path: path,
                        rule: "guild.room_level", "\(path) \(opens) is no level of the house — the room would never open")
            }
            require(guild.potPortions >= 1, file: file, path: "potPortions",
                    rule: "guild.pot_portions", "a pot must hold a portion, found \(guild.potPortions)")
            require((1...guild.foundLevelGate).contains(guild.joinLevelGate), file: file, path: "joinLevelGate",
                    rule: "guild.join_gate", "joinLevelGate \(guild.joinLevelGate) is outside 1...foundLevelGate")
            require((1...8).contains(guild.tagLength), file: file, path: "tagLength",
                    rule: "guild.tag_length", "tagLength \(guild.tagLength) is outside 1...8")
            // A task is a hook in the game, so one the code does not know is never
            // counted, and one named twice would pay twice.
            for (index, task) in guild.tasks.enumerated() {
                require(task.kind != nil, file: file, path: "tasks[\(index)]",
                        rule: "guild.task_unknown", "nothing in the game counts \"\(task.id)\"")
                require(task.share >= 1, file: file, path: "tasks[\(index)].share",
                        rule: "guild.task_share", "a share must be >= 1, found \(task.share)")
            }
            require(Set(guild.tasks.map(\.id)).count == guild.tasks.count, file: file, path: "tasks",
                    rule: "guild.task_twice", "a task is named twice")
            require(guild.taskCapShares >= 1, file: file, path: "taskCapShares",
                    rule: "guild.task_cap", "with less than a share a member no task could be finished")
            require(guild.taskSilver >= 1, file: file, path: "taskSilver",
                    rule: "guild.task_silver", "taskSilver must be >= 1, found \(guild.taskSilver)")
            require(guild.foundCost >= 0, file: file, path: "foundCost",
                    rule: "guild.negative_cost", "foundCost must not be negative")
            require(guild.foundLevelGate >= 1, file: file, path: "foundLevelGate",
                    rule: "guild.level_gate", "foundLevelGate must be >= 1, found \(guild.foundLevelGate)")
            require(guild.nameMinLength >= 1, file: file, path: "nameMinLength",
                    rule: "guild.name_bounds", "nameMinLength must be >= 1, found \(guild.nameMinLength)")
            require(guild.nameMaxLength >= guild.nameMinLength, file: file, path: "nameMaxLength",
                    rule: "guild.name_bounds",
                    "nameMaxLength \(guild.nameMaxLength) is below nameMinLength \(guild.nameMinLength) — no name could ever be valid")
        }

        // MARK: Arena
        if let arena = bundle.arena {
            let file = "arena.json"
            checkAscending(arena.stakeTiers, file: file, path: "stakeTiers", label: "stakeTiers")
            require((0...100).contains(arena.tithePercent), file: file, path: "tithePercent",
                    rule: "arena.tithe_range", "tithePercent must be 0…100, found \(arena.tithePercent)")
            require(arena.honorKFactor > 0, file: file, path: "honorKFactor",
                    rule: "arena.k_factor", "honorKFactor must be positive — a zero K freezes every rating")
            require(arena.minHonor >= 0, .warning, file: file, path: "minHonor",
                    rule: "arena.negative_floor", "minHonor is \(arena.minHonor); a negative rating floor is almost certainly unintended")
            require(arena.startingHonor >= arena.minHonor, file: file, path: "startingHonor",
                    rule: "arena.start_below_floor",
                    "startingHonor \(arena.startingHonor) is below minHonor \(arena.minHonor)")
            require(arena.turnSeconds > 0, file: file, path: "turnSeconds",
                    rule: "arena.non_positive_time", "turnSeconds must be positive")
            require(arena.challengeTTL > 0, file: file, path: "challengeTTL",
                    rule: "arena.non_positive_time", "challengeTTL must be positive")
            require(arena.lobbyTTL > 0, file: file, path: "lobbyTTL",
                    rule: "arena.non_positive_time", "lobbyTTL must be positive")
            require(arena.sweepInterval > 0, file: file, path: "sweepInterval",
                    rule: "arena.non_positive_time", "sweepInterval must be positive")
            // The sweeper is what enforces `turnSeconds`; if it scans less often
            // than the deadline it polices, a fighter keeps their turn past the
            // clock and the timer stops meaning anything.
            require(arena.sweepInterval <= arena.turnSeconds, .warning, file: file, path: "sweepInterval",
                    rule: "arena.sweep_slower_than_turn",
                    "sweepInterval \(arena.sweepInterval)s exceeds turnSeconds \(arena.turnSeconds)s — turn timeouts would be enforced late")
            require(arena.maxMissedTurns >= 1, file: file, path: "maxMissedTurns",
                    rule: "arena.missed_turns", "maxMissedTurns must be >= 1, found \(arena.maxMissedTurns)")
            require(arena.dailyFightCap >= 1, file: file, path: "dailyFightCap",
                    rule: "arena.daily_cap", "dailyFightCap must be >= 1, found \(arena.dailyFightCap)")

            // The duel's cycle. A Defend parries an Attack whole (2026-11-15) —
            // it does not make the defender untouchable, because a technique
            // breaks it — so what wins a Defend that pairing is its answer
            // alone, and an answer of nothing would tie the Attack it parried.
            let duel = arena.duel
            require(duel.riposteFraction > 0, file: file, path: "duel.riposteFraction",
                    rule: "arena.duel_non_positive", "riposteFraction must be positive")
            require(duel.chipFraction > 0, file: file, path: "duel.chipFraction",
                    rule: "arena.duel_non_positive", "chipFraction must be positive")
            // No technique blow above an ordinary crit — the forest's rule. The
            // technique crits at the standard multiplier, so anything above 1
            // would let its crit out-hit every other crit in the game.
            require(duel.techniqueMultiplier > 0 && duel.techniqueMultiplier <= 1, file: file,
                    path: "duel.techniqueMultiplier", rule: "arena.duel_technique_above_crit",
                    "techniqueMultiplier must be in (0, 1], found \(duel.techniqueMultiplier) — its crit would out-hit an ordinary crit")
            // The cycle's edges have to pay alike, or the cheap one is played
            // most. A technique wins a Defend by a sure blow × its multiplier;
            // a Defend wins an Attack by its riposte alone. Measured
            // 2026-11-15 (`.memory/rebalance.md`): with the technique at 1.0, a
            // riposte of 0.6 let an always-Attack player win 64–71% of duels
            // against one who chose at random, 1.0 brought it to 44–47%. Before
            // misses and crits, so it is a warning.
            require(duel.riposteFraction >= duel.techniqueMultiplier, .warning, file: file,
                    path: "duel.riposteFraction", rule: "arena.duel_riposte_below_technique",
                    "riposteFraction \(duel.riposteFraction) is below techniqueMultiplier \(duel.techniqueMultiplier) — a Defend wins less off an Attack than a technique wins off a Defend, and Attack out-earns the cycle")

            // The league table replaces a `switch`, so its shape has to carry
            // the guarantees the switch got from the compiler: total coverage
            // and unambiguous ordering.
            if arena.leagues.isEmpty {
                issues.append(.init(severity: .error, file: file, path: "leagues", id: nil,
                                    rule: "arena.leagues_empty",
                                    message: "league table is empty — every rating would render a blank league"))
            } else {
                for pair in zip(arena.leagues, arena.leagues.dropFirst()) where pair.1.fromHonor <= pair.0.fromHonor {
                    issues.append(.init(severity: .error, file: file, path: "leagues", id: pair.1.key,
                                        rule: "arena.leagues_not_ascending",
                                        message: "bands must strictly ascend by fromHonor — \(pair.0.fromHonor) is followed by \(pair.1.fromHonor)"))
                }
                // With the opening band at or below the floor, every rating a
                // player can actually hold lands inside a band and `leagueKey`'s
                // fallback tail is unreachable.
                if let first = arena.leagues.first, first.fromHonor > arena.minHonor {
                    issues.append(.init(severity: .error, file: file, path: "leagues[0].fromHonor", id: first.key,
                                        rule: "arena.leagues_gap_at_floor",
                                        message: "first band starts at \(first.fromHonor) but honor floors at \(arena.minHonor) — ratings in between fall through"))
                }
                issues += duplicates(arena.leagues.map(\.key), file: file, collection: "leagues")
            }
        }

        return issues
    }

    // MARK: - Master / plots / fortune / quests

    /// Mirrors of enums that live in the main target. Keep in step with
    /// `PlotType`, `QuestNPC` and `QuestCounter` — same arrangement as
    /// `itemTypes` above, and for the same reason: this module is
    /// Foundation-only and cannot see them.
    /// Every item id a player can come to hold, gathered from the bundle's own
    /// sources: beast loot, zone forage, plot output, a recipe's output, and the
    /// four shop listings. Deliberately NOT "every id that exists" — that was
    /// the bug (see the reachability rule above).
    ///
    /// Starting kit is left out on purpose: a class weapon is granted in code,
    /// and nothing that needs this question asked is a weapon.
    private static func obtainableItemIds(_ bundle: ContentBundle) -> Set<String> {
        var ids: Set<String> = []
        for enemy in bundle.enemies { for drop in enemy.loot { ids.insert(drop.itemId) } }
        for zone in bundle.zones?.zones ?? [] { for entry in zone.forage { ids.insert(entry.itemId) } }
        for type in bundle.plots?.types ?? [] {
            for level in type.levels { for stream in level.yield { ids.insert(stream.itemId) } }
        }
        for recipe in bundle.recipes { ids.insert(recipe.output.itemId) }
        // Only what he SELLS: a row he only buys (the ingot, 2026-11-12) is no
        // way to come by the item.
        for listing in bundle.trader?.listings ?? [] where listing.sold { ids.insert(listing.itemId) }
        for row in bundle.tavern?.food ?? [] { ids.insert(row.itemId) }
        for row in bundle.master?.armorForSale ?? [] { ids.insert(row.itemId) }
        return ids
    }

    // `training_ground` left this list on 2026-09-27: the Training Ground is a
    // building of the house now (`training_ground.json`), not a plot. `hazel`
    // joined it on 2026-11-01 — the plot every estate starts with, granted
    // rather than built (`spec-progression.md` §8).
    private static let plotTypes: Set<String> = ["farm", "forest", "mine", "coop", "hazel"]
    // `fortune` joined on 2026-11-14 (`spec-tinctures.md` §7), the fourth board.
    // `ironIngotForged` left the counters the same day: «Виплавка» counts the
    // furnace's iron (`ironSmelted`) and no job counted the ingot any more.
    private static let questNPCs: Set<String> = ["trader", "master", "tavern", "fortune"]
    private static let questCounters: Set<String> = ["beastKill", "ironSmelted", "tinctureBrewed", "gambleWin", "traderSilver"]

    private static func validateEstateAndNPCs(_ bundle: ContentBundle) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let itemIds = Set(bundle.items.map(\.id))
        let gearIds = Set(bundle.items.filter { $0.type == "gear" }.map(\.id))

        func require(_ passed: Bool, _ severity: ContentIssue.Severity = .error,
                     file: String, path: String, id: String? = nil, rule: String,
                     _ message: @autoclosure () -> String) {
            guard !passed else { return }
            issues.append(.init(severity: severity, file: file, path: path, id: id,
                                rule: rule, message: message()))
        }

        // MARK: Master
        if let master = bundle.master {
            let file = "master.json"
            issues += duplicates(master.armorForSale.map(\.itemId), file: file, collection: "armorForSale")
            for (index, row) in master.armorForSale.enumerated() {
                let path = "armorForSale[\(index)]"
                if !itemIds.contains(row.itemId) {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "reference.item.unknown",
                                        message: "references unknown item \"\(row.itemId)\""))
                } else if !gearIds.contains(row.itemId) {
                    // The shop hands the piece straight into an equipment slot;
                    // a material sold as armor would be unequippable.
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "master.not_gear",
                                        message: "the armor shop can only sell items of type \"gear\""))
                }
                require(row.priceSilver >= 1, file: file, path: "\(path).priceSilver", id: row.itemId,
                        rule: "master.price", "price must be >= 1, found \(row.priceSilver)")
            }

            // Above 1.0 a full repair costs more than a new piece, so nobody
            // would ever repair; at or below 0 repairs are free.
            require(master.repairCostFraction > 0, file: file, path: "repairCostFraction",
                    rule: "master.repair_fraction",
                    "repairCostFraction must be positive, found \(master.repairCostFraction)")
            require(master.repairCostFraction <= 1.0, file: file, path: "repairCostFraction",
                    rule: "master.repair_fraction",
                    "repairCostFraction \(master.repairCostFraction) exceeds 1.0 — repairing would cost more than rebuying")
            // The weapon cannot be rebought, so there is no price to cap it by.
            require(master.weaponRepairPerPoint > 0, file: file, path: "weaponRepairPerPoint",
                    rule: "master.weapon_repair",
                    "weaponRepairPerPoint must be positive, found \(master.weaponRepairPerPoint)")

            require(master.enchantCap >= 1, file: file, path: "enchantCap",
                    rule: "master.enchant_cap", "enchantCap must be >= 1, found \(master.enchantCap)")
            // The lesson's fee (`spec-items.md` §9.4). Zero is a choice (a free
            // lesson); below zero the Master would pay the player to learn.
            require(master.weaponLessonSilver >= 0, file: file, path: "weaponLessonSilver",
                    rule: "master.lesson_silver", "weaponLessonSilver must be >= 0, found \(master.weaponLessonSilver)")
            // The smelt (`spec-master-smelts.md`): the furnace's recipe less
            // what he brings, and never cheaper than what the trader pays for
            // the iron, or found ore would turn into silver at his fire.
            if let smelt = master.smelt {
                if let recipe = bundle.recipes.first(where: { $0.id == smelt.recipeId && $0.category == "furnace" }) {
                    let inputs = recipe.inputs.map(\.itemId)
                    require(smelt.leavesOut.allSatisfy(inputs.contains), file: file, path: "smelt.leavesOut", id: smelt.recipeId,
                            rule: "master.smelt_leaves_out", "leaves out \(smelt.leavesOut), and the recipe takes \(inputs)")
                    require(inputs.contains(where: smelt.asks(for:)), file: file, path: "smelt.leavesOut", id: smelt.recipeId,
                            rule: "master.smelt_leaves_out", "leaves every input out — iron out of silver alone")
                    if let row = bundle.trader?.listings.first(where: { $0.itemId == recipe.output.itemId }) {
                        require(smelt.silver * row.sellPacketQty >= row.sellPacketSilver * recipe.output.quantity,
                                file: file, path: "smelt.silver", id: smelt.recipeId, rule: "master.smelt_arbitrage",
                                "\(smelt.silver) a piece, and the trader pays \(row.sellPacketSilver) — ore would turn into silver")
                    }
                } else {
                    require(false, file: file, path: "smelt.recipeId", id: smelt.recipeId,
                            rule: "master.smelt_recipe", "no furnace recipe \"\(smelt.recipeId)\"")
                }
                require(smelt.silver >= 1, file: file, path: "smelt.silver", id: smelt.recipeId,
                        rule: "master.smelt_silver", "the smelt's fee must be >= 1, found \(smelt.silver)")
                require(smelt.lessonSilver >= 1, file: file, path: "smelt.lessonSilver", id: smelt.recipeId,
                        rule: "master.smelt_lesson", "the smelting lesson's fee must be >= 1, found \(smelt.lessonSilver)")
            }
            // The enchant is the armour's ladder (`spec-items.md` §11): a level
            // carries a share of the budget curve's growth. At 0 the bench
            // charges for nothing; above 1 an enchanted piece outgrows the
            // on-curve item of the level that opens it, which is the trap the
            // weapon ladder was rebuilt to leave.
            require(master.enchantGrowthShare > 0, file: file,
                    path: "enchantGrowthShare", rule: "master.enchant_no_effect",
                    "an enchant carrying 0% of the curve's growth does nothing")
            require(master.enchantGrowthShare <= 1.0, file: file,
                    path: "enchantGrowthShare", rule: "master.enchant_growth_share",
                    "a growth share of \(master.enchantGrowthShare) puts an enchanted piece above the on-curve item of its level")

            // `enchantStep` looks a level up by value, so a gap makes that level
            // unreachable — the player is stuck one short of the cap.
            let levels = master.enchantSteps.map(\.level)
            let expected = master.enchantCap >= 1 ? Array(1...master.enchantCap) : []
            require(levels == expected, file: file, path: "enchantSteps", rule: "master.levels_not_contiguous",
                    "levels \(levels) must be exactly \(expected) — enchantStep looks up by level")
            for (index, step) in master.enchantSteps.enumerated() {
                let path = "enchantSteps[\(index)]"
                let id = "enchant.t\(step.level)"
                if !itemIds.contains(step.materialId) {
                    issues.append(.init(severity: .error, file: file, path: path, id: id,
                                        rule: "reference.item.unknown",
                                        message: "references unknown item \"\(step.materialId)\""))
                }
                require(step.materialQty >= 1, file: file, path: "\(path).materialQty", id: id,
                        rule: "master.enchant_quantity", "materialQty must be >= 1, found \(step.materialQty)")
                require(step.silver >= 0, file: file, path: "\(path).silver", id: id,
                        rule: "master.negative_cost", "silver must not be negative")
                require(step.itemLevel >= 1, file: file, path: "\(path).itemLevel", id: id,
                        rule: "master.enchant_item_level", "itemLevel must be >= 1, found \(step.itemLevel)")
            }
            // A level that budgets no higher than the one below it lifts
            // nothing, which makes a paid level a formality.
            //
            // There is deliberately NO rule here tying a level's item level to
            // a player level. The ladder was first built with a gate per level
            // and the owner took the gates out (2026-10-06): the price is what
            // holds a level back. So the price table is a balance number, and
            // `master.enchant_cost_drops` below is what watches its shape.
            for pair in zip(master.enchantSteps, master.enchantSteps.dropFirst()) {
                let id = "enchant.t\(pair.1.level)"
                require(pair.1.itemLevel > pair.0.itemLevel, file: file, path: "enchantSteps", id: id,
                        rule: "master.enchant_item_level_not_ascending",
                        "item level goes \(pair.0.itemLevel) → \(pair.1.itemLevel) — each enchant level must budget the piece higher than the last")
            }
            // Every level the Master sells has to change a number on every
            // piece he can be handed. The rule this replaced proved only that
            // the percentage was above zero, while thirteen of the twenty
            // purchases on the shipped set changed nothing at all — a checker
            // that could not fail. It also catches armour authored at or above
            // a level's item level, which the ladder would lift by nothing.
            if let curve = bundle.budget {
                for item in bundle.items {
                    guard let slot = item.slot.flatMap(EquipmentSlot.init(rawValue:)), slot.isArmor,
                          let stats = item.gearStats else { continue }
                    var previous = stats
                    for step in master.enchantSteps.sorted(by: { $0.level < $1.level }) {
                        let lifted = stats.scaled(by: EnchantLadderRules.scale(
                            fromItemLevel: item.itemLevel ?? 1, toItemLevel: step.itemLevel,
                            growthShare: master.enchantGrowthShare, curve: curve))
                        if lifted == previous {
                            issues.append(.init(severity: .error, file: file, path: "enchantSteps", id: item.id,
                                                rule: "master.enchant_level_changes_nothing",
                                                message: "enchant +\(step.level) leaves every stat of \(item.id) where +\(step.level - 1) had it — a paid level that buys nothing"))
                        }
                        previous = lifted
                    }
                }
            }
            // The ladder is designed so the last point is the deepest sink —
            // and since 2026-10-06 the price is the only thing that holds a
            // level back, so a price that falls opens the level above it early.
            for pair in zip(master.enchantSteps, master.enchantSteps.dropFirst()) where pair.1.silver < pair.0.silver {
                issues.append(.init(severity: .warning, file: file, path: "enchantSteps", id: "enchant.t\(pair.1.level)",
                                    rule: "master.enchant_cost_drops",
                                    message: "cost falls from \(pair.0.silver) to \(pair.1.silver) — the ladder is meant to escalate"))
            }
        }

        // MARK: Plots
        if let plots = bundle.plots {
            let file = "plots.json"
            issues += duplicates(plots.types.map(\.type), file: file, collection: "types")
            let present = Set(plots.types.map(\.type))
            // `PlotType` is persisted in `Plot.plotType`, so a type the file
            // forgets is a row the game can load but not describe.
            for missing in plotTypes.subtracting(present).sorted() {
                issues.append(.init(severity: .error, file: file, path: "types", id: missing,
                                    rule: "plot.type_missing",
                                    message: "PlotType \"\(missing)\" has no row — every case must be described"))
            }
            for (index, row) in plots.types.enumerated() {
                let path = "types[\(index)]"
                if !plotTypes.contains(row.type) {
                    issues.append(.init(severity: .error, file: file, path: "\(path).type", id: row.type,
                                        rule: "enum.plot_type.unknown",
                                        message: "\"\(row.type)\" is not a valid plot type (expected one of: \(sorted(plotTypes)))"))
                }
                require(!row.icon.isEmpty, file: file, path: "\(path).icon", id: row.type,
                        rule: "plot.empty_icon", "icon must not be empty")
                // A plot's levels (2026-11-11, `spec-progression.md` §9). Each
                // level says what a FULL plot holds, stream by stream.
                for (levelIndex, level) in row.levels.enumerated() {
                    let levelPath = "\(path).levels[\(levelIndex)]"
                    require(!level.yield.isEmpty, file: file, path: "\(levelPath).yield", id: row.type,
                            rule: "plot.level_yields_nothing", "level \(levelIndex + 1) yields nothing")
                    // A plot keeps two clocks (2026-11-12): the main stream's and
                    // a second's. A third stream would share one and lose the rest
                    // of its part-grown unit at every harvest.
                    require(level.yield.count <= 2, file: file, path: "\(levelPath).yield", id: row.type,
                            rule: "plot.level_streams_over_two",
                            "level \(levelIndex + 1) yields \(level.yield.count) streams — a plot has two clocks, so a third would lose its part-grown unit at every harvest")
                    issues += duplicates(level.yield.map(\.itemId), file: file, collection: "\(levelPath).yield")
                    for (streamIndex, stream) in level.yield.enumerated() {
                        let streamPath = "\(levelPath).yield[\(streamIndex)]"
                        if !itemIds.contains(stream.itemId) {
                            issues.append(.init(severity: .error, file: file, path: streamPath, id: row.type,
                                                rule: "reference.item.unknown",
                                                message: "produces unknown item \"\(stream.itemId)\""))
                        }
                        require(stream.quantity >= 1, file: file, path: "\(streamPath).quantity", id: row.type,
                                rule: "plot.capacity", "a full must hold at least 1, found \(stream.quantity)")
                    }
                    if let slug = level.name {
                        require(!slug.isEmpty && slug.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" },
                                file: file, path: "\(levelPath).name", id: row.type,
                                rule: "plot.level_name_malformed",
                                "\"\(slug)\" must be letters, digits and underscores — it names a locale key")
                    }
                }
                // The owner's rule (2026-11-10): a stream never shrinks with a
                // level, and the main stream — the one the ready push waits on
                // and the list row leads with — stays the same item.
                for (i, pair) in zip(row.levels, row.levels.dropFirst()).enumerated() {
                    let higher = "\(path).levels[\(i + 1)].yield"
                    if let lowMain = pair.0.yield.first?.itemId, let highMain = pair.1.yield.first?.itemId,
                       lowMain != highMain {
                        issues.append(.init(severity: .error, file: file, path: higher, id: row.type,
                                            rule: "plot.level_main_stream_changes",
                                            message: "level \(i + 2) leads with \"\(highMain)\" where level \(i + 1) led with \"\(lowMain)\""))
                    }
                    for stream in pair.0.yield {
                        let above = pair.1.yield.first { $0.itemId == stream.itemId }?.quantity ?? 0
                        require(above >= stream.quantity, file: file, path: higher, id: row.type,
                                rule: "plot.level_stream_drops",
                                "\"\(stream.itemId)\" falls from \(stream.quantity) to \(above) on level \(i + 2) — a level never takes a stream away")
                    }
                }
                // The step's own recipe and silver — the hazel's, which is never
                // built. They get the build recipe's guards (2026-11-12, the
                // audit): an item nothing yields is a step nobody can pay, a line
                // listed twice passes the card's check and fails the drain
                // halfway, and a silver table that does not price every step
                // makes the rest free or one price (`stepCost` reads past the
                // end as the last entry, and an empty table as 0).
                let recipeSources = row.upgradeRecipe.isEmpty ? [] : Self.obtainableItemIds(bundle)
                var recipeListed: Set<String> = []
                for (i, cost) in row.upgradeRecipe.enumerated() {
                    let costPath = "\(path).upgradeRecipe[\(i)]"
                    if !itemIds.contains(cost.itemId) {
                        issues.append(.init(severity: .error, file: file, path: costPath, id: row.type,
                                            rule: "reference.item.unknown",
                                            message: "references unknown item \"\(cost.itemId)\""))
                    } else if !recipeSources.contains(cost.itemId) {
                        issues.append(.init(severity: .error, file: file, path: costPath, id: row.type,
                                            rule: "plot.upgrade_recipe_unobtainable",
                                            message: "\"\(cost.itemId)\" is obtainable nowhere — the step could never be paid"))
                    }
                    require(cost.quantity >= 1, file: file, path: "\(costPath).quantity", id: row.type,
                            rule: "ladder.quantity", "quantity must be >= 1, found \(cost.quantity)")
                    require(recipeListed.insert(cost.itemId).inserted, file: file, path: costPath, id: row.type,
                            rule: "plot.upgrade_recipe_duplicate", "\"\(cost.itemId)\" is listed twice")
                }
                if let table = row.upgradeSilver {
                    let steps = max(0, PlotLevels.maxLevel(row) - 1)
                    require(!table.isEmpty, file: file, path: "\(path).upgradeSilver", id: row.type,
                            rule: "plot.upgrade_silver_empty", "an empty table would make every step free")
                    require(table.isEmpty || table.count >= steps, .warning, file: file, path: "\(path).upgradeSilver",
                            id: row.type, rule: "plot.upgrade_steps_short",
                            "prices \(table.count) of \(steps) step(s) — past the end the last entry repeats")
                }
                for (i, silver) in (row.upgradeSilver ?? []).enumerated() {
                    require(silver >= 1, file: file, path: "\(path).upgradeSilver[\(i)]", id: row.type,
                            rule: "plot.upgrade_silver_non_positive", "a step's silver must be >= 1, found \(silver)")
                }
            }
            require(plots.fillIntervals >= 1, file: file, path: "fillIntervals",
                    rule: "plot.fill_intervals", "a full must take at least one interval, found \(plots.fillIntervals)")

            // What a step up costs (2026-11-11). A ladder with a second level and
            // no rule would be a step nothing prices.
            let longest = plots.types.map(PlotLevels.maxLevel).max() ?? 0
            if let upgrade = plots.upgrade {
                for (name, table) in [("silverByStep", upgrade.silverByStep), ("recipesByStep", upgrade.recipesByStep)] {
                    require(!table.isEmpty, file: file, path: "upgrade.\(name)",
                            rule: "plot.upgrade_rule_empty", "\(name) is empty — no step could be priced")
                    require(table.count >= longest - 1, .warning, file: file, path: "upgrade.\(name)",
                            rule: "plot.upgrade_steps_short",
                            "covers \(table.count) step(s) for a ladder of \(longest) levels — past the end the last entry repeats")
                    for (i, value) in table.enumerated() {
                        require(value >= 1, file: file, path: "upgrade.\(name)[\(i)]",
                                rule: "plot.upgrade_non_positive", "every step must cost something, found \(value)")
                    }
                    for (i, pair) in zip(table, table.dropFirst()).enumerated() {
                        require(pair.1 >= pair.0, .warning, file: file, path: "upgrade.\(name)[\(i + 1)]",
                                rule: "plot.upgrade_cost_drops",
                                "step \(i + 2) costs less than step \(i + 1) (\(pair.1) after \(pair.0))")
                    }
                }
                for (index, row) in plots.types.enumerated() where PlotLevels.maxLevel(row) >= 2 {
                    let recipe = row.upgradeRecipe.isEmpty ? row.buildCost : row.upgradeRecipe
                    require(!recipe.isEmpty, file: file, path: "types[\(index)].upgradeRecipe", id: row.type,
                            rule: "plot.upgrade_recipe_missing",
                            "a type that is never built needs an upgradeRecipe — its steps would cost no materials")
                }
            } else if longest >= 2 {
                issues.append(.init(severity: .error, file: file, path: "upgrade", id: nil,
                                    rule: "plot.upgrade_rule_missing",
                                    message: "plots have \(longest) levels and no upgrade rule — nothing prices a step"))
            }

            // The workshop's furnace (2026-11-11, `spec-progression.md` §9.6). Its
            // inputs must be something a player can come to hold, and an input
            // that no recipe but the furnace's takes — the ore — is never the
            // trader's to buy or sell (the owner, §9.2.12): its only way out is
            // iron. Anchored on what TAKES the item since 2026-11-13. Until then
            // it read "only a plot yields it", which the forest's ore (§9.2.21)
            // would have switched off without a word. The boards the smelt
            // burns are every kitchen's too, so he keeps trading them.
            let furnaceSources = Self.obtainableItemIds(bundle)
            var takenElsewhere: Set<String> = []
            for recipe in bundle.recipes where recipe.category != "furnace" {
                for input in recipe.inputs { takenElsewhere.insert(input.itemId) }
            }
            let traded = Set(bundle.trader?.listings.map(\.itemId) ?? [])
            for (index, recipe) in bundle.recipes.enumerated() where recipe.category == "furnace" {
                for (i, input) in recipe.inputs.enumerated() {
                    let inputPath = "recipes[\(index)].inputs[\(i)]"
                    if !furnaceSources.contains(input.itemId) {
                        issues.append(.init(severity: .error, file: "recipes.json", path: inputPath, id: recipe.id,
                                            rule: "furnace.input_unobtainable",
                                            message: "no drop, forage, plot, recipe or shop yields \"\(input.itemId)\" — the furnace could never be lit"))
                    }
                    if !takenElsewhere.contains(input.itemId), traded.contains(input.itemId) {
                        issues.append(.init(severity: .error, file: "trader.json", path: "listings", id: input.itemId,
                                            rule: "trader.lists_furnace_only_input",
                                            message: "no recipe but the furnace's takes \"\(input.itemId)\" — the trader neither buys nor sells it"))
                    }
                }
            }

            // What a plot costs to build (2026-10-24). Every way this can be
            // wrong ends in a free plot or a price nobody can pay, and a plot
            // can never be rebuilt — so all of it is refused, not warned.
            let obtainable = obtainableItemIds(bundle)
            for (index, row) in plots.types.enumerated() {
                let path = "types[\(index)].buildCost"
                // A granted plot is never built, so it has no price to forget —
                // the rules for it are below.
                require(row.granted || !row.buildCost.isEmpty, file: file, path: path, id: row.type,
                        rule: "plot.build_cost_missing", "no build cost — the plot would be free")
                var listed: Set<String> = []
                for (i, cost) in row.buildCost.enumerated() {
                    let costPath = "\(path)[\(i)]"
                    if !itemIds.contains(cost.itemId) {
                        issues.append(.init(severity: .error, file: file, path: costPath, id: row.type,
                                            rule: "reference.item.unknown",
                                            message: "references unknown item \"\(cost.itemId)\""))
                    } else if !obtainable.contains(cost.itemId) {
                        // Existence is not availability: no drop, forage, plot,
                        // recipe or shop yields it, so the plot could never stand.
                        issues.append(.init(severity: .error, file: file, path: costPath, id: row.type,
                                            rule: "plot.build_cost_unobtainable",
                                            message: "\"\(cost.itemId)\" is obtainable nowhere"))
                    }
                    require(cost.quantity >= 1, file: file, path: costPath, id: row.type,
                            rule: "ladder.quantity", "quantity must be >= 1, found \(cost.quantity)")
                    // Two lines for one item would print twice on the card and
                    // be checked twice against the same stock, so both pass
                    // while the sum does not, and the drain fails halfway.
                    require(listed.insert(cost.itemId).inserted, file: file, path: costPath, id: row.type,
                            rule: "plot.build_cost_duplicate", "\"\(cost.itemId)\" is listed twice")
                }
            }
            // The plot every estate starts with (2026-11-01, `spec-progression.md`
            // §8). It stands in one slot, it is never built and it is there to
            // be harvested, so each of those is refused rather than warned: a
            // second one would have no slot, a price would never be charged,
            // and a granted plot growing nothing is a slot taken for nothing.
            let granted = plots.types.enumerated().filter { $0.element.granted }
            if granted.count > 1 {
                issues.append(.init(severity: .error, file: file, path: "types", id: nil,
                                    rule: "plot.granted_more_than_one",
                                    message: "\(granted.count) types are granted (\(granted.map(\.element.type).joined(separator: ", "))) — there is one slot for a granted plot"))
            }
            for (index, row) in granted {
                require(row.buildCost.isEmpty, file: file, path: "types[\(index)].buildCost", id: row.type,
                        rule: "plot.granted_has_build_cost",
                        "a granted plot is never built, so its build cost would never be charged")
                require(row.produces, file: file, path: "types[\(index)].levels", id: row.type,
                        rule: "plot.granted_produces_nothing",
                        "a granted plot takes slot 1 from every estate, so it must yield something")
            }
            // `plotSlotsByTier` counts the granted plot's slot, so tier 1 must
            // hold it — or the plot list, which draws only the slots a tier
            // has, would never show the plot the estate was planted with.
            if let firstTier = bundle.estateUpgrades.plotSlotsByTier.first, firstTier < granted.count {
                issues.append(.init(severity: .error, file: "estate_upgrades.json", path: "plotSlotsByTier[0]", id: nil,
                                    rule: "plot.granted_without_a_slot",
                                    message: "tier 1 has \(firstTier) slot(s) for \(granted.count) granted plot(s) — the plot the estate starts with would stand outside the list"))
            }
            if let rule = plots.build {
                let rulePath = "build.multiplierByPlotNumber"
                let table = rule.multiplierByPlotNumber
                // The slots a player builds on: the table counts the granted
                // plot's slot as well, and that plot is never priced.
                let ownable = (bundle.estateUpgrades.plotSlotsByTier.max() ?? 0) - granted.count
                require(table.count >= max(1, ownable), file: file, path: rulePath,
                        rule: "plot.build_multiplier_short",
                        "prices \(table.count) plot(s), but a player builds up to \(ownable) — past the end the last multiplier repeats")
                for (i, multiplier) in table.enumerated() {
                    require(multiplier >= 1, file: file, path: "\(rulePath)[\(i)]",
                            rule: "plot.build_multiplier_non_positive", "a multiplier must be >= 1, found \(multiplier)")
                }
                for (i, pair) in zip(table, table.dropFirst()).enumerated() {
                    require(pair.1 >= pair.0, file: file, path: "\(rulePath)[\(i + 1)]",
                            rule: "plot.build_multiplier_drops",
                            "plot \(i + 2) would cost less than plot \(i + 1) (×\(pair.1) after ×\(pair.0))")
                }
                for (i, itemId) in rule.firstPlotLeavesOut.enumerated() {
                    let leftPath = "build.firstPlotLeavesOut[\(i)]"
                    if !itemIds.contains(itemId) {
                        issues.append(.init(severity: .error, file: file, path: leftPath, id: itemId,
                                            rule: "reference.item.unknown",
                                            message: "references unknown item \"\(itemId)\""))
                    } else if !plots.types.contains(where: { $0.buildCost.contains { $0.itemId == itemId } }) {
                        issues.append(.init(severity: .warning, file: file, path: leftPath, id: itemId,
                                            rule: "plot.build_leaves_out_nothing",
                                            message: "no recipe asks for \"\(itemId)\", so leaving it out changes nothing"))
                    }
                }
                for (index, row) in plots.types.enumerated() where !row.buildCost.isEmpty {
                    let first = PlotBuildCost.inputs(recipe: row.buildCost, plotNumber: 1, rule: rule)
                    require(!first.isEmpty, file: file, path: "types[\(index)].buildCost", id: row.type,
                            rule: "plot.build_first_plot_free",
                            "the first plot leaves out every material of the recipe, so it would be free")
                }
            } else {
                issues.append(.init(severity: .error, file: file, path: "build", id: nil,
                                    rule: "plot.build_rule_missing",
                                    message: "no build rule — nothing says what the player's Nth plot costs"))
            }
        }

        // MARK: Fortune
        if let fortune = bundle.fortune {
            let file = "fortune.json"
            issues += duplicates(fortune.cards.map(\.id), file: file, collection: "cards")
            require(fortune.drawPrice >= 0, file: file, path: "drawPrice",
                    rule: "fortune.negative_price", "drawPrice must not be negative")
            // A negative price would PAY the player for the dispel or the second
            // card — `FortuneService` subtracts it.
            require(fortune.dispelPrice >= 0, file: file, path: "dispelPrice",
                    rule: "fortune.negative_price", "dispelPrice must not be negative")
            require(fortune.secondDrawPrice >= 0, file: file, path: "secondDrawPrice",
                    rule: "fortune.negative_price", "secondDrawPrice must not be negative")
            require(fortune.buffDurationSeconds > 0, file: file, path: "buffDurationSeconds",
                    rule: "fortune.non_positive_time", "buffDurationSeconds must be positive")
            require(!fortune.cards.isEmpty, file: file, path: "cards",
                    rule: "fortune.deck_empty", "the deck is empty — a draw would have nothing to return")

            // What she buys (2026-12-23, `spec-teller-buys.md`). She sells nothing
            // back, so the one loop to close is another shop selling the same
            // thing for less than she pays.
            issues += duplicates(fortune.buys.map(\.itemId), file: file, collection: "buys")
            for (index, row) in fortune.buys.enumerated() {
                let path = "buys[\(index)]"
                require(itemIds.contains(row.itemId), file: file, path: path, id: row.itemId,
                        rule: "reference.item.unknown", "references unknown item \"\(row.itemId)\"")
                require(row.silver >= 1, file: file, path: "\(path).silver", id: row.itemId,
                        rule: "fortune.buy_price", "she pays \(row.silver) — a price is 1 or more")
                if let shop = bundle.trader?.listings.first(where: { $0.itemId == row.itemId }),
                   let qty = shop.buyPacketQty, let silver = shop.buyPacketSilver, row.silver * qty > silver {
                    issues.append(.init(severity: .error, file: file, path: path, id: row.itemId,
                                        rule: "fortune.buy_arbitrage",
                                        message: "pays \(row.silver) for what the trader sells at \(silver)/\(qty) — a player could mint silver in a loop"))
                }
            }

            // A level nobody can draw at: the draw would take nothing and say the
            // player is short of silver.
            let cap = bundle.tuning?.progression.maxLevel ?? 1
            if !fortune.cards.isEmpty,
               let bare = (1...max(1, cap)).first(where: { level in fortune.cards.allSatisfy { $0.weight(atLevel: level) <= 0 } }) {
                issues.append(.init(severity: .error, file: file, path: "cards", id: nil,
                                    rule: "fortune.deck_empty_at_level",
                                    message: "no card can be drawn at level \(bare)"))
            }

            for (index, card) in fortune.cards.enumerated() {
                let path = "cards[\(index)]"
                require(card.minLevel >= 1, file: file, path: "\(path).minLevel", id: card.id,
                        rule: "fortune.min_level", "minLevel is \(card.minLevel) — the first level is 1")
                if let maxLevel = bundle.tuning?.progression.maxLevel, card.minLevel > maxLevel {
                    issues.append(.init(severity: .error, file: file, path: "\(path).minLevel", id: card.id,
                                        rule: "fortune.min_level",
                                        message: "minLevel \(card.minLevel) is above the level cap \(maxLevel) — nobody can draw it"))
                }
                if let fade = card.fade {
                    // Above 1 would make the card COMMONER with the level and 0
                    // would take it out of the deck: `fade` says neither.
                    require(fade.fromLevel >= 1 && fade.toLevel > fade.fromLevel && fade.weight > 0 && fade.weight < 1,
                            file: file, path: "\(path).fade", id: card.id, rule: "fortune.fade_range",
                            "fade goes from level \(fade.fromLevel) to \(fade.toLevel) down to \(fade.weight) — it needs fromLevel < toLevel and a weight between 0 and 1")
                }
                // The id is both a locale-key suffix and a PNG filename under
                // `Assets/capital/fortune/`, so a stray separator would build a
                // path outside the asset directory.
                let safe = card.id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
                require(!card.id.isEmpty && safe, file: file, path: "\(path).id", id: card.id,
                        rule: "fortune.unsafe_id",
                        "card id doubles as a filename and a locale key — letters, digits and underscores only")

                let e = card.effect
                for (name, value) in [("xpMultiplier", e.xpMultiplier),
                                      ("lootChanceMultiplier", e.lootChanceMultiplier),
                                      ("vigorDrainMultiplier", e.vigorDrainMultiplier)] where value <= 0 {
                    issues.append(.init(severity: .error, file: file, path: "\(path).effect.\(name)", id: card.id,
                                        rule: "fortune.non_positive_multiplier",
                                        message: "\(name) is \(value) — a zero or negative multiplier zeroes or inverts the stat it scales"))
                }
                // The average cost of a spend, played as a chance to spare it
                // (below 1) or to double it (above): twice is the most it can say.
                if e.vigorDrainMultiplier > 2 {
                    issues.append(.init(severity: .error, file: file, path: "\(path).effect.vigorDrainMultiplier", id: card.id,
                                        rule: "fortune.vigor_chance_range",
                                        message: "vigorDrainMultiplier is an average between 0 and 2 — a chance cannot cost \(e.vigorDrainMultiplier) times the price"))
                }
                // `FortuneService` rolls the wheel when EITHER side is set, so
                // a half wheel is a 50/50 between one side and nothing —
                // almost certainly an authoring slip. (This comment claimed the
                // wheel then never fired until 2026-10-05; the draw never
                // worked that way.)
                let onlyOneSide = (e.randomSilverPositive == 0) != (e.randomSilverNegative == 0)
                require(!onlyOneSide, .warning, file: file, path: "\(path).effect", id: card.id,
                        rule: "fortune.half_wheel",
                        "randomSilverPositive \(e.randomSilverPositive) / randomSilverNegative \(e.randomSilverNegative) — a half wheel rolls 50/50 between one side and nothing; set both or neither")
            }
        }

        // MARK: Quests
        if let quests = bundle.quests {
            let file = "quests.json"
            issues += duplicates(quests.pools.map(\.npc), file: file, collection: "pools")
            let present = Set(quests.pools.map(\.npc))
            for missing in questNPCs.subtracting(present).sorted() {
                issues.append(.init(severity: .error, file: file, path: "pools", id: missing,
                                    rule: "quest.npc_missing",
                                    message: "QuestNPC \"\(missing)\" has no pool — its board would offer a synthetic empty job"))
            }
            // `find` is a global lookup, and a re-hydrated row resolves by id
            // alone, so ids must be unique across every pool, not just within one.
            issues += duplicates(quests.pools.flatMap { $0.quests.map(\.id) }, file: file, collection: "quests")

            for (poolIndex, pool) in quests.pools.enumerated() {
                let poolPath = "pools[\(poolIndex)]"
                if !questNPCs.contains(pool.npc) {
                    issues.append(.init(severity: .error, file: file, path: "\(poolPath).npc", id: pool.npc,
                                        rule: "enum.quest_npc.unknown",
                                        message: "\"\(pool.npc)\" is not a valid quest NPC (expected one of: \(sorted(questNPCs)))"))
                }
                // `daily` falls back to a synthetic zero-reward job on an empty
                // pool rather than trapping — which would ship as a visible but
                // unearnable board entry.
                require(!pool.quests.isEmpty, file: file, path: "\(poolPath).quests", id: pool.npc,
                        rule: "quest.pool_empty", "pool is empty — daily() would hand out a synthetic job paying nothing")
                // `daily` filters the pool by the player's level before hashing.
                // A pool whose cheapest job starts above level 1 would leave a
                // fresh player with a board that offers nothing at all.
                require(pool.quests.contains { $0.minLevel <= 1 }, file: file, path: "\(poolPath).quests", id: pool.npc,
                        rule: "quest.no_level_one_job",
                        "every job in this pool starts above level 1 — a fresh player would be offered nothing (lowest is \(pool.quests.map(\.minLevel).min() ?? 0))")

                for (index, def) in pool.quests.enumerated() {
                    let path = "\(poolPath).quests[\(index)]"
                    require(def.objective.target >= 1, file: file, path: "\(path).objective.target", id: def.id,
                            rule: "quest.target", "target must be >= 1, found \(def.objective.target)")
                    require(def.minLevel >= 1, file: file, path: "\(path).minLevel", id: def.id,
                            rule: "quest.min_level", "minLevel must be >= 1, found \(def.minLevel)")
                    switch def.objective.kind {
                    case .deliver:
                        require(!def.objective.itemIds.isEmpty, file: file, path: "\(path).objective.itemIds",
                                id: def.id, rule: "quest.no_items", "a deliver objective needs at least one item")
                        for itemId in def.objective.itemIds where !itemIds.contains(itemId) {
                            issues.append(.init(severity: .error, file: file, path: "\(path).objective.itemIds", id: def.id,
                                                rule: "reference.item.unknown",
                                                message: "requires unknown item \"\(itemId)\""))
                        }
                    case .counter:
                        let counter = def.objective.counter ?? ""
                        if !questCounters.contains(counter) {
                            issues.append(.init(severity: .error, file: file, path: "\(path).objective.counter", id: def.id,
                                                rule: "enum.quest_counter.unknown",
                                                message: "\"\(counter)\" is not a counter any hook site ticks (expected one of: \(sorted(questCounters)))"))
                        }
                    }
                    require(def.reward.silver >= 0 && def.reward.xp >= 0 && def.reward.vigor >= 0,
                            file: file, path: "\(path).reward", id: def.id,
                            rule: "quest.negative_reward", "rewards must not be negative")
                }
            }
        }

        return issues
    }

    // MARK: - Localization

    /// Words of a display name, lowercased, apostrophes and punctuation acting
    /// as separators. Two letters or fewer are dropped — they carry no identity
    /// ("of", "'s") and would make the ladder check pass on nothing.
    private static func words(of name: String) -> [String] {
        name.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { $0.count > 2 }
    }

    private static func validateLocalization(_ bundle: ContentBundle, _ locales: LocaleIndex) -> [ContentIssue] {
        var issues: [ContentIssue] = []

        // Every forageable item needs its own flavour line — the exploration
        // screen resolves `exploration.find.<id>` per item, so a missing key is
        // a raw key printed at the player rather than a fallback.
        for (index, zone) in (bundle.zones?.zones ?? []).enumerated() {
            for entry in zone.forage {
                let key = "exploration.find.\(entry.itemId)"
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json",
                                        path: "zones[\(index)].forage", id: zone.id,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // The herb event's lines (2026-11-05): the walk's step line
        // (`ExplorationController.narrateOutcome`, picked and bag-full) and the
        // 🏕 report's events row (`PassiveExpeditionService`, «🍃 рослина»).
        // Required only once a plant can be found.
        if !(bundle.zones?.herbs ?? []).isEmpty {
            for key in ["exploration.outcome.herb.picked", "exploration.outcome.herb.full",
                        "exploration.passive.outcome.herb"] {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json", path: "herbs", id: nil,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // The player's guide (2026-12-06): the menu, every section and topic and
        // the rows drawn from the content — `HelpScreen` opens all of them from
        // `/help`, and `HelpPages.required` is the list it draws from. Required
        // only beside the tuning, without which `HelpBook` draws nothing.
        if bundle.tuning != nil {
            for key in HelpPages.required {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json", path: "help", id: nil,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // Winter in the forest (2026-12-01): every line it prints — the step
        // card's, the meeting's own message, the 🏕 report's tag
        // (`WinterKeys`, each key names its screen). Required only while the
        // tuning carries a winter.
        if let winter = bundle.tuning?.exploration.winter {
            for key in WinterKeys.required(for: winter) {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json", path: "winter", id: nil,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // A chance on a Vigor spend (2026-12-22, `VigorDisplay`), beside the
        // tuning that prices the spends.
        if bundle.tuning != nil {
            for key in VigorChanceKeys.required {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json", path: "vigor.chance", id: nil,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // The King's ration (2026-12-22): the welcome, the upgrade that ends it
        // and the farewell after it (`RationDisplay`). Required only while the
        // tuning carries one.
        if bundle.tuning?.vigor.ration != nil {
            for key in RationKeys.required {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json", path: "ration", id: nil,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        // The palace card prints both of these for the ONE decree the player
        // is carrying (`CapitalController.renderPalaceBody`), so a missing key
        // is a raw `king.first_blood.name` shown to the player. Required only
        // now that the screen exists: a key the validator demands and nothing
        // renders is the mistake this rule was written after.
        for (index, decree) in (bundle.king?.decrees ?? []).enumerated() {
            for suffix in ["name", "desc"] {
                let key = "\(decree.id).\(suffix)"
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json",
                                        path: "decrees[\(index)]", id: decree.id,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
            // One label per condition kind, rendered through `RequirementLine`
            // on the same card. A typed plot gets its own line, so it gets its
            // own key.
            for condition in decree.conditions where condition.kind != .warehouseMaterials {
                let key = condition.plotType.map { "king.cond.\(condition.kind.rawValue).\($0)" }
                    ?? "king.cond.\(condition.kind.rawValue)"
                for locale in locales.missing(key) {
                    issues.append(.init(severity: .error, file: "\(locale).json",
                                        path: "decrees[\(index)].conditions", id: decree.id,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }
        }

        let ladders = Dictionary(bundle.weaponLadders.map { ($0.itemId, $0) },
                                 uniquingKeysWith: { _, last in last })

        for (index, item) in bundle.items.enumerated() {
            let path = "items[\(index)]"

            func require(_ key: String, _ severity: ContentIssue.Severity) {
                for locale in locales.missing(key) {
                    issues.append(.init(severity: severity, file: "\(locale).json", path: path, id: item.id,
                                        rule: "locale.key.missing",
                                        message: "missing key \"\(key)\""))
                }
            }

            // The base name key is resolved by call sites that don't go through
            // `ItemDisplay` (vendor rows, recipe outputs), so it is required for
            // every item, tiered or not.
            require(item.nameKey, .error)

            // Ukrainian sentences AGREE with the item's name — "лук зламався"
            // but "чоботи зламались" — so every name declares the gender of its
            // own noun. Missing, the text falls back to masculine, which is
            // right for sixteen of the shipped names and wrong for the rest;
            // the warning is what stops a new item from shipping a broken
            // ending nobody reads until it appears in a fight.
            let genderKey = "\(item.nameKey).gender"
            let declaredGender = locales.value(genderKey, locale: "uk")
            if declaredGender == nil {
                issues.append(.init(severity: .warning, file: "uk.json", path: path, id: item.id,
                                    rule: "locale.item_gender_missing",
                                    message: "missing key \"\(genderKey)\" — uk copy agreeing with this name will fall back to masculine"))
            } else if ["m", "f", "n", "pl"].contains(declaredGender!) == false {
                issues.append(.init(severity: .error, file: "uk.json", path: path, id: item.id,
                                    rule: "locale.item_gender_invalid",
                                    message: "\"\(genderKey)\" is \"\(declaredGender!)\" — expected m, f, n or pl"))
            }

            if let ladder = ladders[item.id] {
                // `ItemDisplay.nameKey(for:tier:)` / `.descriptionKey(for:tier:)`
                // append `.t<tier>` for anything with a ladder, so these are the
                // keys players actually see. The base `.desc` is never resolved
                // for such an item and must NOT be demanded — all three shipped
                // weapons legitimately lack it.
                for step in ladder.tiers {
                    require("\(item.nameKey).t\(step.tier)", .error)
                    if let descriptionKey = item.descriptionKey {
                        require("\(descriptionKey).t\(step.tier)", .warning)
                    }
                }
                // The rungs of one ladder are the SAME object, upgraded. If no
                // word survives from the first name to the last, the player is
                // told they now carry something else — and the screens that
                // name the weapon generically (the Master's "Re-empower staff")
                // stop matching it. This caught the mage ladder reading
                // патериця → посох → жезл across five tiers.
                for locale in LocaleIndex.locales {
                    let names = ladder.tiers.compactMap {
                        locales.value("\(item.nameKey).t\($0.tier)", locale: locale)
                    }
                    guard names.count == ladder.tiers.count, names.count > 1 else { continue }
                    // A word "survives" if it appears inside SOME word of every
                    // other name, not only as an exact token: "Bow" lives on in
                    // "Longbow", and Ukrainian declines ("посох" → "посоха").
                    let wordLists = names.map { words(of: $0) }
                    let survives = wordLists[0].contains { candidate in
                        wordLists.dropFirst().allSatisfy { other in
                            other.contains { $0.contains(candidate) || candidate.contains($0) }
                        }
                    }
                    if !survives {
                        issues.append(.init(severity: .warning, file: "\(locale).json", path: path, id: item.id,
                                            rule: "locale.ladder_name_drift",
                                            message: "no word survives every tier name (\(names.joined(separator: " → "))) — a ladder is one object being upgraded, not five different ones"))
                    }
                }
            } else if let descriptionKey = item.descriptionKey {
                // nil for items that deliberately have no lore blurb —
                // demanding a key for those would be a false positive.
                require(descriptionKey, .warning)
            }
        }

        for (index, enemy) in bundle.enemies.enumerated() {
            for locale in locales.missing(enemy.nameKey) {
                issues.append(.init(severity: .error, file: "\(locale).json", path: "enemies[\(index)]", id: enemy.id,
                                    rule: "locale.key.missing",
                                    message: "missing key \"\(enemy.nameKey)\""))
            }
        }

        // League names are the only locale keys the data itself names — every
        // other content key is derived from an id. A renamed band would print
        // the raw key stem to the player, so demand it exists.
        for (index, league) in (bundle.arena?.leagues ?? []).enumerated() {
            for locale in locales.missing(league.key) {
                issues.append(.init(severity: .error, file: "\(locale).json", path: "leagues[\(index)]", id: league.key,
                                    rule: "locale.key.missing",
                                    message: "missing key \"\(league.key)\""))
            }
        }

        // Batch C derives its keys from ids the same way items do, so the file
        // carries none of them — which means nothing but this pass stands
        // between a renamed id and a raw key stem rendered to the player.
        func requireKey(_ key: String, file: String, path: String, id: String?) {
            for locale in locales.missing(key) {
                issues.append(.init(severity: .error, file: "\(locale).json", path: path, id: id,
                                    rule: "locale.key.missing", message: "missing key \"\(key)\""))
            }
        }

        // A task of the week (2026-12-27): its line on the guild's board.
        for (index, task) in (bundle.guild?.tasks ?? []).enumerated() {
            guard let kind = task.kind else { continue }
            requireKey(kind.nameKey, file: "guild.json", path: "tasks[\(index)]", id: task.id)
        }

        // A Treasury entry's name: its button in the Treasury's list and the
        // title of its card both print `treasury.item.<id>`.
        for (index, item) in (bundle.treasury?.items ?? []).enumerated() {
            requireKey("treasury.item.\(item.id)", file: "treasury.json", path: "items[\(index)]", id: item.id)
        }

        // A holiday's every line (2026-10-29): the list is `EventKeys.required`,
        // which is also what the watchman, the walk, the fight and the capital
        // render through.
        for (index, event) in (bundle.events?.events ?? []).enumerated() {
            for required in EventKeys.required(for: event, at: index) {
                requireKey(required.key, file: "events.json", path: required.path, id: event.id)
            }
        }

        // Every rung the innkeeper teaches has its OWN line, because the copy is
        // written per dish rather than per mechanism. Missing it would print the
        // raw key stem at the player, so this is an error and the render site
        // carries no fallback.
        for (index, unlock) in bundle.recipeUnlocks.enumerated() {
            requireKey("\(unlock.recipeId).taught", file: "recipes.json",
                       path: "unlocks[\(index)]", id: unlock.recipeId)
        }

        for (index, row) in (bundle.plots?.types ?? []).enumerated() {
            let path = "types[\(index)]"
            requireKey("plot.type.\(row.type).name", file: "plots.json", path: path, id: row.type)
            requireKey("plot.type.\(row.type).desc", file: "plots.json", path: path, id: row.type)

            // Ukrainian agrees with the PLOT's name the same way it agrees with
            // an item's — «Шахта заповнена» but «Курник заповнений». The ready
            // notification hardcoded the feminine ending until 2026-09-15,
            // which was right for three of the four producing plots and wrong
            // for the coop. uk only: English never asks.
            let genderKey = "plot.type.\(row.type).gender"
            let declaredGender = locales.value(genderKey, locale: "uk")
            if declaredGender == nil {
                issues.append(.init(severity: .warning, file: "uk.json", path: path, id: row.type,
                                    rule: "locale.plot_gender_missing",
                                    message: "missing key \"\(genderKey)\" — uk copy agreeing with this name will fall back to masculine"))
            } else if ["m", "f", "n", "pl"].contains(declaredGender!) == false {
                issues.append(.init(severity: .error, file: "uk.json", path: path, id: row.type,
                                    rule: "locale.plot_gender_invalid",
                                    message: "\"\(genderKey)\" is \"\(declaredGender!)\" — expected m, f, n or pl"))
            }

            // A level that renames the plot (2026-11-11) names it on the list,
            // the buttons, the card and the ready push, and the push agrees with
            // the NEW name's gender: «Рудня заповнена», «Хутір заповнений». A
            // missing gender here is an error, unlike the type's: there is no
            // older copy that ever worked without it.
            for (levelIndex, level) in row.levels.enumerated() {
                guard let slug = level.name else { continue }
                let levelPath = "\(path).levels[\(levelIndex)].name"
                requireKey("plot.level.\(slug).name", file: "plots.json", path: levelPath, id: row.type)
                let levelGender = locales.value("plot.level.\(slug).gender", locale: "uk")
                if !["m", "f", "n", "pl"].contains(levelGender ?? "") {
                    issues.append(.init(severity: .error, file: "uk.json", path: levelPath, id: row.type,
                                        rule: "locale.plot_gender_invalid",
                                        message: "\"plot.level.\(slug).gender\" is \(levelGender.map { "\"\($0)\"" } ?? "missing") — expected m, f, n or pl"))
                }
            }
        }

        for (index, card) in (bundle.fortune?.cards ?? []).enumerated() {
            // Both on the reveal (`CapitalController.renderFortuneReveal`); the
            // name also on the fortune screen and the profile. What a card DOES
            // has no key to require — it is printed from the effect.
            for suffix in ["name", "meaning"] {
                requireKey("fortune.card.\(card.id).\(suffix)",
                           file: "fortune.json", path: "cards[\(index)]", id: card.id)
            }
        }

        for (poolIndex, pool) in (bundle.quests?.pools ?? []).enumerated() {
            requireKey("quest.\(pool.npc).board_title",
                       file: "quests.json", path: "pools[\(poolIndex)]", id: pool.npc)
            for (index, def) in pool.quests.enumerated() {
                let path = "pools[\(poolIndex)].quests[\(index)]"
                requireKey("quest.\(def.id).title", file: "quests.json", path: path, id: def.id)
                requireKey("quest.\(def.id).desc",  file: "quests.json", path: path, id: def.id)
                // A counter job names its count on the board and in the journal
                // (`CapitalController.questRequirementLine`).
                if def.objective.kind == .counter, let counter = def.objective.counter {
                    requireKey("quest.counter.\(counter)", file: "quests.json", path: "\(path).objective.counter", id: def.id)
                }
            }
        }

        for locale in LocaleIndex.locales {
            for key in locales.emojiBeforePlaceholderKeys(locale: locale) {
                issues.append(.init(severity: .warning, file: "\(locale).json", path: key, id: nil,
                                    rule: "locale.emoji_before_placeholder",
                                    message: "a supplementary-plane emoji before %{…} breaks Lingo interpolation"))
            }
        }

        return issues
    }

    // MARK: - Item stat budget (Phase 6)
    //
    // The rule that makes "add items forever" safe. Every equippable item's
    // stats are a fixed budget SPENT at a fixed exchange rate, so one number
    // bounds the piece — and because the combat denominators were derived from
    // this same curve, an item that respects its budget cannot move any stat's
    // PERCENTAGE, however many items get added later.
    //
    // Without it, power creep is invisible: each new piece looks reasonable
    // beside the last one, and the drift only shows up as "why is everyone
    // immune at level 30".
    private static func validateBudget(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let budget = bundle.budget else { return [] }
        var issues: [ContentIssue] = []
        // Declaration order — it is the order a missing weight is reported in.
        let knownSlots = EquipmentSlot.allCases.map(\.rawValue)

        func fail(_ file: String, _ path: String, _ rule: String,
                  _ message: @autoclosure () -> String,
                  _ severity: ContentIssue.Severity = .error, id: String? = nil) {
            issues.append(.init(severity: severity, file: file, path: path, id: id,
                                rule: rule, message: message()))
        }

        // MARK: the curve itself
        if budget.base <= 0 {
            fail("tuning/budget.json", "base", "budget.non_positive",
                 "the budget intercept must be positive, found \(budget.base)")
        }
        if budget.perItemLevel <= 0 {
            fail("tuning/budget.json", "perItemLevel", "budget.flat_curve",
                 "at \(budget.perItemLevel) per item level a level-40 item is worth no more than a level-1 one")
        }
        let weights = Dictionary(budget.slotWeights.map { ($0.slot, $0.weight) },
                                 uniquingKeysWith: { first, _ in first })
        for slot in knownSlots where weights[slot] == nil {
            fail("tuning/budget.json", "slotWeights", "budget.slot_missing",
                 "no weight for equipment slot \"\(slot)\" — items in it would be unbounded")
        }
        for (index, row) in budget.slotWeights.enumerated() {
            if !knownSlots.contains(row.slot) {
                fail("tuning/budget.json", "slotWeights[\(index)]", "budget.slot_unknown",
                     "unknown equipment slot \"\(row.slot)\"", id: row.slot)
            }
            if row.weight <= 0 {
                fail("tuning/budget.json", "slotWeights[\(index)]", "budget.slot_weight",
                     "slot weight must be positive, found \(row.weight)", id: row.slot)
            }
        }
        let perPoint = budget.statPerPoint
        for (name, rate) in [("attack", perPoint.attack), ("defense", perPoint.defense),
                             ("hp", perPoint.hp), ("crit", perPoint.crit),
                             ("dodge", perPoint.dodge), ("accuracy", perPoint.accuracy)]
        where rate <= 0 {
            fail("tuning/budget.json", "statPerPoint.\(name)", "budget.exchange_non_positive",
                 "\(name) must buy something per point, found \(rate) — the spend check divides by it")
        }

        // MARK: the rarity ladder
        let rarityFile = "rarities.json"
        if bundle.rarities.isEmpty {
            fail(rarityFile, "rarities", "rarity.empty", "at least one rarity must exist")
        }
        issues += duplicates(bundle.rarities.map(\.id), file: rarityFile, collection: "rarities")
        if let first = bundle.rarities.first, first.budgetMultiplier != 1.0 {
            fail(rarityFile, "rarities[0]", "rarity.baseline_not_one",
                 "the lowest rarity is the baseline every other multiplies against, so it must be 1.0, found \(first.budgetMultiplier)",
                 .error, id: first.id)
        }
        for (index, row) in bundle.rarities.enumerated() {
            if row.glyph.isEmpty {
                fail(rarityFile, "rarities[\(index)].glyph", "rarity.no_glyph",
                     "rarity needs a glyph — the id is not player-facing", .error, id: row.id)
            }
            guard index > 0 else { continue }
            let previous = bundle.rarities[index - 1]
            if row.budgetMultiplier <= previous.budgetMultiplier {
                fail(rarityFile, "rarities[\(index)]", "rarity.budget_not_ascending",
                     "budget multipliers must strictly ascend — \(previous.id) is \(previous.budgetMultiplier), \(row.id) is \(row.budgetMultiplier)",
                     .error, id: row.id)
            }
            if row.valueMultiplier <= previous.valueMultiplier {
                fail(rarityFile, "rarities[\(index)]", "rarity.value_not_ascending",
                     "value multipliers must strictly ascend", .error, id: row.id)
            }
        }
        // The ceiling the whole model rests on: the top rarity, fully enchanted,
        // must stay under 1.75x a common of the same level. Above that the
        // second axis outgrows forty levels of the first, and — measured through
        // the absorption curve — the 70% cap stops being unreachable and starts
        // being the binding constraint, which is a cliff no design can stand on.
        //
        // Since 2026-10-06 the enchant is a ladder, so "the same level" is the
        // item level a step budgets the piece at: the lift is measured against
        // the on-curve common of THAT level, for a piece authored at item level
        // 1 (the one the ladder lifts furthest). With a growth share of 1 or
        // less the lift never passes 1.0, so the ceiling is the rarity's alone
        // — and a share above 1 is refused twice, here and in `master.json`.
        if let top = bundle.rarities.map(\.budgetMultiplier).max(), let master = bundle.master {
            var reach = 1.0
            for step in master.enchantSteps {
                let onCurve = EnchantLadderRules.points(atItemLevel: step.itemLevel, curve: budget)
                let own = EnchantLadderRules.points(atItemLevel: 1, curve: budget)
                guard onCurve > 0 else { continue }
                let lift = EnchantLadderRules.scale(fromItemLevel: 1, toItemLevel: step.itemLevel,
                                                    growthShare: master.enchantGrowthShare, curve: budget)
                reach = max(reach, own * lift.factor / onCurve)
            }
            let full = top * reach
            if full > 1.75 {
                fail(rarityFile, "rarities", "rarity.ceiling_exceeded",
                     "top rarity \(top)x with a full enchant reaches \(full)x a common of the same level, past the 1.75x ceiling")
            }
        }

        // MARK: every equippable item, and every rung of every ladder
        let rarityBudget = Dictionary(bundle.rarities.map { ($0.id, $0.budgetMultiplier) },
                                      uniquingKeysWith: { first, _ in first })

        /// Points an item's stats cost, plus the most a half-up rounding of each
        /// stat could have added. An absolute slack, not a percentage: rounding
        /// error is a fixed number of points, so a percentage tolerance is far
        /// too tight on a level-1 piece and far too loose on a level-40 one.
        ///
        /// The points come from the shared inverse in `BudgetCurve`: the exchange
        /// rate is the item budget's whole contract and must not exist twice.
        /// Slack stays local because it is this check's own rounding tolerance,
        /// not a property of the curve.
        func spend(_ stats: GearStatsDTO) -> (points: Double, slack: Double) {
            var slack = 0.0
            for (value, rate) in [(stats.attack, perPoint.attack), (stats.defense, perPoint.defense),
                                  (stats.hp, perPoint.hp), (stats.crit, perPoint.crit),
                                  (stats.dodge, perPoint.dodge), (stats.accuracy, perPoint.accuracy)]
            where value != 0 && rate > 0 {
                slack += 0.5 / rate
            }
            return (stats.pointsSpent(at: perPoint), slack)
        }

        func checkSpend(_ stats: GearStatsDTO, itemLevel: Int, slot: String, rarity: String,
                        file: String, path: String, id: String) {
            guard let weight = weights[slot] else { return }   // already reported
            // An unknown rarity is reported by the caller that knows where the
            // item came from; returning quietly here avoids naming the same
            // item twice for one mistake.
            guard let multiplier = rarityBudget[rarity] else { return }
            let allowed = weight * (budget.base + budget.perItemLevel * Double(itemLevel)) * multiplier
            let (points, slack) = spend(stats)
            if points > allowed + slack {
                fail(file, path, "budget.overspent",
                     "spends \(String(format: "%.1f", points)) points against a budget of \(String(format: "%.1f", allowed)) for a \(rarity) \(slot) at item level \(itemLevel)",
                     .error, id: id)
            }
        }

        for (index, item) in bundle.items.enumerated() {
            let rarity = item.rarity ?? "common"
            if rarityBudget[rarity] == nil {
                fail("items.json", "items[\(index)].rarity", "rarity.unknown",
                     "unknown rarity \"\(rarity)\"", .error, id: item.id)
            }
            if let level = item.itemLevel, level < 1 {
                fail("items.json", "items[\(index)].itemLevel", "budget.item_level",
                     "item level must be at least 1, found \(level)", .error, id: item.id)
            }
            guard let slot = item.slot, let stats = item.gearStats else { continue }
            checkSpend(stats, itemLevel: item.itemLevel ?? 1, slot: slot, rarity: rarity,
                       file: "items.json", path: "items[\(index)]", id: item.id)
        }

        // A ladder rung is a whole item at that tier, not an increment, so each
        // rung is measured against the budget for ITS item level.
        for (ladderIndex, ladder) in bundle.weaponLadders.enumerated() {
            let owner = bundle.items.first { $0.id == ladder.itemId }
            let slot = owner?.slot ?? "main_hand"
            let rarity = owner?.rarity ?? "common"
            for (stepIndex, step) in ladder.tiers.enumerated() {
                checkSpend(step.stats, itemLevel: step.itemLevel ?? step.tier, slot: slot,
                           rarity: rarity, file: "weapon_upgrades.json",
                           path: "ladders[\(ladderIndex)].tiers[\(stepIndex)]", id: ladder.itemId)
            }
            // Item level has to climb with the rung, or a later tier is a
            // downgrade wearing a bigger number.
            for pair in zip(ladder.tiers, ladder.tiers.dropFirst()) {
                let previous = pair.0.itemLevel ?? pair.0.tier
                let next = pair.1.itemLevel ?? pair.1.tier
                if next <= previous {
                    fail("weapon_upgrades.json", "ladders[\(ladderIndex)]",
                         "budget.ladder_level_not_ascending",
                         "item level must rise with tier — t\(pair.0.tier) is \(previous), t\(pair.1.tier) is \(next)",
                         .error, id: ladder.itemId)
                }
            }
        }

        // MARK: equipment sets
        let setFile = "sets.json"
        issues += duplicates(bundle.gearSets.map(\.id), file: setFile, collection: "sets")
        let setsById = Dictionary(bundle.gearSets.map { ($0.id, $0) },
                                  uniquingKeysWith: { first, _ in first })
        var membersPerSet: [String: [ItemDTO]] = [:]
        for (index, item) in bundle.items.enumerated() {
            guard let setId = item.setId else { continue }
            if setsById[setId] == nil {
                fail("items.json", "items[\(index)].setId", "set.unknown",
                     "references unknown set \"\(setId)\"", .error, id: item.id)
                continue
            }
            membersPerSet[setId, default: []].append(item)
        }
        for (index, set) in bundle.gearSets.enumerated() {
            let path = "sets[\(index)]"
            let members = membersPerSet[set.id] ?? []
            if set.bonuses.isEmpty {
                fail(setFile, "\(path).bonuses", "set.no_bonuses",
                     "a set with no thresholds grants nothing and is indistinguishable from no set at all",
                     .warning, id: set.id)
            }
            for (bonusIndex, bonus) in set.bonuses.enumerated() {
                if bonus.pieces < 2 {
                    fail(setFile, "\(path).bonuses[\(bonusIndex)]", "set.threshold_below_two",
                         "a threshold of \(bonus.pieces) is not a set bonus — it applies to a single piece",
                         .error, id: set.id)
                }
                if bonus.pieces > members.count {
                    fail(setFile, "\(path).bonuses[\(bonusIndex)]", "set.threshold_unreachable",
                         "needs \(bonus.pieces) pieces but only \(members.count) item(s) belong to the set",
                         .error, id: set.id)
                }
                if case .gearMultiplier(let factor) = bonus.effect, factor <= 0 {
                    fail(setFile, "\(path).bonuses[\(bonusIndex)]", "set.multiplier_non_positive",
                         "a gear multiplier of \(factor) erases the wearer's equipment", .error, id: set.id)
                }
            }
            for pair in zip(set.bonuses, set.bonuses.dropFirst()) where pair.1.pieces <= pair.0.pieces {
                fail(setFile, "\(path).bonuses", "set.thresholds_not_ascending",
                     "thresholds must ascend — \(pair.0.pieces) is followed by \(pair.1.pieces)",
                     .error, id: set.id)
            }
            // A set bonus is EXTRA budget bought with slot freedom, so it is a
            // third power axis beside item level and rarity and needs the same
            // kind of ceiling. Capped against the members' own combined budget:
            // unbounded, "wear the whole set" quietly becomes the only correct
            // answer to every slot decision in the game.
            let memberBudget = members.reduce(0.0) { total, item in
                guard let slot = item.slot, let weight = weights[slot] else { return total }
                let multiplier = rarityBudget[item.rarity ?? "common"] ?? 1.0
                return total + weight * (budget.base + budget.perItemLevel * Double(item.itemLevel ?? 1)) * multiplier
            }
            let flatSpend = set.bonuses.reduce(0.0) { total, bonus in
                guard case .flatStats(let stats) = bonus.effect else { return total }
                return total + spend(stats).points
            }
            if memberBudget > 0, flatSpend > memberBudget * 0.25 {
                fail(setFile, "\(path).bonuses", "set.bonus_over_budget",
                     "grants \(String(format: "%.1f", flatSpend)) points against members worth \(String(format: "%.1f", memberBudget)) — past 25% the set bonus outweighs choosing the right pieces",
                     .error, id: set.id)
            }
        }

        return issues
    }

    // MARK: - Bestiary (Phase 5A)
    //
    // The archetype table is design input for the generator AND runtime data
    // (its multipliers price XP, loot and silver), so it is validated as a
    // tuning table even though it ships inside `enemies.json`.
    //
    // The depth-coverage rule is the one that pays for itself. `pickFor` used
    // to answer an uncovered km with `all.first`, so the gap above km 35 read
    // as "every deep encounter is a wild boar" instead of as missing content.
    // Now the gap is reported here and the roll honestly returns nil.
    /// `zones.json` — the foraging pools, content since Phase 8E.
    ///
    /// Held to the same rules as the bestiary's depth bands, and for the same
    /// reason: the roll now returns nil where nothing covers a km, so a gap is
    /// a step that finds nothing rather than a step that finds the wrong thing
    /// forever. That is only an improvement if somebody is told about the gap.
    private static func validateZones(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let file = bundle.zones else { return [] }
        var issues: [ContentIssue] = []
        let name = "zones.json"
        let knownItems = Set(bundle.items.map(\.id))

        func fail(_ path: String, _ rule: String, _ message: String,
                  _ severity: ContentIssue.Severity = .error, id: String? = nil) {
            issues.append(.init(severity: severity, file: name, path: path, id: id,
                                rule: rule, message: message))
        }

        issues += duplicates(file.zones.map(\.id), file: name, collection: "zones")

        for (index, zone) in file.zones.enumerated() {
            let path = "zones[\(index)]"
            guard let range = zone.depth.closedRange else {
                fail("\(path).depth", "zone.depth_inverted",
                     "depth range is inverted: \(zone.depth.min)...\(zone.depth.max)", id: zone.id)
                continue
            }
            if range.lowerBound < 1 {
                fail("\(path).depth", "zone.depth_range",
                     "depth starts at \(range.lowerBound); km numbering starts at 1", id: zone.id)
            }
            if zone.forage.isEmpty {
                fail("\(path).forage", "zone.pool_empty",
                     "a zone with no forage pool makes every loot roll in its band find nothing",
                     id: zone.id)
            }
            var total = 0
            for (entryIndex, entry) in zone.forage.enumerated() {
                let entryPath = "\(path).forage[\(entryIndex)]"
                if !knownItems.contains(entry.itemId) {
                    fail("\(entryPath).itemId", "zone.unknown_item",
                         "unknown item \"\(entry.itemId)\"", id: zone.id)
                }
                if entry.weight <= 0 {
                    fail("\(entryPath).weight", "zone.weight_range",
                         "weight must be positive, found \(entry.weight) — a zero-weight entry can never be found and is content nobody will ever see",
                         id: zone.id)
                }
                // What one find hands over (2026-11-13, the ore's 2–4). Absent is
                // the default 1–2; a range the roll cannot draw from, or one that
                // could hand over nothing, the game would quietly read as 1–2
                // (`ForageEntryDTO.quantityRange`) — so it is refused here.
                if let quantity = entry.quantity, quantity.min < 1 || quantity.max < quantity.min {
                    fail("\(entryPath).quantity", "zone.forage_quantity_range",
                         "a find would hand over \(quantity.min)...\(quantity.max) — both ends must be at least 1, the lower first",
                         id: zone.id)
                }
                total += Swift.max(0, entry.weight)
            }
            if !zone.forage.isEmpty && total <= 0 {
                fail("\(path).forage", "zone.pool_unreachable",
                     "every weight in the pool is zero, so the roll can never return anything",
                     id: zone.id)
            }
            issues += duplicates(zone.forage.map(\.itemId), file: name,
                                 collection: "\(path).forage")
        }

        // The herb event's pool (2026-11-05, `spec-bestiary.md` §16) — one for
        // the whole forest. Its weight lives in `tuning/exploration.json`, so
        // the two halves are checked together, like silver and its table: a
        // weight with no pool rolls an event that finds nothing, and a pool no
        // row can reach is content nobody will ever see.
        for (index, entry) in file.herbs.enumerated() {
            let entryPath = "herbs[\(index)]"
            if !knownItems.contains(entry.itemId) {
                fail("\(entryPath).itemId", "zone.herb_unknown_item",
                     "unknown item \"\(entry.itemId)\"")
            }
            if entry.weight <= 0 {
                fail("\(entryPath).weight", "zone.herb_weight_range",
                     "weight must be positive, found \(entry.weight) — a zero-weight plant can never be found")
            }
            // A herb entry shares the forage entry's shape since 2026-11-13, but
            // the herb event hands over one plant (`ExplorationService.rollHerb`,
            // the owner's sample): a range here would be a number nothing reads.
            if let quantity = entry.quantity {
                fail("\(entryPath).quantity", "zone.herb_quantity_unread",
                     "a plant is picked one at a time — \(quantity.min)...\(quantity.max) here would be read by nothing")
            }
        }
        issues += duplicates(file.herbs.map(\.itemId), file: name, collection: "herbs")
        if let exploration = bundle.tuning?.exploration {
            let herbWeighted = exploration.weightTiers.contains { $0.herb > 0 }
                || exploration.passive.weights.herb > 0
            if herbWeighted && file.herbs.allSatisfy({ $0.weight <= 0 }) {
                fail("herbs", "zone.herb_pool_empty",
                     "a weight row in exploration.json rolls the herb event, but the herb pool is empty — every such step would find nothing")
            }
            if !herbWeighted && !file.herbs.isEmpty {
                fail("herbs", "zone.herb_unreachable",
                     "the herb pool is filled but every weight row gives the herb event 0 — no plant can ever be found",
                     .warning)
            }
        }

        // Coverage, walked to the deepest km any enemy can spawn at — the two
        // tables describe the same wilderness, so a band one covers and the
        // other does not is a hole in exactly one of them.
        let horizon = ForestHorizon.km(of: bundle.enemies.compactMap { $0.depth?.closedRange }
            .filter { $0 != 0...0 })
        if let horizon, !file.zones.isEmpty {
            let covered = file.zones.compactMap { $0.depth.closedRange }
            let gaps = (1...horizon).filter { km in !covered.contains { $0.contains(km) } }
            if !gaps.isEmpty {
                fail("zones", "zone.depth_gap",
                     "no zone covers km \(gaps.map(String.init).joined(separator: ", ")) — foraging there finds nothing at all",
                     .warning)
            }
            // And past it, where the walk goes on (`ForestHorizon`): one zone
            // answers there. None is the silent forest found on 2026-10-20;
            // two leave the second marked for nothing, since the first in the
            // file is the only one ever read.
            let beyond = file.zones.filter(\.beyondHorizon)
            if beyond.isEmpty {
                fail("zones", "zone.horizon_empty",
                     "no zone is marked beyondHorizon, so every find past km \(horizon) turns into nothing",
                     .warning)
            } else if beyond.count > 1 {
                fail("zones", "zone.horizon_ambiguous",
                     "\(beyond.map(\.id).joined(separator: ", ")) are all marked beyondHorizon — past km \(horizon) only the first is ever read",
                     .warning)
            }
        }

        return issues
    }

    private static func validateBestiary(_ bundle: ContentBundle) -> [ContentIssue] {
        guard !bundle.enemies.isEmpty || !bundle.enemyArchetypes.isEmpty else { return [] }
        var issues: [ContentIssue] = []
        let file = "enemies.json"
        let known = ["trash", "normal", "skirmisher", "brute", "elite", "boss"]

        func fail(_ path: String, _ rule: String, _ message: @autoclosure () -> String,
                  _ severity: ContentIssue.Severity = .error, id: String? = nil) {
            issues.append(.init(severity: severity, file: file, path: path, id: id,
                                rule: rule, message: message()))
        }

        // MARK: archetype table
        let present = bundle.enemyArchetypes.map(\.id)
        for name in known where !present.contains(name) {
            fail("archetypes", "enemy.archetype_missing", "no row for archetype \"\(name)\"")
        }
        issues += duplicates(present, file: file, collection: "archetypes")
        for (index, row) in bundle.enemyArchetypes.enumerated() {
            let path = "archetypes[\(index)]"
            if !known.contains(row.id) {
                fail(path, "enemy.archetype_unknown", "unknown archetype \"\(row.id)\"", id: row.id)
            }
            if row.rounds <= 0 {
                fail(path, "enemy.archetype_rounds",
                     "rounds must be positive, found \(row.rounds)", id: row.id)
            }
            if row.hpLossPercent <= 0 {
                fail(path, "enemy.archetype_danger",
                     "hpLossPercent must be positive, found \(row.hpLossPercent)", id: row.id)
            }
            for (name, value) in [("mitigationPercent", row.mitigationPercent),
                                  ("dodgePercent", row.dodgePercent),
                                  ("critPercent", row.critPercent)] where value < 0 || value > 100 {
                fail("\(path).\(name)", "enemy.archetype_percent_range",
                     "\(name) must sit inside 0...100, found \(value)", id: row.id)
            }
            for (name, value) in [("xpMultiplier", row.xpMultiplier),
                                  ("lootMultiplier", row.lootMultiplier)] where value <= 0 {
                fail("\(path).\(name)", "enemy.archetype_multiplier",
                     "\(name) must be positive, found \(value)", id: row.id)
            }
            if row.spawnWeight < 0 {
                fail("\(path).spawnWeight", "enemy.archetype_weight",
                     "spawn weight must not be negative", id: row.id)
            }
            if row.minLevel < 1 {
                fail("\(path).minLevel", "enemy.archetype_floor_range",
                     "minLevel must be at least 1, found \(row.minLevel)", id: row.id)
            }
        }

        // The level cap arrives with the progression bundle, so the two rules
        // that need it sit here rather than in the loop above.
        let maxLevel = bundle.tuning?.progression.maxLevel
        // A floor above the cap would make the archetype unauthorable, which is
        // a table typo rather than a design choice.
        for (index, row) in bundle.enemyArchetypes.enumerated() {
            guard let maxLevel, row.minLevel > maxLevel else { continue }
            fail("archetypes[\(index)].minLevel", "enemy.archetype_floor_above_cap",
                 "minLevel \(row.minLevel) is above the player cap \(maxLevel), so no enemy of this archetype could ever be authored",
                 id: row.id)
        }
        let archetypeFloor = Dictionary(bundle.enemyArchetypes.map { ($0.id, $0.minLevel) },
                                        uniquingKeysWith: { first, _ in first })

        // MARK: per-enemy design fields
        for (index, enemy) in bundle.enemies.enumerated() {
            let path = "enemies[\(index)]"
            if !known.contains(enemy.archetype) {
                fail("\(path).archetype", "enemy.archetype_unknown",
                     "unknown archetype \"\(enemy.archetype)\"", id: enemy.id)
            }
            if enemy.level < 1 {
                fail("\(path).level", "enemy.level_range",
                     "level must be at least 1, found \(enemy.level)", id: enemy.id)
            }
            if let maxLevel, enemy.level > maxLevel {
                fail("\(path).level", "enemy.level_above_cap",
                     "level \(enemy.level) is above the player cap \(maxLevel), so `levelDiff` can only ever punish",
                     .warning, id: enemy.id)
            }
            if let weight = enemy.spawnWeight, weight < 0 {
                fail("\(path).spawnWeight", "enemy.negative_weight",
                     "spawn weight must not be negative, found \(weight)", id: enemy.id)
            }
            // `ForestHorizon.covers` lets a marked band answer past the horizon
            // whatever the band is, so the training dummy marked by mistake
            // would step out of the trees at km 50.
            if enemy.beyondHorizon && (enemy.depth?.closedRange ?? 0...0) == 0...0 {
                fail("\(path).beyondHorizon", "enemy.beyond_never_spawns",
                     "marked beyondHorizon but has no depth band — it would spawn past the horizon and nowhere else",
                     id: enemy.id)
            }
            // The archetype's level floor. Enemy stats are frozen at design
            // time, so this file is the only place the floor can be broken —
            // and an elite below level 14 meets a player with no techniques
            // unlocked at all, where its own contract asks for 62% of a bar.
            //
            // Applied to every row, including the `0...0` sentinels that never
            // spawn from the wilderness: a rule with an exception for "it is
            // only reachable another way" is a rule that stops being checked.
            if let floor = archetypeFloor[enemy.archetype], enemy.level < floor {
                fail("\(path).level", "enemy.below_archetype_floor",
                     "level \(enemy.level) is below the \(enemy.archetype) floor of \(floor)",
                     id: enemy.id)
            }
        }

        // MARK: depth coverage
        //
        // Walked up to the player level cap. The original invariant was "km tracks
        // level" — an enemy of level N spawned from km N — and since 2026-10-02 it
        // is not: a creature's number is its rung, and its band is km 3N−3…3N+1
        // (`spec-bestiary.md` §10.2), so the roster reaches km 49 and this walk
        // covers only its first 40 km. What survives is the plain reading: a km
        // with nothing on it rolls no encounter at all. Enemies with the `0...0`
        // sentinel never spawn and are excluded — counting them would hide the
        // very gap this looks for.
        if let horizon = maxLevel, !bundle.enemies.isEmpty {
            let spawnable = bundle.enemies.compactMap { enemy -> (ClosedRange<Int>, Double?)? in
                guard let range = enemy.depth?.closedRange, range != 0...0 else { return nil }
                return (range, enemy.spawnWeight)
            }
            var uncovered: [Int] = []
            for km in 1...horizon where !spawnable.contains(where: { $0.0.contains(km) }) {
                uncovered.append(km)
            }
            if !uncovered.isEmpty {
                let shown = uncovered.prefix(8).map(String.init).joined(separator: ", ")
                let tail = uncovered.count > 8 ? ", … (\(uncovered.count) km total)" : ""
                fail("enemies", "enemy.depth_gap",
                     "no enemy can spawn at km \(shown)\(tail) — exploration there rolls no encounter at all",
                     .warning)
            }
            // A band whose every candidate is weighted zero would make the
            // weighted roll fall back to a uniform draw, silently ignoring the
            // weights the band was written with.
            for km in 1...horizon {
                let band = spawnable.filter { $0.0.contains(km) }
                guard !band.isEmpty, band.allSatisfy({ ($0.1 ?? 1) == 0 }) else { continue }
                fail("enemies", "enemy.band_all_zero_weight",
                     "every enemy that can spawn at km \(km) is weighted 0")
                break
            }
        }

        // MARK: past the horizon
        //
        // The forest has no edge: «Крок вперед» goes on past the deepest band
        // for as long as the Vigor lasts (`ForestHorizon`). Until 2026-10-20
        // nobody lived there, 93% of steps read «Лише тиша», and the gap walk
        // above never saw it — it stops at the level cap. A roster with no
        // creature marked `beyondHorizon` is that silent forest again.
        let spawnBands = bundle.enemies.compactMap { $0.depth?.closedRange }.filter { $0 != 0...0 }
        if let horizon = ForestHorizon.km(of: spawnBands),
           !bundle.enemies.contains(where: { $0.beyondHorizon && ($0.depth?.closedRange ?? 0...0) != 0...0 }) {
            fail("enemies", "enemy.horizon_empty",
                 "no creature is marked beyondHorizon, so every step past km \(horizon) rolls no encounter at all — and nothing stops a player walking on",
                 .warning)
        }

        // MARK: XP never falls with depth
        //
        // Every trip walks out from the manor through the weaker bands, and a deeper
        // creature pays more: that is what makes depth worth walking. The level-gap rule
        // (`xpLevelDiff`, `spec-bestiary.md` §17) only sharpens it, and its floor leaves
        // the ratio between two creatures as authored — so the ladder itself is a
        // property of the roster and is checked here: a creature whose band starts deeper
        // may not pay less than one whose band starts shallower. Creatures sharing a
        // starting km are not ordered.
        let spawning = bundle.enemies.compactMap { enemy -> (id: String, km: Int, xp: Int)? in
            guard let range = enemy.depth?.closedRange, range != 0...0 else { return nil }
            return (enemy.id, range.lowerBound, enemy.xpReward)
        }
        for deeper in spawning {
            for shallower in spawning where shallower.km < deeper.km && shallower.xp > deeper.xp {
                fail("enemies", "enemy.xp_falls_with_depth",
                     "\(deeper.id) starts at km \(deeper.km) and pays \(deeper.xp) XP — less than \(shallower.id), which starts at km \(shallower.km) and pays \(shallower.xp)",
                     id: deeper.id)
            }
        }

        return issues
    }

    // MARK: - Tuning tables
    //
    // Phase 4. Different in kind from every rule above: a catalog rule mostly
    // asks "does this id resolve", while these ask "can the game survive this
    // number". Several of the values below are read straight into an operation
    // that TRAPS on a bad input — `ClosedRange(min...max)` on an inverted
    // variance, `Int.random(in: 0..<total)` on a non-positive weight total, an
    // array subscript on an empty warehouse table, a division by a piece's
    // starting durability inside `MasterCatalog.repairCost` (an item rule since
    // 2026-10-05 — `validateDurability`). For those the
    // validator is not a style checker, it is the thing standing between a typo
    // and a crash on the first fight of the session.
    private static func validateTuning(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let tuning = bundle.tuning else { return [] }
        var issues: [ContentIssue] = []
        let itemIds = Set(bundle.items.map(\.id))
        let enemyIds = Set(bundle.enemies.map(\.id))
        let knownClasses = ["warrior", "archer", "mage"]
        let knownKinds = ["special_atk", "special_def", "super"]

        func fail(_ file: String, _ path: String, _ rule: String,
                  _ message: @autoclosure () -> String,
                  _ severity: ContentIssue.Severity = .error) {
            issues.append(.init(severity: severity, file: "tuning/\(file)", path: path,
                                id: nil, rule: rule, message: message()))
        }

        func require(_ passed: Bool, _ file: String, _ path: String, _ rule: String,
                     _ message: @autoclosure () -> String,
                     _ severity: ContentIssue.Severity = .error) {
            guard !passed else { return }
            fail(file, path, rule, message(), severity)
        }

        /// Every per-class table must carry each class exactly once. A missing
        /// row cannot be defaulted — `fleeChance(forClass:)` is non-optional and
        /// non-throwing, so it would have to invent a number.
        func checkClassCoverage(_ values: [String], file: String, path: String) {
            for cls in knownClasses where !values.contains(cls) {
                fail(file, path, "tuning.class_missing", "no row for class \"\(cls)\"")
            }
            for value in values where !knownClasses.contains(value) {
                fail(file, path, "tuning.class_unknown", "unknown character class \"\(value)\"")
            }
            for (index, value) in values.enumerated()
            where values.firstIndex(of: value) != index {
                fail(file, "\(path)[\(index)]", "tuning.class_duplicate",
                     "class \"\(value)\" appears more than once")
            }
        }

        func checkFraction(_ value: Double, _ file: String, _ path: String,
                           _ rule: String, upperBound: Double = 1.0) {
            require(value >= 0 && value <= upperBound, file, path, rule,
                    "\(path) must be between 0 and \(upperBound), found \(value)")
        }

        // MARK: combat.json
        do {
            let file = "combat.json"
            let combat = tuning.combat
            let hit = combat.hitChance
            require(hit.min <= hit.base && hit.base <= hit.max, file, "hitChance",
                    "tuning.combat.hit_chance_order",
                    "expected min <= base <= max, found \(hit.min) / \(hit.base) / \(hit.max)")
            require(hit.min >= 0 && hit.max <= 100, file, "hitChance",
                    "tuning.combat.hit_chance_range",
                    "hit chance bounds must sit inside 0...100, found \(hit.min)...\(hit.max)")
            // `varianceRange` builds a `ClosedRange`, which TRAPS when the lower
            // bound exceeds the upper. This rule is the only thing between an
            // inverted pair and a crash on the first landed hit.
            require(combat.variance.min <= combat.variance.max, file, "variance",
                    "tuning.combat.variance_inverted",
                    "variance min \(combat.variance.min) exceeds max \(combat.variance.max) — ClosedRange would trap")
            require(combat.variance.min > 0, file, "variance.min",
                    "tuning.combat.variance_non_positive",
                    "variance floor must be positive, found \(combat.variance.min)")
            require(combat.critMultiplier >= 1.0, file, "critMultiplier",
                    "tuning.combat.crit_weaker_than_hit",
                    "a crit multiplier below 1.0 makes crits hit softer than normal, found \(combat.critMultiplier)")
            checkFraction(combat.defendChipFraction, file, "defendChipFraction",
                          "tuning.combat.chip_fraction_range")
            require(enemyIds.contains(combat.trainingDummyEnemyId), file, "trainingDummyEnemyId",
                    "tuning.combat.dummy_unknown",
                    "references unknown enemy \"\(combat.trainingDummyEnemyId)\"")
            // The forest grows with the manor (`spec-bestiary.md` §11). A negative
            // step would make every upgrade WEAKEN the creatures, which inverts the
            // decision rather than tuning it. Zero is legal: it is the off switch.
            require(combat.estateScaling.perTier >= 0, file, "estateScaling.perTier",
                    "tuning.combat.estate_scaling_negative",
                    "a negative step makes the forest weaker as the estate grows, found \(combat.estateScaling.perTier)")

            for kind in knownKinds where !combat.techniques.contains(where: { $0.kind == kind }) {
                fail(file, "techniques", "tuning.combat.technique_missing", "no row for technique \"\(kind)\"")
            }
            for (index, row) in combat.techniques.enumerated() {
                let path = "techniques[\(index)]"
                require(knownKinds.contains(row.kind), file, path, "tuning.combat.technique_unknown",
                        "unknown technique kind \"\(row.kind)\"")
                require(row.requiredLevel >= 1, file, path, "tuning.combat.technique_level",
                        "requiredLevel must be >= 1, found \(row.requiredLevel)")
                // A second use granted before the technique can be learned is a
                // budget the player can never observe changing.
                require(row.secondUseAtLevel >= row.requiredLevel, file, path,
                        "tuning.combat.second_use_before_unlock",
                        "secondUseAtLevel \(row.secondUseAtLevel) is below requiredLevel \(row.requiredLevel)")
                require(row.requiredLevel <= tuning.progression.maxLevel, file, path,
                        "tuning.combat.technique_unreachable",
                        "requiredLevel \(row.requiredLevel) is above maxLevel \(tuning.progression.maxLevel) — the technique can never be learned")
            }

            require(combat.stances.durationRounds >= 1, file, "stances.durationRounds",
                    "tuning.combat.stance_duration",
                    "a stance lasting \(combat.stances.durationRounds) rounds can never apply")
            require(combat.stances.defaultActivationVigor >= 0, file, "stances.defaultActivationVigor",
                    "tuning.combat.negative_vigor", "activation vigor must not be negative")
            checkClassCoverage(combat.stances.byId.map(\.characterClass), file: file, path: "stances.byId")
            issues += duplicates(combat.stances.byId.map(\.id), file: "tuning/combat.json", collection: "stances")
            for (index, row) in combat.stances.byId.enumerated() {
                let path = "stances.byId[\(index)]"
                require(row.activationVigor >= 0, file, path, "tuning.combat.negative_vigor",
                        "activation vigor must not be negative, found \(row.activationVigor)")
                // Every lift is a multiplier of the character's own stat since
                // Phase 8C. Zero is not "no effect", it DELETES the stat — and a
                // stance that zeroes a defender's DEF is a bug that reads like a
                // balance number, so it is refused rather than warned about.
                for (name, value) in [("attackMultiplier", row.attackMultiplier),
                                      ("defenseMultiplier", row.defenseMultiplier),
                                      ("critMultiplier", row.critMultiplier),
                                      ("accuracyMultiplier", row.accuracyMultiplier),
                                      ("dodgeMultiplier", row.dodgeMultiplier)] {
                    require(value > 0, file, "\(path).\(name)", "tuning.combat.stance_multiplier",
                            "\(name) must be positive (1.0 = no change), found \(value)")
                }
                require(row.vigorMultiplier >= 0, file, path, "tuning.combat.stance_vigor_multiplier",
                        "vigorMultiplier must not be negative, found \(row.vigorMultiplier)")
                // A stance that lifts nothing and costs Vigor is a button that
                // makes the player weaker. Only reachable by a hand edit that
                // dropped the payload, which is exactly when it is worth saying.
                let lifts = [row.attackMultiplier, row.defenseMultiplier, row.critMultiplier,
                             row.accuracyMultiplier, row.dodgeMultiplier]
                if lifts.allSatisfy({ $0 == 1.0 }) {
                    fail(file, path, "tuning.combat.stance_does_nothing",
                         "stance \"\(row.id)\" changes no stat but still costs \(row.activationVigor) vigor",
                         .warning)
                }
            }

            checkClassCoverage(combat.specialAttack.map(\.characterClass), file: file, path: "specialAttack")
            for (index, row) in combat.specialAttack.enumerated() {
                let path = "specialAttack[\(index)]"
                require(row.vigor >= 0, file, path, "tuning.combat.negative_vigor",
                        "vigor cost must not be negative, found \(row.vigor)")
                // Each effect carries its own sanity envelope. No `default:` —
                // a new effect kind has to be validated deliberately, not
                // waved through by an else branch.
                switch row.effect {
                case .armourBreak(let rounds):
                    require(rounds >= 1, file, "\(path).effect.rounds",
                            "tuning.combat.effect_rounds",
                            "an armour break lasting \(rounds) rounds never applies")
                case .guaranteedCrit(let multiplier):
                    // The owner's cap (2026-09-27): no technique blow may hit
                    // harder than an ordinary crit. At ×2.0 a level-26 archer
                    // killed the strongest beast in the game with two taps,
                    // every time. The technique still pays for itself at the
                    // cap — the crit is guaranteed and the shot cannot miss,
                    // about half again an ordinary attack's expected damage —
                    // which is why this used to demand MORE than the standard
                    // and no longer does.
                    require(multiplier <= combat.critMultiplier, file, "\(path).effect.critMultiplier",
                            "tuning.combat.effect_crit_above_standard",
                            "a guaranteed crit at ×\(multiplier) hits harder than the standard ×\(combat.critMultiplier) — no technique blow may exceed an ordinary crit")
                    require(multiplier > 1.0, file, "\(path).effect.critMultiplier",
                            "tuning.combat.effect_crit_no_lift",
                            "a guaranteed crit at ×\(multiplier) deals no more than a plain hit")
                case .burn(let rounds, let fraction):
                    require(rounds >= 1, file, "\(path).effect.rounds",
                            "tuning.combat.effect_rounds",
                            "a burn lasting \(rounds) rounds never ticks")
                    require(fraction > 0, file, "\(path).effect.fractionOfAttack",
                            "tuning.combat.effect_burn_zero",
                            "a burn dealing 0 × ATK is a technique with no effect")
                }
            }

            checkClassCoverage(combat.specialDefense.byClass.map(\.characterClass),
                               file: file, path: "specialDefense.byClass")
            for (index, row) in combat.specialDefense.byClass.enumerated() {
                require(row.vigor >= 0, file, "specialDefense.byClass[\(index)]",
                        "tuning.combat.negative_vigor",
                        "vigor cost must not be negative, found \(row.vigor)")
            }
            require(combat.specialDefense.effectPersistRounds >= 0, file,
                    "specialDefense.effectPersistRounds", "tuning.combat.negative_rounds",
                    "effectPersistRounds must not be negative")
            checkFraction(combat.specialDefense.ironBulwarkChipFraction, file,
                          "specialDefense.ironBulwarkChipFraction", "tuning.combat.chip_fraction_range")
            checkFraction(combat.specialDefense.mirrorWardReflectFraction, file,
                          "specialDefense.mirrorWardReflectFraction", "tuning.combat.reflect_fraction_range")
            // A MULTIPLE of the archer's own dodge since Phase 8D, held to the
            // same rule as the stance lifts: zero does not mean "no effect",
            // it deletes the stat, and a value below 1.0 is a defensive
            // technique that makes the defender easier to hit.
            require(combat.specialDefense.shadowVeilDodgeMultiplier >= 1.0, file,
                    "specialDefense.shadowVeilDodgeMultiplier", "tuning.combat.dodge_multiplier",
                    "shadowVeilDodgeMultiplier must be at least 1.0 (1.0 = no change), found \(combat.specialDefense.shadowVeilDodgeMultiplier)")

            checkClassCoverage(combat.flee.byClass.map(\.characterClass), file: file, path: "flee.byClass")
            for (index, row) in combat.flee.byClass.enumerated() {
                let path = "flee.byClass[\(index)]"
                require(row.chance >= 1 && row.chance <= 100, file, path, "tuning.combat.flee_chance_range",
                        "flee chance must sit inside 1...100, found \(row.chance)")
                require(row.extraVigor >= 0, file, path, "tuning.combat.negative_vigor",
                        "extraVigor must not be negative, found \(row.extraVigor)")
            }
            // A negative ceiling is not a disabled one — the counter is compared
            // with `>=`, so -1 and 0 both guarantee the FIRST attempt. Refused
            // because the author who typed -1 meant something else.
            require(combat.flee.maxFailures >= 0, file, "flee.maxFailures",
                    "tuning.combat.flee_max_failures",
                    "maxFailures must not be negative (0 = the first attempt always succeeds), found \(combat.flee.maxFailures)")

            require(combat.defend.archerChipMultiplier >= 0, file, "defend.archerChipMultiplier",
                    "tuning.combat.negative_multiplier", "chip multiplier must not be negative")
            require(combat.defend.mageChipMultiplier >= 0, file, "defend.mageChipMultiplier",
                    "tuning.combat.negative_multiplier", "chip multiplier must not be negative")
            require(combat.defend.archerDodgeMultiplier >= 1.0, file, "defend.archerDodgeMultiplier",
                    "tuning.combat.dodge_multiplier",
                    "archerDodgeMultiplier must be at least 1.0 (1.0 = no change), found \(combat.defend.archerDodgeMultiplier)")
            checkFraction(combat.defend.mageBarrierDamageFraction, file,
                          "defend.mageBarrierDamageFraction", "tuning.combat.barrier_fraction_range")
            // Shadow Veil's knife is its own number since schema v28; the same
            // range as every other chip, because it is one.
            checkFraction(combat.specialDefense.shadowVeilChipFraction, file,
                          "specialDefense.shadowVeilChipFraction", "tuning.combat.chip_fraction_range")
        }

        // MARK: vigor.json
        do {
            let file = "vigor.json"
            let drain = tuning.vigor.drain
            let costs: [(String, Int)] = [
                ("walkRoom", drain.walkRoom), ("walkRoomDoubleSpeed", drain.walkRoomDoubleSpeed),
                ("combatRound", drain.combatRound), ("combatAttack", drain.combatAttack),
                ("combatDefend", drain.combatDefend), ("combatFlee", drain.combatFlee),
                ("idle", drain.idle)
            ]
            for (name, value) in costs {
                require(value >= 0, file, "drain.\(name)", "tuning.vigor.negative_drain",
                        "drain must not be negative, found \(value)")
            }
            // A free step is not a balance choice, it is an unbounded loot
            // faucet: exploration would cost the player nothing at all.
            require(drain.walkRoom > 0, file, "drain.walkRoom", "tuning.vigor.free_step",
                    "walking a room must cost vigor, found \(drain.walkRoom)")
            checkFraction(tuning.vigor.starvation.statPenalty, file, "starvation.statPenalty",
                          "tuning.vigor.starvation_range")
            checkFraction(tuning.vigor.starvation.hpDrainPercent, file, "starvation.hpDrainPercent",
                          "tuning.vigor.starvation_range")
            checkFraction(tuning.vigor.healing.regenPerMinute, file, "healing.regenPerMinute",
                          "tuning.vigor.regen_range")
            require(tuning.vigor.healing.maxIdleMinutes > 0, file, "healing.maxIdleMinutes",
                    "tuning.vigor.regen_window", "idle credit window must be positive")
            if let ration = tuning.vigor.ration {
                // It must end somewhere: a ration to the last tier is a price
                // cut for everyone under another name.
                let topTier = bundle.estateUpgrades.progression.map(\.toTier).max() ?? 1
                require(ration.maxEstateTier >= 1 && ration.maxEstateTier < topTier, file, "ration.maxEstateTier",
                        "tuning.vigor.ration_tier",
                        "the ration must end on an estate tier below the top one (1..<\(topTier)), found \(ration.maxEstateTier)")
                // Costs are small whole numbers: too gentle a share rounds a step
                // straight back.
                let step = drain.walkRoom
                require((1...99).contains(ration.percentOff)
                            && Int((Double(step) * Double(100 - ration.percentOff) / 100).rounded()) < step,
                        file, "ration.percentOff", "tuning.vigor.ration_moves_nothing",
                        "\(ration.percentOff)% off leaves a \(step)-point step at \(step) after rounding")
            }
        }

        // MARK: exploration.json
        do {
            let file = "exploration.json"
            let exploration = tuning.exploration
            // `Int.random(in: 0..<total)` traps on a non-positive upper bound.
            require(exploration.eventWeightTotal > 0, file, "eventWeightTotal",
                    "tuning.exploration.total_non_positive",
                    "the roll range must be positive, found \(exploration.eventWeightTotal) — Int.random would trap")
            checkFraction(exploration.tripDamagePercent, file, "tripDamagePercent",
                          "tuning.exploration.trip_damage_range")
            // A cap of 0 would take the trip out of the forest altogether — a
            // weight of 0 says that, and says it in the table where it is read.
            // A share of every meeting: 1 would leave a km's own beasts none, and
            // `most` below `each` would cut the very first beast behind.
            let roaming = exploration.roaming
            require(roaming.each >= 0 && roaming.each < 1 && roaming.most >= 0 && roaming.most < 1
                        && roaming.each <= roaming.most,
                    file, "roaming", "tuning.exploration.roaming_range",
                    "roaming gives \(roaming.each) to each beast behind and \(roaming.most) to all — expected 0 ≤ each ≤ most < 1")
            if let cap = exploration.tripMaxInARow {
                require(cap >= 1, file, "tripMaxInARow", "tuning.exploration.trip_cap_range",
                        "the most trips in a row must be at least 1, found \(cap) — to remove the trip, give it weight 0")
            }
            // Empty would crash the `tiers[count - 1]` fallback in `weights`.
            require(!exploration.weightTiers.isEmpty, file, "weightTiers",
                    "tuning.exploration.tiers_empty", "the weight table must not be empty")
            // Every four-weight row gets the same two checks, wherever it
            // lives — the tier ladder and the passive table both roll through
            // `Int.random(in: 0..<eventWeightTotal)`, so a row that sums to
            // anything else silently dumps the remainder in the last bucket.
            func checkWeights(_ weights: [Int], _ path: String) {
                for weight in weights where weight < 0 {
                    fail(file, path, "tuning.exploration.negative_weight",
                         "weights must not be negative, found \(weight)")
                }
                let sum = weights.reduce(0, +)
                require(sum == exploration.eventWeightTotal, file, path,
                        "tuning.exploration.weights_dont_sum",
                        "weights sum to \(sum) but eventWeightTotal is \(exploration.eventWeightTotal) — the remainder silently falls into the last bucket")
            }
            // Contiguous from 0 is what makes "exact match, otherwise the LAST
            // row" mean "the bare tier". A gap or a reorder silently changes
            // which weights a re-entered room gets.
            for (index, row) in exploration.weightTiers.enumerated() {
                let path = "weightTiers[\(index)]"
                require(row.priorVisits == index, file, path,
                        "tuning.exploration.tier_not_contiguous",
                        "expected priorVisits \(index), found \(row.priorVisits) — the tail row is the fallback for every higher and every negative count, so the run must be contiguous from 0")
                checkWeights([row.nothing, row.loot, row.encounter, row.trip, row.silver, row.herb], path)
            }
            let pw = exploration.passive.weights
            checkWeights([pw.nothing, pw.loot, pw.encounter, pw.trip, pw.silver, pw.herb], "passive.weights")
            // The governor turns for home below this share of his HP. At 0 he
            // never turns on wounds and walks on to his death; at 1 he turns on
            // the first scratch. Both are the rule switched off, not tuned.
            let retreat = exploration.passive.retreatBelowHpPercent
            require(retreat > 0 && retreat < 1, file, "passive.retreatBelowHpPercent",
                    "tuning.exploration.retreat_out_of_range",
                    "the governor's retreat share must lie strictly between 0 and 1, found \(retreat)")

            // The silver bucket and the table it pays from are two separate
            // keys, so either can be present without the other. Both halves of
            // that are bugs and neither would crash: weight with no table rolls
            // an event that awards nothing, and a table no row can reach is
            // content that never ships. The bucket is OPTIONAL — zero weight
            // everywhere and no table is a perfectly good bundle — so this only
            // fires once one half exists.
            let silverWeighted = exploration.weightTiers.contains { $0.silver > 0 }
                || exploration.passive.weights.silver > 0
            let denominations = exploration.silverDenominations
            require(!(silverWeighted && denominations.isEmpty), file, "silverDenominations",
                    "tuning.exploration.silver_without_denominations",
                    "a weight tier rolls the silver bucket but no denominations are defined — the event would award nothing")
            require(!(!silverWeighted && !denominations.isEmpty), file, "silverDenominations",
                    "tuning.exploration.silver_unreachable",
                    "silver denominations are defined but every weight row gives the bucket 0 — nothing can ever roll them",
                    .warning)
            for (index, row) in denominations.enumerated() {
                let path = "silverDenominations[\(index)]"
                require(row.amount > 0, file, path, "tuning.exploration.silver_amount",
                        "a find must be worth something, found \(row.amount)")
                // `Int.random(in: 0..<total)` traps on a non-positive total, and
                // a single zero-weight row is a denomination that cannot appear.
                require(row.weight > 0, file, path, "tuning.exploration.silver_weight",
                        "weight must be positive, found \(row.weight) — a zero row can never be rolled")
            }
            if silverWeighted, !denominations.isEmpty {
                var seen = Set<Int>()
                for row in denominations where !seen.insert(row.amount).inserted {
                    fail(file, "silverDenominations", "tuning.exploration.silver_duplicate_amount",
                         "amount \(row.amount) is listed twice — the two rows would be indistinguishable to a player and their weights silently add")
                }
            }

            // Winter in the forest (2026-12-01, `spec-winter-forest.md`). Optional:
            // checked only when present.
            if let winter = exploration.winter {
                // A window that cannot be read is never winter (`ForestWinter`),
                // and an empty one (from == to) is a winter that never comes —
                // both silently switch the season off.
                for (path, text) in [("winter.from", winter.from), ("winter.to", winter.to)] {
                    require(ForestWinter.monthDay(text) != nil, file, path, "tuning.exploration.winter_date",
                            "\"\(text)\" is not a day of the year as MM-dd — the window would never open")
                }
                require(winter.from != winter.to, file, "winter", "tuning.exploration.winter_date",
                        "from and to are the same day — the window is empty and winter never comes")
                // Both meetings come out of the find bucket on every row of the
                // walk's table, so the smallest row must hold them both, or a
                // row would roll a negative find weight.
                let fire = winter.campfire, sled = winter.sled
                require(fire.weight >= 0 && sled.weight >= 0, file, "winter", "tuning.exploration.winter_weight",
                        "a meeting's weight must not be negative, found \(fire.weight) and \(sled.weight)")
                if let smallestLoot = exploration.weightTiers.map(\.loot).min() {
                    require(fire.weight + sled.weight <= smallestLoot, file, "winter", "tuning.exploration.winter_weight",
                            "the fire (\(fire.weight)) and the sled (\(sled.weight)) together take more than the smallest row's finds (\(smallestLoot))")
                }
                require(fire.roastMax >= 1, file, "winter.campfire.roastMax", "tuning.exploration.winter_roast",
                        "the hunter must roast at least one, found \(fire.roastMax)")
                require(!fire.roasts.isEmpty, file, "winter.campfire.roasts", "tuning.exploration.winter_roast",
                        "the hunter must have something to roast")
                require(Set(fire.roasts.map(\.input)).count == fire.roasts.count, file, "winter.campfire.roasts",
                        "tuning.exploration.winter_roast", "one input roasted two ways — the row counts what went in by its id")
                for (index, roast) in fire.roasts.enumerated() {
                    for (path, id) in [("input", roast.input), ("output", roast.output)] {
                        require(itemIds.contains(id), file, "winter.campfire.roasts[\(index)].\(path)",
                                "tuning.exploration.winter_roast", "unknown item \"\(id)\"")
                    }
                }
                require(sled.vigorCost >= 1, file, "winter.sled.vigorCost", "tuning.exploration.winter_sled",
                        "the help must cost something, found \(sled.vigorCost) — a free tap is a silver tap")
                require(sled.silver >= 1, file, "winter.sled.silver", "tuning.exploration.winter_sled",
                        "the carter must pay something, found \(sled.silver)")
                // 1 would mean the purse is ALWAYS empty: the help is then a
                // Vigor sink with a pay line nobody can see.
                require(sled.emptyPurseOneIn == 0 || sled.emptyPurseOneIn >= 2, file, "winter.sled.emptyPurseOneIn",
                        "tuning.exploration.winter_sled",
                        "one help in \(sled.emptyPurseOneIn) — 0 means never empty, 1 would never pay")
            }
        }

        // MARK: progression.json
        do {
            let file = "progression.json"
            let progression = tuning.progression
            require(progression.maxLevel >= 2, file, "maxLevel", "tuning.progression.max_level",
                    "maxLevel must be at least 2, found \(progression.maxLevel)")
            let curve = progression.xpCurve
            require(curve.coefficient > 0, file, "xpCurve.coefficient",
                    "tuning.progression.xp_first_cost",
                    "the curve coefficient must be positive, found \(curve.coefficient)")
            require(curve.floorPerLevel > 0, file, "xpCurve.floorPerLevel",
                    "tuning.progression.xp_floor",
                    "the early-level floor must be positive, found \(curve.floorPerLevel)")
            // At or below 1 the curve is linear or shrinking, so later levels
            // cost no more than early ones and the ladder flattens entirely.
            require(curve.exponent > 1.0, file, "xpCurve.exponent",
                    "tuning.progression.xp_curve_flat",
                    "an exponent at or below 1.0 makes late levels cost no more than early ones, found \(curve.exponent)")
            // The late markup only ever raises a cost: a negative step or a
            // ceiling below 1 would make a level cheaper than the one before.
            if let late = curve.late {
                require(late.afterLevel >= 1 && late.afterLevel < progression.maxLevel, file, "xpCurve.late.afterLevel",
                        "tuning.progression.xp_late_level",
                        "the markup must start inside the ladder (1..<\(progression.maxLevel)), found \(late.afterLevel)")
                require(late.perLevel >= 0 && late.max >= 1, file, "xpCurve.late",
                        "tuning.progression.xp_late_cheaper",
                        "expected perLevel >= 0 and max >= 1, found \(late.perLevel) / \(late.max) — a late level would cost less than the curve")
            }

            let mob = progression.mobXP
            require(mob.coefficient > 0, file, "mobXP.coefficient",
                    "tuning.progression.mob_xp_coefficient",
                    "monsters must award XP, found coefficient \(mob.coefficient)")
            // The pacing identity: the XP a level costs must outgrow the XP a
            // monster of that level gives, or kills-per-level FALLS as the
            // player advances and the whole curve inverts.
            require(mob.exponent < curve.exponent, file, "mobXP.exponent",
                    "tuning.progression.mob_xp_outruns_curve",
                    "monster XP grows at L^\(mob.exponent) against a curve of L^\(curve.exponent) — kills per level would fall as the player levels up")

            // Zero is a legal penalty and the off switch (2026-10-02 to 2026-12-25,
            // `spec-bestiary.md` §10.4 and §17): the depth ladder is guarded by
            // `enemy.xp_falls_with_depth` either way. What this refuses is a negative
            // one, which would PAY extra for farming below your level, and a negative
            // count of free levels, which would charge a creature of the player's own
            // level.
            let xpGap = progression.xpLevelDiff
            require(xpGap.perLevel >= 0, file, "xpLevelDiff.perLevel",
                    "tuning.progression.xp_level_diff_negative",
                    "a negative per-level penalty pays extra for every level the player stands above the creature, which rewards farming the shallowest band")
            require(xpGap.freeLevels >= 0, file, "xpLevelDiff.freeLevels",
                    "tuning.progression.xp_level_diff_free_levels",
                    "expected 0 or more levels paid in full, found \(xpGap.freeLevels)")
            require(xpGap.min >= 0 && xpGap.min <= xpGap.max, file, "xpLevelDiff",
                    "tuning.progression.xp_level_diff_range",
                    "expected 0 <= min <= max, found \(xpGap.min) / \(xpGap.max)")

            let growth = progression.statGrowth
            for (name, rate) in [("hpPerLevel", growth.hpPerLevel),
                                 ("attackPerLevel", growth.attackPerLevel),
                                 ("ratingPerLevel", growth.ratingPerLevel)] {
                require(rate >= 0, file, "statGrowth.\(name)",
                        "tuning.progression.negative_growth",
                        "growth rate must not be negative, found \(rate)")
                // A rate that multiplies a stat by more than ~50x over a
                // lifetime is almost certainly a misplaced decimal point
                // (0.85 where 0.085 was meant) rather than a design choice.
                require(rate * Double(progression.maxLevel) <= 50, file, "statGrowth.\(name)",
                        "tuning.progression.growth_runaway",
                        "a rate of \(rate) multiplies the stat by \(1 + rate * Double(progression.maxLevel - 1)) by the cap — check for a misplaced decimal point",
                        .warning)
            }
            // Ratings must not grow SLOWER than the diminishing-returns
            // denominators they feed, or the percentage they produce rots while
            // the number on the profile screen rises. This is the structural
            // trap the proportional model exists to avoid; a zero rate is the
            // flat-growth model coming back in through the data.
            require(growth.ratingPerLevel > 0, file, "statGrowth.ratingPerLevel",
                    "tuning.progression.ratings_do_not_scale",
                    "ratings must grow with level — at 0 the crit/dodge/accuracy PERCENTAGES fall every level while their ratings stand still")

            let pool = progression.vigorPool
            require(pool.base > 0, file, "vigorPool.base", "tuning.progression.vigor_pool",
                    "the Vigor pool must be positive, found \(pool.base)")
            require(pool.perLevel >= 0, file, "vigorPool.perLevel", "tuning.progression.vigor_pool",
                    "per-level Vigor must not be negative")
            // `fullRegenHours` and its rule went in Phase 8E with the mechanic.
            // Nothing refills the pool on a clock now, so the pool is a stock
            // and food is the whole income.

            checkClassCoverage(progression.classes.map(\.characterClass), file: file, path: "classes")
            for (index, row) in progression.classes.enumerated() {
                let path = "classes[\(index)]"
                require(row.hp > 0, file, path, "tuning.progression.start_hp",
                        "starting HP must be positive, found \(row.hp)")
                let stats = [("attack", row.attack), ("defense", row.defense), ("crit", row.crit),
                             ("dodge", row.dodge), ("accuracy", row.accuracy)]
                for (name, value) in stats where value < 0 {
                    fail(file, "\(path).\(name)", "tuning.progression.negative_start_stat",
                         "\(name) must not be negative, found \(value)")
                }
                if !itemIds.contains(row.starterWeaponId) {
                    fail(file, "\(path).starterWeaponId", "tuning.progression.starter_weapon_unknown",
                         "references unknown item \"\(row.starterWeaponId)\"")
                } else if bundle.items.first(where: { $0.id == row.starterWeaponId })?.slot != "main_hand" {
                    // The King's Oath auto-equips this into the main hand; a
                    // chest piece there would leave the class weaponless.
                    fail(file, "\(path).starterWeaponId", "tuning.progression.starter_weapon_slot",
                         "\"\(row.starterWeaponId)\" is not a main-hand item")
                }
            }

            // Empty would crash the subscript in `WarehouseService.capForLevel`.
            require(!progression.warehouseCapByEstateLevel.isEmpty, file, "warehouseCapByEstateLevel",
                    "tuning.progression.warehouse_empty", "the warehouse cap table must not be empty")
            for (index, cap) in progression.warehouseCapByEstateLevel.enumerated() {
                require(cap > 0, file, "warehouseCapByEstateLevel[\(index)]",
                        "tuning.progression.warehouse_non_positive",
                        "capacity must be positive, found \(cap)")
            }
            for pair in zip(progression.warehouseCapByEstateLevel,
                            progression.warehouseCapByEstateLevel.dropFirst())
            where pair.1 < pair.0 {
                fail(file, "warehouseCapByEstateLevel", "tuning.progression.warehouse_regression",
                     "capacity must not shrink as the estate levels up — \(pair.0) is followed by \(pair.1)")
            }
        }

        // MARK: economy.json
        do {
            let file = "economy.json"
            let gear = tuning.economy.gear
            // The two rules that weighed the shave against one starting
            // durability for all armour moved to `validateDurability` with the
            // number itself (2026-10-05): each piece now carries its own.
            require(gear.repairMaxShave >= 0, file, "gear.repairMaxShave",
                    "tuning.economy.negative_shave", "repair shave must not be negative")
            // Above 1 a piece taken apart returns more than its recipe cost,
            // which turns the workshop into a mint for whatever the Master sells.
            require(gear.salvageFraction >= 0 && gear.salvageFraction <= 1, file, "gear.salvageFraction",
                    "tuning.economy.salvage_out_of_range",
                    "salvage share must be within 0…1, found \(gear.salvageFraction)")
            let wear = gear.wearBudget
            for (name, value) in [("victory", wear.victory), ("defeat", wear.defeat), ("flee", wear.flee)]
            where value < 0 {
                fail(file, "gear.wearBudget.\(name)", "tuning.economy.negative_wear",
                     "wear must not be negative, found \(value)")
            }
            // The audit's finding, kept live in the tool rather than in prose:
            // running away once wore gear harder than dying did, which priced
            // flight above death. Fixed since; the warning keeps it fixed.
            require(wear.flee <= wear.defeat, file, "gear.wearBudget",
                    "tuning.economy.flee_costlier_than_defeat",
                    "fleeing wears \(wear.flee) durability against \(wear.defeat) for a defeat — running away costs more than dying",
                    .warning)
            // The jobs' XP curve (2026-11-14). Below 0 a job pays less XP the
            // higher the player; above the kills' own exponent a job outgrows a
            // kill at every level, the opposite of why it was slowed.
            let xpExponent = tuning.economy.questRewards.xpExponent
            require(xpExponent >= 0, file, "questRewards.xpExponent",
                    "tuning.economy.quest_xp_exponent_negative",
                    "a job's XP would shrink as the player levels up (xpExponent \(xpExponent))")
            require(xpExponent <= tuning.progression.mobXP.exponent, file, "questRewards.xpExponent",
                    "tuning.economy.quest_xp_outgrows_kills",
                    "a job's XP grows as L^\(xpExponent), faster than a kill's L^\(tuning.progression.mobXP.exponent)",
                    .warning)
        }

        // MARK: time.json
        do {
            let file = "time.json"
            let game = tuning.time.gameTime
            let real = tuning.time.realTime
            require(game.travelMinutes > 0, file, "gameTime.travelMinutes",
                    "tuning.time.non_positive", "travel time must be positive")
            require(game.passiveExpedition.unitsPerStep > 0, file, "gameTime.passiveExpedition.unitsPerStep",
                    "tuning.time.non_positive", "a step must consume at least one duration unit")
            require(game.passiveExpedition.secondsPerUnit > 0, file, "gameTime.passiveExpedition.secondsPerUnit",
                    "tuning.time.non_positive", "a duration unit must be worth real time")
            require(game.plotIntervalSeconds > 0, file, "gameTime.plotIntervalSeconds",
                    "tuning.time.non_positive", "the production interval must be positive")
            require(game.plotSweeper.intervalDivisor >= 1, file, "gameTime.plotSweeper.intervalDivisor",
                    "tuning.time.sweeper_divisor",
                    "the divisor must be at least 1, found \(game.plotSweeper.intervalDivisor)")
            require(game.plotSweeper.minSeconds > 0, file, "gameTime.plotSweeper.minSeconds",
                    "tuning.time.non_positive", "the sweeper floor must be positive")
            // The floor is what keeps the sweeper off the database, but a floor
            // above the interval inverts the invariant the derivation exists to
            // hold: a filled plot would wait a whole extra cycle to be announced.
            require(game.plotSweeper.minSeconds <= game.plotIntervalSeconds, file,
                    "gameTime.plotSweeper.minSeconds", "tuning.time.sweeper_slower_than_interval",
                    "the sweeper floor \(game.plotSweeper.minSeconds)s exceeds the production interval \(game.plotIntervalSeconds)s",
                    .warning)

            for (name, value) in [("tradeLobbyTTL", real.tradeLobbyTTL),
                                  ("tradeSessionTTL", real.tradeSessionTTL),
                                  ("tradeSweepInterval", real.tradeSweepInterval),
                                  ("tavernSweepInterval", real.tavernSweepInterval),
                                  ("registrationNudgeAfter", real.registrationNudgeAfter)]
            where value <= 0 {
                fail(file, "realTime.\(name)", "tuning.time.non_positive",
                     "\(name) must be positive, found \(value)")
            }
            // A PROTOCOL floor, not a balance number: Telegram refuses to delete
            // a private-chat dice message younger than 24 h, so anything below
            // that turns every sweep into a failed API call and the rows never
            // clear.
            require(real.tavernDeletableAfter >= 24 * 60 * 60, file, "realTime.tavernDeletableAfter",
                    "tuning.time.tavern_below_telegram_floor",
                    "must be at least 86400s — Telegram refuses to delete a private-chat dice message younger than 24 h, so every sweep below this floor fails")
            require(real.dayRolloverHour >= 0 && real.dayRolloverHour <= 23, file,
                    "realTime.dayRolloverHour", "tuning.time.rollover_hour_range",
                    "the rollover hour must sit inside 0...23, found \(real.dayRolloverHour)")
            // `GameDay` falls back to UTC on an unresolvable id, which would
            // shift every daily reset by hours without a single error.
            require(TimeZone(identifier: real.dayTimeZoneId) != nil, file, "realTime.dayTimeZoneId",
                    "tuning.time.timezone_unknown",
                    "\"\(real.dayTimeZoneId)\" is not a known time zone — GameDay would silently fall back to UTC and move every daily reset")
        }

        return issues
    }

    // MARK: - The King's decree chain

    /// `king.json` is a LINEAR chain: the player holds one decree, turns it in,
    /// and the next one opens. Three of these rules exist because the design
    /// drafts broke them before the file did.
    ///
    /// **The Vigor ceiling.** A reward is granted with `min(maxVigor, vigor +
    /// reward)`, so anything above the pool at the decree's level is paid into
    /// a wall and silently vanishes. Three decrees in the 2026-09-20 draft did
    /// exactly that (🔋150/180, 🔋200/195, 🔋300/225), which is what turned the
    /// whole reward column over. Above the pool is an ERROR; above 60% of it is
    /// a warning, because a reward that only lands on a near-empty pool is a
    /// number the player will see refused.
    ///
    /// **Every decree pays something** (2026-09-21, the owner's call). The
    /// chain briefly carried one step per level with no reward on most of them,
    /// and those are screens the player has to tap through for nothing.
    ///
    /// **`level` must agree with a `player_level` target**, and must never step
    /// backwards down the array — the array order IS the order the player walks.
    /// `training_ground.json` — one technique per level, in the order the
    /// techniques' own player-level floors come. Every rule here has a failing
    /// case in `TrainingGroundTests`.
    private static func validateTrainingGround(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let ground = bundle.trainingGround else { return [] }
        let file = "training_ground.json"
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String, id: String? = nil) {
            issues.append(.init(severity: .error, file: file, path: path, id: id, rule: rule, message: message))
        }

        let levels = ground.levels
        if levels.isEmpty {
            fail("levels", "training.no_levels", "the ground has no levels, so no technique can ever be learned")
        }
        // Levels are 1…N in file order: the building is raised one level at a
        // time, and a gap would be a level nobody can buy.
        for (index, row) in levels.enumerated() where row.level != index + 1 {
            fail("levels[\(index)]", "training.level_sequence", "level \(row.level) where \(index + 1) belongs")
        }

        let techniques = bundle.tuning?.combat.techniques ?? []
        let floors = Dictionary(techniques.map { ($0.kind, $0.requiredLevel) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<String> = []
        for (index, row) in levels.enumerated() {
            let path = "levels[\(index)]"
            if !techniques.isEmpty, floors[row.technique] == nil {
                fail(path + ".technique", "training.technique_unknown",
                     "no technique \"\(row.technique)\" in combat.json", id: row.technique)
            }
            if !seen.insert(row.technique).inserted {
                fail(path + ".technique", "training.technique_twice",
                     "\"\(row.technique)\" is taught by two levels", id: row.technique)
            }
            if row.silverCost < 0 {
                fail(path + ".silverCost", "training.negative_silver", "silverCost is \(row.silverCost)")
            }
            for (inputIndex, input) in row.inputs.enumerated() {
                if !bundle.items.contains(where: { $0.id == input.itemId }) {
                    fail(path + ".inputs[\(inputIndex)]", "training.unknown_item", "no item \"\(input.itemId)\"", id: input.itemId)
                }
                if input.quantity < 1 {
                    fail(path + ".inputs[\(inputIndex)]", "training.input_quantity", "quantity is \(input.quantity)")
                }
            }
            // A later level must not open earlier than the one before it: the
            // floor comes from the technique, and the building is bought in order.
            if index > 0, let previous = floors[levels[index - 1].technique], let floor = floors[row.technique], floor < previous {
                fail(path + ".technique", "training.floor_order",
                     "\"\(row.technique)\" opens at level \(floor), before level \(index)'s \(previous)")
            }
        }
        // A technique no level teaches can never be learned at all.
        for technique in techniques where !seen.contains(technique.kind) && !levels.isEmpty {
            fail("levels", "training.technique_unreachable",
                 "no level teaches \"\(technique.kind)\"", id: technique.kind)
        }
        return issues
    }

    /// `treasury.json` — what zlatnyks buy. Each rule has a failing case in
    /// `TreasuryTests`. The names are required in the locale pass below.
    private static func validateTreasury(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let treasury = bundle.treasury else { return [] }
        let file = "treasury.json"
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String, id: String? = nil) {
            issues.append(.init(severity: .error, file: file, path: path, id: id, rule: rule, message: message))
        }

        if treasury.items.isEmpty {
            issues.append(.init(severity: .warning, file: file, path: "items", id: nil, rule: "treasury.empty",
                                message: "the Treasury sells nothing — its screen would be an empty chest"))
        }
        issues += duplicates(treasury.items.map(\.id), file: file, collection: "items")
        for (index, item) in treasury.items.enumerated() {
            let path = "items[\(index)]"
            // The id rides in callback data (`treasury:item:<id>`, 64 bytes at
            // most) and in a locale key, so it stays short and plain.
            if item.id.isEmpty || item.id.count > 32
                || item.id.unicodeScalars.contains(where: { !("a"..."z").contains($0) && !("0"..."9").contains($0) && $0 != "_" }) {
                fail(path + ".id", "treasury.bad_id", "\"\(item.id)\" must be 1–32 of a–z, 0–9 and _", id: item.id)
            }
            if TreasuryKind(rawValue: item.kind) == nil {
                fail(path + ".kind", "treasury.unknown_kind",
                     "no handler for kind \"\(item.kind)\" (known: \(TreasuryKind.allCases.map(\.rawValue).joined(separator: ", ")))",
                     id: item.id)
            }
            // A hire is priced by its lengths (2026-12-17): it carries no price
            // of its own, and it needs the lengths that price it.
            if TreasuryKind(rawValue: item.kind)?.isHire == true {
                if item.price != 0 {
                    fail(path + ".price", "treasury.hire_has_price",
                         "a hire is priced by its lengths in stable.json — the entry's own price \(item.price) would be a second one",
                         id: item.id)
                }
                // Each hire is priced by its own block (the Skakun since 2026-12-17).
                let priced = item.kind == TreasuryKind.skakun.rawValue ? bundle.stable?.skakun : bundle.stable?.brychka
                if priced == nil {
                    fail(path + ".kind", "treasury.hire_without_lengths",
                         "\"\(item.kind)\" sells a hire nothing prices — stable.json has no \(item.kind)", id: item.id)
                }
            } else if item.price < 1 {
                fail(path + ".price", "treasury.price_not_positive", "price is \(item.price) — a free entry is a gift, not a sale",
                     id: item.id)
            }
        }
        issues += validateStarShop(treasury.stars, file: file)
        return issues
    }

    /// `referrals.json` — the invite-a-friend programme (2026-12-05,
    /// `spec-referrals.md`). Each rule has a failing case in `ReferralTests`.
    /// A milestone pays both sides, so one that pays nothing is a broken
    /// promise, and a gear item would need a `GearState` the claim never makes.
    private static func validateReferrals(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let file = bundle.referrals else { return [] }
        let name = "referrals.json"
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String, id: String? = nil) {
            issues.append(.init(severity: .error, file: name, path: path, id: id, rule: rule, message: message))
        }
        if let opensAt = file.opensAt, EventClock.date(opensAt) == nil {
            fail("opensAt", "referral.bad_time", "\"\(opensAt)\" is not an ISO 8601 time with its offset")
        }
        if file.milestones.isEmpty {
            issues.append(.init(severity: .warning, file: name, path: "milestones", id: nil, rule: "referral.no_milestones",
                                message: "no milestone — an invitation would never pay anyone"))
        }
        let maxLevel = bundle.tuning?.progression.maxLevel
        let itemsById = Dictionary(bundle.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (index, milestone) in file.milestones.enumerated() {
            let path = "milestones[\(index)]"
            // Above 1: a new account is level 1, so a milestone at 1 is a
            // payment for registering, which the programme was built to avoid.
            if milestone.level < 2 || (maxLevel.map { milestone.level > $0 } ?? false) {
                fail(path + ".level", "referral.level_out_of_range",
                     "level \(milestone.level) — a milestone lies above 1 and within the level cap")
            }
            if index > 0, milestone.level <= file.milestones[index - 1].level {
                fail(path + ".level", "referral.levels_not_ascending",
                     "\(milestone.level) after \(file.milestones[index - 1].level) — list the milestones from the lowest up, each once")
            }
            if milestone.silver < 0 {
                fail(path + ".silver", "referral.silver_negative", "a reward cannot take silver away")
            }
            if milestone.silver == 0 && milestone.items.isEmpty {
                fail(path, "referral.pays_nothing", "level \(milestone.level) pays neither silver nor an item")
            }
            issues += duplicates(milestone.items.map(\.itemId), file: name, collection: path + ".items")
            for (i, item) in milestone.items.enumerated() {
                let ipath = "\(path).items[\(i)]"
                if let dto = itemsById[item.itemId] {
                    if dto.slot != nil {
                        fail(ipath + ".itemId", "referral.gear_item",
                             "\"\(item.itemId)\" is worn gear — the claim makes no `GearState`", id: item.itemId)
                    }
                } else {
                    fail(ipath + ".itemId", "referral.unknown_item", "no item \"\(item.itemId)\"", id: item.itemId)
                }
                if item.count < 1 {
                    fail(ipath + ".count", "referral.item_count", "count \(item.count) — a reward gives at least one",
                         id: item.itemId)
                }
            }
        }
        return issues
    }

    /// `treasury.json` → `stars`: the zlatnyks «💛 Донат» sells for
    /// Telegram Stars (2026-12-04, `spec-stars.md`). Each rule has a failing
    /// case in `StarShopTests`. Telegram documents no ceiling for one invoice,
    /// so none is guessed here.
    private static func validateStarShop(_ shop: StarShopDTO?, file: String) -> [ContentIssue] {
        guard let shop else {
            return [.init(severity: .warning, file: file, path: "stars", id: nil, rule: "stars.no_shop",
                          message: "no `stars` block — no zlatnyk is sold for Telegram Stars")]
        }
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String) {
            issues.append(.init(severity: .error, file: file, path: "stars." + path, id: nil, rule: rule, message: message))
        }
        if shop.starsPerZlatnyk < 1 {
            fail("starsPerZlatnyk", "stars.rate_not_positive",
                 "a zlatnyk costs \(shop.starsPerZlatnyk) ⭐ — an invoice must ask for at least one star")
        }
        if shop.termsVersion < 1 {
            fail("termsVersion", "stars.terms_version_not_positive",
                 "termsVersion is \(shop.termsVersion) — a player who accepted nothing holds no version, so it starts at 1")
        }
        if shop.packs.isEmpty {
            fail("packs", "stars.no_packs", "the shop lists no pack — remove the block to sell nothing")
        }
        for (index, pack) in shop.packs.enumerated() where pack < 1 {
            fail("packs[\(index)]", "stars.pack_not_positive", "a pack of \(pack) zlatnyks gives nothing for the stars")
        }
        // Ascending, and so without a repeat: the screen lists them in this
        // order, and two buttons for one pack would be one pack shown twice.
        for index in shop.packs.indices.dropFirst() where shop.packs[index] <= shop.packs[index - 1] {
            fail("packs[\(index)]", "stars.packs_not_ascending",
                 "\(shop.packs[index]) after \(shop.packs[index - 1]) — list the packs from the smallest up, each once")
        }
        return issues
    }

    /// `stable.json` — the wagon (2026-11-08, `spec-wagon.md`) and the Rysak
    /// (2026-11-09, `spec-horse.md`). Each rule has a failing case in `WagonTests`
    /// or `HorseTests`.
    ///
    /// The wagon is what the owner asked for in one sentence — «в обоз можна
    /// буде завантажити більше матеріалів ніж в сумку» — so a capacity that is
    /// not above the largest bag is refused. The lengths are the owner's other
    /// rule, «щоб найдовший був дешевший за хвилину користування»: each longer
    /// length costs more in total (or nobody buys the shorter one) and less per
    /// minute than the one before it, compared by cross-multiplying so no
    /// rounding can let an equal price through.
    private static func validateStable(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let wagon = bundle.stable?.wagon, let horse = bundle.stable?.horse else { return [] }
        let file = "stable.json"
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String) {
            issues.append(.init(severity: .error, file: file, path: path, id: nil, rule: rule, message: message))
        }

        let largestBag = bundle.bags.capacities.max() ?? 0
        if wagon.capacity <= largestBag {
            fail("wagon.capacity", "stable.wagon_not_above_bag",
                 "the wagon holds \(wagon.capacity) and the largest bag \(largestBag) — it must carry more than any bag")
        }
        // The road with a wagon (the owner, 2026-11-08: three minutes, not two)
        // is never shorter than the road without one.
        if let road = bundle.tuning?.time.gameTime.travelMinutes, wagon.travelMinutes < road {
            fail("wagon.travelMinutes", "stable.wagon_faster_than_road",
                 "a crossing with the wagon takes \(wagon.travelMinutes) min and without it \(road) — a loaded wagon is never the faster way")
        }
        // The Rysak (2026-11-09, `spec-horse.md`): a horse hired to be faster
        // has to be, and a crossing of nothing is no road at all.
        if horse.travelSeconds < 1 {
            fail("horse.travelSeconds", "stable.horse_crossing_not_positive",
                 "a crossing on the Rysak takes \(horse.travelSeconds) s — it must be at least 1")
        } else if let road = bundle.tuning?.time.gameTime.travelMinutes, horse.travelSeconds >= road * 60 {
            fail("horse.travelSeconds", "stable.horse_not_faster_than_road",
                 "a crossing on the Rysak takes \(horse.travelSeconds) s and without it \(road * 60) s — a hired horse must be the faster way")
        }

        // One set of rules for every offer's lengths, the owner's rule for the
        // wagon applied to the Rysak by the same lines.
        func checkLengths(_ lengths: [WagonLengthDTO], offer: String) {
            checkPriced(lengths.map { (minutes: $0.minutes, price: $0.silver) }, offer: offer, unit: "silver")
        }
        // The same rules for a length priced in anything — the Brychka's are in
        // zlatnyks (2026-12-17): the rule names stay the wagon's shape.
        func checkPriced(_ lengths: [(minutes: Int, price: Int)], offer: String, unit: String) {
            if lengths.isEmpty {
                fail("\(offer).lengths", "stable.\(offer)_no_lengths", "the stable has no length to hire the \(offer) for")
            }
            for (index, length) in lengths.enumerated() {
                let path = "\(offer).lengths[\(index)]"
                if length.minutes < 1 || length.price < 1 {
                    fail(path, "stable.\(offer)_length_not_positive",
                         "\(length.minutes) min for \(length.price) \(unit) — both must be at least 1")
                    continue
                }
                guard index > 0 else { continue }
                let shorter = lengths[index - 1]
                guard shorter.minutes >= 1, shorter.price >= 1 else { continue }
                if length.minutes <= shorter.minutes {
                    fail(path, "stable.\(offer)_length_not_longer",
                         "\(length.minutes) min after \(shorter.minutes) — the lengths go shortest first")
                } else {
                    if length.price <= shorter.price {
                        fail(path, "stable.\(offer)_longer_not_pricier",
                             "\(length.minutes) min for \(length.price) after \(shorter.minutes) min for \(shorter.price) — nobody would hire the shorter one")
                    }
                    // price/minutes strictly falling: p_i / m_i < p_(i-1) / m_(i-1).
                    if length.price * shorter.minutes >= shorter.price * length.minutes {
                        fail(path, "stable.\(offer)_longer_not_cheaper_per_minute",
                             "\(length.minutes) min for \(length.price) is not cheaper per minute than \(shorter.minutes) min for \(shorter.price)")
                    }
                }
            }
        }
        checkLengths(wagon.lengths, offer: "wagon")
        checkLengths(horse.lengths, offer: "horse")
        // The Brychka (2026-12-17, `spec-brychka.md`): the owner's «швидше за
        // все» — a crossing shorter than the Rysak's, which is shorter than the
        // road's — and its lengths under the same rules, priced in zlatnyks.
        if let brychka = bundle.stable?.brychka {
            if brychka.travelSeconds < 1 || brychka.travelSeconds >= horse.travelSeconds {
                fail("brychka.travelSeconds", "stable.brychka_not_fastest",
                     "a crossing with the Brychka takes \(brychka.travelSeconds) s and on the Rysak \(horse.travelSeconds) s — it must be the fastest way, and at least 1 s")
            }
            checkPriced(brychka.lengths.map { (minutes: $0.minutes, price: $0.zlatnyks) }, offer: "brychka", unit: "zlatnyks")
        }
        // The Skakun (2026-12-17, `spec-skakun.md` §4): faster than the Rysak,
        // never faster than the Brychka — riding alone must not beat the fast
        // wagon that carries the cargo too; equal is the owner's «також бігає
        // за хвилину» — and cheaper than the Brychka at every length both sell
        // (the owner's «дешевше ніж бричка»), so no price edit can quietly
        // break it. Its lengths under the same rules, priced in zlatnyks.
        if let skakun = bundle.stable?.skakun {
            if skakun.travelSeconds < 1 || skakun.travelSeconds >= horse.travelSeconds {
                fail("skakun.travelSeconds", "stable.skakun_not_faster_than_rysak",
                     "a crossing on the Skakun takes \(skakun.travelSeconds) s and on the Rysak \(horse.travelSeconds) s — it must be faster, and at least 1 s")
            }
            if let brychka = bundle.stable?.brychka {
                if skakun.travelSeconds < brychka.travelSeconds {
                    fail("skakun.travelSeconds", "stable.skakun_faster_than_brychka",
                         "a crossing on the Skakun takes \(skakun.travelSeconds) s and with the Brychka \(brychka.travelSeconds) s — riding alone would beat the wagon that carries the cargo")
                }
                for (index, length) in skakun.lengths.enumerated() {
                    guard let same = brychka.lengths.first(where: { $0.minutes == length.minutes }),
                          length.zlatnyks >= same.zlatnyks else { continue }
                    fail("skakun.lengths[\(index)]", "stable.skakun_not_cheaper_than_brychka",
                         "\(length.minutes) min on the Skakun for \(length.zlatnyks) zlatnyks, the Brychka for \(same.zlatnyks) — the Skakun must cost less")
                }
            }
            checkPriced(skakun.lengths.map { (minutes: $0.minutes, price: $0.zlatnyks) }, offer: "skakun", unit: "zlatnyks")
        }
        return issues
    }

    /// `events.json` — the holidays (2026-10-29). Each rule has a failing case
    /// in `EventTests`. The text is required in the locale pass below, through
    /// `EventKeys.required`, the same list the bot renders from.
    private static func validateEvents(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let file = bundle.events else { return [] }
        let name = "events.json"
        var issues: [ContentIssue] = []
        func fail(_ path: String, _ rule: String, _ message: String, id: String?) {
            issues.append(.init(severity: .error, file: name, path: path, id: id, rule: rule, message: message))
        }
        // Ids ride in callback data (`explore:manor:<event>`, 64 bytes at most),
        // in a fight's enemy id and in locale keys, so they stay short and plain.
        func plain(_ id: String, max: Int) -> Bool {
            !id.isEmpty && id.count <= max
                && !id.unicodeScalars.contains { !("a"..."z").contains($0) && !("0"..."9").contains($0) && $0 != "_" }
        }

        issues += duplicates(file.events.map(\.id), file: name, collection: "events")
        let archetypes = Set(bundle.enemyArchetypes.map(\.id))
        for (index, event) in file.events.enumerated() {
            let path = "events[\(index)]"
            let id = event.id
            if !plain(id, max: 24) {
                fail(path + ".id", "event.bad_id", "\"\(id)\" must be 1–24 of a–z, 0–9 and _", id: id)
            }

            func time(_ text: String, _ field: String) -> Date? {
                guard let date = EventClock.date(text) else {
                    fail(path + "." + field, "event.bad_time",
                         "\"\(text)\" is not ISO 8601 with an offset (2026-10-31T18:00:00+02:00)", id: id)
                    return nil
                }
                return date
            }
            let prelude = time(event.preludeAt, "preludeAt")
            let opens = time(event.opensAt, "opensAt")
            let ends = time(event.endsAt, "endsAt")
            if let prelude, let opens, let ends, !(prelude <= opens && opens < ends) {
                fail(path, "event.window_order",
                     "preludeAt ≤ opensAt < endsAt does not hold — the manor would open before the news or close before it opens",
                     id: id)
            }
            if let text = event.artFrom, let art = time(text, "artFrom"), let prelude, let ends,
               !(prelude <= art && art < ends) {
                fail(path + ".artFrom", "event.art_window",
                     "preludeAt ≤ artFrom < endsAt does not hold — the pictures would show before the holiday or never",
                     id: id)
            }
            if let km = event.entranceKm, km < 1 {
                fail(path + ".entranceKm", "event.bad_entrance", "the manor stands at km \(km) — the walk starts at km 1",
                     id: id)
            }
            // A holiday without a manor (2026-12-03) carries none of its parts:
            // creatures, rooms or finds with no entrance are content nothing reads.
            if !event.hasManor, !event.creatures.isEmpty || !event.rooms.isEmpty || !event.findList.isEmpty {
                fail(path, "event.manor_parts_without_entrance",
                     "creatures, rooms or finds without an entranceKm — no walk would ever reach them", id: id)
            }

            if event.hasManor, event.creatures.isEmpty {
                fail(path + ".creatures", "event.no_creatures", "the manor holds no creature — every step would find nothing",
                     id: id)
            }
            issues += duplicates(event.creatures.map(\.id), file: name, collection: path + ".creatures")
            for (i, creature) in event.creatures.enumerated() {
                let cpath = "\(path).creatures[\(i)]"
                if !plain(creature.id, max: 16) {
                    fail(cpath + ".id", "event.bad_id", "\"\(creature.id)\" must be 1–16 of a–z, 0–9 and _", id: creature.id)
                }
                if !archetypes.contains(creature.archetype) {
                    fail(cpath + ".archetype", "event.unknown_archetype",
                         "no enemy archetype \"\(creature.archetype)\" (known: \(archetypes.sorted().joined(separator: ", ")))",
                         id: creature.id)
                }
                if creature.icon.isEmpty {
                    fail(cpath + ".icon", "event.no_icon", "every fight line starts with the creature's icon", id: creature.id)
                }
                if !(creature.hpScale > 0) || !(creature.attackScale > 0) {
                    fail(cpath, "event.scale_not_positive", "hpScale and attackScale must be above 0", id: creature.id)
                }
                if creature.xpReward < 0 {
                    fail(cpath + ".xpReward", "event.xp_negative", "a kill cannot take XP away", id: creature.id)
                }
                if creature.bloodDivisor < 1 {
                    fail(cpath + ".bloodDivisor", "event.bad_blood_divisor", "blood is ⌈depth / divisor⌉ — the divisor must be at least 1",
                         id: creature.id)
                }
                if creature.weight < 1 {
                    fail(cpath + ".weight", "event.weight_not_positive", "a creature with no weight never stands at any depth",
                         id: creature.id)
                }
            }

            // The finds (2026-10-30): a slice of the steps each, the rest the
            // creatures', and each puts something back.
            let finds = event.findList
            issues += duplicates(finds.map(\.id), file: name, collection: path + ".finds")
            for (i, find) in finds.enumerated() {
                let fpath = "\(path).finds[\(i)]"
                if !plain(find.id, max: 16) {
                    fail(fpath + ".id", "event.bad_id", "\"\(find.id)\" must be 1–16 of a–z, 0–9 and _", id: find.id)
                }
                if find.icon.isEmpty {
                    fail(fpath + ".icon", "event.no_icon", "a find's line starts with its icon", id: find.id)
                }
                if !(find.chance > 0 && find.chance < 1) {
                    fail(fpath + ".chance", "event.find_chance",
                         "chance \(find.chance) is outside 0 < chance < 1 — it would never turn up, or always", id: find.id)
                }
                if !(0...1).contains(find.hpShare) || !(0...1).contains(find.vigorShare) {
                    fail(fpath, "event.find_share", "hpShare and vigorShare are shares of the maximum, 0…1", id: find.id)
                }
                if !(find.hpShare > 0 || find.vigorShare > 0) {
                    fail(fpath, "event.find_restores_nothing", "a find that puts nothing back is a step with no creature",
                         id: find.id)
                }
            }
            let findChance = finds.reduce(0.0) { $0 + Swift.max(0, $1.chance) }
            if findChance >= 1 {
                fail(path + ".finds", "event.finds_crowd_out_creatures",
                     "the finds take \(findChance) of the steps — no creature would ever stand, and no blood be poured", id: id)
            }

            if event.hasManor, event.rooms.isEmpty {
                fail(path + ".rooms", "event.no_rooms", "the manor has no room to describe its first depth", id: id)
            }
            issues += duplicates(event.rooms.map(\.id), file: name, collection: path + ".rooms")
            if let first = event.rooms.first, first.fromDepth != 1 {
                fail(path + ".rooms[0].fromDepth", "event.rooms_start", "the first room starts at depth \(first.fromDepth), not 1 — depth 1 would have none",
                     id: first.id)
            }
            for (i, pair) in zip(event.rooms, event.rooms.dropFirst()).enumerated() where pair.1.fromDepth <= pair.0.fromDepth {
                fail("\(path).rooms[\(i + 1)].fromDepth", "event.rooms_order",
                     "\"\(pair.1.id)\" starts at depth \(pair.1.fromDepth), not deeper than \"\(pair.0.id)\" — it could never be reached",
                     id: pair.1.id)
            }
            for (i, room) in event.rooms.enumerated() where !plain(room.id, max: 16) {
                fail("\(path).rooms[\(i)].id", "event.bad_id", "\"\(room.id)\" must be 1–16 of a–z, 0–9 and _", id: room.id)
            }

            issues += duplicates(event.notices.map(\.id), file: name, collection: path + ".notices")
            var finales = 0
            for (i, notice) in event.notices.enumerated() {
                let npath = "\(path).notices[\(i)]"
                if !plain(notice.id, max: 24) {
                    fail(npath + ".id", "event.bad_id", "\"\(notice.id)\" must be 1–24 of a–z, 0–9 and _", id: notice.id)
                }
                guard let kind = EventNoticeKind(rawValue: notice.kind) else {
                    fail(npath + ".kind", "event.unknown_notice_kind",
                         "no notice kind \"\(notice.kind)\" (known: \(EventNoticeKind.allCases.map(\.rawValue).joined(separator: ", ")))",
                         id: notice.id)
                    continue
                }
                if notice.icon.isEmpty {
                    fail(npath + ".icon", "event.no_icon", "every notice opens with its icon", id: notice.id)
                }
                let at = time(notice.at, "notices[\(i)].at")
                let until = time(notice.until, "notices[\(i)].until")
                if let at, let until, at >= until {
                    fail(npath, "event.notice_window", "at is not before until — nobody could ever be sent it", id: notice.id)
                }
                if kind == .finale {
                    finales += 1
                    // The finale names the podium, which is final only once the
                    // manor is closed.
                    if let at, let ends, at < ends {
                        fail(npath + ".at", "event.finale_before_close",
                             "the finale goes out before the manor closes — its podium would not be the last word", id: notice.id)
                    }
                }
                if kind == .rewards {
                    // The King's summons (2026-11-01) goes to a reader owed a
                    // prize, and nobody is owed one before the close.
                    if event.rewards == nil {
                        fail(npath + ".kind", "event.rewards_notice_without_rewards",
                             "a summons to collect a prize in a holiday that pays none — nobody could ever be sent it", id: notice.id)
                    }
                    if let at, let ends, at < ends {
                        fail(npath + ".at", "event.rewards_before_close",
                             "the summons goes out before the manor closes — no prize is owed yet", id: notice.id)
                    }
                }
            }
            if finales > 1 {
                fail(path + ".notices", "event.finale_twice", "\(finales) finales — the podium is announced once", id: id)
            }

            // The prizes (2026-11-01): paid into the bag and the purse at the
            // palace, so every item must exist and every number must give.
            if let rewards = event.rewards {
                let rpath = path + ".rewards"
                let itemIds = Set(bundle.items.map(\.id))
                issues += duplicates(rewards.everyone.map(\.itemId), file: name, collection: rpath + ".everyone")
                for (i, item) in rewards.everyone.enumerated() {
                    if !itemIds.contains(item.itemId) {
                        fail("\(rpath).everyone[\(i)].itemId", "event.reward_unknown_item",
                             "no item \"\(item.itemId)\" — the prize would put nothing in the bag", id: item.itemId)
                    }
                    if item.count < 1 {
                        fail("\(rpath).everyone[\(i)].count", "event.reward_count",
                             "count \(item.count) — a prize gives at least one", id: item.itemId)
                    }
                }
                for (i, row) in rewards.places.enumerated() {
                    let ppath = "\(rpath).places[\(i)]"
                    if row.place != i + 1 {
                        fail(ppath + ".place", "event.reward_places_order",
                             "place \(row.place) stands \(i + 1)-th — the places run 1, 2, 3… with no gap", id: id)
                    }
                    if row.silver < 0 || row.zlatnyks < 0 {
                        fail(ppath, "event.reward_negative", "a prize cannot take silver or zlatnyks away", id: id)
                    } else if row.silver == 0 && row.zlatnyks == 0 {
                        fail(ppath, "event.reward_place_pays_nothing",
                             "place \(row.place) pays no silver and no zlatnyks — leave it out of the list", id: id)
                    }
                }
                if rewards.everyone.isEmpty && rewards.places.isEmpty {
                    fail(rpath, "event.rewards_empty", "a prize list that pays nobody anything", id: id)
                }
            }

            // The wolf cub (2026-12-03, `event-christmas-2026.md`): what a feeding
            // takes, where a step finds it, and a schedule that fits the window.
            if let cub = event.cub {
                let cpath = path + ".cub"
                if !bundle.items.contains(where: { $0.id == cub.itemId }) {
                    fail(cpath + ".itemId", "event.cub_unknown_item",
                         "no item \"\(cub.itemId)\" — a feeding would take nothing", id: id)
                }
                if cub.minKm < 1 || cub.maxKm < cub.minKm {
                    fail(cpath, "event.cub_km_range",
                         "km \(cub.minKm)…\(cub.maxKm) — a walk's steps land on km 1 and on, and the range must not be empty",
                         id: id)
                }
                if !(cub.findChance > 0 && cub.findChance < 1) {
                    fail(cpath + ".findChance", "event.cub_find_chance",
                         "findChance \(cub.findChance) is outside 0 < chance < 1 — the guarantee alone would bring it, or every step",
                         id: id)
                }
                if !(0...1).contains(cub.stepLineChance) {
                    fail(cpath + ".stepLineChance", "event.cub_step_line_chance",
                         "stepLineChance \(cub.stepLineChance) is not a chance (0…1)", id: id)
                }
                // Below the whole: a beast chased off for a kill's full XP would
                // beat fighting it.
                if let share = cub.chaseXpShare, !(share >= 0 && share < 1) {
                    fail(cpath + ".chaseXpShare", "event.cub_chase_xp",
                         "chaseXpShare \(share) is outside 0 ≤ share < 1 — a chased beast may pay only a part of its kill", id: id)
                }
                if cub.portions.count != CubStage.allCases.count || cub.portions.contains(where: { $0 < 1 }) {
                    fail(cpath + ".portions", "event.cub_portions",
                         "one portion of at least 1 for each of the \(CubStage.allCases.count) stages (blind, puppy, teen, young wolf)",
                         id: id)
                }
                // The window in game days, read the way the bot reads it.
                let realTime = bundle.tuning?.time.realTime
                let window: (first: String, days: Int)? = {
                    guard let opens, let ends, let realTime else { return nil }
                    return GameDayIndex.window(opens: opens, ends: ends, rolloverHour: realTime.dayRolloverHour,
                                               timeZoneId: realTime.dayTimeZoneId)
                }()
                if let window, window.days < CubStage.allCases.count {
                    fail(cpath, "event.cub_window_short",
                         "the holiday has \(window.days) game day(s) — a cub found on its first could not pass through four stages",
                         id: id)
                }
                let starts = cub.stageStarts
                let increasing = zip(starts, starts.dropFirst()).allSatisfy { $0 < $1 }
                if starts.count != CubStage.allCases.count - 1 || !increasing || (starts.first ?? 0) < 1
                    || (window.map { (starts.last ?? 0) >= $0.days } ?? false) {
                    fail(cpath + ".stageStarts", "event.cub_stage_starts",
                         "\(starts) — three days (puppy, teen, young wolf), increasing, after the first and inside the holiday's game days",
                         id: id)
                }
            }

            // Part 2 (2026-12-03): the carolers and the deer — each starts inside
            // the holiday, takes real items and pays something.
            let itemIds = Set(bundle.items.map(\.id))
            func startsInside(_ text: String, _ field: String) {
                guard let at = time(text, field), let opens, let ends else { return }
                if !(opens <= at && at < ends) {
                    fail(path + "." + field, "event.part_starts_outside",
                         "\(text) is outside opensAt ..< endsAt — it would never come", id: id)
                }
            }
            if let carols = event.carols {
                let cpath = path + ".carols"
                startsInside(carols.startsAt, "carols.startsAt")
                for (i, input) in carols.bowlInputs.enumerated() where !itemIds.contains(input.itemId) || input.count < 1 {
                    fail("\(cpath).bowlInputs[\(i)]", "event.carols_bowl_input",
                         "\(input.count)× \(input.itemId) — a bowl takes at least one of a real item", id: id)
                }
                if carols.bowlInputs.isEmpty {
                    fail(cpath + ".bowlInputs", "event.carols_bowl_input", "a bowl that costs nothing", id: id)
                }
                if !itemIds.contains(carols.kutiaItemId) {
                    fail(cpath + ".kutiaItemId", "event.carols_unknown_item", "no item \"\(carols.kutiaItemId)\"", id: id)
                }
                // The caroler's road each way (2026-12-06): a road of no time
                // would arrive before its own card.
                if carols.roadSeconds < 1 {
                    fail(cpath + ".roadSeconds", "event.carols_road", "\(carols.roadSeconds) s — a carol's road takes time", id: id)
                }
                if carols.bowlPortions < 1 || carols.windowDailyCarols < 1 || carols.carolerDailyCarols < 1 {
                    fail(cpath, "event.carols_counts", "a bowl's portions and the daily carols are at least 1", id: id)
                }
                if !(carols.bonusHours > 0) || carols.carolerLight < 0 || carols.hostLight < 0
                    || carols.carolerLight + carols.hostLight < 1 {
                    fail(cpath, "event.carols_pays_nothing", "a carol that lifts no plot or pays no light", id: id)
                }
            }
            if let deer = event.deer {
                let dpath = path + ".deer"
                startsInside(deer.startsAt, "deer.startsAt")
                if deer.minKm < 1 || deer.minTopKm < deer.minKm || (deer.maxTopKm.map { $0 < deer.minTopKm } ?? false) {
                    fail(dpath, "event.deer_km_range", "km \(deer.minKm)…\(deer.minTopKm)…\(deer.maxTopKm.map(String.init) ?? "∞") — from km 1, the top not below the floor, the cap not below the top",
                         id: id)
                }
                if !(0...1).contains(deer.trackChance) || deer.farBeyond < 2 {
                    fail(dpath, "event.deer_tracks", "trackChance is a chance and «far» starts beyond 2 km at least", id: id)
                }
                // The share of walks the deer is out on (2026-12-06): a chance,
                // and above nothing, or the deer would never come.
                if !(deer.walkChance > 0 && deer.walkChance <= 1) {
                    fail(dpath + ".walkChance", "event.deer_walk_chance",
                         "\(deer.walkChance) — a share of walks above 0, at most 1", id: id)
                }
                if let left = deer.leftWalkChance, !(left > 0 && left <= 1) {
                    fail(dpath + ".leftWalkChance", "event.deer_walk_chance",
                         "\(left) — a share of walks above 0, at most 1", id: id)
                }
                if deer.bowLight < 1 {
                    fail(dpath + ".bowLight", "event.deer_bow_pays_nothing", "a bow that pays no light", id: id)
                }
                if !itemIds.contains(deer.antlerItemId) || deer.antlerPrice < 1 {
                    fail(dpath, "event.deer_antler", "the antler must be a real item with a price above 0", id: id)
                }
            }

            issues += duplicates(event.rollovers.map(\.id), file: name, collection: path + ".rollovers")
            for (i, rollover) in event.rollovers.enumerated() {
                let shape = rollover.day.count == 10 && rollover.day.enumerated().allSatisfy { offset, ch in
                    offset == 4 || offset == 7 ? ch == "-" : ch.isASCII && ch.isNumber
                }
                if !shape {
                    fail("\(path).rollovers[\(i)].day", "event.bad_day",
                         "\"\(rollover.day)\" must be a game day's stamp, yyyy-MM-dd", id: rollover.id)
                }
                if rollover.icon.isEmpty {
                    fail("\(path).rollovers[\(i)].icon", "event.no_icon", "the day's notice opens with its icon",
                         id: rollover.id)
                }
                if !plain(rollover.id, max: 24) {
                    fail("\(path).rollovers[\(i)].id", "event.bad_id", "\"\(rollover.id)\" must be 1–24 of a–z, 0–9 and _",
                         id: rollover.id)
                }
            }
        }
        return issues
    }

    private static func validateKingChain(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let king = bundle.king else { return [] }
        let file = "king.json"
        var issues: [ContentIssue] = []

        issues += duplicates(king.decrees.map(\.id), file: file, collection: "decrees")

        let itemsById = Dictionary(bundle.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let plotTypes = Set(bundle.plots?.types.map(\.type) ?? [])
        let grantedPlotTypes = Set(bundle.plots?.grantedTypes ?? [])
        let estateGates = Dictionary(
            bundle.estateUpgrades.progression.map { ($0.toTier, $0.requiredPlayerLevel) },
            uniquingKeysWith: { first, _ in first })
        let maxWeaponTier = bundle.weaponLadders.flatMap { $0.tiers.map(\.tier) }.max() ?? 0
        let weaponGates = WeaponLadderRules.gatesByTier(bundle.weaponLadders)
        let pool = bundle.tuning?.progression.vigorPool
        // The Training Ground teaches one technique per level, each at its own
        // `combat.json` floor: building it IS buying its first level, and no
        // technique can be learned before the lowest floor it teaches.
        let techniqueFloors = Dictionary(
            (bundle.tuning?.combat.techniques ?? []).map { ($0.kind, $0.requiredLevel) },
            uniquingKeysWith: { first, _ in first })
        let groundLevels = (bundle.trainingGround?.levels ?? []).sorted { $0.level < $1.level }
        let buildFloor = groundLevels.first.flatMap { techniqueFloors[$0.technique] }
        let learnFloor = groundLevels.compactMap { techniqueFloors[$0.technique] }.min()
        // `plot_level` (2026-11-14): a plot's ladder is its `levels`, one row a
        // level, so a type's top level is how many it has. Untyped, the decree
        // reads BUILT plots only, so the longest built ladder is the ceiling.
        let plotLadders = Dictionary((bundle.plots?.types ?? []).map { ($0.type, $0.levels.count) },
                                     uniquingKeysWith: { first, _ in first })
        let builtTop = (bundle.plots?.types ?? []).filter { !$0.granted }.map(\.levels.count).max() ?? 0
        // `smelt_iron` and `brew_tincture` ask for a thing one category of
        // recipe makes; without such a recipe the decree waits forever.
        let recipeCategories = Set(bundle.recipes.map(\.category))
        // The workshop is where the smelt stands (`EstateTierGates.workshop`,
        // the number the estate screen gates on); the player level that buys
        // that tier is the floor of a smelt decree.
        let workshopFloor = estateGates[EstateTierGates.workshop]

        var previousLevel = 0
        for (index, decree) in king.decrees.enumerated() {
            let path = "decrees[\(index)]"

            if decree.level < 1 {
                issues.append(.init(severity: .error, file: file, path: "\(path).level", id: decree.id,
                                    rule: "king.level_below_one",
                                    message: "level is \(decree.level)"))
            }
            if decree.level < previousLevel {
                issues.append(.init(severity: .error, file: file, path: "\(path).level", id: decree.id,
                                    rule: "king.chain_out_of_order",
                                    message: "level \(decree.level) comes after \(previousLevel) — the array order is the order the player walks, so it can never step back"))
            }
            previousLevel = max(previousLevel, decree.level)

            if decree.conditions.isEmpty {
                issues.append(.init(severity: .error, file: file, path: "\(path).conditions", id: decree.id,
                                    rule: "king.no_conditions",
                                    message: "a decree with no condition is already complete the moment it opens"))
            }
            if decree.reward.isEmpty {
                issues.append(.init(severity: .error, file: file, path: "\(path).reward", id: decree.id,
                                    rule: "king.empty_reward",
                                    message: "every decree pays something — an unpaid step is a screen the player taps through for nothing"))
            }
            for (field, value) in [("vigor", decree.reward.vigor), ("silver", decree.reward.silver), ("xp", decree.reward.xp)] where value < 0 {
                issues.append(.init(severity: .error, file: file, path: "\(path).reward.\(field)", id: decree.id,
                                    rule: "king.reward_negative",
                                    message: "\(field) is \(value)"))
            }

            if let food = decree.reward.food {
                if let item = itemsById[food.itemId] {
                    if item.type != "food" {
                        issues.append(.init(severity: .error, file: file, path: "\(path).reward.food", id: decree.id,
                                            rule: "king.reward_food_not_food",
                                            message: "\"\(food.itemId)\" is type \"\(item.type)\""))
                    }
                } else {
                    issues.append(.init(severity: .error, file: file, path: "\(path).reward.food", id: decree.id,
                                        rule: "king.reward_food_unknown",
                                        message: "no item \"\(food.itemId)\""))
                }
                if food.quantity < 1 {
                    issues.append(.init(severity: .error, file: file, path: "\(path).reward.food.quantity", id: decree.id,
                                        rule: "king.reward_food_quantity",
                                        message: "quantity is \(food.quantity)"))
                }
            }

            if let pool, decree.reward.vigor > 0 {
                let ceiling = pool.maxVigor(at: decree.level)
                if decree.reward.vigor > ceiling {
                    issues.append(.init(severity: .error, file: file, path: "\(path).reward.vigor", id: decree.id,
                                        rule: "king.vigor_over_pool",
                                        message: "pays \(decree.reward.vigor) Vigor at level \(decree.level), where the whole pool is \(ceiling) — the grant clamps, so the excess can never be received"))
                } else if Double(decree.reward.vigor) > Double(ceiling) * 0.6 {
                    issues.append(.init(severity: .warning, file: file, path: "\(path).reward.vigor", id: decree.id,
                                        rule: "king.vigor_near_pool",
                                        message: "pays \(decree.reward.vigor) Vigor of a \(ceiling) pool at level \(decree.level) — only lands in full on a nearly empty pool"))
                }
            }

            for (conditionIndex, condition) in decree.conditions.enumerated() {
                let conditionPath = "\(path).conditions[\(conditionIndex)]"
                let counted = KingConditionDTO.countedKinds.contains(condition.kind)

                if counted && (condition.target ?? 0) < 1 {
                    issues.append(.init(severity: .error, file: file, path: "\(conditionPath).target", id: decree.id,
                                        rule: "king.condition_target_missing",
                                        message: "\"\(condition.kind.rawValue)\" needs a target of at least 1"))
                }
                if !counted && condition.target != nil {
                    issues.append(.init(severity: .error, file: file, path: "\(conditionPath).target", id: decree.id,
                                        rule: "king.condition_target_unused",
                                        message: "\"\(condition.kind.rawValue)\" is a one-shot event and never reads a target"))
                }

                // The Training Ground's twin of `estate_tier_before_its_gate`.
                // «Наука бою» and «Перший прийом» sat at level 9 against a floor
                // of 10 from the moment the first technique moved there
                // (2026-09-27), and nothing said so. The ground's estate gate
                // (T4, also level 10) lives in Swift and is not seen here.
                if condition.kind == .buildTrainingGround || condition.kind == .learnTechnique {
                    let floor = condition.kind == .buildTrainingGround ? buildFloor : learnFloor
                    if let floor, decree.level < floor {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.technique_before_its_floor",
                                            message: "\"\(condition.kind.rawValue)\" needs player level \(floor) but the decree is filed at level \(decree.level) — it could never be completed there"))
                    }
                }

                switch condition.kind {
                case .playerLevel:
                    if let target = condition.target, target != decree.level {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.level_decree_disagrees",
                                            message: "asks for level \(target) but the decree is filed at level \(decree.level)"))
                    }
                case .estateTier:
                    if let tier = condition.target {
                        if tier < 2 || tier > bundle.estateUpgrades.maxTier {
                            issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                                rule: "king.estate_tier_out_of_range",
                                                message: "T\(tier) is outside 2…\(bundle.estateUpgrades.maxTier)"))
                        } else if let gate = estateGates[tier], decree.level < gate {
                            issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                                rule: "king.estate_tier_before_its_gate",
                                                message: "T\(tier) needs player level \(gate) but the decree is filed at level \(decree.level) — it could never be completed there"))
                        }
                    }
                case .weaponTier:
                    if let tier = condition.target {
                        if tier < 2 || tier > maxWeaponTier {
                            issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                                rule: "king.weapon_tier_out_of_range",
                                                message: "T\(tier) is outside 2…\(maxWeaponTier)"))
                        } else if let gate = weaponGates[tier], decree.level < gate {
                            // The twin of `king.estate_tier_before_its_gate`. Its
                            // absence is how «Гострий край» shipped at level 4
                            // asking for a rung no level-4 player could buy.
                            issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                                rule: "king.weapon_tier_before_its_gate",
                                                message: "weapon T\(tier) opens at player level \(gate) but the decree is filed at level \(decree.level) — it could never be completed there"))
                        }
                    }
                case .bagTier:
                    if let tier = condition.target, tier < 2 || tier > bundle.bags.maxTier {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.bag_tier_out_of_range",
                                            message: "T\(tier) is outside 2…\(bundle.bags.maxTier)"))
                    }
                case .warehouseMaterials:
                    if condition.materials.isEmpty {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).materials", id: decree.id,
                                            rule: "king.materials_empty",
                                            message: "\"warehouse_materials\" with no materials completes itself"))
                    }
                    for (materialIndex, material) in condition.materials.enumerated() {
                        if itemsById[material.itemId] == nil {
                            issues.append(.init(severity: .error, file: file, path: "\(conditionPath).materials[\(materialIndex)]", id: decree.id,
                                                rule: "king.material_unknown",
                                                message: "no item \"\(material.itemId)\""))
                        }
                        if material.quantity < 1 {
                            issues.append(.init(severity: .error, file: file, path: "\(conditionPath).materials[\(materialIndex)]", id: decree.id,
                                                rule: "king.material_quantity",
                                                message: "quantity is \(material.quantity)"))
                        }
                    }
                case .claimPlot:
                    if let type = condition.plotType, !plotTypes.isEmpty, !plotTypes.contains(type) {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).plotType", id: decree.id,
                                            rule: "king.plot_type_unknown",
                                            message: "no plot type \"\(type)\" — known: \(sorted(plotTypes))"))
                    }
                    // Every estate starts with its granted plot (2026-11-01), so
                    // a decree that asks for one is done the moment it opens.
                    if let type = condition.plotType, grantedPlotTypes.contains(type) {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).plotType", id: decree.id,
                                            rule: "king.plot_type_granted",
                                            message: "\"\(type)\" is granted to every estate — the decree would complete itself"))
                    }
                case .plotLevel:
                    if let type = condition.plotType, !plotTypes.isEmpty, !plotTypes.contains(type) {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).plotType", id: decree.id,
                                            rule: "king.plot_type_unknown",
                                            message: "no plot type \"\(type)\" — known: \(sorted(plotTypes))"))
                    }
                    // `plot_level` counts the plots a player BUILT (`king.md`
                    // §6.4): named, the granted hazel would be counted after all,
                    // and it grows up the ladder with no building at all.
                    if let type = condition.plotType, grantedPlotTypes.contains(type) {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).plotType", id: decree.id,
                                            rule: "king.plot_type_granted",
                                            message: "\"\(type)\" is granted to every estate — `plot_level` counts the plots a player built"))
                    }
                    // Level 1 is where every plot starts, so it asks nothing a
                    // claim does not; above the ladder it can never be met. A
                    // named type is held to its own ladder.
                    let ladder = condition.plotType.map { plotLadders[$0] ?? 0 } ?? builtTop
                    if let target = condition.target, ladder > 0, target < 2 || target > ladder {
                        issues.append(.init(severity: .error, file: file, path: "\(conditionPath).target", id: decree.id,
                                            rule: "king.plot_level_out_of_range",
                                            message: "level \(target) is outside 2…\(ladder) — a plot starts at 1 and \(condition.plotType.map { "\"\($0)\"" } ?? "no built type") climbs no higher than \(ladder)"))
                    }
                case .smeltIron:
                    if !bundle.recipes.isEmpty, !recipeCategories.contains("furnace") {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.ask_without_a_recipe",
                                            message: "\"smelt_iron\" counts the furnace's iron, and no recipe is in the \"furnace\" category — it could never be completed"))
                    }
                    // The twin of `king.technique_before_its_floor`: the smelt
                    // stands in the workshop, and the workshop in an estate tier
                    // a player buys at a level.
                    if let workshopFloor, decree.level < workshopFloor {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.smelt_before_the_workshop",
                                            message: "\"smelt_iron\" needs the workshop (estate T\(EstateTierGates.workshop), player level \(workshopFloor)) but the decree is filed at level \(decree.level) — it could never be completed there"))
                    }
                case .brewTincture:
                    if !bundle.recipes.isEmpty, !recipeCategories.contains("tincture") {
                        issues.append(.init(severity: .error, file: file, path: conditionPath, id: decree.id,
                                            rule: "king.ask_without_a_recipe",
                                            message: "\"brew_tincture\" counts a tincture brewed, and no recipe is in the \"tincture\" category — it could never be completed"))
                    }
                default:
                    break
                }

                // A field another kind reads (2026-11-14: checked for every
                // kind; until then only the kinds without a case of their own
                // were asked, so a `claim_plot` carrying materials passed).
                if condition.plotType != nil, !KingConditionDTO.plotTypedKinds.contains(condition.kind) {
                    issues.append(.init(severity: .error, file: file, path: "\(conditionPath).plotType", id: decree.id,
                                        rule: "king.plot_type_unused",
                                        message: "\"\(condition.kind.rawValue)\" never reads a plot type"))
                }
                if !condition.materials.isEmpty, condition.kind != .warehouseMaterials {
                    issues.append(.init(severity: .error, file: file, path: "\(conditionPath).materials", id: decree.id,
                                        rule: "king.materials_unused",
                                        message: "\"\(condition.kind.rawValue)\" never reads materials"))
                }
            }
        }

        return issues
    }

    // MARK: - Time

    private static func validateTime(_ bundle: ContentBundle) -> [ContentIssue] {
        guard let scale = bundle.tuning?.time.scale else { return [] }
        // A zero or negative scale is not a warning — every derived duration
        // divides by it, so it would either trap or run the clock backwards.
        if scale <= 0 {
            return [.init(severity: .error, file: "tuning/time.json", path: "scale", id: nil,
                          rule: "time.scale_non_positive",
                          message: "scale must be positive, found \(scale) — every game-time duration divides by it")]
        }
        guard scale != 1.0 else { return [] }
        return [.init(severity: .warning, file: "tuning/time.json", path: "scale", id: nil,
                      rule: "time.scale_not_one",
                      message: "scale is \(scale) — every time gate is compressed \(scale)×; must be 1.0 for release")]
    }
}
