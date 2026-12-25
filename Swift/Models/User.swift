//
//  User.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import Fluent
import Foundation
import SwiftTelegramBot

/// Property wrappers interact poorly with `Sendable` checking, causing a warning for the `@ID` property
/// It is recommended you write your model with sendability checking on and then suppress the warning
/// afterwards with `@unchecked Sendable`.
final public class User: Model, @unchecked Sendable {
    public static let schema = "users"

    @ID(key: .id)
    public var id: UUID?

    @Field(key: "telegram_id")
    var telegramId: Int64

    @Field(key: "router_name")
    var routerName: String

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?
    
    @Field(key: "user_name")
    var userName: String?
    
    @Field(key: "first_name")
    var firstName: String?
    
    @Field(key: "last_name")
    var lastName: String?
    
    @Field(key: "locale")
    var locale: String

    @Field(key: "nickname")
    var nickname: String?

    @Field(key: "character_class")
    var characterClass: String?

    @Field(key: "estate_name")
    var estateName: String?

    @Field(key: "registration_step")
    var registrationStep: Int

    /// When the current registration step began (2026-12-16,
    /// `AddRegistrationNudge`): written with every move by
    /// `setRegistrationStep`, read by the watchman's one reminder.
    @OptionalField(key: "registration_step_at")
    var registrationStepAt: Date?

    /// When that reminder went — written by the watchman alone, by a
    /// one-column update before its push, never by a row save.
    @OptionalField(key: "registration_nudged_at")
    var registrationNudgedAt: Date?

    // MARK: - Game Stats

    @Field(key: "level")
    var level: Int

    @Field(key: "xp")
    var xp: Int

    @Field(key: "hp")
    var hp: Int

    @Field(key: "max_hp")
    var maxHp: Int

    /// Vigor — the "satiety" meter. DB column is still named `hunger` to avoid
    /// a destructive rename migration; only the Swift identifier is rebranded.
    @Field(key: "hunger")
    var vigor: Int

    @Field(key: "max_hunger")
    var maxVigor: Int

    @Field(key: "attack")
    var attack: Int

    @Field(key: "defense")
    var defense: Int

    @Field(key: "crit")
    var crit: Int

    @Field(key: "dodge")
    var dodge: Int

    @Field(key: "accuracy")
    var accuracy: Int

    @Field(key: "silver")
    var silver: Int

    // MARK: - Cached Gear Bonuses
    // Sum of equipped gear's GearStats. Recomputed on every equip/unequip so
    // readers (combat, profile) get effective stats synchronously without
    // re-querying inventory. See EquipmentService (Phase 2.3.3).

    @Field(key: "gear_attack_bonus")
    var gearAttackBonus: Int

    @Field(key: "gear_defense_bonus")
    var gearDefenseBonus: Int

    @Field(key: "gear_crit_bonus")
    var gearCritBonus: Int

    @Field(key: "gear_dodge_bonus")
    var gearDodgeBonus: Int

    /// Sixth cached gear bonus, added in Phase 6. See `AddGearHpBonus`.
    @Field(key: "gear_hp_bonus")
    var gearHpBonus: Int

    @Field(key: "gear_accuracy_bonus")
    var gearAccuracyBonus: Int

    // MARK: - Passive HP regen
    /// Last wall-clock tick used by `HealingService.tick`. Nil = needs priming on
    /// next interaction. Pinned to `now` while at full HP or during an active
    /// expedition so idle time doesn't accumulate into banked regen.
    ///
    /// HP only. The Vigor clock beside it went in Phase 8E — Vigor does not
    /// regenerate at all any more, so the column it read is dropped by
    /// `RemoveVigorTick`.
    @OptionalField(key: "last_hp_tick_at")
    var lastHpTickAt: Date?

    /// Lifetime walking record and tally, read by the leaderboards. They are
    /// written at DIFFERENT moments, and that difference is the rule.
    ///
    /// `totalKmWalked` is a tally, raised by `recordStep()` inside
    /// `ExplorationService.rollStep` — the funnel all three ways to walk a km
    /// (step out, step back, passive) share, because a counter each caller has
    /// to remember is a counter some caller forgets. It counts the way home
    /// too: the return leg is the more dangerous half of an expedition, and
    /// excluding it would make that board a second copy of the depth one.
    ///
    /// `deepestKm` is banked by `bankDepth(_:)` only when the player REACHES
    /// THE MANOR, from `ExplorationState.maxDepthKm` — the run's high-water
    /// mark. A governor who died in the forest banks nothing, which is what
    /// the board promises in words: «the deepest mile you walked — and walked
    /// back from». Until 2026-09-15 it was raised per step, and the words were
    /// the half that was wrong.
    @Field(key: "deepest_km")
    var deepestKm: Int

    @Field(key: "total_km_walked")
    var totalKmWalked: Int

    /// Falls in the forest, a root's or the ice's (2026-12-25) — a tally from the
    /// day it shipped, raised by `recordFall()` alone. Shown on the chat bot's
    /// card, which reads it through the view `chat_cards`.
    @Field(key: "forest_falls")
    var forestFalls: Int

    /// Phase 5.3c — estate tier is now player-controlled, not derived. Starts
    /// at 1 (the wooden hut from the King's grant) and only grows when the
    /// player spends materials at the Estate root via `EstateUpgradeService`.
    /// Each tier unlocks rooms, plot slots, recipe categories, and weapon
    /// upgrade gates per the Phase 5.3 unlock map.
    @Field(key: "estate_level")
    var estateLevel: Int

    /// Phase 5.3d — backpack tier. T1 starts at 20 slots; later tiers
    /// (crafted at the Workshop via `BagUpgradeService`) raise the cap up
    /// to 75 at T5. Existing rows in the bag stay regardless of cap; the
    /// limit only blocks new inserts past it, same as the warehouse policy.
    @Field(key: "bag_tier")
    var bagTier: Int

    /// 2026-09-27 — the Training Ground's level: 0 until built, then one level
    /// per technique it has taught (`training_ground.json`). It used to be a
    /// plot type costing a production slot; `MoveTrainingGroundOffPlots` freed
    /// those slots and left everyone at 0 with their techniques intact.
    @Field(key: "training_ground_level")
    var trainingGroundLevel: Int

    /// Phase 6.0 — where the player is right now. "estate" (default) or
    /// "capital". Flips only when a `TravelState` timer elapses; never set
    /// directly from a controller. Used by `MainController` / `EstateController`
    /// / `ExplorationController` to gate nav and decide whether tapping the
    /// Capital button starts a trip or jumps straight into the capital screen.
    @Field(key: "location")
    var location: String

    /// Which capital street's keyboard the player has on screen right now.
    /// Nil is the square — the capital's root junction, which holds no place
    /// of its own, only the two roads out of it.
    ///
    /// This is DISPLAY state, not position. `routerName` stays "capital" on
    /// every street, so the whole capital Router — every location button and
    /// every inline callback — keeps working no matter which keyboard the
    /// player happens to be looking at, and a street keyboard left standing
    /// from before a restart still does the right thing. Cleared by
    /// `showCapital` and by `CapitalController.beginTrip`, so the square is
    /// what every return path lands on.
    @OptionalField(key: "capital_street")
    var capitalStreet: String?

    /// Phase 6.4 — Fortune Teller's drawn card. `activeFortuneCardId` is
    /// the card's catalogue id (e.g. "19_sun"); `activeFortuneExpiresAt`
    /// is BOTH the effect's expiry AND the next-draw cooldown gate. Nil
    /// means "no active fortune" (player has never drawn OR previous
    /// draw expired). A dispel clears the card id and leaves the expiry,
    /// which still gates the next free card. Stat hooks consult
    /// `activeFortuneEffect` (below).
    @OptionalField(key: "active_fortune_card_id")
    var activeFortuneCardId: String?

    @OptionalField(key: "active_fortune_expires_at")
    var activeFortuneExpiresAt: Date?

    /// Phase 6.4 fix — separate the 24h draw cooldown from the 6h buff
    /// duration. Stamped to "now" on every successful draw; the next
    /// draw is allowed only after `cooldownSeconds` has elapsed since
    /// this value. `activeFortuneExpiresAt` continues to gate the buff
    /// effects themselves (shorter window).
    @OptionalField(key: "last_fortune_draw_at")
    var lastFortuneDrawAt: Date?

    /// What the LAST draw's one-shot half actually handed over. The card id
    /// above cannot answer this: the Wheel rolls 50/50 between a gift and a
    /// loss, and a loss is clamped to the silver the player actually holds —
    /// so "what the card does" and "what happened" are different questions,
    /// and only the second one is worth showing hours later. Written on every
    /// draw (zeroed for a pure duration card), read by `FortuneDisplay`.
    @Field(key: "last_fortune_silver_delta")
    var lastFortuneSilverDelta: Int

    @Field(key: "last_fortune_xp_gain")
    var lastFortuneXpGain: Int

    @Field(key: "last_fortune_hp_restored")
    var lastFortuneHpRestored: Bool

    @Field(key: "last_fortune_vigor_restored")
    var lastFortuneVigorRestored: Bool

    /// Where the player stands between two free cards (2026-10-10): `free`
    /// after the free draw, `dispelled` after «🕯 Відчарувати», `second` once
    /// the one second card is drawn. Stored as `FortuneStage.rawValue`; read
    /// through `fortuneStage`, which also owns the rules.
    @Field(key: "fortune_stage")
    var fortuneStageRaw: String

    /// Сонна настоянка is working (2026-11-07): the next death leaves the bag.
    /// Raised by the drink (`VigorService.consume`), spent by that death
    /// (`InventoryEntry.wipeOnDeath`), and let go at the manor door, on foot or
    /// from a 🏕 run. No clock: drunk at home it waits for the next walk.
    @Field(key: "sleep_ward")
    var sleepWard: Bool

    /// What luck did to the last Vigor spend of THIS tap — spared or doubled —
    /// for the status card (`VigorDisplay.pool`). Not a column: `RouterStore`
    /// clears it before every update, so a redraw never repeats it.
    var vigorLuck: VigorMath.Charge?

    /// Міцна настоянка чебрецю (2026-11-07; a chance since 2026-12-22): each
    /// Vigor spend has this percent chance to take nothing until `vigorThriftUntil`. Both stamped at the drink, as a tarot
    /// card's window is, so a `/reload` cannot change a running bottle. Read
    /// through `vigorThriftSecondsRemaining`.
    @Field(key: "vigor_thrift_percent")
    var vigorThriftPercent: Int

    @OptionalField(key: "vigor_thrift_until")
    var vigorThriftUntil: Date?

    /// The purchase terms' version the player accepted with «✅ Погоджуюсь»
    /// (2026-12-04, `spec-stars.md` §4.3); nil until then. Only the player's own
    /// tap writes it, so it rides in the session like any field. The balance it
    /// buys does NOT — that is `users.zlatnyks`, read through `ZlatnykService`.
    @OptionalField(key: "stars_terms_version")
    var starsTermsVersion: Int?

    /// `PlayerNameRules.storedKey(nickname)` under a UNIQUE index (2026-12-06,
    /// `AddNicknameKey`): the database, not the check in code, is what keeps two
    /// registrations in the same instant from taking one name. Written by
    /// `setNickname`, never on its own; a save the index refused puts both back
    /// exactly as they were (registration's step 2) — never recomputed, or a
    /// keyless younger namesake would take an older player's key.
    @OptionalField(key: "nickname_key")
    var nicknameKey: String?

    /// The nickname and its key, together — the one writer of both. A save that
    /// meets the index throws a constraint failure, which the caller answers as
    /// a taken name.
    func setNickname(_ name: String?) {
        nickname = name
        nicknameKey = PlayerNameRules.storedKey(name)
    }

    /// The one writer of the registration step (2026-12-16): it stamps when the
    /// step began, for the stalled registration's reminder, and logs the move
    /// as `[REG]` — the read of 12-16 could see where newcomers stood, never
    /// when they got there.
    func setRegistrationStep(_ step: Int) {
        let from = registrationStep
        registrationStep = step
        registrationStepAt = Date()
        if from != step {
            appState?.logger.info("[REG] \(telegramId) step \(from) → \(step)")
        }
    }

    /// Guards for `RestNotificationService`. The draw cooldown, once elapsed,
    /// stays elapsed — so "the cards are ready" needs a flag or it would be
    /// said every minute; `questRolloverStamp` holds the `GameDay` key of the
    /// last day this player was told the boards turned over.
    @Field(key: "fortune_ready_notified")
    var fortuneReadyNotified: Bool

    @OptionalField(key: "quest_rollover_stamp")
    var questRolloverStamp: String?

    /// Minutes of passive expedition committed on `passiveDayStamp`'s game day.
    /// Stamp-plus-counter rather than a nightly reset job, the same shape
    /// `ArenaProfile.fightsSpentToday` uses: the day rolls at 12:00 Kyiv, and a
    /// stored key compared against `GameDay.stamp` detects the rollover on the
    /// next read instead of needing something awake at noon.
    @Field(key: "passive_minutes_today")
    var passiveMinutesToday: Int

    @OptionalField(key: "passive_day_stamp")
    var passiveDayStamp: String?

    /// One-shot tutorial flag — flipped to `true` the first time the player
    /// returns from an active expedition. Used by `ExplorationController.handleHomeReached`
    /// to send a single "there's a Trader in the Capital" hint and never again.
    @Field(key: "tutorial_trader_hint_shown")
    var tutorialTraderHintShown: Bool

    /// Player's chosen gender — "m" (male) or "f" (female). Set once during
    /// registration (the gender step, ahead of the name prompt) and read by
    /// `Lingo.localize(_:gender:locale:)` to pick the Ukrainian feminitive
    /// variant of any gendered string, plus the per-gender estate artwork.
    /// Nil only between account creation and the gender step; the gendered
    /// localize helper treats nil as male.
    @OptionalField(key: "gender")
    var gender: String?

    /// The guild this player belongs to, if any (Phase 7.1). One guild per
    /// player — nil = not in a guild. Set/cleared by `GuildService` on
    /// found / join / leave / kick / disband. The roster is a `User` query by
    /// this field; `guildRole` carries their standing.
    @OptionalParent(key: "guild_id")
    var guild: Guild?

    /// Raw `GuildRole` value ("leader"/"officer"/"member"). Nil whenever `guild`
    /// is nil. Officers (max 2) + leader can manage members and withdraw vault.
    @OptionalField(key: "guild_role")
    var guildRole: String?

    /// The `registrationStep` value marking a fully-registered player. The
    /// dispatcher restore + combat bridge compare against this to tell
    /// mid-registration users from active players. It is `7` because the
    /// gender step was inserted ahead of the name prompt (steps 0–7).
    public static let registrationDoneStep: Int = 7


    var name: String {
        if let firstName = firstName, let lastName = lastName {
            return "\(firstName) \(lastName)"
        } else if let firstName = firstName {
            return firstName
        } else if let lastName = lastName {
            return lastName
        } else if let userName = userName {
            return userName
        } else {
            return "🧑‍💻 User"
        }
    }

    public init() {}

    init(id: UUID? = nil, telegramId: Int64, locale: String, userName: String? = nil, firstName: String? = nil, lastName: String? = nil) {
        self.id = id
        self.telegramId = telegramId
        self.routerName = "registration"
        self.userName = userName
        self.firstName = firstName
        self.lastName = lastName
        self.locale = locale
        self.registrationStep = 0
        self.registrationStepAt = Date()
        self.registrationNudgedAt = nil
        // Set, not left out (2026-12-06, the review of the nickname key): a
        // `@Field` never assigned has no value after `create`, and READING it
        // stops the process — registration's step 2 reads the nickname of the
        // very object this init made, which the session cache keeps.
        self.nickname = nil
        self.nicknameKey = nil
        self.level = 1
        self.xp = 0
        self.hp = 100
        self.maxHp = 100
        self.vigor = 100
        self.maxVigor = 100
        self.attack = 10
        self.defense = 10
        self.crit = 5
        self.dodge = 5
        self.accuracy = 10
        self.silver = 0
        self.gearAttackBonus = 0
        self.gearHpBonus = 0
        self.gearDefenseBonus = 0
        self.gearCritBonus = 0
        self.gearDodgeBonus = 0
        self.gearAccuracyBonus = 0
        self.deepestKm = 0
        self.totalKmWalked = 0
        self.forestFalls = 0
        self.estateLevel = 1
        self.bagTier = 1
        self.trainingGroundLevel = 0
        self.location = "estate"
        self.activeFortuneCardId = nil
        self.activeFortuneExpiresAt = nil
        self.lastFortuneDrawAt = nil
        self.lastFortuneSilverDelta = 0
        self.lastFortuneXpGain = 0
        self.lastFortuneHpRestored = false
        self.lastFortuneVigorRestored = false
        self.fortuneStageRaw = FortuneStage.free.rawValue
        self.sleepWard = false
        self.vigorThriftPercent = 0
        self.vigorThriftUntil = nil
        self.fortuneReadyNotified = false
        self.questRolloverStamp = nil
        self.passiveMinutesToday = 0
        self.passiveDayStamp = nil
        self.tutorialTraderHintShown = false
        self.gender = nil
        self.$guild.id = nil
        self.guildRole = nil
        self.createdAt = Date()
    }

    /// One km walked, in any direction. The only writer of `totalKmWalked`.
    ///
    /// Called from `ExplorationService.rollStep`, which every kind of step goes
    /// through, and from `ExplorationController.handleHomeReached` for the last
    /// stride from km 1 to the estate door — that one rolls no event, but the
    /// player still walked it. Caller persists.
    func recordStep() {
        totalKmWalked += 1
    }

    /// One fall in the forest. Called only where `ExplorationService.rollStep`
    /// rolls the trip, which the walk and the 🏕 run share. Caller persists.
    func recordFall() {
        forestFalls += 1
    }

    /// Bank a finished expedition's deepest km against the lifetime record.
    /// The only writer of `deepestKm`, and called ONLY where the player is
    /// standing at the manor again — `handleHomeReached` and the passive
    /// report's surviving branch — with `ExplorationState.maxDepthKm`.
    ///
    /// `max` is what keeps it a record: a shallow trip banked afterwards never
    /// lowers a deep one already earned. Caller persists.
    func bankDepth(_ km: Int) {
        deepestKm = Swift.max(deepestKm, km)
    }

    // MARK: - Phase 5.3a — Player XP / level

    /// Hard cap on player level. Reaching `maxLevel` freezes XP at zero and
    /// `xpToNextLevel` returns `Int.max` so progress bars render as full.
    public static var maxLevel: Int { Catalogs.current.tuningProgression.maxLevel }

    /// XP required to advance from `nextLevel - 1` → `nextLevel`:
    /// `max(round(c · L^e · late), floor · L)` where L is the level being left.
    ///
    /// Returns `Int.max` past `maxLevel` so callers can treat "no more XP
    /// needed" uniformly.
    public static func xpRequiredToReach(_ nextLevel: Int) -> Int {
        // nextLevel is the level the player would reach by spending the XP.
        // I.e. the cost of L1→L2 is xpRequiredToReach(2).
        ProgressionMath.xpRequiredToReach(nextLevel,
                                          curve: Catalogs.current.tuningProgression.xpCurve,
                                          maxLevel: maxLevel)
    }

    /// XP multiplier for killing a monster this far below your level.
    ///
    /// Full for a creature up to `freeLevels` below the player, then less with
    /// every level, down to the floor (`spec-bestiary.md` §17).
    public static func xpMultiplier(playerLevel: Int, monsterLevel: Int) -> Double {
        ProgressionMath.xpMultiplier(playerLevel: playerLevel, monsterLevel: monsterLevel,
                                     spec: Catalogs.current.tuningProgression.xpLevelDiff)
    }

    /// XP this kill is worth to this player, after the level-gap scaling.
    public static func xpFromKill(_ enemy: Enemy, playerLevel: Int) -> Int {
        ProgressionMath.xpFromKill(xpReward: enemy.xpReward, monsterLevel: enemy.level,
                                   playerLevel: playerLevel,
                                   spec: Catalogs.current.tuningProgression.xpLevelDiff)
    }

    /// XP cost of the current pending level-up. `Int.max` once at max level.
    var xpToNextLevel: Int {
        return User.xpRequiredToReach(level + 1)
    }

    /// Phase 5.3b — levels that grant the +HP / +ATK / +DEF boost. Mid-tier
    /// levels only (not the estate-tier-up levels: 4 / 7 / 10 / 13 / 16 / 19,
    /// which already feel rewarding from the structural unlocks they bring).
    /// 8 boosts total → +40 maxHP, +8 ATK, +8 DEF by L21.
    /// Base stat line for a class at a given level.
    ///
    /// Stats are a FUNCTION of level now, not an accumulated pile of per-level
    /// bonuses: `base × (1 + rate × (L − 1))`. That is what lets a rating keep
    /// pace with its own diminishing-returns denominator — under the old flat
    /// +1/level a warrior's dodge percentage fell from 5.3% to 1.4% across a
    /// lifetime while the rating on the profile screen rose.
    ///
    /// Being a pure function of (class, level) also means a level-up cannot
    /// drift: it recomputes rather than accumulating, so a missed or
    /// double-applied grant self-heals on the next one.
    public static func baseStats(
        for characterClass: CharacterClass, at level: Int
    ) -> (maxHp: Int, attack: Int, defense: Int, crit: Int, dodge: Int, accuracy: Int) {
        let progression = Catalogs.current.tuningProgression
        return ProgressionMath.baseStats(start: characterClass.startRow,
                                         growth: progression.statGrowth, level: level)
    }

    /// Bring every existing row onto the proportional model.
    ///
    /// Idempotent by construction: `applyLevelDerivedStats` recomputes from
    /// (class, level) rather than adding to what is already there, so running
    /// this twice is the same as running it once. Rows written under the old
    /// flat-growth model carry stats that no formula produces any more — a
    /// level-21 warrior sits on 160 HP where the new model says 254 — and the
    /// enemies Phase 5C generates are balanced against the new line.
    ///
    /// Registration-incomplete rows are skipped: they have no class yet, and
    /// the King's Oath sets the level-1 line when they get one.
    static func backfillLevelDerivedStats(on db: any Database, logger: Logger) async throws {
        let users = try await User.query(on: db).all()
        var touched = 0
        for user in users where user.characterClass != nil {
            let beforeHp = user.maxHp, beforeAtk = user.attack, beforeDef = user.defense
            let beforeVigor = user.maxVigor
            user.applyLevelDerivedStats()
            guard user.maxHp != beforeHp || user.attack != beforeAtk
                    || user.defense != beforeDef || user.maxVigor != beforeVigor else { continue }
            try await user.save(on: db)
            touched += 1
        }
        if touched > 0 {
            logger.info("Backfilled level-derived stats for \(touched) user(s) onto the proportional model")
        }
    }

    /// Vigor ceiling at a level. Grows with the player so the regen rate, read
    /// as a share of the pool, stays constant instead of decaying to nothing.
    public static func maxVigor(at level: Int) -> Int {
        ProgressionMath.maxVigor(at: level,
                                 pool: Catalogs.current.tuningProgression.vigorPool)
    }

    /// Everything one level-up moved. The banner prints the whole stat line,
    /// so the growth is reported whole: `applyLevelDerivedStats` recomputes
    /// all seven from the class curve, and the old three-field result left
    /// the other four — the Vigor ceiling among them — invisible.
    public struct StatGrowth: Codable, Sendable {
        public var maxHp: Int = 0
        public var maxVigor: Int = 0
        public var attack: Int = 0
        public var defense: Int = 0
        public var accuracy: Int = 0
        public var dodge: Int = 0
        public var crit: Int = 0

        public init() {}

        /// Sum two grants — a single `grantXP` can cross several levels.
        public mutating func add(_ other: StatGrowth) {
            maxHp += other.maxHp
            maxVigor += other.maxVigor
            attack += other.attack
            defense += other.defense
            accuracy += other.accuracy
            dodge += other.dodge
            crit += other.crit
        }
    }

    /// Recompute every level-derived stat from `characterClass` and `level`.
    /// Current HP and Vigor rise by whatever the ceilings rose by, so a
    /// level-up is felt immediately rather than leaving the player at a lower
    /// fraction of a bigger bar. Returns the deltas for the UI banner.
    @discardableResult
    func applyLevelDerivedStats() -> StatGrowth {
        guard let raw = characterClass,
              let cls = CharacterClass(rawValue: raw) else {
            return StatGrowth()
        }
        let next = User.baseStats(for: cls, at: level)
        var growth = StatGrowth()
        growth.maxHp = next.maxHp - maxHp
        growth.attack = next.attack - attack
        growth.defense = next.defense - defense
        growth.accuracy = next.accuracy - accuracy
        growth.dodge = next.dodge - dodge
        growth.crit = next.crit - crit

        maxHp = next.maxHp
        if growth.maxHp > 0 { hp += growth.maxHp }
        // Against the EFFECTIVE ceiling: `maxHp` is the base line and the
        // armour's HP sits on top of it. Clamped to the base, every level-up
        // took the whole gear share — 209/209 at L17 came out 176/214
        // (2026-10-11).
        hp = min(hp, effectiveMaxHp)
        attack = next.attack
        defense = next.defense
        crit = next.crit
        dodge = next.dodge
        accuracy = next.accuracy

        let newMaxVigor = User.maxVigor(at: level)
        growth.maxVigor = newMaxVigor - maxVigor
        maxVigor = newMaxVigor
        if growth.maxVigor > 0 { vigor += growth.maxVigor }
        vigor = min(vigor, maxVigor)

        return growth
    }

    /// Result of a `grantXP` call. UI banners read these to decide what to show.
    public struct XPGrantResult: Sendable {
        public let xpAwarded: Int
        public let levelsGained: Int
        public let newLevel: Int
        /// Total stat growth from this grant, summed across every level it
        /// crossed. All zeroes when no level-up happened.
        public let growth: StatGrowth
    }

    /// Add XP and process level-ups in a loop. Returns how many levels were
    /// gained and the total stat growth applied — every stat grows every level
    /// (Phase 5B), so the growth is reported whole rather than as the three
    /// stats a banner once happened to show. Phase 6.4 — multiplies the
    /// incoming amount by `activeFortuneEffect?.xpMultiplier` (1.0 if no
    /// active fortune). The estate tier is NOT part of the result: it moves
    /// only through the paid upgrade in `EstateUpgradeService`, which sends
    /// its own banner. Callers persist the user via `saveAndCache`.
    @discardableResult
    func grantXP(_ amount: Int) -> XPGrantResult {
        let oldLevel = level
        let xpMult = activeFortuneEffect?.xpMultiplier ?? 1.0
        let amountWithFortune = Int((Double(amount) * xpMult).rounded())
        guard amountWithFortune > 0, level < User.maxLevel else {
            return XPGrantResult(
                xpAwarded: 0, levelsGained: 0, newLevel: level,
                growth: StatGrowth()
            )
        }
        xp += amountWithFortune
        let amount = amountWithFortune  // shadow for the XPGrantResult below
        var growth = StatGrowth()
        while level < User.maxLevel, xp >= xpToNextLevel {
            xp -= xpToNextLevel
            level += 1
            // Phase 5B — every level grows every stat, proportionally. The
            // old model boosted three stats on eight chosen levels and left the
            // other twelve inert; over a lifetime that was +40 HP against +32
            // DEF from a single enchant, which is why levels felt weightless.
            growth.add(applyLevelDerivedStats())
        }
        if level >= User.maxLevel {
            // Pin XP to 0 at cap so the profile doesn't keep accumulating
            // dead XP after the player can no longer spend it.
            xp = 0
        }
        return XPGrantResult(
            xpAwarded: amount,
            levelsGained: level - oldLevel,
            newLevel: level,
            growth: growth
        )
    }

    /// Apply class-specific starting stats
    func applyStartingStats(for characterClass: CharacterClass) {
        let s = characterClass.startingStats
        self.hp = s.hp
        self.maxHp = s.hp
        self.attack = s.attack
        self.defense = s.defense
        self.crit = s.crit
        self.dodge = s.dodge
        self.accuracy = s.accuracy
    }
    
    static func _session(for telegramId: Int64, locale: String = "en", db: any Database) async throws -> User {
        if let found = try await User.query(on: db).filter(\.$telegramId, .equal, telegramId).first() {
            return found
        } else {
            let newUser = User(telegramId: telegramId, locale: locale, userName: nil, firstName: nil, lastName: nil)
            try await newUser.save(on: db)
            return newUser
        }
    }
    
    static func _session(for tgUser: TGUser, locale: String = "en", db: any Database) async throws -> User {
        if let found = try await User.query(on: db).filter(\.$telegramId, .equal, tgUser.id).first() {
            return found
        } else {
            let newUser = User(telegramId: tgUser.id, locale: locale, userName: tgUser.username, firstName: tgUser.firstName, lastName: tgUser.lastName)
            try await newUser.save(on: db)
            return newUser
        }
    }
}

// MARK: - Developer flag

extension User {
    /// True if this user's Telegram id is listed in `developerUsers`. Used to
    /// bypass enforcement-only caps (bag / warehouse) while keeping counts
    /// visible in the UI. Per-developer convenience, not a permission gate —
    /// gating for dev commands stays on `AccessControl` / `developerUsers`.
    var isDeveloper: Bool {
        return developerUsers.contains(self.telegramId)
    }
}

// MARK: - Active fortune (Phase 6.4)

extension User {
    /// The currently active fortune effect, or nil if no card is drawn or
    /// the previous one has expired. Read by every stat-computation hook
    /// (`effectiveAttack/Defense/Crit/Dodge/Accuracy`, `grantXP`,
    /// `ExplorationService.rollStep`, `VigorService.drain` callsites)
    /// to layer the buff/debuff on top of base values.
    var activeFortuneEffect: FortuneEffect? {
        guard let cardId = activeFortuneCardId,
              let expiresAt = activeFortuneExpiresAt,
              Date() < expiresAt,
              let card = FortuneCatalog.find(cardId)
        else { return nil }
        return card.effect
    }

    /// Seconds until the active fortune effect expires (the 6h buff
    /// window). Nil if no active fortune or already expired. Different
    /// from `fortuneCooldownRemaining` — the buff can wear off long
    /// before the next draw is allowed.
    func fortuneSecondsRemaining(now: Date = Date()) -> Int? {
        guard let expiresAt = activeFortuneExpiresAt, now < expiresAt else { return nil }
        return Int(expiresAt.timeIntervalSince(now).rounded())
    }

    /// Seconds left of Міцна настоянка чебрецю, nil when none is working.
    func vigorThriftSecondsRemaining(now: Date = Date()) -> Int? {
        guard vigorThriftPercent > 0, let until = vigorThriftUntil, now < until else { return nil }
        return Int(until.timeIntervalSince(now).rounded())
    }

    /// When the player may draw the next card: the LATER of the drawn card's
    /// window ending and the first 12:00 rollover after the draw (2026-10-09,
    /// the owner's rule). Drawn at 22:00 → the next at 12:00; at 11:00 → at
    /// 17:00, then not before the following noon. So at most one card a game
    /// day, and never two running at once. It replaced a flat 24 h cooldown,
    /// under which the card came back at the hour it was drawn. Nil before the
    /// first draw.
    ///
    /// The one place the rule lives: the fortune screen, the draw itself and
    /// the watchman's «Карти знову готові» all ask `fortuneCooldownRemaining`,
    /// which reads this.
    ///
    /// The window's end is the one STAMPED on the card at the draw, not the
    /// draw plus today's `buffDurationSeconds`: a `/reload` that shortens the
    /// window would otherwise offer a new card while the screen still counts
    /// the old one down, and the new draw would cut it short. The draw plus the
    /// window is only the fallback for a row whose stamp was cleared (the dev
    /// reset keeps the draw time and drops the card).
    ///
    /// «🕯 Відчарувати» (2026-10-10) drops the card and KEEPS the stamp, which
    /// is the whole reason a dispel cannot bring the free card sooner. The
    /// second card stamps a window of its own from its own draw, both later
    /// than the dispelled card's, so it can only push the free card later —
    /// never two cards at once.
    func fortuneAvailableAt() -> Date? {
        guard let drawn = lastFortuneDrawAt else { return nil }
        let windowEnds = activeFortuneExpiresAt ?? drawn.addingTimeInterval(FortuneCatalog.buffDurationSeconds)
        guard let nextNoon = GameDay.nextRollover(after: drawn) else { return windowEnds }
        return Swift.max(windowEnds, nextNoon)
    }

    /// Seconds until the player can draw a new card (`fortuneAvailableAt`).
    /// Nil if no draw yet OR the wait is over. Never shorter than
    /// `fortuneSecondsRemaining` — the next card waits for this one to end.
    func fortuneCooldownRemaining(now: Date = Date()) -> Int? {
        guard let available = fortuneAvailableAt() else { return nil }
        let left = available.timeIntervalSince(now)
        return left > 0 ? Int(left.rounded()) : nil
    }

    /// The stage between two free cards. An unknown stored name reads as
    /// `free`, which offers the least: no second card is ever opened by a row
    /// the code cannot read.
    var fortuneStage: FortuneStage {
        get { FortuneStage(rawValue: fortuneStageRaw) ?? .free }
        set { fortuneStageRaw = newValue.rawValue }
    }

    /// The running card «🕯 Відчарувати» would end — nil when there is none to
    /// sell: no card, a one-shot (its effect already landed), a card that ran
    /// out, or the second card, which is final. The fortune screen, its button
    /// and `FortuneService.dispel` all ask this one question.
    func dispellableFortuneCard(now: Date = Date()) -> FortuneCard? {
        guard let cardId = activeFortuneCardId, let card = FortuneCatalog.find(cardId) else { return nil }
        let running = fortuneSecondsRemaining(now: now) != nil
        return fortuneStage.mayDispel(cardHasDurationEffect: card.effect.hasDurationEffect,
                                      effectRunning: running) ? card : nil
    }

    /// Whether «🔮 Друга карта» is on sale now: only after a dispel, and only
    /// while the free card still waits — once it is ready, the plain draw is
    /// what the screen offers.
    func maySecondFortune(now: Date = Date()) -> Bool {
        fortuneStage.mayDrawSecond(freeCardReady: fortuneCooldownRemaining(now: now) == nil)
    }
}

// MARK: - Cache Integration

extension User {
    /// Get user session with caching (95% faster)
    static func cachedSession(for tgUser: TGUser, db: any Database) async throws -> User {
        try await sessionCache.getOrFetch(tgUser: tgUser, db: db)
    }

    /// Save and update cache
    func saveAndCache(in db: any Database) async throws {
        try await save(on: db)
        await sessionCache.update(self)
    }
}
