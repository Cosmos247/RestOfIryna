//
//  MasterSmeltService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  The Master smelts a player's ore into iron for silver
//  (`content/spec/spec-master-smelts.md`): the furnace's recipe less the boards
//  (`master.json` → `smelt`), from the bag and the hired wagon in town, at once.
//  No level and no estate tier is asked: the ore and the silver are the price.
//
//  It is not the workshop's smelt, and on the owner's word it is not counted as
//  one: neither «Руки майстра» nor «Виплавка» hears of it, so nothing here calls
//  `record(.ironSmelted)` — `CraftingService` does.
//
//  His LESSON is the second half (§8): one smelt by the workshop's own recipe and
//  a fee, and the player's workshop smelts from then on. It asks for estate level 3.
//

import Fluent
import Foundation

enum MasterSmeltService {

    /// What the card shows and its buttons carry.
    struct Card: Sendable {
        /// Each ingredient he asks for, and what the player has in town.
        let inputs: [(itemId: String, need: Int, have: Int)]
        /// His fee for one piece.
        let silver: Int
        /// How many pieces the ore and the purse cover — the number every
        /// button carries, so a second tap of a double tap finds another.
        let covered: Int
        /// «Усі (N)», when two or more fit.
        let all: Int?
    }

    enum SmeltResult: Sendable {
        case smelted(itemId: String, quantity: Int, toBag: Int, toWagon: Int, fee: Int)
        case missingMaterials(shortages: [CraftingService.Shortage])
        case notEnoughSilver(have: Int, need: Int)
        case noRoom
        /// The ore or the purse no longer stands where the card counted it.
        /// Nothing moves.
        case stale
    }

    /// Thrown inside the transaction, which rolls it back.
    private enum SmeltError: Error { case drainFailed(itemId: String), missingRow }

    /// The recipe as he takes it, and what the player holds for it.
    private struct Bench {
        let recipe: Recipe
        let asked: [RecipeIngredient]
        let inputs: [CraftMath.Input]
        let silver: Int
        let wagonInTown: Bool
        let room: CraftMath.Room

        func covered(silver purse: Int) -> Int { CraftMath.covered(inputs: inputs, silver: purse, fee: silver) }
    }

    /// Nil when the content names no recipe for him. `lesson` is the player at
    /// the bellows: the whole recipe, boards and all, and the lesson's fee.
    private static func bench(for user: User, lesson: Bool = false, on db: any Database) async throws -> Bench? {
        guard let smelt = MasterCatalog.smelt, let recipe = RecipeCatalog.find(smelt.recipeId) else { return nil }
        let userId = try user.requireID()
        let asked = lesson ? recipe.inputs : recipe.inputs.filter { smelt.asks(for: $0.itemId) }
        var inputs: [CraftMath.Input] = []
        for input in asked {
            let stock = try await WagonService.townStock(of: input.itemId, for: user, on: db)
            // The wagon stands in the warehouse's column, as at the fortune
            // teller's; here its output side is open too.
            inputs.append(CraftMath.Input(need: input.quantity, bag: stock.bag, warehouse: stock.wagon))
        }
        let wagonInTown = try await WagonService.inTown(for: user, on: db)
        let onWagon = wagonInTown && WagonService.carries(recipe.output.itemId)
        let room = CraftMath.Room(bagUsed: try await InventoryEntry.slotsUsed(for: user, on: db),
                                  bagCap: InventoryEntry.slotCap(for: user),
                                  bagUnbounded: user.isDeveloper,
                                  warehouseUsed: onWagon ? try await WagonService.used(for: userId, on: db) : 0,
                                  warehouseCap: onWagon ? WagonCatalog.capacity : 0)
        return Bench(recipe: recipe, asked: asked, inputs: inputs, silver: lesson ? smelt.lessonSilver : smelt.silver,
                     wagonInTown: wagonInTown, room: room)
    }

    static func card(for user: User, on db: any Database) async throws -> Card? {
        try await bench(for: user, on: db).map { card($0, silver: user.silver) }
    }

    private static func card(_ bench: Bench, silver purse: Int) -> Card {
        let covered = bench.covered(silver: purse)
        let most = min(covered, CraftMath.limit(inputs: bench.inputs, outputQuantity: bench.recipe.output.quantity, room: bench.room))
        return Card(inputs: zip(bench.asked, bench.inputs).map { ($0.itemId, $0.quantity, $1.bag + $1.warehouse) },
                    silver: bench.silver, covered: covered, all: most >= 2 ? most : nil)
    }

    /// `times` pieces. Nothing moves on a refusal: what the card counted is
    /// asked first (`seen`), then the ore, then the silver, then the room, all
    /// before the one transaction that takes the ore and the fee and puts the
    /// iron down — the bag first, the wagon for the rest.
    static func smelt(times: Int, seen: Int, for user: User, on db: any Database) async throws -> SmeltResult {
        guard times >= 1, let bench = try await bench(for: user, on: db),
              bench.covered(silver: user.silver) == seen else { return .stale }
        return try await make(times, at: bench, teaches: false, for: user, on: db)
    }

    /// `times` pieces out of `bench`, all or nothing; `teaches` writes the
    /// learned recipe in the same transaction.
    private static func make(_ times: Int, at bench: Bench, teaches: Bool, for user: User,
                             on db: any Database) async throws -> SmeltResult {
        let userId = try user.requireID()
        let output = bench.recipe.output
        let fee = bench.silver * times
        let plan: CraftMath.Plan
        switch CraftMath.plan(times: times, inputs: bench.inputs, outputQuantity: output.quantity, room: bench.room) {
        case .failure(.short(let indices)):
            return .missingMaterials(shortages: indices.map { index in
                CraftingService.Shortage(itemId: bench.asked[index].itemId, need: bench.asked[index].quantity * times,
                                         have: bench.inputs[index].bag + bench.inputs[index].warehouse)
            })
        case .failure(.noRoom):
            return user.silver < fee ? .notEnoughSilver(have: user.silver, need: fee) : .noRoom
        case .success(let planned):
            plan = planned
        }
        guard user.silver >= fee else { return .notEnoughSilver(have: user.silver, need: fee) }

        let done = try await db.transaction { tx -> (left: Int, toBag: Int, toWagon: Int) in
            for (index, input) in bench.asked.enumerated() {
                if plan.fromBag[index] > 0 {
                    guard try await InventoryEntry.remove(input.itemId, quantity: plan.fromBag[index], from: user, on: tx) else {
                        throw SmeltError.drainFailed(itemId: input.itemId)
                    }
                }
                if plan.fromWarehouse[index] > 0 {
                    guard try await WagonService.removeCargo(input.itemId, quantity: plan.fromWarehouse[index],
                                                             userId: userId, on: tx) else {
                        throw SmeltError.drainFailed(itemId: input.itemId)
                    }
                }
            }
            let put = try await WagonService.put(output.itemId, quantity: output.quantity * times, to: user,
                                                 wagonInTown: bench.wagonInTown, on: tx)
            if teaches { try await LearnedRecipe(userID: userId, recipeId: bench.recipe.id).create(on: tx) }
            guard let row = try await User.find(userId, on: tx) else { throw SmeltError.missingRow }
            row.silver -= fee
            try await row.save(on: tx)
            return (row.silver, put.toBag, put.toWagon)
        }
        user.silver = done.left
        try await user.saveAndCache(in: db)
        return .smelted(itemId: output.itemId, quantity: output.quantity * times, toBag: done.toBag, toWagon: done.toWagon, fee: fee)
    }

    // MARK: - The lesson (2026-12-23, `spec-master-smelts.md` §8)

    /// Whether he offers it: the workshop stands and the player cannot smelt in
    /// it yet. He names no player level — the workshop is the gate.
    static func lessonAvailable(for user: User, on db: any Database) async throws -> Bool {
        guard let smelt = MasterCatalog.smelt, let recipe = RecipeCatalog.find(smelt.recipeId),
              user.estateLevel >= EstateTierGates.workshop else { return false }
        return try await !LearnedRecipe.knows(recipe, for: user, on: db)
    }

    /// Nil when there is nothing to teach.
    static func lessonCard(for user: User, on db: any Database) async throws -> Card? {
        guard try await lessonAvailable(for: user, on: db) else { return nil }
        return try await bench(for: user, lesson: true, on: db).map { card($0, silver: user.silver) }
    }

    /// One piece by the player's own hands, and the workshop opens to it. A
    /// lesson already taken is `.stale`, so a double tap pays once. The piece
    /// counts for no decree and no job, like every smelt in his shop.
    static func lesson(for user: User, on db: any Database) async throws -> SmeltResult {
        guard try await lessonAvailable(for: user, on: db),
              let bench = try await bench(for: user, lesson: true, on: db) else { return .stale }
        return try await make(1, at: bench, teaches: true, for: user, on: db)
    }

    // MARK: - What the card says before the player pays

    struct Notes: Sendable {
        /// The taken jobs that wait for a smelt in the player's own workshop,
        /// by the names their boards print; his moves none of them.
        var jobKeys: [String] = []
        /// The open decree when it waits for such a smelt.
        var decreeKey: String?
        /// The open decree when it waits for his ingredient ON THE SHELF
        /// («Камінь і залізо», 8 🟤): he takes from the bag, so what is not put
        /// by yet would go into the fire.
        var shelf: [(decreeKey: String, itemId: String, have: Int, need: Int)] = []
    }

    static func notes(for user: User, on db: any Database) async -> Notes {
        var notes = Notes()
        notes.jobKeys = ((try? await QuestService.unfinishedCounterJobs(.ironSmelted, for: user, on: db)) ?? []).map(\.titleKey)
        guard let standing = try? await KingService.standing(for: user, on: db), !standing.isComplete else { return notes }
        let name = KingCatalog.nameKey(standing.decree)
        if standing.decree.conditions.contains(where: { $0.kind == .smeltIron }) { notes.decreeKey = name }
        if let smelt = MasterCatalog.smelt, let recipe = RecipeCatalog.find(smelt.recipeId) {
            let asked = Set(recipe.inputs.map(\.itemId).filter(smelt.asks(for:)))
            // Only a warehouse material carries an item id.
            notes.shelf = standing.conditions.compactMap { view in
                guard let itemId = view.itemId, asked.contains(itemId), !view.met else { return nil }
                return (name, itemId, view.have, view.need)
            }
        }
        return notes
    }
}
