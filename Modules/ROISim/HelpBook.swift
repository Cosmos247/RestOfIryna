//
//  HelpBook.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  The player's guide, rendered (`content/spec/spec-help.md`): the words from the
//  locale files, every number and list from the live content. A typed number
//  goes stale with the next `/reload`, and nothing would say so — the guide was
//  first drafted as a web page and moved into the bot for exactly that.
//
//  Three kinds of placeholder stand in a text:
//  • `{name}` — a value from `values()`: a price, a level, or a whole list whose
//    rows are drawn through `HelpPages.Row`;
//  • `{=key}` — another locale key, so a button is named by its own label and a
//    renamed one renames itself here;
//  • `%{name}` inside such a borrowed key — filled from the same values, which is
//    how the gear sheet's and the Arena's own rules are quoted, not retold.
//
//  It is `{name}` and not Lingo's `%{name}` because Lingo drops every `%{…}` that
//  follows a multi-unit emoji (`.memory/localization.md`), and a guide is full of
//  them. The book fills its placeholders itself, so an emoji may stand anywhere.
//
//  Pure on purpose: no Telegram and no Lingo, so `HelpTests` renders every page
//  in both languages and fails on a placeholder nothing fills.
//

import Foundation
import ROIContent

public struct HelpBook {

    /// How the reader's locale speaks. The bot answers through Lingo, the tests
    /// through `LocaleIndex`.
    public struct Voice {
        /// The raw text of a key, nothing interpolated.
        public let text: (String) -> String
        /// The text of a key with a form for every count (`.one` / `.few` / `.many`).
        public let counted: (String, Int) -> String
        /// A duration in seconds, as every other screen prints it.
        public let time: (Int) -> String
        public let decimalSeparator: String

        public init(text: @escaping (String) -> String,
                    counted: @escaping (String, Int) -> String,
                    time: @escaping (Int) -> String,
                    decimalSeparator: String) {
            self.text = text
            self.counted = counted
            self.time = time
            self.decimalSeparator = decimalSeparator
        }
    }

    private let content: GameContent
    private let tuning: TuningBundleDTO
    private let voice: Voice
    /// The expedition lengths the picker offers, in authored minutes.
    private let passiveMinutes: [Int]
    /// How many recipes the journal keeps.
    private let noteCapacity: Int

    /// Nil when the content carries no tuning — a hand-built fixture only; the
    /// bot refuses such a bundle at boot.
    public init?(content: GameContent, passiveMinutes: [Int], noteCapacity: Int, voice: Voice) {
        guard let tuning = content.tuning else { return nil }
        self.content = content
        self.tuning = tuning
        self.voice = voice
        self.passiveMinutes = passiveMinutes
        self.noteCapacity = noteCapacity
    }

    // MARK: - The pages

    public func menu() -> String {
        page(title: HelpPages.menuTitleKey, body: HelpPages.menuBodyKey)
    }

    public func page(_ section: HelpSection) -> String {
        page(title: section.titleKey, body: section.bodyKey)
    }

    /// A topic's page. A topic whose list runs to several pages (`parts`) shows
    /// part `part` of it — clamped, so an old button past the end opens the last
    /// — under its title and that part's name: «🐾 Звірі · 1–10 км». The text
    /// around the list stands on every page.
    public func page(_ section: HelpSection, topic: String, part: Int = 0) -> String {
        let body = voice.text(section.bodyKey(of: topic))
        var title = voice.text(section.titleKey(of: topic))
        var values = values()
        // No parts — a forest of bands with no beast in it, content the validator
        // only warns about — draws the list as it stands (empty), never parts[-1].
        if let list = pagedList(in: body), !list.parts.isEmpty {
            let index = Swift.min(Swift.max(0, part), list.parts.count - 1)
            values[list.name] = list.parts[index].rows
            if list.parts.count > 1 { title += " · " + list.parts[index].title }
        }
        return "<b>\(title)</b>\n\n" + fill(body, values)
    }

    /// The names of a topic's pages, in order — what the arrows under it say.
    /// Empty for a topic that fits one page.
    public func parts(_ section: HelpSection, topic: String) -> [String] {
        guard let list = pagedList(in: voice.text(section.bodyKey(of: topic))), list.parts.count > 1 else { return [] }
        return list.parts.map(\.label)
    }

    private func page(title: String, body: String) -> String {
        "<b>\(voice.text(title))</b>\n\n" + fill(voice.text(body), values())
    }

    // MARK: - Lists on several pages (2026-12-19)

    /// One page of a list too long for one screen: what the arrows that lead to
    /// it say, what its title adds («🐾 Звірі · 1–10 км», «🏡 Рівні маєтку ·
    /// 1–5» — the title already says «рівні»), and its rows.
    struct ListPart {
        let label: String
        let title: String
        let rows: String

        init(label: String, title: String? = nil, rows: String) {
            self.label = label
            self.title = title ?? label
            self.rows = rows
        }
    }

    /// The estate's levels a page holds — the owner, 2026-12-19: «Зроби 2 сторінки
    /// 5 і 2, бо потім буде більше рівнів маєтку». A new level opens a page of
    /// its own when the last one is full.
    static let estateLevelsPerPage = 5

    /// The paged list a body prints, if it prints one. The beasts and the
    /// estate's levels — the two lists that read as a wall on one screen
    /// (the owner, 2026-12-19: «Важко сприймається інформація»).
    private func pagedList(in body: String) -> (name: String, parts: [ListPart])? {
        let names = Set(Self.unfilled(in: body))
        if names.contains("creatures") { return ("creatures", creatureParts()) }
        if names.contains("estate") { return ("estate", estateParts()) }
        return nil
    }

    // MARK: - Filling

    /// What `text` still asks for after filling: the names nothing answers.
    /// Empty on every shipped page, which is what the tests hold it to.
    public static func unfilled(in text: String) -> [String] {
        var names: [String] = []
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            names.append(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return names
    }

    private func fill(_ template: String, _ values: [String: String]) -> String {
        var text = template
        // Borrowed keys first: what they say may ask for values of its own.
        for name in Set(Self.unfilled(in: template)) where name.hasPrefix("=") {
            text = text.replacingOccurrences(of: "{\(name)}", with: voice.text(String(name.dropFirst())))
        }
        for name in Set(Self.unfilled(in: text)) {
            guard let value = values[name] else { continue }
            text = text.replacingOccurrences(of: "%{\(name)}", with: value)
                .replacingOccurrences(of: "{\(name)}", with: value)
        }
        return text
    }

    private func row(_ row: HelpPages.Row, _ values: [String: String]) -> String {
        fill(voice.text(row.key), values)
    }

    private func rows<T>(_ list: [T], separator: String = "\n", _ draw: (T) -> String) -> String {
        list.map(draw).joined(separator: separator)
    }

    // MARK: - Naming things

    private func icon(_ itemId: String) -> String { content.itemsById[itemId]?.icon ?? "" }

    private func name(_ itemId: String) -> String {
        content.itemsById[itemId].map { voice.text($0.nameKey) } ?? itemId
    }

    /// «🌰 Лісові горіхи».
    private func label(_ itemId: String) -> String {
        [icon(itemId), name(itemId)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// «сире м'ясо, шкура, ікло» with a capital first letter, for a creature's
    /// drops.
    private func sentence(_ itemIds: [String]) -> String {
        let joined = itemIds.map { name($0).lowercased() }.joined(separator: ", ")
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }

    private func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))" }

    /// 1.5 → «1,5», 2.0 → «2».
    private func decimal(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10)\(voice.decimalSeparator)\(tenths % 10)"
    }

    /// A `gameTime` value as the player lives it: authored at scale 1, divided by
    /// the scale.
    private func gameTime(_ seconds: Double) -> String {
        voice.time(Int((seconds / Swift.max(tuning.time.scale, 0.001)).rounded()))
    }

    /// A fight's wear, in the gear sheet's own words.
    private func wear(_ budget: Double) -> String {
        let shape = WearMath.shape(of: budget)
        guard shape.chancePercent > 0 else { return "\(shape.always)" }
        let chance = "\(shape.chancePercent)%"
        guard shape.always > 0 else { return fill(voice.text("gear.wear.chance"), ["percent": chance]) }
        return fill(voice.text("gear.wear.whole_or_more"),
                    ["whole": "\(shape.always)", "more": "\(shape.always + 1)", "percent": chance])
    }

    // MARK: - The values

    private func values() -> [String: String] {
        var v: [String: String] = [:]
        character(&v)
        forest(&v)
        combat(&v)
        gear(&v)
        estate(&v)
        capital(&v)
        players(&v)
        return v
    }

    private func amount(_ kind: ItemEffectDTO.Kind, of itemId: String) -> Int {
        content.itemsById[itemId]?.effects.first { $0.kind == kind }?.amount ?? 0
    }

    private func character(_ v: inout [String: String]) {
        let drain = tuning.vigor.drain
        let pool = tuning.progression.vigorPool
        v["maxLevel"] = "\(tuning.progression.maxLevel)"
        v["vigorBase"] = "\(pool.base)"
        v["vigorPerLevel"] = "\(pool.perLevel)"
        // The XP of a beast the player has outgrown (2026-12-25), or nothing
        // while the rule is off (`perLevel` 0).
        let gap = tuning.progression.xpLevelDiff
        v["outgrown"] = gap.perLevel > 0
            ? "\n\n" + row(.outgrown, ["free": "\(gap.freeLevels)", "step": percent(gap.perLevel), "floor": percent(gap.min)])
            : ""
        v["roamingNote"] = tuning.exploration.roaming.each > 0 ? "\n\n" + row(.roamingNote, [:]) : ""
        v["outgrownNote"] = gap.perLevel > 0 ? "\n\n" + row(.outgrownNote, [:]) : ""
        v["critTimes"] = decimal(tuning.combat.critMultiplier)
        v["step"] = "\(drain.walkRoom)"
        v["attack"] = "\(drain.combatAttack)"
        v["defend"] = "\(drain.combatDefend)"
        v["fleeCost"] = "\(drain.combatFlee)"
        v["fleeMageCost"] = "\(drain.combatFlee + (flee("mage")?.extraVigor ?? 0))"
        let techniques = tuning.combat.specialAttack.map(\.vigor)
            + tuning.combat.specialDefense.byClass.map(\.vigor)
            + tuning.combat.stances.byId.map(\.activationVigor)
        v["techMin"] = techniques.min().map(String.init)
        v["techMax"] = techniques.max().map(String.init)
        // «🍞 Королівський пайок» (2026-12-22), or nothing: the discounted prices
        // by the game's own rounding, the mage's flee and its surcharge one spend.
        v["ration"] = tuning.vigor.ration.map { ration in
            func cost(_ base: Int) -> Int { MealMath.discountedCost(Double(base), percentOff: ration.percentOff) }
            return row(.ration, [
                "tier": "\(ration.maxEstateTier + 1)",
                "step": "\(cost(drain.walkRoom))",
                "attack": "\(cost(drain.combatAttack))",
                "flee": "\(cost(drain.combatFlee))",
                "fleeMage": "\(cost(drain.combatFlee + (flee("mage")?.extraVigor ?? 0)))"
            ]) + "\n\n"
        } ?? ""
        v["hungerHp"] = percent(tuning.vigor.starvation.hpDrainPercent)
        v["hungerStats"] = percent(tuning.vigor.starvation.statPenalty)
        let regen = tuning.vigor.healing.regenPerMinute
        v["regen"] = percent(regen)
        v["fullHeal"] = regen > 0 ? voice.time(Int((60 / regen).rounded())) : nil
        v["nickMin"] = "\(PlayerNameRules.nicknameLength.lowerBound)"
        v["nickMax"] = "\(PlayerNameRules.nicknameLength.upperBound)"

        // Eaten as found: the trader's foods that feed without a kitchen. A
        // holiday's dish is not his, so it never joins the list.
        let raw = (content.trader?.listings ?? []).map(\.itemId).filter { amount(.restoreVigor, of: $0) > 0 }
        v["rawFood"] = rows(raw) {
            row(.food, ["icon": icon($0), "name": name($0), "vigor": "\(amount(.restoreVigor, of: $0))"])
        }
        let dishes = content.recipes.filter { $0.category == "kitchen" }.map { amount(.restoreVigor, of: $0.output.itemId) }
        v["dishMin"] = dishes.min().map(String.init)
        v["dishMax"] = dishes.max().map(String.init)
    }

    private func forest(_ v: inout [String: String]) {
        let exploration = tuning.exploration
        let passive = tuning.time.gameTime.passiveExpedition
        v["passive"] = rows(passiveMinutes) { minutes in
            let km = PassiveRoute.depth(strides: PassiveRoute.strides(minutes: minutes, unitsPerStep: passive.unitsPerStep))
            return row(.passive, ["time": gameTime(Double(minutes) * passive.secondsPerUnit), "km": "\(Swift.max(1, km))"])
        }
        v["passiveDay"] = gameTime(Double(exploration.passive.dailyBudgetMinutes) * passive.secondsPerUnit)
        v["passiveXp"] = percent(exploration.passive.xpMultiplier)
        v["retreat"] = percent(exploration.passive.retreatBelowHpPercent)
        v["rollover"] = "\(tuning.time.realTime.dayRolloverHour):00"
        v["trip"] = percent(exploration.tripDamagePercent)
        v["finds"] = (content.zones?.zones.first?.forage ?? []).map { label($0.itemId) }.joined(separator: ", ")
        v["herbs"] = (content.zones?.herbs ?? []).map { label($0.itemId) }.joined(separator: ", ")

        // The whole list; a page prints one part of it (`creatureParts`).
        v["creatures"] = creatureParts().map(\.rows).joined(separator: Self.entrySeparator)
    }

    /// A blank line between two entries of a long list (2026-12-19, the
    /// owner's variant A): each its own block, the second line in italics.
    private static let entrySeparator = "\n\n"

    /// The beasts the forest spawns, shallowest first.
    private var spawning: [EnemyDTO] {
        content.enemies
            .filter { ($0.depth?.max ?? 0) > 0 }
            .sorted { ($0.depth?.min ?? 0, $0.id) < ($1.depth?.min ?? 0, $1.id) }
    }

    private func creatureRow(_ enemy: EnemyDTO) -> String {
        let km = enemy.beyondHorizon
            ? row(.kmFrom, ["from": "\(enemy.depth?.min ?? 0)"])
            : row(.kmRange, ["from": "\(enemy.depth?.min ?? 0)", "to": "\(enemy.depth?.max ?? 0)"])
        // Its level and its ground, never its HP or ATK: those follow the
        // estate, and no screen announces that (the owner's word).
        return row(.creature, ["icon": enemy.icon, "name": voice.text(enemy.nameKey), "level": "\(enemy.level)",
                               "km": km, "xp": "\(enemy.xpReward)", "loot": sentence(enemy.loot.map(\.itemId))])
    }

    /// The beasts a page each by the forest's own bands (`zones.json`, 10 km
    /// apiece today — the owner's pick, 2026-12-19): a beast stands on the page
    /// of the band its ground STARTS in, one past the last band on the last
    /// page, and a band with none of them has no page. The last page reads
    /// «від 31 км»: the forest goes on past it.
    private func creatureParts() -> [ListPart] {
        let beasts = spawning
        let bands = (content.zones?.zones ?? []).map(\.depth).sorted { $0.min < $1.min }
        guard !bands.isEmpty else {
            return [ListPart(label: "", rows: rows(beasts, separator: Self.entrySeparator, creatureRow))]
        }
        var groups = Array(repeating: [EnemyDTO](), count: bands.count)
        for enemy in beasts {
            let km = enemy.depth?.min ?? 0
            groups[bands.lastIndex { $0.min <= km } ?? 0].append(enemy)
        }
        let filled = groups.indices.filter { !groups[$0].isEmpty }
        return filled.map { index in
            let band = bands[index]
            let label = index == filled.last
                ? row(.kmFrom, ["from": "\(band.min)"])
                : row(.kmRange, ["from": "\(band.min)", "to": "\(band.max)"])
            return ListPart(label: label, rows: rows(groups[index], separator: Self.entrySeparator, creatureRow))
        }
    }

    private func flee(_ cls: String) -> FleeTuningDTO? {
        tuning.combat.flee.byClass.first { $0.characterClass == cls }
    }

    private func combat(_ v: inout [String: String]) {
        let combat = tuning.combat
        v["levelGap"] = percent(combat.levelDiff.perLevel)
        v["parry"] = percent(combat.defendChipFraction)
        v["knife"] = percent(combat.defendChipFraction * combat.defend.archerChipMultiplier)
        v["spark"] = percent(combat.defendChipFraction * combat.defend.mageChipMultiplier)
        v["dodgeTimes"] = decimal(combat.defend.archerDodgeMultiplier)
        v["barrier"] = percent(1 - combat.defend.mageBarrierDamageFraction)
        v["fleeWarrior"] = flee("warrior").map { "\($0.chance)" }
        v["fleeArcher"] = flee("archer").map { "\($0.chance)" }
        v["fleeMage"] = flee("mage").map { "\($0.chance)" }
        v["fleeFails"] = "\(combat.flee.maxFailures)"

        v["trainingTier"] = "\(EstateTierGates.trainingGround)"
        func technique(_ kind: String) -> TechniqueTuningDTO? { combat.techniques.first { $0.kind == kind } }
        for (kind, prefix) in [("special_atk", "atk"), ("special_def", "def"), ("super", "super")] {
            v["\(prefix)Level"] = technique(kind).map { "\($0.requiredLevel)" }
            v["\(prefix)Twice"] = technique(kind).map { "\($0.secondUseAtLevel)" }
        }
        for attack in combat.specialAttack {
            switch attack.effect {
            case .armourBreak(let rounds): v["breakRounds"] = "\(rounds)"
            case .burn(let rounds, _):     v["burnRounds"] = "\(rounds)"
            case .guaranteedCrit:          break
            }
        }
        v["veilTimes"] = decimal(combat.specialDefense.shadowVeilDodgeMultiplier)
        v["reflect"] = percent(combat.specialDefense.mirrorWardReflectFraction)
        v["stanceRounds"] = "\(combat.stances.durationRounds)"
    }

    private func gear(_ v: inout [String: String]) {
        let ladder = content.weaponLaddersByItemId.values.sorted { $0.itemId < $1.itemId }.first?.tiers ?? []
        v["weaponTiers"] = "\(ladder.count)"
        v["weaponLevels"] = ladder.dropFirst().map { "\($0.gateLevel)" }.joined(separator: ", ")

        if let master = content.master {
            v["lesson"] = "\(master.weaponLessonSilver)"
            if let smelt = master.smelt, let recipe = content.recipes.first(where: { $0.id == smelt.recipeId }) {
                v["masterSmelt"] = "\(smelt.silver)"
                v["smeltLesson"] = "\(smelt.lessonSilver)"
                v["smeltLessonTakes"] = recipe.inputs.map(quantity).joined(separator: " + ")
                v["masterOre"] = recipe.inputs.filter { smelt.asks(for: $0.itemId) }.map(quantity).joined(separator: " + ")
            }
            v["armor"] = rows(master.armorForSale) {
                row(.price, ["icon": icon($0.itemId), "name": name($0.itemId), "silver": "\($0.priceSilver)"])
            }
            v["enchantMax"] = "\(master.enchantCap)"
            v["enchant"] = rows(master.enchantSteps) {
                row(.enchant, ["level": "\($0.level)", "silver": "\($0.silver)", "icon": icon($0.materialId),
                               "material": name($0.materialId), "count": "\($0.materialQty)"])
            }
            v["repair"] = percent(master.repairCostFraction)
            v["weaponRepair"] = decimal(master.weaponRepairPerPoint)

            // The sets his armour belongs to, in the order he lists it.
            var setIds: [String] = []
            for id in master.armorForSale.compactMap({ content.itemsById[$0.itemId]?.setId }) where !setIds.contains(id) {
                setIds.append(id)
            }
            let sets = setIds.compactMap { id in content.gearSets.first { $0.id == id } }
            v["setBonus"] = rows(sets) { set in
                let total = content.items.filter { $0.setId == set.id }.count
                return rows(set.bonuses) {
                    row(.set, ["pieces": "\($0.pieces)", "total": "\(total)", "stats": stats($0.effect)])
                }
            }
        }

        let economy = tuning.economy.gear
        // Named as the gear sheet's sentences ask for them.
        v["win"] = wear(economy.wearBudget.victory)
        v["flee"] = wear(economy.wearBudget.flee)
        v["death"] = wear(economy.wearBudget.defeat)
        v["shave"] = "\(economy.repairMaxShave)"

        let bag = content.bags
        v["bagStart"] = bag.capacities.first.map(String.init)
        v["bagSizes"] = bag.capacities.dropFirst().map(String.init).joined(separator: ", ")
        v["bagTier"] = bag.progression.first.map { "\($0.requiredEstateLevel)" }
    }

    private func stats(_ effect: SetBonusEffectDTO) -> String {
        switch effect {
        case .gearMultiplier(let times):
            return "×\(decimal(times))"
        case .flatStats(let s):
            return [("⚔️", s.attack, "profile.attack"), ("🛡", s.defense, "profile.defense"),
                    ("❤️", s.hp, "profile.health"), ("💥", s.crit, "profile.crit"),
                    ("💨", s.dodge, "profile.dodge"), ("🎯", s.accuracy, "profile.accuracy")]
                .filter { $0.1 != 0 }
                .map { "\($0.0) \(voice.text($0.2)) +\($0.1)" }
                .joined(separator: ", ")
        }
    }

    /// One level of the estate: its name, the player level it asks, what it opens.
    private func estateRow(_ tier: Int) -> String {
        let caps = tuning.progression.warehouseCapByEstateLevel
        let granted = (content.plots?.types ?? []).first(where: \.granted)
        let rooms = [EstateTierGates.kitchen: "estate.kitchen", EstateTierGates.workshop: "estate.workshop",
                     EstateTierGates.trainingGround: "estate.training.title"]
        var opens = [rooms[tier].map(voice.text), caps.indices.contains(tier - 1) ? "📦 \(caps[tier - 1])" : nil]
        if tier == 1 { opens.insert(granted.map(plotLabel), at: 0) }
        let values = ["tier": "\(tier)", "name": voice.text("estate.tier.\(tier).name"),
                      "opens": opens.compactMap { $0 }.joined(separator: ", ")]
        guard let step = content.estateUpgrades.progression.first(where: { $0.toTier == tier }) else {
            return row(.estateFirst, values)
        }
        return row(.estate, values.merging(["level": "\(step.requiredPlayerLevel)"]) { $1 })
    }

    /// The estate's levels, `estateLevelsPerPage` a page: «рівні 1–5», then
    /// «рівні 6–7» — or «рівень 6» for a page that holds one.
    private func estateParts() -> [ListPart] {
        let tiers: [Int] = Array(1...Swift.max(1, content.estateUpgrades.maxTier))
        return stride(from: 0, to: tiers.count, by: Self.estateLevelsPerPage).map { start in
            let chunk: [Int] = Array(tiers[start..<Swift.min(start + Self.estateLevelsPerPage, tiers.count)])
            let low: Int = chunk[0], high: Int = chunk[chunk.count - 1]
            let label = low == high
                ? row(.partLevel, ["from": "\(low)"])
                : row(.partLevels, ["from": "\(low)", "to": "\(high)"])
            return ListPart(label: label, title: low == high ? "\(low)" : "\(low)–\(high)",
                            rows: rows(chunk, separator: Self.entrySeparator, estateRow))
        }
    }

    private func estate(_ v: inout [String: String]) {
        let granted = (content.plots?.types ?? []).first(where: \.granted)
        v["hazel"] = granted.map(plotLabel)
        // The whole list; a page prints one part of it (`estateParts`).
        v["estate"] = estateParts().map(\.rows).joined(separator: Self.entrySeparator)
        v["kitchenTier"] = "\(EstateTierGates.kitchen)"
        v["workshopTier"] = "\(EstateTierGates.workshop)"

        if let plots = content.plots {
            v["plotFill"] = gameTime(Double(plots.fillIntervals) * tuning.time.gameTime.plotIntervalSeconds)
            v["plotMax"] = plots.types.map(\.levels.count).max().map(String.init)
            v["plots"] = rows(plots.types.filter(\.produces)) { type in
                row(.plot, ["icon": type.icon, "name": voice.text("plot.type.\(type.type).name"), "goods": goods(of: type)])
            }
            // The first plot level that yields ore, for the iron question.
            v["oreLevel"] = plots.types.compactMap { type in
                type.levels.firstIndex { $0.yield.contains { $0.itemId == "mat.iron_ore" } }.map { $0 + 1 }
            }.min().map(String.init)
        }

        v["starterDishes"] = content.recipes.filter { content.starterRecipeIds.contains($0.id) }
            .map { label($0.output.itemId) }.joined(separator: ", ")
        v["forge"] = rows(content.recipes.filter { ["furnace", "forge"].contains($0.category) }) { recipe in
            "• " + recipe.inputs.map(quantity).joined(separator: " + ") + " → " + quantity(recipe.output)
        }
        v["notes"] = "\(noteCapacity)"
    }

    private func plotLabel(_ type: PlotTypeDTO) -> String {
        "\(type.icon) \(voice.text("plot.type.\(type.type).name"))"
    }

    /// What a plot gives at its first level, and what a later level adds.
    private func goods(of type: PlotTypeDTO) -> String {
        let first = (type.levels.first?.yield ?? []).map(\.itemId)
        let base = first.map(label).joined(separator: ", ")
        for (index, level) in type.levels.enumerated() {
            let added = level.yield.map(\.itemId).filter { !first.contains($0) }
            guard !added.isEmpty else { continue }
            return row(.plotLater, ["goods": base, "level": "\(index + 1)",
                                    "more": added.map(label).joined(separator: ", ")])
        }
        return base
    }

    /// «4× 🟤 Залізна руда».
    private func quantity(_ input: RecipeIngredientDTO) -> String { "\(input.quantity)× \(label(input.itemId))" }

    private func capital(_ v: inout [String: String]) {
        v["road"] = gameTime(Double(tuning.time.gameTime.travelMinutes) * 60)
        let listings = content.trader?.listings ?? []
        v["ironPrice"] = listings.first { $0.itemId == "mat.iron" }?.buyPacketSilver.map(String.init)
        v["traderBuysOnly"] = listings.filter { $0.buyPacketSilver == nil }
            .map { "\(label($0.itemId)), 🪙 \($0.sellPacketSilver)" }.joined(separator: "; ")
        v["nutVigor"] = (content.plots?.types.first(where: \.granted)?.levels.first?.yield.first?.itemId)
            .map { "\(amount(.restoreVigor, of: $0))" }

        if let tavern = content.tavern {
            v["tavernMin"] = tavern.food.map(\.priceSilver).min().map(String.init)
            v["tavernMax"] = tavern.food.map(\.priceSilver).max().map(String.init)
            v["wagers"] = tavern.wagerTiers.map(String.init).joined(separator: " / ")
        }
        if let fortune = content.fortune {
            v["cardPrice"] = "\(fortune.drawPrice)"
            v["dispelPrice"] = "\(fortune.dispelPrice)"
            v["secondPrice"] = "\(fortune.secondDrawPrice)"
            v["cardTime"] = voice.time(Int(fortune.buffDurationSeconds))
            v["tellerBuys"] = rows(fortune.buys) { "\(label($0.itemId)) — 🪙 \($0.silver)" }
        }
        v["tinctures"] = rows(content.recipes.filter { $0.category == "tincture" }, separator: "\n\n") { recipe in
            let inputs = recipe.inputs.map { "\($0.quantity)× \(label($0.itemId))" }.joined(separator: " + ")
            return row(.tincture, ["icon": icon(recipe.output.itemId), "name": name(recipe.output.itemId),
                                   "effect": effects(of: recipe.output.itemId), "inputs": inputs,
                                   "silver": "\(recipe.silverFee ?? 0)"])
        }
        if let wagon = content.wagon {
            v["wagonCap"] = "\(wagon.capacity)"
            v["wagonRoad"] = gameTime(Double(wagon.travelMinutes) * 60)
            v["wagonPrices"] = rows(wagon.lengths, draw)
        }
        if let horse = content.horse {
            v["horseRoad"] = gameTime(Double(horse.travelSeconds))
            v["horsePrices"] = rows(horse.lengths, draw)
        }
        // The Brychka (2026-12-17, `spec-brychka.md`): its road and its
        // cheapest length, as the Chancellery lists it.
        if let brychka = content.brychka {
            v["brychkaRoad"] = gameTime(Double(brychka.travelSeconds))
            v["brychkaFrom"] = brychka.lengths.map(\.zlatnyks).min().map(String.init)
        }
        // The Skakun (2026-12-17, `spec-skakun.md`), the same way.
        if let skakun = content.skakun {
            v["skakunRoad"] = gameTime(Double(skakun.travelSeconds))
            v["skakunFrom"] = skakun.lengths.map(\.zlatnyks).min().map(String.init)
        }
        v["classChange"] = content.treasuryItems
            .first { $0.kind == TreasuryKind.classChange.rawValue }.map { "\($0.price)" }
        // The rename charters (2026-12-16, `spec-chancellery.md`).
        v["nameChange"] = content.treasuryItems
            .first { $0.kind == TreasuryKind.nameChange.rawValue }.map { "\($0.price)" }
        v["estateNameChange"] = content.treasuryItems
            .first { $0.kind == TreasuryKind.estateNameChange.rawValue }.map { "\($0.price)" }
        // The Compass (2026-12-17, `spec-compass.md`).
        v["compassPrice"] = content.treasuryItems
            .first { $0.kind == TreasuryKind.compass.rawValue }.map { "\($0.price)" }
        v["lastDecree"] = content.kingDecrees.map(\.level).max().map(String.init)
    }

    private func draw(_ length: WagonLengthDTO) -> String {
        row(.hire, ["length": hireLength(length.minutes), "silver": "\(length.silver)"])
    }

    /// «1 год», «7 днів» — the stable's own words.
    private func hireLength(_ minutes: Int) -> String {
        if minutes % 1440 == 0 {
            let days = minutes / 1440
            return fill(voice.counted("wagon.length.days", days), ["n": "\(days)"])
        }
        if minutes % 60 == 0 { return fill(voice.text("wagon.length.hours"), ["n": "\(minutes / 60)"]) }
        return fill(voice.text("wagon.length.minutes"), ["n": "\(minutes)"])
    }

    /// The locale line is Lingo's (`%{percent}`), shared with the bot's screens.
    private func spareChance(_ percent: Int) -> String {
        voice.text("vigor.chance.spare").replacingOccurrences(of: "%{percent}", with: "\(percent)")
    }

    /// A tincture's effects as the bag's card phrases them.
    private func effects(of itemId: String) -> String {
        (content.itemsById[itemId]?.effects ?? []).map { effect in
            switch effect.kind {
            case .restoreVigor:        return "🍖 " + fill(voice.text("inventory.card.vigor"), ["amount": "\(effect.amount)"])
            case .restoreVigorPercent: return "🍖 " + fill(voice.text("inventory.card.vigor"), ["amount": "\(effect.amount)%"])
            case .restoreHP:           return "❤️ " + fill(voice.text("inventory.card.hp"), ["amount": "\(effect.amount)"])
            case .restoreHPPercent:    return "❤️ " + fill(voice.text("inventory.card.hp"), ["amount": "\(effect.amount)%"])
            case .sleepWard:           return "🌸 " + voice.text("inventory.card.sleep_ward")
            case .vigorThrift:
                return spareChance(effect.amount) + " · \(voice.time(effect.seconds ?? 0))"
            }
        }.joined(separator: " · ")
    }

    private func players(_ v: inout [String: String]) {
        if let market = content.market {
            v["marketFee"] = "\(market.listingFee)"
            v["marketLots"] = "\(market.maxActiveLots)"
        }
        if let arena = content.arena {
            v["stakes"] = arena.stakeTiers.map(String.init).joined(separator: " / ")
            v["turn"] = voice.time(Int(arena.turnSeconds))
            v["missed"] = "\(arena.maxMissedTurns)"
            v["duelCap"] = "\(arena.dailyFightCap)"
            v["startHonor"] = "\(arena.startingHonor)"
            // Named as the Arena's own rules ask for them.
            v["riposte"] = percent(arena.duel.riposteFraction)
            v["tithe"] = "\(arena.tithePercent)"
            v["leagues"] = rows(arena.leagues.sorted { $0.fromHonor < $1.fromHonor }) {
                row(.league, ["name": voice.text($0.key), "honor": "\($0.fromHonor)"])
            }
        }
        if let guild = content.guild {
            v["guildLevel"] = "\(guild.foundLevelGate)"
            v["guildCost"] = "\(guild.foundCost)"
            v["guildJoin"] = "\(guild.joinLevelGate)"
            v["guildTag"] = "\(guild.tagLength)"
            v["guildTop"] = "\(guild.levels.count)"
            v["guildTable"] = "\(guild.tableLevel)"
            v["guildBoard"] = "\(guild.boardLevel)"
            v["guildPot"] = "\(guild.potPortions)"
            v["guildTaskSilver"] = "\(guild.taskSilver)"
            v["guildTaskCap"] = "\(guild.taskCapShares)"
            v["guildHouses"] = rows(Array(guild.levels.enumerated())) {
                row(.guildHouse, ["level": "\($0.offset + 1)", "members": "\($0.element.memberCap)",
                                  "officers": "\($0.element.maxOfficers)", "vault": "\($0.element.vaultUnitCap)"])
            }
            v["guildTasks"] = rows(guild.tasks.filter { $0.kind != nil }) {
                row(.guildTask, ["name": voice.text("guild.task.\($0.id)"), "share": "\($0.share)",
                                 "half": "\(GuildTaskMath(share: $0.share, capShares: guild.taskCapShares, members: 1).half)"])
            }
        }
        v["friends"] = (content.referrals?.milestones).map { milestones in
            rows(milestones.sorted { $0.level < $1.level }) { milestone in
                let reward = ["🪙 \(milestone.silver)"] + milestone.items.map { "\(label($0.itemId)) ×\($0.count)" }
                return row(.friend, ["level": "\(milestone.level)", "reward": reward.joined(separator: ", ")])
            }
        }
        if let shop = content.starShop {
            v["packs"] = shop.packs.map(String.init).joined(separator: " / ")
            v["starsEach"] = "\(shop.starsPerZlatnyk)"
        }
    }
}
