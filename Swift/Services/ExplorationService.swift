//
//  ExplorationService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 21.04.2026.
//
//  Per-step logic for the active exploration loop.
//
//  Responsibilities:
//    - Roll the outcome of a step (nothing / loot / silver / herb / encounter / trip).
//    - Resolve combat via autobattle (passive expeditions) on top of
//      `CombatService.applyAttack` — the active CombatController shares the
//      same primitives so a fight resolves with the same odds in either mode.
//    - Drain vigor and apply starvation HP loss on room transitions.
//
//  The service mutates the `User` model in place; callers persist via
//  `saveAndCache`. Loot drops are added directly to the player's inventory
//  (inventory == expedition bag per design), as many units as still fit; the
//  outcome enum carries what was found and what was taken back to the UI.
//

import Fluent
import Foundation

// MARK: - Step outcomes

public enum StepOutcome: Sendable {
    case nothing
    /// `quantity` found, `taken` of them put in the bag (0…quantity); the rest
    /// stays on the ground because the bag is full.
    case loot(itemId: String, quantity: Int, taken: Int)
    /// A plant in the grass (2026-11-05, `spec-bestiary.md` §16): the herb
    /// event, rolled from `zones.json` → `herbs`, one at a time. Its own case,
    /// not a `.loot`, because it is its own line on the step and its own count
    /// in the 🏕 report; the bag and the haul take it exactly as they take a find.
    case herb(itemId: String, quantity: Int, taken: Int)
    /// Coins found on the ground, already added to `user.silver`.
    ///
    /// Credited inside `rollStep` rather than accumulated and granted at the
    /// end the way passive XP is, and the difference is deliberate: XP is
    /// accumulated because `passive.xpMultiplier` has to be applied ONCE or a
    /// mid-run restart re-rounds every partial total. Silver has no multiplier
    /// and no rounding, so an integer add per step cannot drift — which is the
    /// same reason `rollLoot` puts items in the bag as it finds them. It also
    /// means a passive run that ends in death keeps the coins, like its XP:
    /// `applyDeath` empties the bag and silver was never in it.
    case silver(amount: Int)
    case trip(hpLost: Int)
    /// Winter (2026-12-01, `spec-winter-forest.md` §3.4): a hunter's fire on
    /// the active walk. `beastId` is the creature of the next band deeper, the
    /// one he names (nil past the last band). The roast is a tap on the
    /// meeting's own message, never part of the step.
    case campfire(beastId: String?)
    /// Winter (§3.5): the trader's sled in a drift. The help is a tap on the
    /// meeting's own message; the step itself costs only the walk.
    case sled
    /// The Christmas event's wolf cub (2026-12-03, `event-christmas-2026.md`
    /// §4.1): the step IS the find — no fight, no find of its own. «🐾 Забрати
    /// додому» is a tap on the find's own message, never part of the step.
    case cubFound
    /// The Christmas deer on its km (2026-12-06: met without a fight — its km's
    /// beast guarded it before). The choice is a message of its own.
    case deerMet
    /// The Compass (2026-12-17, `spec-compass.md` §3.4): the step onto the last
    /// death's km with a Compass in hand IS the find — no fight, no find of its
    /// own. The stash is a message of its own under the step.
    case stashFound
    /// Active mode: an enemy is in front of the player and the controller
    /// should hand off to CombatController. The fight isn't resolved yet —
    /// no HP / vigor has been spent on the encounter itself (only the
    /// walk-room drain for the step). Caller persists `combatEnemyId` /
    /// `combatEnemyHP` on the ExplorationState row.
    case encounterStarted(enemy: Enemy)
    case encounterWon(enemy: Enemy, rounds: Int, hpLost: Int, vigorLost: Int, loot: [(itemId: String, quantity: Int, taken: Int)])
    case encounterLost(enemy: Enemy, rounds: Int, hpLost: Int, vigorLost: Int)

    /// The root (in winter the ice) — what `TripStreak` counts.
    public var isTrip: Bool {
        if case .trip = self { return true }
        return false
    }
}

/// One step's damage ledger: the event the forest rolled, and the hunger tick,
/// which is charged independently of it.
///
/// Two fields because they are two losses. Folding them into one number is the
/// defect this type exists to prevent: `.trip` used to report
/// `tripDmg + starvationLoss` under the root's own label, so a player at 211
/// max HP read "the root took 22" when the root took 11 and hunger took the
/// other 11. Most exits were worse than fused: ten of this function's returns
/// are reachable while starving, and only the two `.starvationOnly` ones carried
/// the tick. One named a beast for it. The other six took the HP off `user.hp`
/// and reported nothing at all — because carrying it was each branch's job to
/// remember, and most branches did not.
///
/// Carrying it on the RESULT is what makes that unforgettable: the branch
/// decides the event, `rollStep` attaches the tick, and every renderer prints
/// both on their own lines.
public struct StepResult: Sendable {
    public let outcome: StepOutcome
    /// HP hunger took this step, already deducted from `user.hp`. Zero unless
    /// the step began at 0 Vigor — the step that spends the last of it is fed.
    public let starvationHpLost: Int

    public init(outcome: StepOutcome, starvationHpLost: Int) {
        self.outcome = outcome
        self.starvationHpLost = starvationHpLost
    }
}

// MARK: - Autobattle result (Phase 4 stub)

public struct AutobattleResult: Sendable {
    public let playerWon: Bool
    public let rounds: Int
}

public enum ExplorationService {

    // Event weights come from `tuning/exploration.json`, which holds TWO tables.
    //
    //   weightTiers — keyed on how many times THIS expedition entered that km:
    //     tier 0 (fresh)       — first entry
    //     tier 1 (walked once) — and therefore the whole walk home, by
    //       construction: every km on the way back was walked once on the way
    //       out. NOT a decay since 2026-09-10 — it carries MORE encounters than
    //       fresh ground, because a beast wanders back onto a km you passed an
    //       hour ago while a stripped berry bush does not regrow. Its FORAGE is
    //       what decays.
    //     tier 2+ (bare)       — third entry on, the km is picked clean;
    //       encounter and trip go to zero, which is the brake on pacing between
    //       two km to farm them.
    //
    //   passive.weights — what an unattended walk rolls past `freshStepCount`.
    //     A separate row since 2026-09-10. It used to be tier 1, and leaving it
    //     there once tier 1 got denser would have handed the mode nobody watches
    //     a higher fight rate than the mode they play.
    //
    // Trip risk is the same small chance at tiers 0 and 1 because roots don't
    // "learn" — it drops to zero at tier 2+ alongside every other interesting
    // outcome. Starvation HP still ticks on every step.
    static var weightTotal: Int { Catalogs.current.tuningExploration.eventWeightTotal }

    /// Discounts and decay applied to an unattended expedition.
    static var passiveTuning: PassiveExpeditionTuningDTO {
        Catalogs.current.tuningExploration.passive
    }

    // Trip damage (% of max HP).
    static var tripDamagePercent: Double { Catalogs.current.tuningExploration.tripDamagePercent }

    /// The most trips in a row (`TripStreak`); nil is no cap.
    static var tripMaxInARow: Int? { Catalogs.current.tuningExploration.tripMaxInARow }

    /// The four event weights for one step, chosen by how many times the room
    /// has already been entered this expedition (0 = fresh, 1 = reduced,
    /// 2+ = bare; a negative count falls to bare, as the original `default`
    /// arm did).
    ///
    /// Lifted out of `rollStep` so the migration digest can replay it. The body
    /// is a `switch` today and a table lookup once the weights live in
    /// `tuning/exploration.json`, and a table that replaces control flow has to
    /// be *proven* equal across the range rather than assumed equal — the same
    /// treatment `ArenaCatalog.leagueKey` got in batch B. `rollStep` itself
    /// needs a `User` and a `Database`, so it can never be replayed directly.
    struct EventWeights: Sendable {
        let nothing: Int
        let loot: Int
        let encounter: Int
        let trip: Int
        /// Coins on the ground. Its weight comes out of `loot` in the shipped
        /// table, because that is what a find IS — the bucket is a second kind
        /// of loot, not a second kind of nothing.
        let silver: Int
        /// A plant (2026-11-05). Its weight came out of `nothing`, so the
        /// materials and the food the trail gives are unchanged.
        let herb: Int
    }

    /// What a passive step past `freshStepCount` rolls. Its own row since
    /// 2026-09-10 — it used to borrow `priorVisits == 1`, which is the walk
    /// home, and the walk home is now DENSER in encounters than fresh ground.
    /// Sharing that row would have given the mode nobody watches a higher fight
    /// rate than the mode they play.
    static var passiveWeights: EventWeights {
        let w = Catalogs.current.tuningExploration.passive.weights
        return EventWeights(nothing: w.nothing, loot: w.loot,
                            encounter: w.encounter, trip: w.trip, silver: w.silver, herb: w.herb)
    }

    static func weights(forPriorVisits priorVisits: Int,
                        mode: ExplorationMode = .active) -> EventWeights {
        // A passive step past the fresh one has no visit count worth consulting
        // — an unattended walk only ever goes outward, so every step after the
        // first is "not fresh" and nothing more. It reads its own table.
        if mode == .passive && priorVisits > 0 { return passiveWeights }
        let tiers = Catalogs.current.tuningExploration.weightTiers
        // Exact match, otherwise the LAST row — NOT "the greatest row at or
        // below the query". The switch this replaced had arms for 0 and 1 and a
        // `default` that swallowed everything else, negatives included, so a
        // negative visit count must land on the bare tier. A "greatest row at
        // or below" lookup would find nothing for −1 and fall back to the fresh
        // tier, quietly making re-entered rooms generous. The validator pins
        // the rows to a contiguous 0,1,2,… run so "last" cannot drift.
        let row = tiers.first { $0.priorVisits == priorVisits } ?? tiers[tiers.count - 1]
        return EventWeights(nothing: row.nothing, loot: row.loot,
                            encounter: row.encounter, trip: row.trip, silver: row.silver, herb: row.herb)
    }

    /// What the silver bucket can pay, straight from the tuning table.
    static var silverDenominations: [SilverDenominationDTO] {
        Catalogs.current.tuningExploration.silverDenominations
    }

    /// Winter in the forest, or nil when the tuning carries none.
    static var winterTuning: WinterTuningDTO? {
        Catalogs.current.tuningExploration.winter
    }

    /// Is it winter in the forest at `date`? The one reading of the season —
    /// the step roll, the step card and the 🏕 report all ask it, in the game
    /// day's time zone (`spec-winter-forest.md` §3.1).
    public static func isWinter(at date: Date = Date()) -> Bool {
        ForestWinter.isWinter(at: date, window: winterTuning,
                              timeZoneId: Catalogs.current.tuningTime.realTime.dayTimeZoneId)
    }

    // MARK: - Rolling a step

    /// Roll one step: drain vigor, apply starvation HP if the step began
    /// starving, then produce an outcome. Caller applies the outcome to DB / UI
    /// separately (loot is already added to inventory by this function though).
    ///
    /// `priorVisits` picks the weight tier: 0 = fresh, 1 = reduced, 2+ = bare
    /// (only `.nothing` can fire). The controller passes the room's current
    /// visit count *before* incrementing it for this step.
    ///
    /// The hunger tick rides on the returned `StepResult`, never inside an
    /// event's own number — see `StepResult`.
    ///
    /// `meetings` are the winter meetings this step may roll (the active walk
    /// in winter, each not yet met this walk — `ForestWinter.available`). Their
    /// weights come out of the find bucket; the 🏕 run passes none, so its
    /// rows keep their finds.
    ///
    /// `cub` is the holiday's cub block when this step may bring the player's
    /// wolf cub (an active walk, the holiday open, no cub yet — the caller
    /// asks), with whether the step heads home: `CubMath.findsCub` decides,
    /// before every other bucket, like the holiday pumpkin.
    ///
    /// `tripsInARow` is how many trips came straight before this step on this
    /// walk (2026-12-19, `TripStreak`): at `tripMaxInARow` the step rolls
    /// without the trip. Required, never defaulted — a caller that forgot it
    /// would roll a fourth root as if it were the first. The caller keeps the
    /// count with `TripStreak.next` on the outcome.
    public static func rollStep(for user: User, kmDepth: Int, priorVisits: Int = 0, mode: ExplorationMode = .active,
                                tripsInARow: Int,
                                meetings: Set<WinterMeeting> = [], cub: (dto: EventCubDTO, homeward: Bool)? = nil,
                                deer: Bool = false, stash: Bool = false, on db: any Database) async throws -> StepResult {
        // Hunger is the state a step BEGINS in, so it is read before the step
        // pays for itself. Read after the drain (until 2026-10-08), the step
        // that spent the last Vigor — paid in full, 2 → 0 — was charged for
        // hunger as well: a public-test player at 2/120 lost 6 HP on a step they
        // had paid for, and on 2026-09-12 that tick finished a level-20 archer
        // who would have walked on with 3 HP. A half-paid step (1 Vigor against
        // a cost of 2) is the last fed one too; the step after it is not.
        let beganStarving = VigorService.isStarving(user)

        // Vigor drain for the walk itself.
        _ = VigorService.drain(user, action: .walkRoom)

        // The km is walked the moment it is paid for, whatever the step then
        // rolls. Here rather than in the controllers because all three ways to
        // walk — step out, step back, passive expedition — come through this
        // function, and the alternative is three callers each remembering a
        // counter. Same reason `StepResult` carries the hunger tick.
        // The TALLY only. The depth record is banked at the manor door from
        // `ExplorationState.maxDepthKm`, because a km walked is not a km
        // returned from — see `User.bankDepth`.
        user.recordStep()

        // Starvation HP tick: every step that began at 0 Vigor.
        let starvationLoss = beganStarving ? VigorService.applyStarvationHPLoss(user) : 0

        // Pick weights by tier.
        let tier = weights(forPriorVisits: priorVisits, mode: mode)
        var wNothing = tier.nothing
        var wLoot = tier.loot
        let wEncounter = tier.encounter
        let wTrip = tier.trip
        let wSilver = tier.silver
        let wHerb = tier.herb
        // Winter's meetings, taken from the finds before the card reweights
        // them — the find bucket the data names is the one they share.
        let winter = ForestWinter.meetingWeights(available: mode == .active ? meetings : [],
                                                 tuning: winterTuning)
        let wCampfire = min(winter.campfire, max(0, wLoot))
        let wSled = min(winter.sled, max(0, wLoot - wCampfire))
        wLoot -= wCampfire + wSled

        // Phase 6.4 — Fortune Teller hook. The active card's
        // `lootChanceMultiplier` (default 1.0) reweights the `loot`
        // bucket; we then compensate by shifting weight in/out of
        // `nothing` so the four buckets still sum to `weightTotal`
        // (the roll RNG range stays 0..<100). Negative multipliers
        // shift weight FROM loot INTO nothing; positive multipliers
        // the reverse. Encounter / trip are untouched — the Fool's
        // luck doesn't summon a bear.
        let lootMult = user.activeFortuneEffect?.lootChanceMultiplier ?? 1.0
        if lootMult != 1.0 {
            let originalLoot = wLoot
            let adjustedLoot = max(0, Int((Double(originalLoot) * lootMult).rounded()))
            let delta = adjustedLoot - originalLoot
            // Shift the difference from/to `nothing` so the total stays
            // at `weightTotal`. Floored at 0 — if the shift would push
            // nothing negative we cap (loot gets the rest, rare).
            let newNothing = wNothing - delta
            if newNothing >= 0 {
                wLoot = adjustedLoot
                wNothing = newNothing
            } else {
                wLoot = wLoot + wNothing  // absorb whatever nothing had
                wNothing = 0
            }
        }

        // Every exit pairs its event with the tick, so no branch can drop it.
        func step(_ outcome: StepOutcome) -> StepResult {
            StepResult(outcome: outcome, starvationHpLost: starvationLoss)
        }

        // The Compass's stash (2026-12-17, `spec-compass.md` §3.4): first of
        // all — the player's own things, paid for — on the active walk only;
        // the caller decides the km and that a Compass is held. Not on a step
        // hunger has just ended.
        if mode == .active, stash, user.hp > 0 {
            return step(.stashFound)
        }
        // The wolf cub (2026-12-03): rolled first, on the active walk only, by
        // the one rule (`CubMath.findsCub`) — a step that brings it brings
        // nothing else. Not on a step hunger has just ended.
        if mode == .active, let cub, user.hp > 0,
           CubMath.findsCub(km: kmDepth, homeward: cub.homeward, roll: Double.random(in: 0..<1), cub: cub.dto) {
            return step(.cubFound)
        }
        // The Christmas deer (2026-12-03): on its km the step is the deer — met
        // without a fight since 2026-12-06, the owner's pick (the caller decides
        // the km and whether the deer is out on this walk).
        if mode == .active, deer, user.hp > 0 {
            return step(.deerMet)
        }

        // Pick the event bucket. After `tripMaxInARow` trips straight the roll
        // stops short of the trip — the last bucket — so the step is one of the
        // others, each in its own proportion (`TripStreak`, 2026-12-19).
        let beforeTrip = wNothing + wLoot + wSilver + wHerb + wCampfire + wSled + wEncounter
        let ceiling = TripStreak.rollCeiling(
            total: weightTotal, beforeTrip: beforeTrip,
            tripAllowed: TripStreak.allows(after: tripsInARow, cap: tripMaxInARow))
        guard ceiling > 0 else { return step(.nothing) }
        let roll = Int.random(in: 0..<ceiling)
        if roll < wNothing {
            return step(.nothing)
        }
        if roll < wNothing + wLoot {
            return step(try await rollLoot(for: user, kmDepth: kmDepth, on: db))
        }
        if roll < wNothing + wLoot + wSilver {
            return step(rollSilver(for: user))
        }
        if roll < wNothing + wLoot + wSilver + wHerb {
            return step(try await rollHerb(for: user, on: db))
        }
        if roll < wNothing + wLoot + wSilver + wHerb + wCampfire {
            return step(.campfire(beastId: EnemyCatalog.nextAhead(ofKm: kmDepth)?.id))
        }
        if roll < wNothing + wLoot + wSilver + wHerb + wCampfire + wSled {
            return step(.sled)
        }
        if roll < wNothing + wLoot + wSilver + wHerb + wCampfire + wSled + wEncounter {
            return step(try await rollEncounter(for: user, kmDepth: kmDepth, mode: mode, on: db))
        }
        _ = wTrip
        let tripDmg = max(1, Int((Double(user.effectiveMaxHp) * tripDamagePercent).rounded()))
        // The root's OWN damage and nothing else. `applyStarvationHPLoss` above
        // already took the hunger tick off `user.hp`, and it is reported on its
        // own line from `starvationHpLost`.
        user.hp = max(0, user.hp - tripDmg)
        user.recordFall()
        return step(.trip(hpLost: tripDmg))
    }

    // MARK: - Private rolls

    private static func rollLoot(for user: User, kmDepth: Int, on db: any Database) async throws -> StepOutcome {
        // Depth-aware FORAGING pool, from `content/data/zones.json` since Phase
        // 8E — it was two Swift arrays and a nested ternary here, the last
        // content left in code after Phase 3 emptied every catalog. Hide and
        // raw meat are deliberately absent: they drop only from kills, through
        // the enemy loot tables. Each id in a pool has a matching
        // `exploration.find.<id>` locale line, which the validator enforces.
        //
        // The `?? "mat.pine_lumber"` fallback went with the arrays. A zone that
        // covers no km is a content gap the validator reports; handing out
        // lumber forever instead is the same silent-wrong-item bug that made
        // every encounter past km 35 a wild boar.
        //
        // Nothing to find here. The hunger tick, if there was one, rides on
        // `StepResult` — this branch used to have to remember it, and the
        // branch below that DID find something never did, so a starving player
        // who picked a berry lost 5% of max HP with the screen saying only
        // "found 2 berries".
        guard let entry = ZoneCatalog.rollForage(atDepth: kmDepth) else {
            return .nothing
        }
        // How many is the entry's own (`zones.json` → `quantity`): 1–2 unless
        // it names a range — the ore's 2–4 since 2026-11-13, `spec-bestiary.md`
        // §13.6. `OpeningLedger` counts each entry at the mean of the same range.
        let quantity = Int.random(in: entry.quantity)
        let taken = try await pickUp(entry.itemId, quantity: quantity, for: user, on: db)
        return .loot(itemId: entry.itemId, quantity: quantity, taken: taken)
    }

    /// One plant from the forest's herb pool (`ZoneCatalog.rollHerb`), into the
    /// bag if it fits — the same `pickUp` as a find. One at a time, the owner's
    /// sample. An empty pool finds nothing rather than a stand-in: the
    /// validator refuses weights that roll the event with no pool behind them.
    private static func rollHerb(for user: User, on db: any Database) async throws -> StepOutcome {
        guard let itemId = ZoneCatalog.rollHerb() else { return .nothing }
        let taken = try await pickUp(itemId, quantity: 1, for: user, on: db)
        return .herb(itemId: itemId, quantity: 1, taken: taken)
    }

    /// Put as many of a find in the bag as still fit and return that count;
    /// the rest stays on the ground. Partial on purpose (2026-10-22, the
    /// owner's pick): a find not taken is lost, so all-or-nothing made one
    /// free slot and a find of two cost both units and leave the slot empty.
    /// The warehouse's harvest is all-or-nothing for a different reason — a
    /// yield left standing on the plot is still there next time.
    private static func pickUp(_ itemId: String, quantity: Int, for user: User, on db: any Database) async throws -> Int {
        let taken = try await InventoryEntry.unitsThatFit(itemId, upTo: quantity, for: user, on: db)
        if taken > 0 {
            try await InventoryEntry.add(itemId, quantity: taken, to: user, on: db)
        }
        return taken
    }

    /// Coins under a root. Picks a denomination by weight and credits it.
    ///
    /// Depth does not enter, deliberately. Every other reward in the forest
    /// scales with how deep it was taken, and making this one scale too would
    /// turn a piece of flavour into a progression lever that has to be balanced
    /// against the estate — for a faucet the economy already has a surplus of.
    /// A find is a find at km 1 and at km 40, and it stops mattering on its own
    /// as the player's purse grows, which is the intended life of the mechanic.
    ///
    /// Untouched by the Fortune Teller's `lootChanceMultiplier` for the same
    /// reason encounters are: the card reweights what the forest GIVES, and the
    /// bucket it names is `loot`. A card that also multiplied coin finds would
    /// be a silver card wearing a luck card's name.
    private static func rollSilver(for user: User) -> StepOutcome {
        let table = silverDenominations
        // Unreachable through a validated bundle — `silver_without_denominations`
        // is an error. Kept because `rollStep` must return something, and the
        // honest something is the empty step rather than a crash or a free coin.
        let total = table.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return .nothing }
        var roll = Int.random(in: 0..<total)
        for row in table {
            roll -= max(0, row.weight)
            if roll < 0 {
                user.silver += row.amount
                return .silver(amount: row.amount)
            }
        }
        // Floating-point drift has no part here (the weights are Int), so this
        // is reachable only if every row was non-positive, which `total > 0`
        // already excluded. The last row is still the correct answer.
        let last = table[table.count - 1]
        user.silver += last.amount
        return .silver(amount: last.amount)
    }

    private static func rollEncounter(for user: User, kmDepth: Int, mode: ExplorationMode, on db: any Database) async throws -> StepOutcome {
        // Nothing but `applyStarvationHPLoss` has touched HP this step, so a
        // player at zero here was finished by hunger before anything could
        // step out of the trees — there is no fight to have. It used to return
        // `.encounterLost(rounds: 0)` against a beast picked for the km, and
        // the death screen then read "the bear broke your guard after 0
        // rounds" about an animal that never appeared. The truth is an empty
        // step plus the tick, which `StepResult` now carries.
        if user.hp <= 0 { return .nothing }

        // Born at the estate's strength (`spec-bestiary.md` §11) — the first of
        // the scaling's two funnels, and the only one the passive autobattle
        // ever sees. The active hand-off stores THIS creature's HP on the row,
        // and `ExplorationState.combatEnemy(for:)` reads it back at the same tier.
        guard let enemy = EnemyCatalog.pickFor(kmDepth: kmDepth)?
            .scaled(forEstateTier: user.estateLevel) else {
            return .nothing
        }

        // Active mode hands off to CombatController — no HP/vigor spent on the
        // encounter itself yet. Passive mode resolves it on the spot via
        // autobattle since there's no UI to prompt the player from a Task.
        if mode == .active {
            return .encounterStarted(enemy: enemy)
        }

        let hpBefore = user.hp
        let vigorBefore = user.vigor
        let result = resolveAutobattle(player: user, enemy: enemy)
        let hpLost = max(0, hpBefore - user.hp)
        let vigorLost = max(0, vigorBefore - user.vigor)

        if result.playerWon {
            let picked = try await awardEncounterDrops(for: user, enemy: enemy, on: db)
            return .encounterWon(enemy: enemy, rounds: result.rounds, hpLost: hpLost, vigorLost: vigorLost, loot: picked)
        } else {
            return .encounterLost(enemy: enemy, rounds: result.rounds, hpLost: hpLost, vigorLost: vigorLost)
        }
    }

    /// The loot-drop step of a won fight, for both kinds: `rollEncounter` runs
    /// it after the autobattle and CombatController at victory time. Drops are
    /// taken in loot-table order, each as far as the bag still has room.
    public static func awardEncounterDrops(for user: User, enemy: Enemy, on db: any Database) async throws -> [(itemId: String, quantity: Int, taken: Int)] {
        var picked: [(itemId: String, quantity: Int, taken: Int)] = []
        for drop in rollLootDrops(for: enemy) {
            let taken = try await pickUp(drop.itemId, quantity: drop.quantity, for: user, on: db)
            picked.append((drop.itemId, drop.quantity, taken))
        }
        return picked
    }

    // MARK: - Autobattle (passive mode)

    /// Simulate rounds until one side dies or a safety cap hits. Mutates
    /// `player.hp` / `player.vigor` directly. Shares hit / miss / crit
    /// primitives with the active CombatController via `CombatService.applyAttack`,
    /// so the same fight resolves with the same odds in both modes. Both sides
    /// roll with their real crit / dodge / accuracy (since Phase 5A), and the
    /// creature arrives already at the estate's strength — `rollEncounter`
    /// scaled it before handing it over.
    public static func resolveAutobattle(player: User, enemy: Enemy) -> AutobattleResult {
        var enemyHP = enemy.hp
        var rounds = 0
        let maxRounds = 50  // safety cap

        let playerAtk = player.effectiveAttack
        let playerDef = player.effectiveDefense
        let playerCrit = player.effectiveCrit
        let playerAcc  = player.effectiveAccuracy
        let playerDodge = player.effectiveDodge

        while player.hp > 0 && enemyHP > 0 && rounds < maxRounds {
            rounds += 1
            _ = VigorService.drain(player, action: .combatRound)

            // Player strikes first.
            let playerHit = CombatService.applyAttack(
                attackerATK: playerAtk, attackerCrit: playerCrit, attackerAcc: playerAcc,
                attackerLevel: player.level,
                defenderDEF: enemy.defense, defenderDodge: enemy.dodge,
                defenderLevel: enemy.level
            )
            switch playerHit {
            case .miss: break
            case .hit(let d), .crit(let d): enemyHP -= d
            }
            if enemyHP <= 0 { break }

            // Enemy counter. Enemies carry real crit / dodge / accuracy since
            // Phase 5A — this used to pass literal zeros on both sides, which
            // is why no beast in the game had ever landed a critical hit.
            let enemyHit = CombatService.applyAttack(
                attackerATK: enemy.attack, attackerCrit: enemy.crit, attackerAcc: enemy.accuracy,
                attackerLevel: enemy.level,
                defenderDEF: playerDef, defenderDodge: playerDodge,
                defenderLevel: player.level
            )
            switch enemyHit {
            case .miss: break
            case .hit(let d), .crit(let d): player.hp = max(0, player.hp - d)
            }
        }

        // What the fight cost is read off the player by the caller
        // (`rollEncounter`), before and after — the only numbers that include
        // every round's real drain.
        return AutobattleResult(playerWon: enemyHP <= 0 && player.hp > 0, rounds: rounds)
    }

    // MARK: - Loot drops

    private static func rollLootDrops(for enemy: Enemy) -> [(itemId: String, quantity: Int)] {
        var drops: [(itemId: String, quantity: Int)] = []
        for drop in enemy.lootTable {
            if Double.random(in: 0...1) < drop.chance {
                drops.append((drop.itemId, Int.random(in: drop.quantity)))
            }
        }
        return drops
    }
}
