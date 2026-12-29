//
//  ContentDigest.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Verification layer 3 for the catalog migration: a single hex digest over
//  everything the catalogs expose, computed the same way before and after the
//  Swift arrays are replaced by JSON.
//
//    swift run RestOfIryna --content-digest
//
//  Three halves, because three different things can break:
//
//  1. **Record fingerprints** — every stored property of every item, enemy,
//     recipe, ladder step, card and job, in catalog order, plus an accessor
//     replay for the derived reads (`nextStep`, `capForTier`, `durability`,
//     `stats`, `leagueKey`, `tithe`, `repairCost`, `icon`, `tuning`). The
//     accessor half exists because fingerprinting data does not verify the code
//     that reads it — `PlotCatalog.icon` and `MasterCatalog.repairCost` have no
//     backing array at all.
//  2. **Seeded `pickFor` replay** — 60 depths × 200 draws from a fixed seed.
//     `EnemyCatalog.pickFor` is `filter().randomElement()`, so the DECLARATION
//     ORDER of the roster decides which enemy a given roll returns. A reorder
//     that leaves every record byte-identical would still silently change every
//     encounter in the game; only a seeded replay catches that.
//  3. **Seeded `daily()` replay** — 200 users × 4 days × 3 NPCs. Same shape,
//     same reason: `QuestCatalog.daily` is
//     `pool[stableHash("<uuid>:<npc>:<day>") % pool.count]`, so pool order is
//     the assignment. Negative-tested — dropping the day from the hash key
//     leaves `records` byte-identical and moves this half alone.
//
//  Every dictionary a catalog exposes (`pools`, `t1Tunings`,
//  `WeaponUpgradeCatalog.progression`) is walked via `allCases` or a sorted key
//  list. Iterating one directly would make the digest differ between processes
//  and quietly destroy the whole comparison.
//
//  Full `RandomNumberGenerator` threading through `ExplorationService` /
//  `CombatService` is NOT needed here — the migration changes where catalog
//  data comes from, not how rolls resolve. That refactor stays a Phase 8
//  prerequisite for the simulator.
//

import Foundation

enum ContentDigest {

    /// Fixed seed and draw count. Changing either invalidates every recorded
    /// digest, so treat them as constants.
    private static let seed: UInt64 = 0x5245_4241_4C41_4E43   // "REBALANC"
    private static let drawsPerDepth = 200
    /// 40 until 2026-10-20, which left the forest from km 41 on — the bear's
    /// stretch and everything past the horizon at km 49 — out of the replay, so
    /// no digest could see km 50+ rolling nothing. 60 reaches past the horizon.
    private static let maxDepth = 60

    /// Daily-quest replay inputs. The stamps straddle a month boundary on
    /// purpose — `daily` hashes the stamp as a plain string, so nothing about
    /// the date is special, but a spread of them keeps one unlucky day from
    /// hiding a pool reorder behind a collision.
    private static let questDraws = 200
    private static let questStamps = ["2026-08-29", "2026-08-30", "2026-09-01", "2027-01-15"]

    static func run() {
        var digest = OutcomeDigest()

        for item in ItemCatalog.all { digest.combine(fingerprint(item)) }
        for enemy in EnemyCatalog.all { digest.combine(fingerprint(enemy)) }
        // The archetype table is a DICTIONARY on the snapshot, so it is walked
        // via `allCases` — iterating it directly would hash in seeded-hash
        // order and differ between processes.
        for kind in EnemyArchetype.allCases {
            digest.combine(kind.rawValue)
            guard let spec = EnemyCatalog.archetype(kind) else { digest.combine("-"); continue }
            digest.combine("r\(spec.rounds) hp\(spec.hpLossPercent) mit\(spec.mitigationPercent)")
            digest.combine("dodge\(spec.dodgePercent) crit\(spec.critPercent)")
            digest.combine("xp\(spec.xpMultiplier) loot\(spec.lootMultiplier)")
            digest.combine("weight\(spec.spawnWeight) floor\(spec.minLevel)")
        }
        // MARK: Phase 6 — rarity, sets, item budget
        for rarity in RarityCatalog.all {
            digest.combine("\(rarity.id) budget\(rarity.budgetMultiplier) value\(rarity.valueMultiplier) \(rarity.glyph)")
        }
        for set in GearSetCatalog.all {
            digest.combine("\(set.id) · \(set.nameKey)")
            for bonus in set.bonuses {
                switch bonus.effect {
                case .flatStats(let st):
                    digest.combine("\(bonus.pieces)pc flat \(st.attack)/\(st.defense)/\(st.hp)/\(st.crit)/\(st.dodge)/\(st.accuracy)")
                case .gearMultiplier(let m):
                    digest.combine("\(bonus.pieces)pc mult \(m)")
                }
            }
        }
        // The exchange rates. Hashed directly because nothing else reaches
        // them: `ItemBudget.points` returns an ALLOWANCE, and the rates only
        // enter when that allowance is spent — so doubling "one point buys 0.42
        // attack" would double every generated weapon without moving a single
        // other entry in this digest.
        let perPoint = Catalogs.current.budget.statPerPoint
        digest.combine("statPerPoint \(perPoint.attack)/\(perPoint.defense)/\(perPoint.hp)/"
                       + "\(perPoint.crit)/\(perPoint.dodge)/\(perPoint.accuracy)")
        // The reference kit, which is the only thing that reads the class
        // budget profiles. Hashing it covers the profiles AND the exchange
        // rates through the same call the acceptance check uses, so the printed
        // table and the digest can never disagree about what the model says.
        for cls in CharacterClass.allCases {
            for level in [1, 20, 40] {
                let kit = ItemBudget.referenceGear(for: cls, itemLevel: level)
                digest.combine("refKit \(cls.rawValue)@\(level): \(kit.attack)/\(kit.defense)/"
                               + "\(kit.hp)/\(kit.crit)/\(kit.dodge)/\(kit.accuracy)")
            }
        }
        // Replayed through the accessor rather than hashed as constants: the
        // slot weights are a dictionary, and the curve only means something
        // once a level, a slot and a rarity have gone through it together.
        for slot in EquipmentSlot.allCases {
            for level in [1, 20, 40] {
                for rarity in RarityCatalog.all.map(\.id) {
                    let points = ItemBudget.points(itemLevel: level, slot: slot, rarity: rarity)
                    digest.combine("budget \(slot.rawValue)@\(level)/\(rarity): \(points.map { String(format: "%.3f", $0) } ?? "-")")
                }
            }
        }
        for recipe in RecipeCatalog.all { digest.combine(fingerprint(recipe)) }
        for id in RecipeCatalog.starterRecipeIds.sorted() { digest.combine(id) }
        // NOT sorted: ties inside a tier fall to file order, so the order of the
        // ladder is content and a reorder has to move the digest.
        for unlock in RecipeCatalog.unlocks {
            digest.combine("unlock \(unlock.npc)|\(unlock.recipeId)|T\(unlock.minEstateTier)")
        }
        for id in WeaponUpgradeCatalog.progression.keys.sorted() {
            digest.combine(id)
            for (index, step) in (WeaponUpgradeCatalog.progression[id] ?? []).enumerated() {
                digest.combine("t\(index + 1) iLvl\(step.itemLevel) L\(step.requiredPlayerLevel)")
                digest.combine("\(step.stats.attack)/\(step.stats.defense)/\(step.stats.hp)/\(step.stats.crit)/\(step.stats.dodge)/\(step.stats.accuracy)")
                for input in step.inputs { digest.combine("\(input.itemId)x\(input.quantity)") }
            }
        }
        for durability in WeaponUpgradeCatalog.durabilityByTier { digest.combine(durability) }

        digest.combine(BagCatalog.maxTier)
        for capacity in BagCatalog.capacities { digest.combine(capacity) }
        for step in BagCatalog.progression { digest.combine(fingerprint(step)) }

        digest.combine(EstateUpgradeCatalog.maxTier)
        digest.combine("slots" + EstateUpgradeCatalog.plotSlotsByTier.map(String.init).joined(separator: "/"))
        for step in EstateUpgradeCatalog.progression { digest.combine(fingerprint(step)) }
        // The Training Ground ladder (2026-09-27): each level's technique, its
        // price, and the player-level floor it resolves to through combat.json —
        // the floor is read, not stored, so it is hashed as the building sees it.
        digest.combine("training \(EstateTierGates.trainingGround)/\(TrainingGroundCatalog.maxLevel)")
        for step in TrainingGroundCatalog.levels {
            digest.combine("\(step.level):\(step.technique):\(step.silverCost):\(TrainingGroundCatalog.playerLevel(for: step))")
            for input in step.inputs { digest.combine("\(input.itemId)x\(input.quantity)") }
        }
        // The Treasury (2026-10-11): what each entry does and what it costs in
        // zlatnyks. A price is a balance number like any other here.
        for item in TreasuryCatalog.items { digest.combine("treasury \(item.id):\(item.kind)@\(item.price)") }
        // Zlatnyks for Telegram Stars (2026-12-04): the packs, the rate and the
        // terms' version — a raised version asks every buyer again.
        if let shop = Catalogs.current.starShop {
            digest.combine("stars \(shop.packs.map(String.init).joined(separator: ","))×\(shop.starsPerZlatnyk) terms \(shop.termsVersion)")
        }
        // The invite-a-friend programme (2026-12-05): when it opens and what
        // each milestone pays each side.
        if let referrals = Catalogs.current.referrals {
            digest.combine("referrals from \(referrals.opensAt ?? "always")")
            for milestone in referrals.milestones {
                digest.combine("referral L\(milestone.level)@\(milestone.silver)")
                for item in milestone.items { digest.combine("\(item.itemId)x\(item.count)") }
            }
        }
        // The wagon (2026-11-08): its places and every length's price, read
        // through the façade the stable and the fit checks ask.
        digest.combine("wagon \(WagonCatalog.capacity) road \(WagonCatalog.travelMinutes)")
        for length in WagonCatalog.lengths { digest.combine("wagon \(length.minutes)m@\(length.silver)") }
        // The Rysak (2026-11-09): its crossing and every length's price.
        digest.combine("horse road \(HorseCatalog.authoredCrossingSeconds)")
        for length in HorseCatalog.lengths { digest.combine("horse \(length.minutes)m@\(length.silver)") }
        // The Brychka (2026-12-17): its crossing and every length's price in zlatnyks.
        digest.combine("brychka road \(Catalogs.current.brychkaTravelSeconds.map(String.init) ?? "none")")
        for length in BrychkaCatalog.lengths { digest.combine("brychka \(length.minutes)m@\(length.zlatnyks)z") }
        // The Skakun (2026-12-17): its crossing and every length's price in zlatnyks.
        digest.combine("skakun road \(Catalogs.current.skakunTravelSeconds.map(String.init) ?? "none")")
        for length in SkakunCatalog.lengths { digest.combine("skakun \(length.minutes)m@\(length.zlatnyks)z") }
        // The holidays (2026-10-29): when each runs, where its manor stands and
        // what fights in it at what price. The lines the creatures fight are
        // derived from the tuning and replayed in that half.
        for event in EventCatalog.all {
            let dto = event.dto
            digest.combine("event \(dto.id) \(event.prelude.timeIntervalSince1970)/\(event.opens.timeIntervalSince1970)/\(event.ends.timeIntervalSince1970) km\(dto.entranceKm.map(String.init) ?? "-") L\(dto.creatureLevelOffset)")
            // When the capital wears it (2026-10-31, `artFrom`): it moved only
            // the content hash until it was named here.
            digest.combine("event art \(event.artFrom.timeIntervalSince1970)")
            for c in dto.creatures {
                digest.combine("\(c.id) \(c.icon) \(c.archetype) hp\(c.hpScale) atk\(c.attackScale) xp\(c.xpReward) /\(c.bloodDivisor) w\(c.weight)")
            }
            for room in dto.rooms { digest.combine("room \(room.id)@\(room.fromDepth)") }
            // The finds (2026-10-30): a chance a step and what each puts back.
            for find in dto.findList {
                digest.combine("find \(find.id) \(find.icon) p\(find.chance) hp\(find.hpShare) v\(find.vigorShare)")
            }
            for notice in event.notices {
                digest.combine("notice \(notice.dto.id) \(notice.dto.kind) \(notice.dto.icon) \(notice.at.timeIntervalSince1970)-\(notice.until.timeIntervalSince1970)")
            }
            for day in dto.rollovers { digest.combine("rollover \(day.day) \(day.id) \(day.icon)") }
            // The prizes (2026-11-01): what every participant gets, and each
            // place's silver and zlatnyks.
            if let rewards = dto.rewards {
                for item in rewards.everyone { digest.combine("reward all \(item.itemId)×\(item.count)") }
                for row in rewards.places { digest.combine("reward #\(row.place) s\(row.silver) z\(row.zlatnyks)") }
            }
            // The wolf cub (2026-12-03): where a step finds it, its schedule and
            // what a feeding takes. A holiday without one adds nothing, so
            // Велесова ніч's lines read as they did.
            if let cub = dto.cub {
                digest.combine("cub \(cub.itemId) km\(cub.minKm)-\(cub.maxKm) p\(cub.findChance) starts\(cub.stageStarts) portions\(cub.portions) line\(cub.stepLineChance) chase\(cub.chaseXpShare.map { "\($0)" } ?? "-")")
            }
            // Part 2 (2026-12-03): the carols' and the deer's numbers.
            if let c = dto.carols {
                let bowl = c.bowlInputs.map { "\($0.itemId)×\($0.count)" }.joined(separator: ",")
                digest.combine("carols \(c.startsAt) bowl[\(bowl)]=\(c.bowlPortions) day\(c.windowDailyCarols)/\(c.carolerDailyCarols) h\(c.bonusHours) \(c.kutiaItemId) light\(c.carolerLight)+\(c.hostLight) road\(c.roadSeconds)s")
            }
            if let d = dto.deer {
                digest.combine("deer \(d.startsAt) km\(d.minKm)/\(d.minTopKm)/\(d.maxTopKm.map(String.init) ?? "-") tracks\(d.trackChance)>\(d.farBeyond) walks\(d.walkChance)/\(d.leftWalkChance.map { "\($0)" } ?? "-") bow\(d.bowLight) \(d.antlerItemId)@\(d.antlerPrice)")
            }
        }

        for listing in TraderCatalog.all {
            // A row he only buys (2026-11-12) has no buy side: "b-".
            let buySide = listing.buyPacketQty.flatMap { qty in listing.buyPacketSilver.map { "b\(qty)@\($0)" } } ?? "b-"
            digest.combine("\(listing.itemId) s\(listing.sellPacketQty)@\(listing.sellPacketSilver) \(buySide)")
        }
        for listing in TavernCatalog.food { digest.combine("\(listing.itemId)@\(listing.priceSilver)") }
        for wager in TavernCatalog.wagerTiers { digest.combine(wager) }

        digest.combine(MarketCatalog.listingFee)
        digest.combine(MarketCatalog.maxActiveLots)

        // The house (2026-12-27) — replayed past both ends of the ladder.
        for level in 0...6 {
            let house = GuildCatalog.house(at: level), cost = GuildCatalog.costAbove(level)
            digest.combine("house\(level) \(house.memberCap)/\(house.maxOfficers)/\(house.vaultUnitCap)")
            digest.combine(cost.map { "\($0.inputs.map { "\($0.itemId)×\($0.quantity)" }.joined(separator: ",")) @\($0.silver)" } ?? "-")
        }
        digest.combine("table\(GuildCatalog.tableLevel) pot\(GuildCatalog.potPortions) board\(GuildCatalog.boardLevel)")
        for task in GuildCatalog.tasks { digest.combine("\(task.kind.rawValue)×\(task.share)") }
        digest.combine("cap\(GuildCatalog.taskCapShares) pays\(GuildCatalog.taskSilver)")
        digest.combine("join\(GuildCatalog.joinLevelGate) tag\(GuildCatalog.tagLength)")
        digest.combine(GuildCatalog.foundCost)
        digest.combine(GuildCatalog.foundLevelGate)
        digest.combine(GuildCatalog.nameMinLength)
        digest.combine(GuildCatalog.nameMaxLength)

        for stake in ArenaCatalog.stakeTiers { digest.combine(stake) }
        digest.combine(ArenaCatalog.tithePercent)
        digest.combine(ArenaCatalog.startingHonor)
        digest.combine("\(ArenaCatalog.honorKFactor)")
        digest.combine(ArenaCatalog.minHonor)
        digest.combine("\(ArenaCatalog.turnSeconds)")
        digest.combine(ArenaCatalog.maxMissedTurns)
        digest.combine("\(ArenaCatalog.challengeTTL)")
        digest.combine("\(ArenaCatalog.lobbyTTL)")
        digest.combine("\(ArenaCatalog.sweepInterval)")
        digest.combine(ArenaCatalog.dailyFightCap)
        // The duel's round (2026-10-03) — a knob is invisible until hashed.
        digest.combine("\(ArenaCatalog.duelRules.riposteFraction)")
        digest.combine("\(ArenaCatalog.duelRules.chipFraction)")
        digest.combine("\(ArenaCatalog.duelRules.techniqueMultiplier)")
        // Replay the league boundaries rather than trusting the thresholds:
        // `leagueKey` is a switch today and a table after the move, so only
        // exercising it across the range proves the two agree.
        for honor in stride(from: 0, through: 2000, by: 5) {
            digest.combine(ArenaCatalog.leagueKey(forHonor: honor))
        }
        // Accessor replay. The record fingerprints above cover the DATA; these
        // cover the derived READS, whose bodies were rewritten when the
        // catalogs became façades. `nextStep` indexes by position, `capForTier`
        // and `durability(forTier:)` clamp — all three are exactly the kind of
        // logic a data fingerprint cannot see.
        for tier in -2...12 {
            digest.combine(BagCatalog.capForTier(tier))
            digest.combine(WeaponUpgradeCatalog.durability(forTier: tier))
            digest.combine(BagCatalog.nextStep(from: tier).map(fingerprint) ?? "-")
            digest.combine(EstateUpgradeCatalog.nextStep(from: tier).map(fingerprint) ?? "-")
            digest.combine("\(BagCatalog.canUpgrade(from: tier))")
            digest.combine("\(EstateUpgradeCatalog.canUpgrade(from: tier))")
            // Replayed past both ends: `slotsForLevel` clamps above the table
            // and floors below it, and a clamp is exactly what a value hash
            // cannot see.
            digest.combine("slots@\(tier):\(PlotService.slotsForLevel(tier))")
        }
        for itemId in ["gear.rusty_sword", "gear.simple_bow", "gear.wooden_staff", "gear.forester_hood", "nope"] {
            digest.combine("\(WeaponUpgradeCatalog.isUpgradable(itemId))")
            digest.combine(WeaponUpgradeCatalog.maxTier(for: itemId).map(String.init) ?? "-")
            for tier in 0...10 {
                let stats = WeaponUpgradeCatalog.stats(for: itemId, tier: tier)
                digest.combine(stats.map { "\($0.attack)/\($0.defense)/\($0.hp)/\($0.crit)/\($0.dodge)/\($0.accuracy)" } ?? "-")
                digest.combine(WeaponUpgradeCatalog.requiredLevel(for: itemId, tier: tier).map(String.init) ?? "-")
            }
            // The level gate (2026-10-04) is a walk with an early stop, which a
            // record hash cannot see: replay it past both ends of the level range.
            for level in -1...45 {
                digest.combine("hi@\(level):\(WeaponUpgradeCatalog.highestTier(for: itemId, atLevel: level))")
            }
        }

        // Tithe rounding is `.rounded()` on a Double — replay it too.
        for pot in stride(from: 0, through: 2000, by: 7) {
            digest.combine(ArenaCatalog.tithe(onPot: pot))
        }

        // MARK: Batch C — Master / Plot / Fortune / Quest
        //
        // Added while all four are still Swift arrays, per step 1 of the
        // migration loop. Two of them carry behaviour in code rather than data
        // (`PlotCatalog.icon`, `QuestCatalog.daily`), so the accessor replays
        // below matter more here than they did for batch B.

        digest.combine(MasterCatalog.enchantCap)
        digest.combine("growth \(MasterCatalog.enchantGrowthShare)")
        digest.combine("lesson \(MasterCatalog.weaponLessonSilver)")
        digest.combine(MasterCatalog.smelt.map { "smelt \($0.recipeId) -\($0.leavesOut.joined(separator: ",")) @\($0.silver) lesson@\($0.lessonSilver)" } ?? "smelt -")
        for listing in MasterCatalog.armorForSale {
            digest.combine("\(listing.itemId)@\(listing.priceSilver)")
        }
        for step in MasterCatalog.enchantSteps { digest.combine(fingerprint(step)) }
        // `repairCost` divides by the piece's starting durability, falls back
        // to a price of 30 and floors at 1 — none of which a record hash can
        // see. The starting durability is itself a derived read since
        // 2026-10-05 (the ladder's tier 1 before the item's own number), so
        // it is replayed for every item.
        for item in ItemCatalog.all {
            digest.combine("\(item.id) start\(GearConditionService.startingDurability(for: item.id))")
        }
        for itemId in MasterCatalog.armorForSale.map(\.itemId) + ["gear.rusty_sword", "nope"] {
            digest.combine(MasterCatalog.buyPrice(for: itemId).map(String.init) ?? "-")
            for missing in [-5, 0, 1, 7, 15, 29, 30, 31, 49, 50, 51, 60] {
                digest.combine(MasterCatalog.repairCost(itemId: itemId, missing: missing))
            }
        }
        digest.combine("weapon repair @\(Catalogs.current.masterWeaponRepairPerPoint)")
        for missing in [-5, 0, 1, 30, 100] { digest.combine(MasterCatalog.weaponRepairCost(missing: missing)) }
        // The enchant is the armour's ladder since 2026-10-06 (`spec-items.md`
        // §11), and its lift is DERIVED — from the step's item level, the
        // growth share, the budget curve and the piece's own item level — so
        // no record hash can see it. Replay what every armour piece is worth at
        // every level, past both ends, where the clamps live. The rounding is
        // part of the replay: level 3 puts a stat exactly on a half, and it
        // has to round the same way on the Mac and on the Pi.
        for item in ItemCatalog.all {
            guard let slot = item.slot, slot.isArmor else { continue }
            for level in -1...(MasterCatalog.enchantCap + 2) {
                let stats = EquipmentService.stats(ofItem: item.id, tier: 1, enchantLevel: level)
                digest.combine("\(item.id)+\(level) \(stats.attack)/\(stats.defense)/\(stats.hp)/"
                               + "\(stats.crit)/\(stats.dodge)/\(stats.accuracy)")
            }
        }
        for level in -1...(MasterCatalog.enchantCap + 2) {
            digest.combine(MasterCatalog.enchantStep(currentLevel: level).map(fingerprint) ?? "-")
        }

        // `t1Tunings` is a DICTIONARY, so iterating it directly would hash in
        // whatever order the hasher happens to produce this process. Walking
        // `PlotType.allCases` is what makes the plot half reproducible at all.
        // `PlotCatalog.testMode` used to be hashed here. Phase 4b deletes the
        // flag, so what is hashed is the value it produced — which is the thing
        // that must not change when the flag becomes `time.scale`.
        digest.combine("\(PlotCatalog.intervalSeconds)")
        for type in PlotType.allCases {
            digest.combine(type.rawValue)
            digest.combine(PlotCatalog.icon(for: type))
            digest.combine(PlotCatalog.nameKey(for: type))
            digest.combine(PlotCatalog.descriptionKey(for: type))
            // Every level, and the edges either side of the ladder (2026-11-11:
            // a plot's level is real now — what each yields, the name it wears
            // and what the step up to it costs, replayed through the accessors
            // the card, the list, the push and the upgrade read).
            for level in 0...8 {
                digest.combine(PlotCatalog.tuning(for: type, tier: level).map(fingerprint) ?? "-")
                digest.combine(PlotCatalog.nameKey(for: type, level: level))
                digest.combine(PlotCatalog.genderKey(for: type, level: level))
                digest.combine(PlotCatalog.stepCost(for: type, toLevel: level).map {
                    $0.inputs.map { "\($0.itemId)x\($0.quantity)" }.joined(separator: ",") + " silver\($0.silver)"
                } ?? "-")
            }
            digest.combine("max\(PlotCatalog.maxLevel(for: type))")
        }
        digest.combine("fill\(PlotCatalog.fillSeconds)")
        // The workshop's furnace (2026-11-11): its recipes, in file order.
        for recipe in RecipeCatalog.recipes(in: .furnace) {
            digest.combine(recipe.id + ":" + recipe.inputs.map { "\($0.itemId)x\($0.quantity)" }.joined(separator: ",")
                           + "->\(recipe.output.itemId)x\(recipe.output.quantity)")
        }
        for raw in ["farm", "forest", "mine", "coop", "training_ground", "Farm", "nope", ""] {
            digest.combine(PlotCatalog.tuning(forRaw: raw).map(fingerprint) ?? "-")
        }
        // What a plot costs to build (2026-10-24), replayed through the accessor
        // the build card and the claim use: every type at every plot number an
        // estate can own, and the edges either side of the multiplier table.
        for type in PlotType.allCases {
            for number in -1...8 {
                digest.combine(PlotCatalog.buildCost(for: type, plotNumber: number)
                    .map { "\($0.itemId)x\($0.quantity)" }.joined(separator: ","))
            }
        }
        // The plot every estate starts with (2026-11-01): which type is granted
        // and how far back a ripe one's clock is set — both replayed through the
        // accessors the claim, the picker and the planting read, so a bundle
        // that moved either reads as a different `records` line.
        for type in PlotType.allCases {
            digest.combine("\(type.rawValue):\(PlotCatalog.isGranted(type) ? "granted" : "built")")
            digest.combine(PlotCatalog.secondsToFill(type).map { "\($0)" } ?? "-")
        }

        digest.combine(FortuneCatalog.drawPrice)
        digest.combine(FortuneCatalog.dispelPrice)
        digest.combine(FortuneCatalog.secondDrawPrice)
        digest.combine("\(FortuneCatalog.buffDurationSeconds)")
        for row in FortuneCatalog.buys { digest.combine("buys \(row.itemId)@\(row.silver)") }
        for card in FortuneCatalog.all { digest.combine(fingerprint(card)) }
        for cardId in FortuneCatalog.all.map(\.id) + ["nope", ""] {
            digest.combine(FortuneCatalog.find(cardId).map(fingerprint) ?? "-")
        }

        // `pools` is a dictionary too — same reasoning as `t1Tunings`.
        for npc in QuestNPC.allCases {
            digest.combine(npc.rawValue)
            digest.combine(npc.boardTitleKey)
            digest.combine(npc.backCallback)
            for def in QuestCatalog.pools[npc] ?? [] { digest.combine(fingerprint(def)) }
        }
        for questId in QuestNPC.allCases.flatMap({ (QuestCatalog.pools[$0] ?? []).map(\.id) }) + ["nope", ""] {
            digest.combine(QuestCatalog.find(questId).map(fingerprint) ?? "-")
        }

        // Snapshot the record-only hash before the replays fold in.
        let recordDigest = digest.hexDigest

        // Phase 4's own half. Kept OUT of `digest` until here so `records`
        // keeps its Phase 3 value: the tuning move must leave the catalogs
        // provably untouched, and it can only prove that if their hash is
        // still comparable to the one batch C signed off on.
        let tuningDigest = tuningFingerprint()

        // Seeded encounter replay — the half that catches a reordered roster.
        var rng = SplitMix64(seed: seed)
        var spawns = OutcomeDigest()
        var counts: [String: Int] = [:]
        for km in 1...maxDepth {
            for _ in 0..<drawsPerDepth {
                let picked = EnemyCatalog.pickFor(kmDepth: km, using: &rng)
                let id = picked?.id ?? "-"
                spawns.combine(id)
                counts[id, default: 0] += 1
            }
        }
        // Foraging replayed on the same principle, and for the same class of
        // bug: `zones.json` picks by a weighted walk in declaration order, so a
        // reordered pool leaves every entry byte-identical while changing every
        // draw. Folded into the spawn half because it is the same question —
        // what the wilderness hands out at a given km.
        for km in 1...maxDepth {
            for _ in 0..<drawsPerDepth {
                let found = ZoneCatalog.rollForage(atDepth: km, using: &rng)?.itemId ?? "-"
                spawns.combine("forage:\(found)")
                counts["forage:\(found)", default: 0] += 1
            }
        }
        // What one find hands over (2026-11-13: the ore 2–4, the rest 1–2). A
        // range is data, not a draw the replay needs, so it is hashed as read —
        // a changed quantity moves `spawns` the way a reweighted pool does,
        // and the id replay above consumes the same draws it always has.
        for zone in ZoneCatalog.all {
            for entry in zone.forage {
                spawns.combine("forage-qty:\(zone.id):\(entry.itemId):"
                               + "\(entry.quantity.lowerBound)-\(entry.quantity.upperBound)")
            }
        }
        // The herb pool on the same principle (2026-11-05): one pool for the
        // whole forest, so it is replayed once rather than per km — a reordered
        // or reweighted plant list moves `spawns` like a forage pool does.
        for _ in 0..<drawsPerDepth {
            let found = ZoneCatalog.rollHerb(using: &rng) ?? "-"
            spawns.combine("herb:\(found)")
            counts["herb:\(found)", default: 0] += 1
        }
        let spawnDigest = spawns.hexDigest

        digest.combine(tuningDigest)
        digest.combine(spawnDigest)

        // Seeded daily-quest replay — the batch-C twin of the spawn replay, and
        // for the same reason. `QuestCatalog.daily` resolves to
        // `pool[stableHash("<uuid>:<npc>:<day>") % pool.count]`, so the ORDER of
        // each NPC's pool decides which job every player is handed. Reordering a
        // pool leaves all nine record fingerprints byte-identical while silently
        // reassigning the whole playerbase; only replaying the derivation with
        // fixed inputs catches it.
        var questRNG = SplitMix64(seed: seed)
        var quests = OutcomeDigest()
        var questCounts: [String: Int] = [:]
        // Levels are part of the derivation since 2026-09-07: the pool is
        // filtered by `minLevel` before the hash, so the same player draws a
        // different job at 1, at 8 and at 20. Replaying one level would leave a
        // whole band of the content unfingerprinted.
        let questLevels = [1, 8, 20]
        for _ in 0..<questDraws {
            let userId = seededUUID(&questRNG)
            for stamp in questStamps {
                for npc in QuestNPC.allCases {
                    for level in questLevels {
                        let id = QuestCatalog.daily(npc: npc, userId: userId, stamp: stamp, level: level).id
                        quests.combine(id)
                        questCounts[id, default: 0] += 1
                    }
                }
            }
        }
        let questDigest = quests.hexDigest

        digest.combine(questDigest)

        // The King's decree chain. A FIFTH line rather than more entries in
        // `records` for the same reason `tuning` and `spawns` were split off:
        // the other four must be provably untouched by a new table, and the
        // only way to prove it is to keep them comparable to the values already
        // signed off. Walked in array order and with the order folded in,
        // because the chain's order IS the game — reordering two decrees leaves
        // every id and every reward identical while changing what the player
        // meets first, and a set hash could not see it.
        var king = OutcomeDigest()
        for (index, decree) in GameData.current.kingDecrees.enumerated() {
            king.combine(index)
            king.combine(decree.id)
            king.combine(decree.level)
            for condition in decree.conditions {
                king.combine(condition.kind.rawValue)
                king.combine(condition.target ?? -1)
                king.combine(condition.plotType ?? "-")
                for material in condition.materials {
                    king.combine(material.itemId)
                    king.combine(material.quantity)
                }
            }
            king.combine(decree.reward.vigor)
            king.combine(decree.reward.silver)
            king.combine(decree.reward.xp)
            king.combine(decree.reward.food?.itemId ?? "-")
            king.combine(decree.reward.food?.quantity ?? 0)
        }
        let kingDigest = king.hexDigest

        digest.combine(kingDigest)

        print("records  \(recordDigest)   (\(ItemCatalog.all.count) items · \(EnemyCatalog.all.count) enemies · \(RecipeCatalog.all.count) recipes · \(RecipeCatalog.unlocks.count) unlock rungs · \(WeaponUpgradeCatalog.progression.count) ladders · \(BagCatalog.progression.count) bag steps · \(EstateUpgradeCatalog.progression.count) estate steps · \(TrainingGroundCatalog.maxLevel) training levels · \(FortuneCatalog.all.count) cards · \(TreasuryCatalog.items.count) treasury · \(QuestNPC.allCases.reduce(0) { $0 + (QuestCatalog.pools[$1]?.count ?? 0) }) quests)")
        print("tuning   \(tuningDigest)   (combat · vigor · exploration · progression · economy · time)")
        print("spawns   \(spawnDigest)   (\(maxDepth) depths × \(drawsPerDepth) seeded draws)")
        print("quests   \(questDigest)   (\(questDraws) users × \(questStamps.count) days × \(QuestNPC.allCases.count) NPCs × \(questLevels.count) levels)")
        print("king     \(kingDigest)   (\(GameData.current.kingDecrees.count) decrees in chain order · \(GameData.current.kingDecrees.filter(\.isLevelDecree).count) level steps)")
        print("COMBINED \(digest.hexDigest)")
        print("")
        liveLookupCheck()

        combatModelCheck()
        referenceCharacterCheck()

        // Printed, not hashed. A balance phase is read by eye as much as by
        // comparison, and a stat ladder that has gone wrong is obvious in a
        // table and invisible in a hex digest.
        print("stat ladder (base line, before gear):")
        print("  " + "level".padding(toLength: 8, withPad: " ", startingAt: 0)
              + ["warrior", "archer", "mage"].map {
                  $0.padding(toLength: 30, withPad: " ", startingAt: 0)
              }.joined())
        for level in [1, 5, 10, 21, 40] {
            var row = "L\(level)".padding(toLength: 8, withPad: " ", startingAt: 0)
            for cls in CharacterClass.allCases {
                let s = User.baseStats(for: cls, at: level)
                row += "\(s.maxHp)hp \(s.attack)atk \(s.defense)def \(s.crit)/\(s.dodge)/\(s.accuracy)"
                    .padding(toLength: 30, withPad: " ", startingAt: 0)
            }
            print("  " + row + "vigor \(User.maxVigor(at: level))")
        }
        print("")

        print("spawn distribution:")
        for (id, count) in counts.sorted(by: { $0.key < $1.key }) {
            print("  \(id.padding(toLength: 24, withPad: " ", startingAt: 0)) \(count)")
        }
        // Worth printing rather than just hashing: a job that never appears is
        // unreachable content, and `daily` is a modulo over pool size, so an
        // uneven split is the visible symptom of a pool that changed length.
        print("")
        print("daily-quest distribution:")
        for npc in QuestNPC.allCases {
            for def in QuestCatalog.pools[npc] ?? [] {
                let count = questCounts[def.id] ?? 0
                let flag = count == 0 ? "   ⚠️ never assigned" : ""
                print("  \(def.id.padding(toLength: 24, withPad: " ", startingAt: 0)) \(count)\(flag)")
            }
        }
        // `nil` rather than `stdout`: Glibc imports `stdout` as a mutable
        // global that Swift 6 strict concurrency refuses, so naming it builds
        // on macOS and fails on Linux. Flushing every stream is what the call
        // meant anyway — the digest is usually read through a pipe.
        fflush(nil)
    }

    /// Smoke test of the FAÇADE path rather than the data.
    ///
    /// `ContentValidator` checks referential integrity on the DTO bundle; this
    /// resolves the same references through `ItemCatalog.find` / `.items(of:)`
    /// / `RecipeCatalog.find` as the game does, so a façade that silently
    /// returns nil — a lookup dictionary built from the wrong key, a snapshot
    /// installed half-empty — is caught even though the JSON is perfect.
    private static func liveLookupCheck() {
        var problems: [String] = []

        for recipe in RecipeCatalog.all {
            for input in recipe.inputs where ItemCatalog.find(input.itemId) == nil {
                problems.append("recipe \(recipe.id) input \(input.itemId) does not resolve")
            }
            if ItemCatalog.find(recipe.output.itemId) == nil {
                problems.append("recipe \(recipe.id) output \(recipe.output.itemId) does not resolve")
            }
        }
        for enemy in EnemyCatalog.all {
            if EnemyCatalog.find(enemy.id) == nil {
                problems.append("enemy \(enemy.id) does not resolve through find()")
            }
            for drop in enemy.lootTable where ItemCatalog.find(drop.itemId) == nil {
                problems.append("enemy \(enemy.id) loot \(drop.itemId) does not resolve")
            }
        }
        for entry in Catalogs.current.herbs where ItemCatalog.find(entry.itemId) == nil {
            problems.append("herb \(entry.itemId) does not resolve")
        }
        for item in ItemCatalog.all {
            if ItemCatalog.find(item.id) == nil {
                problems.append("item \(item.id) does not resolve through find()")
            }
            if let taught = item.teachesRecipe, RecipeCatalog.find(taught) == nil {
                problems.append("scroll \(item.id) teaches unresolvable \(taught)")
            }
        }
        for id in RecipeCatalog.starterRecipeIds where RecipeCatalog.find(id) == nil {
            problems.append("starter recipe \(id) does not resolve")
        }
        for unlock in RecipeCatalog.unlocks where RecipeCatalog.find(unlock.recipeId) == nil {
            problems.append("unlock rung \(unlock.npc)/\(unlock.recipeId) does not resolve")
        }
        for characterClass in CharacterClass.allCases {
            let weaponId = characterClass.starterWeaponId
            guard let weapon = ItemCatalog.find(weaponId) else {
                problems.append("\(characterClass.rawValue) starter weapon \(weaponId) does not resolve")
                continue
            }
            if weapon.slot != .mainHand {
                problems.append("\(characterClass.rawValue) starter weapon is not a main-hand item")
            }
        }
        // Grouping is a separate index from the id lookup, so check it too.
        let grouped = ItemType.allCases.reduce(0) { $0 + ItemCatalog.items(of: $1).count }
        if grouped != ItemCatalog.all.count {
            problems.append("items(of:) covers \(grouped) items but the catalog holds \(ItemCatalog.all.count)")
        }

        // The sweeper derivation is a HAND-TRANSLATION — `PlotProductionService
        // .tickInterval` was `testMode ? 60 : 300` and is now
        // `max(minSeconds, interval / divisor)`. The digest can only ever see
        // one branch of `testMode` per process, so the equivalence is proven
        // here instead: the old function had exactly two reachable outputs, and
        // both are checked against the interval that produces them.
        for (interval, expected) in [(60.0, 60.0), (3600.0, 300.0)] {
            let derived = PlotProductionService.tickInterval(forPlotInterval: interval)
            if derived != expected {
                problems.append("plot sweeper: interval \(interval)s derives \(derived)s, shipped value was \(expected)s")
            }
        }

        if problems.isEmpty {
            print("live lookups: ✅ every recipe input/output, loot id, herb, starter recipe, unlock rung and starter weapon resolves through the façades")
            print("plot sweeper: ✅ derivation reproduces both shipped cadences (60s → 60s, 3600s → 300s)")
        } else {
            print("live lookups: ❌ \(problems.count) problem(s)")
            for problem in problems.prefix(10) { print("   • \(problem)") }
        }
        print("")
    }

    /// Phase 6 acceptance: does the item budget, spent through the class
    /// profiles, actually build the character the design table describes?
    ///
    /// This is the check Phase 5 could not make. Its combat-model check proved
    /// that published stats produce published percentages; it could say nothing
    /// about where those stats come from, because the reference warrior's DEF
    /// 225 is 52 from levels and 173 from gear that did not exist yet.
    ///
    /// The two accessory slots are deliberately empty — no accessory has been
    /// authored — so the kit is short by their 1.0 of slot weight. The residual
    /// is printed rather than hidden: it IS the quantified value of the three
    /// unfilled slots, and it should close in Phase 10, not before.
    private static func referenceCharacterCheck() {
        // The warrior row was REBASED in Phase 8C, when the simulator measured
        // the classes 17% apart on days-to-cap and the fix was to re-spend the
        // warrior's budget toward offence (weapon attack 0.72 → 0.80, armour
        // defence 0.82 → 0.78, base attack 10 → 12). Its published numbers moved
        // with the profile, by intent. The archer and mage rows are UNTOUCHED
        // and are what keeps this check honest: a later edit that moves them is
        // still caught, and the warrior's own row still catches an accidental
        // drift away from the new intent.
        let design: [(CharacterClass, Int, hp: Int, atk: Double, def: Int, mit: Double)] = [
            (.warrior, 40, hp: 653, atk: 126.0, def: 217, mit: 37.1),
            (.archer,  40, hp: 442, atk: 128.4, def: 136, mit: 27.0),
            (.mage,    40, hp: 558, atk: 131.7, def:  99, mit: 21.2),
        ]
        print("reference character (level gear, common, accessories empty):")
        print("      class     HP           ATK          DEF          absorb")
        var worstShortfall = 0.0
        for row in design {
            let base = User.baseStats(for: row.0, at: row.1)
            let gear = ItemBudget.referenceGear(for: row.0, itemLevel: row.1)
            let hp = base.maxHp + gear.hp
            let atk = Double(base.attack + gear.attack)
            let def = base.defense + gear.defense
            let mit = CombatService.mitigation(defenderDEF: def, defenderLevel: row.1) * 100
            func gap(_ got: Double, _ want: Double) -> String {
                let delta = (got - want) / want * 100
                worstShortfall = Swift.max(worstShortfall, abs(delta))
                return String(format: "%+.0f%%", delta)
            }
            print("      \(row.0.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0))"
                  + "\(hp)/\(row.hp) \(gap(Double(hp), Double(row.hp)).padding(toLength: 6, withPad: " ", startingAt: 0))"
                  + " \(String(format: "%.1f", atk))/\(row.atk) \(gap(atk, row.atk).padding(toLength: 5, withPad: " ", startingAt: 0))"
                  + " \(def)/\(row.def) \(gap(Double(def), Double(row.def)).padding(toLength: 6, withPad: " ", startingAt: 0))"
                  + " \(String(format: "%.1f", mit))%/\(row.mit)% \(gap(mit, row.mit))")
        }
        // DEF and absorption are load-bearing and must land: they are produced
        // entirely by the four armour slots and the off-hand, all of which are
        // populated. HP and ATK are allowed to run short because the accessory
        // slots are not.
        let defExact = design.allSatisfy { row in
            let d = User.baseStats(for: row.0, at: row.1).defense
                + ItemBudget.referenceGear(for: row.0, itemLevel: row.1).defense
            return abs(Double(d - row.def) / Double(row.def)) < 0.02
        }
        print(defExact
              ? "      ✅ DEF and absorption reproduce the design exactly; the residual gap is the two empty accessory slots"
              : "      ❌ DEF does not reproduce the design — the armour profiles or slot weights have drifted")
        print("")
    }

    /// Acceptance check for the Phase 5C combat model against the anchors the
    /// design published.
    ///
    /// It cannot verify BALANCE — the plan's reference character carries gear
    /// from an item budget curve that does not exist until Phase 6, which is
    /// why its level-40 warrior shows DEF 225 where the bare stat line gives 52.
    /// What it can verify, and does, is that feeding the published stat values
    /// through the implemented formula returns the published percentages. Five
    /// of those pairs pin the mitigation curve exactly, and the warrior's dodge
    /// pins a rating curve end to end, because the warrior is the one build
    /// that wears no dodge.
    ///
    /// Printed rather than hashed: a number that drifts is worth seeing as a
    /// number, not as a changed digest.
    private static func combatModelCheck() {
        var problems: [String] = []

        func near(_ got: Double, _ want: Double, _ tolerance: Double, _ label: String) {
            if abs(got - want) > tolerance {
                problems.append("\(label): got \(String(format: "%.2f", got)), design says \(want)")
            }
        }

        // Mitigation — the five (DEF, level) pairs printed in the design table.
        for (def, level, want) in [(12, 1, 18.0), (6, 1, 9.9), (225, 40, 38.0),
                                   (136, 40, 27.0), (99, 40, 21.2)] {
            near(CombatService.mitigation(defenderDEF: def, defenderLevel: level) * 100,
                 want, 0.15, "mitigation(DEF \(def) @ L\(level))")
        }
        // Dodge — the warrior line, the only one free of gear contribution.
        for (rating, level, want) in [(5.0, 1, 5.3), (5.0 * (1 + 0.085 * 19), 20, 5.5),
                                      (5.0 * (1 + 0.085 * 39), 40, 5.6)] {
            near(CombatService.dodgePercent(rating: Int(rating.rounded()), level: level),
                 want, 0.15, "warrior dodge @ L\(level)")
        }
        // Nobody may become immune, however much DEF they stack.
        let cap = Catalogs.current.tuningCombat.curves.mitigation.cap
        near(CombatService.mitigation(defenderDEF: 1_000_000, defenderLevel: 1) , cap, 0.001,
             "mitigation cap")

        // levelDiff: neutral at parity, clamped at both ends.
        let diff = Catalogs.current.tuningCombat.levelDiff
        near(CombatService.levelDiffMultiplier(attackerLevel: 10, defenderLevel: 10), 1.0, 0.001,
             "levelDiff at parity")
        near(CombatService.levelDiffMultiplier(attackerLevel: 1, defenderLevel: 99), diff.min, 0.001,
             "levelDiff floor")
        near(CombatService.levelDiffMultiplier(attackerLevel: 99, defenderLevel: 1), diff.max, 0.001,
             "levelDiff ceiling")

        // Estate scaling (`spec-bestiary.md` §11), on the real roster: T1 leaves
        // every creature as authored, T7 is the ×1.6 the owner decided on
        // 2026-10-02 (a deliberate retune updates this anchor, and this is the
        // line that will say it moved — pinned to T7 by number, so a new tier
        // added above it does not), only HP and ATK ever change, and the two
        // creatures that never spawn come back untouched at the top tier.
        let topTier = EstateUpgradeCatalog.maxTier
        near(CombatService.estateScale(tier: 1), 1.0, 1e-9, "estate scale at T1")
        near(CombatService.estateScale(tier: 7), 1.6, 1e-9, "estate scale at T7")
        for enemy in EnemyCatalog.all {
            let atT1 = enemy.scaled(forEstateTier: 1)
            if atT1.hp != enemy.hp || atT1.attack != enemy.attack {
                problems.append("\(enemy.id) moves at T1: \(atT1.hp)/\(atT1.attack), authored \(enemy.hp)/\(enemy.attack)")
            }
            let atTop = enemy.scaled(forEstateTier: topTier)
            if !enemy.spawns && (atTop.hp != enemy.hp || atTop.attack != enemy.attack) {
                problems.append("\(enemy.id) never spawns, yet scales at T\(topTier)")
            }
            if atTop.defense != enemy.defense || atTop.crit != enemy.crit || atTop.dodge != enemy.dodge
                || atTop.accuracy != enemy.accuracy || atTop.level != enemy.level
                || atTop.xpReward != enemy.xpReward {
                problems.append("\(enemy.id): the estate scaling moved more than HP and ATK")
            }
        }

        // XP curve — the design's published costs. Past level 15 they carry the
        // late markup (2026-12-22): L15 is the last untouched one, L16 the
        // first step, L20 inside the ramp, L22 the first at the ×2 ceiling.
        for (level, want) in [(2, 120.0), (6, 2309.0), (11, 22746.0), (16, 86697.0),
                              (17, 123367.0), (21, 392050.0), (23, 613663.0)] {
            let got = Double(User.xpRequiredToReach(level))
            // 0.5% — the design table rounded its exponent for print.
            if abs(got - want) / want > 0.005 {
                problems.append("xpToNext(L\(level - 1)): got \(Int(got)), design says \(Int(want))")
            }
        }
        // Out-levelling costs XP again since 2026-12-25 (`spec-bestiary.md` §17):
        // 5 levels of gap are free, then 5% each, down to 70%.
        near(User.xpMultiplier(playerLevel: 10, monsterLevel: 10), 1.0, 0.001, "xp parity")
        near(User.xpMultiplier(playerLevel: 15, monsterLevel: 10), 1.0, 0.001, "xp at the last free level")
        near(User.xpMultiplier(playerLevel: 16, monsterLevel: 10), 0.95, 0.001, "xp one level past the free ones")
        near(User.xpMultiplier(playerLevel: 40, monsterLevel: 1), 0.70, 0.001, "xp at the floor")

        if problems.isEmpty {
            print("combat model: ✅ mitigation, dodge, levelDiff, the estate scaling and the XP curve all reproduce the design anchors")
        } else {
            print("combat model: ❌ \(problems.count) mismatch(es)")
            for problem in problems { print("   • \(problem)") }
        }
        print("")
    }

    // MARK: - Phase 4 tuning fingerprint
    //
    // The FOURTH half, captured while every constant below is still a Swift
    // literal (step 1 of the migration loop). Deliberately a separate hash
    // rather than more entries in `records`: Phase 4 must leave the catalogs
    // untouched, and the only way to *prove* that is to keep `records`,
    // `spawns` and `quests` comparable to the values batch C signed off on.
    //
    // Two kinds of entry, and the split is the whole point:
    //
    //   • **Scalars** are hashed directly. This phase changes where the number
    //     comes from, not the formula that consumes it, so fingerprinting the
    //     value is a complete check for them.
    //   • **Accessor replays** cover every `switch` that becomes a table
    //     lookup. A value hash cannot see a rewritten body, and each of these
    //     bodies IS rewritten. They are replayed PAST the live domain —
    //     negative tiers, levels above the cap, unknown ids, an empty string —
    //     because the out-of-range tail is exactly where a clamp or a
    //     `?? first` fallback stops agreeing.
    //
    // Every set is walked sorted and every enum via `allCases`: a `Set<Int>`
    // iterates in seeded-hash order, so hashing `statGrowthLevels` directly
    // would produce a digest that differs between processes and quietly
    // destroy the comparison (the batch-C dictionary lesson, one type over).
    private static func tuningFingerprint() -> String {
        var d = OutcomeDigest()

        // MARK: combat.json — scalars
        d.combine("combat")
        d.combine(CombatService.baseHitChance)
        d.combine(CombatService.minHitChance)
        d.combine(CombatService.maxHitChance)
        d.combine("\(CombatService.critMultiplier)")
        d.combine("\(CombatService.varianceRange.lowerBound)...\(CombatService.varianceRange.upperBound)")
        d.combine("\(CombatService.defendChipFraction)")
        d.combine(CombatService.stanceDurationRounds)
        d.combine(CombatService.trainingDummyEnemyId)
        d.combine(CombatService.SpecialAttack.cleaveVigor)
        d.combine(CombatService.SpecialAttack.vitalShotVigor)
        d.combine(CombatService.SpecialAttack.soulfireVigor)
        d.combine(CombatService.SpecialDefense.ironBulwarkVigor)
        d.combine(CombatService.SpecialDefense.shadowVeilVigor)
        d.combine(CombatService.SpecialDefense.mirrorWardVigor)
        d.combine("\(CombatService.SpecialDefense.ironBulwarkChipFraction)")
        d.combine("\(CombatService.SpecialDefense.shadowVeilDodgeMultiplier)")
        d.combine("\(CombatService.SpecialDefense.shadowVeilChipFraction)")
        d.combine("\(CombatService.SpecialDefense.mirrorWardReflectFraction)")
        d.combine(CombatService.SpecialDefense.effectPersistRounds)
        d.combine(CombatService.Flee.warriorChance)
        d.combine(CombatService.Flee.archerChance)
        d.combine(CombatService.Flee.mageChance)
        d.combine(CombatService.Flee.mageVigorExtra)
        d.combine(CombatService.Flee.maxFailures)
        d.combine("\(CombatService.Defend.archerChipMultiplier)")
        d.combine("\(CombatService.Defend.archerDodgeMultiplier)")
        d.combine("\(CombatService.Defend.mageBarrierDamageFraction)")
        d.combine("\(CombatService.Defend.mageChipMultiplier)")

        // The curves, replayed through the live accessors rather than hashed as
        // constants: a `kBase`/`kPerLevel` pair only means something once it has
        // been through the formula, and the mitigation curve's `cap` is a
        // ceiling where the other three carry a leading scale — a distinction a
        // raw constant hash cannot express.
        for level in [1, 20, 40] {
            for rating in [0, 5, 50, 500] {
                d.combine("mit@\(level)/\(rating):\(CombatService.mitigation(defenderDEF: rating, defenderLevel: level))")
                d.combine("dodge@\(level)/\(rating):\(CombatService.dodgePercent(rating: rating, level: level))")
                d.combine("crit@\(level)/\(rating):\(CombatService.critPercent(rating: rating, level: level))")
                d.combine("acc@\(level)/\(rating):\(CombatService.accuracyPercent(rating: rating, level: level))")
            }
        }
        // Replayed past both clamps — the tails are where a changed bound hides.
        for gap in [-60, -10, 0, 10, 60] {
            d.combine("levelDiff\(gap):\(CombatService.levelDiffMultiplier(attackerLevel: 20 + gap, defenderLevel: 20))")
        }
        // The forest's strength by estate tier (`spec-bestiary.md` §11), replayed
        // past both ends — below T1 the clamp, above the top tier the line a new
        // tier would extend — and through the façade itself, on one synthetic
        // creature that spawns and one that does not. The rounding and the
        // exclusion are code, and a value hash of `perTier` sees neither.
        // Synthetic on purpose: the real roster belongs to `records`, and an
        // edited creature row must not move this half.
        let spawner = Enemy(id: "digest.spawner", nameKey: "-", tier: 1, hp: 55, attack: 5,
                            defense: 6, crit: 7, dodge: 3, accuracy: 2, level: 5,
                            depthRange: 1...4, lootTable: [], icon: "", xpReward: 13)
        let sentinel = Enemy(id: "digest.sentinel", nameKey: "-", tier: 1, hp: 34, attack: 5,
                             defense: 6, depthRange: 0...0, lootTable: [], icon: "", xpReward: 0)
        for tier in -1...9 {
            d.combine("estate\(tier):\(CombatService.estateScale(tier: tier))")
            d.combine(fingerprint(spawner.scaled(forEstateTier: tier)))
            d.combine(fingerprint(sentinel.scaled(forEstateTier: tier)))
        }

        // MARK: combat.json — accessor replays
        //
        // `initialUses` is replayed to L25 rather than to `maxLevel`: the
        // thresholds are 17 / 20 / 21, and 21 is the cap today. Running past it
        // pins the "at or above" comparison so raising `maxLevel` to 40 in
        // Phase 5 shows up as a deliberate digest move.
        for kind in CombatService.TechniqueKind.allCases {
            d.combine(kind.rawValue)
            d.combine(CombatService.requiredLevel(for: kind))
            for level in 1...25 { d.combine(CombatService.initialUses(for: kind, playerLevel: level)) }
        }
        for stanceId in [CombatService.StanceId.bloodlust, CombatService.StanceId.hawksEye,
                         CombatService.StanceId.arcaneResonance, "nope", ""] {
            d.combine(stanceId)
            d.combine(CombatService.stanceActivationVigor(for: stanceId))
            d.combine(fingerprint(CombatService.stanceModifiers(for: stanceId)))
        }
        // nil is a separate arm from an unknown id — callers pass the stored
        // `combat_stance` column straight through, and it is nil far more often
        // than it is wrong.
        d.combine(fingerprint(CombatService.stanceModifiers(for: nil)))
        for cls in CharacterClass.allCases {
            d.combine(cls.rawValue)
            d.combine(CombatService.stanceId(forClass: cls))
            d.combine(CombatService.specialAttackVigor(forClass: cls))
            d.combine(fingerprint(CombatService.specialAttackModifiers(forClass: cls)))
            d.combine("\(CombatService.specialAttackZeroesDodge(forClass: cls))")
            d.combine(fingerprint(CombatService.specialAttackEffect(forClass: cls)))
            d.combine(CombatService.specialDefenseVigor(forClass: cls))
            d.combine(CombatService.fleeChance(forClass: cls))
            d.combine(CombatService.fleeVigorExtra(forClass: cls))
        }

        // MARK: vigor.json
        d.combine("vigor")
        d.combine(VigorService.drainWalkRoom)
        d.combine(VigorService.drainWalkRoomDoubleSpeed)
        d.combine(VigorService.drainCombatRound)
        d.combine(VigorService.drainCombatAttack)
        d.combine(VigorService.drainCombatDefend)
        d.combine(VigorService.drainCombatFlee)
        d.combine("\(VigorService.starvationStatPenalty)")
        d.combine("\(VigorService.starvationHPDrainPercent)")
        for action in VigorAction.allCases {
            d.combine(action.rawValue)
            d.combine(VigorService.cost(of: action))
        }
        d.combine("\(HealingService.regenPerMinute)")
        d.combine("\(HealingService.maxIdleMinutes)")
        let ration = Catalogs.current.tuningVigor.ration
        d.combine("ration \(ration.map { "T\($0.maxEstateTier) -\($0.percentOff)%" } ?? "none")")

        // MARK: exploration.json
        d.combine("exploration")
        d.combine(ExplorationService.weightTotal)
        d.combine("\(ExplorationService.tripDamagePercent)")
        // No third trip in a row (2026-12-19): the cap, or −1 for none.
        d.combine(ExplorationService.tripMaxInARow ?? -1)
        // A beast past its own ground (2026-12-29); the `spawns` replay moves with it.
        let roaming = Catalogs.current.tuningExploration.roaming
        d.combine("roaming \(roaming.each)/\(roaming.most)")
        // −2 and −1 matter: the tier arm is a `default`, so a negative visit
        // count resolves to BARE today. A table keyed 0/1/2 would return nil
        // there instead, and nothing else in the digest would notice.
        for priorVisits in -2...5 {
            d.combine(fingerprint(ExplorationService.weights(forPriorVisits: priorVisits)))
        }
        // The passive table is a SEPARATE row since 2026-09-10, so replaying the
        // tier ladder no longer reaches it. Hash it directly, and through the
        // same lookup the game uses rather than the DTO — a digest that reads
        // the field but not the selector would miss the branch going wrong.
        d.combine(fingerprint(ExplorationService.weights(forPriorVisits: 1, mode: .passive)))
        // The passive discounts. Nothing else reaches them — they are applied
        // once, deep inside `finalizeAndPush`, so only a direct hash notices a
        // change to the ratio that keeps unattended play below active play.
        let passive = ExplorationService.passiveTuning
        d.combine("passive xp\(passive.xpMultiplier) "
                  + "loot\(passive.lootMultiplier) fresh\(passive.freshStepCount) "
                  + "daily\(PassiveExpeditionService.dailyBudgetMinutes) "
                  + "retreat\(passive.retreatBelowHpPercent)")
        // What the silver bucket pays. Hashed in the same commit that adds the
        // knob, because a knob is invisible to the digest until it is — the
        // weights above would move if the bucket's SHARE changed, and say
        // nothing at all if someone retuned 20 coins into 200.
        d.combine("silver " + ExplorationService.silverDenominations
                    .map { "\($0.amount)x\($0.weight)" }
                    .joined(separator: ","))
        // Winter in the forest (2026-12-01): the window and both meetings,
        // hashed in the commit that adds them — a knob is invisible to the
        // digest until it is.
        if let winter = ExplorationService.winterTuning {
            let fire = winter.campfire, sled = winter.sled
            d.combine("winter \(winter.from)..\(winter.to) "
                      + "fire w\(fire.weight) x\(fire.roastMax) "
                      + fire.roasts.map { "\($0.input)>\($0.output)" }.joined(separator: ",") + " "
                      + "sled w\(sled.weight) cost\(sled.vigorCost) pay\(sled.silver) empty1in\(sled.emptyPurseOneIn)")
        } else {
            d.combine("winter none")
        }

        // MARK: progression.json
        d.combine("progression")
        d.combine(User.maxLevel)
        // Growth is a FUNCTION of level now, so the replay walks the whole
        // ladder instead of hashing three flat constants and a set of levels.
        // This is the half that would catch a rate whose decimal point moved:
        // the level-1 line is unchanged by construction, and only the shape
        // above it moves.
        for cls in CharacterClass.allCases {
            for level in [1, 2, 5, 10, 21, 40] {
                let s = User.baseStats(for: cls, at: level)
                d.combine("\(cls.rawValue)@\(level) hp\(s.maxHp) atk\(s.attack) def\(s.defense) crit\(s.crit) dodge\(s.dodge) acc\(s.accuracy)")
            }
        }
        for level in [0, 1, 21, 40] { d.combine(User.maxVigor(at: level)) }
        // Replayed past the cap on both ends: `xpRequiredToReach` returns
        // `Int.max` outside 2...maxLevel, and that guard is as much a part of
        // the curve as the 100 / ×2 / ×1.4 constants inside it.
        for level in 0...45 { d.combine(User.xpRequiredToReach(level)) }
        // `mobXP` is design-time input — every enemy's `xpReward` was baked from
        // it — but it lives in the tuning and is solved as a pair with the curve
        // above, so it is hashed beside it.
        let mobXP = Catalogs.current.tuningProgression.mobXP
        d.combine("mobXP \(mobXP.coefficient)^\(mobXP.exponent)")
        // The level-gap scaling, replayed across both clamps and every level
        // between the free ones and the floor (2026-12-25).
        for gap in [-20, -5, 0, 5, 6, 7, 8, 9, 10, 11, 12, 20] {
            d.combine("xpGap\(gap):\(User.xpMultiplier(playerLevel: 20 + gap, monsterLevel: 20))")
        }
        for cls in CharacterClass.allCases {
            let s = cls.startingStats
            d.combine("\(cls.rawValue) hp\(s.hp) atk\(s.attack) def\(s.defense) crit\(s.crit) dodge\(s.dodge) acc\(s.accuracy)")
            d.combine(cls.starterWeaponId)
        }
        for estateLevel in -2...12 { d.combine(WarehouseService.capForLevel(estateLevel)) }

        // MARK: economy.json
        d.combine("economy")
        // `maxDurabilityStart` was hashed here until 2026-10-05; durability is
        // each item's now, and `records` carries it.
        d.combine(GearConditionService.repairMaxShave)
        d.combine("\(GearConditionService.salvageFraction)")
        for event in GearConditionService.WearEvent.allCases {
            d.combine(event.rawValue)
            d.combine("\(event.budget)")
            // The roll itself (2026-10-24), seeded and through the accessor the
            // fights use: a change to how a fraction becomes points moves the
            // line even when the budgets do not.
            var rng = SplitMix64(seed: 0x57EA2)
            d.combine((0..<20).map { String(event.points(fights: $0, using: &rng)) }.joined(separator: ","))
        }
        // Not moving to JSON — these must stay in lockstep with `EquipmentSlot`
        // — but hashed so that stays a decision rather than an oversight.
        for slot in GearConditionService.durableSlots.sorted() { d.combine(slot) }
        for slot in GearConditionService.armorSlots.sorted() { d.combine(slot) }
        // The quest reward curve: a balance knob is only guarded once it is
        // hashed. This one was added and the half held, which is exactly the
        // blind spot the digest exists to close.
        d.combine("\(Catalogs.current.tuningEconomy.questRewards.silverPerLevel)")
        // 2026-11-14: the jobs' XP curve became a knob of its own (it rode
        // `mobXP`'s exponent, which the progression half already hashes).
        d.combine("\(Catalogs.current.tuningEconomy.questRewards.xpExponent)")

        // MARK: time.json
        //
        // Split the way the file will be: `gameTime` is everything `time.scale`
        // multiplies, `realTime` is everything it must NOT touch. Telegram's
        // 24 h floor on deleting a dice message is the sharpest example — it is
        // a protocol constant, and scaling it would break the tavern sweep
        // rather than merely rebalance it.
        //
        // Only DERIVED durations are hashed, never the `testMode` flags that
        // feed them. That is what makes Phase 4b — collapsing three booleans
        // into one `time.scale` — a provable no-op: the inputs change shape
        // entirely while every wall-clock duration the player experiences has
        // to come out bit-identical.
        d.combine("time.gameTime")
        d.combine(TravelService.travelMinutes)
        d.combine("\(TravelService.travelSeconds)")
        d.combine(PassiveExpeditionService.unitsPerStep)
        d.combine("\(PassiveExpeditionService.secondsPerUnit)")
        d.combine("\(PassiveExpeditionService.stepDurationSeconds)")
        d.combine("\(PlotCatalog.intervalSeconds)")
        d.combine("\(PlotProductionService.tickInterval)")
        d.combine("time.realTime")
        d.combine("\(TradeStore.lobbyTTL)")
        d.combine("\(TradeStore.sessionTTL)")
        d.combine("\(TradeStore.sweepInterval)")
        d.combine("\(TavernCleanupService.deletableAfter)")
        d.combine("\(TavernCleanupService.sweepInterval)")
        d.combine("\(RestNotificationService.sweepInterval)")
        d.combine("\(RestNotificationService.registrationNudgeAfter)")
        d.combine(GameDay.rolloverHour)
        d.combine(GameDay.timeZoneID)
        // Replay `stamp` through the real function rather than trusting the two
        // constants above. The instants straddle the 12:00 Kyiv boundary, a DST
        // change and a year end — the three places an arithmetic shortcut
        // would disagree with the calendar search the implementation uses.
        for epoch in [1_756_000_000.0, 1_756_040_000.0, 1_761_000_000.0,
                      1_767_225_600.0, 1_772_000_000.0] {
            let date = Date(timeIntervalSince1970: epoch)
            d.combine(GameDay.stamp(date))
            d.combine(GameDay.secondsUntilNextRollover(from: date))
        }

        // MARK: the holidays' creatures (2026-10-29)
        //
        // A manor creature's line is an archetype's contract solved against
        // the reference characters (`EventMath.line`), so a tuning edit moves it
        // without touching `events.json`. Replayed through the installed
        // snapshot: the level a depth fights at, the line there, the blood.
        // A holiday without a manor (2026-12-03) fights nothing, so it adds
        // nothing here: a new such holiday moves `records` alone.
        for event in EventCatalog.all where event.dto.hasManor {
            d.combine("event \(event.id)")
            for creature in event.dto.creatures {
                for (playerLevel, depth) in [(1, 1), (5, 3), (13, 1), (13, 10), (19, 7), (40, 30)] {
                    let level = event.creatureLevel(playerLevel: playerLevel, depth: depth)
                    let ref = EventCreatureRef(eventId: event.id, creatureId: creature.id, level: level)
                    if let enemy = event.enemy(for: ref) {
                        d.combine("\(ref.enemyId) \(enemy.hp)/\(enemy.attack)/\(enemy.defense)/\(enemy.crit)/\(enemy.dodge)/\(enemy.accuracy) xp\(enemy.xpReward)")
                    } else {
                        d.combine("\(ref.enemyId) unresolved")
                    }
                    d.combine(event.blood(creatureId: creature.id, depth: depth))
                }
            }
        }

        return d.hexDigest
    }

    private static func fingerprint(_ m: CombatService.StanceModifiers) -> String {
        "atk×\(m.attackMultiplier) def×\(m.defenseMultiplier) crit×\(m.critMultiplier) "
            + "acc×\(m.accuracyMultiplier) dodge×\(m.dodgeMultiplier) vigor×\(m.vigorMultiplier)"
    }

    private static func fingerprint(_ m: CombatService.AttackModifiers) -> String {
        "hit\(m.hitChanceModifier) crit+\(m.critBonus) "
            + "cannotMiss:\(m.cannotMiss) flat+\(m.flatDamageBonus) "
            + "critMult:\(m.critMultiplierOverride.map { "\($0)" } ?? "-")"
    }

    /// The Phase 5D technique effects. Hashed SEPARATELY from the roll
    /// modifiers because they do not travel through `AttackModifiers` at all —
    /// the controller reads them and mutates round state. Without this,
    /// doubling a burn's duration or halving an armour break would leave the
    /// digest byte-identical, which is exactly the silent balance drift the
    /// whole layer exists to catch.
    private static func fingerprint(_ effect: SpecialAttackEffectDTO) -> String {
        switch effect {
        case .armourBreak(let rounds):
            return "armour_break:\(rounds)"
        case .guaranteedCrit(let multiplier):
            return "guaranteed_crit:\(multiplier)"
        case .burn(let rounds, let fraction):
            return "burn:\(rounds)x\(fraction)"
        }
    }

    private static func fingerprint(_ w: ExplorationService.EventWeights) -> String {
        "n\(w.nothing)/l\(w.loot)/e\(w.encounter)/t\(w.trip)/s\(w.silver)/h\(w.herb)"
    }

    // MARK: - Field-complete fingerprints
    //
    // When a domain type gains a stored property, extend the matching
    // fingerprint in the same edit — an omission silently weakens the check.
    // (These were shared with `ContentExporter`'s layer-0 equivalence pass
    // until Phase 3 ended and that file was deleted with the last Swift array.)

    /// Deterministic UUID from the seeded generator. `QuestCatalog.daily`
    /// hashes `userId.uuidString`, so the replay needs stable ids that do not
    /// come from `UUID()`.
    private static func seededUUID(_ rng: inout SplitMix64) -> UUID {
        let hex = Array(String(format: "%016llx%016llx", rng.next(), rng.next()))
        let text = String(hex[0..<8]) + "-" + String(hex[8..<12]) + "-" + String(hex[12..<16])
            + "-" + String(hex[16..<20]) + "-" + String(hex[20..<32])
        // Non-optional by construction: 32 hex digits in the 8-4-4-4-12 shape
        // always parse. Falling back to a fixed id rather than `UUID()` keeps
        // the digest reproducible even if that ever stops being true.
        return UUID(uuidString: text) ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    }

    private static func fingerprint(_ step: MasterCatalog.EnchantStep) -> String {
        "t\(step.level) silver\(step.silver) \(step.materialId)x\(step.materialQty) ilvl\(step.itemLevel)"
    }

    private static func fingerprint(_ tuning: PlotTuning) -> String {
        "L\(tuning.level) " + tuning.streams.map { "\($0.itemId)/cap\($0.capacity)" }.joined(separator: "+")
            + " fill\(tuning.fillSeconds)"
    }

    private static func fingerprint(_ card: FortuneCard) -> String {
        let e = card.effect
        return [
            card.id, card.nameKey, card.meaningKey,
            "\(e.attackBonus)/\(e.defenseBonus)/\(e.critBonus)/\(e.dodgeBonus)/\(e.accuracyBonus)",
            "\(e.xpMultiplier)/\(e.lootChanceMultiplier)/\(e.vigorDrainMultiplier)",
            "\(e.oneShotSilver)/\(e.oneShotXpGain)/\(e.oneShotHpRestore)/\(e.oneShotVigorRestore)",
            "\(e.randomSilverPositive)/\(e.randomSilverNegative)",
            // Derived, not stored — a field added to `FortuneEffect` and left
            // out of `hasDurationEffect` would show up here and nowhere else.
            "duration:\(e.hasDurationEffect)",
            // Who can draw it, and how rare it grows (2026-12-27).
            "from\(card.minLevel)" + (card.fade.map { " fade\($0.fromLevel)-\($0.toLevel)x\($0.weight)" } ?? "")
        ].joined(separator: " · ")
    }

    private static func fingerprint(_ def: QuestDef) -> String {
        let objective: String
        switch def.objective {
        case .deliver(let itemIds, let count):
            objective = "deliver:\(itemIds.joined(separator: "|"))x\(count)"
        case .counter(let counter, let target):
            objective = "counter:\(counter.rawValue)x\(target)"
        }
        return [
            def.id, def.npc.rawValue, objective, "target\(def.objective.target)",
            "silver\(def.reward.silver)/xp\(def.reward.xp)/vigor\(def.reward.vigor)",
            "minLevel\(def.minLevel)",
            def.titleKey, def.descKey
        ].joined(separator: " · ")
    }

    private static func fingerprint(_ step: BagUpgradeStep) -> String {
        let inputs = step.inputs.map { "\($0.itemId)x\($0.quantity)" }.joined(separator: "|")
        return "t\(step.toTier) cap\(step.capacity) estate\(step.requiredEstateLevel) \(inputs)"
    }

    private static func fingerprint(_ step: EstateUpgradeStep) -> String {
        let inputs = step.inputs.map { "\($0.itemId)x\($0.quantity)" }.joined(separator: "|")
        return "t\(step.toTier) lvl\(step.requiredPlayerLevel) silver\(step.silverCost) \(inputs)"
    }

    private static func fingerprint(_ item: Item) -> String {
        let effects = item.effects.map { effect -> String in
            switch effect {
            case .restoreVigor(let amount):         return "vigor:\(amount)"
            case .restoreHP(let amount):            return "hp:\(amount)"
            case .restoreVigorPercent(let percent): return "vigor%:\(percent)"
            case .restoreHPPercent(let percent):    return "hp%:\(percent)"
            case .sleepWard:                        return "sleepWard"
            case .vigorThrift(let percent, let seconds): return "thrift:\(percent)/\(seconds)"
            }
        }.joined(separator: "|")
        let gear = item.gearStats.map {
            "\($0.attack)/\($0.defense)/\($0.hp)/\($0.crit)/\($0.dodge)/\($0.accuracy)"
        } ?? "-"
        return [
            item.id, item.nameKey, item.type.rawValue, "\(item.tier)",
            "iLvl\(item.itemLevel)", item.rarity, item.setId ?? "-", "\(item.stackable)",
            effects, item.slot?.rawValue ?? "-", gear, item.icon ?? "-",
            item.descriptionKey ?? "-", item.teachesRecipe ?? "-",
            "dur\(item.maxDurability.map(String.init) ?? "-")"
        ].joined(separator: " · ")
    }

    private static func fingerprint(_ enemy: Enemy) -> String {
        let loot = enemy.lootTable
            // A fixed count prints as it did before a range could stand here
            // (2026-12-25), so only a row that rolls moves the half.
            .map { drop in
                let count = drop.quantity.count == 1 ? "\(drop.quantity.lowerBound)"
                    : "\(drop.quantity.lowerBound)-\(drop.quantity.upperBound)"
                return "\(drop.itemId)@\(drop.chance)x\(count)"
            }
            .joined(separator: "|")
        return [
            enemy.id, enemy.nameKey, "\(enemy.tier)", "\(enemy.hp)", "\(enemy.attack)",
            "\(enemy.defense)", "\(enemy.crit)/\(enemy.dodge)/\(enemy.accuracy)",
            "L\(enemy.level)", enemy.archetype.rawValue,
            "weight\(enemy.spawnWeight)",
            "\(enemy.depthRange.lowerBound)...\(enemy.depthRange.upperBound)",
            loot, enemy.icon, "\(enemy.xpReward)"
        ].joined(separator: " · ") + (enemy.beyondHorizon ? " · beyondHorizon" : "")
    }

    private static func fingerprint(_ recipe: Recipe) -> String {
        let inputs = recipe.inputs.map { "\($0.itemId)x\($0.quantity)" }.joined(separator: "|")
        return [
            recipe.id, recipe.category.rawValue, inputs,
            "\(recipe.output.itemId)x\(recipe.output.quantity)",
            "fee\(recipe.silverFee)"
        ].joined(separator: " · ")
    }
}
