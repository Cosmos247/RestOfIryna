//
//  configure.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import FluentPostgresDriver
import Fluent
import Foundation
import Hummingbird
import Logging
import AsyncHTTPClient
import SwiftDotenv
import SwiftTelegramBot
@preconcurrency import Lingo

// Re-exported so the ~315 existing catalog call sites across `Swift/` keep
// compiling without adding an `import ROIContent` line to 40-odd files.
// If this ever stops propagating, the fallback is a mechanical per-file import.
@_exported import ROIContent
@_exported import ROISim
@_exported import ROITelegram

let store = RouterStore()

/// Root path of the project on disk. Used to locate `Localizations/`, `Assets/`, etc.
/// Read from the process env (`ROI_PROJECT_PATH`) so each deployment box can point
/// at its own checkout without merge conflicts. Falls back to the dev Mac path.
/// Must be a real env var (shell rc / systemd `Environment=`) — `.env` is loaded
/// LATER, using this very path.
public let projectPath: String = ProcessInfo.processInfo.environment["ROI_PROJECT_PATH"]
    ?? "/Users/cosmos/RestOfIryna"

let mitya: Int64 = 398698463
let irina: Int64 = 1269829617
/// The accounts the allow list is SEEDED with, and nothing else. Access itself
/// lives in the `allowed_users` table (`AllowedUser` / `AccessControl`) so a
/// tester can be let in with `/link` instead of a recompile; this array only
/// says who was already inside when the table was created.
///
/// Read by `CreateAllowedUsers` alone, so an edit reaches only a database
/// created after it. Two of the four founders left the list on 2026-12-19 (the
/// owner): the Pi's test bot boots on an empty `roi_test`, and the restart
/// notice of that first boot goes to the seed — on the OLD bot's token, which
/// they had started. Production's seed ran on 2026-12-15 and is untouched.
let foundingUsers: [Int64] = [mitya, irina]

/// Hardcoded on purpose — see `AccessControl`. Developers are allowed before
/// the table is consulted, so an empty or broken `allowed_users` cannot lock
/// out the one account that can issue new invites.
let developerUsers: [Int64] = [mitya]

/// Reset dev profile on every launch (sets mitya back to registration)
let resetDevProfile = false

/// Seed a starter inventory + warehouse for every `developerUsers` account on launch.
/// Per-item top-up (never reduces), so it recovers gracefully from catalog changes.
let seedDevInventory = false

// MARK: - Character Classes
public enum CharacterClass: String, CaseIterable, Codable, Sendable {
    case warrior = "warrior"
    case archer = "archer"
    case mage = "mage"

    func icon() -> String {
        switch self {
        case .warrior: return "⚔️"
        case .archer: return "🏹"
        case .mage: return "🔮"
        }
    }

    /// Starting stats for level 1 (hp, atk, def, crit%, dodge, acc).
    /// `tuning/progression.json` → `classes[]`.
    var startingStats: (hp: Int, attack: Int, defense: Int, crit: Int, dodge: Int, accuracy: Int) {
        let row = startRow
        return (hp: row.hp, attack: row.attack, defense: row.defense,
                crit: row.crit, dodge: row.dodge, accuracy: row.accuracy)
    }

    /// Starter weapon granted on registration when this class is chosen.
    /// The validator resolves it against `items.json` and checks it is a
    /// main-hand item — the same assertion `liveLookupCheck` makes at runtime.
    var starterWeaponId: String {
        startRow.starterWeaponId
    }

    /// The whole row, not just the six stats: `ProgressionMath.baseStats` takes
    /// it directly, so the level-1 line and the level-40 line are read off one
    /// value instead of being transcribed through a tuple on the way.
    var startRow: ClassStartDTO {
        let content = Catalogs.current
        return content.required(content.classStarts[self], "class start for \(rawValue)")
    }

    /// Filename under `Assets/registration/` for the class+gender-specific
    /// "approaching the estate" artwork shown during the rabid-dog encounter
    /// step (e.g. `warrior_estate_f.jpg`).
    func journeyImageName(gender: CharacterGender) -> String {
        return "\(rawValue)_estate_\(gender.rawValue).jpg"
    }
}

// MARK: - Character Gender
/// Player gender chosen during registration. Drives Ukrainian feminitive text
/// variants (`Lingo.localize(_:gender:locale:)`) and per-gender estate artwork.
/// English copy is gender-neutral, so this only affects the `uk` locale and
/// asset selection.
public enum CharacterGender: String, CaseIterable, Codable, Sendable {
    case male = "m"
    case female = "f"

    func icon() -> String {
        switch self {
        case .male:   return "♂️"
        case .female: return "♀️"
        }
    }
}

// MARK: - Localization
public enum SupportedLocale: String, CaseIterable, Codable, Sendable {
    case en = "en"
    case ua = "uk"

    func flag() -> String {
        switch self {
        case .en: return "🇬🇧"
        case .ua: return "🇺🇦"
        }
    }
}

// MARK: - Application State
public final class AppState: Sendable {
    public let db: any Database
    public let lingo: Lingo
    public let logger: Logger
    public let httpClient: HTTPClient
    public nonisolated(unsafe) var bot: TGBot!
    /// The bot's own `@username`, fetched once via `getMe` at boot. `/link`
    /// needs it to build a `t.me` deep link and there is no other source for
    /// it — the token does not contain it.
    public nonisolated(unsafe) var botUsername: String?
    /// Key material for `InviteToken`. The bot token itself: it is already a
    /// server-side secret, so the invite system needs none of its own.
    public nonisolated(unsafe) var inviteSecret: String = ""
    /// The open door: when `true`, an account that is not on the allow list
    /// is ADDED to it on its first message instead of being refused
    /// (`TGDispatcher`). Read once at boot from `ROI_OPEN_ACCESS`, so opening
    /// or closing it is a `.env` edit and a restart. Closing it never takes
    /// anyone back out: everyone who walked in has an `allowed_users` row.
    public nonisolated(unsafe) var openAccess: Bool = false
    /// The game has moved to another bot (2026-12-06, the owner: the old bot
    /// becomes his test bot after the 14.12 move): when set, an account the
    /// closed door refuses — no invite in the message — is told where the game
    /// is now instead of «invite only». The new bot's username, from
    /// `ROI_MOVED_TO`; nil keeps the invite refusal.
    public nonisolated(unsafe) var movedTo: String?

    public init(db: any Database, lingo: Lingo, logger: Logger, httpClient: HTTPClient) {
        self.db = db
        self.lingo = lingo
        self.logger = logger
        self.httpClient = httpClient
    }
}

/// Global application state - initialized during configure
public nonisolated(unsafe) var appState: AppState!

// MARK: - Setting up Hummingbird Application.
public func configure(logger: Logger) async throws {

    try Dotenv.configure(atPath: "\(projectPath)/.env", overwrite: false)

    // MARK: - Game Content (data-driven catalogs)
    // Must run BEFORE anything that touches a catalog. Two call sites inside
    // this very function do: the dev-inventory seed (`ItemCatalog.find`) and
    // `GearConditionService.backfillWeaponDurability`. `ItemCatalog.all` is now
    // a computed property over `Catalogs.current`, so a read before this line
    // traps rather than returning stale data.
    //
    // Loading is after `Dotenv.configure` so `ROI_CONTENT_PATH` can come from
    // `.env`, and before the database block so a malformed bundle stops the bot
    // without opening a connection. A throw here propagates out of `configure`
    // and `entrypoint.swift` rethrows it from `@main` — non-zero exit.
    try ContentBootstrap.load(logger: logger)

    // MARK: - Database Setup (Fluent + PostgreSQL)

    let databases = Databases(threadPool: .singleton, on: MultiThreadedEventLoopGroup.singleton)
    defer {
        let databases = databases
        DispatchQueue.global().async { databases.shutdown() }
    }

    // Configure PostgreSQL connection
    let postgresConfig = SQLPostgresConfiguration(
        hostname: try Env.get("DB_HOST", default: "localhost"),
        port: Int(try Env.get("DB_PORT", default: "5432"))!,
        username: try Env.get("DB_USER"),
        password: try Env.get("DB_PASSWORD"),
        database: try Env.get("DB_NAME"),
        tls: .disable
    )
    databases.use(.postgres(configuration: postgresConfig), as: .psql)

    let db = databases.database(.psql, logger: logger, on: MultiThreadedEventLoopGroup.singleton.any())!

    // MARK: - Migrations

    let migrations = Migrations()
    migrations.add(CreateUser())
    migrations.add(AddCharacterFields())
    migrations.add(AddProfileStyle())
    migrations.add(AddGameStats())
    migrations.add(CreateInventory())
    migrations.add(RemoveCrownsField())
    migrations.add(AddEquipSlotToInventory())
    migrations.add(AddGearBonuses())
    migrations.add(CreateWarehouse())
    migrations.add(CreateExplorationState())
    migrations.add(AddExplorationReturnState())
    migrations.add(AddHpRegenTick())
    migrations.add(AddPassiveExpeditionFields())
    migrations.add(RenameMaterialIds())
    migrations.add(RenameFoodIds())
    migrations.add(AddCombatFields())
    migrations.add(AddCombatStanceFields())
    migrations.add(AddCombatDefenseFields())
    migrations.add(AddCombatTechniqueUses())
    migrations.add(CreatePlots())
    migrations.add(RemoveOldIron())
    migrations.add(RenameLeatherVest())
    migrations.add(CreateLearnedRecipes())
    migrations.add(AddPassiveRunningReport())
    migrations.add(AddInventoryTier())
    migrations.add(AddEstateLevel())
    migrations.add(AddUserBagTier())
    migrations.add(CreateLearnedTechniques())
    migrations.add(AddUserLocation())
    migrations.add(CreateTravelState())
    migrations.add(AddFortuneFields())
    migrations.add(AddFortuneCooldownField())
    migrations.add(RenameGoldToSilver())
    migrations.add(AddTutorialTraderHint())
    migrations.add(AddCombatRound())
    migrations.add(CreateTavernGameMessages())
    migrations.add(AddGender())
    migrations.add(AddGearCondition())
    migrations.add(CreateMarketListings())
    migrations.add(CreateGuilds())
    migrations.add(AddUserGuildFields())
    migrations.add(CreateGuildInvites())
    migrations.add(CreateGuildVault())
    migrations.add(CreateArenaProfiles())
    migrations.add(CreateQuestProgress())
    migrations.add(AddVigorTick())
    migrations.add(AddCombatBurn())
    migrations.add(AddGearHpBonus())
    migrations.add(RemoveVigorTick())
    migrations.add(RemoveProfileStyle())
    migrations.add(AddQuestAccepted())
    migrations.add(CreateAllowedUsers())
    migrations.add(AddFortuneOneShot())
    migrations.add(AddNotificationFlags())
    migrations.add(AddPassiveDailyBudget())
    migrations.add(AddWalkCounters())
    migrations.add(AddCombatFleeFails())
    migrations.add(AddWarehouseGearState())
    migrations.add(AddExplorationMaxDepth())
    migrations.add(ResetDeepestKm())
    migrations.add(CloseBurnedQuestJobs())
    migrations.add(AddCapitalStreet())
    migrations.add(CreateKingProgress())
    migrations.add(AddTrainingGroundLevel())
    migrations.add(MoveTrainingGroundOffPlots())
    migrations.add(CreateFightLog())
    migrations.add(AddCombatTally())
    migrations.add(RewalkReorderedDecrees())
    migrations.add(AddFightLogEstateLevel())
    // 2026-10-04, `spec-items.md` §9: the weapon follows the player level. The
    // clamp walks the testers' weapons back to their level (refunding the
    // removed rungs in silver); the re-seat moves the King's chain positions
    // past the four weapon decrees that moved later.
    migrations.add(ClampWeaponTiersToLevel())
    migrations.add(ReseatDecreesById())
    // 2026-10-04: the watchman tells a player once when a decree or a taken job
    // becomes ready — one marker on each progress row.
    migrations.add(AddReadyNotifiedFlags())
    // 2026-10-05, `spec-items.md` §10: durability moved onto the item and the
    // Forester set went 30 → 50; every armour row moves by the difference.
    migrations.add(RaiseArmorDurability())
    // 2026-10-10: the recipe notes — the price cards a player pins to the
    // journal. A new table, no rows touched.
    migrations.add(CreateRecipeNotes())
    // 2026-10-10: the fortune teller's dispel and the one second card after
    // it — one column on `users`, defaulting every row to `free`.
    migrations.add(AddFortuneStage())
    // 2026-10-11: the premium currency — `users.zlatnyks`, which the owner
    // credits in DBeaver, and the marker the watchman announces it by. Two
    // columns at 0, no rows touched.
    migrations.add(AddZlatnyks())
    // 2026-10-11: the Treasury's purchase log — a new table, no rows touched.
    migrations.add(CreateZlatnykPurchases())
    // 2026-10-23: what an active walk brings home, named at the manor door — one
    // nullable column on `exploration_state`, no rows touched.
    migrations.add(AddExplorationHaul())
    // 2026-10-29: Велесова ніч — the blood board, the notice log and a manor
    // descent on the walk's row. Two new tables and four nullable columns, no
    // rows touched.
    migrations.add(CreateEventBlood())
    migrations.add(CreateEventNotices())
    migrations.add(AddManorToExplorationState())
    // 2026-11-01: the holiday's prizes, collected at the palace — one nullable
    // column on `event_blood`, no rows touched.
    migrations.add(AddEventBloodRewardedAt())
    // 2026-11-01, `spec-progression.md` §8: the hazel every estate starts with.
    // REWRITES ROWS — every plot moves down a slot, then a ripe hazel goes into
    // slot 1 of every estate past registration, in one transaction. Reads the
    // content loaded above, so boot with the new `content/data`.
    migrations.add(PlantHazel())
    // 2026-11-07: Сонна настоянка — one column with a default, no rows touched.
    migrations.add(AddSleepWard())
    // 2026-11-07: Міцна настоянка чебрецю — two columns, no rows touched.
    migrations.add(AddVigorThrift())
    // 2026-11-08, `spec-wagon.md`: the wagon the stable hires out and its
    // cargo — two new tables, no rows touched.
    migrations.add(CreateWagons())
    // 2026-11-08, the same day: the wagon's road is its own (`travel_state`
    // stamps each trip's crossing — one nullable column) and it carries anything
    // the warehouse takes (its cargo gains the gear columns). No rows rewritten.
    migrations.add(AddTravelCrossing())
    migrations.add(AddWagonCargoGear())
    // 2026-11-08, the estate's door asks: on horseback the wagon stays at home
    // (one column with a default, no rows rewritten).
    migrations.add(AddWagonLeftHome())
    // 2026-11-09, `spec-horse.md`: the Rysak the stable hires out — one new
    // table, no rows touched.
    migrations.add(CreateHorses())
    // 2026-11-12, `spec-progression.md` §9.4: the plot's second stream (the
    // mine's ore) gets a clock of its own — one nullable column, no rows
    // touched; NULL follows the main clock.
    migrations.add(AddPlotSecondClock())
    // 2026-11-14, `king.md` §6: four decrees inserted into the King's chain. A
    // player past an insertion keeps the decree they hold and skips the new one
    // (rows re-seated by decree, the ready marker with them); then the Master's
    // «Виплавка» rows done under the old ask (an ingot) stay done under the new
    // (iron smelted). Both rewrite rows, each in one transaction.
    migrations.add(ShiftDecreesPastInserts())
    migrations.add(KeepSmeltJobsDone())
    // 2026-12-01, `spec-winter-forest.md`: four nullable columns on the walk's
    // row for winter's two meetings (once a walk; the message under the step).
    migrations.add(AddWinterMeetingsToExplorationState())
    // 2026-12-03, `event-christmas-2026.md`: the wolf cub — a player's cub, and
    // three nullable columns on the walk's row (the find's open message, the
    // once-a-walk chase-off).
    migrations.add(CreateEventCubs())
    migrations.add(AddCubToExplorationState())
    // 2026-12-03, `event-christmas-2026-part2.md`: the light, the deer, the
    // windows and the carols; the carols' plot bonus; the deer's fight and the
    // carol's trip on their rows. New tables and nullable columns only.
    migrations.add(CreateEventHolidayTables())
    // Zlatnyks for Telegram Stars (2026-12-04, `spec-stars.md`): the ledger and
    // the wipe's carry-over, both kept by any wipe, and the accepted terms.
    migrations.add(CreateStarPayments())
    migrations.add(AddStarsTermsVersion())
    // The invite-a-friend programme (2026-12-05, `spec-referrals.md`): the
    // codes (kept by any wipe), the invitations and the rewards.
    migrations.add(CreateReferrals())
    // The deer is never out on the game day's first walk (2026-12-06).
    migrations.add(AddDeerFirstWalk())
    // Unique nicknames held by the database (2026-12-06, `spec-names.md` §4): the
    // key column, filled oldest first, under a UNIQUE index.
    migrations.add(AddNicknameKey())
    // The stalled registration's one reminder (2026-12-16): when the current
    // step began and when the reminder went; the accounts standing in
    // registration take their creation as the step's start.
    migrations.add(AddRegistrationNudge())
    // The Brychka (2026-12-17, `spec-brychka.md`): the wagon's «fast until» mark.
    migrations.add(AddWagonFastUntil())
    // The Skakun (2026-12-17, `spec-skakun.md`): the horse's «fast until» mark.
    migrations.add(AddHorseFastUntil())
    // The Compass (2026-12-17, `spec-compass.md`): the last death's stash, the
    // Compass count, and the find on the walk's row.
    migrations.add(CreateDeathStashes())
    // The Compass is spent only for a stash the walk opened (2026-12-18).
    migrations.add(AddStashOpened())
    // No third trip in a row (2026-12-19): the active walk's count.
    migrations.add(AddTripStreak())
    // «📦 Викласти на склад» (2026-12-19): the list under a return's button.
    migrations.add(CreateHomeHauls())
    // The chat bot's card (2026-12-22): wins, streaks and silver at the tavern's games.
    migrations.add(CreateTavernRecords())
    // The view the chat bot reads its cards from — the only thing it may read.
    migrations.add(CreateChatCards())
    // The workshop's smelt is taught by the Master (2026-12-23): whoever has the
    // workshop already counts as taught.
    migrations.add(TeachSmeltToWorkshopOwners())
    // The guild's house (2026-12-27, `spec-guild-house.md`).
    migrations.add(CreateGuildHouse())
    // «🦵 Падінь у лісі» on the chat bot's card (2026-12-25): the counter, and the
    // view with it.
    migrations.add(AddForestFalls())
    // Thanks in the players' group (2026-12-25), the one table the chat bot writes.
    migrations.add(CreateChatThanks())
    // A player's own request to join a guild (2026-12-29, `spec-guild-house.md` §14).
    migrations.add(CreateGuildRequests())
    // LAST on purpose: it truncates every table the migrations above create, so
    // anything registered after it would be wiped before it existed. Phase 11's
    // full wipe — a no-op on a fresh database, since it runs in the same batch.
    migrations.add(WipeForRebalance())
    // The wipe on the move to `@artania_gamebot` (ran 2026-12-15 on a fresh
    // database): LAST, after every create and after Phase 11's wipe. On `main`
    // since 2026-12-16 — it wipes any populated database that lacks it, so a
    // build is never pointed at the Pi's `ArtaniaDB` (the old game).
    migrations.add(WipeForTheMove())

    let migrator = Migrator(databases: databases, migrations: migrations, logger: logger, on: MultiThreadedEventLoopGroup.singleton.any())
    try await migrator.setupIfNeeded().get()
    try await migrator.prepareBatch().get()

    // MARK: - Localization

    let lingo = try Lingo(rootPath: "\(projectPath)/Localizations", defaultLocale: "en")

    // MARK: - HTTP Client

    // Telegram is the only thing this client talks to. HTTP/1.1, not the
    // negotiated HTTP/2: every `StreamClosed` in the log (125 by 2026-10-08) is
    // an HTTP/2 stream cancelled under a request — a failed redraw each time.
    // It was suspected for the freezes of 2026-10-08 and cleared: the bot froze
    // on HTTP/1.1 too, and the cause was the SDK's limiter (below). The
    // timeouts bound what a request may wait: the long-poll holds for 10 s, so
    // a 60 s read timeout only ever fires on a dead connection.
    var httpConfiguration = HTTPClient.Configuration(
        timeout: .init(connect: .seconds(10), read: .seconds(60))
    )
    httpConfiguration.httpVersion = .http1Only
    let httpClient = HTTPClient(eventLoopGroupProvider: .shared(MultiThreadedEventLoopGroup.singleton),
                                configuration: httpConfiguration)

    // MARK: - Application State

    appState = AppState(db: db, lingo: lingo, logger: logger, httpClient: httpClient)

    // MARK: - Telegram Bot Setup

    let tgApi: String = try Env.get("TELEGRAM_BOT_TOKEN")

    // Create bot with AsyncHTTPClient.
    //
    // `apiRequestLimitLongPolling: nil` turns OFF the SDK's own rate limiter,
    // and that is the fix for the freezes of 2026-10-08. Every API call —
    // `getUpdates` included — reads `TGBot.tgClient`, which passes through
    // `LimiterAsync` (5 a second by default). When the limiter's last tick
    // releases exactly `maxRequests` waiters, it stops ticking with the count
    // still at the maximum, and nothing ever resets it: every later call waits
    // forever. A burst of ten requests is enough (reproduced in isolation), and
    // a restart's backlog is exactly such a burst — which is why the bot froze
    // again within a minute of each restart. Telegram enforces its own limits
    // and answers an excess with a 429, an error we see, not a silent hang.
    // Do not turn the limiter back on while the SDK ships this one.
    appState.bot = try await .init(
        connectionType: .longpolling(),
        tgClient: HummingbirdTGClient(httpClient: httpClient, logger: logger),
        tgURI: TGBot.standardTGURL,
        botId: tgApi,
        apiRequestLimitLongPolling: nil,
        log: logger
    )

    // Everything the invite gate needs. `getMe` is the only source of the
    // bot's own username, and `/link` cannot build a deep link without it —
    // so a failure here is logged loudly rather than swallowed, but is not
    // fatal: the rest of the bot works fine for accounts already allowed.
    appState.inviteSecret = tgApi
    do {
        appState.botUsername = try await appState.bot.getMe().username
        logger.info("Bot identified as @\(appState.botUsername ?? "unknown")")
    } catch {
        logger.error("getMe failed — /link cannot build invite links: \(error)")
    }

    // Open or invite-only. Logged either way, and a value that is set but not
    // understood is logged as such: a typo in `.env` must not leave the door
    // shut on the day it was meant to open without anyone seeing why.
    let openAccessRaw = (try? Env.get("ROI_OPEN_ACCESS", default: "")) ?? ""
    appState.openAccess = ["1", "true", "yes", "on"].contains(openAccessRaw.lowercased())
    if appState.openAccess {
        logger.info("[ACCESS] OPEN DOOR — every account that writes is added to allowed_users (ROI_OPEN_ACCESS=\(openAccessRaw))")
    } else if !openAccessRaw.isEmpty {
        logger.warning("[ACCESS] ROI_OPEN_ACCESS=\(openAccessRaw) not understood (1/true/yes/on) — invite-only")
    } else {
        logger.info("[ACCESS] invite-only — /link mints the way in")
    }
    // Where the game moved (`ROI_MOVED_TO`, the new bot's username, an `@`
    // allowed): the closed door names it instead of asking for an invite.
    let movedRaw = ((try? Env.get("ROI_MOVED_TO", default: "")) ?? "")
        .trimmingCharacters(in: .whitespaces)
    let moved = movedRaw.hasPrefix("@") ? String(movedRaw.dropFirst()) : movedRaw
    appState.movedTo = moved.isEmpty ? nil : moved
    if let moved = appState.movedTo {
        logger.info("[ACCESS] MOVED — the closed door points every refused account to @\(moved)")
        if appState.openAccess {
            logger.warning("[ACCESS] ROI_OPEN_ACCESS is set but ignored: the game moved (ROI_MOVED_TO), so the door stays shut")
        }
    }

    // Warm the allow list. `isAllowed` would load it lazily on the first
    // update anyway; doing it here means a broken table is a boot-time error
    // instead of a silently locked door.
    try await accessControl.load(on: db)

    // Create and add unified dispatcher (auth + global commands + routing)
    let dispatcher = TGDispatcher(bot: appState.bot, appState: appState)
    try await appState.bot.add(dispatcher: dispatcher)

    // Attach controller-specific handlers
    await Controllers.attachAllHandlers(for: appState.bot, lingo: lingo)

    // MARK: - Dev Profile Reset
    if resetDevProfile {
        for developer in developerUsers {
            if let user = try await User.query(on: db).filter(\.$telegramId, .equal, developer).first() {
                user.routerName = "registration"
                user.setRegistrationStep(0)
                user.setNickname(nil)
                user.characterClass = nil
                user.gender = nil
                user.estateName = nil
                user.level = 1
                user.xp = 0
                user.hp = 100
                user.maxHp = 100
                user.vigor = 100
                user.maxVigor = 100
                user.attack = 10
                user.defense = 10
                user.crit = 5
                user.dodge = 5
                user.accuracy = 10
                user.silver = 0
                user.gearAttackBonus = 0
                user.gearDefenseBonus = 0
                user.gearCritBonus = 0
                user.gearDodgeBonus = 0
                user.gearAccuracyBonus = 0
                user.location = "estate"
                user.activeFortuneCardId = nil
                user.activeFortuneExpiresAt = nil
                user.fortuneStage = .free
                user.sleepWard = false
                user.vigorThriftPercent = 0
                user.vigorThriftUntil = nil
                // Dev convenience: keep the trader-hint flag set so the tutorial
                // line doesn't pop up on every reset cycle. Flip to false in
                // Postico to retest the hint flow.
                user.tutorialTraderHintShown = true
                try await user.saveAndCache(in: db)

                // Wipe any in-flight travel row so a stale trip from a
                // previous session doesn't block the freshly-reset profile.
                try await TravelState.end(for: user, on: db)

                // Also wipe inventory + warehouse so registration-grants + seeds start from scratch.
                let existingEntries = try await InventoryEntry.list(for: user, on: db)
                for entry in existingEntries {
                    try await entry.delete(on: db)
                }
                let existingWarehouse = try await WarehouseEntry.list(for: user, on: db)
                for entry in existingWarehouse {
                    try await entry.delete(on: db)
                }

                // Wipe any stale ExplorationState row so a passive report from
                // a previous session can't resurface on the first Explore tap
                // after registration. `.end` is a no-op if no row exists.
                try await ExplorationState.end(for: user, on: db)

                let name = user.nickname ?? "\((user.telegramId))"
                logger.info("Dev profile reset for \(name) (wiped \(existingEntries.count) inventory + \(existingWarehouse.count) warehouse row(s))")
            }
        }
    }

    // MARK: - Dev Inventory + Warehouse Seed (developerUsers)
    // Each developer user's backpack + warehouse is brought up to the target
    // quantities below. Per-item top-up so the seed recovers gracefully from
    // catalog changes: quantities are never reduced, and rows that reference an
    // item_id no longer in the catalog are cleaned up first. Starter class weapons
    // come from registration, so they're deliberately left out of this list.
    if seedDevInventory {
        let seed: [(String, Int)] = [
            // Cooking ingredients — bumped so dev can craft every Kitchen
            // recipe at least once on first launch (Governor's Feast needs
            // 3 meat + 3 potato + 2 egg + 2 berries + 2 nuts).
            ("food.forest_berries", 6),
            ("food.forest_nuts", 6),
            ("food.duck_egg", 5),
            ("food.raw_meat", 5),
            ("food.potato", 5),
            ("mat.pine_lumber", 15),
            ("mat.river_pebble", 3),
            ("mat.clay", 2),
            ("mat.iron", 10),
            ("mat.hide", 16),
            ("potion.heal_small", 2),
            ("artifact.shrine_coin", 1),
            // The five Kitchen scrolls that used to sit here were deleted with
            // the items on 2026-09-18. Leaving them would have been worse than
            // dead weight: the orphan sweep below runs BEFORE the top-up, so
            // every boot would have deleted five unresolvable rows and added
            // them straight back — and a `/reload` in between is refused by
            // `LiveReferenceCheck` precisely because a live row points at an id
            // the bundle no longer defines. Recipes come from the innkeeper now,
            // so the dev tests that flow by doing his daily job.
        ]

        for developer in developerUsers {
            guard let devUser = try await User.query(on: db).filter(\.$telegramId, .equal, developer).first(),
                  let devId = devUser.id else { continue }
            let label = devUser.nickname ?? "\(developer)"

            // Recipe-scroll skip set: any seed entry that teaches a recipe
            // already in `learned_recipes` is dropped from this run, both for
            // inventory and warehouse. Without this the dev keeps getting the
            // same scroll back on every relaunch even after Learn deletes it.
            //
            // No seed entry teaches anything since the scrolls were deleted, so
            // this loop finds nothing today. It is kept beside `teachesRecipe`
            // and the inventory's 📖 Learn branch, for the day a recipe is worth
            // finding in the world again.
            var skipItems: Set<String> = []
            for (itemId, _) in seed {
                guard let item = ItemCatalog.find(itemId),
                      let recipeId = item.teachesRecipe else { continue }
                if try await LearnedRecipe.has(recipeId, for: devUser, on: db) {
                    skipItems.insert(itemId)
                }
            }
            if !skipItems.isEmpty {
                logger.info("Dev seed: \(label) already knows \(skipItems.count) recipe(s); skipping their scrolls")
            }

            // Inventory: orphan cleanup + top-up.
            let allEntries = try await InventoryEntry.list(for: devUser, on: db)
            var orphansDeleted = 0
            for entry in allEntries where ItemCatalog.find(entry.itemId) == nil {
                try await entry.delete(on: db)
                orphansDeleted += 1
            }
            if orphansDeleted > 0 {
                logger.info("Cleaned \(orphansDeleted) orphaned inventory row(s) for \(label)")
            }
            var grantedCount = 0
            for (itemId, targetQty) in seed {
                if skipItems.contains(itemId) { continue }
                let have = try await InventoryEntry.totalQuantity(of: itemId, for: devId, on: db)
                if have < targetQty {
                    do {
                        try await InventoryEntry.add(itemId, quantity: targetQty - have, to: devUser, on: db)
                        grantedCount += 1
                    } catch InventoryError.inventoryFull {
                        logger.warning("Dev seed: \(label)'s backpack full — skipped \(itemId)")
                    }
                }
            }
            if grantedCount > 0 {
                logger.info("Topped up \(label)'s inventory: \(grantedCount) item(s) seeded")
            }

            // Warehouse: same shape as inventory so the estate UI shows a stockpile.
            let allWH = try await WarehouseEntry.list(for: devUser, on: db)
            var whOrphansDeleted = 0
            for entry in allWH where ItemCatalog.find(entry.itemId) == nil {
                try await entry.delete(on: db)
                whOrphansDeleted += 1
            }
            if whOrphansDeleted > 0 {
                logger.info("Cleaned \(whOrphansDeleted) orphaned warehouse row(s) for \(label)")
            }
            var whGrantedCount = 0
            for (itemId, targetQty) in seed {
                if skipItems.contains(itemId) { continue }
                let have = try await WarehouseEntry.totalQuantity(of: itemId, for: devId, on: db)
                if have < targetQty {
                    try await WarehouseEntry.add(itemId, quantity: targetQty - have, to: devUser, on: db)
                    whGrantedCount += 1
                }
            }
            if whGrantedCount > 0 {
                logger.info("Topped up \(label)'s warehouse: \(whGrantedCount) item(s) seeded")
            }

        }
    }

    // One-shot, idempotent: lift pre-existing weapons to their per-tier
    // durability ceiling (rows created before the tier table carried a flat 30).
    try await GearConditionService.backfillWeaponDurability(on: db)
    try await User.backfillLevelDerivedStats(on: db, logger: logger)
    // Every boot, idempotent: the cached gear bonuses re-derived from the worn
    // rows, AFTER the migrations — a migration that changes what a worn row
    // grants (a clamped tier, armour lifted off 0) cannot see the cache.
    try await EquipmentService.backfillGearBonuses(on: db, logger: logger)
    // Phase 7 — the live-reference check the hot swap gates on, run once at
    // boot as a WARNING. It cannot refuse here: content loads before the
    // database block (the dev seed reads catalogs), so by the time rows are
    // reachable the snapshot is installed and half of boot has read from it.
    await ContentBootstrap.liveCheckAtBoot(on: db, logger: logger)

    // Start the bot
    try await appState.bot.start()

    // Zlatnyks for Telegram Stars (2026-12-04): credit any payment the last
    // run confirmed to Telegram but never wrote — the SDK moves the poll's
    // offset before the handler runs. A minute in, so this boot's own backlog
    // is credited by its updates first; `credit` is idempotent either way.
    Task.detached {
        try? await Task.sleep(for: .seconds(60))
        guard let bot = appState?.bot, let db = appState?.db, let lingo = appState?.lingo else { return }
        do {
            let credited = try await StarShopService.reconcile(bot: bot, db: db, lingo: lingo)
            appState?.logger.info("[STARS] boot reconciliation: \(credited) missed payment(s) credited")
        } catch {
            appState?.logger.error("[STARS] boot reconciliation failed: \(error)")
        }
    }
    // A poll loop that stops coming back leaves the process `online` and the
    // game dead; this ends it so pm2 can start it again.
    PollWatchdog.start(logger: logger)

    // MARK: - Bot commands menu
    // Register the player-facing slash commands so Telegram's hamburger menu
    // (left of the input field) surfaces them. `/menu` is the discoverable
    // escape hatch — re-attaches the current controller's reply keyboard if
    // a player's client collapsed it or opened the chat with stale buttons
    // from another device.
    for code in ["en", "uk"] {
        let cmds = [
            TGBotCommand(command: "menu",     description: lingo.localize("menu.cmd.description", locale: code)),
            TGBotCommand(command: "help",     description: lingo.localize("menu.cmd.help",        locale: code)),
            TGBotCommand(command: "settings", description: lingo.localize("menu.cmd.settings",    locale: code)),
            // Telegram's rule for a bot that sells (2026-12-04, `spec-stars.md`).
            TGBotCommand(command: "terms",      description: lingo.localize("menu.cmd.terms",      locale: code)),
            TGBotCommand(command: "paysupport", description: lingo.localize("menu.cmd.paysupport", locale: code))
        ]
        _ = try? await appState.bot.setMyCommands(params: TGSetMyCommandsParams(commands: cmds, languageCode: code))
    }

    // MARK: - Passive expedition rescheduler
    // Pick up any passive expeditions that were mid-flight when the bot last
    // stopped. Each one either delivers immediately (if its endsAt already
    // passed during downtime) or re-arms a Task.sleep until its endsAt.
    try await PassiveExpeditionService.rescheduleInflight(on: db, bot: appState.bot, lingo: lingo)

    // MARK: - Travel rescheduler
    // Phase 6.0 — same idea as passive: any in-flight trip from estate to
    // capital (or back) gets a fresh Task.sleep until its endsAt. Trips
    // whose timer already elapsed during downtime fire immediately.
    try await TravelService.rescheduleInflight(on: db, bot: appState.bot, lingo: lingo)

    // MARK: - Plot production ticker
    // Single long-running Task.detached that wakes every PlotProductionService
    // .tickInterval and pushes "ready to harvest" notifications when a plot
    // crosses its cap. Production amount is computed lazily on visit, the
    // ticker only handles notifications.
    PlotProductionService.startTicker(on: db, bot: appState.bot, lingo: lingo)

    // MARK: - Tavern dice cleanup sweeper
    // Tavern rounds leave their dice/labels/result in chat (Telegram blocks
    // deleting a private-chat dice message until it's 24 h old). This loop
    // sweeps each recorded message away the moment it ages past that limit.
    TavernCleanupService.startSweeper(on: db, bot: appState.bot)

    // MARK: - Rest / ready watchman
    //
    // The three things that finish while the player is away: HP topping out at
    // the estate, the fortune teller's 24 h cooldown, and the 12:00 job
    // rollover. HP regen is computed lazily on interaction, so without this
    // nobody is present at the moment it completes.
    RestNotificationService.startSweeper(on: db, bot: appState.bot, lingo: lingo)

    // MARK: - Trade lobby / session TTL sweeper
    // Live player-to-player trades and exchange-lobby presence live in the
    // in-memory TradeStore. This loop drops stale presence and cancels idle
    // trades (notifying both participants).
    TradeStore.startSweeper(bot: appState.bot, lingo: lingo)

    // MARK: - Arena duel sweeper
    // Live герць duels + challenge invites live in the in-memory ArenaStore.
    // This loop expires unanswered challenges, auto-resolves turn timeouts, and
    // settles any duel that ends by forfeit (pushing updates to both fighters).
    ArenaService.startSweeper(on: db, bot: appState.bot, lingo: lingo)

    // MARK: - Notify admins about starting bot
    // Restored players keep whatever reply keyboard their current controller
    // owns — no one-time `/start` button forced on top of it. An account with
    // no row yet gets the `/start` button so it has an obvious entry point; one
    // still mid-registration gets no notice at all (2026-12-16, below). Combat has no reply keyboard of
    // its own (inline only) so we fall back to the exploration keyboard,
    // since combat is always nested inside an active expedition.
    let startKB = TGReplyMarkup.replyKeyboardMarkup(TGReplyKeyboardMarkup(
        keyboard: [[TGKeyboardButton(text: "/start")]],
        resizeKeyboard: true,
        oneTimeKeyboard: true
    ))
    // Everyone still on the road when the process went down. Queried once for
    // the whole roster rather than per player, and needed because the nav
    // keyboard carries Turn back only while a trip is live — re-attaching the
    // resting one here would take the button away from exactly the players
    // whose trip `rescheduleInflight` just re-armed.
    let travellingIds = Set((try? await TravelState.allInflight(on: db))?.compactMap { $0.$user.id } ?? [])
    let isQuiet = QuietRestart.take(in: projectPath) { error in
        logger.error("[BOOT] the quiet mark would not go, so the next restart is quiet too: \(error)")
    }
    if isQuiet { logger.info("[BOOT] a quiet restart: nobody is told") }
    for tgId in isQuiet ? [] : await accessControl.roster(on: db).map(\.telegramId) {
        let chatId = TGChatId.chat(tgId)
        let user = try? await User.query(on: db).filter(\.$telegramId, .equal, tgId).first()
        // An account still in registration hears nothing of a restart
        // (2026-12-16, the owner's pick): it meant nothing to a newcomer, and its
        // «/start» button used to reset the registration — sent, after the
        // registration-funnel deploy, to exactly the accounts the one reminder
        // calls back. The reminder speaks to them instead.
        if let user, user.registrationStep < User.registrationDoneStep { continue }
        let locale = user?.locale ?? "uk"
        // One line for everyone (2026-12-16, the owner's words): no noun names
        // the player any more, so no gendered lookup.
        let text = ChatLink.under(lingo.localize("bot.restarted", locale: locale), lingo: lingo, locale: locale)

        let markup: TGReplyMarkup
        if let user = user, user.registrationStep >= User.registrationDoneStep {
            let activeCtrl = Controllers.all.first { $0.routerName == user.routerName }
            let kbCtrl: TGControllerBase
            if activeCtrl?.routerName == Controllers.combatController.routerName {
                kbCtrl = Controllers.explorationController
            } else {
                kbCtrl = activeCtrl ?? Controllers.mainController
            }
            if kbCtrl.routerName == Controllers.mainController.routerName,
               let userId = user.id, travellingIds.contains(userId) {
                markup = Controllers.mainController.mainKeyboard(session: user, lingo: lingo, traveling: true)
            } else {
                markup = kbCtrl.generateControllerKB(session: user, lingo: lingo) ?? startKB
            }
        } else {
            markup = startKB
        }

        let params = TGSendMessageParams(chatId: chatId, text: widenedForButtons(text, markup), parseMode: .html,
                                         linkPreviewOptions: TGLinkPreviewOptions(isDisabled: true), disableNotification: true, replyMarkup: markup)
        _ = try? await appState.bot.sendMessage(params: params)
    }

    // MARK: - Hummingbird HTTP Server

    let router = Hummingbird.Router()
    router.get("/health") { _, _ in
        return "OK"
    }

    let app = Application(router: router)

    logger.info("Starting Hummingbird server on port 8080...")
    try await app.run()
}
