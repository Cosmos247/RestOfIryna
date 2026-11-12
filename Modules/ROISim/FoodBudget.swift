//
//  FoodBudget.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 31.08.2026.
//
//  What a day of play is worth in Vigor, now that nothing refills it on a clock.
//
//  Phase 8E removed passive Vigor regeneration. The pace section used to read
//  "one full pool plus 4× regen" straight off `progression.vigorPool`, which is
//  the one line of the balance report that stopped being true the moment the
//  trickle went away: the pool is a STOCK now, and the estate is the income.
//
//  So this file answers a different question — how much Vigor a TENDED estate
//  can put into the player's hands in a day — and it answers it by brute force
//  rather than by an assumed layout. With at most six slots to build and four
//  plot types to build on them there are 84 possible estates (the hazel every
//  estate starts with, 2026-11-01, is added to each and never chosen).
//  Enumerating them and cooking each one out is cheaper than arguing about
//  which mix is representative, and it removes the last hand-picked constant
//  from the pace number. What comes out
//  is the CEILING of a well-run estate, which is the right shape for a floor on
//  the day count.
//
//  Two things it deliberately does not count: foraging and monster meat (the
//  trail feeds the player too, and `ExplorationService` still keeps those pools
//  in Swift), and anything bought with silver. Both make the real day faster
//  than the printed one.
//

import Foundation
import ROIContent

public enum FoodBudget {

    /// Harvests a day the pace estimate assumes.
    ///
    /// The one number in this file that is not read from content, and it is an
    /// assumption about the PLAYER rather than about the game: three visits
    /// means morning, afternoon and evening. It matters only while it binds —
    /// a farm fills in five hours, so past roughly five visits a day the rate
    /// ceiling takes over and visiting more often buys nothing. The report
    /// prints it beside the numbers it produces.
    public static let defaultHarvestsPerDay: Double = 3

    /// One estate layout and what it is worth per day.
    public struct DailyFood: Sendable {
        /// Vigor a day of that estate's output converts into, once cooked.
        public let vigor: Double
        /// Portions eaten to spend it — the tap cost of the food loop, and the
        /// number that decides whether the loop is playable at all.
        public let portions: Double
        /// Plot types, one per slot.
        public let mix: [String]

        public static let none = DailyFood(vigor: 0, portions: 0, mix: [])
    }

    /// Highest estate tier a player of `playerLevel` can have reached, from the
    /// upgrade ladder's own level gates. Tier 1 needs nothing.
    public static func estateTier(playerLevel: Int, upgrades: EstateUpgradeFileDTO) -> Int {
        var tier = 1
        for step in upgrades.progression.sorted(by: { $0.toTier < $1.toTier })
        where playerLevel >= step.requiredPlayerLevel && step.toTier == tier + 1 {
            tier = step.toTier
        }
        return tier
    }

    /// Plot slots at an estate tier. Mirrors `PlotService.slotsForLevel`, off
    /// the same table in `estate_upgrades.json` — the reason that table became
    /// content in Phase 8E.
    public static func slots(tier: Int, upgrades: EstateUpgradeFileDTO) -> Int {
        let table = upgrades.plotSlotsByTier
        guard let last = table.last else { return 0 }
        let index = Swift.max(0, tier - 1)
        return index < table.count ? table[index] : last
    }

    /// Units a single plot stream yields in a day.
    ///
    /// Two ceilings, and which one binds is the whole shape of the mechanic: a
    /// plot fills to its `quantity` and then STOPS, so a player who visits twice
    /// a day gets `2 × quantity`, while one who visits often enough is bounded
    /// by the fill time instead (a full every `fillHours`). `harvestsPerDay` is
    /// the only number here that is not read from content, which is why the
    /// report prints it. Since plots have levels (2026-11-11) a level is a
    /// quantity a full, not a rate an hour.
    static func unitsPerDay(quantity: Int, harvestsPerDay: Double, fillHours: Double) -> Double {
        guard fillHours > 0 else { return 0 }
        let rateBound = Double(quantity) * (24.0 / fillHours)
        let harvestBound = harvestsPerDay * Double(quantity)
        return Swift.min(rateBound, harvestBound)
    }

    /// The plot level the pace assumes at an estate tier: plots raised in step
    /// with the estate, one level below its tier and never past the ladder's
    /// top (2026-11-11, `spec-progression.md` §9.8). Level 1 at tiers 1 and 2.
    public static func inStepLevel(tier: Int, maxLevel: Int) -> Int {
        Swift.max(1, Swift.min(maxLevel, tier - 1))
    }

    /// The longest ladder in the bundle — what "every plot at the top" means.
    public static func maxLevel(content: GameContent) -> Int {
        content.plots?.types.map(PlotLevels.maxLevel).max() ?? 1
    }

    /// The best a tended estate of `slots` plots can do in a day.
    ///
    /// Enumerates every multiset of plot types, converts each one's output into
    /// Vigor — cooking through any recipe whose inputs the estate produces,
    /// richest dish first, then eating what is left raw — and keeps the best.
    ///
    /// The plot the estate GRANTS (2026-11-01, the hazel, `spec-progression.md`
    /// §8) takes its slot whatever the player builds, so it is part of every
    /// mix rather than one of the choices: enumerated, the search would happily
    /// build an estate of seven hazels nobody can have. `slots` counts its slot,
    /// as `plotSlotsByTier` does.
    ///
    /// `plotLevel` is the level every plot of the estate stands at (2026-11-11);
    /// a ladder shorter than it reads its top.
    public static func best(slots: Int, harvestsPerDay: Double, content: GameContent,
                            plotLevel: Int = 1) -> DailyFood {
        guard slots > 0,
              let plotFile = content.plots,
              let intervalHours = content.tuning.map({ $0.time.gameTime.plotIntervalSeconds / 3600 }),
              intervalHours > 0
        else { return .none }
        let fillHours = intervalHours * Double(plotFile.fillIntervals)

        let producing = plotFile.types.filter(\.produces)
        guard !producing.isEmpty else { return .none }
        let granted = producing.filter(\.granted).prefix(slots).map(\.type)
        let choices = producing.filter { !$0.granted }.map(\.type)
        // Zero slots left to build is one mix, the granted plot alone; slots
        // with nothing to build on them are none — `multisets` answers both.
        let built = multisets(of: choices, size: slots - granted.count)

        var bestFood = DailyFood.none
        for mix in built.map({ granted + $0 }) {
            var stock: [String: Double] = [:]
            for type in mix {
                guard let row = producing.first(where: { $0.type == type }),
                      let level = PlotLevels.row(row, level: plotLevel) else { continue }
                for stream in level.yield {
                    stock[stream.itemId, default: 0] += unitsPerDay(
                        quantity: stream.quantity, harvestsPerDay: harvestsPerDay, fillHours: fillHours)
                }
            }
            let food = cook(stock: stock, content: content)
            if food.vigor > bestFood.vigor {
                bestFood = DailyFood(vigor: food.vigor, portions: food.portions, mix: mix)
            }
        }
        return bestFood
    }

    /// Vigor restored by one unit of an item. Zero for anything that is not food.
    static func vigor(of itemId: String, content: GameContent) -> Int {
        content.itemsById[itemId]?.effects
            .filter { $0.kind == .restoreVigor }
            .reduce(0) { $0 + $1.amount } ?? 0
    }

    /// Turn a day's raw plot output into Vigor: cook what can be cooked, eat the
    /// rest raw. Greedy on Vigor per portion, which is also the tap-cheapest
    /// order — a richer dish is fewer buttons for the same Vigor.
    ///
    /// Greedy, and therefore exact only while no two cookable recipes compete
    /// for the same input — which stopped being true on 2026-09-17, when the
    /// Forager's Omelette was cut to 2 duck eggs + 1 pine lumber. TWO recipes
    /// now reach plot output (`baked_potato` from a farm and a lumberyard,
    /// `foragers_omelette` from a coop and a lumberyard) and both spend the
    /// same board.
    ///
    /// The greedy takes the richer dish first, and at T6 — three farms and one
    /// lumberyard, where boards and potatoes arrive at the same rate — that is
    /// the wrong call. A duck egg is the ONE plot output edible raw, so an
    /// omelette buys +2 Vigor over the two eggs it eats while spending a board
    /// a baked potato would have turned into +9. Measured: 915 → 862 Vigor/day
    /// at T6, +0.4 days over the whole ladder, nothing else moved.
    ///
    /// Left standing on purpose: the answer is now a FLOOR rather than the
    /// optimum, and a floor errs toward the slower pace — the safe direction
    /// for a number the plan gates on.
    private static func cook(stock: [String: Double], content: GameContent) -> (vigor: Double, portions: Double) {
        var remaining = stock
        var vigorTotal = 0.0
        var portions = 0.0

        let usable = content.recipes
            .filter { vigor(of: $0.output.itemId, content: content) > 0 }
            .sorted { vigor(of: $0.output.itemId, content: content) > vigor(of: $1.output.itemId, content: content) }
        for recipe in usable {
            guard !recipe.inputs.isEmpty,
                  recipe.inputs.allSatisfy({ (remaining[$0.itemId] ?? 0) > 0 })
            else { continue }
            let batches = recipe.inputs
                .map { (remaining[$0.itemId] ?? 0) / Double(Swift.max(1, $0.quantity)) }
                .min() ?? 0
            guard batches > 0 else { continue }
            for input in recipe.inputs {
                remaining[input.itemId, default: 0] -= batches * Double(input.quantity)
            }
            let made = batches * Double(Swift.max(1, recipe.output.quantity))
            vigorTotal += made * Double(vigor(of: recipe.output.itemId, content: content))
            portions += made
        }
        for (itemId, units) in remaining where units > 0 {
            let each = vigor(of: itemId, content: content)
            guard each > 0 else { continue }
            vigorTotal += units * Double(each)
            portions += units
        }
        return (vigorTotal, portions)
    }

    /// Every multiset of `size` picks from `options`, order-insensitive — an
    /// estate of two farms is the same estate whichever slot they sit in.
    static func multisets(of options: [String], size: Int) -> [[String]] {
        guard size > 0 else { return [[]] }
        guard let first = options.first else { return [] }
        if options.count == 1 { return [Array(repeating: first, count: size)] }
        let rest = Array(options.dropFirst())
        var out: [[String]] = []
        for take in stride(from: size, through: 0, by: -1) {
            for tail in multisets(of: rest, size: size - take) {
                out.append(Array(repeating: first, count: take) + tail)
            }
        }
        return out
    }
}
