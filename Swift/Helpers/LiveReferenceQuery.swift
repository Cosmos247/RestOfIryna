//
//  LiveReferenceQuery.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 30.08.2026.
//
//  Database half of `LiveReferenceCheck`: reads the distinct ids the running
//  game still points at, so the matching in `ROIContent` can decide whether a
//  candidate bundle is safe to install.
//
//  This is the ONLY part of the content pipeline that touches the database.
//  Every query is a `SELECT DISTINCT` on one column, so the cost is bounded by
//  the number of distinct ids in play rather than by row count — which matters,
//  because `inventory` is the largest table in the game.
//

import Fluent
import Foundation

public enum LiveReferenceQuery {

    /// Snapshot every column a content id can hide in.
    ///
    /// Adding a table here is what keeps the safety rule honest as the schema
    /// grows: a column that stores a content id and is NOT listed is a column
    /// the hot swap will happily break.
    ///
    /// Derived by walking every `@Field` in `Swift/Models`, not from the design
    /// document — which listed six of the first ten. Ten columns are deliberately
    /// NOT here, each for a stated reason:
    ///
    /// - `quest_progress.npc` — covered transitively. A row's `quest_id` comes
    ///   from that NPC's own pool, so an emptied pool shows up as a dangling
    ///   quest id before the NPC itself could matter.
    /// - `learned_techniques.technique_id` and `users.character_class` — the
    ///   raw values of Swift enums, and `DomainContent.init` already refuses a
    ///   bundle missing any technique kind or class row. They cannot dangle
    ///   without the install failing first.
    /// - `users.location` / `travel_state.destination` — `TravelState`'s enum
    ///   ("estate" / "capital"), not content at all.
    /// - `fight_log.enemy_id` — history, not a live reference. A row about a
    ///   beast a later bundle retires records a fight that happened; refusing a
    ///   reload over it would freeze the bestiary for as long as the log grows.
    /// - `recipe_notes.ref` — a journal note's item or recipe. A note the
    ///   bundle no longer backs is dropped on its next read
    ///   (`RecipeNoteService.live`), the way a finished one is, so it cannot
    ///   dangle on any screen — and a pinned recipe must not hold a reload back.
    /// - `exploration_state.haul` — an active walk's finds, as JSON, read once
    ///   at the manor door. What it took sits in the bag, whose
    ///   `inventory.item_id` rows already refuse the bundle; an id eaten away
    ///   nets out and is never printed; and the one way a find can leave the
    ///   bag otherwise — a trade confirmed in town that completes while the
    ///   player walks — prints its bare id (`broughtRow`) rather than fail.
    /// - `home_hauls.items` — the list under a return's «📦 Викласти на склад»
    ///   (2026-12-19). It moves only what the bag still holds, so an id a
    ///   reload removed is skipped like any unit no longer in the bag; it must
    ///   not hold a reload back.
    /// - `exploration_state.winter_offer` — what the hunter's fire under the
    ///   last step has roasted (2026-12-24, `CampfireMath`). It lives until the
    ///   next step; a thing a reload stops roasting loses its button and its
    ///   receipt, and the portions it took still count.
    public static func collect(on db: any Database) async throws -> [LiveReferenceCheck.LiveIds] {
        func ids(_ table: String, _ column: String, _ kind: LiveReferenceCheck.Kind,
                 _ values: [String]) -> LiveReferenceCheck.LiveIds {
            LiveReferenceCheck.LiveIds(table: table, column: column, kind: kind, ids: values)
        }

        var live: [LiveReferenceCheck.LiveIds] = []
        live.append(ids("inventory", "item_id", .item,
                        try await InventoryEntry.query(on: db).unique().all(\.$itemId)))
        live.append(ids("warehouse", "item_id", .item,
                        try await WarehouseEntry.query(on: db).unique().all(\.$itemId)))
        live.append(ids("market_listings", "item_id", .item,
                        try await MarketListing.query(on: db).unique().all(\.$itemId)))
        live.append(ids("guild_vault", "item_id", .item,
                        try await GuildVaultEntry.query(on: db).unique().all(\.$itemId)))
        // The guild's two heaps and its pot (2026-12-27). The site's silver is a
        // row too, and no item. `guild_work.task` is a Swift enum's raw value.
        live.append(ids("guild_heaps", "item_id", .item,
                        try await GuildHeapItem.query(on: db).filter(\.$itemId != GuildHeap.silverId).unique().all(\.$itemId)))
        live.append(ids("guild_pots", "recipe_id", .recipe,
                        try await GuildPot.query(on: db).unique().all(\.$recipeId)))
        // What is on a hired wagon (2026-11-08) — cargo like the warehouse's.
        live.append(ids("wagon_cargo", "item_id", .item,
                        try await WagonCargoEntry.query(on: db).unique().all(\.$itemId)))
        // The last death's bag on its km (2026-12-17, `spec-compass.md`): a
        // Compass hands these rows back to the bag, which must know them.
        live.append(ids("death_stash_items", "item_id", .item,
                        try await DeathStashItem.query(on: db).unique().all(\.$itemId)))
        // A recipe the player has learned but the bundle no longer defines
        // leaves a workshop row that renders nothing and crafts nothing.
        live.append(ids("learned_recipes", "recipe_id", .recipe,
                        try await LearnedRecipe.query(on: db).unique().all(\.$recipeId)))
        live.append(ids("plots", "plot_type", .plotType,
                        try await Plot.query(on: db).unique().all(\.$plotType)))
        live.append(ids("quest_progress", "quest_id", .quest,
                        try await QuestProgress.query(on: db).unique().all(\.$questId)))
        // Nullable columns: null means the reference is simply absent — nobody
        // in combat, no stance held, no fortune active — so it points at
        // nothing and cannot dangle.
        let inFight = try await ExplorationState.query(on: db).unique().all(\.$combatEnemyId)
        live.append(ids("exploration_state", "combat_enemy_id", .enemy, inFight.compactMap { $0 }))
        // A walk inside a holiday's manor (2026-10-29). `event_blood.event_id`
        // and `event_notices.event_id` are history and stay out of this list.
        let manors = try await ExplorationState.query(on: db).unique().all(\.$manorEventId)
        live.append(ids("exploration_state", "manor_event_id", .event, manors.compactMap { $0 }))
        // A player's wolf cub (2026-12-03): unlike the flask, a live thing whose
        // card, walk and 12:00 line read the holiday, so its event must stay.
        let cubs = try await EventCub.query(on: db).unique().all(\.$eventId)
        live.append(ids("event_cubs", "event_id", .event, cubs))
        let stances = try await ExplorationState.query(on: db).unique().all(\.$combatStance)
        live.append(ids("exploration_state", "combat_stance", .stance, stances.compactMap { $0 }))
        let fortunes = try await User.query(on: db).unique().all(\.$activeFortuneCardId)
        live.append(ids("users", "active_fortune_card_id", .fortuneCard, fortunes.compactMap { $0 }))
        return live
    }
}
