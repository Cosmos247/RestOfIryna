//
//  ExplorationState.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 21.04.2026.
//
//  Presence of a row = the player is currently out exploring. Absent row =
//  at the estate. `stepsDeep` is the current km distance from the manor.
//  Loot collected during the expedition lives in the regular `inventory`
//  table (per design — inventory IS the expedition bag). On death the caller
//  wipes it through `InventoryEntry.wipeOnDeath`, which spares worn gear and
//  the bound class weapon.
//
//  Phase 3.2 additions:
//    - `visited_rooms` — JSON dict of km → visit count. Rolled events pick
//      their weight table from the prior count at that km: tier 0 fresh,
//      tier 1 reduced, tier 2+ bare. Cleared with the row on return / death.
//    - `returning` column exists on the schema (from an earlier 3.2 design
//      pass) but is no longer used — the Step Back button is the canonical
//      reverse action. Column stays dormant; no data migration needed.
//
//  Phase 3.3 additions:
//    - `mode` — "active" / "passive". Nil = active (back-compat).
//    - `ends_at` — when the passive expedition's timer finishes. Nil for active.
//    - `report_json` — serialized `PassiveReport` written by the scheduler
//      when it completes the simulation, read by the controller when the
//      player next opens the exploration screen. Nil for active or in-flight
//      passive.
//

import Fluent
import Foundation

final public class ExplorationState: Model, @unchecked Sendable {
    public static let schema = "exploration_state"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    @Field(key: "steps_deep")
    public var stepsDeep: Int

    /// The deepest km THIS run reached \u2014 its high-water mark, which `stepsDeep`
    /// cannot serve because the walk home counts back down. The depth
    /// leaderboard is banked from here at the manor door, so a governor who
    /// never came back never banks anything.
    @Field(key: "max_depth_km")
    public var maxDepthKm: Int

    /// Added in Phase 3.2. JSON-encoded map of km → visit count. Each entry
    /// into a room increments its count; the rolled event's weight table
    /// uses the *prior* count (0 = fresh, 1 = reduced, 2+ = bare).
    /// Nullable for forward compatibility with 3.1 rows; nil = empty map.
    @OptionalField(key: "visited_rooms")
    public var visitedRoomsJSON: String?

    // MARK: - Phase 3.3 passive expedition fields

    /// "active" / "passive". Nil (legacy) is interpreted as active.
    @OptionalField(key: "mode")
    public var modeRaw: String?

    /// For passive mode: the wall-clock time at which the scheduler should
    /// run the simulation and deliver the report. Nil for active rows.
    @OptionalField(key: "ends_at")
    public var endsAt: Date?

    /// JSON-encoded `PassiveReport` written by the scheduler once the
    /// simulation finishes. Its presence means "report is ready to show".
    @OptionalField(key: "report_json")
    public var reportJSON: String?

    /// JSON-encoded `RunningPassiveReport` snapshot updated after every
    /// simulated step. Holds the running outcome counters, loot totals, and
    /// HP/vigor at expedition start. Restored by `runLive` after a bot
    /// restart so the final report is complete even when the simulation
    /// was interrupted mid-way. Nil for active rows and for legacy passive
    /// rows created before the AddPassiveRunningReport migration.
    @OptionalField(key: "running_report_json")
    public var runningReportJSON: String?

    // MARK: - Phase 4.1 combat fields

    /// ID of the enemy the player is currently fighting. Non-null on both
    /// `combatEnemyId` AND `combatEnemyHP` = active combat. Both null = no
    /// combat (the expedition row itself stays put across combats).
    @OptionalField(key: "combat_enemy_id")
    public var combatEnemyId: String?

    /// Remaining HP of the enemy currently being fought. See `combatEnemyId`
    /// for the live-combat invariant.
    @OptionalField(key: "combat_enemy_hp")
    public var combatEnemyHP: Int?

    // MARK: - Phase 4.2 stance fields

    /// Active Super-technique stance ID (`bloodlust` / `hawks_eye` /
    /// `arcane_resonance`). Non-null on both `combatStance` AND
    /// `combatStanceRoundsLeft` = stance currently buffing the player.
    @OptionalField(key: "combat_stance")
    public var combatStance: String?

    /// Rounds remaining on the active stance — decremented at the end of each
    /// player action. When it reaches zero the controller clears both stance
    /// fields and emits an "expire" narrative.
    @OptionalField(key: "combat_stance_rounds_left")
    public var combatStanceRoundsLeft: Int?

    // MARK: - Phase 4.2.3 special defense effects

    /// Rounds remaining where the player's swings treat enemy DEF as 0.
    /// Set by warrior's Iron Bulwark to "split armor" for the next attack.
    /// Decremented at the end of each player action via tickDefenseEffects.
    @OptionalField(key: "combat_enemy_def_debuff")
    public var combatEnemyDefDebuff: Int?

    /// Rounds of burn left on the enemy, and the damage each tick deals.
    /// Damage is frozen at cast time from the caster's ATK — see `AddCombatBurn`.
    @OptionalField(key: "combat_enemy_burn_rounds")
    public var combatEnemyBurnRounds: Int?

    @OptionalField(key: "combat_enemy_burn_damage")
    public var combatEnemyBurnDamage: Int?

    /// Rounds remaining of the archer's Shadow Veil "lingering shadow". While
    /// it is up, the incoming counter is rolled against the player's dodge
    /// MULTIPLIED by `CombatService.SpecialDefense.shadowVeilDodgeMultiplier`
    /// — a multiple of their own rating rather than the flat +50 it was until
    /// Phase 8D. That declaration owns the rate and the reason; restating
    /// either here is how the two drift apart. Decremented at the end of each
    /// player action by `tickDefenseEffects`.
    @OptionalField(key: "combat_player_dodge_buff")
    public var combatPlayerDodgeBuff: Int?

    // MARK: - Phase 4.2 per-fight technique budget

    /// Special Attack uses left in this fight (max 2; set on beginCombat,
    /// decremented on each tap, hides the button at 0).
    @OptionalField(key: "combat_special_atk_uses")
    public var combatSpecialAtkUses: Int?

    /// Special Defense uses left (max 2).
    @OptionalField(key: "combat_special_def_uses")
    public var combatSpecialDefUses: Int?

    /// Super uses left (max 1). Independent of stance lifecycle — once spent,
    /// the player can't activate another Super even if the previous stance has
    /// already expired.
    @OptionalField(key: "combat_super_uses")
    public var combatSuperUses: Int?

    /// Player action counter for the current fight. Starts at 0 on
    /// `beginCombat`, incremented at the top of `finishRound` so the very
    /// first action displays "Раунд 1" in the status card. Cleared in
    /// `endCombat`. Nil for fights started before the AddCombatRound
    /// migration shipped (read defensively as 0).
    @OptionalField(key: "combat_round")
    public var combatRound: Int?

    /// Failed escape attempts in the CURRENT fight (2026-09-15). Starts at 0 on
    /// `beginCombat`, bumped by each failed Flee, cleared in `endCombat`.
    ///
    /// Per fight, not per expedition: leaving one beast behind must not make
    /// the next one easier to leave, or the ceiling becomes a resource the
    /// player spends rather than a floor under a bad run. Read defensively as 0
    /// — nil for fights already in flight when AddCombatFleeFails shipped.
    @OptionalField(key: "combat_flee_fails")
    public var combatFleeFails: Int?

    /// The running numbers of the CURRENT fight — what it cost, what dealt
    /// what — as JSON (`CombatTally`), written to `fight_log` when the fight
    /// ends (2026-09-27). Set by `beginCombat`, cleared by `endCombat`. Read
    /// through `combatTally`; nil for a fight already in flight when
    /// AddCombatTally shipped, which then simply leaves no log row.
    @OptionalField(key: "combat_tally")
    public var combatTallyJSON: String?

    /// What an active walk has put in the bag so far, as JSON
    /// (`ExpeditionHaul`), named at the manor door as «Принесено:»
    /// (2026-10-23). Set empty by `begin`; nil on a passive run and on a walk
    /// already in flight when AddExplorationHaul shipped, which comes home
    /// without the list. Read and written through `haul` / `recordHaul`.
    @OptionalField(key: "haul")
    public var haulJSON: String?

    // MARK: - A holiday's manor (2026-10-29)

    /// The holiday whose manor this walk is inside, or nil in the forest. Set
    /// at the gate (`ManorService.enter`), cleared by the close; a death ends
    /// the row. `content/spec/event-veles-night.md`.
    @OptionalField(key: "manor_event_id")
    public var manorEventId: String?

    /// The depth reached in the manor — the creature now fought stands here.
    @OptionalField(key: "manor_depth")
    public var manorDepth: Int?

    /// The blood this descent has put in the flask, for the manor screen and
    /// the death screen. The flask itself is `EventBlood`.
    @OptionalField(key: "manor_run_blood")
    public var manorRunBlood: Int?

    /// The holiday whose entrance this walk was already shown, so passing the
    /// entrance km again does not show it twice. The button stays in the chat.
    @OptionalField(key: "manor_offered")
    public var manorOffered: String?

    // MARK: - Winter's meetings (2026-12-01, `spec-winter-forest.md`)

    /// The winter meetings this walk has already met (`"campfire,sled"`): each
    /// comes at most once a walk. Read through `winterMet`.
    @OptionalField(key: "winter_met")
    public var winterMetRaw: String?

    /// The meeting whose message stands open under the last step — its kind (a
    /// fire's with what it has roasted: `openWinterOffer`, `campfireRoasted`),
    /// the km it stands at and the message's id, so the next step can close
    /// it and a tap can tell its own message from an older one. All three nil
    /// once it is closed.
    @OptionalField(key: "winter_offer")
    public var winterOffer: String?

    @OptionalField(key: "winter_offer_km")
    public var winterOfferKm: Int?

    @OptionalField(key: "winter_offer_message_id")
    public var winterOfferMessageId: Int?

    // MARK: - The wolf cub (2026-12-03, `event-christmas-2026.md`)

    /// The find's message («🐾 Забрати додому») standing open under the last
    /// step — the km it stands at and the message's id, so the next step can
    /// close it and a tap can tell its own message from an older one. Both nil
    /// once it is closed.
    @OptionalField(key: "cub_offer_km")
    public var cubOfferKm: Int?

    @OptionalField(key: "cub_offer_message_id")
    public var cubOfferMessageId: Int?

    /// The chase-off, once a walk: nil — the cub cannot chase in the fight
    /// standing now; false — it can (stamped when the fight begins, because the
    /// fight's keyboard is built with no database); true — it has, this walk.
    @OptionalField(key: "cub_chased")
    public var cubChased: Bool?

    /// The Christmas deer's choice on this walk: its message, so the next step
    /// can close it. (`deer_fight`, the column that marked a fight guarding the
    /// deer, is no longer read since the deer is met without one, 2026-12-06.)
    @OptionalField(key: "deer_offer_message_id")
    public var deerOfferMessageId: Int?

    /// The game day the deer was met (the review of 2026-12-04): its choice and
    /// a walk past it act on that day's deer only, never on the next day's,
    /// which the first read after 12:00 draws on the same row.
    @OptionalField(key: "deer_day")
    public var deerDay: String?

    // MARK: - The Compass's stash (2026-12-17, `spec-compass.md` §3.4)

    /// The find standing open on this walk — the km of the stash and the find's
    /// message — so the next step can end it (spend the Compass, take what is
    /// left), a restart in between keeps it, and a tap can tell its own message
    /// from an older one. Both nil until a Compass finds the stash.
    @OptionalField(key: "stash_offer_km")
    public var stashOfferKm: Int?

    @OptionalField(key: "stash_offer_message_id")
    public var stashOfferMessageId: Int?

    /// The player OPENED the stash on this find (2026-12-18, the owner): leaving
    /// the km spends the Compass only then. Nil or false — they may walk past,
    /// and the Compass and the stash both stay.
    @OptionalField(key: "stash_opened")
    public var stashOpened: Bool?

    // MARK: - Trips in a row (2026-12-19, `TripStreak`)

    /// How many trips the active walk's last steps rolled straight — the root,
    /// in winter the ice. At `tripMaxInARow` the next step rolls without one.
    /// Nil reads as none: a walk under way when the column came, or a walk
    /// that has not tripped yet. The 🏕 run keeps its own count in its report.
    @OptionalField(key: "trip_streak")
    public var tripStreak: Int?

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    public var updatedAt: Date?

    public init() {}

    public init(userID: UUID, stepsDeep: Int = 0) {
        self.$user.id = userID
        self.stepsDeep = stepsDeep
        self.maxDepthKm = stepsDeep
        self.visitedRoomsJSON = nil
        self.modeRaw = ExplorationMode.active.rawValue
        self.endsAt = nil
        self.reportJSON = nil
        self.runningReportJSON = nil
        self.combatEnemyId = nil
        self.combatEnemyHP = nil
        self.combatStance = nil
        self.combatStanceRoundsLeft = nil
        self.combatEnemyDefDebuff = nil
        self.combatPlayerDodgeBuff = nil
        self.combatEnemyBurnRounds = nil
        self.combatEnemyBurnDamage = nil
        self.combatSpecialAtkUses = nil
        self.combatSpecialDefUses = nil
        self.combatSuperUses = nil
        self.combatFleeFails = nil
        self.combatTallyJSON = nil
        self.haulJSON = nil
        self.manorEventId = nil
        self.manorDepth = nil
        self.manorRunBlood = nil
        self.manorOffered = nil
        self.winterMetRaw = nil
        self.winterOffer = nil
        self.winterOfferKm = nil
        self.winterOfferMessageId = nil
        self.cubOfferKm = nil
        self.cubOfferMessageId = nil
        self.cubChased = nil
        self.deerOfferMessageId = nil
        self.deerDay = nil
    }
}

/// Two exploration flavors that share the same state row.
public enum ExplorationMode: String, Sendable {
    case active
    case passive
}

extension ExplorationState {
    /// Map of km depth → number of times the player has entered that room.
    /// Persisted as a JSON object with string-coerced keys (JSON doesn't
    /// support integer keys). Callers should use `recordVisit` / `visitCount`
    /// rather than touching the map directly.
    public var visitedRooms: [Int: Int] {
        get {
            guard let raw = visitedRoomsJSON,
                  let data = raw.data(using: .utf8),
                  let stringMap = try? JSONDecoder().decode([String: Int].self, from: data)
            else { return [:] }
            var out: [Int: Int] = [:]
            for (k, v) in stringMap {
                if let km = Int(k) { out[km] = v }
            }
            return out
        }
        set {
            var stringMap: [String: Int] = [:]
            for (km, count) in newValue { stringMap[String(km)] = count }
            guard let data = try? JSONEncoder().encode(stringMap),
                  let raw = String(data: data, encoding: .utf8)
            else {
                visitedRoomsJSON = nil
                return
            }
            visitedRoomsJSON = raw
        }
    }

    /// Increment the visit counter at the given km. Call once per room entry.
    public func recordVisit(_ km: Int) {
        var rooms = visitedRooms
        rooms[km, default: 0] += 1
        visitedRooms = rooms
    }

    /// Number of times the player has already entered this room this
    /// expedition. Feeds the decayed-weights tier in `ExplorationService`.
    public func visitCount(_ km: Int) -> Int {
        return visitedRooms[km] ?? 0
    }
}

extension ExplorationState {
    public var mode: ExplorationMode {
        get { modeRaw.flatMap(ExplorationMode.init(rawValue:)) ?? .active }
        set { modeRaw = newValue.rawValue }
    }

    public var isPassive: Bool { mode == .passive }

    /// True when the passive simulation has produced a report that the
    /// player hasn't seen yet.
    public var hasReadyReport: Bool {
        return isPassive && reportJSON != nil
    }

    /// Seconds remaining until the passive expedition completes. 0 if already
    /// past due, nil if not a passive expedition or missing timestamp.
    public func secondsRemaining(now: Date = Date()) -> Int? {
        guard isPassive, let endsAt = endsAt else { return nil }
        return max(0, Int(endsAt.timeIntervalSince(now).rounded()))
    }
}

extension ExplorationState {
    /// Fetch the user's active exploration state, or nil if they're at the estate.
    public static func current(for user: User, on db: any Database) async throws -> ExplorationState? {
        guard let userId = user.id else { return nil }
        return try await ExplorationState.query(on: db)
            .filter(\.$user.$id, .equal, userId)
            .first()
    }

    /// Create and persist a fresh active expedition at km 0.
    @discardableResult
    public static func begin(for user: User, on db: any Database) async throws -> ExplorationState {
        guard let userId = user.id else {
            throw FluentError.idRequired
        }
        // Clean up any stale row first (shouldn't exist, but be defensive).
        if let existing = try await current(for: user, on: db) {
            try await existing.delete(on: db)
        }
        let state = ExplorationState(userID: userId, stepsDeep: 0)
        state.mode = .active
        state.haul = ExpeditionHaul(start: .init(hp: user.hp, vigor: user.vigor))
        try await state.save(on: db)
        return state
    }

    /// Create and persist a passive expedition scheduled to complete at `endsAt`.
    @discardableResult
    public static func beginPassive(for user: User, endsAt: Date, on db: any Database) async throws -> ExplorationState {
        guard let userId = user.id else {
            throw FluentError.idRequired
        }
        if let existing = try await current(for: user, on: db) {
            try await existing.delete(on: db)
        }
        let state = ExplorationState(userID: userId, stepsDeep: 0)
        state.mode = .passive
        state.endsAt = endsAt
        try await state.save(on: db)
        return state
    }

    /// Load every passive expedition regardless of user — used by the startup
    /// rescheduler to pick up in-flight runs across bot restarts.
    public static func allPassive(on db: any Database) async throws -> [ExplorationState] {
        return try await ExplorationState.query(on: db)
            .filter(\.$modeRaw, .equal, ExplorationMode.passive.rawValue)
            .all()
    }

    /// Move the expedition to `km`, keeping the run's high-water mark.
    ///
    /// **Every change of depth goes through here** \u2014 the step out, the step
    /// back and the passive walk. The depth board is banked from `maxDepthKm`
    /// when the player reaches the door, so a caller that assigns `stepsDeep`
    /// directly is a caller that silently forgets the record, which is the
    /// same trap `User.recordStep` exists to avoid one level up.
    public func moveTo(km: Int) {
        stepsDeep = km
        maxDepthKm = Swift.max(maxDepthKm, km)
    }

    /// End the user's expedition. No-op if no active row.
    public static func end(for user: User, on db: any Database) async throws {
        if let state = try await current(for: user, on: db) {
            try await state.delete(on: db)
        }
    }
}

// MARK: - Combat helpers

extension ExplorationState {
    /// True when the row encodes a live combat (both combat fields populated).
    public var isInCombat: Bool {
        return combatEnemyId != nil && combatEnemyHP != nil
    }

    /// The creature standing on this row, as it fights `user`: the catalog's
    /// line at the estate's strength (`Enemy.scaled(forEstateTier:)`,
    /// `spec-bestiary.md` §11). Nil when no fight is stamped or the id no
    /// longer resolves.
    ///
    /// The second of the scaling's two funnels — the first is
    /// `ExplorationService.rollEncounter`, where the encounter was born — and
    /// every reader of a fight in progress goes through it. A bare
    /// `EnemyCatalog.find` here would draw the HP the fight started with over a
    /// maximum the creature never had.
    ///
    /// The tier is read live, not stored on the row, and it is the tier the
    /// encounter was rolled at: nothing can raise the estate while an
    /// expedition row stands. `showEstate` refuses, a fight answers every
    /// callback by redrawing itself, and a walk or a passive run hands an
    /// `estate:` callback to `MainController`, which deletes it.
    public func combatEnemy(for user: User) -> Enemy? {
        guard let enemyId = combatEnemyId else { return nil }
        // A holiday's manor creature (2026-10-29) carries its level in its id
        // and is solved for it; it never scales with the estate
        // (`content/spec/event-veles-night.md` §5).
        if EventCreatureRef(enemyId: enemyId) != nil {
            return EventCatalog.enemy(enemyId)
        }
        return EnemyCatalog.find(enemyId)?.scaled(forEstateTier: user.estateLevel)
    }

    /// True while the walk is inside a holiday's manor.
    public var isInManor: Bool { manorEventId != nil }

    /// The winter meetings this walk has met — each comes once a walk.
    public var winterMet: Set<WinterMeeting> {
        get { ForestWinter.decodeMet(winterMetRaw) }
        set { winterMetRaw = ForestWinter.encodeMet(newValue) }
    }

    /// The meeting standing open under the last step, if any.
    public var openWinterOffer: WinterMeeting? {
        ForestWinter.offerKind(winterOffer)
    }

    /// What the open fire has roasted so far (2026-12-24): the embers' count
    /// rides in the offer's own column (`CampfireMath.encode`), so it closes
    /// with the offer.
    public var campfireRoasted: [CampfireMath.Roasted] {
        get { CampfireMath.decode(winterOffer) }
        set { winterOffer = CampfireMath.encode(newValue) }
    }

    /// Forget the open meeting. Caller saves.
    public func clearWinterOffer() {
        winterOffer = nil
        winterOfferKm = nil
        winterOfferMessageId = nil
    }

    /// Forget the cub's open find. Caller saves.
    public func clearCubOffer() {
        cubOfferKm = nil
        cubOfferMessageId = nil
    }

    /// Trips straight before the next step (`TripStreak`); none when unset.
    public var tripsInARow: Int { tripStreak ?? 0 }

    /// Count the step just rolled: one more after a trip, back to none after
    /// anything else. Both step handlers call it beside `recordVisit`. Caller
    /// saves.
    public func recordTripStreak(_ outcome: StepOutcome) {
        tripStreak = TripStreak.next(tripsInARow, tripped: outcome.isTrip)
    }

    /// The Compass's find is over: the walk left its km. Caller saves.
    public func clearStashOffer() {
        stashOfferKm = nil
        stashOfferMessageId = nil
        stashOpened = nil
    }

    /// Step through the manor's gate: depth 0, an empty run. Caller saves.
    public func enterManor(_ eventId: String) {
        manorEventId = eventId
        manorDepth = 0
        manorRunBlood = 0
    }

    /// Back out on the forest path at the entrance km — the close walks the
    /// player out. Caller saves.
    public func leaveManor() {
        manorEventId = nil
        manorDepth = nil
        manorRunBlood = nil
    }

    /// Stamp the combat fields and initialise the per-fight technique
    /// budget. Phase 5.3e: caller supplies use counts derived from the
    /// player's level via `CombatService.initialUses(for:playerLevel:)`,
    /// so the budget grows organically with progression (1/1/1 early,
    /// 2/2/2 at the L17/L20/L21 thresholds).
    ///
    /// `playerHP` opens the fight's tally for `fight_log` — the HP the player
    /// walked in with, which nothing else remembers once the blows start.
    public func beginCombat(enemyId: String, hp: Int, specialAtkUses: Int, specialDefUses: Int, superUses: Int,
                            playerHP: Int) {
        self.combatEnemyId = enemyId
        self.combatEnemyHP = hp
        self.combatSpecialAtkUses = specialAtkUses
        self.combatSpecialDefUses = specialDefUses
        self.combatSuperUses = superUses
        self.combatRound = 0
        self.combatFleeFails = 0
        self.combatTally = CombatTally(hpStart: playerHP)
    }

    /// Clear the combat fields without touching the rest of the row. Also
    /// clears any active stance, short-lived defense effects, and the
    /// per-fight technique budget — they're all scoped to the fight.
    public func endCombat() {
        self.combatEnemyId = nil
        self.combatEnemyHP = nil
        self.combatStance = nil
        self.combatStanceRoundsLeft = nil
        self.combatEnemyDefDebuff = nil
        self.combatPlayerDodgeBuff = nil
        self.combatEnemyBurnRounds = nil
        self.combatEnemyBurnDamage = nil
        self.combatSpecialAtkUses = nil
        self.combatSpecialDefUses = nil
        self.combatSuperUses = nil
        self.combatRound = nil
        self.combatFleeFails = nil
        self.combatTallyJSON = nil
    }

    /// The fight's running tally, decoded from `combat_tally`. Nil outside a
    /// fight, and for a fight that began before the column existed.
    public var combatTally: CombatTally? {
        get {
            guard let data = combatTallyJSON?.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(CombatTally.self, from: data)
        }
        set {
            combatTallyJSON = newValue
                .flatMap { try? JSONEncoder().encode($0) }
                .flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    /// Update the tally in place. A fight without one is left alone — it
    /// predates the log and will not be written to it anyway.
    public func tally(_ update: (inout CombatTally) -> Void) {
        guard var current = combatTally else { return }
        update(&current)
        combatTally = current
    }

    /// The walk's haul, decoded from `haul`. Nil on a passive run and on a
    /// walk that began before the column existed.
    public var haul: ExpeditionHaul? {
        get {
            guard let data = haulJSON?.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(ExpeditionHaul.self, from: data)
        }
        set {
            haulJSON = newValue
                .flatMap { try? JSONEncoder().encode($0) }
                .flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    /// Update the haul in place. A row without one is left alone — its walk
    /// comes home without the list anyway. Caller saves.
    public func recordHaul(_ update: (inout ExpeditionHaul) -> Void) {
        guard var current = haul else { return }
        update(&current)
        haul = current
    }

    /// True when the row encodes a live Super-technique stance.
    public var hasActiveStance: Bool {
        guard let rounds = combatStanceRoundsLeft else { return false }
        return combatStance != nil && rounds > 0
    }

    /// Stamp the stance fields. Caller saves.
    public func beginStance(_ stanceId: String, rounds: Int) {
        self.combatStance = stanceId
        self.combatStanceRoundsLeft = rounds
    }

    /// Decrement the stance counter. Returns `true` if the stance just expired
    /// on this tick (so the controller can render an expiry narrative). Clears
    /// both fields on expiry.
    public func tickStance() -> Bool {
        guard let rounds = combatStanceRoundsLeft, combatStance != nil else { return false }
        let next = rounds - 1
        if next <= 0 {
            self.combatStance = nil
            self.combatStanceRoundsLeft = nil
            return true
        }
        self.combatStanceRoundsLeft = next
        return false
    }

    /// True when the warrior's Iron Bulwark "armor split" debuff is active —
    /// the player's next swing treats enemy DEF as 0.
    public var hasEnemyDefDebuff: Bool {
        return (combatEnemyDefDebuff ?? 0) > 0
    }

    /// True when the archer's Shadow Veil "lingering shadow" buff is active —
    /// the incoming counter is rolled against the player's dodge lifted by
    /// `SpecialDefense.shadowVeilDodgeMultiplier` this round.
    public var hasPlayerDodgeBuff: Bool {
        return (combatPlayerDodgeBuff ?? 0) > 0
    }

    /// True while Soulfire is still burning on the enemy.
    public var hasEnemyBurn: Bool {
        return (combatEnemyBurnRounds ?? 0) > 0 && (combatEnemyBurnDamage ?? 0) > 0
    }

    /// Light the enemy up for `rounds` ticks of `damage` each.
    public func applyEnemyBurn(rounds: Int, damage: Int) {
        self.combatEnemyBurnRounds = max(0, rounds)
        self.combatEnemyBurnDamage = max(0, damage)
    }

    /// Take one burn tick, returning the damage dealt (0 when not burning).
    /// Absorption is deliberately not consulted: a burn that armour could eat
    /// would have exactly the scaling problem the technique was rebuilt to
    /// escape.
    public func tickEnemyBurn() -> Int {
        guard hasEnemyBurn, let damage = combatEnemyBurnDamage,
              let rounds = combatEnemyBurnRounds else { return 0 }
        let next = rounds - 1
        self.combatEnemyBurnRounds = next > 0 ? next : nil
        if next <= 0 { self.combatEnemyBurnDamage = nil }
        return damage
    }

    /// Set the enemy DEF debuff for `rounds` upcoming player actions.
    public func applyEnemyDefDebuff(rounds: Int) {
        self.combatEnemyDefDebuff = max(0, rounds)
    }

    /// Set the player dodge buff for `rounds` upcoming player actions.
    public func applyPlayerDodgeBuff(rounds: Int) {
        self.combatPlayerDodgeBuff = max(0, rounds)
    }

    /// Decrement both defense-effect counters at the end of a player action.
    /// Clears the column when it reaches 0 so `hasX` queries stay sharp.
    public func tickDefenseEffects() {
        if let rounds = combatEnemyDefDebuff {
            let next = rounds - 1
            self.combatEnemyDefDebuff = next > 0 ? next : nil
        }
        if let rounds = combatPlayerDodgeBuff {
            let next = rounds - 1
            self.combatPlayerDodgeBuff = next > 0 ? next : nil
        }
    }

    public var hasSpecialAtkUse: Bool { return (combatSpecialAtkUses ?? 0) > 0 }
    public var hasSpecialDefUse: Bool { return (combatSpecialDefUses ?? 0) > 0 }
    public var hasSuperUse:      Bool { return (combatSuperUses      ?? 0) > 0 }

    /// Decrement the Special Attack counter. Clears the field at 0 so
    /// `hasSpecialAtkUse` queries stay sharp.
    public func consumeSpecialAtk() {
        if let uses = combatSpecialAtkUses {
            let next = uses - 1
            self.combatSpecialAtkUses = next > 0 ? next : nil
        }
    }

    public func consumeSpecialDef() {
        if let uses = combatSpecialDefUses {
            let next = uses - 1
            self.combatSpecialDefUses = next > 0 ? next : nil
        }
    }

    public func consumeSuper() {
        if let uses = combatSuperUses {
            let next = uses - 1
            self.combatSuperUses = next > 0 ? next : nil
        }
    }
}
