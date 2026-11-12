//
//  PlotLevels.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.11.2026.
//
//  A plot's levels (2026-11-11, `spec-progression.md` §9). The owner asked for
//  plots that grow — «систему прокачки ділянок … з прокачкою підвищується
//  видобуток, "прокачка" вартує матеріалів та срібла» — and for the plot types
//  to be levelled by what a cycle yields in silver. The decided ladder lives in
//  `plots.json`; this file is the ONE reading of it, for the plot card, the
//  step's card, the upgrade itself, the validator, the simulator and
//  `roi-content spec plots`, so no two of them can disagree about a level.
//
//  Three readings:
//  - **a level's yield** — what a full plot holds, stream by stream (`row`);
//  - **a step's price** — the type's recipe × the rule's count for that step,
//    the first step without what the first plot leaves out, plus the step's
//    silver (`stepCost`);
//  - **the growth** — a full takes the same time at every level, so a stream
//    holding N a full grows one unit every fill ÷ N, rounded down and capped
//    (`grown`), and a harvest of a plot that is not full keeps the part-grown
//    unit (`leftover`, the owner's pick of 2026-11-11).
//
//  Foundation only, like the rest of this module: the clock arithmetic is
//  tested without a database.
//

import Foundation

public enum PlotLevels {

    /// The highest level of a type — its row count; 0 for a type that grows
    /// nothing.
    public static func maxLevel(_ type: PlotTypeDTO) -> Int { type.levels.count }

    /// The row in force at `level`, clamped to the ladder: below 1 reads level 1
    /// and past the top reads the top. Nil for a type with no levels. A plot row
    /// is never past the top in a bundle that installs, but a reload that
    /// shortens a ladder must not leave a plot growing nothing.
    public static func row(_ type: PlotTypeDTO, level: Int) -> PlotLevelDTO? {
        guard !type.levels.isEmpty else { return nil }
        let index = min(max(level, 1), type.levels.count) - 1
        return type.levels[index]
    }

    /// The name slug in force at `level`: the nearest row at or below it that
    /// names one. Nil means the type's own name — level 1 wears it unless its
    /// row says otherwise.
    public static func nameSlug(_ type: PlotTypeDTO, level: Int) -> String? {
        guard !type.levels.isEmpty else { return nil }
        var index = min(max(level, 1), type.levels.count) - 1
        while index >= 0 {
            if let slug = type.levels[index].name { return slug }
            index -= 1
        }
        return nil
    }

    /// What one step up costs: the materials and the silver.
    public struct Step: Sendable, Equatable {
        public let inputs: [MaterialCostDTO]
        public let silver: Int

        public init(inputs: [MaterialCostDTO], silver: Int) {
            self.inputs = inputs
            self.silver = silver
        }
    }

    /// The step from `level − 1` to `level`. Nil below level 2, past the top,
    /// or without a rule. The recipe is the type's `upgradeRecipe`, or its
    /// `buildCost` when it has none; the step to level 2 leaves out
    /// `leavesOutOnFirst`, as the first plot does; past the end of a table the
    /// last entry holds.
    public static func stepCost(_ type: PlotTypeDTO, toLevel level: Int, rule: PlotUpgradeRuleDTO?,
                                leavesOutOnFirst: [String]) -> Step? {
        guard let rule, level >= 2, level <= maxLevel(type) else { return nil }
        let index = level - 2
        func entry(_ table: [Int]) -> Int {
            index < table.count ? table[index] : (table.last ?? 0)
        }
        let multiplier = entry(rule.recipesByStep)
        let silver = entry(type.upgradeSilver ?? rule.silverByStep)
        let recipe = type.upgradeRecipe.isEmpty ? type.buildCost : type.upgradeRecipe
        let leftOut: Set<String> = level == 2 ? Set(leavesOutOnFirst) : []
        let inputs = recipe
            .filter { !leftOut.contains($0.itemId) }
            .map { MaterialCostDTO(itemId: $0.itemId, quantity: $0.quantity * multiplier) }
        return Step(inputs: inputs, silver: silver)
    }

    /// Units a stream holding `quantity` a full has grown after `elapsed`
    /// seconds of a `fill`-second fill: quantity × elapsed ÷ fill, rounded down,
    /// capped at the quantity. 7 a full over five hours reads 1 after an hour, 2
    /// after two, 4 after three, 5 after four and 7 after five.
    public static func grown(quantity: Int, elapsed: TimeInterval, fill: TimeInterval) -> Int {
        guard quantity > 0, fill > 0 else { return 0 }
        let time = max(0, elapsed)
        if time >= fill { return quantity }
        // The epsilon keeps a unit that is due exactly on a boundary from
        // reading one short through floating error; it is far below a second.
        let raw = (Double(quantity) * time / fill + 1e-9).rounded(.down)
        return min(quantity, max(0, Int(raw)))
    }

    /// The growth a harvest leaves standing, in seconds: where the plot's clock
    /// is set back to after the units it took (2026-11-11, the owner: a part-grown
    /// unit is kept). For one stream that is exactly the time since its last
    /// whole unit. Two streams share one clock, so the clock keeps the SHORTER
    /// of their leftovers — no stream is granted a unit twice, and the other can
    /// lose less than one unit's time. A full plot grows nothing, so it keeps
    /// nothing and its clock restarts, as it always did.
    public static func leftover(quantities: [Int], elapsed: TimeInterval, fill: TimeInterval) -> TimeInterval {
        guard fill > 0 else { return 0 }
        let time = max(0, elapsed)
        if time >= fill { return 0 }
        var keep = time
        for quantity in quantities where quantity > 0 {
            let taken = grown(quantity: quantity, elapsed: time, fill: fill)
            let since = time - Double(taken) * fill / Double(quantity)
            keep = min(keep, max(0, since))
        }
        return keep
    }
}

extension PlotFileDTO {
    /// The row of `type`, by raw value.
    public func type(_ raw: String) -> PlotTypeDTO? { types.first { $0.type == raw } }

    /// `PlotLevels.stepCost` for the row of `type`, or nil when the file has no
    /// such row, no rule, or no such step.
    public func stepCost(for type: String, toLevel level: Int) -> PlotLevels.Step? {
        guard let row = self.type(type) else { return nil }
        return PlotLevels.stepCost(row, toLevel: level, rule: upgrade,
                                   leavesOutOnFirst: build?.firstPlotLeavesOut ?? [])
    }
}
