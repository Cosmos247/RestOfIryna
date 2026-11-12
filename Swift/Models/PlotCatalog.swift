//
//  PlotCatalog.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.04.2026.
//
//  Façade over `content/data/plots.json` (Phase 3C — was a Swift dictionary and
//  an icon `switch`). Plot type identity, what each LEVEL yields (2026-11-11,
//  `spec-progression.md` §9), the step prices, the names and the UI icon all
//  come from the file, so a balance change is a JSON edit. The arithmetic of a
//  level is `PlotLevels` (ROIContent); this file only reads it for the game.
//
//  `PlotType` itself stays in Swift: its raw values are persisted in
//  `Plot.plotType`, so the enum is a database contract rather than content.
//
//  A full takes `fillIntervals` INTERVALS at every level, and the interval is
//  `tuning/time.json` → `gameTime.plotIntervalSeconds` divided by `time.scale`:
//  an hour at release pacing, a minute in the dev bundle. Phase 4b deleted the
//  `testMode` flag that used to pick between them — it was never one scale
//  anyway, since the same boolean also drove `PlotProductionService`'s sweep at
//  a different ratio.
//

import Foundation

public enum PlotType: String, CaseIterable, Sendable {
    case farm           = "farm"
    /// Stored as `forest` for DB compatibility; UI now reads "Lumberyard"
    /// (a saw mill / lumber-processing plot, not a wild forest). Same
    /// produced item (`mat.pine_lumber`) — only the lore framing changed.
    case forest         = "forest"
    case mine           = "mine"
    case coop           = "coop"
    /// The plot every estate starts with (2026-11-01, `spec-progression.md` §8):
    /// hazel bushes in slot 1 yielding forest nuts. `plots.json` marks it
    /// granted, so the player never chooses or builds it — ask that through
    /// `PlotCatalog.isGranted`, never by naming this case. Only copy that is
    /// about the hazel itself (the welcome's line) names it.
    case hazel          = "hazel"
    // `training_ground` was a fifth, non-producing type until 2026-09-27;
    // it is a building of the house now (`TrainingGroundCatalog`).
}

/// One stream of a plot at a level: what a full holds of one item.
public struct PlotStream: Sendable, Equatable {
    public let itemId: String
    /// What a FULL plot holds — the cap the stream stops growing at.
    public let capacity: Int

    public init(itemId: String, capacity: Int) {
        self.itemId = itemId
        self.capacity = capacity
    }
}

/// A plot type at one level (2026-11-11, `spec-progression.md` §9): what a full
/// holds, stream by stream, and how long a full takes. The first stream is the
/// plot's main one — the ready push waits on it and the list row leads with it;
/// the mine's ore is a second stream growing on the same clock.
public struct PlotTuning: Sendable {
    public let level: Int
    public let streams: [PlotStream]
    /// Seconds a full takes — the same at every level.
    public let fillSeconds: Double

    public init(level: Int, streams: [PlotStream], fillSeconds: Double) {
        self.level = level
        self.streams = streams
        self.fillSeconds = fillSeconds
    }

    /// The main stream. A tuning always has one: a level with no yield is a
    /// validator error, and `PlotCatalog.tuning` returns nil for it.
    public var primary: PlotStream { streams[0] }
}

public enum PlotCatalog {
    /// One plot interval in seconds at the live time scale — an hour at release
    /// pacing. A full takes `fillIntervals` of them.
    public static var intervalSeconds: Double {
        let content = Catalogs.current
        return content.tuningTime.gameTime.plotIntervalSeconds / content.timeScale
    }

    /// Seconds a full takes, at every level of every type: the content's
    /// `fillIntervals` at the live interval.
    public static var fillSeconds: Double {
        Double(Catalogs.current.plotFillIntervals) * intervalSeconds
    }

    /// The content row of a type — its levels, recipes and silver.
    public static func row(for type: PlotType) -> PlotTypeDTO? {
        Catalogs.current.plotRows[type]
    }

    /// A type at `tier` — the plot's LEVEL since 2026-11-11 (the column kept its
    /// name). A level past the top reads the top, below 1 reads level 1
    /// (`PlotLevels.row`). Nil for a type that grows nothing.
    public static func tuning(for type: PlotType, tier: Int = 1) -> PlotTuning? {
        guard let row = row(for: type), let level = PlotLevels.row(row, level: tier), !level.yield.isEmpty else {
            return nil
        }
        let clamped = min(max(tier, 1), PlotLevels.maxLevel(row))
        return PlotTuning(level: clamped,
                          streams: level.yield.map { PlotStream(itemId: $0.itemId, capacity: $0.quantity) },
                          fillSeconds: fillSeconds)
    }

    /// Lookup tuning by raw plot-type string (the value stored in `Plot.plotType`).
    public static func tuning(forRaw raw: String, tier: Int = 1) -> PlotTuning? {
        guard let type = PlotType(rawValue: raw) else { return nil }
        return tuning(for: type, tier: tier)
    }

    /// The top level of a type; 0 for a type that grows nothing.
    public static func maxLevel(for type: PlotType) -> Int {
        row(for: type).map(PlotLevels.maxLevel) ?? 0
    }

    /// What the step up to `level` costs — the one reading the step's card, the
    /// upgrade, the journal's note and the «✅» mark all ask (`PlotLevels.stepCost`).
    /// Nil below level 2, past the top, or without a rule.
    public static func stepCost(for type: PlotType, toLevel level: Int) -> PlotLevels.Step? {
        let content = Catalogs.current
        guard let row = content.plotRows[type] else { return nil }
        return PlotLevels.stepCost(row, toLevel: level, rule: content.plotUpgradeRule,
                                   leavesOutOnFirst: content.plotBuildRule.firstPlotLeavesOut)
    }

    // MARK: - The plot the estate grants (2026-11-01)

    /// True for the plot every estate starts with — `plots.json` →
    /// `"granted" : true`. Such a plot stands in `GrantedPlot.slotIndex`, is
    /// never offered by the picker or accepted by the claim, and never counts
    /// as a plot the player built.
    public static func isGranted(_ type: PlotType) -> Bool {
        Catalogs.current.plotGranted.contains(type)
    }

    /// The granted type, if the content has one. The validator allows at most
    /// one, since there is one slot for it.
    public static var grantedType: PlotType? {
        PlotType.allCases.first { isGranted($0) }
    }

    /// Raw values of every granted type — for a query that must leave them
    /// out (the King's `claim_plot`) and for `PlotBuildCost.nextPlotNumber`.
    public static var grantedRawValues: Set<String> {
        Set(PlotType.allCases.filter { isGranted($0) }.map(\.rawValue))
    }

    /// The types a player can build, in the enum's order — the picker's list.
    public static var buildableTypes: [PlotType] {
        PlotType.allCases.filter { !isGranted($0) }
    }

    /// How far back a RIPE plot's harvest clock is set: one full fill, the same
    /// at every level since 2026-11-11. Nil for a type that grows nothing.
    public static func secondsToFill(_ type: PlotType) -> TimeInterval? {
        tuning(for: type) == nil ? nil : fillSeconds
    }

    /// What the player's `plotNumber`-th plot of `type` costs to build
    /// (2026-10-24) — the number counts the plot being built, so the first is
    /// 1. `PlotService.buildCost` supplies the number; the arithmetic is
    /// `PlotBuildCost`, which `roi-content spec gates` prints.
    public static func buildCost(for type: PlotType, plotNumber: Int) -> [MaterialCostDTO] {
        let content = Catalogs.current
        return PlotBuildCost.inputs(recipe: content.plotBuildRecipes[type] ?? [], plotNumber: plotNumber,
                                    rule: content.plotBuildRule)
    }

    /// UI icon per type. Tied to the type, not the tier — visual continuity
    /// across upgrades. The validator requires a row for every `PlotType`, so
    /// the fallback is unreachable on a bundle that installs.
    public static func icon(for type: PlotType) -> String {
        return Catalogs.current.plotIcons[type] ?? ""
    }

    /// Locale key for the plot type's display name — its LEVEL-1 name, which
    /// the picker and the build card show. Derived, not stored: a fixed
    /// convention with no overrides. The validator derives the same key.
    public static func nameKey(for type: PlotType) -> String {
        return "plot.type.\(type.rawValue).name"
    }

    /// The name a plot wears at `level` (2026-11-11): the slug of the nearest
    /// level at or below it that renames the plot (`plot.level.<slug>.name`),
    /// else the type's own. Every screen that names a BUILT plot asks this.
    public static func nameKey(for type: PlotType, level: Int) -> String {
        guard let row = row(for: type), let slug = PlotLevels.nameSlug(row, level: level) else {
            return nameKey(for: type)
        }
        return "plot.level.\(slug).name"
    }

    /// The gender of the name a plot wears at `level` — «Рудня заповнена»,
    /// «Хутір заповнений». uk only, like `genderKey(for:)`.
    public static func genderKey(for type: PlotType, level: Int) -> String {
        guard let row = row(for: type), let slug = PlotLevels.nameSlug(row, level: level) else {
            return genderKey(for: type)
        }
        return "plot.level.\(slug).gender"
    }

    /// Locale key for the plot type's lore blurb (shown in the type-picker
    /// when claiming a slot).
    public static func descriptionKey(for type: PlotType) -> String {
        return "plot.type.\(type.rawValue).desc"
    }

    /// Locale key for the grammatical gender of the plot's NAME — `m` · `f` ·
    /// `n` · `pl`, in `uk.json` only. Same rule as items: gender belongs to the
    /// WORD, not the thing («Шахта заповнена» but «Курник заповнений»), and
    /// English never asks. Derived like `nameKey`, and checked by the validator.
    public static func genderKey(for type: PlotType) -> String {
        return "plot.type.\(type.rawValue).gender"
    }
}
