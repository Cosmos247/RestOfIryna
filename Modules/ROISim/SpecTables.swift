//
//  SpecTables.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 31.08.2026.
//
//  The numbers a content specification quotes, emitted from the curves that
//  will generate the content itself.
//
//  Phase 9's rule is that the list gets signed off before it reaches JSON — and
//  a specification full of hand-typed numbers is a fourth transcription of the
//  same curves, rotting from the moment a coefficient moves. So the prose and
//  the design calls are written by a human, and every table is printed by the
//  code that owns the maths: `ProgressionMath` for the XP ladder and the stat
//  line, `EnemyGenerator` for what an archetype asks for at a level,
//  `BudgetMath` for what an item of a slot and rarity may spend.
//
//  This is also the seed of Phase 10's generator. The spec is what the
//  generator will emit, one step earlier and in a format a person can argue
//  with.
//

import Foundation
import ROIContent

public enum SpecTables {

    // MARK: - Progression

    /// The XP ladder, the Vigor pool and each class's stat line.
    ///
    /// Every level from 1 to 15 (the band Phase 10 authors in full) and then
    /// every fifth to the cap, because past 15 the interesting thing is the
    /// shape rather than the row.
    public static func progression(content: GameContent) -> String {
        guard let tuning = content.tuning else { return "" }
        let p = tuning.progression
        var out: [String] = []

        let total = ProgressionMath.totalXP(toReach: p.maxLevel, curve: p.xpCurve,
                                            maxLevel: p.maxLevel)
        out.append("| L | XP to next | cumulative | % of the climb | max Vigor | warrior HP/ATK/DEF | archer HP/ATK/DEF | mage HP/ATK/DEF |")
        out.append("|---|---|---|---|---|---|---|---|")

        var cumulative = 0
        for level in 1...p.maxLevel {
            let next = ProgressionMath.xpRequiredToReach(level + 1, curve: p.xpCurve,
                                                        maxLevel: p.maxLevel)
            let toNext = next == Int.max ? 0 : next
            let shown = level <= 15 || level % 5 == 0 || level == p.maxLevel
            if shown {
                var cells: [String] = []
                for cls in ["warrior", "archer", "mage"] {
                    guard let start = p.classes.first(where: { $0.characterClass == cls }) else {
                        cells.append("—"); continue
                    }
                    let s = ProgressionMath.baseStats(start: start, growth: p.statGrowth, level: level)
                    cells.append("\(s.maxHp)/\(s.attack)/\(s.defense)")
                }
                let share = total > 0 ? Double(cumulative) / Double(total) * 100 : 0
                out.append("| \(level) | \(toNext == 0 ? "—" : format(toNext)) | \(format(cumulative)) | "
                           + String(format: "%.1f%%", share)
                           + " | \(ProgressionMath.maxVigor(at: level, pool: p.vigorPool)) | "
                           + cells.joined(separator: " | ") + " |")
            }
            cumulative += toNext
        }
        out.append("")
        out.append("Total to the cap: **\(format(total)) XP**.")
        return out.joined(separator: "\n")
    }

    /// Every gate that decides what a level unlocks.
    public static func gates(content: GameContent) -> String {
        guard let tuning = content.tuning else { return "" }
        var out: [String] = []

        out.append("**Techniques** (`tuning/combat.json` → `techniques`)")
        out.append("")
        out.append("| technique | unlocks at | second use at |")
        out.append("|---|---|---|")
        for row in tuning.combat.techniques {
            out.append("| `\(row.kind)` | \(row.requiredLevel) | \(row.secondUseAtLevel) |")
        }
        out.append("")

        // The Training Ground (2026-09-27): each technique is bought as a level
        // of a house room, from estate T4; the player-level floor is the
        // technique's own row above, read rather than restated.
        if !content.trainingGroundLevels.isEmpty {
            let floors = Dictionary(tuning.combat.techniques.map { ($0.kind, $0.requiredLevel) },
                                    uniquingKeysWith: { first, _ in first })
            out.append("**Training Ground** (`training_ground.json`) — a room of the house, one technique per level")
            out.append("")
            out.append("| level | teaches | player level | silver | materials |")
            out.append("|---|---|---|---|---|")
            for row in content.trainingGroundLevels {
                let materials = row.inputs.map { "\($0.quantity)× `\($0.itemId)`" }.joined(separator: " ")
                let floor = floors[row.technique].map(String.init) ?? "?"
                out.append("| \(row.level) | `\(row.technique)` | \(floor) | \(row.silverCost) | \(materials) |")
            }
            out.append("")
        }

        out.append("**Estate** (`estate_upgrades.json`) — the plot slots are the daily Vigor budget;")
        out.append("the creatures column is the forest's HP and ATK at that tier (`tuning/combat.json`")
        out.append("→ `estateScaling`, `spec-bestiary.md` §11)")
        out.append("")
        out.append("| tier | player level | plot slots | warehouse cap | creatures |")
        out.append("|---|---|---|---|---|")
        let caps = tuning.progression.warehouseCapByEstateLevel
        let slots = content.estateUpgrades.plotSlotsByTier
        for tier in 1...content.estateUpgrades.maxTier {
            let gate = content.estateUpgrades.progression.first { $0.toTier == tier }?.requiredPlayerLevel
            let slot = tier - 1 < slots.count ? slots[tier - 1] : (slots.last ?? 0)
            let cap = tier - 1 < caps.count ? caps[tier - 1] : (caps.last ?? 0)
            let creatures = CombatMath.estateScale(tier: tier, spec: tuning.combat.estateScaling)
            out.append("| T\(tier) | \(gate.map(String.init) ?? "start") | \(slot) | \(cap) | "
                       + String(format: "×%g", creatures) + " |")
        }
        // Whose slot 1 is (2026-11-01, `spec-progression.md` §8): the column
        // above counts it, and what it yields is printed here so the owner's
        // numbers are the file's, not typed into the spec.
        for row in content.plots?.types ?? [] where row.granted {
            guard let first = row.levels.first, let plots = content.plots else { continue }
            let seconds = tuning.time.gameTime.plotIntervalSeconds / tuning.time.scale * Double(plots.fillIntervals)
            let fill = seconds.truncatingRemainder(dividingBy: 3600) == 0
                ? "\(Int(seconds / 3600)) hours" : String(format: "%gs", seconds)
            let yields = first.yield.map { "\($0.quantity) `\($0.itemId)`" }.joined(separator: " + ")
            out.append("")
            out.append("Slot 1 is granted at every tier: `\(row.type)` yields \(yields) a full (\(fill)) at level 1 — "
                       + "never built, never counted as a plot the player built, planted ripe when the estate is named")
        }
        out.append("")

        out.append("**Bag** (`bags.json`) — gated on the ESTATE, not the player level")
        out.append("")
        out.append("| tier | estate level | slots |")
        out.append("|---|---|---|")
        for (index, capacity) in content.bags.capacities.enumerated() {
            let tier = index + 1
            let gate = content.bags.progression.first { $0.toTier == tier }?.requiredEstateLevel
            out.append("| T\(tier) | \(gate.map { "T\($0)" } ?? "start") | \(capacity) |")
        }

        // Last, so the estate excerpt `spec-bestiary.md` §11.2 quotes stays one
        // contiguous run of this output.
        let ladders = content.weaponLaddersByItemId.sorted { $0.key < $1.key }
        if let longest = ladders.map({ $0.value.tiers.count }).max(), longest > 0 {
            out.append("")
            out.append("**Weapon** (`weapon_upgrades.json`) — gated on the PLAYER level (`spec-items.md` §9);")
            out.append("the first reforge is the Master's lesson, the rest the workshop's")
            out.append("")
            out.append("| tier | player level | where | " + ladders.map { "`\($0.key)` ⚔️/💥/🎯" }.joined(separator: " | ")
                       + " | durability |")
            out.append("|---|---|---|" + ladders.map { _ in "---|" }.joined() + "---|")
            for tier in 1...longest {
                let gate = ladders.compactMap { $0.value.tiers.first { $0.tier == tier }?.requiredPlayerLevel }.max()
                let place = tier == 1 ? "starter" : (tier == 2 ? "the Master's lesson" : "workshop")
                let cells = ladders.map { pair -> String in
                    guard let s = pair.value.tiers.first(where: { $0.tier == tier })?.stats else { return "—" }
                    return "\(s.attack) / \(s.crit) / \(s.accuracy)"
                }
                let durability = tier - 1 < content.weaponDurabilityByTier.count ? "\(content.weaponDurabilityByTier[tier - 1])" : "—"
                out.append("| t\(tier) | \(gate.map(String.init) ?? "—") | \(place) | " + cells.joined(separator: " | ")
                           + " | \(durability) |")
            }
        }

        // The armour's ladder (2026-10-06): the Master's enchant, printed after
        // the weapon so every earlier excerpt stays one contiguous run. It is
        // the one ladder here with NO gate — its price is what holds it back.
        out.append(contentsOf: armourLadder(content: content))
        // What a plot costs to build (2026-10-24), last for the same reason.
        out.append(contentsOf: plotCosts(content: content))
        return out.joined(separator: "\n")
    }

    /// The price of every plot a player can own, by type, through
    /// `PlotBuildCost` — the reading the build card and the claim use, so the
    /// table is the game's arithmetic rather than a typed copy of it.
    private static func plotCosts(content: GameContent) -> [String] {
        guard let plots = content.plots, let rule = plots.build else { return [] }
        // The plots a player BUILDS: a granted plot (2026-11-01) is never priced,
        // and its slot is one of those `plotSlotsByTier` counts.
        let buildable = plots.buildableTypes
        let ownable = (content.estateUpgrades.plotSlotsByTier.max() ?? 0) - plots.grantedTypes.count
        guard ownable > 0 else { return [] }
        let icons = Dictionary(content.items.map { ($0.id, $0.icon) }, uniquingKeysWith: { first, _ in first })
        func cell(_ inputs: [MaterialCostDTO]) -> String {
            inputs.map { cost in icons[cost.itemId].flatMap { $0 }.map { "\(cost.quantity)\($0)" }
                         ?? "\(cost.quantity)× `\(cost.itemId)`" }.joined(separator: " ")
        }
        var out: [String] = [""]
        let leftOut = rule.firstPlotLeavesOut.map { "`\($0)`" }.joined(separator: " ")
        let granted = plots.grantedTypes.map { "`\($0)`" }.joined(separator: " ")
        out.append("**Plots** (`plots.json`) — the player's Nth plot costs its type's recipe × N's multiplier;")
        out.append("the first plot leaves out \(leftOut.isEmpty ? "nothing" : leftOut)"
                   + (granted.isEmpty ? "" : "; \(granted) is granted, never built, and N never counts it"))
        out.append("")
        out.append("| plot | × | " + buildable.map { "`\($0.type)`" }.joined(separator: " | ") + " |")
        out.append("|---|---|" + buildable.map { _ in "---|" }.joined())
        let table = rule.multiplierByPlotNumber
        for number in 1...ownable {
            let multiplier = number - 1 < table.count ? table[number - 1] : (table.last ?? 1)
            let cells = buildable.map { row in
                cell(PlotBuildCost.inputs(recipe: row.buildCost, plotNumber: number, rule: rule))
            }
            out.append("| \(number) | \(multiplier) | " + cells.joined(separator: " | ") + " |")
        }
        // The icons, named once: the cells use them to stay readable.
        var named: [String] = []
        for row in buildable {
            for cost in row.buildCost where !named.contains(cost.itemId) { named.append(cost.itemId) }
        }
        out.append("")
        out.append(named.map { id in icons[id].flatMap { $0 }.map { "\($0) `\(id)`" } ?? "`\(id)`" }
            .joined(separator: " · "))
        return out
    }

    /// The Master's enchant as a ladder: for each level the item level it
    /// budgets a piece at, what that is as a multiple of a level-1 piece's own
    /// stats, its price, and every armour piece's stat line there.
    ///
    /// The stat lines come through `EnchantLadderRules.scale` and the same
    /// per-stat rounding `EquipmentService` uses, so the table is the game's
    /// arithmetic and cannot be a typed copy of it.
    private static func armourLadder(content: GameContent) -> [String] {
        guard let master = content.master, let curve = content.budget else { return [] }
        let steps = master.enchantSteps.sorted { $0.level < $1.level }
        let armour = content.items.filter {
            $0.slot.flatMap(EquipmentSlot.init(rawValue:))?.isArmor == true && $0.gearStats != nil
        }
        guard !steps.isEmpty, !armour.isEmpty else { return [] }

        func line(_ s: GearStatsDTO) -> String { "\(s.defense) / \(s.hp) / \(s.crit) / \(s.dodge)" }
        func lifted(_ item: ItemDTO, to itemLevel: Int?) -> GearStatsDTO {
            guard let stats = item.gearStats else { return GearStatsDTO() }
            guard let itemLevel else { return stats }
            return stats.scaled(by: EnchantLadderRules.scale(
                fromItemLevel: item.itemLevel ?? 1, toItemLevel: itemLevel,
                growthShare: master.enchantGrowthShare, curve: curve))
        }
        func row(_ label: String, itemLevel: Int?, lift: String, price: String, set: String) -> String {
            let pieces = armour.map { lifted($0, to: itemLevel) }
            let total = pieces.reduce(GearStatsDTO()) { $0.adding($1) }
            return "| \(label) | \(itemLevel.map(String.init) ?? "own") | \(lift) | \(price) | \(set) | "
                + pieces.map(line).joined(separator: " | ") + " | \(line(total)) |"
        }

        var out: [String] = [""]
        out.append("**Armour** (`master.json` → `enchantSteps`) — the Master's enchant; NO level gate, the price")
        out.append(String(format: "is what holds a level back (`spec-items.md` §11). A level budgets the piece at an item level, at %.0f%%",
                          master.enchantGrowthShare * 100))
        out.append("of the curve's growth; `set so far` is the silver all the armour pieces cost up to that level")
        out.append("")
        out.append("| enchant | item level | × own stats | price a piece | set so far | "
                   + armour.map { "`\($0.id)` 🛡/❤️/💥/💨" }.joined(separator: " | ") + " | all pieces |")
        out.append("|---|---|---|---|---|" + armour.map { _ in "---|" }.joined() + "---|")
        out.append(row("+0", itemLevel: nil, lift: "×1", price: "—", set: "—"))
        var paid = 0
        for step in steps {
            let scale = EnchantLadderRules.scale(fromItemLevel: 1, toItemLevel: step.itemLevel,
                                                 growthShare: master.enchantGrowthShare, curve: curve)
            paid += step.silver * armour.count
            out.append(row("+\(step.level)", itemLevel: step.itemLevel,
                           lift: String(format: "×%g", scale.factor),
                           price: "\(step.silver) 🪙 + \(step.materialQty)× `\(step.materialId)`",
                           set: "\(paid) 🪙"))
        }
        return out
    }

    // MARK: - Bestiary

    /// What each archetype asks for at each level, solved by the generator that
    /// will emit the roster in Phase 10.
    ///
    /// These are the numbers a named creature inherits: authoring one is
    /// choosing its level and archetype, not typing its HP.
    // MARK: - The King's decree chain

    /// `spec king` — the whole chain in walk order, plus what it pays.
    ///
    /// Prints ids, not names: a generated table cannot quote a localized
    /// string without the spec drifting the moment the copy is edited, and the
    /// house rule is that the tables are printed and the prose beside them is
    /// not. The Vigor column carries its share of the pool at the decree's own
    /// level, because that share is the thing the reward has to respect — a
    /// flat number means something different at level 1 and level 25.
    /// `events.json` (2026-10-29): each holiday's window and its manor — the
    /// creatures' lines by level, as `EventMath.line` solves them, and the
    /// blood a kill pays by depth. `content/spec/event-veles-night.md` quotes it.
    /// `only`: one holiday's tables (`--event <id>`), so each holiday's spec
    /// quotes its own and a new holiday moves no older spec's block.
    public static func events(content: GameContent, only: String? = nil) -> String {
        guard let tuning = content.tuning, let budget = content.budget else { return "" }
        var out: [String] = []
        for event in content.events where only == nil || event.id == only {
            // A holiday without a manor (2026-12-03) prints its window and its cub.
            guard let entranceKm = event.entranceKm else {
                out.append("**\(event.id)** — opens \(event.opensAt) · closes \(event.endsAt) · no manor")
                out.append("")
                if let cub = event.cub { out += cubTables(cub, event: event, tuning: tuning) }
                out += partTwoTables(event)
                continue
            }
            out.append("**\(event.id)** — prelude \(event.preludeAt) · pictures from \(event.artFrom ?? event.preludeAt) · opens \(event.opensAt) · closes \(event.endsAt) · the manor at km \(entranceKm) · a depth-d creature is level max(1, player \(event.creatureLevelOffset >= 0 ? "+" : "−") \(abs(event.creatureLevelOffset)) + d)")
            out.append("")
            out.append("| level | " + event.creatures.map { "\($0.icon) \($0.id) (`\($0.archetype)` ×\(format($0.hpScale)) HP, ×\(format($0.attackScale)) ATK)" }.joined(separator: " | ") + " |")
            out.append("|---|" + event.creatures.map { _ in "---|" }.joined())
            for level in [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 25, 30, 40] where level <= tuning.progression.maxLevel {
                let cells = event.creatures.map { creature -> String in
                    guard let line = EventMath.line(of: creature, level: level, archetypes: content.enemyArchetypes,
                                                    tuning: tuning, budget: budget, rarities: content.rarities)
                    else { return "—" }
                    return "❤️\(line.maxHP) · АТК \(line.attack) · ЗАХ \(line.defense) · крит \(line.crit) · ухил. \(line.dodge)"
                }
                out.append("| \(level) | " + cells.joined(separator: " | ") + " |")
            }
            out.append("")
            out.append("| depth | " + event.creatures.map { "\($0.icon) 🩸 (÷\($0.bloodDivisor), ⌈⌉) · \($0.xpReward) XP" }.joined(separator: " | ") + " |")
            out.append("|---|" + event.creatures.map { _ in "---|" }.joined())
            for depth in 1...12 {
                out.append("| \(depth) | " + event.creatures.map { "\(EventMath.blood(depth: depth, divisor: $0.bloodDivisor))" }.joined(separator: " | ") + " |")
            }
            out.append("")
            // The finds (2026-10-30): drawn before the creatures on a step
            // deeper, standing at that depth in a creature's place.
            if !event.findList.isEmpty {
                out.append("| find (in a creature's place) | chance a step | ❤️ back, of the maximum | 🍖 back, of the pool |")
                out.append("|---|---|---|---|")
                for find in event.findList {
                    out.append("| \(find.icon) \(find.id) | \(percent(find.chance)) | \(percent(find.hpShare)) | \(percent(find.vigorShare)) |")
                }
                out.append("")
            }
            // The prizes (2026-11-01): collected at the palace after the close,
            // by the board's place with ties sharing it.
            if let rewards = event.rewards {
                let items = rewards.everyone.map { "\($0.count)× `\($0.itemId)`" }.joined(separator: ", ")
                out.append("| place | 🟡 zlatnyks | 🪙 silver | to every flask with blood |")
                out.append("|---|---|---|---|")
                for row in rewards.places {
                    out.append("| \(row.place) | \(row.zlatnyks == 0 ? "—" : String(row.zlatnyks)) | \(row.silver == 0 ? "—" : String(row.silver)) | \(items) |")
                }
                out.append("| \(rewards.places.count + 1) and below | — | — | \(items) |")
                out.append("")
            }
            if let cub = event.cub { out += cubTables(cub, event: event, tuning: tuning) }
        }
        return out.joined(separator: "\n")
    }

    /// The carolers and the deer (2026-12-03, `event-christmas-2026-part2.md`):
    /// their numbers as the data holds them.
    static func partTwoTables(_ event: EventDTO) -> [String] {
        var out: [String] = []
        if let c = event.carols {
            let bowl = c.bowlInputs.map { "\($0.count)× `\($0.itemId)`" }.joined(separator: " + ")
            out.append("**The carols** — from \(c.startsAt). A window: \(bowl) → \(c.bowlPortions) × `\(c.kutiaItemId)`; it takes \(c.windowDailyCarols) carols a game day, a caroler makes \(c.carolerDailyCarols). The road takes \(c.roadSeconds) s each way, on any mount. A carol lifts a plot \(format(c.bonusHours)) h of its production above capacity and pays \(c.hostLight) 🌟 to the host at once, \(c.carolerLight) 🌟 + 1 kutia to the caroler at the carol too.")
            out.append("")
        }
        if let d = event.deer {
            out.append("**The deer** — from \(d.startsAt). Met without a fight, never on the game day's first active walk, then on \(percent(d.walkChance)) of walks (\(percent(DeerMath.walkChance(leftToday: true, deer: d))) once left standing that day). A day's km: \(d.minKm) … max(\(d.minTopKm), the deepest km banked)\(d.maxTopKm.map { ", at most \($0)" } ?? ""); one left standing stays out on its km until 12:00. Tracks, on the walks it is out on, under \(percent(d.trackChance)) of the steps without a fight while it is ahead: far beyond \(d.farBeyond) km, near 2–\(d.farBeyond), close at 1. A bow: \(d.bowLight) 🌟. A shot: `\(d.antlerItemId)`, which the stranger of the winter sled buys for \(d.antlerPrice) 🪙.")
            out.append("")
        }
        return out
    }

    /// The wolf cub (2026-12-03, `event-christmas-2026.md` §5): where it is
    /// found, each find day's schedule (`CubMath.schedule`, the bot's own), and
    /// the care of a cub found on the first day and fed daily.
    static func cubTables(_ cub: EventCubDTO, event: EventDTO, tuning: TuningBundleDTO) -> [String] {
        var out: [String] = []
        let real = tuning.time.realTime
        guard let opens = EventClock.date(event.opensAt), let ends = EventClock.date(event.endsAt),
              let window = GameDayIndex.window(opens: opens, ends: ends, rolloverHour: real.dayRolloverHour,
                                               timeZoneId: real.dayTimeZoneId)
        else { return ["the cub: the holiday's window does not read"] }
        let out5 = 1 - pow(1 - cub.findChance, Double(cub.maxKm - cub.minKm + 1))
        out.append("**The cub** — found on km \(cub.minKm)–\(cub.maxKm) of an active walk, \(percent(cub.findChance)) a step, guaranteed on the step that lands on km \(cub.minKm) heading home. A walk to km \(cub.maxKm) or deeper meets it going out in \(Int((out5 * 100).rounded()))% of walks. A line under a step: \(percent(cub.stepLineChance)). The holiday's game days: \(window.days), from \(window.first).")
        out.append("")
        out.append("| found | days left | stage on finding | puppy | teen | young wolf |")
        out.append("|---|---|---|---|---|---|")
        for found in 0..<window.days {
            let plan = CubMath.schedule(foundDay: found, windowDays: window.days, fullStarts: cub.stageStarts)
            let cells = [CubStage.pup, .teen, .wolf].map { stage -> String in
                guard let day = plan.starts[stage.rawValue] else { return "—" }
                return day == found ? "found" : GameDayIndex.label(window.first, plus: day)
            }
            out.append("| \(GameDayIndex.label(window.first, plus: found)) | \(window.days - found) | \(plan.firstStage.key) | " + cells.joined(separator: " | ") + " |")
        }
        out.append("")
        let full = CubMath.schedule(foundDay: 0, windowDays: window.days, fullStarts: cub.stageStarts)
        let meat = (0..<window.days).reduce(0) { $0 + cub.portion(full.stage(onDay: $1)) }
        let portions = CubStage.allCases.map { "\($0.key) \(cub.portion($0))" }.joined(separator: " · ")
        out.append("**Care** — a feeding takes `\(cub.itemId)`: \(portions); a feeding and a stroke a game day, 1 🤍 each. Found on day 0 and cared for daily: \(window.days * 2) 🤍 for \(meat) of `\(cub.itemId)`.")
        out.append("")
        if let share = cub.chaseXpShare {
            out.append("**The chase-off** — from the teen stage, once a walk: the beast runs and pays \(percent(share)) of its kill's XP, nothing else.")
            out.append("")
        }
        return out
    }

    /// 0.1 → «10%», 0.125 → «12.5%».
    private static func percent(_ share: Double) -> String {
        format(share * 100) + "%"
    }

    /// The fortune teller's tinctures (`content/spec/spec-tinctures.md`), in the
    /// order her list shows them.
    public static func tinctures(content: GameContent) -> String {
        var out = ["| recipe | makes | inputs | brew 🪙 | effect |", "|---|---|---|---|---|"]
        for recipe in content.recipes where recipe.category == "tincture" {
            let inputs = recipe.inputs.map { "\($0.quantity)× `\($0.itemId)`" }.joined(separator: " + ")
            let effects = (content.itemsById[recipe.output.itemId]?.effects ?? []).map { effect -> String in
                switch effect.kind {
                case .restoreVigor:        return "+\(effect.amount) Vigor"
                case .restoreHP:           return "+\(effect.amount) HP"
                case .restoreVigorPercent: return "+\(effect.amount)% of the Vigor pool"
                case .restoreHPPercent:    return "+\(effect.amount)% of max HP"
                case .sleepWard:           return "the next death leaves the bag"
                case .vigorThrift:         return "a \(effect.amount)% chance to spend no Vigor for \((effect.seconds ?? 0) / 60) min"
                }
            }.joined(separator: " · ")
            out.append("| `\(recipe.id)` | `\(recipe.output.itemId)` | \(inputs) | \(recipe.silverFee ?? 0) | \(effects) |")
        }
        // What she buys (2026-12-23, `spec-teller-buys.md` §2).
        if let buys = content.fortune?.buys, !buys.isEmpty {
            out += ["", "| she buys | a unit 🪙 |", "|---|---|"]
            out += buys.map { "| \(content.itemsById[$0.itemId]?.icon ?? "") `\($0.itemId)` | \($0.silver) |" }
        }
        return out.joined(separator: "\n")
    }

    /// A plot's levels (2026-11-11, `spec-progression.md` §9): what a full holds
    /// at each level of each type, what each holds in silver at the trader's
    /// price, every step's price, and the furnace that turns the mine's ore into
    /// iron. Every cell comes through `PlotLevels`, the reading the card, the
    /// upgrade and the validator use.
    public static func plots(content: GameContent) -> String {
        guard let plots = content.plots else { return "" }
        let icons = Dictionary(content.items.map { ($0.id, $0.icon) }, uniquingKeysWith: { first, _ in first })
        let sell = Dictionary((content.trader?.listings ?? []).map {
            ($0.itemId, Double($0.sellPacketSilver) / Double(max(1, $0.sellPacketQty))) },
                              uniquingKeysWith: { first, _ in first })
        func label(_ itemId: String) -> String { icons[itemId].flatMap { $0 } ?? "`\(itemId)`" }
        func cell(_ costs: [MaterialCostDTO]) -> String {
            costs.map { "\($0.quantity)\(label($0.itemId))" }.joined(separator: " ")
        }
        let producing = plots.types.filter(\.produces)
        let top = producing.map(PlotLevels.maxLevel).max() ?? 0
        var out: [String] = []
        var named: [String] = []
        func name(_ itemId: String) { if !named.contains(itemId) { named.append(itemId) } }

        if let tuning = content.tuning {
            let hours = tuning.time.gameTime.plotIntervalSeconds / tuning.time.scale * Double(plots.fillIntervals) / 3600
            out.append(String(format: "**Plot levels** (`plots.json`) — what a full holds; a full takes %g h at every level.", hours))
        }
        out.append("In brackets, the silver a full fetches at the trader; a stream he does not deal in counts nothing.")
        out.append("")
        out.append("| level | " + producing.map { "`\($0.type)`" }.joined(separator: " | ") + " |")
        out.append("|---|" + producing.map { _ in "---|" }.joined())
        for level in 1...max(1, top) {
            let cells = producing.map { row -> String in
                guard level <= PlotLevels.maxLevel(row), let rowLevel = PlotLevels.row(row, level: level) else { return "—" }
                rowLevel.yield.forEach { name($0.itemId) }
                let silver = rowLevel.yield.reduce(0.0) { $0 + (sell[$1.itemId] ?? 0) * Double($1.quantity) }
                let slug = PlotLevels.nameSlug(row, level: level)
                let title = slug.map { " *\($0)*" } ?? ""
                return rowLevel.yield.map { "\($0.quantity)\(label($0.itemId))" }.joined(separator: " + ")
                    + String(format: " (%.0f)", silver) + title
            }
            out.append("| \(level) | " + cells.joined(separator: " | ") + " |")
        }

        if let rule = plots.upgrade {
            out.append("")
            out.append("**A step up** — the type's recipe × the step's count, the first step leaving out "
                       + (plots.build?.firstPlotLeavesOut.map { "`\($0)`" }.joined(separator: " ") ?? "nothing")
                       + ", plus the step's silver")
            out.append("")
            out.append("| step | " + producing.map { "`\($0.type)`" }.joined(separator: " | ") + " |")
            out.append("|---|" + producing.map { _ in "---|" }.joined())
            var totals: [String: [String: Int]] = [:]
            var silverTotals: [String: Int] = [:]
            for level in 2...max(2, top) {
                let cells = producing.map { row -> String in
                    guard let step = plots.stepCost(for: row.type, toLevel: level) else { return "—" }
                    step.inputs.forEach { name($0.itemId); totals[row.type, default: [:]][$0.itemId, default: 0] += $0.quantity }
                    silverTotals[row.type, default: 0] += step.silver
                    return cell(step.inputs) + " + \(step.silver)🪙"
                }
                out.append("| \(level - 1) → \(level) | " + cells.joined(separator: " | ") + " |")
            }
            let totalCells = producing.map { row -> String in
                let order = (row.upgradeRecipe.isEmpty ? row.buildCost : row.upgradeRecipe).map(\.itemId)
                let costs = order.compactMap { id in totals[row.type]?[id].map { MaterialCostDTO(itemId: id, quantity: $0) } }
                return cell(costs) + " + \(silverTotals[row.type] ?? 0)🪙"
            }
            out.append("| total | " + totalCells.joined(separator: " | ") + " |")
            out.append("")
            let recipes = rule.recipesByStep.map(String.init).joined(separator: " · ")
            let silver = rule.silverByStep.map(String.init).joined(separator: " · ")
            var own: [String] = []
            for row in producing {
                guard let table = row.upgradeSilver else { continue }
                let steps = table.map(String.init).joined(separator: " · ")
                own.append(" (`\(row.type)`: \(steps))")
            }
            out.append("Recipes a step: \(recipes); silver a step: \(silver)" + own.joined())
        }

        let furnace = content.recipes.filter { $0.category == "furnace" }
        if !furnace.isEmpty {
            out.append("")
            for recipe in furnace {
                recipe.inputs.forEach { name($0.itemId) }
                name(recipe.output.itemId)
                out.append("**The furnace** (`\(recipe.id)`): "
                           + recipe.inputs.map { "\($0.quantity)\(label($0.itemId))" }.joined(separator: " + ")
                           + " → \(recipe.output.quantity)\(label(recipe.output.itemId))")
            }
        }
        out.append("")
        out.append(named.map { id in icons[id].flatMap { $0 }.map { "\($0) `\(id)`" } ?? "`\(id)`" }
            .joined(separator: " · "))
        return out.joined(separator: "\n")
    }

    /// The wagon the stable hires out (`stable.json`, `spec-wagon.md` §2): each
    /// length with its price per hour and per minute, so the owner's rule — the
    /// longest is the cheapest per minute — reads off the table, and the
    /// capacity beside the largest bag it must beat.
    public static func wagon(content: GameContent) -> String {
        guard let wagon = content.wagon else { return "" }
        let largestBag = content.bags.capacities.max() ?? 0
        var out = hireTable(wagon.lengths)
        out.append("")
        out.append("Capacity **\(wagon.capacity)** places for anything the warehouse takes; the largest bag holds \(largestBag).")
        if let road = content.tuning?.time.gameTime.travelMinutes {
            out.append("A crossing with the wagon: **\(wagon.travelMinutes) min** (\(road) min without it).")
        }
        // The Brychka (2026-12-17, `spec-brychka.md`): the same wagon, hired
        // for zlatnyks, its crossing against the Rysak's and the road's.
        if let brychka = content.brychka {
            out.append("")
            out.append("**The Brychka** — the same wagon, hired for zlatnyks in the Chancellery")
            out.append("")
            out.append("| length | minutes | zlatnyks | per day |")
            out.append("|---|---|---|---|")
            for length in brychka.lengths {
                out.append(String(format: "| %@ | %d | %d | %.2f |", lengthLabel(length.minutes), length.minutes,
                                  length.zlatnyks, Double(length.zlatnyks) / (Double(length.minutes) / 1440)))
            }
            out.append("")
            var crossing = "A crossing with the Brychka: **\(brychka.travelSeconds) s**"
            if let horse = content.horse { crossing += " (the Rysak \(horse.travelSeconds) s" }
            if let road = content.tuning?.time.gameTime.travelMinutes { crossing += ", the road \(road * 60) s" }
            if let wagon = content.wagon { crossing += ", the plain wagon \(wagon.travelMinutes * 60) s" }
            out.append(crossing + ").")
        }
        return out.joined(separator: "\n")
    }

    /// Winter in the forest (`spec-winter-forest.md`): the window, the walk's
    /// table with the two meetings' share taken from the finds, the fire's
    /// roast and the carter's pay by level.
    public static func winter(content: GameContent) -> String {
        guard let tuning = content.tuning, let winter = tuning.exploration.winter else { return "" }
        let exploration = tuning.exploration
        let fire = winter.campfire, sled = winter.sled
        var out: [String] = []
        out.append("**The window**: \(winter.from) → \(winter.to), \(tuning.time.realTime.dayTimeZoneId), every year (the end is the first day after winter).")
        out.append("")
        out.append("| visits at the km | finds, other seasons | finds, winter | 🔥 fire | 🛷 sled |")
        out.append("|---|---|---|---|---|")
        for row in exploration.weightTiers {
            out.append("| \(row.priorVisits) | \(row.loot) | \(row.loot - fire.weight - sled.weight) | \(fire.weight) | \(sled.weight) |")
        }
        out.append("")
        let steps = 50
        out.append(String(format: "Out of %d; once a meeting has come its share goes back to the finds. In a walk of %d steps the fire comes in %.1f%% of walks, the sled in %.1f%%. The 🏕 run's rows keep their finds.",
                          exploration.eventWeightTotal, steps,
                          100 * WinterMath.chancePerWalk(weight: fire.weight, total: exploration.eventWeightTotal, steps: steps),
                          100 * WinterMath.chancePerWalk(weight: sled.weight, total: exploration.eventWeightTotal, steps: steps)))
        out.append("")
        let roasts = fire.roasts.map { roast in
            (roast, content.itemsById[roast.output]?.effects
                .filter { $0.kind == .restoreVigor }.map(\.amount).reduce(0, +) ?? 0)
        }
        out.append("**The fire** roasts up to \(fire.roastMax) units of everything together: "
            + roasts.map { "`\($0.0.input)` → `\($0.0.output)` (+\($0.1) 🍖)" }.joined(separator: ", ")
            + ". Up to +\((roasts.map { $0.1 }.max() ?? 0) * fire.roastMax) 🍖.")
        out.append("")
        let pool = tuning.progression.vigorPool
        let rewards = tuning.economy.questRewards
        let share = WinterMath.paidShare(sled)
        let purse = sled.emptyPurseOneIn > 0 ? "empty in one help of \(sled.emptyPurseOneIn)" : "never empty"
        out.append("**The sled**: a help costs 🍖 \(sled.vigorCost); the purse is \(purse).")
        out.append("")
        out.append("| level | pay | on average a help |")
        out.append("|---|---|---|")
        for level in [1, 10, 20, 40] {
            let pay = WinterMath.sledPay(level: level, sled: sled, silverPerLevel: rewards.silverPerLevel,
                                         xpExponent: rewards.xpExponent, pool: pool)
            out.append(String(format: "| %d | %d | %.1f |", level, pay, Double(pay) * share))
        }
        return out.joined(separator: "\n")
    }

    /// The Rysak the stable hires out (`stable.json`, `spec-horse.md` §2): the
    /// same table as the wagon's, and its crossing beside the road's.
    public static func horse(content: GameContent) -> String {
        guard let horse = content.horse else { return "" }
        var out = hireTable(horse.lengths)
        out.append("")
        var crossing = "A crossing on the Rysak: **\(horse.travelSeconds) s**"
        if let road = content.tuning?.time.gameTime.travelMinutes { crossing += " (\(road * 60) s without it)" }
        if let wagon = content.wagon { crossing += "; with the wagon it stays \(wagon.travelMinutes * 60) s" }
        out.append(crossing + ".")
        // The Skakun (2026-12-17, `spec-skakun.md`): the same horse, hired for
        // zlatnyks, each length beside the Brychka's of the same length — the
        // owner's «дешевше ніж бричка», which the validator holds.
        if let skakun = content.skakun {
            out.append("")
            out.append("**The Skakun** — the same horse, hired for zlatnyks in the Chancellery")
            out.append("")
            out.append("| length | minutes | zlatnyks | per day | the Brychka |")
            out.append("|---|---|---|---|---|")
            for length in skakun.lengths {
                let brychka = content.brychka?.lengths.first { $0.minutes == length.minutes }.map { "\($0.zlatnyks)" } ?? "—"
                out.append(String(format: "| %@ | %d | %d | %.2f | %@ |", lengthLabel(length.minutes), length.minutes,
                                  length.zlatnyks, Double(length.zlatnyks) / (Double(length.minutes) / 1440), brychka))
            }
            out.append("")
            var line = "A crossing on the Skakun: **\(skakun.travelSeconds) s**"
            if let brychka = content.brychka { line += " (the Brychka \(brychka.travelSeconds) s" }
            line += content.brychka == nil ? " (the Rysak \(horse.travelSeconds) s)" : ", the Rysak \(horse.travelSeconds) s)"
            if let wagon = content.wagon { line += "; with the wagon it stays \(wagon.travelMinutes * 60) s" }
            out.append(line + ".")
        }
        return out.joined(separator: "\n")
    }

    /// The zlatnyks «💛 Донат» sells for Telegram Stars (`treasury.json`
    /// → `stars`, `spec-stars.md`), and what the Chancellery's goods cost in
    /// stars through them.
    public static func stars(content: GameContent) -> String {
        guard let shop = content.starShop else { return "No `stars` block: no zlatnyk is sold for stars." }
        var out = ["| pack | 🟡 | ⭐ |", "|---|---|---|"]
        for (index, pack) in shop.packs.enumerated() {
            out.append("| \(index + 1) | \(pack) | \(shop.stars(for: pack)) |")
        }
        out.append("")
        out.append("One zlatnyk: **\(shop.starsPerZlatnyk) ⭐**, in every pack. Terms version \(shop.termsVersion).")
        for item in content.treasuryItems where TreasuryKind(rawValue: item.kind)?.isHire != true {
            out.append("")
            out.append("`\(item.id)` (\(item.price) 🟡) costs **\(shop.stars(for: item.price)) ⭐**.")
        }
        // The Brychka (2026-12-17): each length, in stars.
        for length in content.brychka?.lengths ?? [] {
            out.append("")
            out.append("`brychka` \(lengthLabel(length.minutes)) (\(length.zlatnyks) 🟡) costs **\(shop.stars(for: length.zlatnyks)) ⭐**.")
        }
        // The Skakun (2026-12-17): each length, in stars.
        for length in content.skakun?.lengths ?? [] {
            out.append("")
            out.append("`skakun` \(lengthLabel(length.minutes)) (\(length.zlatnyks) 🟡) costs **\(shop.stars(for: length.zlatnyks)) ⭐**.")
        }
        return out.joined(separator: "\n")
    }

    /// The invite-a-friend programme (`referrals.json`, `spec-referrals.md`):
    /// what each side is owed at each milestone, the food in Vigor against the
    /// pool at that level, and in silver at the tavern's prices.
    public static func referrals(content: GameContent) -> String {
        guard let file = content.referrals else { return "No `referrals.json`: no invitations." }
        let pool = content.tuning?.progression.vigorPool
        let tavern = Dictionary((content.tavern?.food ?? []).map { ($0.itemId, $0.priceSilver) },
                                uniquingKeysWith: { first, _ in first })
        var out = ["| the newcomer reaches | each side gets | the food restores | at the tavern's prices |",
                   "|---|---|---|---|"]
        var totalSilver = 0
        for milestone in file.milestones {
            totalSilver += milestone.silver
            let items = milestone.items.map { "\($0.count)× `\($0.itemId)`" }.joined(separator: " + ")
            let vigor = milestone.items.reduce(0) { sum, item in
                sum + item.count * (content.itemsById[item.itemId]?.effects
                    .filter { $0.kind == .restoreVigor }.map(\.amount).reduce(0, +) ?? 0)
            }
            let share = pool.map { String(format: " — %.0f%% of the L%d pool (%d)", 100 * Double(vigor) / Double($0.maxVigor(at: milestone.level)),
                                          milestone.level, $0.maxVigor(at: milestone.level)) } ?? ""
            let priced = milestone.items.allSatisfy { tavern[$0.itemId] != nil }
                ? "\(milestone.items.reduce(0) { $0 + $1.count * (tavern[$1.itemId] ?? 0) }) 🪙" : "—"
            out.append("| level \(milestone.level) | 🪙 \(milestone.silver)\(items.isEmpty ? "" : " + " + items) | \(vigor) 🍖\(share) | \(priced) |")
        }
        out.append("")
        out.append("Per friend who reaches the last milestone: **\(totalSilver) 🪙** for each side. Invitations count from \(file.opensAt ?? "always").")
        return out.joined(separator: "\n")
    }

    /// Each rental length with its price per hour and per minute.
    private static func hireTable(_ lengths: [WagonLengthDTO]) -> [String] {
        var out = ["| length | minutes | silver | per hour | per minute |", "|---|---|---|---|---|"]
        for length in lengths {
            let hours = Double(length.minutes) / 60
            out.append(String(format: "| %@ | %d | %d | %.1f | %.3f |", lengthLabel(length.minutes),
                              length.minutes, length.silver,
                              Double(length.silver) / hours, Double(length.silver) / Double(length.minutes)))
        }
        return out
    }

    /// `1 h`, `3 h`, `1 d`, `7 d`, `90 min` — the table's own words, not the
    /// game's (the bot prints its lengths through Lingo).
    private static func lengthLabel(_ minutes: Int) -> String {
        if minutes % 1440 == 0 { return "\(minutes / 1440) d" }
        if minutes % 60 == 0 { return "\(minutes / 60) h" }
        return "\(minutes) min"
    }

    public static func king(content: GameContent) -> String {
        guard let tuning = content.tuning else { return "" }
        let pool = tuning.progression.vigorPool
        var out: [String] = []

        out.append("**The chain** (`king.json`) — 👑 marks a decree that asks for a level")
        out.append("")
        out.append("| # | id | L | conditions | 🔋 | % pool | 🍲 | 🪙 | ✨ |")
        out.append("|---|---|---|---|---|---|---|---|---|")
        var totalVigor = 0, totalSilver = 0, totalXP = 0
        var foodByItem: [String: Int] = [:]
        for (index, decree) in content.kingDecrees.enumerated() {
            let conditions = decree.conditions.map(describe).joined(separator: " + ")
            let ceiling = pool.maxVigor(at: decree.level)
            let share = decree.reward.vigor == 0 ? ""
                : String(format: "%.0f%%", 100 * Double(decree.reward.vigor) / Double(ceiling))
            let food = decree.reward.food.map { "\($0.quantity)× `\($0.itemId)`" } ?? ""
            out.append("| \(index + 1) | \(decree.isLevelDecree ? "👑 " : "")`\(decree.id)` | "
                       + "\(decree.level) | \(conditions) | "
                       + "\(decree.reward.vigor == 0 ? "" : String(decree.reward.vigor)) | \(share) | "
                       + "\(food) | \(decree.reward.silver == 0 ? "" : String(decree.reward.silver)) | "
                       + "\(decree.reward.xp == 0 ? "" : String(decree.reward.xp)) |")
            totalVigor += decree.reward.vigor
            totalSilver += decree.reward.silver
            totalXP += decree.reward.xp
            if let f = decree.reward.food { foodByItem[f.itemId, default: 0] += f.quantity }
        }
        out.append("")

        // Food is counted in Vigor, not in portions. A dish is worth anywhere
        // from 10 to 72 Vigor, so "59 portions" is a number that cannot be
        // added to anything — which is exactly how the design draft ended up
        // with a total nobody could check.
        var foodVigor = 0
        for (itemId, quantity) in foodByItem {
            let per = content.itemsById[itemId]?.effects
                .first { $0.kind == .restoreVigor }?.amount ?? 0
            foodVigor += per * quantity
        }

        out.append("**What the chain pays**")
        out.append("")
        out.append("| | 🔋 Vigor | food | food as Vigor | Vigor-equivalent | 🪙 silver | ✨ XP |")
        out.append("|---|---|---|---|---|---|---|")
        let foodCell = foodByItem.keys.sorted()
            .map { "\(foodByItem[$0] ?? 0)× `\($0)`" }.joined(separator: ", ")
        out.append("| task decrees | \(sumVigor(content, levelDecrees: false)) | | | | "
                   + "\(sumSilver(content, levelDecrees: false)) | \(sumXP(content, levelDecrees: false)) |")
        out.append("| level decrees | \(sumVigor(content, levelDecrees: true)) | | | | "
                   + "\(sumSilver(content, levelDecrees: true)) | \(sumXP(content, levelDecrees: true)) |")
        out.append("| **total** | **\(totalVigor)** | \(foodCell) | \(foodVigor) | "
                   + "**\(totalVigor + foodVigor)** | **\(totalSilver)** | **\(totalXP)** |")
        out.append("")

        let toTwentyFive = ProgressionMath.totalXP(toReach: 25, curve: tuning.progression.xpCurve,
                                                   maxLevel: tuning.progression.maxLevel)
        out.append("\(content.kingDecrees.count) decrees · "
                   + "\(content.kingDecrees.filter(\.isLevelDecree).count) of them ask for a level · "
                   + "the chain pays " + String(format: "%.1f%%", 100 * Double(totalXP) / Double(max(1, toTwentyFive)))
                   + " of the XP from level 1 to 25 (\(toTwentyFive))")
        return out.joined(separator: "\n")
    }

    private static func sumVigor(_ c: GameContent, levelDecrees: Bool) -> Int {
        c.kingDecrees.filter { $0.isLevelDecree == levelDecrees }.reduce(0) { $0 + $1.reward.vigor }
    }
    private static func sumSilver(_ c: GameContent, levelDecrees: Bool) -> Int {
        c.kingDecrees.filter { $0.isLevelDecree == levelDecrees }.reduce(0) { $0 + $1.reward.silver }
    }
    private static func sumXP(_ c: GameContent, levelDecrees: Bool) -> Int {
        c.kingDecrees.filter { $0.isLevelDecree == levelDecrees }.reduce(0) { $0 + $1.reward.xp }
    }

    /// One condition as a cell. Reads as the ask, not as the wire format.
    private static func describe(_ condition: KingConditionDTO) -> String {
        switch condition.kind {
        case .reachKm:            return "reach km \(condition.target ?? 0)"
        case .beastKills:         return "\(condition.target ?? 0) beasts"
        case .playerLevel:        return "level \(condition.target ?? 0)"
        case .estateTier:         return "estate T\(condition.target ?? 0)"
        case .weaponTier:         return "weapon T\(condition.target ?? 0)"
        case .bagTier:            return "bag T\(condition.target ?? 0)"
        case .warehouseMaterials:
            return "warehouse " + condition.materials
                .map { "\($0.quantity)× `\($0.itemId)`" }.joined(separator: " ")
        case .claimPlot:
            return condition.plotType.map { "claim `\($0)`" } ?? "claim a plot"
        case .arriveCapital:      return "arrive in the capital"
        case .sellToTrader:       return "sell to the Trader"
        case .finishNpcQuest:     return "turn in an NPC job"
        case .cookDish:           return "cook a dish"
        case .craftAny:           return "craft anything"
        case .sendPassive:        return "send a passive expedition"
        case .harvestPlot:        return "harvest a plot"
        case .learnTechnique:     return "learn a technique"
        case .buildTrainingGround: return "build the training ground"
        case .winDuel:            return "win a duel"
        case .smeltIron:          return "smelt \(condition.target ?? 0) `mat.iron`"
        case .plotLevel:
            return (condition.plotType.map { "`\($0)`" } ?? "a built plot") + " at level \(condition.target ?? 0)"
        case .brewTincture:       return "brew a tincture"
        }
    }

    public static func bestiary(content: GameContent, levels: [Int]) -> String {
        guard let tuning = content.tuning, let budget = content.budget else { return "" }
        let rules = CombatRules(tuning.combat)
        var out: [String] = []
        out.append("| archetype | L | HP | ATK | DEF | absorb | crit | dodge | XP | rounds | % of a bar |")
        out.append("|---|---|---|---|---|---|---|---|---|---|---|")
        for archetype in content.enemyArchetypes {
            for level in levels where level >= archetype.minLevel {
                let references = ["warrior", "archer", "mage"].compactMap {
                    ReferenceCharacter.build(characterClass: $0, level: level, gearOffset: 0,
                                             progression: tuning.progression, budget: budget,
                                             rarities: content.rarities)?.stats
                }
                guard !references.isEmpty else { continue }
                let e = EnemyGenerator.generate(archetype: archetype, level: level,
                                                against: references, rules: rules,
                                                mobXP: tuning.progression.mobXP)
                let absorb = CombatMath.mitigation(defenderDEF: e.stats.defense,
                                                   defenderLevel: level,
                                                   curve: rules.curves.mitigation) * 100
                let crit = CombatMath.critPercent(rating: e.stats.crit, level: level,
                                                  curves: rules.curves)
                let dodge = CombatMath.dodgePercent(rating: e.stats.dodge, level: level,
                                                    curves: rules.curves)
                out.append("| \(archetype.id) | \(level) | \(e.stats.maxHP) | \(e.stats.attack) | "
                           + "\(e.stats.defense) | " + String(format: "%.0f%%", absorb) + " | "
                           + String(format: "%.0f%%", crit) + " | " + String(format: "%.0f%%", dodge)
                           + " | \(format(e.xpReward)) | " + String(format: "%.1f", archetype.rounds)
                           + " | " + String(format: "%.0f%%", archetype.hpLossPercent) + " |")
            }
        }
        out.append("")
        out.append(contentsOf: outgrown(content: content, progression: tuning.progression))
        out.append("")
        out.append(contentsOf: forestMix(content: content, roaming: tuning.exploration.roaming))
        return out.joined(separator: "\n")
    }

    /// Whom every km brings (`spec-bestiary.md` §18), through the game's own
    /// `ForestMix`: one row per stretch of kms with the same mix, to the first
    /// km past the horizon, where the forest stops changing.
    private static func forestMix(content: GameContent, roaming: RoamingTuningDTO) -> [String] {
        let archetypeWeight = Dictionary(content.enemyArchetypes.map { ($0.id, $0.spawnWeight) },
                                         uniquingKeysWith: { first, _ in first })
        let beasts = content.enemies.map { enemy in
            ForestMix.Beast(band: enemy.depth?.closedRange ?? 0...0, beyondHorizon: enemy.beyondHorizon,
                            weight: enemy.spawnWeight ?? archetypeWeight[enemy.archetype] ?? 1)
        }
        guard let horizon = ForestHorizon.km(of: beasts.map(\.band).filter({ $0 != 0...0 })) else { return [] }
        func percent(_ share: Double) -> String {
            let tenths = (share * 1000).rounded() / 10
            return tenths == tenths.rounded() ? String(format: "%.0f", tenths) : String(format: "%.1f", tenths)
        }
        var rows: [(from: Int, to: Int, text: String)] = []
        for km in 1...(horizon + 1) {
            let weights = ForestMix.weights(of: beasts, km: km, horizon: horizon, roaming: roaming)
            let total = weights.reduce(0, +)
            guard total > 0 else { continue }
            let met = zip(zip(content.enemies, beasts), weights).filter { $1 > 0 }
            let locals = met.filter { ForestMix.isLocal($0.0.1, km: km, horizon: horizon) }
            let behind = met.filter { !ForestMix.isLocal($0.0.1, km: km, horizon: horizon) }
            let text = "| " + locals.map { "\($0.0.0.id.replacingOccurrences(of: "enemy.", with: "")) \(percent($0.1 / total))" }
                .joined(separator: " · ")
                + " | \(behind.count) | " + (behind.first.map { percent($0.1 / total) } ?? "—")
                + " | \(percent(behind.reduce(0) { $0 + $1.1 } / total)) |"
            if let last = rows.last, last.text == text, last.to == km - 1 { rows[rows.count - 1].to = km }
            else { rows.append((km, km, text)) }
        }
        var out = ["**Whom a km brings**, in 100 meetings — " + (roaming.each > 0
            ? "\(percent(roaming.each)) for each beast whose ground lies behind, \(percent(roaming.most)) for all of them at most"
            : "its own beasts alone"), ""]
        out.append("| km | its own beasts | behind | each | together |")
        out.append("|---|---|---|---|---|")
        for row in rows {
            let km = row.from > horizon ? "\(row.from) and on" : row.from == row.to ? "\(row.from)" : "\(row.from)–\(row.to)"
            out.append("| \(km) \(row.text)")
        }
        return out
    }

    /// What each creature of the forest pays a player who has outgrown it, and
    /// what it leaves (`spec-bestiary.md` §17) — through the game's own
    /// `xpFromKill`, so the table is the rule rather than a copy of it.
    private static func outgrown(content: GameContent, progression: ProgressionTuningDTO) -> [String] {
        let spec = progression.xpLevelDiff
        guard spec.perLevel > 0 else { return ["**XP by the level gap** — off: every kill pays in full"] }
        func xp(_ enemy: EnemyDTO, _ level: Int) -> Int {
            ProgressionMath.xpFromKill(xpReward: enemy.xpReward, monsterLevel: enemy.level,
                                       playerLevel: level, spec: spec)
        }
        func isFloor(_ enemy: EnemyDTO, _ level: Int) -> Bool {
            ProgressionMath.xpMultiplier(playerLevel: level, monsterLevel: enemy.level, spec: spec) <= spec.min
        }
        let beasts = content.enemies.filter { ($0.depth?.max ?? 0) > 0 }.sorted { $0.level < $1.level }
        // Past this level every creature stands on the floor and nothing moves.
        let last = (1...progression.maxLevel).first { level in beasts.allSatisfy { isFloor($0, level) } }
            ?? progression.maxLevel
        let columns = [10, 13, 15, 17, 20, 23].filter { $0 < last }
        var out = ["**XP by the level gap** — the first \(spec.freeLevels) levels free, then "
                   + String(format: "−%.0f%% a level, never below %.0f%%", spec.perLevel * 100, spec.min * 100), ""]
        out.append("| creature | L | full XP | full up to L | floor from L |"
                   + columns.map { " L\($0) |" }.joined() + " L\(last)–\(progression.maxLevel) |")
        out.append("|---|---|---|---|---|" + String(repeating: "---|", count: columns.count + 1))
        for enemy in beasts {
            let floor = (1...progression.maxLevel).first { isFloor(enemy, $0) }.map(String.init) ?? "—"
            out.append("| `\(enemy.id)` | \(enemy.level) | \(enemy.xpReward) | \(enemy.level + spec.freeLevels) | \(floor) |"
                       + (columns + [last]).map { " \(xp(enemy, $0)) |" }.joined())
        }
        return out
    }

    // MARK: - Items

    /// What an item may spend, by slot and rarity, at the levels Phase 10
    /// authors. The stat lines are what a class profile turns that budget into.
    public static func items(content: GameContent, levels: [Int]) -> String {
        guard let budget = content.budget else { return "" }
        var out: [String] = []
        out.append("**Budget points** — `slotWeight × (\(format(budget.base)) + \(format(budget.perItemLevel)) × itemLevel) × rarity`")
        out.append("")
        var header = "| slot | weight |"
        var divider = "|---|---|"
        for level in levels { header += " L\(level) |"; divider += "---|" }
        out.append(header + " rarity × |")
        out.append(divider + "---|")
        let rarityRange = content.rarities.map(\.budgetMultiplier)
        for slot in budget.slotWeights {
            var row = "| `\(slot.slot)` | \(format(slot.weight)) |"
            for level in levels {
                let points = BudgetMath.points(itemLevel: level, slotWeight: slot.weight,
                                               rarityMultiplier: 1.0, curve: budget)
                row += String(format: " %.0f |", points)
            }
            let lo = rarityRange.min() ?? 1, hi = rarityRange.max() ?? 1
            out.append(row + String(format: " %.2f–%.2f |", lo, hi))
        }
        out.append("")
        out.append("**What a class profile buys with it** — the reference kit, common rarity")
        out.append("")
        out.append("| class | L | HP | ATK | DEF | crit | dodge | accuracy |")
        out.append("|---|---|---|---|---|---|---|---|")
        for profile in budget.classProfiles {
            for level in levels {
                let gear = BudgetMath.referenceGear(profile: profile, itemLevel: level,
                                                    budget: budget, rarityMultiplier: 1.0)
                out.append("| \(profile.characterClass) | \(level) | \(gear.hp) | \(gear.attack) | "
                           + "\(gear.defense) | \(gear.crit) | \(gear.dodge) | \(gear.accuracy) |")
            }
        }
        out.append("")
        out.append(contentsOf: coverage(content: content, budget: budget, levels: levels))
        return out.joined(separator: "\n")
    }

    /// What the shipped catalogue can actually put in those slots.
    ///
    /// The two tables above describe the character the balance report measures:
    /// level-appropriate gear in every weighted slot. This one describes the
    /// character a player can assemble out of the items that exist. The gap
    /// between them is not a rounding error and it is not hidden in prose —
    /// it is printed, from the same curve, so it moves when the content does.
    private static func coverage(content: GameContent, budget: BudgetTuningDTO,
                                 levels: [Int]) -> [String] {
        var out: [String] = []
        let equippable = content.items.filter { $0.slot != nil }
        out.append("**What the shipped catalogue can fill** — every equippable item there is")
        out.append("")
        out.append("| slot | weight | items | itemLevel reach |")
        out.append("|---|---|---|---|")
        for slot in budget.slotWeights {
            let members = equippable.filter { $0.slot == slot.slot }
            let reach = members.flatMap { item -> [Int] in
                if let ladder = content.weaponLaddersByItemId[item.id] {
                    return ladder.tiers.map { $0.itemLevel ?? 1 }
                }
                return [item.itemLevel ?? 1]
            }
            let span: String
            if reach.isEmpty {
                span = "**none**"
            } else if let lo = reach.min(), let hi = reach.max(), lo != hi {
                span = "\(lo) → \(hi)"
            } else {
                span = "\(reach.first ?? 1) (fixed)"
            }
            out.append("| `\(slot.slot)` | \(format(slot.weight)) | \(members.count) | \(span) |")
        }

        out.append("")
        out.append("**The obtainable kit against the on-curve kit** — budget points, best item per slot.")
        out.append("`fully enchanted` puts the armour at the enchant's cap, which no level gates —")
        out.append("only its price (`spec-items.md` §11)")
        out.append("")
        out.append("| L | on curve | obtainable | of curve | fully enchanted | of curve |")
        out.append("|---|---|---|---|---|---|")
        let cap = content.master?.enchantCap ?? 0
        for level in levels {
            var curve = 0.0, have = 0.0, full = 0.0
            for slot in budget.slotWeights {
                curve += BudgetMath.points(itemLevel: level, slotWeight: slot.weight,
                                           rarityMultiplier: 1.0, curve: budget)
                have += bestPoints(content: content, rate: budget.statPerPoint,
                                   slot: slot.slot, level: level) ?? 0
                full += bestPoints(content: content, rate: budget.statPerPoint,
                                   slot: slot.slot, level: level, enchant: cap) ?? 0
            }
            guard curve > 0 else { continue }
            out.append(String(format: "| %d | %.0f | %.0f | %.0f%% | %.0f | %.0f%% |",
                              level, curve, have, 100 * have / curve,
                              full, 100 * full / curve))
        }
        return out
    }

    /// Points the best shipped item in `slot` carries when it is built for a
    /// player of `level`. A ladder rung counts once its gate is open: since
    /// 2026-10-04 every rung carries the player level it opens at
    /// (`spec-items.md` §9), so the rung a player of `level` can hold is a
    /// fact, not a reading of design intent. The armour has a ladder too since
    /// 2026-10-06 — the Master's enchant (`spec-items.md` §11) — but no level
    /// opens it, so it is not a function of `level`: `enchant` is asked for,
    /// 0 for a piece as bought.
    private static func bestPoints(content: GameContent, rate: StatPerPointDTO,
                                   slot: String, level: Int, enchant: Int = 0) -> Double? {
        var best: Double?
        for item in content.items where item.slot == slot {
            let stats: GearStatsDTO?
            if let ladder = content.weaponLaddersByItemId[item.id] {
                let tier = WeaponLadderRules.highestTier(gates: ladder.tiers.map(\.gateLevel), atLevel: level)
                stats = ladder.tiers.first { $0.tier == tier }?.stats ?? ladder.tiers.first?.stats
            } else if let base = item.gearStats {
                stats = base.scaled(by: enchantScale(content: content, item: item, level: enchant))
            } else {
                stats = nil
            }
            guard let stats else { continue }
            let points = stats.pointsSpent(at: rate)
            if points > (best ?? -1) { best = points }
        }
        return best
    }

    /// The lift the Master's enchant gives `item` at enchant `level`. Identity
    /// at level 0 and for anything that is not armour: the bench takes nothing
    /// else.
    private static func enchantScale(content: GameContent, item: ItemDTO, level: Int) -> LadderScale {
        guard level >= 1, let master = content.master, let curve = content.budget,
              let slot = item.slot.flatMap(EquipmentSlot.init(rawValue:)), slot.isArmor,
              let step = master.enchantSteps.first(where: { $0.level == Swift.min(level, master.enchantCap) })
        else { return .identity }
        return EnchantLadderRules.scale(fromItemLevel: item.itemLevel ?? 1, toItemLevel: step.itemLevel,
                                        growthShare: master.enchantGrowthShare, curve: curve)
    }

    /// Everything a player can actually have equipped at `level`, in points.
    /// This is the denominator a `gear_multiplier` set bonus really scales.
    private static func obtainableKit(content: GameContent, budget: BudgetTuningDTO,
                                      level: Int) -> Double {
        budget.slotWeights.reduce(0.0) { total, slot in
            total + (bestPoints(content: content, rate: budget.statPerPoint,
                                slot: slot.slot, level: level) ?? 0)
        }
    }

    /// What a set bonus is WORTH, which is not the same question as what it says.
    ///
    /// `EquipmentService.recomputeBonuses` applies `gear_multiplier` to the
    /// wearer's whole equipped contribution — the weapon included, and the weapon
    /// is not a member of the set. So the denominator a multiplier is measured
    /// against grows with the ladder while the set stands still, and the same
    /// factor buys steadily more. The validator's 25% ceiling is measured against
    /// the MEMBERS' budget, so the two do not meet; this table is where they are
    /// put side by side.
    public static func sets(content: GameContent, levels: [Int]) -> String {
        guard let budget = content.budget else { return "" }
        let rate = budget.statPerPoint
        var out: [String] = []
        let weights = Dictionary(budget.slotWeights.map { ($0.slot, $0.weight) },
                                 uniquingKeysWith: { first, _ in first })
        let rarityBudget = Dictionary(content.rarities.map { ($0.id, $0.budgetMultiplier) },
                                      uniquingKeysWith: { first, _ in first })

        for set in content.gearSets {
            let members = content.items.filter { $0.setId == set.id }
            let memberBudget = members.reduce(0.0) { total, item in
                guard let slot = item.slot, let weight = weights[slot] else { return total }
                let rarity = rarityBudget[item.rarity ?? "common"] ?? 1.0
                return total + weight * (budget.base
                    + budget.perItemLevel * Double(item.itemLevel ?? 1)) * rarity
            }
            let memberSpend = members.reduce(0.0) { $0 + ($1.gearStats?.pointsSpent(at: rate) ?? 0) }
            let flat = set.bonuses.reduce(0.0) { total, bonus in
                guard case .flatStats(let stats) = bonus.effect else { return total }
                return total + stats.pointsSpent(at: rate)
            }
            let declared = set.bonuses.reduce(1.0) { total, bonus in
                guard case .gearMultiplier(let factor) = bonus.effect else { return total }
                return total * factor
            }
            let probe = declared > 1 ? declared : 1.05
            guard memberBudget > 0 else { continue }

            out.append("**`\(set.id)`** — \(members.count) member(s), "
                       + String(format: "%.1f", memberBudget)
                       + " points of member budget, "
                       + String(format: "%.1f", memberSpend) + " actually spent")
            out.append("")
            out.append("| L | kit worn | flat \(String(format: "%.1f", flat)) pts | ×\(String(format: "%.2f", probe)) on the KIT | ×\(String(format: "%.2f", probe)) on MEMBERS | cap allows, kit | cap allows, members |")
            out.append("|---|---|---|---|---|---|---|")
            for level in levels {
                let kit = obtainableKit(content: content, budget: budget, level: level)
                guard kit > 0 else { continue }
                let onKit = (probe - 1) * kit
                let onMembers = (probe - 1) * memberSpend
                out.append(String(
                    format: "| %d | %.0f | %.0f%% | %.1f = %.0f%% | %.1f = %.0f%% | ×%.2f | ×%.2f |",
                    level, kit,
                    100 * flat / memberBudget,
                    onKit, 100 * onKit / memberBudget,
                    onMembers, 100 * onMembers / memberBudget,
                    1 + 0.25 * memberBudget / kit,
                    1 + 0.25 * memberBudget / max(memberSpend, 0.001)))
            }

            // The members CLIMB since 2026-10-06: the Master's enchant is the
            // armour's ladder (`spec-items.md` §11). The table above measures
            // the bonus against the pieces as bought; this one measures the
            // same bonus against the pieces as enchanted, which no player
            // level decides — only what the wearer has paid. The ceiling
            // column still inverts the validator's rule, which reads the
            // members' AUTHORED budget.
            if let master = content.master, master.enchantCap >= 1, flat > 0 {
                out.append("")
                out.append("**As the members are enchanted** — the same bonus against pieces that climb (`spec-items.md` §11)")
                out.append("")
                out.append("| enchant | members worn | flat \(String(format: "%.1f", flat)) pts | cap allows, members |")
                out.append("|---|---|---|---|")
                for enchant in 0...master.enchantCap {
                    let worn = members.reduce(0.0) { total, item in
                        guard let stats = item.gearStats else { return total }
                        let scale = enchantScale(content: content, item: item, level: enchant)
                        return total + stats.scaled(by: scale).pointsSpent(at: rate)
                    }
                    guard worn > 0 else { continue }
                    out.append(String(format: "| +%d | %.0f | %.0f%% | ×%.2f |",
                                      enchant, worn, 100 * flat / worn, 1 + 0.25 * memberBudget / worn))
                }
            }
            out.append("")
            out.append("**The strength ladder** — a whole-set multiplier against the 25% ceiling")
            out.append("")
            out.append("| ×total | of the members' budget | of the ceiling |")
            out.append("|---|---|---|")
            for rung in [1.07, 1.13, 1.19, 1.24] {
                let cost = (rung - 1) * memberSpend
                out.append(String(format: "| ×%.2f | %.1f%% | %.0f%% |",
                                  rung, 100 * cost / memberBudget,
                                  100 * (cost / memberBudget) / 0.25))
            }
            out.append("")
        }
        if out.isEmpty { return "no sets in this bundle" }
        out.append("`cap allows` inverts the validator's 25%-of-members ceiling: the largest")
        out.append("multiplier that would pass, under each reading of what it scales.")
        return out.joined(separator: "\n")
    }

    /// The silver economy: what it costs to finish the game's ladders, priced at
    /// the only shop that sells the inputs, against what the game pays out.
    ///
    /// Nothing here is a new number — every row is read out of `trader.json`,
    /// the three upgrade ladders, `master.json` and the quest pools. It is
    /// collected because no single file shows whether the faucets and the drains
    /// are the same size, and that is the only question an economy spec has.
    public static func economy(content: GameContent) -> String {
        guard let trader = content.trader else { return "no trader in this bundle" }
        var out: [String] = []
        // What a unit costs to buy from him — only for a row he sells (a row
        // without a buy side, the ingot since 2026-11-12, he only buys).
        let buy = Dictionary(trader.listings.compactMap { row -> (String, Double)? in
            guard let qty = row.buyPacketQty, let silver = row.buyPacketSilver else { return nil }
            return (row.itemId, Double(silver) / Double(max(1, qty)))
        }, uniquingKeysWith: { first, _ in first })
        let sell = Dictionary(trader.listings.map {
            ($0.itemId, Double($0.sellPacketSilver) / Double(max(1, $0.sellPacketQty))) },
                              uniquingKeysWith: { first, _ in first })

        out.append("**The trader's spread** — per unit, the only shop that both buys and sells")
        out.append("")
        out.append("| item | player pays | player receives | round trip |")
        out.append("|---|---|---|---|")
        for row in trader.listings {
            let s = sell[row.itemId] ?? 0
            guard let b = buy[row.itemId] else {
                out.append(String(format: "| `%@` | — | %.0f | — |", row.itemId, s))
                continue
            }
            out.append(String(format: "| `%@` | %.0f | %.0f | −%.0f%% |",
                              row.itemId, b, s, b > 0 ? 100 * (1 - s / b) : 0))
        }

        // A unit's price is the trader's when he sells it; an item he does not
        // sell but a workshop recipe makes (the ingot since 2026-11-12) costs
        // what its recipe costs bought from him — the ladders still need it.
        let recipes = content.recipes.filter { ["forge", "furnace"].contains($0.category) }
        func unit(_ itemId: String, _ depth: Int = 0) -> Double {
            if let price = buy[itemId] { return price }
            guard depth < 4, let recipe = recipes.first(where: { $0.output.itemId == itemId && $0.output.quantity >= 1 }) else { return 0 }
            return recipe.inputs.reduce(Double(recipe.silverFee ?? 0)) { $0 + unit($1.itemId, depth + 1) * Double($1.quantity) }
                / Double(recipe.output.quantity)
        }
        func priced(_ inputs: [MaterialCostDTO]) -> Double {
            inputs.reduce(0.0) { $0 + unit($1.itemId) * Double($1.quantity) }
        }

        out.append("")
        out.append("**Every ladder, priced at those buy prices** — the cost of skipping the grind entirely")
        out.append("")
        out.append("| ladder | materials | direct silver |")
        out.append("|---|---|---|")
        var total = 0.0
        for step in content.estateUpgrades.progression {
            let m = priced(step.inputs)
            total += m + Double(step.silverCost)
            out.append(String(format: "| estate →T%d | %.0f | %d |",
                              step.toTier, m, step.silverCost))
        }
        // Plots (2026-10-24): an estate owns up to six, each dearer than the
        // last, so a row prices six of one type and `one player` below takes
        // the cheapest and the dearest type for every plot number.
        var allPlots = 0.0, plotsCheapest = 0.0, plotsDearest = 0.0
        if let plots = content.plots, plots.build != nil {
            // The plots a player builds — the granted hazel (2026-11-01) is
            // free and stands in a slot of its own, so it is not a sink.
            let buildable = plots.buildableTypes
            let ownable = (content.estateUpgrades.plotSlotsByTier.max() ?? 0) - plots.grantedTypes.count
            let numbers = 1...max(1, ownable)
            let price = { (type: String, number: Int) in priced(plots.buildCost(for: type, plotNumber: number) ?? []) }
            for row in buildable {
                let six = numbers.reduce(0.0) { $0 + price(row.type, $1) }
                allPlots += six
                out.append(String(format: "| plots, %d × `%@` | %.0f | 0 |", numbers.count, row.type, six))
            }
            for number in numbers {
                let prices = buildable.map { price($0.type, number) }
                plotsCheapest += prices.min() ?? 0
                plotsDearest += prices.max() ?? 0
            }
            total += allPlots
        }
        let bagCost = content.bags.progression.reduce(0.0) { $0 + priced($1.inputs) }
        total += bagCost
        out.append(String(format: "| bag, every step | %.0f | 0 |", bagCost))
        // The Training Ground (2026-09-27): a house room bought one level at a
        // time — the only way to a technique, so its silver is mandatory spend.
        for row in content.trainingGroundLevels {
            let m = priced(row.inputs)
            total += m + Double(row.silverCost)
            out.append(String(format: "| training ground L%d | %.0f | %d |", row.level, m, row.silverCost))
        }
        for (id, ladder) in content.weaponLaddersByItemId.sorted(by: { $0.key < $1.key }) {
            let c = ladder.tiers.reduce(0.0) { $0 + priced($1.inputs) }
            total += c
            out.append(String(format: "| `%@` T1→T%d | %.0f | 0 |", id, ladder.tiers.count, c))
        }
        let weaponCosts = content.weaponLaddersByItemId.values.map { ladder in
            ladder.tiers.reduce(0.0) { $0 + priced($1.inputs) }
        }
        let allWeapons = weaponCosts.reduce(0, +)
        out.append(String(format: "| **every row** | **%.0f** | |", total))
        out.append(String(format: "| **one player** — a single weapon ladder, a full estate of plots | **%.0f–%.0f** | |",
                          total - allWeapons - allPlots + (weaponCosts.min() ?? 0) + plotsCheapest,
                          total - allWeapons - allPlots + (weaponCosts.max() ?? 0) + plotsDearest))

        out.append("")
        out.append("**The sinks that are not a ladder**")
        out.append("")
        out.append("| sink | silver | note |")
        out.append("|---|---|---|")
        if let m = content.master {
            let ench = m.enchantSteps.reduce(0) { $0 + $1.silver }
            // Armour slots only: the bench takes nothing else. Until
            // 2026-10-06 this counted every filled slot, the weapon's too,
            // and printed ×5 = 8300 for a sink that is ×4.
            let armourSlots = Set(content.items.compactMap(\.slot).compactMap(EquipmentSlot.init(rawValue:))
                .filter(\.isArmor)).count
            out.append("| enchant one armour piece to +\(m.enchantCap) | \(ench) | ×\(armourSlots) armour slots = \(ench * armourSlots) |")
            out.append("| the Master's armour | \(m.armorForSale.reduce(0) { $0 + $1.priceSilver }) | one-off |")
            if let smelt = m.smelt {
                out.append("| the Master's smelt | \(smelt.silver) | a piece of iron, the player's ore, no board |")
            }
            out.append(String(format: "| repair | %.0f%% of value | per repair, ongoing; a weapon %g a point |",
                              m.repairCostFraction * 100, m.weaponRepairPerPoint))
        }
        // A plot's levels (2026-11-11, `spec-progression.md` §9): every step of
        // one plot, its silver and its materials at the trader's buy prices.
        if let plots = content.plots {
            let ownable = (content.estateUpgrades.plotSlotsByTier.max() ?? 0) - plots.grantedTypes.count
            func ladder(_ row: PlotTypeDTO) -> (silver: Int, materials: Double) {
                (2...max(2, PlotLevels.maxLevel(row))).reduce((0, 0.0)) { sum, level in
                    guard let step = plots.stepCost(for: row.type, toLevel: level) else { return sum }
                    return (sum.0 + step.silver, sum.1 + priced(step.inputs))
                }
            }
            let built = plots.buildableTypes.filter { PlotLevels.maxLevel($0) >= 2 }.map(ladder)
            if let silver = built.map(\.silver).max(), let low = built.map(\.materials).min(),
               let high = built.map(\.materials).max() {
                var note = String(format: "×%d built plots = %d; materials %.0f–%.0f a plot at buy prices",
                                  ownable, silver * ownable, low, high)
                for row in plots.types where row.granted && PlotLevels.maxLevel(row) >= 2 {
                    let own = ladder(row)
                    note += String(format: "; `%@` %d + %.0f", row.type, own.silver, own.materials)
                }
                out.append("| raise one plot to its top level | \(silver) | \(note) |")
            }
        }
        if let g = content.guild {
            out.append("| found a guild | \(g.foundCost) | one-off, level \(g.foundLevelGate) |")
            for (index, level) in g.levels.enumerated() {
                guard let cost = level.cost else { continue }
                out.append("| raise the guild's house to level \(index + 1) | \(cost.silver) | the whole guild; materials \(Int(priced(cost.inputs).rounded())) at buy prices |")
            }
        }
        if let mk = content.market { out.append("| market listing | \(mk.listingFee) | per lot, up to \(mk.maxActiveLots) |") }
        if let a = content.arena { out.append("| arena tithe | \(a.tithePercent)% of the stake | the only PvP drain |") }
        if let t = content.tavern {
            let lo = t.food.map(\.priceSilver).min() ?? 0, hi = t.food.map(\.priceSilver).max() ?? 0
            out.append("| tavern food | \(lo)–\(hi) | per dish |")
            // The only row here that is not read out of content: the payout lives in
            // `CapitalController.runRound`, so the note points at it rather than
            // pretending this table derived it.
            out.append("| tavern wagers | none | payout is in `CapitalController.runRound` — ×2 on a win, refund on a tie, so a fair die is a 0% edge |")
        }
        if let f = content.fortune {
            // The dispel and the second card are one road (2026-10-10): only a
            // dispelled free card opens the second, and the second is final.
            let fees = content.recipes.filter { $0.category == "tincture" }.compactMap(\.silverFee)
            if let low = fees.min(), let high = fees.max() {
                out.append("| the fortune teller's tinctures | \(low)–\(high) | per tincture, the plants and the trophy on top |")
            }
            out.append("| the fortune teller's card | \(f.drawPrice) | at most one a game day; a dispel \(f.dispelPrice), then one final second card \(f.secondDrawPrice) |")
        }
        if let w = content.wagon, let low = w.lengths.map(\.silver).min(), let high = w.lengths.map(\.silver).max() {
            out.append("| the stable's wagon | \(low)–\(high) | per hire, \(w.lengths.count) lengths (`spec wagon`) |")
        }
        if let h = content.horse, let low = h.lengths.map(\.silver).min(), let high = h.lengths.map(\.silver).max() {
            out.append("| the stable's Rysak | \(low)–\(high) | per hire, \(h.lengths.count) lengths (`spec horse`) |")
        }

        if let q = content.quests, let tuning = content.tuning {
            let progression = tuning.progression
            let economy = tuning.economy
            // A job is offered only from its `minLevel` and its reward grows with
            // the player, so a single average would describe nobody. The columns
            // are the average silver across the jobs a player of that level is
            // actually offered, scaled by the same `ProgressionMath.questReward`
            // the payout runs.
            let levels = [1, 8, 20, 40]
            out.append("")
            out.append("**The faucet** — one job per NPC per game day, taken at the NPC")
            out.append("")
            out.append("| NPC | jobs | offered from | " + levels.map { "L\($0)" }.joined(separator: " | ") + " |")
            out.append("|---|---|---|" + String(repeating: "---|", count: levels.count))
            var perDay = [Double](repeating: 0, count: levels.count)
            for pool in q.pools {
                let bands = pool.quests.map(\.minLevel).sorted()
                var cells: [String] = []
                for (i, level) in levels.enumerated() {
                    let offered = pool.quests.filter { $0.minLevel <= level }
                    guard !offered.isEmpty else { cells.append("—"); continue }
                    let avg = offered.reduce(0.0) { sum, def in
                        sum + Double(ProgressionMath.questReward(
                            silver: def.reward.silver, xp: def.reward.xp, vigor: def.reward.vigor,
                            level: level,
                            silverPerLevel: economy.questRewards.silverPerLevel,
                            xpExponent: economy.questRewards.xpExponent,
                            pool: progression.vigorPool).silver)
                    } / Double(offered.count)
                    perDay[i] += avg
                    cells.append(String(format: "%.0f", avg))
                }
                out.append("| \(pool.npc) | \(pool.quests.count) | "
                           + bands.map(String.init).joined(separator: " / ") + " | "
                           + cells.joined(separator: " | ") + " |")
            }
            out.append("| **per day** | | | "
                       + perDay.map { String(format: "**%.0f**", $0) }.joined(separator: " | ") + " |")
        }

        // The opening — the levels before the first estate upgrade — and the
        // one this spec exists to correct. Generated because the number that was
        // wrong for two weeks — "about eleven kills to reach level 4" — was typed
        // into prose beside a table that was right.
        // The two creatures are LOOKED UP, not named. They used to be
        // `enemy.wild_boar` and `enemy.wild_moose` hardcoded, and the prose
        // below said "the pure-boar path at km 1-3" — which stopped being true
        // the moment the boar moved off level 1 and a viper took the shallow
        // slot. A generated table cannot drift; the sentence beside it can, and
        // naming a creature in either is what lets it.
        // "Spawnable" is spelled exactly as `ContentValidator`'s depth-coverage
        // rule spells it, so the two cannot drift apart on what counts.
        let spawnable = content.enemies
            .filter { ($0.depth?.closedRange).map { $0 != 0...0 } ?? false }
            .sorted { ($0.level, $0.xpReward) < ($1.level, $1.xpReward) }
        if let tuning = content.tuning?.progression,
           let shallowest = spawnable.first,
           let deeper = spawnable.first(where: { $0.level > shallowest.level }) {
            let archXP = Dictionary(content.enemyArchetypes.map { ($0.id, $0.xpMultiplier) },
                                    uniquingKeysWith: { first, _ in first })
            func mobXP(_ level: Int, _ archetype: String) -> Double {
                tuning.mobXP.coefficient * pow(Double(level), tuning.mobXP.exponent)
                    * (archXP[archetype] ?? 1)
            }
            let toFour = (1..<4).reduce(0) {
                $0 + ProgressionMath.xpRequiredToReach($1 + 1, curve: tuning.xpCurve,
                                                       maxLevel: tuning.maxLevel)
            }
            let shallowXP = Double(shallowest.xpReward)
            let kills = shallowXP > 0 ? Double(toFour) / shallowXP : 0
            let pool = ProgressionMath.maxVigor(at: 1, pool: tuning.vigorPool)
            out.append("")
            out.append("**The opening** — levels 1–3, before the first estate upgrade")
            out.append("")
            out.append("| | |")
            out.append("|---|---|")
            out.append("| XP to reach level 4 | \(format(toFour)) |")
            out.append(String(format: "| `%@` at level %d | %.0f XP → **%.0f kills** |",
                              shallowest.id, shallowest.level, shallowXP, kills))
            out.append("| starting Vigor pool | \(pool) |")
            out.append(String(format: "| `%@` at level %d, on curve | %.0f XP — %.0f of those |",
                              deeper.id, deeper.level, mobXP(deeper.level, deeper.archetype),
                              mobXP(deeper.level, deeper.archetype) / max(shallowXP, 1)))
            out.append("")
            out.append("The second row is the path that never leaves the shallowest band. The last")
            out.append("is why it is not the intended one: depth is the difficulty dial from the")
            out.append("first hour.")
        }

        // What a kill actually returns, in both currencies. The Vigor side is
        // the one that decides whether the wilderness can be walked at all
        // since Phase 8E; the silver side is the whole non-quest faucet.
        let meatVigor = content.itemsById["food.roasted_meat"]?.effects
            .filter { $0.kind == .restoreVigor }
            .reduce(0) { $0 + $1.amount } ?? 0
        if meatVigor > 0 {
            let archetypes = Dictionary(content.enemyArchetypes.map { ($0.id, $0) },
                                        uniquingKeysWith: { first, _ in first })
            out.append("")
            out.append("**What a kill returns** — cooked meat is \(meatVigor) Vigor a portion")
            out.append("")
            out.append("| enemy | L | archetype | lootMult | meat | as Vigor | hide | as silver | hide ×mult | trophy |")
            out.append("|---|---|---|---|---|---|---|---|---|---|")
            for enemy in content.enemies.sorted(by: { $0.level < $1.level })
            where (enemy.depth?.max ?? 0) > 0 {
                func expected(_ id: String) -> Double {
                    enemy.loot.filter { $0.itemId == id }
                        .reduce(0.0) { $0 + $1.chance * $1.meanQuantity }
                }
                let meat = expected("food.raw_meat"), hide = expected("mat.hide")
                let mult = archetypes[enemy.archetype]?.lootMultiplier ?? 1
                // Every other row is a trophy (spec-bestiary.md §15), named in
                // the table's own order with what a kill returns on average.
                var trophyIds: [String] = []
                for row in enemy.loot where row.itemId != "food.raw_meat" && row.itemId != "mat.hide"
                    && !trophyIds.contains(row.itemId) {
                    trophyIds.append(row.itemId)
                }
                let trophy = trophyIds.isEmpty ? "—" : trophyIds
                    .map { String(format: "`%@` %.2f", $0, expected($0)) }
                    .joined(separator: ", ")
                out.append(String(format: "| `%@` | %d | %@ | ×%.1f | %.2f | %.1f | %.2f | %.1f | %.2f | %@ |",
                                  enemy.id, enemy.level, enemy.archetype, mult,
                                  meat, meat * Double(meatVigor),
                                  hide, hide * (sell["mat.hide"] ?? 0), hide * mult, trophy))
            }
            out.append("")
            out.append("`lootMult` does not apply today — no award site reads it, so `hide`")
            out.append("is what the table says regardless of archetype. `hide ×mult` is what")
            out.append("the same row would yield if the multiplier scaled QUANTITY, which is")
            out.append("the only factor that survives: scaling `chance` saturates at 1.0, and")
            out.append("rounding a quantity of 1 collapses ×0.5/×1.0/×1.2/×1.7 into 1 or 2.")
            out.append("`trophy` is every other row (`spec-bestiary.md` §15) with what a kill")
            out.append("returns of it on average.")
        }

        // Where iron comes from (2026-12-23, `spec-master-smelts.md` §5), with
        // what the step to the workshop's tier asks of it.
        if let smelt = content.master?.smelt, let recipe = content.recipes.first(where: { $0.id == smelt.recipeId }) {
            let iron = recipe.output.itemId
            let asked = content.estateUpgrades.progression.first { $0.toTier == EstateTierGates.workshop }?
                .inputs.first { $0.itemId == iron }?.quantity ?? 0
            func cell(_ silver: Double, _ inputs: [RecipeIngredientDTO], times: Int) -> String {
                ([silver > 0 ? String(format: "%.0f 🪙", silver * Double(times)) : nil]
                    + inputs.map { "\($0.quantity * times) `\($0.itemId)`" }).compactMap { $0 }.joined(separator: " + ")
            }
            let his = recipe.inputs.filter { smelt.asks(for: $0.itemId) }
            out.append("")
            out.append("**Where a piece of iron comes from** — and the \(asked) of the step to T\(EstateTierGates.workshop)")
            out.append("")
            out.append("| from | a piece | the step's \(asked) |")
            out.append("|---|---|---|")
            if let price = buy[iron] { out.append("| the trader | \(cell(price, [], times: 1)) | \(cell(price, [], times: asked)) |") }
            out.append("| the Master | \(cell(Double(smelt.silver), his, times: 1)) | \(cell(Double(smelt.silver), his, times: asked)) |")
            out.append("| the player's workshop, from T\(EstateTierGates.workshop) | \(cell(0, recipe.inputs, times: 1)) | — |")
        }

        // The Treasury (2026-10-11): the second currency's only sink. Zlatnyks
        // enter by the owner's hand, never from play, so there is no faucet row.
        out.append("")
        out.append("**The Treasury** — what zlatnyks buy, in the order it lists them")
        out.append("")
        out.append("| entry | kind | zlatnyks |")
        out.append("|---|---|---|")
        for item in content.treasuryItems {
            // A hire is priced by its lengths (`spec wagon` prints them).
            let price = TreasuryKind(rawValue: item.kind)?.isHire == true ? "by length" : "\(item.price)"
            out.append("| `\(item.id)` | `\(item.kind)` | \(price) |")
        }
        return out.joined(separator: "\n")
    }

    // MARK: - The opening

    /// Levels below the estate's first upgrade, priced at every depth.
    ///
    /// The only spec table that ROLLS rather than solves. What a fight costs in
    /// Vigor is a distribution and not a closed form, so this one runs the same
    /// `FightSimulator` the balance sweep runs, at the same default sample size
    /// and the same seed — `simulate`'s own opening section and this table are
    /// therefore the same numbers in two formats, which is the only arrangement
    /// under which a spec can quote one of them.
    public static func opening(content: GameContent, runs: Int, seed: UInt64) -> String {
        guard let result = OpeningLedger.measure(content: content, runs: runs, seed: seed)
        else { return "nothing to price — the bundle has no estate ladder, zones or tuning" }
        var out: [String] = []
        out.append("**The opening** — levels 1–\(result.endsAtLevel - 1), before the first estate upgrade")
        out.append("")
        out.append(String(format: "%d XP to reach level %d against a stock of %.0f Vigor — the starting pool plus",
                          result.xpNeeded, result.endsAtLevel, result.stock))
        out.append(String(format: "every level-up grant, with a kill costing %.1f rooms of walking plus the fight.",
                          result.stepsPerEncounter))
        out.append("`trail` is what the walk feeds you: foraged food, plus anything a kill drops")
        out.append("edible AS FOUND. A kill's raw meat is not that — every recipe for it is a")
        out.append("kitchen recipe, and the kitchen is a room of the estate this stretch ends by")
        out.append("unlocking — `if cooked` is the size of what that gate holds back. Silver is")
        out.append("never spent here either, so every row is a floor and not an estimate.")
        // The plot every estate starts with (2026-11-01) feeds this stretch by
        // the hour, which a table by the kill cannot hold — named, left out.
        let home = FoodBudget.best(slots: FoodBudget.slots(tier: 1, upgrades: content.estateUpgrades),
                                   harvestsPerDay: FoodBudget.defaultHarvestsPerDay, content: content)
        if home.vigor > 0 {
            out.append(String(format: "Nor is the plot every estate starts with (`%@`): %.0f Vigor a day at %.0f harvests,",
                              home.mix.joined(separator: "` + `"), home.vigor, FoodBudget.defaultHarvestsPerDay))
            out.append("an income by the hour that a table by the kill cannot hold.")
        }
        out.append("")
        out.append("| km | mob levels | XP/kill | vigor/kill | win | kills | trail | spent | walk in | **net** | if cooked |")
        out.append("|---|---|---|---|---|---|---|---|---|---|---|")
        for depth in result.depths {
            out.append(String(format: "| %d | %@ | %.1f | %.1f | %.0f%% | %.1f | %.0f | %.0f | %.0f | **%+.0f** | %+.0f |",
                              depth.km, depth.mobLevels.map(String.init).joined(separator: ","),
                              depth.xpPerKill, depth.vigorPerKill, depth.winRate, depth.kills,
                              depth.trailFood, depth.spent, depth.approach,
                              depth.net, depth.netIfCooked))
        }
        if let best = result.best {
            out.append("")
            out.append(String(format: "Cheapest depth a player can actually HOLD (win ≥ %.0f%%): **km %d**, at %+.0f Vigor.",
                              OpeningLedger.survivableWinRate, best.km, best.net))
        }
        return out.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func format(_ value: Int) -> String {
        let s = String(value)
        guard s.count > 3 else { return s }
        var out = ""
        for (index, character) in s.enumerated() {
            if index > 0 && (s.count - index) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return out
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%g", value)
    }
}
