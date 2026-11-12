//
//  PlotDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Wire format for `content/data/plots.json` — estate plot production.
//
//  Modelled as an ARRAY of rows keyed by `type`, not a JSON object. The shipped
//  catalog is a `[PlotType: …]` dictionary, which has no order at all; writing
//  the rows as a list gives the file a stable, reviewable order and a diff that
//  stays put.
//
//  Since 2026-11-11 (`spec-progression.md` §9) a plot has LEVELS: a type carries
//  one row per level, each naming what a full plot holds, stream by stream. A
//  full takes `PlotFileDTO.fillIntervals` plot intervals at every level, so a
//  level is a quantity and never a rate — 7 a full is one potato every 43
//  minutes, which no whole number an hour could say. The rate the old `tuning`
//  block carried (`ratePerInterval`) is derived now, and the block is gone.
//
//  An empty `levels` is a type that produces nothing. No shipped type is one
//  since the Training Ground became a room of the house (2026-09-27), but the
//  shape stays legal, so nothing here invents a yield for it.
//
//  Display name and lore keys stay derived in Swift (`plot.type.<type>.name` /
//  `.desc`) — a fixed naming convention with no overrides, so writing them into
//  the file would only be duplication. A level that RENAMES the plot names a
//  slug (`plot.level.<slug>.name` / `.gender`); the validator derives the same
//  keys and demands they exist in both locales.
//

import Foundation

/// One level of a plot type: what a full plot holds, and the name it takes.
public struct PlotLevelDTO: Codable, Sendable, Equatable {
    /// What a FULL plot holds at this level, one entry a stream. The first is
    /// the plot's main stream — the one the ready push waits on and the list
    /// row leads with; a second (the mine's ore) grows on the same clock.
    public let yield: [MaterialCostDTO]
    /// The name slug the plot takes from this level on — `plot.level.<slug>.name`
    /// and `.gender`. Absent keeps the level below's, and level 1 without one
    /// wears the type's own name (`plot.type.<type>.name`).
    public let name: String?

    public init(yield: [MaterialCostDTO], name: String? = nil) {
        self.yield = yield
        self.name = name
    }

    private enum CodingKeys: String, CodingKey { case yield, name }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        yield = try c.decodeIfPresent([MaterialCostDTO].self, forKey: .yield) ?? []
        name  = try c.decodeIfPresent(String.self, forKey: .name)
    }
}

/// One plot type: identity, icon, its levels, and what it costs.
public struct PlotTypeDTO: Codable, Sendable, Equatable {
    /// Matches a `PlotType` raw value — the string persisted in `Plot.plotType`,
    /// which is why the enum itself stays in Swift.
    public let type: String
    /// UI icon, tied to the type rather than the level for visual continuity:
    /// the player reads one plot growing, not a swap.
    public let icon: String
    /// Level 1 first. Empty for a type that produces nothing.
    public let levels: [PlotLevelDTO]
    /// One recipe of what the plot is built from (2026-10-24). The player's Nth
    /// plot pays it times `PlotBuildRuleDTO.multiplierByPlotNumber`, the first
    /// less `firstPlotLeavesOut` — `PlotBuildCost.inputs` is the one reading.
    /// Absent on the wire decodes as empty, which the validator refuses: a
    /// forgotten recipe must not become a free plot.
    public let buildCost: [MaterialCostDTO]
    /// The estate GRANTS this plot (2026-11-01, `spec-progression.md` §8): it
    /// stands in slot 1 (`GrantedPlot.slotIndex`) from the moment the estate is
    /// named, the player never chooses or builds it, and it never counts as a
    /// plot the player built. Absent decodes as false: every other type is
    /// built. The validator holds a granted type to no `buildCost` and a yield.
    public let granted: Bool
    /// The recipe a step up is priced in when it is not `buildCost` — the
    /// granted hazel's, which is never built (2026-11-11). Empty means
    /// `buildCost`.
    public let upgradeRecipe: [MaterialCostDTO]
    /// This type's silver for each step, when it is not the rule's — the
    /// hazel's fifth. Nil means `PlotUpgradeRuleDTO.silverByStep`.
    public let upgradeSilver: [Int]?

    public init(type: String, icon: String, levels: [PlotLevelDTO] = [], buildCost: [MaterialCostDTO] = [],
                granted: Bool = false, upgradeRecipe: [MaterialCostDTO] = [], upgradeSilver: [Int]? = nil) {
        self.type = type
        self.icon = icon
        self.levels = levels
        self.buildCost = buildCost
        self.granted = granted
        self.upgradeRecipe = upgradeRecipe
        self.upgradeSilver = upgradeSilver
    }

    private enum CodingKeys: String, CodingKey {
        case type, icon, levels, buildCost, granted, upgradeRecipe, upgradeSilver
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type          = try c.decode(String.self, forKey: .type)
        icon          = try c.decode(String.self, forKey: .icon)
        levels        = try c.decodeIfPresent([PlotLevelDTO].self, forKey: .levels) ?? []
        buildCost     = try c.decodeIfPresent([MaterialCostDTO].self, forKey: .buildCost) ?? []
        granted       = try c.decodeIfPresent(Bool.self, forKey: .granted) ?? false
        upgradeRecipe = try c.decodeIfPresent([MaterialCostDTO].self, forKey: .upgradeRecipe) ?? []
        upgradeSilver = try c.decodeIfPresent([Int].self, forKey: .upgradeSilver)
    }

    /// True when the type yields anything at all.
    public var produces: Bool { !levels.isEmpty }
}

/// How a plot's price grows with the estate (2026-10-24, the owner's call): the
/// player's Nth plot — N counts the plot being built, so the first is 1 — costs
/// its type's `buildCost` times `multiplierByPlotNumber[N − 1]`, and the first
/// plot leaves out `firstPlotLeavesOut`: clay and iron, which a newcomer at
/// estate T2 has barely seen and has no mine to make.
public struct PlotBuildRuleDTO: Codable, Sendable, Equatable {
    /// Item ids the player's FIRST plot does not ask for — nor the first step up
    /// of any plot (2026-11-11).
    public let firstPlotLeavesOut: [String]
    /// Indexed by the plot's number − 1. Past the end the last entry holds, as
    /// `plotSlotsByTier` does; the validator makes the table cover every slot.
    public let multiplierByPlotNumber: [Int]

    public init(firstPlotLeavesOut: [String] = [], multiplierByPlotNumber: [Int] = [1]) {
        self.firstPlotLeavesOut = firstPlotLeavesOut
        self.multiplierByPlotNumber = multiplierByPlotNumber
    }

    private enum CodingKeys: String, CodingKey { case firstPlotLeavesOut, multiplierByPlotNumber }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        firstPlotLeavesOut     = try c.decode([String].self, forKey: .firstPlotLeavesOut)
        multiplierByPlotNumber = try c.decode([Int].self, forKey: .multiplierByPlotNumber)
    }
}

/// What a step up costs (2026-11-11, `spec-progression.md` §9.5): the step to
/// level L pays the type's recipe × `recipesByStep[L − 2]` and
/// `silverByStep[L − 2]` silver. The first step leaves out what the first plot
/// leaves out (`PlotBuildRuleDTO.firstPlotLeavesOut`). `PlotLevels.stepCost`
/// is the one reading.
public struct PlotUpgradeRuleDTO: Codable, Sendable, Equatable {
    /// Silver of each step — 50 · 200 · 450 · 800 · 1,250, the armour enchant's
    /// 50 × n² (the owner's pick, 2026-11-10).
    public let silverByStep: [Int]
    /// How many of the type's recipes each step costs — 2 · 4 · 6 · 8 · 10
    /// (the owner's «дорожчий рецепт», 2026-11-11).
    public let recipesByStep: [Int]

    public init(silverByStep: [Int] = [], recipesByStep: [Int] = []) {
        self.silverByStep = silverByStep
        self.recipesByStep = recipesByStep
    }

    private enum CodingKeys: String, CodingKey { case silverByStep, recipesByStep }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        silverByStep  = try c.decode([Int].self, forKey: .silverByStep)
        recipesByStep = try c.decode([Int].self, forKey: .recipesByStep)
    }
}

/// Top-level shape of `plots.json`.
public struct PlotFileDTO: Codable, Sendable {
    public let types: [PlotTypeDTO]
    /// How the price of the player's next plot is read off the recipes. Absent
    /// is a validator error rather than a default, for the same reason an empty
    /// `buildCost` is.
    public let build: PlotBuildRuleDTO?
    /// What a step up costs. Absent is a validator error while any type has a
    /// second level.
    public let upgrade: PlotUpgradeRuleDTO?
    /// Plot intervals a full takes, at every level of every type — 5, five hours
    /// at release pacing. A scalar the game cannot do without, so it decodes
    /// required.
    public let fillIntervals: Int

    public init(types: [PlotTypeDTO], build: PlotBuildRuleDTO? = nil, upgrade: PlotUpgradeRuleDTO? = nil,
                fillIntervals: Int = 5) {
        self.types = types
        self.build = build
        self.upgrade = upgrade
        self.fillIntervals = fillIntervals
    }

    private enum CodingKeys: String, CodingKey { case types, build, upgrade, fillIntervals }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        types         = try c.decode([PlotTypeDTO].self, forKey: .types)
        build         = try c.decodeIfPresent(PlotBuildRuleDTO.self, forKey: .build)
        upgrade       = try c.decodeIfPresent(PlotUpgradeRuleDTO.self, forKey: .upgrade)
        fillIntervals = try c.decode(Int.self, forKey: .fillIntervals)
    }
}
