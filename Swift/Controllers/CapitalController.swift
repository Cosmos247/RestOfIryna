//
//  CapitalController.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.04.2026.
//  Reworked for Phase 6.0 on 16.05.2026.
//
//  The capital is the second hub city of the kingdom. The player travels to
//  it from their estate (a two-minute trip handled by `TravelService`), and
//  once there reaches seven places — Bazaar, Arena, Trader, Fortune Teller,
//  Master, Tavern and Guildhall. The Arena and the Guildhall are controllers
//  of their own; the rest live here as inline sub-screens.
//
//  Reply-keyboard nav: the player lands on the SQUARE, which offers the two
//  streets the places are split across — Castle Street above, the Lower Town
//  under the wall — plus Inventory / Profile and Leave Capital. A street
//  swaps the keyboard for its own places; tapping a place swaps the message
//  body without touching the keyboard, so hopping from the Tavern to the
//  Master is still one tap. The street lives in `User.capitalStreet` and is
//  display state only — see `Street` below for why routerName does not move.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Capital Controller

final class CapitalController: TGControllerBase, @unchecked Sendable {
    typealias T = CapitalController

    // MARK: Locations

    /// The six MVP locations. Each one renders a single localized body for
    /// now; concrete sub-screens (trader inventory, arena matchmaking, etc.)
    /// will arrive in their own Phase 6.x patches.
    enum Location: String, CaseIterable {
        case market
        case arena
        /// The King's own hall, on Castle Street. Unlike every other place in
        /// town it has no business of its own: it shows the one decree the
        /// player is carrying and takes the report on it.
        case palace
        case trader
        case fortune
        case master
        case tavern
        /// The stable on Поділ (2026-11-08, `spec-wagon.md`): the wagon and the
        /// Rysak are hired here. `CapitalController+Stable.swift`.
        case stable

        var titleKey: String  { "capital.location.\(rawValue).title" }
        var bodyKey: String   { "capital.location.\(rawValue).body" }
        var buttonKey: String { "capital.button.\(rawValue)" }
    }

    // MARK: Streets

    /// The two streets the capital's places are split across. The square the
    /// player arrives on is the ABSENCE of a street (`User.capitalStreet ==
    /// nil`) — it holds no place of its own, only the two roads out of it.
    ///
    /// A street is a KEYBOARD, not a router. `routerName` stays "capital" all
    /// over town, so every location button and every inline callback stays
    /// registered and reachable whichever street the player is on; the street
    /// only decides what is VISIBLE. That is what keeps the split from
    /// touching the trader, tavern, market and master flows at all, and what
    /// makes a stale street keyboard — one left on screen across a restart —
    /// still do the right thing when it is tapped.
    ///
    /// Which place sits where is a frequency decision before it is a
    /// thematic one: the three job-giving NPCs and the fortune teller are the
    /// errands of an ordinary visit, so they share one street and an ordinary
    /// visit costs exactly one extra tap.
    enum Street: String, CaseIterable {
        /// Up under the palace: the stall market on the castle square, the
        /// wax-sealed arena gate, the chartered guild halls. Everything done
        /// before witnesses and by charter.
        case castle
        /// The working quarter along the wall: the trader's shop by the gate,
        /// the Master's workshop, the inn, and the fortune teller's room off
        /// a crooked lane. Everything done on business.
        case lower

        var titleKey: String  { "capital.street.\(rawValue).title" }
        var bodyKey: String   { "capital.street.\(rawValue).body" }
        var buttonKey: String { "capital.button.street.\(rawValue)" }
        /// `Assets/capital/street_<id>.jpg`; missing art falls back to text
        /// inside `sendCachedPhoto`, same as every other capital backdrop.
        var assetName: String { "street_\(rawValue)" }
    }

    static let leaveButtonKey = "capital.button.leave"
    static let backToSquareButtonKey = "capital.button.back_to_square"

    // MARK: - Controller Lifecycle

    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()] = onStart

            // Cancel keeps its standard "back to main" semantics, useful as
            // an escape hatch if the player somehow lands in capital without
            // the leave-capital button visible (shouldn't happen, but cheap
            // to keep).
            let cancelLocales = Commands.cancel.buttonsForAllLocales(lingo: lingo)
            for button in cancelLocales { router[button.text] = onCancel }

            // Utility buttons on the capital keyboard delegate straight to
            // their canonical controllers — inventory + profile are useful
            // from anywhere and don't require returning home.
            router[Commands.inventory.command()] = onInventory
            let inventoryLocales = Commands.inventory.buttonsForAllLocales(lingo: lingo)
            for button in inventoryLocales { router[button.text] = onInventory }

            router[Commands.profile.command()] = onProfile
            let profileLocales = Commands.profile.buttonsForAllLocales(lingo: lingo)
            for button in profileLocales { router[button.text] = onProfile }

            // Settings: «⚙️ Налаштування» beside «🏡 До маєтку» on the square
            // (2026-12-06, the owner's pick; it was /settings alone before).
            let settingsLocales = Commands.settings.buttonsForAllLocales(lingo: lingo)
            for button in settingsLocales { router[button.text] = onSettings }

            // Six location buttons — register the localized text for every
            // supported locale so the dispatcher matches regardless of which
            // language the player happens to have on screen.
            for locale in SupportedLocale.allCases {
                router[lingo.localize(Location.market.buttonKey,  locale: locale)] = onMarket
                router[lingo.localize(Location.arena.buttonKey,   locale: locale)] = onArena
                router[lingo.localize(Location.palace.buttonKey,  locale: locale)] = onPalace
                router[lingo.localize(Location.trader.buttonKey,  locale: locale)] = onTrader
                router[lingo.localize(Location.fortune.buttonKey, locale: locale)] = onFortune
                router[lingo.localize(Location.master.buttonKey,  locale: locale)] = onMaster
                router[lingo.localize(Location.tavern.buttonKey,  locale: locale)] = onTavern
                router[lingo.localize(Location.stable.buttonKey,  locale: locale)] = onStable
                router[lingo.localize("capital.button.guild",     locale: locale)] = onGuild
            }

            // The two streets and the road back to the square. Three taps is
            // the whole cost of the split: the place buttons above stay
            // registered here whichever keyboard is on screen, so a street is
            // only ever a narrower VIEW of this same router.
            for locale in SupportedLocale.allCases {
                router[lingo.localize(Street.castle.buttonKey,    locale: locale)] = onStreetCastle
                router[lingo.localize(Street.lower.buttonKey,     locale: locale)] = onStreetLower
                router[lingo.localize(Self.backToSquareButtonKey, locale: locale)] = onBackToSquare
            }

            // Leave-capital triggers the return trip back to the estate.
            for locale in SupportedLocale.allCases {
                router[lingo.localize(Self.leaveButtonKey, locale: locale)] = onLeave
            }

            // Phase 6.1 — inline-button callbacks for the trader and (later)
            // other location screens. Single dispatcher in
            // `onCallbackQuery` parses the prefix.
            router[.callback_query(data: nil)] = CapitalController.onCallbackQuery

            router.unmatched = unmatched
        }
        await processRouterForEachName(router)
    }

    // MARK: - Top-level handlers

    public func onStart(context: Context) async throws -> Bool {
        // /start always lands the player in the main hub, regardless of
        // their physical location. They can re-enter the capital from there
        // (showCapital below detects `user.location == "capital"` and skips
        // the travel timer in that case).
        let mainController = Controllers.mainController
        try await mainController.showMainMenu(context: context)
        context.session.routerName = mainController.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onCancel(context: Context) async throws -> Bool {
        return try await onStart(context: context)
    }

    private func onInventory(context: Context) async throws -> Bool {
        // Phase 6.1 bugfix: keep routerName at "capital" so subsequent taps
        // on capital reply-keyboard buttons (Ринок / Торговець / Шинок etc.)
        // still route to this controller. Inventory drill-down uses inline
        // `inv:*` callbacks; those are forwarded in `onCallbackQuery` below.
        // Otherwise routerName=inventory would route every capital button
        // tap to InventoryController, whose unmatched fallback answers with
        // the main menu's line and keyboard — locking the player out of the
        // capital nav.
        try await Controllers.inventoryController.showInventory(context: context)
        return true
    }

    private func onProfile(context: Context) async throws -> Bool {
        try await Controllers.mainController.showProfile(context: context)
        return true
    }

    private func onSettings(context: Context) async throws -> Bool {
        let controller = Controllers.settingsController
        try await controller.showSettingsMenu(context: context)
        context.session.routerName = controller.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }

        // The carols' search by nick (2026-12-03).
        if try await handleCarolSearchInput(context: context) { return true }

        // A rename charter's question (2026-12-16, `spec-chancellery.md`): the
        // text typed is the new name. A reply-keyboard label is not an answer
        // and falls through.
        if try await handleRenameAnswer(context: context) { return true }

        // Trader bulk-N prompt — incoming text is the quantity the
        // player typed in response to "Скільки X?". Consume here so we
        // don't fall through to the welcome render.
        if let text = context.update.message?.text,
           let pending = await EphemeralChatState.shared.peekPendingTraderTransfer(telegramId: context.session.telegramId) {
            try await handleTraderBulkInput(text: text, pending: pending, context: context)
            return true
        }

        // Market sell prompt — incoming text is the quantity (stage 1) or the
        // lot price (stage 2) the player typed. Consume here so it doesn't
        // fall through to the welcome render.
        if let text = context.update.message?.text,
           let pending = await EphemeralChatState.shared.peekPendingMarketListing(telegramId: context.session.telegramId) {
            try await handleMarketListingInput(text: text, pending: pending, context: context)
            return true
        }

        // Trade numeric prompt — incoming text is the silver amount or the
        // quantity of a stackable to offer in a live player-to-player trade.
        if let text = context.update.message?.text,
           let pending = await EphemeralChatState.shared.peekPendingTradeInput(telegramId: context.session.telegramId) {
            try await handleTradeInput(text: text, pending: pending, context: context)
            return true
        }

        // A number with no prompt open is a quantity typed one tap early — on
        // a trader card, before [🪙 Купити]. The street redraw below used to
        // bury the card under a fresh backdrop; the hint leaves it on screen.
        if await answerStrayNumber(context: context) { return true }

        // Random text falls back to re-rendering the screen the player is
        // standing on — the street if they are on one, the square otherwise.
        // Drawing the square's prose under a street's keyboard would put the
        // words and the buttons on two different screens.
        try await renderCurrentScreen(context: context)
        return true
    }

    // MARK: - Location handlers

    private func onMarket(context: Context)  async throws -> Bool { try await showMarket(context: context); return true }
    private func onPalace(context: Context)  async throws -> Bool { try await showPalace(context: context); return true }
    private func onArena(context: Context)   async throws -> Bool { try await onArenaEnter(context: context); return true }
    private func onTrader(context: Context)  async throws -> Bool { try await showTrader(context: context); return true }
    private func onFortune(context: Context) async throws -> Bool { try await showFortune(context: context); return true }
    private func onMaster(context: Context)  async throws -> Bool { try await showMaster(context: context); return true }
    private func onTavern(context: Context)  async throws -> Bool { try await showTavern(context: context); return true }
    private func onStable(context: Context)  async throws -> Bool { try await showStable(context: context); return true }

    /// The Guildhall is a full controller, not an inline sub-flow — flip
    /// routerName to "guild" (GuildController takes over the reply keyboard) and
    /// render its home. `guild.button.back` flips routerName back to "capital".
    private func onGuild(context: Context) async throws -> Bool {
        let guild = Controllers.guildController
        context.session.routerName = guild.routerName
        try await context.session.saveAndCache(in: context.db)
        try await guild.showGuildHome(context: context)
        return true
    }

    /// The Arena (Ристалище) is a full controller too — flip routerName to
    /// "arena" (ArenaController takes over the reply keyboard) and render its
    /// hub. `arena.button.back` flips routerName back to "capital".
    ///
    /// The door admits only those who know the class special attack — the
    /// duel's third choice. A refusal leaves the player where they stand, so
    /// the keyboard on screen is still the right one.
    private func onArenaEnter(context: Context) async throws {
        guard try await ArenaService.isAdmitted(context.session, on: context.db) else {
            await postStatusBanner(ArenaController.lockedText(lingo: context.lingo, locale: context.session.locale),
                                   context: context)
            return
        }
        let arena = Controllers.arenaController
        context.session.routerName = arena.routerName
        try await context.session.saveAndCache(in: context.db)
        try await arena.showArenaHome(context: context)
    }

    // MARK: - Street handlers

    private func onStreetCastle(context: Context) async throws -> Bool {
        try await enterStreet(.castle, context: context); return true
    }

    private func onStreetLower(context: Context) async throws -> Bool {
        try await enterStreet(.lower, context: context); return true
    }

    /// Back to the square — and the square is where EVERY return path lands,
    /// including the Arena's and the Guildhall's back buttons, which come
    /// through `showCapital`. Remembering the street a player left from would
    /// mean answering "and what if nobody remembers", which is a question the
    /// square does not have.
    private func onBackToSquare(context: Context) async throws -> Bool {
        context.session.capitalStreet = nil
        try await context.session.saveAndCache(in: context.db)
        try await renderWelcome(context: context)
        return true
    }

    private func enterStreet(_ street: Street, context: Context) async throws {
        context.session.capitalStreet = street.rawValue
        try await context.session.saveAndCache(in: context.db)
        try await renderStreet(street, context: context)
    }

    private func onLeave(context: Context) async throws -> Bool {
        try await startReturnTrip(context: context)
        return true
    }

    // MARK: - Public entry

    /// Single entry point called from `MainController.onCapital`. Branches:
    ///   - on expedition → "governor away" notice (estate-style block);
    ///   - on travel → countdown banner (defensive — Main should already
    ///     have guarded this);
    ///   - at estate → start the trip to the capital;
    ///   - at capital → render the welcome screen and own the routerName
    ///     transition.
    public func showCapital(context: Context) async throws {
        if try await ExplorationState.current(for: context.session, on: context.db) != nil {
            let notice = context.lingo.localize("capital.blocked_by_expedition", gender: context.session.gender, locale: context.session.locale)
            try await context.bot.sendMessage(
                session: context.session,
                text: notice,
                parseMode: .html,
                replyMarkup: nil
            )
            return
        }

        if let trip = try await TravelState.current(for: context.session, on: context.db) {
            try await renderTravelInProgress(context: context, trip: trip, tapped: .capital)
            return
        }

        if context.session.location == "capital" {
            // Already in town — just (re-)render the welcome and ensure the
            // routerName + capital reply-keyboard are in place. The street is
            // cleared here because this is the single re-entry point every
            // other controller uses (Arena, Guildhall, Inventory, Estate), so
            // clearing it once here is what makes "back lands on the square"
            // true everywhere rather than in each caller.
            context.session.routerName = routerName
            context.session.capitalStreet = nil
            try await context.session.saveAndCache(in: context.db)
            try await renderWelcome(context: context)
            return
        }

        // location == "estate" — start the trip.
        try await startTripToCapital(context: context)
    }

    // MARK: - Travel start helpers

    /// A running hire makes the door a question (2026-11-08, `spec-wagon.md`
    /// §2.11), empty wagon included: an empty one in town takes what the bag
    /// cannot. Dead players go straight to `beginTrip`, which refuses them.
    /// While the Brychka runs the door asks nothing (2026-12-17,
    /// `spec-brychka.md` §3.3): «🐎 Верхи» could only be slower, so the wagon
    /// comes along — a wagon left at home included.
    private func startTripToCapital(context: Context) async throws {
        if context.session.hp > 0,
           let wagon = try await WagonService.status(for: context.session, on: context.db), wagon.running,
           wagon.isFast() == false {
            try await askTheRoad(wagon: wagon, context: context)
            return
        }
        try await Self.beginTrip(destination: .capital, context: context)
    }

    private func startReturnTrip(context: Context) async throws {
        try await Self.beginTrip(destination: .estate, context: context)
    }

    /// Shared trip-start orchestrator. Handles the TravelService call,
    /// flips routerName to main (so the player sees the main reply-keyboard
    /// while waiting out the timer), renders the "you set out" message, and
    /// maps every StartFailure to a user-facing banner. Used by
    /// `showCapital`, `onLeave`, and `EstateController.showEstate` (when
    /// the player is in capital and taps Estate).
    static func beginTrip(destination: TravelDestination, leavingWagon: Bool = false, context: Context) async throws {
        do {
            let state = try await TravelService.start(
                for: context.session,
                destination: destination,
                leavingWagon: leavingWagon,
                on: context.db,
                bot: context.bot,
                lingo: context.lingo
            )
            // Player is on the road — main reply-keyboard takes over so the
            // utility buttons (Profile/Inventory/Settings) are reachable.
            // Estate/Capital/Explore taps fall into MainController's travel
            // guard and show the countdown banner instead of executing.
            context.session.routerName = Controllers.mainController.routerName
            // Leaving town in either direction ends the street; arriving in
            // the capital renders the square, and `sendWelcome` builds its
            // keyboard from this same field.
            context.session.capitalStreet = nil
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.capitalController.renderTripStarted(
                context: context, destination: destination, endsAt: state.endsAt
            )
        } catch TravelService.StartFailure.dead {
            try await Controllers.capitalController.postCannotStart(context: context, key: "travel.cannot_start.no_hp")
        } catch TravelService.StartFailure.onExpedition {
            try await Controllers.capitalController.postCannotStart(context: context, key: "capital.blocked_by_expedition", gendered: true)
        } catch TravelService.StartFailure.alreadyTraveling {
            if let trip = try await TravelState.current(for: context.session, on: context.db) {
                try await Controllers.capitalController.renderTravelInProgress(context: context, trip: trip, tapped: destination)
            }
        } catch TravelService.StartFailure.alreadyAtDestination {
            // Caller's guard should have caught this; render a neutral
            // hub view so the player isn't left without context.
            if destination == .capital {
                try await Controllers.capitalController.renderCurrentScreen(context: context)
            } else {
                try await Controllers.mainController.showMainMenu(context: context)
            }
        }
    }

    // MARK: - Rendering

    /// Where the player is standing in town right now — a street, or the
    /// square. Every path that has to redraw "here" without deciding where
    /// "here" is goes through this one.
    private func renderCurrentScreen(context: Context) async throws {
        if let street = context.session.capitalStreet.flatMap(Street.init(rawValue:)) {
            try await renderStreet(street, context: context)
        } else {
            try await renderWelcome(context: context)
        }
    }

    private func renderWelcome(context: Context) async throws {
        try await Self.sendWelcome(toUser: context.session, bot: context.bot, lingo: context.lingo)
    }

    /// Send the capital welcome screen (atmospheric prose + capital reply-
    /// keyboard, with `Assets/capital/welcome.jpg` attached if present).
    /// Used both from request handlers via the instance `renderWelcome`
    /// and from `TravelService.pushArrival` on capital arrival — same
    /// message shape in both cases. Goes through `sendCachedPhoto` so
    /// the file_id cache applies (photo is kept in chat history).
    public static func sendWelcome(toUser user: User, bot: TGBot, lingo: Lingo) async throws {
        // The last sentence is the King watching over the city — or, while a
        // holiday says he is ill (2026-10-29), the raving from his windows:
        // from the holiday's `artFrom` with the square's picture (2026-10-31,
        // the owner), not with the first decree.
        let tailKey = EventCatalog.showingManor()?.keys.welcomeTail ?? "capital.welcome.tail"
        // «Чат гри» under the square, every time it is drawn (2026-12-15, the
        // owner; `ChatLink`).
        let text = ChatLink.under(lingo.localize("capital.welcome", locale: user.locale) + " "
                                  + lingo.localize(tailKey, locale: user.locale), lingo: lingo, locale: user.locale)
        let markup = Controllers.capitalController.generateControllerKB(session: user, lingo: lingo)
        // A holiday's own map while it runs (2026-10-30, `EventArt`).
        _ = try await sendCachedPhoto(
            assetPath: EventArt.path(.capital, usual: "\(projectPath)/Assets/capital/welcome.jpg"),
            caption: text,
            replyMarkup: markup,
            toUser: user,
            bot: bot
        )
    }

    /// A street's own screen: backdrop, the prose that says what stands on
    /// it, and the street's keyboard — the shape every place in town has: the
    /// street is a place the player is standing in, not a menu.
    private func renderStreet(_ street: Street, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let title = lingo.localize(street.titleKey, locale: locale)
        let body  = lingo.localize(street.bodyKey, locale: locale)
        let text  = ChatLink.under("<b>\(title)</b>\n\n\(body)", lingo: lingo, locale: locale)

        // The streets carry the square's map (one image in three files), so a
        // holiday's map replaces it here too (2026-10-30, `EventArt`).
        _ = try await sendCachedPhoto(
            assetPath: EventArt.path(.capital, usual: "\(projectPath)/Assets/capital/\(street.assetName).jpg"),
            caption: text,
            replyMarkup: generateControllerKB(session: context.session, lingo: lingo),
            toUser: context.session,
            bot: context.bot
        )
    }

    private func renderTripStarted(context: Context, destination: TravelDestination, endsAt: Date) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let key = destination == .capital ? "travel.to_capital.started" : "travel.to_estate.started"
        let remaining = max(0, Int(endsAt.timeIntervalSinceNow.rounded()))
        // 🐎 prepended in Swift — leading supplementary-plane emoji breaks
        // Lingo's `%{var}` parser. See .memory/localization.md.
        let text = "🐎 " + lingo.localize(key, locale: locale, interpolations: [
            "remaining": TravelService.formatCountdown(remaining, lingo: lingo, locale: locale)
        ]) + (try await Self.hiredRoadLine(context: context))
        try await Self.sendRoadCard(context: context, text: text)
    }

    /// The line under every road card for what the player hired: «🫏 Позаду
    /// торохтить віз: 150/200.» while the wagon rides with them (2026-11-08,
    /// `spec-wagon.md` §4), otherwise «🐴 Рисак ще 2год 58хв.» while its hire runs
    /// (2026-11-09, `spec-horse.md` §3.4) — «🏇 Скакун ще …» while the Skakun's
    /// part does (2026-12-17) — behind a wagon it speeds nothing, so it is not
    /// named. Empty otherwise, so such a trip reads as it always did.
    static func hiredRoadLine(context: Context) async throws -> String {
        hiredRoadLine(wagon: try await WagonService.status(for: context.session, on: context.db),
                      horse: try await HorseService.status(for: context.session, on: context.db),
                      lingo: context.lingo, locale: context.session.locale)
    }

    /// The line itself — no database, so a rehearsal reads it exactly as a
    /// player will.
    static func hiredRoadLine(wagon: WagonService.Status?, horse: HorseService.Status?, lingo: Lingo, locale: String,
                              now: Date = Date()) -> String {
        if let wagon, wagon.ridesAlong {
            return "\n\(WagonDisplay.icon) " + lingo.localize("travel.wagon_behind", locale: locale,
                                                               interpolations: ["used": "\(wagon.used)",
                                                                                "cap": "\(wagon.capacity)"])
        }
        guard let horse else { return "" }
        // The Skakun names itself while its part runs (2026-12-17, `spec-skakun.md` §3.6).
        let fast = horse.isFast(now: now)
        return "\n\(HorseDisplay.icon(for: horse, now: now)) " + lingo.localize(fast ? "travel.skakun_left" : "travel.horse_left",
                                                                                locale: locale, interpolations: [
            "time": Countdown.format(fast ? horse.fastSecondsLeft(now: now) : horse.secondsLeft(now: now),
                                     lingo: lingo, locale: locale)
        ])
    }

    /// Where the road's picture lives. Missing on disk, `sendCachedPhoto`
    /// sends the caption as plain text — so the code can ship before the art.
    private static var roadAssetPath: String { "\(projectPath)/Assets/travel/road.jpg" }

    /// Every screen of the road — setting out, turning back, "how long is
    /// left" — is the same picture with a new caption, and a trip shows ONE
    /// of them (2026-10-08, a player asked for the crossing to be visible; the
    /// owner chose replacing over editing in place).
    ///
    /// The new card is sent and only THEN is the old one deleted. Sending puts
    /// the answer under the tap that asked for it — an edit in place would
    /// change a message above it, or off screen when the bag was opened on
    /// the way — and sending first means the reply keyboard is never left
    /// without a message carrying it. The one deliberate exception to "photos
    /// are kept in chat history": a superseded card of the same trip is not a
    /// place the player has been. Arrival forgets the id
    /// (`TravelService.arriveIfStillScheduled`), so the last card stays.
    ///
    /// While en-route the player belongs to the main hub — Profile / Settings
    /// / Inventory stay usable, Estate / Capital taps go through
    /// MainController's travel guard, and Explore lends its slot to Turn back
    /// for as long as the road lasts.
    ///
    /// The card carries the inline «⏳ Статус» (2026-12-14, the owner: a tap
    /// answers in a popup how long is left, `onTripStatus`), and Telegram puts
    /// ONE markup on a message — so the road's reply keyboard rides on a short
    /// line sent just above the card («👇 Передумали — «↩️ Розвернутись»
    /// внизу.»). Every card is that pair, sent hint first, and replaces the
    /// previous pair: a road screen still puts Turn back back if a colder path
    /// dropped it, and the chat holds one pair per trip. Arrival strips the
    /// last card's button and deletes the line (`TravelService`), after the
    /// arrival's own message has brought the next keyboard.
    static func sendRoadCard(context: Context, text: String) async throws {
        let telegramId = context.session.telegramId
        let lingo = context.lingo
        let locale = context.session.locale
        let keyboard = Controllers.mainController.mainKeyboard(session: context.session, lingo: lingo, traveling: true)
        // 👇 prepended in Swift, the button's label passed in: Lingo drops a
        // `%{var}` that follows a multi-UTF-16 character (`.memory/localization.md`).
        let hint = "👇 " + lingo.localize("travel.keyboard_hint", locale: locale, interpolations: [
            "button": Commands.turnBack.button(for: context.session, lingo).text
        ])
        let hintMessage = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(telegramId), text: widenedForButtons(hint, keyboard), parseMode: .html, replyMarkup: keyboard
        ))
        let sent = try await sendCachedPhoto(
            assetPath: roadAssetPath,
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[
                TGInlineKeyboardButton(text: lingo.localize("travel.status.button", locale: locale),
                                       callbackData: tripStatusCallback)
            ]])),
            toUser: context.session,
            bot: context.bot
        )
        let state = EphemeralChatState.shared
        for previous in [await state.takeRoadCard(telegramId: telegramId),
                         await state.takeRoadHint(telegramId: telegramId)].compactMap({ $0 }) {
            _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(
                chatId: .chat(telegramId), messageId: previous
            ))
        }
        await state.setRoadCard(telegramId: telegramId, messageId: sent)
        await state.setRoadHint(telegramId: telegramId, messageId: hintMessage.messageId)
    }

    /// The road card's «⏳ Статус» (2026-12-14). Claimed in
    /// `MainController.onCallbackQuery`, where every router's unknown taps
    /// arrive, so it answers from the bag, the profile or Settings as well.
    static let tripStatusCallback = "trip:status"

    /// The tap's answer: a popup with the time left, asked of the trip as it
    /// stands, so it is never stale; nothing new in the chat. A card whose trip
    /// is over (a restart forgot to strip it) says so and loses its button.
    static func onTripStatus(query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                             context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let trip: TravelState?
        var carolLine: String?
        do {
            trip = try await TravelState.current(for: context.session, on: context.db)
            // A caroler at the host's window (2026-12-06): the event's own line, as
            // the road card prints it there (`renderTravelInProgress`), unescaped —
            // an alert is plain text. On the way there (2026-12-24) the manor and
            // the time left: the row's destination is the capital on every leg.
            if let trip, trip.carolLeg == "window" || trip.carolLeg == "out", let carolId = trip.carolId,
               let carol = try await EventCarol.find(carolId, on: context.db),
               let event = EventCatalog.find(carol.eventId) {
                let estate = try await User.find(carol.$host.id, on: context.db)?.estateName ?? ""
                carolLine = "🎶 " + (trip.carolLeg == "window"
                    ? lingo.localize(event.keys.carolAtWindow, locale: locale, interpolations: ["estate": estate])
                    : lingo.localize(event.keys.carolRoadLeft, locale: locale, interpolations: [
                        "estate": estate,
                        "time": TravelService.formatCountdown(max(1, trip.secondsRemaining()), lingo: lingo, locale: locale)
                    ]))
            }
        } catch {
            // Answered before the rethrow, or the button spins for ever.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        let text = tripStatusText(trip: trip, carolLine: carolLine, lingo: lingo, locale: locale)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
            callbackQueryId: query.id, text: text, showAlert: true))
        if trip == nil {
            _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                chatId: .chat(message.chat.id), messageId: message.messageId))
        }
    }

    /// The popup's line — no database, so a rehearsal reads it as a player will.
    /// Plain text: an alert renders no HTML. At a carol's window the row runs
    /// to 12:00, so a countdown would read hours, and on the way there it says
    /// «capital»: the carol's own line instead.
    static func tripStatusText(trip: TravelState?, carolLine: String? = nil, lingo: Lingo, locale: String,
                               now: Date = Date()) -> String {
        guard let trip else { return lingo.localize("travel.status.arrived", locale: locale) }
        if let carolLine { return carolLine }
        let destKey = trip.destination == .capital ? "travel.destination.capital" : "travel.destination.estate"
        // 🐎 prepended in Swift, as on every road line.
        return "🐎 " + lingo.localize("travel.status.remaining", locale: locale, interpolations: [
            "destination": lingo.localize(destKey, locale: locale),
            "remaining": TravelService.formatCountdown(max(1, trip.secondsRemaining(now: now)), lingo: lingo, locale: locale)
        ])
    }

    /// Shared countdown banner for any place that needs to tell the player
    /// "you're on the road, X:XX left". Lives here because Capital owns the
    /// trip-start UX; MainController and friends call it via the public
    /// helper below.
    ///
    /// `tapped` is the place whose button asked, when one did. A tap on the
    /// place the player is coming FROM gets a second line naming the way back
    /// (2026-10-22, a player: «тисну на кнопку Столиця, а йду в Маєток»). The
    /// owner picked the hint over making that button turn the trip around, so
    /// the tap still changes nothing; Explore passes nil and gets no hint.
    private func renderTravelInProgress(context: Context, trip: TravelState,
                                        tapped: TravelDestination? = nil) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        // A caroler at the host's window (2026-12-06) is on no road: its row
        // runs to 12:00, so a countdown would read hours. The card's own line.
        if trip.carolLeg == "window", let carolId = trip.carolId,
           let carol = try await EventCarol.find(carolId, on: context.db),
           let event = EventCatalog.find(carol.eventId) {
            let host = try await User.find(carol.$host.id, on: context.db)
            let text = "🎶 " + lingo.localize(event.keys.carolAtWindow, locale: locale, interpolations: [
                "estate": TelegramHTML.escaped(host?.estateName ?? ""),
            ])
            try await Self.sendRoadCard(context: context, text: text)
            // The card with «🎶 Заколядувати» again, the old one's button taken
            // away: it may be far up the chat (the review of 2026-12-06).
            if let host {
                await CarolService.closeCard(of: context.session, bot: context.bot)
                await CarolService.sendWindowCard(carolId: carolId, host: host, event: event, to: context.session,
                                                  bot: context.bot, lingo: lingo)
            }
            return
        }
        // On the way to that window (2026-12-24): the road card's own line again,
        // with the time left — the row's destination is the capital on every leg.
        if trip.carolLeg == "out", let carolId = trip.carolId,
           let carol = try await EventCarol.find(carolId, on: context.db),
           let event = EventCatalog.find(carol.eventId) {
            let host = try await User.find(carol.$host.id, on: context.db)
            try await Self.sendRoadCard(context: context, text: "🎶 " + lingo.localize(
                event.keys.carolRoad, locale: locale, interpolations: [
                    "estate": TelegramHTML.escaped(host?.estateName ?? ""),
                    "time": TravelService.formatCountdown(max(1, trip.secondsRemaining()), lingo: lingo, locale: locale)
                ]))
            return
        }
        let destKey = trip.destination == .capital ? "travel.destination.capital" : "travel.destination.estate"
        let destLabel = lingo.localize(destKey, locale: locale)
        // 🐎 prepended in Swift — leading supplementary-plane emoji breaks
        // Lingo's `%{var}` parser. See .memory/localization.md.
        var text = "🐎 " + lingo.localize("travel.in_progress", locale: locale, interpolations: [
            "destination": destLabel,
            "remaining": TravelService.formatCountdown(trip.secondsRemaining(), lingo: lingo, locale: locale)
        ])
        if let tapped, tapped != trip.destination {
            let originKey = tapped == .capital ? "travel.destination.capital" : "travel.destination.estate"
            // The button's own label, passed in rather than typed into the
            // template: the hint names the key on the keyboard under it, and
            // ↩️ is two UTF-16 units, which Lingo's `%{}` parser trips on.
            text += "\n" + lingo.localize("travel.turn_back_hint", locale: locale, interpolations: [
                "destination": lingo.localize(originKey, locale: locale),
                "button": Commands.turnBack.button(for: context.session, lingo).text
            ])
        }
        text += try await Self.hiredRoadLine(context: context)
        try await Self.sendRoadCard(context: context, text: text)
    }

    /// The line the player gets for turning around: where they are headed now
    /// and how long it takes — on a fresh road card, which replaces the last.
    public static func showTurnedBack(context: Context, trip: TravelState) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let destKey = trip.destination == .capital ? "travel.destination.capital" : "travel.destination.estate"
        // ↩️ prepended in Swift — Lingo drops every `%{var}` that follows a
        // multi-UTF-16 character in the template, and the variation selector
        // makes this one two units. See .memory/localization.md.
        let text = "↩️ " + lingo.localize("travel.turned_back", locale: locale, interpolations: [
            "destination": lingo.localize(destKey, locale: locale),
            "remaining": TravelService.formatCountdown(trip.secondsRemaining(), lingo: lingo, locale: locale)
        ]) + (try await hiredRoadLine(context: context))
        try await sendRoadCard(context: context, text: text)
    }

    /// Convenience for other controllers (Main, Estate, Exploration) to
    /// emit the same countdown banner without re-implementing the lookup.
    /// `tapped`: the place whose button asked — see `renderTravelInProgress`.
    public static func showTravelInProgress(context: Context, trip: TravelState,
                                            tapped: TravelDestination? = nil) async throws {
        try await Controllers.capitalController.renderTravelInProgress(context: context, trip: trip, tapped: tapped)
    }

    /// `gendered` routes through the feminitive helper — set it only for keys
    /// that have `.m/.f` variants in `uk.json` (e.g. the "намісник" expedition
    /// block); the no-HP / no-vigor reasons are gender-neutral.
    private func postCannotStart(context: Context, key: String, gendered: Bool = false) async throws {
        let locale = context.session.locale
        let text = gendered
            ? context.lingo.localize(key, gender: context.session.gender, locale: locale)
            : context.lingo.localize(key, locale: locale)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: nil)
    }

    // MARK: - Trader (Phase 6.1 — two-step UX)
    //
    // Entry screen is the "menu" — atmospheric intro, silver balance, two
    // buttons [💰 Buy] / [💸 Sell]. Each section is its own list view
    // edited in-place over the menu, with a [🔙 Back] returning to the
    // menu. Buy list shows every catalog listing; Sell list filters to
    // items the player has at least one packet of (less clutter, no
    // dead taps).
    //
    // Refresh policy: a buy refreshes the buy list (silver balance updates,
    // rows are static); a sell refreshes the sell list (a row may
    // disappear if the player no longer has packet-worth of that item).
    // Status banners ride along via `postStatusBanner`.

    func showTrader(context: Context) async throws {
        let text = renderTraderMenuBody(session: context.session, lingo: context.lingo)
        let keyboard = traderMenuKeyboard(lingo: context.lingo, locale: context.session.locale)
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/capital/trader.jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(keyboard),
            toUser: context.session,
            bot: context.bot
        )
    }

    // MARK: Menu (entry screen)

    private func renderTraderMenuBody(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.location.trader.title", locale: locale)
        // intro carries its own inline HTML — lore prose + an italic closing
        // quote — so the renderer mustn't wrap it again.
        let intro = lingo.localize("capital.trader.intro", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(session.silver)"
        ])
        return "<b>\(title)</b>\n\n\(intro)\n\n🪙 \(silverLabel)"
    }

    /// Every `editTo*` helper below goes through here, which goes through
    /// `editScreen` — the trader menu carries `Assets/capital/trader.jpg` when
    /// the file is there and plain text when it is not, so which field to edit
    /// is a runtime fact, not a compile-time one.
    private func editTraderScreen(messageId: Int, isPhoto: Bool, context: Context, text: String, keyboard: TGInlineKeyboardMarkup) async {
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: messageId,
            isPhoto: isPhoto,
            text: text,
            replyMarkup: keyboard,
            // The Market and the tavern carry «💬 Чат гри»; sent as text, they
            // would grow its card on a redraw.
            linkPreview: false,
            bot: context.bot
        )
    }

    private func traderMenuKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let buyLabel  = lingo.localize("capital.trader.button.buy_section",  locale: locale)
        let sellLabel = lingo.localize("capital.trader.button.sell_section", locale: locale)
        // Inline Back-to-capital insurance — if the Telegram client has
        // collapsed the persistent reply keyboard after a chain of inline
        // messages, this gives the player a guaranteed exit. Tapping it
        // calls showCapital which re-attaches the reply keyboard via
        // sendWelcome.
        let backLabel = lingo.localize("capital.button.back_to_capital", locale: locale)
        let questLabel = lingo.localize("quest.button.open", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: buyLabel,  callbackData: "trader:buylist"),
             TGInlineKeyboardButton(text: sellLabel, callbackData: "trader:selllist")],
            [TGInlineKeyboardButton(text: questLabel, callbackData: "quest:board:trader")],
            [TGInlineKeyboardButton(text: backLabel, callbackData: "capital:back")]
        ])
    }

    private func editToTraderMenu(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderTraderMenuBody(session: context.session, lingo: context.lingo)
        let keyboard = traderMenuKeyboard(lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Buy — category picker

    /// Same body as the buy-item list: title + balance. Category picker has
    /// no per-row data on the screen, only the two category buttons in the
    /// keyboard.
    private func renderBuyBody(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.trader.buy_title", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(session.silver)"
        ])
        return "<b>\(title)</b>\n\n🪙 \(silverLabel)"
    }

    /// Renders [🥩 Їжа] [🪨 Матеріали] + [🔙 До крамаря]. Mirrors the
    /// Inventory category UX so the player has the same "pick a section
    /// first" muscle memory in both screens.
    private func buyCategoryKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let foodLabel = lingo.localize("capital.trader.cat.food", locale: locale)
        let matLabel  = lingo.localize("capital.trader.cat.materials", locale: locale)
        let back      = lingo.localize("capital.trader.button.back_to_menu", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: foodLabel, callbackData: "trader:buy:food"),
             TGInlineKeyboardButton(text: matLabel,  callbackData: "trader:buy:materials")],
            [TGInlineKeyboardButton(text: back, callbackData: "trader:menu")]
        ])
    }

    private func editToBuyList(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderBuyBody(session: context.session, lingo: context.lingo)
        let keyboard = buyCategoryKeyboard(lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Buy — items in category

    private func buyItemsKeyboard(category: ItemType, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        for listing in TraderCatalog.all {
            // A row he only buys (2026-11-12: the ingot) is not on his shelf.
            guard let price = listing.buyPacketSilver,
                  let item = ItemCatalog.find(listing.itemId), item.type == category else { continue }
            let iconPrefix = item.icon.map { "\($0) " } ?? ""
            let name = lingo.localize(item.nameKey, locale: locale)
            // Single button per listing — tap opens the item's card, which
            // carries the lore and what the thing actually does before the
            // "How many?" prompt asks for money.
            let label = "\(iconPrefix)\(name) · 🪙 \(price)"
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "trader:card:\(listing.itemId)")])
        }
        let back = lingo.localize("capital.trader.button.back_to_categories", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "trader:buylist")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    private func editToBuyItems(category: ItemType, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderBuyBody(session: context.session, lingo: context.lingo)
        let keyboard = buyItemsKeyboard(category: category, lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// The card between a trader row and the purchase prompt: what the item
    /// is, what it grants, what a packet costs and what the player holds.
    /// [Buy] hands off to the existing quantity prompt unchanged.
    private func editToBuyCard(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        // A row he only buys (2026-11-12: the ingot) has no card on the buy
        // side: an old button redraws the list, as an unknown row does.
        guard let item = ItemCatalog.find(itemId),
              let listing = TraderCatalog.find(itemId),
              let buyQty = listing.buyPacketQty, let buySilver = listing.buyPacketSilver else {
            try await editToBuyList(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }

        // Every trader packet is one unit today, so the "for N" half is noise
        // unless a listing ever sells in bundles — then it says so.
        let price = buyQty > 1
            ? lingo.localize("capital.trader.card.price_packet", locale: locale, interpolations: [
                "price": "🪙 \(buySilver)", "qty": "\(buyQty)"
              ])
            : lingo.localize("capital.trader.card.price", locale: locale, interpolations: [
                "price": "🪙 \(buySilver)"
              ])
        let silver = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(context.session.silver)"
        ])
        let text = ItemCard.body(item: item, lingo: lingo, locale: locale)
            + "\n\n\(price)\n🪙 \(silver)"

        // Back lands on the category the row was tapped from, not the picker:
        // the player is browsing a list and expects to return to it.
        let backSlug = item.type == .food ? "food" : "materials"
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("capital.trader.card.buy", locale: locale),
                                   callbackData: "trader:buyN:\(itemId)"),
            TGInlineKeyboardButton(text: lingo.localize("capital.trader.card.back", locale: locale),
                                   callbackData: "trader:buy:\(backSlug)")
        ]])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Sell — category picker

    /// Build the per-listing (item, in the bag, on the wagon) rows for the sell
    /// list, filtered to listings where the player has at least one full
    /// packet. Below the threshold the row would be a dead tap — better to hide
    /// it. The wagon counts while it is in town (2026-11-08).
    private func sellableListings(for user: User, on db: any Database) async throws -> [(TraderListing, Int, Int)] {
        guard user.id != nil else { return [] }
        var out: [(TraderListing, Int, Int)] = []
        for listing in TraderCatalog.all {
            let stock = try await WagonService.townStock(of: listing.itemId, for: user, on: db)
            if stock.bag + stock.wagon >= listing.sellPacketQty {
                out.append((listing, stock.bag, stock.wagon))
            }
        }
        return out
    }

    private func renderSellBody(session: User, lingo: Lingo, sellable: [(TraderListing, Int, Int)]) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.trader.sell_title", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(session.silver)"
        ])
        var body = "<b>\(title)</b>\n\n🪙 \(silverLabel)"
        if sellable.isEmpty {
            let empty = lingo.localize("capital.trader.sell_empty", locale: locale)
            body += "\n\n<i>\(empty)</i>"
        }
        return body
    }

    private func sellCategoryKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let foodLabel = lingo.localize("capital.trader.cat.food", locale: locale)
        let matLabel  = lingo.localize("capital.trader.cat.materials", locale: locale)
        let back      = lingo.localize("capital.trader.button.back_to_menu", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: foodLabel, callbackData: "trader:sell:food"),
             TGInlineKeyboardButton(text: matLabel,  callbackData: "trader:sell:materials")],
            [TGInlineKeyboardButton(text: back, callbackData: "trader:menu")]
        ])
    }

    private func editToSellList(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let sellable = try await sellableListings(for: context.session, on: context.db)
        let text = renderSellBody(session: context.session, lingo: context.lingo, sellable: sellable)
        let keyboard = sellCategoryKeyboard(lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Sell — items in category

    /// A row of a sell list, the trader's or the fortune teller's: «🌿 Чебрець ·
    /// 🎒 6 · 🪙 5». The bag quantity stands there so the player sees how much
    /// they can dump without opening the prompt; the tap opens the "How many?"
    /// question. With the wagon in town the row shows where the units lie,
    /// «🎒 4 · 🫏 100» (2026-11-08), a store holding none left out.
    func sellRowLabel(_ item: Item, bag: Int, wagon: Int, price: Int, lingo: Lingo, locale: String) -> String {
        let iconPrefix = item.icon.map { "\($0) " } ?? ""
        let name = lingo.localize(item.nameKey, locale: locale)
        let stores = wagon > 0
            ? (bag > 0 ? "🎒 \(bag) · " : "") + "\(WagonDisplay.icon) \(wagon)"
            : "🎒 \(bag)"
        return "\(iconPrefix)\(name) · \(stores) · 🪙 \(price)"
    }

    private func sellItemsKeyboard(category: ItemType, lingo: Lingo, locale: String, sellable: [(TraderListing, Int, Int)]) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        for (listing, qty, onWagon) in sellable {
            guard let item = ItemCatalog.find(listing.itemId), item.type == category else { continue }
            let label = sellRowLabel(item, bag: qty, wagon: onWagon, price: listing.sellPacketSilver, lingo: lingo, locale: locale)
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "trader:sellN:\(listing.itemId)")])
        }
        let back = lingo.localize("capital.trader.button.back_to_categories", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "trader:selllist")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    private func editToSellItems(category: ItemType, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let sellable = try await sellableListings(for: context.session, on: context.db)
        let text = renderSellBody(session: context.session, lingo: context.lingo, sellable: sellable)
        let keyboard = sellItemsKeyboard(category: category, lingo: context.lingo, locale: context.session.locale, sellable: sellable)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: - Master (Phase 6.5) — armor shop / repair / enchant

    func showMaster(context: Context) async throws {
        let text = renderMasterMenuBody(session: context.session, lingo: context.lingo)
        let lesson = try await WeaponUpgradeService.lessonAvailable(for: context.session, on: context.db)
        let lessonReady = lesson ? try await ReadyChecks.lesson(context.session, on: context.db) : false
        let smeltReady = try await ReadyChecks.smelt(context.session, on: context.db)
        let smeltLesson = try await MasterSmeltService.lessonAvailable(for: context.session, on: context.db)
        let smeltLessonReady = smeltLesson ? try await ReadyChecks.smeltLesson(context.session, on: context.db) : false
        let keyboard = masterMenuKeyboard(lesson: lesson, lessonReady: lessonReady, smeltReady: smeltReady,
                                          smeltLesson: smeltLesson, smeltLessonReady: smeltLessonReady,
                                          lingo: context.lingo, locale: context.session.locale)
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/capital/master.jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(keyboard),
            toUser: context.session,
            bot: context.bot
        )
    }

    private func renderMasterMenuBody(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.location.master.title", locale: locale)
        let body  = lingo.localize("capital.location.master.body", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: ["silver": "\(session.silver)"])
        return "<b>\(title)</b>\n\n\(body)\n\n🪙 \(silverLabel)"
    }

    /// `lesson` adds the weapon lesson's button — only while the class weapon
    /// is tier 1 and its second rung is open (`WeaponUpgradeService.
    /// lessonAvailable`). Locked buttons are absent in this game, so a player
    /// below the gate sees no button; the King's decree tells them when.
    /// The smelt (2026-12-23) stands for everyone, with no gate; `smeltLesson`
    /// is there from the workshop on, until it is taken.
    private func masterMenuKeyboard(lesson: Bool, lessonReady: Bool, smeltReady: Bool, smeltLesson: Bool,
                                    smeltLessonReady: Bool, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let buy     = lingo.localize("capital.master.button.buy",     locale: locale)
        let repair  = lingo.localize("capital.master.button.repair",  locale: locale)
        let enchant = lingo.localize("capital.master.button.enchant", locale: locale)
        let back    = lingo.localize("capital.button.back_to_capital", locale: locale)
        let quest   = lingo.localize("quest.button.open", locale: locale)
        var rows: [[TGInlineKeyboardButton]] = [
            [TGInlineKeyboardButton(text: buy,     callbackData: "master:buylist")],
            [TGInlineKeyboardButton(text: repair,  callbackData: "master:repairlist"),
             TGInlineKeyboardButton(text: enchant, callbackData: "master:enchantlist")],
            [TGInlineKeyboardButton(text: ReadyMark.label(lingo.localize("capital.master.button.smelt", locale: locale), ready: smeltReady),
                                    callbackData: "master:smelt")]
        ]
        if lesson {
            let label = ReadyMark.label(lingo.localize("capital.master.button.lesson", locale: locale), ready: lessonReady)
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "master:lesson")])
        }
        if smeltLesson {
            let label = ReadyMark.label(lingo.localize("capital.master.button.smelt_lesson", locale: locale), ready: smeltLessonReady)
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "master:learnsmelt")])
        }
        rows.append([TGInlineKeyboardButton(text: quest, callbackData: "quest:board:master")])
        rows.append([TGInlineKeyboardButton(text: back,  callbackData: "capital:back")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    func editToMasterMenu(messageId: Int, isPhoto: Bool, context: Context) async {
        let text = renderMasterMenuBody(session: context.session, lingo: context.lingo)
        // Best-effort, like every edit here: a failed lookup only hides the
        // lesson's button, and the menu still draws.
        let lesson = (try? await WeaponUpgradeService.lessonAvailable(for: context.session, on: context.db)) ?? false
        let lessonReady = lesson ? ((try? await ReadyChecks.lesson(context.session, on: context.db)) ?? false) : false
        let smeltReady = (try? await ReadyChecks.smelt(context.session, on: context.db)) ?? false
        let smeltLesson = (try? await MasterSmeltService.lessonAvailable(for: context.session, on: context.db)) ?? false
        let smeltLessonReady = smeltLesson ? ((try? await ReadyChecks.smeltLesson(context.session, on: context.db)) ?? false) : false
        let keyboard = masterMenuKeyboard(lesson: lesson, lessonReady: lessonReady, smeltReady: smeltReady,
                                          smeltLesson: smeltLesson, smeltLessonReady: smeltLessonReady,
                                          lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Weapon lesson (2026-10-04, `spec-items.md` §9.4)

    /// One of the three class versions of a lesson line — `part` is `intro` or
    /// `done` — following `capital.master.repair.weapon.*`.
    private static func lessonKey(_ part: String, for user: User) -> String {
        switch CharacterClass(rawValue: user.characterClass ?? "") {
        case .archer:       return "capital.master.lesson.\(part).archer"
        case .mage:         return "capital.master.lesson.\(part).mage"
        case .warrior, nil: return "capital.master.lesson.\(part).warrior"
        }
    }

    /// The lesson card: the Master's opening line, the first reforge's preview
    /// in the workshop's own words (`GearStatLines`), and its price — the
    /// rung's materials counted from the bag, since the capital has no
    /// warehouse, plus the fee, each a `RequirementLine`. Under the buttons,
    /// its «📌» for the journal (2026-10-10).
    private func editToMasterLesson(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        guard user.id != nil,
              try await WeaponUpgradeService.lessonAvailable(for: user, on: context.db),
              let weapon = try await WeaponUpgradeService.equippedWeapon(for: user, on: context.db),
              let item = ItemCatalog.find(weapon.itemId),
              let current = WeaponUpgradeCatalog.step(for: weapon.itemId, tier: 1),
              let next = WeaponUpgradeCatalog.step(for: weapon.itemId, tier: 2) else {
            // A stale card: the lesson was taken, or the weapon is not worn.
            await editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let icon = item.icon.map { "\($0) " } ?? ""
        let from = lingo.localize(ItemDisplay.nameKey(for: item, tier: 1), locale: locale)
        let to   = lingo.localize(ItemDisplay.nameKey(for: item, tier: 2), locale: locale)
        var lines = [
            "<b>" + lingo.localize("capital.master.lesson.title", locale: locale) + "</b>",
            "",
            lingo.localize(Self.lessonKey("intro", for: user), locale: locale),
            "",
            "\(icon)<b>\(from)</b> → <b>\(to)</b>"
        ]
        lines += GearStatLines.deltas(from: current.stats, to: next.stats, lingo: lingo, locale: locale,
                                      prefix: RequirementLine.blockIndent)
        lines.append("")
        lines.append("<b>" + lingo.localize("capital.master.lesson.price", locale: locale) + "</b>")
        for input in next.inputs {
            // The bag and the hired wagon in town (2026-11-08) — what the lesson draws from.
            let have = try await WagonService.townTotal(of: input.itemId, for: user, on: context.db)
            lines.append(RequirementLine.item(input.itemId, have: have, need: input.quantity, lingo: lingo, locale: locale))
        }
        lines.append(RequirementLine.silver(have: user.silver, need: MasterCatalog.weaponLessonSilver,
                                            lingo: lingo, locale: locale))
        let pinned = try await RecipeNoteService.isPinned(.lesson(weapon: weapon.itemId), for: user, on: context.db)
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: lingo.localize("weapon.upgrade.button.confirm", locale: locale),
                                    callbackData: "master:lessonok"),
             TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale),
                                    callbackData: "master:menu")],
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "master:pin:lesson", lingo: lingo, locale: locale)
        ])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context,
                               text: lines.joined(separator: "\n"), keyboard: keyboard)
    }

    /// What the `[🔨 Перекувати]` tap ends in. A refusal is a modal and leaves
    /// the card standing; a stale card goes back to the menu, which no longer
    /// offers the lesson. On success: the banner, then the Master speaking with
    /// what was learned under it — its own message, as the innkeeper's lessons
    /// are, because `postStatusBanner` deletes the previous banner and an NPC
    /// speaking is not a status line.
    private func finishMasterLesson(_ result: WeaponUpgradeService.UpgradeResult, query: TGCallbackQuery,
                                    messageId: Int, isPhoto: Bool, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        func alert(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        switch result {
        case .success(let newTier, let itemId):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let item = ItemCatalog.find(itemId)
            let name = item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: newTier), locale: locale) } ?? itemId
            await postStatusBanner("✅ " + lingo.localize("weapon.upgrade.banner.success", locale: locale, interpolations: [
                "icon": item?.icon ?? "", "name": name, "tier": "\(newTier)"
            ]), context: context)
            let speech = lingo.localize(Self.lessonKey("done", for: context.session), locale: locale)
            // Both emoji stay out of the templates: Lingo counts a placeholder's
            // offset in Characters but finds it in UTF-16, so an emoji ahead of
            // `%{…}` shifts it (`.memory/localization.md`). 🔨 is prepended here,
            // and 🛠 arrives inside the `workshop` value, which is replaced by
            // plain string matching and is safe.
            let workshop = lingo.localize("capital.master.lesson.workshop", locale: locale)
            let learned: String
            if let next = WeaponUpgradeCatalog.requiredLevel(for: itemId, tier: newTier + 1),
               next > context.session.level {
                learned = "🔨 " + lingo.localize("capital.master.lesson.learned", locale: locale,
                                                interpolations: ["workshop": workshop, "level": "\(next)"])
            } else {
                learned = "🔨 " + lingo.localize("capital.master.lesson.learned_open", locale: locale,
                                                interpolations: ["workshop": workshop])
            }
            _ = try? await context.bot.sendMessage(session: context.session, text: speech + "\n\n" + learned,
                                                   parseMode: .html)
            await editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
        case .missingMaterials(let shortages):
            await alert(RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale))
        case .notEnoughSilver(let have, let need):
            await alert(lingo.localize("capital.trader.not_enough_silver", locale: locale,
                                       interpolations: ["have": "\(have)", "need": "\(need)"]))
        case .levelTooLow(let required, let current):
            await alert("🔒 " + lingo.localize("weapon.upgrade.level_too_low", locale: locale, interpolations: [
                "required": "\(required)", "current": "\(current)"
            ]))
        case .noWeaponEquipped:
            await alert(lingo.localize("weapon.upgrade.no_weapon", locale: locale))
        case .maxTierReached, .alreadyLearned, .notLearned, .stale:
            // `.stale` is the workshop's; the lesson's own guard is the tier.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    /// Localized "icon name" for an item (armor isn't tiered, so the base
    /// name key is fine).
    /// Icon + display name. `tier` matters only for the three upgradable
    /// weapons, where the name IS the tier ("Wooden Staff" → "Archmage's
    /// Staff"); everything else ignores it. Pass the row's tier whenever the
    /// label describes a specific inventory row rather than a shop listing —
    /// the Master's repair screen showed a tier-5 weapon under its tier-1 name
    /// while the inventory and the profile showed the real one.
    ///
    /// Not private: the journal's enchant note names its piece through this,
    /// as the enchant card does (`RecipeNoteDisplay`).
    func itemLabel(_ itemId: String, tier: Int = 1, lingo: Lingo, locale: String) -> String {
        guard let item = ItemCatalog.find(itemId) else { return itemId }
        // `item.icon` is optional — unwrap it, never interpolate the Optional
        // directly (that leaks "Optional(...)" into player-facing text).
        let iconPrefix = item.icon.map { "\($0) " } ?? ""
        return "\(iconPrefix)\(lingo.localize(ItemDisplay.nameKey(for: item, tier: tier), locale: locale))"
    }

    /// All owned rows whose item sits in one of `slots` — equipped or in the
    /// bag alike — sorted stably so a piece coming off doesn't reshuffle a
    /// screen the player is looking at.
    private func ownedRows(inSlots slots: Set<String>, for user: User, on db: any Database) async throws -> [InventoryEntry] {
        guard let userId = user.id else { return [] }
        let rows = try await InventoryEntry.query(on: db).filter(\.$user.$id, .equal, userId).all()
        return rows.filter {
            guard let slot = ItemCatalog.find($0.itemId)?.slot else { return false }
            return slots.contains(slot.rawValue)
        }.sorted { ($0.itemId, $0.id?.uuidString ?? "") < ($1.itemId, $1.id?.uuidString ?? "") }
    }

    /// All owned armor rows (equipped or in the bag), sorted by slot.
    private func ownedArmorRows(for user: User, on db: any Database) async throws -> [InventoryEntry] {
        try await ownedRows(inSlots: GearConditionService.armorSlots, for: user, on: db)
    }

    /// True when the row's item occupies an armor slot (the four worn pieces),
    /// as opposed to the main-hand weapon — the two differ in label and in what
    /// 0 durability costs, so the repair screen asks per row.
    private func isArmorRow(_ row: InventoryEntry) -> Bool {
        guard let slot = ItemCatalog.find(row.itemId)?.slot else { return false }
        return GearConditionService.armorSlots.contains(slot.rawValue)
    }

    // MARK: Buy

    private func sectionBody(_ titleKey: String, hintKey: String, session: User, lingo: Lingo, hintInterpolations: [String: String] = [:]) -> String {
        let locale = session.locale
        let title = lingo.localize(titleKey, locale: locale)
        let hint  = lingo.localize(hintKey, locale: locale, interpolations: hintInterpolations)
        let silver = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: ["silver": "\(session.silver)"])
        return "<b>\(title)</b>\n\n\(hint)\n\n🪙 \(silver)"
    }

    private func editToMasterBuy(messageId: Int, isPhoto: Bool, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        let text = sectionBody("capital.master.buy.title", hintKey: "capital.master.buy.hint", session: context.session, lingo: lingo)
        var rows: [[TGInlineKeyboardButton]] = MasterCatalog.armorForSale.map { listing in
            // Buy list keeps the price on the button (helps compare pieces);
            // the confirm prompt still restates it before purchase.
            let label = "\(itemLabel(listing.itemId, lingo: lingo, locale: locale)) · 🪙 \(listing.priceSilver)"
            return [TGInlineKeyboardButton(text: label, callbackData: "master:buy:\(listing.itemId)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale), callbackData: "master:menu")])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Repair

    /// Class-specific repair-button label for the weapon (sword/bow/staff each
    /// get a fitting verb). Unknown/nil class falls back to the warrior label.
    private static func weaponRepairLabelKey(for user: User) -> String {
        switch CharacterClass(rawValue: user.characterClass ?? "") {
        case .archer: return "capital.master.repair.weapon.archer"
        case .mage:   return "capital.master.repair.weapon.mage"
        case .warrior, nil: return "capital.master.repair.weapon.warrior"
        }
    }

    /// The Master repairs a ROW, not a loadout. `MasterService.repair` never
    /// asked for the piece to be equipped, but this screen used to look the
    /// weapon up by its slot while listing armor from the whole bag — so a bow
    /// taken off vanished from the list with nothing said, while the armor
    /// beside it stayed (reported 2026-09-15). One query over `durableSlots`
    /// now, and the two kinds differ only in their label.
    private func editToMasterRepair(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let durable = try await ownedRows(inSlots: GearConditionService.durableSlots,
                                          for: context.session, on: context.db)
        let needRepair = durable.filter { $0.durability < $0.maxDurability }
        let hintKey = needRepair.isEmpty ? "capital.master.repair.empty" : "capital.master.repair.hint"
        let text = sectionBody("capital.master.repair.title", hintKey: hintKey, session: context.session, lingo: lingo)
        // Cost is shown on the confirm prompt, so the list buttons stay clean:
        // item name + current durability only. Armor first, then weapons.
        let ordered = needRepair.filter(isArmorRow) + needRepair.filter { !isArmorRow($0) }
        var rows: [[TGInlineKeyboardButton]] = ordered.compactMap { row -> [TGInlineKeyboardButton]? in
            guard let id = row.id else { return nil }
            // The class-flavoured verb ("restring the bow") addresses the weapon
            // in hand; a spare lying in the bag is named instead.
            let name = (!isArmorRow(row) && row.equippedSlot == EquipmentSlot.mainHand.rawValue)
                ? lingo.localize(Self.weaponRepairLabelKey(for: context.session), locale: locale)
                : itemLabel(row.itemId, tier: row.tier, lingo: lingo, locale: locale)
            let label = "\(name) · \(row.durability)/\(row.maxDurability)"
            return [TGInlineKeyboardButton(text: label, callbackData: "master:repair:\(id.uuidString)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale), callbackData: "master:menu")])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Enchant
    //
    // The enchant is the armour's ladder since 2026-10-06 (`spec-items.md`
    // §11): a level budgets the piece at an item level, and its price is its
    // only gate. The three per-class "focus" lines and the «+N% до кожного стата»
    // phrase went with the percentage they described — the card and the banner
    // print the piece's own numbers instead.

    private func editToMasterEnchant(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let armor = try await ownedArmorRows(for: context.session, on: context.db)
        let enchantable = armor.filter { $0.enchantLevel < MasterCatalog.enchantCap }
        let hintKey = enchantable.isEmpty ? "capital.master.enchant.empty" : "capital.master.enchant.hint"
        let text = sectionBody("capital.master.enchant.title", hintKey: hintKey, session: context.session, lingo: lingo,
                               hintInterpolations: ["cap": "\(MasterCatalog.enchantCap)"])
        var rows: [[TGInlineKeyboardButton]] = []
        var held: [String: Int] = [:]   // Read once per material, what his card counts.
        for row in enchantable {
            guard let id = row.id, let step = MasterCatalog.enchantStep(currentLevel: row.enchantLevel) else { continue }
            if held[step.materialId] == nil {
                held[step.materialId] = try await WagonService.townTotal(of: step.materialId, for: context.session, on: context.db)
            }
            let ready = context.session.silver >= step.silver && held[step.materialId, default: 0] >= step.materialQty
            // Cost is shown on the confirm prompt — the list shows the piece, its
            // wear as the bag names it (2026-12-08: two copies at one level were
            // the same button, and a broken spare looked whole) and the step.
            let label = "\(itemLabel(row.itemId, tier: row.tier, lingo: lingo, locale: locale))"
                + " \(row.durability)/\(row.maxDurability) · +\(row.enchantLevel)→+\(step.level)"
            rows.append([TGInlineKeyboardButton(text: ReadyMark.label(label, ready: ready), callbackData: "master:enchant:\(id.uuidString)")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale), callbackData: "master:menu")])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Confirm (guard against accidental taps)

    private func ownedRow(_ entryId: UUID, for user: User, on db: any Database) async throws -> InventoryEntry? {
        guard let userId = user.id else { return nil }
        return try await InventoryEntry.query(on: db)
            .filter(\.$user.$id, .equal, userId).filter(\.$id, .equal, entryId).first()
    }

    private func masterConfirmKeyboard(yes: String, no: String, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("capital.master.confirm.yes", locale: locale), callbackData: yes),
            TGInlineKeyboardButton(text: lingo.localize("capital.master.confirm.no", locale: locale), callbackData: no)
        ]])
    }

    private func editToMasterConfirmBuy(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        guard let price = MasterCatalog.buyPrice(for: itemId) else {
            await editToMasterBuy(messageId: messageId, isPhoto: isPhoto, context: context); return
        }
        // Lead with what the piece is and what it grants — four armour pieces
        // that differ mainly in slot and stat spread cannot be told apart from
        // a name and a price.
        var head = ""
        if let item = ItemCatalog.find(itemId) {
            head = ItemCard.body(item: item, lingo: lingo, locale: locale)
            if let slot = ItemCard.slotLine(item: item, lingo: lingo, locale: locale) {
                head += "\n\(slot)"
            }
            head += "\n\n"
        }
        // What the player holds under the price (2026-10-11, a players'
        // proposal): the question replaces the list's caption, and with it the
        // balance line the list carried.
        let text = head + lingo.localize("capital.master.confirm.buy", locale: locale, interpolations: [
            "item": itemLabel(itemId, lingo: lingo, locale: locale), "cost": "🪙 \(price)"
        ]) + "\n\n" + RequirementLine.silver(have: context.session.silver, need: price, lingo: lingo, locale: locale)
        // The yes names the balance the question shows (2026-12-05): a double
        // tap bought a second piece.
        let kb = masterConfirmKeyboard(yes: "master:buyok:\(itemId):\(context.session.silver)", no: "master:buylist",
                                       lingo: lingo, locale: locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: kb)
    }

    private func editToMasterConfirmRepair(entryId: UUID, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let row = try await ownedRow(entryId, for: context.session, on: context.db), row.durability < row.maxDurability else {
            try await editToMasterRepair(messageId: messageId, isPhoto: isPhoto, context: context); return
        }
        let missing = row.maxDurability - row.durability
        let isWeapon = ItemCatalog.find(row.itemId)?.slot.map { GearConditionService.weaponSlots.contains($0.rawValue) } == true
        let cost = isWeapon ? MasterCatalog.weaponRepairCost(missing: missing) : MasterCatalog.repairCost(itemId: row.itemId, missing: missing)
        let text = lingo.localize("capital.master.confirm.repair", locale: locale, interpolations: [
            "item": itemLabel(row.itemId, tier: row.tier, lingo: lingo, locale: locale),
            "cur": "\(row.durability)", "max": "\(row.maxDurability)", "cost": "🪙 \(cost)"
        ]) + "\n\n" + RequirementLine.silver(have: context.session.silver, need: cost, lingo: lingo, locale: locale)
        let kb = masterConfirmKeyboard(yes: "master:repairok:\(entryId.uuidString)", no: "master:repairlist", lingo: lingo, locale: locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: kb)
    }

    /// The enchant card: the piece, the level, what the level makes of it, and
    /// what it asks for against what the player holds — the mockup the owner
    /// picked on 2026-10-06, less its player-level line, which went with the
    /// gates the same day.
    ///
    /// The stat lines are the weapon reforge's own sentence (`GearStatLines`):
    /// one ladder, one way of showing a rung. The material is counted in the
    /// BAG, as `MasterService.enchant` draws it.
    ///
    /// Until 2026-10-05 this asked «Бажаєте покращити … за 🪙 220 + 15🟫?» and
    /// said nothing of what the player had, and until 2026-10-06 nothing of
    /// what the level gave — which is how thirteen levels out of twenty could
    /// change no number without one screen saying so.
    private func editToMasterConfirmEnchant(entryId: UUID, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard context.session.id != nil,
              let row = try await ownedRow(entryId, for: context.session, on: context.db),
              let step = MasterCatalog.enchantStep(currentLevel: row.enchantLevel) else {
            try await editToMasterEnchant(messageId: messageId, isPhoto: isPhoto, context: context); return
        }
        // The bag and the hired wagon in town (2026-11-08) — what the enchant draws from.
        let inBag = try await WagonService.townTotal(of: step.materialId, for: context.session, on: context.db)
        let from = EquipmentService.stats(ofItem: row.itemId, tier: row.tier, enchantLevel: row.enchantLevel)
        let to   = EquipmentService.stats(ofItem: row.itemId, tier: row.tier, enchantLevel: step.level)
        var lines = [
            "<b>" + lingo.localize("capital.master.enchant.title", locale: locale) + "</b>",
            "",
            "\(itemLabel(row.itemId, tier: row.tier, lingo: lingo, locale: locale)) +\(row.enchantLevel) → +\(step.level)"
        ]
        // A broken piece may be enchanted — the level stays on it — but it grants
        // none of the numbers below until it is mended, so the card says so in
        // the bag's own words (2026-12-08, the owner's pick over a refusal).
        if EquipmentService.isBroken(row) {
            lines.append(lingo.localize("inventory.detail.broken", locale: locale))
        }
        lines += GearStatLines.deltas(from: from, to: to, lingo: lingo, locale: locale,
                                      prefix: RequirementLine.blockIndent)
        lines.append(RequirementLine.silver(have: context.session.silver, need: step.silver,
                                            lingo: lingo, locale: locale))
        lines.append(RequirementLine.item(step.materialId, have: inBag, need: step.materialQty, lingo: lingo, locale: locale))
        // The journal's «📌» under the question — keyed by the piece and the
        // level, not this row, so a warehouse trip does not lose it.
        let pinned = try await RecipeNoteService.isPinned(.enchant(row.itemId, toLevel: step.level), for: context.session, on: context.db)
        let confirm = masterConfirmKeyboard(yes: "master:enchantok:\(entryId.uuidString):\(row.enchantLevel)", no: "master:enchantlist", lingo: lingo, locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: confirm.inlineKeyboard + [
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "master:pin:enchant:\(entryId.uuidString)", lingo: lingo, locale: locale)
        ])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context,
                               text: lines.joined(separator: "\n"), keyboard: kb)
    }

    // MARK: Result banners

    private func postMasterResultBanner(forBuy result: MasterService.BuyResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .success(let itemId, let price):
            let name = itemLabel(itemId, lingo: lingo, locale: locale)
            let text = lingo.localize("capital.master.bought", locale: locale, interpolations: ["item": name, "silver": "🪙 \(price)"])
            await postStatusBanner("✅ \(text)", context: context)
        case .notEnoughSilver(let have, let need):
            let text = lingo.localize("capital.trader.not_enough_silver", locale: locale, interpolations: ["have": "\(have)", "need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        case .inventoryFull(let free):
            // «вільно 1 місце / 3 місця / 5 місць» — the form follows the number (2026-11-04).
            let text = lingo.localize("capital.trader.bag_full", count: free, locale: locale,
                                      interpolations: ["free": "\(free)", "need": "1"])
            await postStatusBanner("❌ \(text)", context: context)
        case .unknownItem, .stale:
            // A stale yes: the first tap's banner already stands.
            break
        }
    }

    private func postMasterResultBanner(forRepair result: MasterService.RepairResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .success(let itemId, let tier, let cost, let newMax):
            let name = itemLabel(itemId, tier: tier, lingo: lingo, locale: locale)
            let text = lingo.localize("capital.master.repaired", locale: locale, interpolations: ["item": name, "silver": "🪙 \(cost)", "cur": "\(newMax)", "max": "\(newMax)"])
            await postStatusBanner("✅ \(text)", context: context)
        case .notEnoughSilver(let have, let need):
            let text = lingo.localize("capital.trader.not_enough_silver", locale: locale, interpolations: ["have": "\(have)", "need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        case .alreadyFull, .notArmor:
            break
        }
    }

    /// What the enchant card's [✅ Так] ends in — the lesson's shape
    /// (`finishMasterLesson`): a refusal is a modal and leaves the card
    /// standing, so the player sees the line that refused them; success posts
    /// the banner and returns to the list. A stale card (the piece gone, or
    /// already at the cap) goes back to the list too.
    private func finishMasterEnchant(_ result: MasterService.EnchantResult, query: TGCallbackQuery,
                                     messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        func alert(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        switch result {
        case .success(let itemId, let newLevel, let before, let after):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let name = itemLabel(itemId, lingo: lingo, locale: locale)
            // What the level added, in the piece's own numbers. Never empty:
            // the validator refuses a level that changes nothing on any armour
            // (`master.enchant_level_changes_nothing`).
            let bonus = GearStatLines.gains(from: before, to: after, lingo: lingo, locale: locale)
            let text = lingo.localize("capital.master.enchanted", locale: locale, interpolations: ["item": name, "level": "\(newLevel)", "bonus": bonus])
            await postStatusBanner("✅ \(text)", context: context)
            try await editToMasterEnchant(messageId: messageId, isPhoto: isPhoto, context: context)
        case .missingMaterials(let itemId, let have, let need):
            await alert(RequirementLine.shortageModal(
                [CraftingService.Shortage(itemId: itemId, need: need, have: have)], lingo: lingo, locale: locale))
        case .notEnoughSilver(let have, let need):
            await alert(lingo.localize("capital.trader.not_enough_silver", locale: locale,
                                       interpolations: ["have": "\(have)", "need": "\(need)"]))
        case .maxLevel:
            await alert(lingo.localize("capital.master.max_level", locale: locale))
            try await editToMasterEnchant(messageId: messageId, isPhoto: isPhoto, context: context)
        case .notArmor, .stale:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await editToMasterEnchant(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: - Daily quests (Phase 9.2)
    //
    // Each of the four quest-giving NPCs carries a [📜 Замовлення] button on
    // its menu. The board is a single screen — one job, its progress, its
    // reward — edited in place over the NPC's own message, same as every other
    // sub-screen here. There's no picking and no journal: the system assigns
    // one job per NPC per game day (see `QuestCatalog.daily`).
    //
    // One action button, whose meaning depends on the objective: deliver jobs
    // show [✅ Здати] once the bag holds enough (turn-in consumes the items and
    // pays out in one tap), counter jobs show [💰 Забрати] once gameplay has
    // ticked them to target. Before that there's no button at all — nothing to
    // tap, nothing to mis-tap.

    /// The board as a scroll (2026-10-03): the job's name under a quill, its
    /// words in quotes, then the SAME requirement line a royal decree uses. Its
    /// `(have/need)` is the progress: the 8-cell bar that stood under it left on
    /// 2026-11-15 (the owner: off every screen, and this was the only one).
    private func renderQuestBoardBody(status: QuestService.Status, npc: QuestNPC, session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize(npc.boardTitleKey, locale: locale)
        let questTitle = lingo.localize(status.def.titleKey, locale: locale)
        let desc = lingo.localize(status.def.descKey, locale: locale)

        var lines = ["<b>\(title)</b>", "", "🪶 <b>\(questTitle)</b>", "<i>«\(desc)»</i>", ""]
        if status.claimed {
            // Done for today — the requirement would just restate the target.
            lines.append("✅ " + lingo.localize("quest.done_today", locale: locale))
        } else if !status.accepted {
            // An offer, not a job: no requirement line, because the counter is
            // not running yet and a `(0/N)` would say it is.
            lines.append("📜 " + lingo.localize("quest.not_taken", locale: locale))
            lines.append("💰 " + lingo.localize("quest.reward.board", locale: locale, interpolations: [
                "reward": Self.rewardPhrase(status.reward, lingo: lingo, locale: locale)
            ]))
        } else {
            lines.append(Self.questRequirementLine(status, lingo: lingo, locale: locale))
            lines.append("💰 " + lingo.localize("quest.reward.board", locale: locale, interpolations: [
                "reward": Self.rewardPhrase(status.reward, lingo: lingo, locale: locale)
            ]))
            // Ready to hand in, and its Vigor would not fit: say so before the
            // tap, the way a decree's card does (`VigorRewardNotice`).
            if status.isActionable,
               let warning = VigorRewardNotice.warning(reward: status.reward.vigor, from: .job,
                                                       for: session, lingo: lingo, locale: locale) {
                lines.append(warning)
            }
            // A job from an earlier day holds today's offer back. The owner wanted
            // no "from 18.09" header — the job reads like any other — but the
            // reason there is nothing new to take has to be on the screen.
            if status.carried {
                lines.append("🔒 " + lingo.localize("quest.locked", locale: locale))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// What a taken job asks, in the decree's sentence: `❌ 8× 🔩 Шматок
    /// заліза  (3/8)` for a delivery (any mix of its items, named together),
    /// `❌ ⚔️ Переможено звірів  (2/5)` for a counter. The board and the
    /// journal both call this, so they cannot phrase one job two ways.
    static func questRequirementLine(_ status: QuestService.Status, lingo: Lingo, locale: String) -> String {
        switch status.def.objective {
        case .deliver(let itemIds, let count):
            if itemIds.count == 1 {
                return RequirementLine.item(itemIds[0], have: status.done, need: count, lingo: lingo, locale: locale)
            }
            let names = itemIds.map { id -> String in
                guard let item = ItemCatalog.find(id) else { return id }
                return (item.icon.map { "\($0) " } ?? "") + lingo.localize(item.nameKey, locale: locale)
            }
            return RequirementLine.render(label: "\(count)× " + names.joined(separator: " / "),
                                          have: status.done, need: count)
        case .counter(let counter, let target):
            return RequirementLine.render(label: lingo.localize("quest.counter." + counter.rawValue, locale: locale),
                                          have: status.done, need: target)
        }
    }

    /// "🪙 100 · 📖 40 Досвіду · 🍖 25 Снаги" — only the non-zero parts. Unit
    /// words come from Lingo (uk: Досвід / Снага) so the glossary stays in one
    /// place; the icons are the profile's (📖 Досвід since 2026-10-03, 🍖 Снага
    /// — the board's old 🍗 was the roasted meat's own icon).
    ///
    /// No recipe here, on purpose: what the innkeeper teaches is his gift at the
    /// payout, not a line on the board (owner's call, 2026-09-19). The board and
    /// the journal both call this, so neither can give the surprise away.
    static func rewardPhrase(_ reward: QuestReward, lingo: Lingo, locale: String) -> String {
        var parts: [String] = ["🪙 \(reward.silver)"]
        if reward.xp > 0 {
            parts.append("📖 \(reward.xp) " + lingo.localize("quest.reward.xp", locale: locale))
        }
        if reward.vigor > 0 {
            parts.append("🍖 \(reward.vigor) " + lingo.localize("quest.reward.vigor", locale: locale))
        }
        return parts.joined(separator: " · ")
    }

    /// "🍲 Юшка мисливця" for a recipe id — the DISH, not the recipe, because the
    /// dish is the word the player will look for on the kitchen screen. Falls
    /// back to the raw id, which can only surface if a live row outlives its
    /// content and `LiveReferenceCheck` is what stops that.
    static func dishLabel(for recipeId: String, lingo: Lingo, locale: String) -> String {
        guard let recipe = RecipeCatalog.find(recipeId),
              let item = ItemCatalog.find(recipe.output.itemId) else { return recipeId }
        let icon = item.icon.map { "\($0) " } ?? ""
        return icon + lingo.localize(item.nameKey, locale: locale)
    }

    private func questBoardKeyboard(status: QuestService.Status, npc: QuestNPC, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if !status.accepted && !status.claimed {
            rows.append([TGInlineKeyboardButton(
                text: lingo.localize("quest.button.take", locale: locale),
                callbackData: "quest:take:\(npc.rawValue)"
            )])
        }
        if status.isActionable {
            // Deliver jobs "hand in", counter jobs "collect" — same callback,
            // different word, because the player is doing a different thing.
            let labelKey: String
            if case .deliver = status.def.objective {
                labelKey = "quest.button.turn_in"
            } else {
                labelKey = "quest.button.claim"
            }
            rows.append([TGInlineKeyboardButton(
                text: lingo.localize(labelKey, locale: locale),
                callbackData: "quest:do:\(npc.rawValue)"
            )])
        }
        // Dropping is offered only once the job has outlived the day it was
        // taken on, and it only ASKS — `quest:abandon_ok:` is the one that acts.
        if status.carried {
            rows.append([TGInlineKeyboardButton(
                text: lingo.localize("quest.button.abandon", locale: locale),
                callbackData: "quest:abandon:\(npc.rawValue)"
            )])
        }
        rows.append([TGInlineKeyboardButton(
            text: lingo.localize("quest.button.back", locale: locale),
            callbackData: npc.backCallback
        )])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    private func editToQuestBoard(npc: QuestNPC, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let status = try await QuestService.status(for: context.session, npc: npc, on: context.db)
        let text = renderQuestBoardBody(status: status, npc: npc, session: context.session, lingo: context.lingo)
        let keyboard = questBoardKeyboard(status: status, npc: npc, lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// Turn in / claim, then re-render the board so it flips to its "done for
    /// today" state under the player's finger.
    private func handleQuestTake(npc: QuestNPC, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let result = try await QuestService.accept(npc: npc, for: context.session, on: context.db)
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .taken(let def):
            await postStatusBanner("📜 " + lingo.localize("quest.banner.taken", locale: locale, interpolations: [
                "quest": lingo.localize(def.titleKey, locale: locale)
            ]), context: context)
        case .alreadyTaken:
            break   // the board below already shows it as running
        case .alreadyClaimed:
            await postStatusBanner("❌ " + lingo.localize("quest.done_today", locale: locale), context: context)
        case .blockedByCarried:
            // A stale Take from before noon: the board it redraws into shows the
            // older job and why nothing new is on offer.
            await postStatusBanner("❌ " + lingo.localize("quest.blocked", locale: locale), context: context)
        }
        try await editToQuestBoard(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The question before a carried job is dropped — nothing undoes it, so the
    /// first tap only asks. Anything no longer droppable (turned in meanwhile,
    /// or already dropped) redraws the board instead of asking about nothing.
    private func showQuestAbandonConfirm(npc: QuestNPC, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let status = try await QuestService.status(for: context.session, npc: npc, on: context.db)
        guard status.carried else {
            try await editToQuestBoard(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let lingo = context.lingo, locale = context.session.locale
        // What is lost differs by shape: a counter's progress is stored on the
        // job and goes with it, while a delivery's "progress" is the bag, which
        // stays. One warning for both would scare a player off dropping a job
        // over items they would in fact keep.
        let confirmKey: String
        if case .deliver = status.def.objective {
            confirmKey = "quest.abandon.confirm.deliver"
        } else {
            confirmKey = "quest.abandon.confirm.counter"
        }
        let text = "<b>\(lingo.localize(npc.boardTitleKey, locale: locale))</b>\n\n"
            + lingo.localize(confirmKey, locale: locale, interpolations: [
                "quest": lingo.localize(status.def.titleKey, locale: locale)
            ])
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            // The yes names the job's row (2026-12-06), as `quest:do_ok:` does —
            // ≤ 61 bytes with the longest NPC.
            [TGInlineKeyboardButton(text: lingo.localize("quest.button.abandon_confirm", locale: locale),
                                    callbackData: "quest:abandon_ok:\(npc.rawValue):\(status.rowId?.uuidString ?? "")")],
            [TGInlineKeyboardButton(text: lingo.localize("quest.button.back", locale: locale),
                                    callbackData: "quest:board:\(npc.rawValue)")]
        ])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// `quest:abandon_ok:<npc>:<job row>`: drops that job only. The bare
    /// `<npc>` of questions before 2026-12-06 names no job and drops nothing.
    private func handleQuestAbandon(npc: QuestNPC, jobId: UUID?, messageId: Int, isPhoto: Bool,
                                    context: Context) async throws {
        let result: QuestService.AbandonResult
        if let jobId {
            result = try await QuestService.abandon(npc: npc, rowId: jobId, for: context.session, on: context.db)
        } else {
            result = .nothingToAbandon
        }
        if case .abandoned(let def) = result {
            let lingo = context.lingo, locale = context.session.locale
            await postStatusBanner("📜 " + lingo.localize("quest.banner.abandoned", locale: locale, interpolations: [
                "quest": lingo.localize(def.titleKey, locale: locale)
            ]), context: context)
        }
        // Either way the board is what the player should be looking at now:
        // today's offer after a drop, or whatever made the drop moot.
        try await editToQuestBoard(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The turn-in tap. When the job's Vigor would not fit it asks first — a
    /// lost reward cannot be undone, and the job waits, since a taken job never
    /// burns — and otherwise hands in at once. Anything not actionable goes
    /// straight to `handleQuestFinish`, whose refusals already explain it.
    private func handleQuestFinishTap(npc: QuestNPC, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let status = try await QuestService.status(for: context.session, npc: npc, on: context.db)
        let lingo = context.lingo, locale = context.session.locale
        guard status.isActionable,
              let question = VigorRewardNotice.question(reward: status.reward.vigor, from: .job,
                                                        for: context.session, lingo: lingo, locale: locale) else {
            try await handleQuestFinish(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let anywayKey: String
        if case .deliver = status.def.objective {
            anywayKey = "quest.button.turn_in_anyway"
        } else {
            anywayKey = "quest.button.claim_anyway"
        }
        let text = "<b>\(lingo.localize(npc.boardTitleKey, locale: locale))</b>\n\n"
            + "🪶 <b>\(lingo.localize(status.def.titleKey, locale: locale))</b>\n"
            + question
        // The answer names the job it was asked about by its row — see
        // `handleQuestFinishAnyway`. 55 bytes with the longest NPC.
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: lingo.localize(anywayKey, locale: locale),
                                    callbackData: "quest:do_ok:\(npc.rawValue):\(status.rowId?.uuidString ?? "")")],
            [TGInlineKeyboardButton(text: lingo.localize("reward.button.later", locale: locale),
                                    callbackData: "quest:board:\(npc.rawValue)")]
        ])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// The question's «hand in anyway». It turns in the job the question named
    /// and nothing else: a second tap after the first was paid, or a question
    /// left in chat history once that NPC has handed out another job, redraws
    /// the board instead — the open job asks its own question there. A matching
    /// job that is no longer finishable still goes to `handleQuestFinish`,
    /// whose refusal says why; one already paid is a double tap, and redraws.
    /// The bare `quest:do_ok:<npc>` of the questions before 2026-10-06 carries
    /// no job, so it redraws too.
    private func handleQuestFinishAnyway(npc: QuestNPC, jobId: UUID?, messageId: Int, isPhoto: Bool,
                                         context: Context) async throws {
        let status = try await QuestService.status(for: context.session, npc: npc, on: context.db)
        guard let jobId, status.rowId == jobId, !status.claimed else {
            try await editToQuestBoard(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        try await handleQuestFinish(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    private func handleQuestFinish(npc: QuestNPC, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let result = try await QuestService.finish(npc: npc, for: context.session, on: context.db)
        await postQuestResultBanner(result, context: context)
        try await editToQuestBoard(npc: npc, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    private func postQuestResultBanner(_ result: QuestService.FinishResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .paid(let def, let payout):
            let questTitle = lingo.localize(def.titleKey, locale: locale)
            var text = "✅ " + lingo.localize("quest.banner.paid", locale: locale, interpolations: [
                "quest": questTitle,
                "reward": Self.rewardPhrase(
                    QuestReward(silver: payout.silver, xp: payout.xp, vigor: payout.vigor),
                    lingo: lingo, locale: locale
                )
            ])
            // The Vigor that did not fit, named rather than dropped.
            if let lost = VigorRewardNotice.lostLine(lost: payout.vigorLost, for: context.session,
                                                     lingo: lingo, locale: locale) {
                text += "\n" + lost
            }
            await postStatusBanner(text, context: context)
            if let recipeId = payout.learnedRecipeId {
                // Its own message, not part of the banner: `postStatusBanner`
                // deletes the previous banner, and this is the NPC speaking
                // rather than a status line. Best-effort, like the level-up
                // below — this function cannot throw, and a lost bubble must not
                // cost the recipe, which is already written.
                let dish = Self.dishLabel(for: recipeId, lingo: lingo, locale: locale)
                // Per-RUNG copy, keyed off the recipe id (`recipe.x` →
                // `recipe.x.taught`), so the innkeeper can say something
                // different about every dish rather than one line with the
                // name swapped. `%{dish}` and `%{name}` are offered and may go
                // unused — the validator refuses a rung whose line is missing,
                // which is why no generic line stands in for one here to rot. A
                // nickname is letters, digits, single spaces and an apostrophe
                // inside a word (`PlayerNameRules`), so it is safe inside
                // `.html` unescaped.
                let key = "\(recipeId).taught"
                let slots: [String: Any] = ["dish": dish, "name": context.session.nickname ?? ""]
                var speech = lingo.localize(key, locale: locale, interpolations: slots)
                // These lines say «ти» (owner's call, 2026-09-19), and under «ти»
                // a past tense about the player declines by gender, so a line may
                // be split into `.m`/`.f` in uk.json. The validator counts that
                // pair as the key being present, so Lingo echoing the bare key
                // back here means "gendered", not "missing" — and the «No
                // localizations found» line Lingo prints for it is expected, at
                // most once per player per recipe, since a recipe is taught once.
                if speech == key {
                    speech = lingo.localize(key, gender: context.session.gender, locale: locale, interpolations: slots)
                }
                // What was learned and where to cook it is the SAME sentence for
                // every rung, so it is one key under the speech rather than a
                // tail each dish's copy repeats. The repeated tail put the name
                // where Ukrainian wants the accusative, and «готувати 🥘 Мʼясна
                // печеня» is what it printed; after a colon the nominative the
                // label carries is correct for all four genders.
                let learned = "📖 " + lingo.localize("quest.recipe_learned", locale: locale, interpolations: [
                    "dish": dish
                ])
                _ = try? await context.bot.sendMessage(
                    session: context.session,
                    text: speech + "\n\n" + learned,
                    parseMode: .html
                )
            }
            if let xpResult = payout.xpResult, xpResult.levelsGained > 0 {
                // A plain message, not another status banner — `postStatusBanner`
                // deletes the previous one, and this must not eat the payout —
                // and best-effort, because this function cannot throw.
                _ = try? await context.bot.sendMessage(
                    session: context.session,
                    text: LevelUpBanner.text(for: context.session, newLevel: xpResult.newLevel,
                                             growth: xpResult.growth, lingo: lingo, locale: locale),
                    parseMode: .html
                )
            }
        case .notEnough(let have, let need):
            await postStatusBanner("❌ " + lingo.localize("quest.not_enough", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ]), context: context)
        case .notComplete(let done, let need):
            await postStatusBanner("❌ " + lingo.localize("quest.not_complete", locale: locale, interpolations: [
                "done": "\(done)", "need": "\(need)"
            ]), context: context)
        case .alreadyClaimed:
            await postStatusBanner("❌ " + lingo.localize("quest.done_today", locale: locale), context: context)
        case .notTaken:
            await postStatusBanner("❌ " + lingo.localize("quest.not_taken", locale: locale), context: context)
        }
    }

    // MARK: - Trader callback dispatch

    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let message = query.message else { return false }
        guard let data = query.data else { return false }

        // Phase 6.1 bugfix: inventory drill-down stays usable while the
        // player is in the capital. `onInventory` leaves routerName at
        // "capital" so capital reply-keyboard taps keep working; the
        // tradeoff is that `inv:*` inline callbacks also land here and
        // need to be forwarded to InventoryController explicitly.
        if data.hasPrefix("inv:") {
            return try await InventoryController.onCallbackQuery(context: context)
        }

        // Arena invite buttons (`arena:acc:` / `arena:dec:`) can land here if the
        // challenged player stepped back into the capital before answering.
        // Forward them so accept/decline still resolves against the ArenaStore.
        if data.hasPrefix("arena:") {
            return try await ArenaController.onCallbackQuery(context: context)
        }

        let ctrl = Controllers.capitalController
        // The trader entry sends as photo when `Assets/capital/trader.jpg` is
        // present, otherwise as text. All subsequent edits must match — pass
        // this flag through every editTo* helper.
        let isPhoto = (message.getMessage()?.photo) != nil

        // MARK: Daily quests (Phase 9.2) — shared by all three quest NPCs.

        if data.hasPrefix("quest:board:") {
            let token = String(data.dropFirst("quest:board:".count))
            guard let npc = QuestNPC(rawValue: token) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToQuestBoard(npc: npc, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The report tap asks first when the decree's Vigor would not fit;
        // `king:report_ok:<decree>` is the one that reports regardless, and
        // `king:palace` is the question's «come back later». `king:report` is
        // an exact match — it is a prefix of `king:report_ok`.
        if data == "king:report" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.handleKingReportTap(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "king:report_ok" || data.hasPrefix("king:report_ok:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let asked = data.hasPrefix("king:report_ok:") ? String(data.dropFirst("king:report_ok:".count)) : nil
            try await ctrl.handleKingReportAnyway(decreeId: asked, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "king:palace" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToPalace(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The Treasury under the decree card (2026-10-11). Only here: a stale
        // button tapped off the capital never reaches a purchase.
        if data.hasPrefix("treasury:") {
            try await Self.onTreasuryCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto,
                                              context: context)
            return true
        }
        // The stable on Поділ (2026-11-08). Only here, like the Treasury: a
        // stale hire button tapped away from the capital never reaches a hire —
        // and `WagonService.hire` refuses off the capital on its own as well.
        // The Christmas carols at the palace (2026-12-03).
        if data.hasPrefix("carol:") {
            try await Self.onCarolCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("stable:") {
            try await Self.onStableCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto,
                                            context: context)
            return true
        }
        if data.hasPrefix("quest:take:") {
            let token = String(data.dropFirst("quest:take:".count))
            guard let npc = QuestNPC(rawValue: token) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.handleQuestTake(npc: npc, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("quest:do:") {
            let token = String(data.dropFirst("quest:do:".count))
            guard let npc = QuestNPC(rawValue: token) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.handleQuestFinishTap(npc: npc, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The turn-in regardless of Vigor that will not fit — reached only from
        // the question `quest:do:` asks, as `quest:do_ok:<npc>:<job row>`. Not
        // a prefix clash: `quest:do:` has a colon where this has an underscore.
        if data.hasPrefix("quest:do_ok:") {
            let parts = data.dropFirst("quest:do_ok:".count).split(separator: ":", maxSplits: 1).map(String.init)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard let npc = parts.first.flatMap(QuestNPC.init(rawValue:)) else { return true }
            let jobId = parts.count > 1 ? UUID(uuidString: parts[1]) : nil
            try await ctrl.handleQuestFinishAnyway(npc: npc, jobId: jobId, messageId: message.messageId,
                                                   isPhoto: isPhoto, context: context)
            return true
        }
        // Drop a carried job: the first asks, the second acts. `quest:abandon:`
        // is not a prefix of `quest:abandon_ok:` — the colon sits where the
        // underscore does — so the order of these two checks does not matter.
        if data.hasPrefix("quest:abandon:") {
            let token = String(data.dropFirst("quest:abandon:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard let npc = QuestNPC(rawValue: token) else { return true }
            try await ctrl.showQuestAbandonConfirm(npc: npc, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("quest:abandon_ok:") {
            let parts = data.dropFirst("quest:abandon_ok:".count).split(separator: ":", maxSplits: 1).map(String.init)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard let npc = parts.first.flatMap(QuestNPC.init(rawValue:)) else { return true }
            let jobId = parts.count > 1 ? UUID(uuidString: parts[1]) : nil
            try await ctrl.handleQuestAbandon(npc: npc, jobId: jobId, messageId: message.messageId, isPhoto: isPhoto,
                                              context: context)
            return true
        }

        // Trader nav — switch between Menu / Buy / Sell views in place.
        if data == "trader:menu" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTraderMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trader:buylist" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToBuyList(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trader:selllist" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToSellList(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Category-filtered item lists. Categories are limited to Food and
        // Materials — that's the full surface of what the trader handles.
        if data.hasPrefix("trader:buy:") {
            let cat = String(data.dropFirst("trader:buy:".count))
            guard let category = traderCategory(from: cat) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToBuyItems(category: category, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("trader:sell:") {
            let cat = String(data.dropFirst("trader:sell:".count))
            guard let category = traderCategory(from: cat) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToSellItems(category: category, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Trader item taps — the single item button opens the "How many?"
        // prompt directly (a lone unit on the sell side is sold at once, see
        // `sellOrAsk`). Pending state is stashed in EphemeralChatState and
        // consumed by `unmatched` on the next text update.
        if data.hasPrefix("trader:sellN:") {
            let itemId = String(data.dropFirst("trader:sellN:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.sellOrAsk(itemId: itemId, traderScreenMessageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("trader:card:") {
            let itemId = String(data.dropFirst("trader:card:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToBuyCard(itemId: itemId, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("trader:buyN:") {
            let itemId = String(data.dropFirst("trader:buyN:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.openTraderBulkPrompt(direction: .buy, itemId: itemId, traderScreenMessageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trader:cancelN" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            // The trader's screen stays as it is: nothing changed hands.
            await cancelQuestion(messageId: message.messageId, context: context)
            return true
        }
        // «💰 Продати всі (N) · 🪙 M» on the quantity question (2026-11-23).
        if data.hasPrefix("trader:sellall:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let rest = data.dropFirst("trader:sellall:".count)
            guard let split = rest.lastIndex(of: ":"), let count = Int(rest[rest.index(after: split)...]) else { return true }
            try await ctrl.handleTraderSellAll(itemId: String(rest[..<split]), count: count, buyer: .trader,
                                               promptMessageId: message.messageId, context: context)
            return true
        }

        // MARK: Tavern (Phase 6.2)

        // Tavern nav — switch between entry / Menu / Dice / Darts views.
        // From a photo host (the original tavern bubble) we edit caption
        // in place; from a text host (a result message during gambling
        // replay flow) editing back to the photo entry would lose the
        // image, so send a fresh tavern entry message instead and leave
        // the result in chat history.
        if data == "tavern:menu" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if isPhoto {
                try await ctrl.editToTavernEntry(messageId: message.messageId, isPhoto: true, context: context)
            } else {
                try await ctrl.showTavern(context: context)
            }
            return true
        }
        if data == "tavern:food" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTavernMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "tavern:dice" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTavernDice(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "tavern:darts" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTavernDarts(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        if data.hasPrefix("tavern:food:card:") {
            let itemId = String(data.dropFirst("tavern:food:card:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTavernFoodCard(itemId: itemId, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Food purchase — debit silver, deposit dish, banner + refresh.
        // `<item>:<silver>`, the balance the card showed: a mismatch — the second
        // of a double tap — and a bare `<item>` from before 2026-12-05 land on the
        // menu a purchase lands on, and pay nothing.
        if data.hasPrefix("tavern:food:buy:") {
            let parts = data.dropFirst("tavern:food:buy:".count).split(separator: ":").map(String.init)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if parts.count == 2, let seenSilver = Int(parts[1]) {
                let result = try await TavernService.buyDish(itemId: parts[0], seenSilver: seenSilver,
                                                             for: context.session, on: context.db)
                await ctrl.postTavernBuyBanner(result: result, itemId: parts[0], context: context)
            }
            try await ctrl.editToTavernMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Phase 1 — wager taken. Edit to "Ready?" screen with the [Roll]
        // + [Cancel] buttons. Silver isn't debited yet — cancel here costs
        // nothing.
        if data.hasPrefix("tavern:dice:wager:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let wagerStr = String(data.dropFirst("tavern:dice:wager:".count))
            guard let wager = Int(wagerStr) else { return true }
            try await ctrl.editToWagerConfirm(emoji: "🎲", wager: wager, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("tavern:darts:wager:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let wagerStr = String(data.dropFirst("tavern:darts:wager:".count))
            guard let wager = Int(wagerStr) else { return true }
            try await ctrl.editToWagerConfirm(emoji: "🎯", wager: wager, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Phase 2 — Roll button (initial or replay). `tavern:roll:dice:N:R`
        // / `tavern:roll:darts:N:R`, R the round count it was drawn at
        // (2026-12-05). Same callback for replay from the text result
        // message — isPhoto computed from message type selects the
        // host-refresh branch automatically.
        if data.hasPrefix("tavern:roll:dice:") || data.hasPrefix("tavern:roll:darts:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let parts = data.split(separator: ":").map(String.init)
            guard parts.count >= 4, let wager = Int(parts[3]) else { return true }
            // A button from before 2026-12-05 names no round, and so is stale.
            let seenRound = parts.count == 5 ? Int(parts[4]) : nil
            try await ctrl.runRound(emoji: parts[2] == "dice" ? "🎲" : "🎯", wager: wager, seenRound: seenRound,
                                    hostMessageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // Phase 6.4 — Fortune Teller draw + back.
        if data == "fortune:draw" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await handleFortuneDraw(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The dispel asks first, `fortune:dispel_ok:<draw>` acts. The question
        // is matched exactly, so it never swallows the answer whatever the
        // order of these checks.
        if data == "fortune:dispel" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.showFortuneDispelConfirm(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("fortune:dispel_ok:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard let token = Int(data.dropFirst("fortune:dispel_ok:".count)) else {
                await ctrl.editToFortune(messageId: message.messageId, isPhoto: isPhoto, context: context)
                return true
            }
            try await handleFortuneDispel(token: token, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "fortune:second" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await handleFortuneSecond(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "fortune:show" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.editToFortune(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The fortune teller's tinctures (2026-11-07,
        // `CapitalController+Tinctures`). Only here: a stale button tapped off
        // the capital never reaches a brew.
        if data.hasPrefix("tincture:") {
            try await Self.onTinctureCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto,
                                              context: context)
            return true
        }
        // What the fortune teller buys (2026-12-23, `CapitalController+TellerBuys`).
        if data.hasPrefix("teller:") {
            try await Self.onTellerCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto,
                                            context: context)
            return true
        }
        // Universal "back to capital" — used by fortune, trader, tavern
        // entry screens. `fortune:back` kept as alias for stale messages
        // sent before the rename.
        // MARK: Master (Phase 6.5) — buy / repair / enchant armor
        if data == "master:menu" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.editToMasterMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "master:buylist" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.editToMasterBuy(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "master:repairlist" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToMasterRepair(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "master:enchantlist" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToMasterEnchant(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The smelt (2026-12-23, `CapitalController+Smelt`): `master:smelt`, `master:smeltok:…`.
        if data.hasPrefix("master:smelt") {
            try await Self.onSmeltCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // His smelting lesson (2026-12-23): `master:learnsmelt` the card, `master:learnsmeltok` the lesson.
        if data == "master:learnsmelt" || data == "master:learnsmeltok" {
            try await Self.onSmeltLessonCallback(data, query: query, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The weapon lesson (2026-10-04): the card, then the reforge itself.
        // The confirm is answered by its result, never up front, so a refusal
        // can be a modal.
        if data == "master:lesson" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToMasterLesson(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "master:lessonok" {
            // Answered by `finishMasterLesson`, never up front (a refusal is a
            // modal), so a throw before it would leave the tap spinning — it is
            // answered on the way out, as the enchant's is.
            let result: WeaponUpgradeService.UpgradeResult
            do {
                result = try await WeaponUpgradeService.lesson(for: context.session, on: context.db)
            } catch {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                throw error
            }
            await ctrl.finishMasterLesson(result, query: query, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // The «📌» on the lesson and enchant cards (2026-10-10): pin the card to
        // the journal, then redraw it so the button turns. The card's subject is
        // read again first — a stale card (the lesson taken, the piece gone or at
        // the cap) is answered and redrawn as the screen it now belongs to.
        if data == "master:pin:lesson" {
            if (try? await WeaponUpgradeService.lessonAvailable(for: context.session, on: context.db)) == true,
               let weapon = try? await WeaponUpgradeService.equippedWeapon(for: context.session, on: context.db) {
                if try await RecipeNoteDisplay.toggle(.lesson(weapon: weapon.itemId), query: query, context: context) {
                    try await ctrl.editToMasterLesson(messageId: message.messageId, isPhoto: isPhoto, context: context)
                }
            } else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                await ctrl.editToMasterMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data.hasPrefix("master:pin:enchant:") {
            let idStr = String(data.dropFirst("master:pin:enchant:".count))
            if let id = UUID(uuidString: idStr),
               let row = try? await ctrl.ownedRow(id, for: context.session, on: context.db),
               let step = MasterCatalog.enchantStep(currentLevel: row.enchantLevel) {
                if try await RecipeNoteDisplay.toggle(.enchant(row.itemId, toLevel: step.level), query: query, context: context) {
                    try await ctrl.editToMasterConfirmEnchant(entryId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
                }
            } else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await ctrl.editToMasterEnchant(messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        // Item taps open a confirm prompt first (guard against accidental
        // taps); the `*ok:` callbacks below actually run the action.
        if data.hasPrefix("master:buy:") {
            let itemId = String(data.dropFirst("master:buy:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.editToMasterConfirmBuy(itemId: itemId, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("master:buyok:") {
            // `<item>:<silver>`: the balance the question showed. A mismatch — the
            // second of a double tap — and a bare `<item>` from before 2026-12-05
            // both land on the list a purchase lands on, and pay nothing.
            let parts = data.dropFirst("master:buyok:".count).split(separator: ":").map(String.init)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if parts.count == 2, let seenSilver = Int(parts[1]) {
                let result = try await MasterService.buy(itemId: parts[0], seenSilver: seenSilver,
                                                         for: context.session, on: context.db)
                await ctrl.postMasterResultBanner(forBuy: result, context: context)
            }
            await ctrl.editToMasterBuy(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("master:repair:") {
            let idStr = String(data.dropFirst("master:repair:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                try await ctrl.editToMasterConfirmRepair(entryId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data.hasPrefix("master:repairok:") {
            let idStr = String(data.dropFirst("master:repairok:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                let result = try await MasterService.repair(entryId: id, for: context.session, on: context.db)
                await ctrl.postMasterResultBanner(forRepair: result, context: context)
            }
            try await ctrl.editToMasterRepair(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("master:enchant:") {
            let idStr = String(data.dropFirst("master:enchant:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                try await ctrl.editToMasterConfirmEnchant(entryId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        // Not answered up front: a refusal answers with a modal, and a callback
        // can be answered only once.
        if data.hasPrefix("master:enchantok:") {
            // `<row>:<level>`: the level the question showed. A bare `<row>` is a
            // question from before 2026-11-09 and redraws the list, paying nothing.
            let parts = data.dropFirst("master:enchantok:".count).split(separator: ":").map(String.init)
            guard parts.count == 2, let id = UUID(uuidString: parts[0]), let seenLevel = Int(parts[1]) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await ctrl.editToMasterEnchant(messageId: message.messageId, isPhoto: isPhoto, context: context)
                return true
            }
            // A throw before `finishMasterEnchant` would leave the tap with no
            // answer at all — the spinning button — so it is answered on the
            // way out.
            let result: MasterService.EnchantResult
            do {
                result = try await MasterService.enchant(entryId: id, seenLevel: seenLevel, for: context.session, on: context.db)
            } catch {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                throw error
            }
            try await ctrl.finishMasterEnchant(result, query: query, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }

        // MARK: Market (Phase 6.5) — player-to-player marketplace
        if data == "market:menu" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToMarketMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "market:buyboard" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToBuyBoard(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "market:sellpicker" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToSellPicker(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "market:mylots" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToMyLots(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("market:item:") {
            let itemId = String(data.dropFirst("market:item:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToItemLots(itemId: itemId, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        // Item-lot tap opens a confirm prompt first; `buyok:` runs the purchase.
        if data.hasPrefix("market:buy:") {
            let idStr = String(data.dropFirst("market:buy:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                try await ctrl.editToBuyConfirm(lotId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data.hasPrefix("market:buyok:") {
            let idStr = String(data.dropFirst("market:buyok:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                let result = try await MarketService.buyListing(id: id, buyer: context.session, on: context.db)
                await ctrl.postMarketBuyBanner(result: result, context: context)
                await ctrl.notifySellerSold(result: result, context: context)
            }
            try await ctrl.editToBuyBoard(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("market:cancel:") {
            let idStr = String(data.dropFirst("market:cancel:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let id = UUID(uuidString: idStr) {
                let result = try await MarketService.cancelListing(id: id, seller: context.session, on: context.db)
                await ctrl.postMarketCancelBanner(result: result, context: context)
            }
            try await ctrl.editToMyLots(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("market:sell:") {
            let itemId = String(data.dropFirst("market:sell:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.openMarketSellPrompt(itemId: itemId, marketScreenMessageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "market:cancelN" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await cancelQuestion(messageId: message.messageId, context: context)
            return true
        }

        // MARK: Trade (Phase 6.5) — synchronous player-to-player exchange
        if data.hasPrefix("trade:"),
           try await onTradeCallback(data, query: query, message: message, isPhoto: isPhoto, context: context) {
            return true
        }

        if data == "capital:back" || data == "fortune:back" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.showCapital(context: context)
            return true
        }

        // Unknown callback prefixes — forward to MainController which
        // owns `journal:` (the quest journal) + `lb:` (the leaderboards behind
        // it, reachable because the capital's utility row opens the profile) +
        // `explore:` + `combat:`
        // and has a default "delete stale inline message" fallback.
        // Returning false here would trigger Router's
        // unsupportedContentType ("Unsupported content type.") response,
        // which is noise — old buttons on stale messages shouldn't shout
        // at the player.
        return try await MainController.onCallbackQuery(context: context)
    }

    private func postTraderResultBanner(forSell result: TraderService.SellResult, itemId: String, context: Context) async {
        let lingo = context.lingo
        let locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        switch result {
        case .success(_, let qty, let silver):
            // 🪙 + amount pre-built in Swift — Lingo's `%{var}` parser breaks
            // when a supplementary-plane emoji sits next to the variable
            // inside the template, leaving the literal `%{silver}` rendered.
            let text = lingo.localize("capital.trader.sold", locale: locale, interpolations: [
                "item": itemName, "qty": "\(qty)", "silver": "🪙 \(silver)"
            ])
            await postStatusBanner("✅ \(text)", context: context)
        case .notEnoughInBag(let have, let need):
            let text = lingo.localize("capital.trader.not_enough_bag", locale: locale, interpolations: [
                "item": itemName, "have": "\(have)", "need": "\(need)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
        case .unknownListing:
            // Stale catalogue / dev typo. Silent — banner would just confuse the player.
            break
        }
    }

    private func postTraderResultBanner(forBuy result: TraderService.BuyResult, itemId: String, context: Context) async {
        let lingo = context.lingo
        let locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        switch result {
        case .success(_, let qty, let silver):
            let text = lingo.localize("capital.trader.bought", locale: locale, interpolations: [
                "item": itemName, "qty": "\(qty)", "silver": "🪙 \(silver)"
            ])
            await postStatusBanner("✅ \(text)", context: context)
        case .notEnoughSilver(let have, let need):
            let text = lingo.localize("capital.trader.not_enough_silver", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
        case .inventoryFull(let free, let need):
            // The bag and the wagon were both full (2026-11-08) when the wagon
            // is in town and carries the item; the bag alone otherwise.
            let wagonInTown = (try? await WagonService.inTown(for: context.session, on: context.db)) ?? false
            let withWagon = wagonInTown && WagonService.carries(itemId)
            let text = lingo.localize(withWagon ? "capital.trader.bag_and_wagon_full" : "capital.trader.bag_full",
                                      count: free, locale: locale, interpolations: [
                "free": "\(free)", "need": "\(need)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
        case .unknownListing:
            break
        }
    }

    /// "This feeds a job you took today" — one line per colliding job, ready to
    /// append to a prompt that is about to take the items away.
    ///
    /// Selling into an accepted job is the one trade in the capital that buying
    /// back does not undo: the day rolls at 12:00, and what a hide fetches is a
    /// fraction of what the job pays. It rides prompts the player is already
    /// looking at rather than a screen of its own, so the routine "dump the
    /// loot" path costs no extra tap. The lines are `QuestWarning`'s, which the
    /// bag's item card prints too (2026-11-01).
    fileprivate func questWarningSuffix(itemId: String, context: Context) async -> String {
        await QuestWarning.lines(itemId: itemId, for: context.session, on: context.db,
                                 lingo: context.lingo, locale: context.session.locale)
            .map { "\n" + $0 }
            .joined()
    }

    // MARK: - Trader bulk-N prompt flow

    /// ONE unit of the item in the bag and no taken job waiting for it: the
    /// case where "how many?" is not asked, since its only answer is 1
    /// (2026-10-11 — a players' proposal, the owner's variant A of three). A
    /// job that needs the item keeps the question, because the question is
    /// where the job warning shows, and a sale into a job is the one trade
    /// buying back does not undo. The trader and the market both ask this.
    fileprivate func loneUnitWithoutJob(itemId: String, context: Context) async throws -> Bool {
        // The bag and, while it is in town, the wagon (2026-11-08): both places
        // that ask this take from the two.
        let stock = try await WagonService.townStock(of: itemId, for: context.session, on: context.db)
        guard stock.bag + stock.wagon == 1 else { return false }
        return await questWarningSuffix(itemId: itemId, context: context).isEmpty
    }

    /// A tap on a row of the sell list: a lone unit is sold at once
    /// (`loneUnitWithoutJob`), anything else opens the quantity prompt.
    fileprivate func sellOrAsk(itemId: String, traderScreenMessageId: Int, isPhoto: Bool, context: Context) async throws {
        guard try await loneUnitWithoutJob(itemId: itemId, context: context) else {
            try await openTraderBulkPrompt(direction: .sell, itemId: itemId, traderScreenMessageId: traderScreenMessageId, isPhoto: isPhoto, context: context)
            return
        }
        let result = try await TraderService.sell(itemId: itemId, quantity: 1, to: .trader, for: context.session, on: context.db)
        await postTraderResultBanner(forSell: result, itemId: itemId, context: context)
        let category = ItemCatalog.find(itemId)?.type ?? .material
        try await editToSellItems(category: category, messageId: traderScreenMessageId, isPhoto: isPhoto, context: context)
    }

    /// The trader's quantity question, phrased once for the prompt and for its
    /// redraw after a bad number (2026-11-04, the owner's picks). The name sits
    /// in quotes — «Скільки «Лісові ягоди» купити?» — because content stores one
    /// form of it, as the market, the exchange and the guild vault already
    /// quote theirs. Buying says how much room the bag has, «(у 🎒 вільно 30)»
    /// (the players' ask), from the same `InventoryEntry.freeSlots` as the
    /// trader's «bag full» refusal.
    fileprivate func traderPromptText(direction: EphemeralChatState.PendingTraderTransfer.Direction, buyer: TownBuyer,
                                      itemId: String, context: Context) async throws -> String {
        let lingo = context.lingo
        let locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        if let price = try await tellerPriceOfLoneUnit(direction: direction, buyer: buyer, itemId: itemId, context: context) {
            return lingo.localize("teller.ask_one", locale: locale, interpolations: ["item": itemName, "silver": "🪙 \(price)"])
        }
        guard direction == .buy else {
            return lingo.localize("capital.trader.bulkN.sell_prompt", locale: locale, interpolations: ["item": itemName])
        }
        let free = try await InventoryEntry.freeSlots(for: context.session, on: context.db)
        // With the wagon in town the purchase may land on it too (2026-11-08):
        // its free places beside the bag's, from the room the purchase checks.
        if try await WagonService.inTown(for: context.session, on: context.db), WagonService.carries(itemId) {
            let room = try await WagonService.room(for: itemId, user: context.session, wagonInTown: true, on: context.db)
            return lingo.localize("capital.trader.bulkN.buy_prompt_wagon", locale: locale, interpolations: [
                "item": itemName,
                "bag_icon": "🎒",
                "free": lingo.localize("inventory.free", locale: locale, interpolations: ["free": "\(free)"]),
                "wagon_icon": WagonDisplay.icon,
                "wagon_free": lingo.localize("inventory.free", locale: locale, interpolations: ["free": "\(room.wagonFree)"])
            ])
        }
        return lingo.localize("capital.trader.bulkN.buy_prompt", locale: locale, interpolations: [
            "item": itemName,
            // The icon rides in as a value: 🎒 written ahead of `%{free}` breaks
            // Lingo's interpolation.
            "bag_icon": "🎒",
            "free": lingo.localize("inventory.free", locale: locale, interpolations: ["free": "\(free)"])
        ])
    }

    /// What the fortune teller pays for the ONE unit the player holds — nil for
    /// more units and for the trader. A number then has one answer, so her
    /// question is a yes or no: «Продати «Сон-трава» за 🪙 20? Назад Ворожка не
    /// продає.» with «✅ Продати» (2026-12-23, the owner). Read afresh on every
    /// draw, like the count itself.
    private func tellerPriceOfLoneUnit(direction: EphemeralChatState.PendingTraderTransfer.Direction, buyer: TownBuyer,
                                       itemId: String, context: Context) async throws -> Int? {
        guard direction == .sell, buyer == .teller, let price = buyer.price(of: itemId),
              try await WagonService.townTotal(of: itemId, for: context.session, on: context.db) == 1 else { return nil }
        return price
    }

    /// Send the "Скільки X?" prompt + cancel button, stash pending state
    /// so the next text update from this user is treated as the typed
    /// quantity. Direction (sell/buy) controls both the prompt wording
    /// and which TraderService method runs on submit; `buyer` is who the units
    /// go to on the sell side — the trader, or the fortune teller, whose list
    /// (`CapitalController+TellerBuys`) asks the same question.
    func openTraderBulkPrompt(direction: EphemeralChatState.PendingTraderTransfer.Direction, buyer: TownBuyer = .trader, itemId: String, traderScreenMessageId: Int, isPhoto: Bool, context: Context) async throws {
        // An old «Купити» for a row he only buys (2026-11-12: the ingot) asks
        // nothing: the buy list is redrawn without it.
        if direction == .buy, TraderCatalog.find(itemId)?.isSold != true {
            try await editToBuyList(messageId: traderScreenMessageId, isPhoto: isPhoto, context: context)
            return
        }
        var promptText = try await traderPromptText(direction: direction, buyer: buyer, itemId: itemId, context: context)

        if direction == .sell {
            promptText += await questWarningSuffix(itemId: itemId, context: context)
        }
        let kb = try await traderPromptKeyboard(direction: direction, buyer: buyer, itemId: itemId, context: context)

        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId),
            text: widenedForButtons(promptText, .inlineKeyboardMarkup(kb)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(kb)
        ))

        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingTraderTransfer(
            telegramId: context.session.telegramId,
            transfer: EphemeralChatState.PendingTraderTransfer(
                itemId: itemId,
                direction: direction,
                buyer: buyer,
                promptMessageId: sent.messageId,
                traderScreenMessageId: traderScreenMessageId,
                isPhoto: isPhoto
            )
        )
    }

    /// The quantity question's buttons: «❌ Скасувати», and on the sell side
    /// «💰 Продати всі (12) · 🪙 36» above it (2026-11-23 — a player's ask, the
    /// owner's picks: the label, shown even when a taken job waits for the
    /// item because the warning stands right above it, the trader only). «All»
    /// is what the sale itself can take — the bag and, in town, the wagon —
    /// and the button carries that count: a tap that finds another number
    /// sells nothing and asks again (`handleTraderSellAll`).
    fileprivate func traderPromptKeyboard(direction: EphemeralChatState.PendingTraderTransfer.Direction, buyer: TownBuyer,
                                          itemId: String, context: Context) async throws -> TGInlineKeyboardMarkup {
        let lingo = context.lingo
        let locale = context.session.locale
        var rows: [[TGInlineKeyboardButton]] = []
        if try await tellerPriceOfLoneUnit(direction: direction, buyer: buyer, itemId: itemId, context: context) != nil {
            // The same callback as «Продати всі»: it carries the count, 1.
            rows.append([TGInlineKeyboardButton(text: lingo.localize("teller.button.sell_one", locale: locale),
                                                callbackData: "\(buyer.rawValue):sellall:\(itemId):1")])
        } else if direction == .sell, let price = buyer.price(of: itemId) {
            let stock = try await WagonService.townStock(of: itemId, for: context.session, on: context.db)
            let all = stock.bag + stock.wagon
            if all > 0 {
                // With the wagon's load in it the label says where the units lie,
                // «(🎒 4 · 🫏 100)», as the list row does — one tap empties the
                // wagon too (2026-11-23, asked after the build: the owner kept the
                // wagon in «all» and had the label name it). A store holding none
                // is left out. 🪙 rides in as a value: an emoji ahead of `%{}` in a
                // template breaks Lingo.
                let qty = stock.wagon > 0
                    ? (stock.bag > 0 ? "🎒 \(stock.bag) · " : "") + "\(WagonDisplay.icon) \(stock.wagon)"
                    : "\(all)"
                let label = "💰 " + lingo.localize("capital.trader.bulkN.sell_all", locale: locale, interpolations: [
                    "qty": qty, "silver": "🪙 \(all * price)"
                ])
                rows.append([TGInlineKeyboardButton(text: label, callbackData: "\(buyer.rawValue):sellall:\(itemId):\(all)")])
            }
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.trader.bulkN.cancel", locale: locale),
                                            callbackData: "\(buyer.rawValue):cancelN")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// The list a sale goes back to: the trader's category of the item, or the
    /// fortune teller's one list.
    private func editToSellList(of buyer: TownBuyer, itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        switch buyer {
        case .trader:
            try await editToSellItems(category: ItemCatalog.find(itemId)?.type ?? .material,
                                      messageId: messageId, isPhoto: isPhoto, context: context)
        case .teller:
            try await editToTellerBuys(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    /// `trader:sellall:<item>:<count>`, or the fortune teller's
    /// `teller:sellall:…` — sell everything the question counted.
    /// The count is the question's: when the stock no longer matches (a double
    /// tap, a sale elsewhere, the wagon gone home) nothing is sold — the pending
    /// question is asked again with the new number, or taken away with the list
    /// redrawn when nothing is left, and any other question is taken away. A
    /// matching count sells without the pending question too — a restart
    /// forgets that, and the bubble stays in chat — it only cannot redraw the
    /// trader's list then.
    func handleTraderSellAll(itemId: String, count: Int, buyer: TownBuyer, promptMessageId: Int, context: Context) async throws {
        let telegramId = context.session.telegramId
        let stock = try await WagonService.townStock(of: itemId, for: context.session, on: context.db)
        let all = stock.bag + stock.wagon
        let pending = await EphemeralChatState.shared.peekPendingTraderTransfer(telegramId: telegramId)
        let ours = pending.flatMap { $0.promptMessageId == promptMessageId && $0.direction == .sell ? $0 : nil }
        guard all == count, count > 0 else {
            // Nothing is sold. Only the question the trader is waiting on is
            // asked again: an older one, or one a restart forgot, could not take
            // a typed number, so it is taken away instead of redrawn (the review
            // of 2026-11-23).
            guard let ours else {
                _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: promptMessageId))
                return
            }
            if all == 0 {
                // Nothing left to sell (the wagon went home with it, say): the
                // question goes and the list is redrawn without the row.
                _ = await EphemeralChatState.shared.takePendingTraderTransfer(telegramId: telegramId)
                _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: promptMessageId))
                try await editToSellList(of: buyer, itemId: itemId, messageId: ours.traderScreenMessageId, isPhoto: ours.isPhoto, context: context)
            } else {
                let text = try await traderPromptText(direction: .sell, buyer: buyer, itemId: itemId, context: context)
                    + (await questWarningSuffix(itemId: itemId, context: context))
                let kb = try await traderPromptKeyboard(direction: .sell, buyer: buyer, itemId: itemId, context: context)
                await editScreen(chatId: .chat(telegramId), messageId: promptMessageId, isPhoto: false,
                                 text: text, replyMarkup: kb, bot: context.bot)
            }
            return
        }
        if ours != nil { _ = await EphemeralChatState.shared.takePendingTraderTransfer(telegramId: telegramId) }
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: promptMessageId))
        let result = try await TraderService.sell(itemId: itemId, quantity: count, to: buyer, for: context.session, on: context.db)
        await postTraderResultBanner(forSell: result, itemId: itemId, context: context)
        if let ours {
            try await editToSellList(of: buyer, itemId: itemId, messageId: ours.traderScreenMessageId, isPhoto: ours.isPhoto, context: context)
        }
    }

    /// Consume the text the player typed in response to the prompt:
    /// validate as a positive integer, then dispatch to the matching
    /// TraderService method. Invalid input edits the prompt in place and
    /// keeps pending (next text retries); validation failure clears
    /// pending + deletes prompt + refreshes the trader with an error
    /// banner; success clears pending + deletes prompt + refreshes with
    /// the standard sold/bought banner.
    fileprivate func handleTraderBulkInput(text: String, pending: EphemeralChatState.PendingTraderTransfer, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let telegramId = context.session.telegramId

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let quantity = Int(trimmed), quantity > 0 else {
            // Invalid — edit prompt with error, keep pending so the
            // next typed message retries.
            // The job warning stays on the redraw: «💰 Продати всі» sits under
            // it, and the owner showed the button with a taken job only because
            // the warning stands above it (the review of 2026-11-23).
            var promptText = try await traderPromptText(direction: pending.direction, buyer: pending.buyer, itemId: pending.itemId, context: context)
            if pending.direction == .sell {
                promptText += await questWarningSuffix(itemId: pending.itemId, context: context)
            }
            // Her question about one unit asks for no number.
            let yesOrNo = try await tellerPriceOfLoneUnit(direction: pending.direction, buyer: pending.buyer,
                                                          itemId: pending.itemId, context: context) != nil
            let invalidText = lingo.localize(yesOrNo ? "teller.ask_one.tap" : "capital.trader.bulkN.invalid_number", locale: locale)
            let kb = try await traderPromptKeyboard(direction: pending.direction, buyer: pending.buyer, itemId: pending.itemId, context: context)
            await editScreen(
                chatId: .chat(telegramId),
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: "\(promptText)\n\n❌ \(invalidText)",
                replyMarkup: kb,
                bot: context.bot
            )
            return
        }

        // Valid number — clear pending up front so a slow trade doesn't
        // race with another text input.
        _ = await EphemeralChatState.shared.takePendingTraderTransfer(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(
            chatId: .chat(telegramId),
            messageId: pending.promptMessageId
        ))

        // Refresh the SAME category-filtered list the player was viewing
        // when they tapped the item — derive the category from the item's
        // type so we don't have to thread it through PendingTraderTransfer.
        let refreshCategory = ItemCatalog.find(pending.itemId)?.type ?? .material

        switch pending.direction {
        case .sell:
            let result = try await TraderService.sell(itemId: pending.itemId, quantity: quantity, to: pending.buyer, for: context.session, on: context.db)
            await postTraderResultBanner(forSell: result, itemId: pending.itemId, context: context)
            try await editToSellList(of: pending.buyer, itemId: pending.itemId, messageId: pending.traderScreenMessageId, isPhoto: pending.isPhoto, context: context)
        case .buy:
            let result = try await TraderService.buy(itemId: pending.itemId, quantity: quantity, for: context.session, on: context.db)
            await postTraderResultBanner(forBuy: result, itemId: pending.itemId, context: context)
            try await editToBuyItems(category: refreshCategory, messageId: pending.traderScreenMessageId, isPhoto: pending.isPhoto, context: context)
        }
    }

    /// Map the URL-safe category slug carried in callback data
    /// (`trader:buy:<slug>` / `trader:sell:<slug>`) back to the `ItemType`
    /// used to filter the catalog. Limited to the two categories the trader
    /// actually handles — anything else returns nil and the caller swallows.
    private static func traderCategory(from slug: String) -> ItemType? {
        switch slug {
        case "food":      return .food
        case "materials": return .material
        default:          return nil
        }
    }

    // MARK: - Market (Phase 6.5 — player-to-player marketplace)
    //
    // Entry screen is the menu: lore + silver balance + active-lot count and
    // three buttons [🛒 Buy] / [🏷 Sell] / [📦 My lots]. The buy board is
    // item-grouped (Level 1 = one row per distinct item on the market, Level 2
    // = that item's lots cheapest-per-unit first). Selling is a two-prompt
    // flow (quantity → price) gated by a flat listing fee. Listing escrows the
    // units off the seller's bag; buying transfers them + the silver and pushes
    // the seller a "sold" notification; cancelling returns the units (fee kept).

    // MARK: - The palace (the King's decrees)

    /// The palace screen: the one decree the player is carrying, every
    /// condition resolved against live state, and what turning it in pays.
    ///
    /// There is no "decree N of 39" counter, by the owner's decision on
    /// 2026-09-21 — the player needs to know what is in front of them, not
    /// where they sit in a list nobody showed them the length of.
    func showPalace(context: Context) async throws {
        let standing = try await KingService.standing(for: context.session, on: context.db)
        let text = renderPalaceBody(standing: standing, session: context.session, lingo: context.lingo)
        // Always an inline keyboard since 2026-10-11: «🟡 Канцелярія» stands
        // under every decree card. Until then a card without «✅ Доповісти»
        // refreshed the street's reply keyboard instead; that is no longer
        // needed here, because the palace is reached by tapping «👑 Палац» on
        // the castle street's own keyboard, and every street's buttons are
        // registered whichever street is on screen.
        let markup: TGReplyMarkup = .inlineKeyboardMarkup(
            palaceKeyboard(complete: standing?.isComplete ?? false, lingo: context.lingo, locale: context.session.locale))
        // While a holiday says the King is ill, the throne stands empty in
        // the art too (2026-10-30, `EventArt`).
        _ = try await sendCachedPhoto(
            assetPath: EventArt.path(.palace, usual: "\(projectPath)/Assets/capital/palace.jpg"),
            caption: text,
            replyMarkup: markup,
            toUser: context.session,
            bot: context.bot
        )
        // While a holiday's manor is open, the scribe tells its story under the
        // card and hands the flask over (2026-10-30, `CapitalController+Flask`).
        try await sendFlaskRevealIfDue(context: context)
        // Once a holiday is over, the King hands its prizes out here
        // (2026-11-01, `CapitalController+Rewards`).
        try await sendRewardOffersIfDue(context: context)
    }

    /// «✅ Доповісти Королю» once the decree is done, and «🟡 Канцелярія» always
    /// (2026-10-11, `CapitalController+Treasury.swift`).
    private func palaceKeyboard(complete: Bool, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if complete {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("king.button.report", locale: locale),
                                                callbackData: "king:report")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("treasury.button.open", locale: locale),
                                            callbackData: "treasury:open")])
        // The Christmas carols (2026-12-03), while they run.
        if let carols = Self.carolPalaceRow(lingo: lingo, locale: locale) { rows.append(carols) }
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// Both the card and the farewell the chain ends on.
    private func renderPalaceBody(standing: KingService.Standing?, session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize(Location.palace.titleKey, locale: locale)
        guard let standing else {
            return "<b>\(title)</b>\n\n" + lingo.localize("king.finished", locale: locale)
        }
        // The decree itself is `KingCard`, shared with the journal and the
        // charter so the three cannot drift apart.
        // While a holiday says the King is ill (2026-10-29) the throne room is
        // empty and the scribe signs — the decree below is still his. It keeps
        // the palace's PICTURE company (2026-10-31, the owner): both from the
        // holiday's `artFrom`, so the empty throne is never written under the
        // King sitting on it.
        let bodyKey = EventCatalog.showingManor()?.keys.palace ?? Location.palace.bodyKey
        return "<b>\(title)</b>\n\n"
            + lingo.localize(bodyKey, locale: locale) + "\n\n"
            + KingCard.block(standing, for: session, lingo: lingo, locale: locale)
    }

    /// What a decree pays, in the order the player cares about it: Vigor and
    /// food first (they are what the early chain is for), then silver and XP.
    /// Food is named — a "portion" is worth anywhere from 10 to 72 Vigor, so a
    /// bare count says nothing.
    static func kingRewardPhrase(_ reward: KingRewardDTO, lingo: Lingo, locale: String) -> String {
        var parts: [String] = []
        if reward.vigor > 0 {
            parts.append("🍖 \(reward.vigor) " + lingo.localize("quest.reward.vigor", locale: locale))
        }
        if let food = reward.food, food.quantity > 0 {
            let item = ItemCatalog.find(food.itemId)
            let icon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? food.itemId
            parts.append("\(icon)\(food.quantity)× \(name)")
        }
        if reward.silver > 0 { parts.append("🪙 \(reward.silver)") }
        if reward.xp > 0 {
            parts.append("📖 \(reward.xp) " + lingo.localize("quest.reward.xp", locale: locale))
        }
        return parts.joined(separator: " · ")
    }

    /// The report tap. When the decree's Vigor would not fit the pool it asks
    /// first — a lost reward cannot be undone, and the decree waits — and
    /// otherwise reports at once. An unfinished decree goes straight to
    /// `handleKingReport`, whose refusal already explains it.
    func handleKingReportTap(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let standing = try await KingService.standing(for: context.session, on: context.db),
              standing.isComplete,
              let question = VigorRewardNotice.question(reward: standing.decree.reward.vigor, from: .decree,
                                                        for: context.session, lingo: lingo, locale: locale) else {
            try await handleKingReport(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let text = "<b>\(lingo.localize(Location.palace.titleKey, locale: locale))</b>\n\n"
            + "<b>\(lingo.localize(KingCatalog.nameKey(standing.decree), locale: locale))</b>\n"
            + question
        // The answer names the decree it was asked about and the Vigor the
        // question said would be lost — see `handleKingReportAnyway`. The
        // longest id leaves the data at 43 bytes, 47 with the loss.
        let lost = VigorService.overflow(of: standing.decree.reward.vigor, for: context.session)
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: lingo.localize("king.button.report_anyway", locale: locale),
                                    callbackData: "king:report_ok:\(standing.decree.id):\(lost)")],
            [TGInlineKeyboardButton(text: lingo.localize("reward.button.later", locale: locale),
                                    callbackData: "king:palace")]
        ])
        _ = await editScreen(
            chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
            text: text, replyMarkup: keyboard, bot: context.bot)
    }

    /// The question's «report anyway». It hands in the decree the question
    /// named and nothing else. A second tap after the first has moved the chain
    /// on, or a question left in chat history, would otherwise report whatever
    /// decree is open NOW without asking — and that decree's Vigor is exactly
    /// what the question exists to protect. Any mismatch redraws the palace,
    /// where the open decree asks its own question; so does the bare
    /// `king:report_ok` the questions before 2026-10-06 carried.
    ///
    /// `king:report_ok:<decree>:<lost>` since 2026-12-06 — the Vigor the question
    /// said would be lost. Decree ids repeat after a wipe, so a question left in
    /// chat by the old game named the new character's decree too, and answered
    /// a loss it never showed. Another loss now — and the `<decree>` alone of
    /// older questions — redraws the palace, which asks again.
    func handleKingReportAnyway(decreeId asked: String?, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let parts = asked?.split(separator: ":", maxSplits: 1).map(String.init) ?? []
        let seenLost = parts.count == 2 ? Int(parts[1]) : nil
        guard let decreeId = parts.first, let seenLost,
              let standing = try await KingService.standing(for: context.session, on: context.db),
              standing.decree.id == decreeId,
              VigorService.overflow(of: standing.decree.reward.vigor, for: context.session) == seenLost else {
            try await editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        try await handleKingReport(messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// Redraw the palace card in place: after a report, and as the question's
    /// «come back later».
    func editToPalace(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let standing = try await KingService.standing(for: context.session, on: context.db)
        _ = await editScreen(
            chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
            text: renderPalaceBody(standing: standing, session: context.session, lingo: lingo),
            replyMarkup: palaceKeyboard(complete: standing?.isComplete ?? false, lingo: lingo, locale: locale),
            bot: context.bot)
    }

    /// Report the open decree. Pays, advances, redraws the palace with the
    /// next one, and posts the outcome as its own banner.
    func handleKingReport(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let standing = try await KingService.standing(for: context.session, on: context.db)
        let name = standing.map { lingo.localize(KingCatalog.nameKey($0.decree), locale: locale) } ?? ""

        do {
            let payout = try await KingService.report(for: context.session, on: context.db)
            try await context.session.saveAndCache(in: context.db)

            var earned: [String] = []
            // What LANDED, never the authored number: the pool clamps, and a
            // banner that quotes the reward instead of the receipt is exactly
            // the defect the validator's ceiling rule exists for.
            if payout.vigorLanded > 0 {
                earned.append("🍖 \(payout.vigorLanded) " + lingo.localize("quest.reward.vigor", locale: locale))
            }
            if let foodId = payout.foodItemId, payout.foodQuantity > 0 {
                let item = ItemCatalog.find(foodId)
                let icon = item?.icon.map { "\($0) " } ?? ""
                let foodName = item.map { lingo.localize($0.nameKey, locale: locale) } ?? foodId
                earned.append("\(icon)\(payout.foodQuantity)× \(foodName)")
            }
            if payout.silver > 0 { earned.append("🪙 \(payout.silver)") }
            if payout.xp > 0 {
                earned.append("📖 \(payout.xp) " + lingo.localize("quest.reward.xp", locale: locale))
            }
            var banner = "✅ " + lingo.localize("king.banner.done", locale: locale,
                                                interpolations: ["decree": name])
            // A decree paying only Vigor into a full pool lands nothing, and
            // this line was a bare «💰» until 2026-10-04. The loss gets its own
            // line instead.
            if earned.isEmpty == false {
                banner += "\n💰 " + earned.joined(separator: " · ")
            }
            if let lost = VigorRewardNotice.lostLine(lost: payout.vigorLost, for: context.session,
                                                     lingo: lingo, locale: locale) {
                banner += "\n" + lost
            }
            await postStatusBanner(banner, context: context)
            // The level a decree's XP crossed, as an NPC job's payout announces
            // it: a plain message, because `postStatusBanner` deletes the
            // previous banner and this must not eat the payout. Best-effort —
            // the decree is already paid and advanced.
            if let xpResult = payout.xpResult, xpResult.levelsGained > 0 {
                _ = try? await context.bot.sendMessage(
                    session: context.session,
                    text: LevelUpBanner.text(for: context.session, newLevel: xpResult.newLevel,
                                             growth: xpResult.growth, lingo: lingo, locale: locale),
                    parseMode: .html
                )
            }
        } catch KingService.ReportFailure.bagFull(let itemId, let quantity) {
            let item = ItemCatalog.find(itemId)
            let foodName = item.map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            await postStatusBanner(
                "❌ " + lingo.localize("king.banner.bag_full", locale: locale,
                                       interpolations: ["count": "\(quantity)", "item": foodName]),
                context: context)
        } catch KingService.ReportFailure.notComplete, KingService.ReportFailure.finished {
            // The button outlived the screen it was drawn on, which a message
            // left in chat history can always produce. Redrawing below is the
            // answer to both.
            await postStatusBanner(
                "❌ " + lingo.localize("king.banner.not_complete", locale: locale), context: context)
        } catch {
            // Anything else is a real failure and says so. Folding it into the
            // line above would tell the player their decree is unfinished when
            // the truth is that the write did not happen — and they would tap
            // forever waiting for a condition that is already met.
            await postStatusBanner(
                "❌ " + lingo.localize("king.banner.failed", locale: locale), context: context)
        }

        try await editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
    }

    func showMarket(context: Context) async throws {
        let activeLots = try await MarketListing.activeCount(for: context.session, on: context.db)
        let text = renderMarketMenuBody(session: context.session, lingo: context.lingo, activeLots: activeLots)
        let keyboard = marketMenuKeyboard(lingo: context.lingo, locale: context.session.locale)
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/capital/market.jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(keyboard),
            toUser: context.session,
            bot: context.bot
        )
    }

    private func renderMarketMenuBody(session: User, lingo: Lingo, activeLots: Int) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.location.market.title", locale: locale)
        let body  = lingo.localize("capital.location.market.body", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: ["silver": "\(session.silver)"])
        let lotsLine = lingo.localize("capital.market.lots_count", locale: locale, interpolations: [
            "count": "\(activeLots)", "max": "\(MarketCatalog.maxActiveLots)"
        ])
        return ChatLink.under("<b>\(title)</b>\n\n\(body)\n\n🪙 \(silverLabel)\n📦 \(lotsLine)", lingo: lingo, locale: locale)
    }

    private func marketMenuKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let buy     = lingo.localize("capital.market.button.buy",     locale: locale)
        let sell    = lingo.localize("capital.market.button.sell",    locale: locale)
        let myLots  = lingo.localize("capital.market.button.my_lots", locale: locale)
        let trade   = lingo.localize("capital.market.button.trade",   locale: locale)
        let back    = lingo.localize("capital.button.back_to_capital", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: buy,    callbackData: "market:buyboard"),
             TGInlineKeyboardButton(text: sell,   callbackData: "market:sellpicker")],
            [TGInlineKeyboardButton(text: myLots, callbackData: "market:mylots"),
             TGInlineKeyboardButton(text: trade,  callbackData: "trade:lobby")],
            [TGInlineKeyboardButton(text: back,   callbackData: "capital:back")]
        ])
    }

    private func editToMarketMenu(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let activeLots = try await MarketListing.activeCount(for: context.session, on: context.db)
        let text = renderMarketMenuBody(session: context.session, lingo: context.lingo, activeLots: activeLots)
        let keyboard = marketMenuKeyboard(lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Buy — Level 1 (item-grouped board)

    private func editToBuyBoard(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let summaries = try await MarketListing.itemSummaries(excludingSeller: context.session.id, on: context.db)

        let title = lingo.localize("capital.market.buy_title", locale: locale)
        var body = "<b>\(title)</b>"
        if summaries.isEmpty {
            body += "\n\n<i>\(lingo.localize("capital.market.buy_empty", locale: locale))</i>"
        }

        var rows: [[TGInlineKeyboardButton]] = []
        for s in summaries {
            let name = ItemCatalog.find(s.itemId).map { item -> String in
                let icon = item.icon.map { "\($0) " } ?? ""
                return "\(icon)\(lingo.localize(item.nameKey, locale: locale))"
            } ?? s.itemId
            let label = lingo.localize("capital.market.board_row", locale: locale, interpolations: [
                "item": name, "count": "\(s.lotCount)"
            ])
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "market:item:\(s.itemId)")])
        }
        let back = lingo.localize("capital.market.button.back_to_menu", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "market:menu")])

        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Buy — Level 2 (lots of one item)

    private func editToItemLots(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let viewerId = context.session.id
        let lots = try await MarketListing.forItem(itemId, on: context.db).filter { $0.$seller.id != viewerId }

        // No lots left (all bought / cancelled) — bounce back to the board.
        if lots.isEmpty {
            try await editToBuyBoard(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }

        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        let title = lingo.localize("capital.market.item_lots_title", locale: locale, interpolations: ["item": itemName])
        let body = "<b>\(title)</b>"

        var rows: [[TGInlineKeyboardButton]] = []
        for lot in lots {
            guard let lotId = lot.id else { continue }
            let seller = try await User.find(lot.$seller.id, on: context.db)
            let nick = seller?.nickname ?? "—"
            let label = lingo.localize("capital.market.lot_row", locale: locale, interpolations: [
                "qty": "\(lot.quantity)", "total": "🪙 \(lot.price)", "nick": nick
            ])
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "market:buy:\(lotId.uuidString)")])
        }
        let back = lingo.localize("capital.market.button.back_to_board", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "market:buyboard")])

        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Buy — confirm

    private func editToBuyConfirm(lotId: UUID, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let lot = try await MarketListing.find(id: lotId, on: context.db) else {
            try await editToBuyBoard(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let itemName = ItemCatalog.find(lot.itemId).map { item -> String in
            let icon = item.icon.map { "\($0) " } ?? ""
            return "\(icon)\(lingo.localize(item.nameKey, locale: locale))"
        } ?? lot.itemId
        let seller = try await User.find(lot.$seller.id, on: context.db)
        let nick = seller?.nickname ?? "—"
        // A lot can hold anything another player owned, so the card matters
        // most here: the board's row is a name, a count and a price.
        var head = ""
        if let item = ItemCatalog.find(lot.itemId) {
            head = ItemCard.body(item: item, lingo: lingo, locale: locale)
            if let slot = ItemCard.slotLine(item: item, lingo: lingo, locale: locale) {
                head += "\n\(slot)"
            }
            head += "\n\n"
        }
        let text = head + lingo.localize("capital.market.confirm.buy", locale: locale, interpolations: [
            "item": itemName, "qty": "\(lot.quantity)",
            "total": "🪙 \(lot.price)", "unit": "🪙 \(lot.unitPrice)", "nick": nick
        ]) + "\n\n" + RequirementLine.silver(have: context.session.silver, need: lot.price, lingo: lingo, locale: locale)
        let yes = lingo.localize("capital.market.confirm.yes", locale: locale)
        let no  = lingo.localize("capital.market.confirm.no", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: yes, callbackData: "market:buyok:\(lotId.uuidString)"),
            TGInlineKeyboardButton(text: no,  callbackData: "market:item:\(lot.itemId)")
        ]])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: kb)
    }

    // MARK: My lots

    private func editToMyLots(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let lots = try await MarketListing.forSeller(context.session, on: context.db)

        let title = lingo.localize("capital.market.my_lots_title", locale: locale)
        var body = "<b>\(title)</b>"
        if lots.isEmpty {
            body += "\n\n<i>\(lingo.localize("capital.market.my_lots_empty", locale: locale))</i>"
        }

        var rows: [[TGInlineKeyboardButton]] = []
        for lot in lots {
            guard let lotId = lot.id else { continue }
            let name = ItemCatalog.find(lot.itemId).map { item -> String in
                let icon = item.icon.map { "\($0) " } ?? ""
                return "\(icon)\(lingo.localize(item.nameKey, locale: locale))"
            } ?? lot.itemId
            let label = lingo.localize("capital.market.my_lot_row", locale: locale, interpolations: [
                "item": name, "qty": "\(lot.quantity)", "total": "🪙 \(lot.price)"
            ])
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "market:cancel:\(lotId.uuidString)")])
        }
        let back = lingo.localize("capital.market.button.back_to_menu", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "market:menu")])

        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Sell — item picker (bag stackables)

    /// Distinct stackable items in the bag (unequipped, qty ≥ 1) with totals —
    /// and, while the hired wagon is in town, what it carries too (2026-11-08):
    /// a lot is escrowed from both.
    private func sellableBagItems(for user: User, on db: any Database) async throws -> [(itemId: String, qty: Int)] {
        let rows = try await InventoryEntry.list(for: user, on: db)
        var totals: [String: Int] = [:]
        for row in rows where row.equippedSlot == nil {
            guard let item = ItemCatalog.find(row.itemId), item.stackable else { continue }
            totals[row.itemId, default: 0] += row.quantity
        }
        if let userId = user.id, try await WagonService.inTown(for: user, on: db) {
            for pile in try await WagonService.cargo(for: userId, on: db) {
                totals[pile.itemId, default: 0] += pile.quantity
            }
        }
        return totals
            .filter { $0.value > 0 }
            .map { (itemId: $0.key, qty: $0.value) }
            .sorted { $0.itemId < $1.itemId }
    }

    private func editToSellPicker(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let items = try await sellableBagItems(for: context.session, on: context.db)

        let title = lingo.localize("capital.market.sell_title", locale: locale)
        var body = "<b>\(title)</b>"
        if items.isEmpty {
            body += "\n\n<i>\(lingo.localize("capital.market.sell_empty", locale: locale))</i>"
        }

        var rows: [[TGInlineKeyboardButton]] = []
        for entry in items {
            let name = ItemCatalog.find(entry.itemId).map { item -> String in
                let icon = item.icon.map { "\($0) " } ?? ""
                return "\(icon)\(lingo.localize(item.nameKey, locale: locale))"
            } ?? entry.itemId
            let label = "\(name) · 🎒 \(entry.qty)"
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "market:sell:\(entry.itemId)")])
        }
        let back = lingo.localize("capital.market.button.back_to_menu", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "market:menu")])

        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: Sell — two-stage prompt (quantity → price)

    /// Open the "How many to list?" prompt + cancel button, stash pending state
    /// at stage `.quantity`. The next text update is consumed by
    /// `handleMarketListingInput`.
    ///
    /// A lone unit (`loneUnitWithoutJob`) can only be listed whole, so the
    /// prompt opens at the price stage instead: the price is still typed.
    fileprivate func openMarketSellPrompt(itemId: String, marketScreenMessageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let lone = try await loneUnitWithoutJob(itemId: itemId, context: context)
        let promptText = await marketPromptText(itemId: itemId, stage: lone ? .price : .quantity,
                                                quantity: lone ? 1 : nil, context: context)
        let cancelLabel = lingo.localize("capital.market.button.cancel", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: cancelLabel, callbackData: "market:cancelN")
        ]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId),
            text: widenedForButtons(promptText, .inlineKeyboardMarkup(kb)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingMarketListing(
            telegramId: context.session.telegramId,
            listing: EphemeralChatState.PendingMarketListing(
                itemId: itemId,
                stage: lone ? .price : .quantity,
                quantity: lone ? 1 : nil,
                promptMessageId: sent.messageId,
                marketScreenMessageId: marketScreenMessageId,
                isPhoto: isPhoto
            )
        )
    }

    /// The listing prompt's wording at either stage — the quantity question with
    /// the job warning under it, or the price question for `quantity` units.
    /// One builder, because the prompt is drawn by the opener and redrawn on a
    /// bad number, and a lone unit now opens it straight at the price stage.
    private func marketPromptText(itemId: String, stage: EphemeralChatState.PendingMarketListing.Stage,
                                  quantity: Int?, context: Context) async -> String {
        let lingo = context.lingo, locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        switch stage {
        case .quantity:
            return lingo.localize("capital.market.sell.qty_prompt", locale: locale, interpolations: ["item": itemName])
                + (await questWarningSuffix(itemId: itemId, context: context))
        case .price:
            return lingo.localize("capital.market.sell.price_prompt", locale: locale, interpolations: [
                "item": itemName, "qty": "\(quantity ?? 0)", "fee": "🪙 \(MarketCatalog.listingFee)"
            ])
        }
    }

    /// Re-render the active prompt in place with an optional error line, keeping
    /// pending so the next typed message retries. `stage` decides the wording.
    private func reshowMarketPrompt(pending: EphemeralChatState.PendingMarketListing, error: String?, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        let promptText = await marketPromptText(itemId: pending.itemId, stage: pending.stage,
                                                quantity: pending.quantity, context: context)
        let cancelLabel = lingo.localize("capital.market.button.cancel", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: cancelLabel, callbackData: "market:cancelN")
        ]])
        let full = error.map { "\(promptText)\n\n❌ \($0)" } ?? promptText
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: pending.promptMessageId,
            isPhoto: false,
            text: full,
            replyMarkup: kb,
            bot: context.bot
        )
    }

    fileprivate func handleMarketListingInput(text: String, pending: EphemeralChatState.PendingMarketListing, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let number = Int(trimmed), number > 0 else {
            await reshowMarketPrompt(pending: pending, error: lingo.localize("capital.market.invalid_number", locale: locale), context: context)
            return
        }

        if pending.stage == .quantity {
            // Validate against the bag — and the wagon in town — before
            // advancing to the price stage.
            guard context.session.id != nil else { return }
            let inBag = try await WagonService.townTotal(of: pending.itemId, for: context.session, on: context.db)
            if number > inBag {
                let err = lingo.localize("capital.market.qty_too_high", locale: locale, interpolations: ["have": "\(inBag)"])
                await reshowMarketPrompt(pending: pending, error: err, context: context)
                return
            }
            await EphemeralChatState.shared.setPendingMarketListingQuantity(telegramId: telegramId, quantity: number)
            if let advanced = await EphemeralChatState.shared.peekPendingMarketListing(telegramId: telegramId) {
                await reshowMarketPrompt(pending: advanced, error: nil, context: context)
            }
            return
        }

        // Stage .price — `number` is the total lot price. Clear pending up front,
        // delete the listing prompt (transient input), create the listing,
        // refresh the menu.
        guard let quantity = pending.quantity else {
            _ = await EphemeralChatState.shared.takePendingMarketListing(telegramId: telegramId)
            return
        }
        _ = await EphemeralChatState.shared.takePendingMarketListing(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(
            chatId: .chat(telegramId),
            messageId: pending.promptMessageId
        ))

        let result = try await MarketService.createListing(itemId: pending.itemId, quantity: quantity, price: number, for: context.session, on: context.db)
        await postMarketCreateBanner(result: result, context: context)
        try await editToMarketMenu(messageId: pending.marketScreenMessageId, isPhoto: pending.isPhoto, context: context)
    }

    // MARK: Result banners + seller notification

    private func postMarketCreateBanner(result: MarketService.CreateResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .success(let itemId, let qty, let price):
            let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            let text = lingo.localize("capital.market.listed", locale: locale, interpolations: [
                "item": name, "qty": "\(qty)", "total": "🪙 \(price)"
            ])
            await postStatusBanner("✅ \(text)", context: context)
        case .notSellable:
            await postStatusBanner("❌ \(lingo.localize("capital.market.err.not_sellable", locale: locale))", context: context)
        case .tooManyLots(let max):
            let text = lingo.localize("capital.market.err.too_many_lots", locale: locale, interpolations: ["max": "\(max)"])
            await postStatusBanner("❌ \(text)", context: context)
        case .notEnoughInBag(let have, let need):
            let text = lingo.localize("capital.market.err.not_enough_bag", locale: locale, interpolations: ["have": "\(have)", "need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        case .notEnoughSilver(_, let fee):
            let text = lingo.localize("capital.market.err.not_enough_silver_fee", locale: locale, interpolations: ["fee": "🪙 \(fee)"])
            await postStatusBanner("❌ \(text)", context: context)
        }
    }

    private func postMarketBuyBanner(result: MarketService.BuyResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .success(let itemId, let qty, let price, _, _, _):
            let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            let text = lingo.localize("capital.market.bought", locale: locale, interpolations: [
                "item": name, "qty": "\(qty)", "total": "🪙 \(price)"
            ])
            await postStatusBanner("✅ \(text)", context: context)
        case .notFound:
            await postStatusBanner("❌ \(lingo.localize("capital.market.err.lot_gone", locale: locale))", context: context)
        case .ownListing:
            await postStatusBanner("❌ \(lingo.localize("capital.market.err.own_lot", locale: locale))", context: context)
        case .notEnoughSilver(let have, let need):
            let text = lingo.localize("capital.market.err.not_enough_silver", locale: locale, interpolations: ["have": "\(have)", "need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        case .inventoryFull(let free, let need, let withWagon):
            let key = withWagon ? "capital.market.err.bag_and_wagon_full" : "capital.market.err.bag_full"
            let text = lingo.localize(key, locale: locale, interpolations: ["free": "\(free)", "need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        }
    }

    private func postMarketCancelBanner(result: MarketService.CancelResult, context: Context) async {
        let lingo = context.lingo, locale = context.session.locale
        switch result {
        case .success(let itemId, let qty):
            let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            let text = lingo.localize("capital.market.canceled", locale: locale, interpolations: ["item": name, "qty": "\(qty)"])
            await postStatusBanner("✅ \(text)", context: context)
        case .notFound:
            await postStatusBanner("❌ \(lingo.localize("capital.market.err.lot_gone", locale: locale))", context: context)
        case .notOwner:
            await postStatusBanner("❌ \(lingo.localize("capital.market.err.lot_gone", locale: locale))", context: context)
        case .inventoryFull(_, let need, _):
            let text = lingo.localize("capital.market.err.cant_cancel_bag_full", locale: locale, interpolations: ["need": "\(need)"])
            await postStatusBanner("❌ \(text)", context: context)
        }
    }

    /// Push a "your lot sold" message straight to the seller's chat (the seller
    /// is offline / on another screen — same fire-and-forget pattern as
    /// `PlotProductionService`). Pulled from the buy result so we don't re-query.
    private func notifySellerSold(result: MarketService.BuyResult, context: Context) async {
        guard case .success(let itemId, let qty, let price, let sellerTelegramId, let sellerLocale, _) = result else { return }
        let lingo = context.lingo
        let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: sellerLocale) } ?? itemId
        // `context.session` IS the buyer — this runs in the `market:buyok:`
        // handler, which passed the same session to `buyListing`. So naming
        // them costs no query and no change to the service. The market row the
        // buyer tapped already carried the SELLER's nickname; until now the
        // seller learned nothing about the other side, which is the asymmetry
        // this closes.
        //
        // Nicknames are letters, digits, spaces and an apostrophe inside a word
        // (`PlayerNameRules`), so there is nothing to escape for `parseMode: .html`.
        let buyerNick = context.session.nickname ?? "—"
        let text = lingo.localize("capital.market.sold_notification", locale: sellerLocale, interpolations: [
            "item": name, "qty": "\(qty)", "total": "🪙 \(price)", "nick": buyerNick
        ])
        _ = try? await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(sellerTelegramId),
            text: "💰 \(text)",
            parseMode: .html
        ))
    }

    // MARK: - Trade (Phase 6.5 — synchronous player-to-player exchange)
    //
    // Lives inside the Market. The live negotiation state is held in the
    // `TradeStore` actor; this controller only renders screens and pushes
    // cross-user messages. Both traders sit in routerName "capital", so every
    // tap from either lands in `onCallbackQuery` and is attributed to the
    // tapping `context.session`.

    /// Generic in-place edit targeting an ARBITRARY chat (the other trader's),
    /// unlike `editTraderScreen` which always targets `context.session`.
    private func editScreenFor(telegramId: Int64, messageId: Int, isPhoto: Bool, context: Context, text: String, keyboard: TGInlineKeyboardMarkup) async {
        await editScreen(
            chatId: .chat(telegramId),
            messageId: messageId,
            isPhoto: isPhoto,
            text: text,
            replyMarkup: keyboard,
            bot: context.bot
        )
    }

    private func userByTelegramId(_ tg: Int64, on db: any Database) async throws -> User? {
        try await User.query(on: db).filter(\.$telegramId, .equal, tg).first()
    }

    // MARK: Lobby

    func showTradeLobby(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let me = context.session
        let lingo = context.lingo, locale = me.locale

        // Stale entry: already negotiating → re-render the live screen instead.
        if let s = await TradeStore.shared.snapshot(for: me.telegramId) {
            if s.phase == .locked { try await renderLockedSide(session: s, tg: me.telegramId, context: context) }
            else { try await renderBuildingSide(session: s, tg: me.telegramId, context: context) }
            return
        }

        await TradeStore.shared.touchLobby(telegramId: me.telegramId, nickname: me.nickname ?? "—")
        let members = await TradeStore.shared.lobbyMembers(excluding: me.telegramId)

        let title = lingo.localize("capital.trade.lobby_title", locale: locale)
        var body = "<b>\(title)</b>"
        if members.isEmpty {
            body += "\n\n<i>\(lingo.localize("capital.trade.lobby_empty", locale: locale))</i>"
        }
        var rows: [[TGInlineKeyboardButton]] = []
        for m in members {
            rows.append([TGInlineKeyboardButton(text: "🧑 \(m.nickname)", callbackData: "trade:invite:\(m.telegramId)")])
        }
        rows.append([
            TGInlineKeyboardButton(text: lingo.localize("capital.trade.refresh_btn", locale: locale), callbackData: "trade:lobby"),
            TGInlineKeyboardButton(text: lingo.localize("capital.market.button.back_to_menu", locale: locale), callbackData: "trade:back")
        ])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: - Trade buttons

    /// Every `trade:` button. False for a datum it does not know, which is then
    /// Main's to take away — Main never hands a `trade:` tap back here through
    /// `onCallbackQuery`, so the two cannot pass it round (`onTradeFromElsewhere`).
    static func onTradeCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                                isPhoto: Bool, context: Context) async throws -> Bool {
        let ctrl = Controllers.capitalController
        // One silent answer for all of them: none of these taps has a modal.
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        if data == "trade:lobby" {
            try await ctrl.showTradeLobby(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trade:back" {
            await TradeStore.shared.leaveLobby(telegramId: context.session.telegramId)
            try await ctrl.editToMarketMenu(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("trade:invite:") {
            let raw = String(data.dropFirst("trade:invite:".count))
            if let targetTg = Int64(raw) {
                try await ctrl.handleTradeInvite(targetTelegramId: targetTg, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data.hasPrefix("trade:accept:") {
            let raw = String(data.dropFirst("trade:accept:".count))
            if let id = UUID(uuidString: raw) {
                try await ctrl.handleTradeAccept(sessionId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data.hasPrefix("trade:decline:") {
            let raw = String(data.dropFirst("trade:decline:".count))
            if let id = UUID(uuidString: raw) {
                try await ctrl.handleTradeDecline(sessionId: id, messageId: message.messageId, context: context)
            }
            return true
        }
        if data.hasPrefix("trade:stack:") {
            let itemId = String(data.dropFirst("trade:stack:".count))
            try await ctrl.handleTradeStackTap(itemId: itemId, messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data.hasPrefix("trade:gear:") {
            let raw = String(data.dropFirst("trade:gear:".count))
            if let id = UUID(uuidString: raw) {
                try await ctrl.handleTradeGearTap(entryId: id, messageId: message.messageId, isPhoto: isPhoto, context: context)
            }
            return true
        }
        if data == "trade:silver" {
            try await ctrl.openTradeSilverPrompt(screenMessageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trade:promptcancel" {
            try await ctrl.cancelTradePrompt(messageId: message.messageId, context: context)
            return true
        }
        if data == "trade:ok" {
            try await ctrl.handleTradeConfirmFirst(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trade:final" {
            try await ctrl.handleTradeConfirmSecond(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        if data == "trade:cancel" {
            try await ctrl.handleTradeCancel(messageId: message.messageId, isPhoto: isPhoto, context: context)
            return true
        }
        return false
    }

    /// The same buttons tapped from another screen (2026-12-08): the invite
    /// reaches a player who has stepped into the Guildhall, the Arena or
    /// Settings, and an open trade's screen stays in the chat behind them. Only
    /// this router claimed them, so Main deleted the bubble and the trade hung
    /// for both until it timed out.
    ///
    /// Saying no — «❌ Відхилити», the trade's own «❌ Скасувати» — moves nobody.
    /// Anything that goes on trading brings the player back to the capital's
    /// router, the one that reads the numbers typed for a trade. A player who
    /// has left town, or stands in a duel, trades with nobody: the trade ends
    /// for both. In no trade at all the button is dead, and Main takes it away.
    static func onTradeFromElsewhere(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                                     context: Context) async throws -> Bool {
        let tg = context.session.telegramId
        let ctrl = Controllers.capitalController
        let isPhoto = message.getMessage()?.photo != nil
        let elsewhere = context.session.routerName != ctrl.routerName
        if elsewhere, await TradeStore.shared.isBusy(tg) == false { return false }
        if elsewhere, !data.hasPrefix("trade:decline:"), data != "trade:cancel" {
            let trip = (try? await TravelState.current(for: context.session, on: context.db)) ?? nil
            let dueling = await ArenaStore.shared.activeDuel(for: tg) != nil
            guard context.session.location == TravelDestination.capital.rawValue, trip == nil, !dueling else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                await ctrl.cancelTrade(tg: tg, context: context)
                return true
            }
            if context.session.routerName == Controllers.arenaController.routerName {
                await Controllers.arenaController.leaveArena(context: context)
            }
            // Best effort, as an accepted duel's move is: the session in memory
            // already carries it, and a failed write or a failed line must not
            // stop the trade.
            context.session.routerName = ctrl.routerName
            try? await context.session.saveAndCache(in: context.db)
            try? await ctrl.restoreKeyboard(context: context)
        }
        return try await onTradeCallback(data, query: query, message: message, isPhoto: isPhoto, context: context)
    }

    // MARK: Invite / accept / decline

    func handleTradeInvite(targetTelegramId targetTg: Int64, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let me = context.session
        let lingo = context.lingo, locale = me.locale
        guard let myId = me.id else { return }

        guard let target = try await userByTelegramId(targetTg, on: context.db), let targetId = target.id else {
            await postStatusBanner("❌ \(lingo.localize("capital.trade.err.gone", locale: locale))", context: context)
            try await showTradeLobby(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }

        let aSide = TradeStore.Side(
            telegramId: me.telegramId, userId: myId,
            nickname: me.nickname ?? "—", locale: me.locale,
            screenMessageId: messageId, isPhoto: isPhoto
        )
        let result = await TradeStore.shared.invite(
            initiator: aSide,
            targetTelegramId: targetTg, targetUserId: targetId,
            targetNickname: target.nickname ?? "—", targetLocale: target.locale
        )
        switch result {
        case .created(let session):
            // A's screen → "request sent".
            let body = "<b>\(lingo.localize("capital.trade.lobby_title", locale: locale))</b>\n\n\(lingo.localize("capital.trade.invite_sent", locale: locale))"
            let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
                TGInlineKeyboardButton(text: lingo.localize("capital.trade.cancel_btn", locale: locale), callbackData: "trade:cancel")
            ]])
            await editScreenFor(telegramId: me.telegramId, messageId: messageId, isPhoto: isPhoto, context: context, text: body, keyboard: kb)
            await pushTradeInvite(session: session, context: context)
        case .selfBusy:
            await postStatusBanner("❌ \(lingo.localize("capital.trade.err.busy_self", locale: locale))", context: context)
        case .targetBusy:
            await postStatusBanner("❌ \(lingo.localize("capital.trade.err.busy_other", locale: locale))", context: context)
            try await showTradeLobby(messageId: messageId, isPhoto: isPhoto, context: context)
        case .targetGone:
            await postStatusBanner("❌ \(lingo.localize("capital.trade.err.gone", locale: locale))", context: context)
            try await showTradeLobby(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    private func pushTradeInvite(session: TradeStore.TradeSession, context: Context) async {
        let lingo = context.lingo, locale = session.b.locale
        let text = lingo.localize("capital.trade.invite_push", locale: locale, interpolations: ["nick": session.a.nickname])
        let accept = lingo.localize("capital.trade.accept_btn", locale: locale)
        let decline = lingo.localize("capital.trade.decline_btn", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: accept,  callbackData: "trade:accept:\(session.id.uuidString)"),
            TGInlineKeyboardButton(text: decline, callbackData: "trade:decline:\(session.id.uuidString)")
        ]])
        let sent = try? await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(session.b.telegramId), text: widenedForButtons(text, .inlineKeyboardMarkup(kb)), parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        // Kept so the bubble can be closed: thrown away, its buttons outlived
        // the request for good (2026-12-08, the duel invite's old defect).
        if let sent { await TradeStore.shared.attachInvite(sessionId: session.id, messageId: sent.messageId) }
    }

    func handleTradeAccept(sessionId: UUID, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let tg = context.session.telegramId
        let result = await TradeStore.shared.accept(sessionId: sessionId, tapper: tg, screenMessageId: messageId, isPhoto: isPhoto)
        switch result {
        case .stale:
            // A second fast tap: the bubble is the trade's own screen by now.
            if try await redrawLiveTrade(on: messageId, context: context) { return }
            // A request that is gone — a restart forgot it, or its closing edit
            // did not go through: the buttons go with the refusal.
            await Self.stripButtons(messageId: messageId, chatId: .chat(tg), bot: context.bot)
            await postStatusBanner("❌ \(context.lingo.localize("capital.trade.err.stale", locale: context.session.locale))", context: context)
        case .opened(let session):
            try await renderAndPushBuilding(session: session, context: context)
        }
    }

    func handleTradeDecline(sessionId: UUID, messageId: Int, context: Context) async throws {
        let tg = context.session.telegramId
        guard let sides = await TradeStore.shared.decline(sessionId: sessionId, tapper: tg, inviteMessageId: messageId) else {
            // Nothing left to decline, which is what the player wanted: only the
            // buttons go. Not under a live trade's own screen (a tap that raced
            // the accept).
            if try await redrawLiveTrade(on: messageId, context: context) { return }
            await Self.stripButtons(messageId: messageId, chatId: .chat(tg), bot: context.bot)
            return
        }
        await finishTradeUI(sides: sides, reasonKey: "capital.trade.declined",
                            inviteKey: "capital.trade.invite_closed_declined", inviteIcon: "❌", context: context)
    }

    /// True when `messageId` is the player's own screen of a live trade — and then
    /// it is drawn again: an invite tapped twice has become that screen, and if
    /// its first draw did not go through, the invite's buttons are still on it.
    private func redrawLiveTrade(on messageId: Int, context: Context) async throws -> Bool {
        let tg = context.session.telegramId
        guard let live = await TradeStore.shared.snapshot(for: tg),
              live.side(for: tg).screenMessageId == messageId else { return false }
        switch live.phase {
        case .building: try await renderBuildingSide(session: live, tg: tg, context: context)
        case .locked:   try await renderLockedSide(session: live, tg: tg, context: context)
        case .pendingAccept, .committing: break
        }
        return true
    }

    /// The invite bubble, closed: the outcome in place of the question and no
    /// buttons — «🚫 Нестор пропонує вам обмін — скасовано.», the duel invite's
    /// shape (`ArenaController.closeInvite`; the owner's pick, 2026-12-08). Only
    /// a request nobody accepted still has one. True when the bubble now says
    /// it, and the invitee needs no separate message; an edit that did not go
    /// through leaves them the old one.
    static func closeTradeInvite(_ sides: TradeStore.Sides, key: String, icon: String, bot: TGBot, lingo: Lingo) async -> Bool {
        guard let messageId = sides.b.inviteMessageId else { return false }
        let text = icon + " " + lingo.localize(key, locale: sides.b.locale, interpolations: ["nick": sides.a.nickname])
        return await editScreen(chatId: .chat(sides.b.telegramId), messageId: messageId, isPhoto: false,
                                text: text, replyMarkup: nil, bot: bot)
    }

    /// Five minutes of silence ended the trade (`TradeStore.startSweeper`):
    /// the invite closes, or both trade screens lose their buttons with the
    /// number question left over them, and whoever has no closed invite is told.
    static func closeTimedOutTrade(_ sides: TradeStore.Sides, bot: TGBot, lingo: Lingo) async {
        let inviteClosed = await closeTradeInvite(sides, key: "capital.trade.invite_closed_expired", icon: "⌛",
                                                  bot: bot, lingo: lingo)
        for side in [sides.a, sides.b] {
            let chatId = TGChatId.chat(side.telegramId)
            if let pending = await EphemeralChatState.shared.takePendingTradeInput(telegramId: side.telegramId) {
                await removeStaleButtons(messageId: pending.promptMessageId, chatId: chatId, bot: bot)
            }
            if let screen = side.screenMessageId {
                await stripButtons(messageId: screen, chatId: chatId, bot: bot)
            }
            if inviteClosed, side.telegramId == sides.b.telegramId { continue }
            _ = try? await bot.sendMessage(params: TGSendMessageParams(
                chatId: chatId, text: lingo.localize("capital.trade.timed_out", locale: side.locale), parseMode: .html))
        }
    }

    /// A trade screen whose trade is gone — a restart forgot it: the Market's
    /// menu takes its place, as that screen's own «❌ Скасувати» always did.
    /// The other buttons answered nothing at all.
    private func tradeIsGone(messageId: Int, isPhoto: Bool, context: Context) async throws -> Bool {
        guard await TradeStore.shared.snapshot(for: context.session.telegramId) == nil else { return false }
        try await editToMarketMenu(messageId: messageId, isPhoto: isPhoto, context: context)
        return true
    }

    // MARK: Offer edits

    func handleTradeStackTap(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        if try await tradeIsGone(messageId: messageId, isPhoto: isPhoto, context: context) { return }
        guard let session = await TradeStore.shared.snapshot(for: context.session.telegramId), session.phase == .building else { return }
        let side = session.side(for: context.session.telegramId)
        if side.offeredStacks[itemId] != nil {
            // Already offered → remove it.
            if let updated = await TradeStore.shared.toggleStack(tg: context.session.telegramId, itemId: itemId, ownedQty: 0) {
                try await renderAndPushBuilding(session: updated, context: context)
            }
        } else {
            // Not offered → ask how many. A lone unit goes in at once: the only
            // answer could be 1 (2026-10-11 — a players' proposal, the owner's
            // variant A), and the offer itself is undone by the same tap.
            let owned = try await WagonService.townTotal(of: itemId, for: context.session, on: context.db)
            guard owned == 1 else {
                try await openTradeNumberPrompt(kind: .itemQty(itemId: itemId), screenMessageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            if let updated = await TradeStore.shared.setStack(tg: context.session.telegramId, itemId: itemId, qty: 1, ownedQty: owned) {
                try await renderAndPushBuilding(session: updated, context: context)
            }
        }
    }

    func handleTradeGearTap(entryId: UUID, messageId: Int, isPhoto: Bool, context: Context) async throws {
        if try await tradeIsGone(messageId: messageId, isPhoto: isPhoto, context: context) { return }
        guard await TradeStore.shared.snapshot(for: context.session.telegramId)?.phase == .building else { return }
        if let updated = await TradeStore.shared.toggleGear(tg: context.session.telegramId, entryId: entryId) {
            try await renderAndPushBuilding(session: updated, context: context)
        }
    }

    func openTradeSilverPrompt(screenMessageId: Int, isPhoto: Bool, context: Context) async throws {
        if try await tradeIsGone(messageId: screenMessageId, isPhoto: isPhoto, context: context) { return }
        guard await TradeStore.shared.snapshot(for: context.session.telegramId)?.phase == .building else { return }
        try await openTradeNumberPrompt(kind: .silver, screenMessageId: screenMessageId, isPhoto: isPhoto, context: context)
    }

    private func openTradeNumberPrompt(kind: EphemeralChatState.PendingTradeInput.Kind, screenMessageId: Int, isPhoto: Bool, context: Context) async throws {
        let promptText = await tradePromptText(for: kind, context: context)
        let cancel = context.lingo.localize("capital.trade.cancel_btn", locale: context.session.locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: cancel, callbackData: "trade:promptcancel")
        ]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(promptText, .inlineKeyboardMarkup(kb)), parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingTradeInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingTradeInput(
                kind: kind, promptMessageId: sent.messageId,
                screenMessageId: screenMessageId, isPhoto: isPhoto
            )
        )
    }

    private func tradePromptText(for kind: EphemeralChatState.PendingTradeInput.Kind, context: Context) async -> String {
        let lingo = context.lingo, locale = context.session.locale
        switch kind {
        case .silver:
            return lingo.localize("capital.trade.silver_prompt", locale: locale, interpolations: ["have": "\(context.session.silver)"])
        case .itemQty(let itemId):
            let have = (try? await WagonService.townTotal(of: itemId, for: context.session, on: context.db)) ?? 0
            let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            return lingo.localize("capital.trade.qty_prompt", locale: locale, interpolations: ["item": name, "have": "\(have)"])
        }
    }

    func cancelTradePrompt(messageId: Int, context: Context) async throws {
        // The numeric prompt is transient input — remove it from chat on cancel,
        // then re-render the bag so the screen is interactive again.
        await Self.cancelQuestion(messageId: messageId, context: context)
        if let session = await TradeStore.shared.snapshot(for: context.session.telegramId), session.phase == .building {
            try await renderBuildingSide(session: session, tg: context.session.telegramId, context: context)
        }
    }

    func handleTradeInput(text: String, pending: EphemeralChatState.PendingTradeInput, context: Context) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let n = Int(trimmed), n >= 0 else {
            let promptText = await tradePromptText(for: pending.kind, context: context)
            let cancel = context.lingo.localize("capital.trade.cancel_btn", locale: context.session.locale)
            let err = context.lingo.localize("capital.market.invalid_number", locale: context.session.locale)
            let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "trade:promptcancel")]])
            await editScreen(
                chatId: .chat(context.session.telegramId),
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: "\(promptText)\n\n❌ \(err)",
                replyMarkup: kb,
                bot: context.bot
            )
            return
        }

        // Trade still live + building?
        guard let session = await TradeStore.shared.snapshot(for: context.session.telegramId), session.phase == .building else {
            _ = await EphemeralChatState.shared.takePendingTradeInput(telegramId: context.session.telegramId)
            _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(context.session.telegramId), messageId: pending.promptMessageId))
            return
        }

        var updated: TradeStore.TradeSession?
        switch pending.kind {
        case .silver:
            updated = await TradeStore.shared.setSilver(tg: context.session.telegramId, amount: min(n, context.session.silver))
        case .itemQty(let itemId):
            let owned = (try? await WagonService.townTotal(of: itemId, for: context.session, on: context.db)) ?? 0
            updated = await TradeStore.shared.setStack(tg: context.session.telegramId, itemId: itemId, qty: n, ownedQty: owned)
        }

        _ = await EphemeralChatState.shared.takePendingTradeInput(telegramId: context.session.telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(context.session.telegramId), messageId: pending.promptMessageId))
        if let updated { try await renderAndPushBuilding(session: updated, context: context) }
    }

    // MARK: Confirmations

    func handleTradeConfirmFirst(messageId: Int, isPhoto: Bool, context: Context) async throws {
        if try await tradeIsGone(messageId: messageId, isPhoto: isPhoto, context: context) { return }
        switch await TradeStore.shared.confirmFirst(tg: context.session.telegramId) {
        case .noop: return
        case .waiting(let s): try await renderAndPushBuilding(session: s, context: context)
        case .both(let s): try await renderAndPushLocked(session: s, context: context)
        }
    }

    func handleTradeConfirmSecond(messageId: Int, isPhoto: Bool, context: Context) async throws {
        if try await tradeIsGone(messageId: messageId, isPhoto: isPhoto, context: context) { return }
        switch await TradeStore.shared.confirmSecond(tg: context.session.telegramId) {
        case .noop: return
        case .waiting(let s): try await renderAndPushLocked(session: s, context: context)
        case .both(let s):
            guard await TradeStore.shared.beginCommit(sessionId: s.id) else { return }
            let result = try await TradeService.commit(session: s, on: context.db)
            guard let sides = await TradeStore.shared.finish(sessionId: s.id) else { return }
            switch result {
            case .success:
                await finishTradeSuccess(sides: sides, context: context)
            case .failed(let reason):
                await finishTradeFailure(sides: sides, reason: reason, context: context)
            }
        }
    }

    func handleTradeCancel(messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard await cancelTrade(tg: context.session.telegramId, context: context) else {
            // No active (or mid-commit) — just put the player back on the Market menu.
            try await editToMarketMenu(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
    }

    /// End whatever trade or unanswered request `tg` is in, for both sides.
    /// False when there is none, or it is being committed.
    @discardableResult
    private func cancelTrade(tg: Int64, context: Context) async -> Bool {
        guard let sides = await TradeStore.shared.cancel(tg: tg) else { return false }
        await finishTradeUI(sides: sides, reasonKey: "capital.trade.cancelled",
                            inviteKey: "capital.trade.invite_closed_cancelled", inviteIcon: "🚫", context: context)
        return true
    }

    // MARK: Screen rendering

    private func renderAndPushBuilding(session: TradeStore.TradeSession, context: Context) async throws {
        try await renderBuildingSide(session: session, tg: session.a.telegramId, context: context)
        try await renderBuildingSide(session: session, tg: session.b.telegramId, context: context)
    }

    private func renderBuildingSide(session: TradeStore.TradeSession, tg: Int64, context: Context) async throws {
        let side = session.side(for: tg)
        guard let msgId = side.screenMessageId else { return }
        let user: User
        if tg == context.session.telegramId { user = context.session }
        else if let u = try await User.find(side.userId, on: context.db) { user = u }
        else { return }
        let (text, kb) = try await buildBuildingScreen(session: session, side: side, user: user, context: context)
        await editScreenFor(telegramId: tg, messageId: msgId, isPhoto: side.isPhoto, context: context, text: text, keyboard: kb)
    }

    private func buildBuildingScreen(session: TradeStore.TradeSession, side: TradeStore.Side, user: User, context: Context) async throws -> (String, TGInlineKeyboardMarkup) {
        let lingo = context.lingo, locale = side.locale
        let (stacks, gear) = try await TradeService.tradeableBagItems(for: user, on: context.db)

        var rows: [[TGInlineKeyboardButton]] = []
        for s in stacks {
            let item = ItemCatalog.find(s.itemId)
            let icon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? s.itemId
            let mark = side.offeredStacks[s.itemId].map { " ✅\($0)" } ?? ""
            rows.append([TGInlineKeyboardButton(text: "\(icon)\(name) ×\(s.qty)\(mark)", callbackData: "trade:stack:\(s.itemId)")])
        }
        for g in gear {
            guard let gid = g.id, let item = ItemCatalog.find(g.itemId) else { continue }
            let icon = item.icon.map { "\($0) " } ?? ""
            let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: g.tier), locale: locale)
            let ench = g.enchantLevel > 0 ? " +\(g.enchantLevel)" : ""
            // Wear only for what a fight wears: since 2026-10-05 a piece that
            // never wears is minted 0/0, which would read as broken here.
            let wear = item.slot.map { GearConditionService.durableSlots.contains($0.rawValue) } == true
                ? " (\(g.durability)/\(g.maxDurability))" : ""
            let mark = side.offeredGear.contains(gid) ? " ✅" : ""
            rows.append([TGInlineKeyboardButton(text: "\(icon)\(name)\(ench)\(wear)\(mark)", callbackData: "trade:gear:\(gid.uuidString)")])
        }
        rows.append([TGInlineKeyboardButton(
            text: "🪙 " + lingo.localize("capital.trade.add_silver_btn", locale: locale, interpolations: ["silver": "\(side.silver)"]),
            callbackData: "trade:silver"
        )])

        let cancelBtn = TGInlineKeyboardButton(text: lingo.localize("capital.trade.cancel_btn", locale: locale), callbackData: "trade:cancel")
        if side.firstConfirmed {
            rows.append([cancelBtn])
        } else {
            rows.append([
                TGInlineKeyboardButton(text: lingo.localize("capital.trade.confirm_btn", locale: locale), callbackData: "trade:ok"),
                cancelBtn
            ])
        }

        let other = session.other(for: side.telegramId)
        var body = "<b>\(lingo.localize("capital.trade.bag_title", locale: locale))</b>"
        // The purse, on the screen where the player decides how much of it to
        // stake. The button below shows what is already staked and the prompt
        // shows the balance, but neither told them what they actually have
        // while they were looking at the bag. Same key and shape the trader and
        // the Master use, so the number reads the same everywhere in the city.
        body += "\n\n🪙 " + lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(user.silver)"
        ])
        body += "\n\n" + lingo.localize("capital.trade.with_player", locale: locale, interpolations: ["nick": other.nickname])
        if side.firstConfirmed {
            body += "\n\n✅ " + lingo.localize("capital.trade.ready_waiting", locale: locale, interpolations: ["nick": other.nickname])
        } else if other.firstConfirmed {
            body += "\n\n" + lingo.localize("capital.trade.other_ready", locale: locale, interpolations: ["nick": other.nickname])
        }
        return (body, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    private func renderAndPushLocked(session: TradeStore.TradeSession, context: Context) async throws {
        try await renderLockedSide(session: session, tg: session.a.telegramId, context: context)
        try await renderLockedSide(session: session, tg: session.b.telegramId, context: context)
    }

    private func renderLockedSide(session: TradeStore.TradeSession, tg: Int64, context: Context) async throws {
        let side = session.side(for: tg)
        guard let msgId = side.screenMessageId else { return }
        let (text, kb) = try await buildLockedScreen(session: session, side: side, context: context)
        await editScreenFor(telegramId: tg, messageId: msgId, isPhoto: side.isPhoto, context: context, text: text, keyboard: kb)
    }

    private func buildLockedScreen(session: TradeStore.TradeSession, side: TradeStore.Side, context: Context) async throws -> (String, TGInlineKeyboardMarkup) {
        let lingo = context.lingo, locale = side.locale
        let other = session.other(for: side.telegramId)
        let give = try await describeOffer(stacks: side.offeredStacks, gearIds: side.offeredGear, silver: side.silver, locale: locale, context: context)
        let get = try await describeOffer(stacks: other.offeredStacks, gearIds: other.offeredGear, silver: other.silver, locale: locale, context: context)

        var body = "<b>\(lingo.localize("capital.trade.combined_title", locale: locale))</b>"
        // The purse again on the screen that actually commits the silver — read
        // fresh, because the other side's screen is rendered from this same
        // call and `context.session` is only ever one of the two.
        let purse: Int
        if side.telegramId == context.session.telegramId { purse = context.session.silver }
        else { purse = try await User.find(side.userId, on: context.db)?.silver ?? 0 }
        body += "\n\n🪙 " + lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(purse)"
        ])
        body += "\n\n<b>\(lingo.localize("capital.trade.you_give", locale: locale))</b>\n\(give)"
        body += "\n\n<b>\(lingo.localize("capital.trade.you_get", locale: locale))</b>\n\(get)"

        var rows: [[TGInlineKeyboardButton]] = []
        let cancelBtn = TGInlineKeyboardButton(text: lingo.localize("capital.trade.cancel_btn", locale: locale), callbackData: "trade:cancel")
        if side.secondConfirmed {
            body += "\n\n⏳ " + lingo.localize("capital.trade.waiting_final", locale: locale, interpolations: ["nick": other.nickname])
            rows.append([cancelBtn])
        } else {
            rows.append([
                TGInlineKeyboardButton(text: lingo.localize("capital.trade.final_btn", locale: locale), callbackData: "trade:final"),
                cancelBtn
            ])
        }
        return (body, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// Human-readable list of one side's offer (item names + silver). Loads the
    /// offered gear rows fresh so enchant/tier names render correctly.
    private func describeOffer(stacks: [String: Int], gearIds: [UUID], silver: Int, locale: String, context: Context) async throws -> String {
        let lingo = context.lingo
        var lines: [String] = []
        for (itemId, qty) in stacks.sorted(by: { $0.key < $1.key }) {
            let item = ItemCatalog.find(itemId)
            let icon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            lines.append("\(icon)\(name) ×\(qty)")
        }
        if !gearIds.isEmpty {
            let rows = try await InventoryEntry.query(on: context.db).filter(\.$id ~~ gearIds).all()
            for g in rows {
                guard let item = ItemCatalog.find(g.itemId) else { continue }
                let icon = item.icon.map { "\($0) " } ?? ""
                let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: g.tier), locale: locale)
                let ench = g.enchantLevel > 0 ? " +\(g.enchantLevel)" : ""
                lines.append("\(icon)\(name)\(ench)")
            }
        }
        if silver > 0 { lines.append("🪙 \(silver)") }
        if lines.isEmpty { lines.append(lingo.localize("capital.trade.nothing", locale: locale)) }
        return lines.joined(separator: "\n")
    }

    // MARK: Teardown UI

    /// Notify both sides with one localized banner and restore each player's
    /// Market menu in place. Used for done / cancelled / declined.
    private func finishTradeUI(sides: TradeStore.Sides, reasonKey: String, inviteKey: String, inviteIcon: String,
                               context: Context) async {
        // A request nobody accepted ends in the invite's own bubble; its invitee
        // has no trade screen and needs no second message.
        let inviteClosed = await Self.closeTradeInvite(sides, key: inviteKey, icon: inviteIcon,
                                                       bot: context.bot, lingo: context.lingo)
        for side in [sides.a, sides.b] {
            if inviteClosed, side.telegramId == sides.b.telegramId { continue }
            await pushTradeBanner(text: context.lingo.localize(reasonKey, locale: side.locale), to: side, context: context)
            await restoreMarketMenu(for: side, context: context)
        }
    }

    /// Post a permanent per-side record of the COMPLETED trade (so each player
    /// can later scroll back and see when + with whom they traded), then restore
    /// the Market menu. The record is a fresh message at the BOTTOM of the chat —
    /// below the numeric input they typed — and is kept (never deleted).
    private func finishTradeSuccess(sides: TradeStore.Sides, context: Context) async {
        let lingo = context.lingo
        for side in [sides.a, sides.b] {
            let other = side.telegramId == sides.a.telegramId ? sides.b : sides.a
            let locale = side.locale
            let give = (try? await describeOffer(stacks: side.offeredStacks, gearIds: side.offeredGear, silver: side.silver, locale: locale, context: context))
                ?? lingo.localize("capital.trade.nothing", locale: locale)
            let get = (try? await describeOffer(stacks: other.offeredStacks, gearIds: other.offeredGear, silver: other.silver, locale: locale, context: context))
                ?? lingo.localize("capital.trade.nothing", locale: locale)
            var body = "<b>\(lingo.localize("capital.trade.done", locale: locale))</b>"
            body += "\n" + lingo.localize("capital.trade.with_player", locale: locale, interpolations: ["nick": other.nickname])
            body += "\n\n<b>\(lingo.localize("capital.trade.gave", locale: locale))</b>\n\(give)"
            body += "\n\n<b>\(lingo.localize("capital.trade.got", locale: locale))</b>\n\(get)"
            await pushTradeBanner(text: body, to: side, context: context)
            await restoreMarketMenu(for: side, context: context)
        }
    }

    private func finishTradeFailure(sides: TradeStore.Sides, reason: TradeService.Reason, context: Context) async {
        let key: String
        let nick: String
        switch reason {
        case .itemGone(let n): key = "capital.trade.err.item_gone"; nick = n
        case .noSilver(let n): key = "capital.trade.err.no_silver"; nick = n
        case .bagFull(let n):  key = "capital.trade.err.bag_full";  nick = n
        }
        for side in [sides.a, sides.b] {
            let text = context.lingo.localize(key, locale: side.locale, interpolations: ["nick": nick])
            await pushTradeBanner(text: text, to: side, context: context)
            await restoreMarketMenu(for: side, context: context)
        }
    }

    private func pushTradeBanner(text: String, to side: TradeStore.Side, context: Context) async {
        _ = try? await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(side.telegramId), text: text, parseMode: .html
        ))
    }

    private func restoreMarketMenu(for side: TradeStore.Side, context: Context) async {
        // Drop any dangling numeric prompt (transient input — removed from chat).
        if let pending = await EphemeralChatState.shared.takePendingTradeInput(telegramId: side.telegramId) {
            _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(side.telegramId), messageId: pending.promptMessageId))
        }
        guard let msgId = side.screenMessageId else { return }
        let user: User?
        if side.telegramId == context.session.telegramId { user = context.session }
        else { user = try? await User.find(side.userId, on: context.db) }
        guard let user else { return }
        let activeLots = (try? await MarketListing.activeCount(for: user, on: context.db)) ?? 0
        let text = renderMarketMenuBody(session: user, lingo: context.lingo, activeLots: activeLots)
        let kb = marketMenuKeyboard(lingo: context.lingo, locale: user.locale)
        await editScreenFor(telegramId: side.telegramId, messageId: msgId, isPhoto: side.isPhoto, context: context, text: text, keyboard: kb)
    }

    // MARK: - Fortune Teller (Phase 6.4 — tarot daily-ish draw)
    //
    // Two states: idle (no active card OR previous one has expired) and
    // active (countdown until expiry, no draw button). The same screen
    // handles both — built from the player's User state at render time.
    // Tap of `[🔮 Тягнути карту]` calls `FortuneService.draw`, then
    // either shows the reveal (new bot message with the card photo +
    // meaning + buff description) OR keeps the entry screen with an
    // error banner. The reveal message goes through `sendCachedPhoto`
    // (file_id cache); like every location photo it stays in chat so the
    // player keeps a record of past draws.

    func showFortune(context: Context) async throws {
        let text = renderFortuneEntryBody(session: context.session, lingo: context.lingo)
        let inline = fortuneEntryKeyboard(session: context.session, lingo: context.lingo)
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/capital/fortune.jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(inline),
            toUser: context.session,
            bot: context.bot
        )
    }

    private func renderFortuneEntryBody(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize(Location.fortune.titleKey, locale: locale)
        var intro = lingo.localize("capital.fortune.intro", gender: session.gender, locale: locale)
        // While a holiday's manor is open (2026-10-29) the fortune teller has
        // one more thing to say before the cards.
        if let event = EventCatalog.openManor() {
            intro += "\n\n<i>" + lingo.localize(event.keys.fortune, gender: session.gender, locale: locale) + "</i>"
        }
        var lines: [String] = ["<b>\(title)</b>", "", intro, ""]

        let cooldownLeft = session.fortuneCooldownRemaining()
        let buffLeft = session.fortuneSecondsRemaining()
        let activeCard: FortuneCard? = session.activeFortuneCardId.flatMap(FortuneCatalog.find)

        if let cooldown = cooldownLeft {
            // Draw still on cooldown. Two sub-states: buff still ticking
            // (show both timers + card name) vs buff already worn off
            // (show cooldown only).
            if let buff = buffLeft, let card = activeCard {
                let cardName = lingo.localize(card.nameKey, locale: locale)
                // What the card is actually doing, generated from its own
                // effect (`FortuneDisplay`). Naming the card without naming
                // the effect left the player guessing whether the six hours
                // ticking away were a blessing or the Moon's −15% loot.
                let effects = card.effect.hasDurationEffect
                    ? FortuneDisplay.effectLine(for: card.effect, lingo: lingo, locale: locale)
                    : FortuneDisplay.oneShotLine(for: session, lingo: lingo, locale: locale)
                if card.effect.hasDurationEffect {
                    lines.append(lingo.localize("capital.fortune.status.with_buff", locale: locale, interpolations: [
                        "card": cardName,
                        "buff_remaining": Countdown.format(buff, lingo: lingo, locale: locale),
                        "effects": effects,
                        "cooldown_remaining": Countdown.format(cooldown, lingo: lingo, locale: locale)
                    ]))
                    // The free card only — the second card is final, so its
                    // screen carries no offer at all (2026-10-10).
                    if session.dispellableFortuneCard() != nil {
                        lines += fortuneOffer("capital.fortune.dispel.offer", price: FortuneCatalog.dispelPrice,
                                              session: session, lingo: lingo)
                    }
                } else {
                    // A pure one-shot landed at draw time and nothing is
                    // ticking — `activeFortuneEffect` returns nil for these
                    // while the stamped expiry says otherwise, so the screen
                    // used to count down an effect that did not exist.
                    lines.append(lingo.localize("capital.fortune.status.one_shot", locale: locale, interpolations: [
                        "card": cardName,
                        "note": effects,
                        "cooldown_remaining": Countdown.format(cooldown, lingo: lingo, locale: locale)
                    ]))
                }
            } else {
                lines.append(lingo.localize("capital.fortune.status.cooldown_only", locale: locale, interpolations: [
                    "remaining": Countdown.format(cooldown, lingo: lingo, locale: locale)
                ]))
                // Only right after a dispel, which is also the only way a card
                // stops showing here while its window still runs.
                if session.maySecondFortune() {
                    lines += fortuneOffer("capital.fortune.second.offer", price: FortuneCatalog.secondDrawPrice,
                                          session: session, lingo: lingo)
                }
            }
        } else {
            // Draw available — show price + balance. The card's window rides
            // on the price line, printed from `buffDurationSeconds`: the intro
            // used to say «на наступні шість годин» in prose, where a retune
            // could not reach it.
            let priceLine = lingo.localize("capital.fortune.price", locale: locale, interpolations: [
                "price": "\(FortuneCatalog.drawPrice)",
                "time": Countdown.format(Int(FortuneCatalog.buffDurationSeconds), lingo: lingo, locale: locale)
            ])
            let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
                "silver": "\(session.silver)"
            ])
            lines.append(priceLine)
            lines.append("🪙 \(silverLabel)")
        }
        return lines.joined(separator: "\n")
    }

    /// «Ви можете … за N срібників.» with the balance under it — both priced
    /// offers on this screen, so what a thing costs and what the player holds
    /// stand together, as they do under the draw's price.
    private func fortuneOffer(_ key: String, price: Int, session: User, lingo: Lingo) -> [String] {
        let locale = session.locale
        return [
            lingo.localize(key, count: price, locale: locale, interpolations: ["price": "\(price)"]),
            "🪙 " + lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
                "silver": "\(session.silver)"
            ])
        ]
    }

    private func fortuneEntryKeyboard(session: User, lingo: Lingo) -> TGInlineKeyboardMarkup {
        let locale = session.locale
        let backLabel = lingo.localize("capital.button.back_to_capital", locale: locale)
        let backRow = [TGInlineKeyboardButton(text: backLabel, callbackData: "fortune:back")]
        // The tinctures' place (2026-11-07), in both states of this screen and
        // on this screen alone — not the reveal, whose photo stays in chat.
        let tincturesRow = [TGInlineKeyboardButton(text: lingo.localize("tincture.button.open", locale: locale),
                                                   callbackData: "tincture:open")]
        // What she buys (2026-12-23), under the tinctures in both states too.
        let sellRow = [TGInlineKeyboardButton(text: lingo.localize("capital.trader.button.sell_section", locale: locale),
                                              callbackData: "teller:list")]
        // Her job board (2026-11-14, `spec-tinctures.md` §7) — the fourth, under
        // the same «📜 Замовлення» the trader, the Master and the tavern carry.
        let questRow = [TGInlineKeyboardButton(text: lingo.localize("quest.button.open", locale: locale),
                                               callbackData: "quest:board:\(QuestNPC.fortune.rawValue)")]

        // No draw button while on cooldown — but the [🔙 Back] button is
        // always present so the player can never be stuck on the fortune
        // screen (e.g. zero silver, no draw available). The dispel and the
        // second card are asked of the same two functions the body's lines
        // are, so a button never shows without its price.
        if session.fortuneCooldownRemaining() != nil {
            var rows: [[TGInlineKeyboardButton]] = []
            if session.dispellableFortuneCard() != nil {
                rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.dispel", locale: locale),
                                                    callbackData: "fortune:dispel")])
            }
            if session.maySecondFortune() {
                rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.second", locale: locale),
                                                    callbackData: "fortune:second")])
            }
            rows.append(tincturesRow)
            rows.append(sellRow)
            rows.append(questRow)
            rows.append(backRow)
            return TGInlineKeyboardMarkup(inlineKeyboard: rows)
        }
        let drawLabel = lingo.localize("capital.fortune.button.draw", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: drawLabel, callbackData: "fortune:draw")],
            tincturesRow,
            sellRow,
            questRow,
            backRow
        ])
    }

    /// Render the reveal screen after a successful draw. Sends a fresh
    /// photo (the card portrait) with caption: name, meaning, then what the
    /// card does — every number in it printed by `FortuneDisplay`, the helper
    /// the fortune screen and the profile call, so the reveal and the next
    /// screen cannot phrase one card two ways.
    ///
    /// Until 2026-10-04 this printed a hand-typed `buff_desc` per card
    /// («Активна 6год: +35% досвіду, −15% шанс здобичі»), then the window a
    /// second time as a countdown, and for a one-shot the same gift a second
    /// time as a receipt («Миттєво: −🪙 25» over «−🪙 25 · баланс 85»).
    private func renderFortuneReveal(
        card: FortuneCard,
        oneShot: FortuneService.OneShotApplied,
        context: Context
    ) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let cardName = lingo.localize(card.nameKey, locale: locale)
        let meaning  = lingo.localize(card.meaningKey, locale: locale)

        var lines: [String] = []
        lines.append("🔮 <b>\(cardName)</b>")
        lines.append("")
        lines.append("<i>\(meaning)</i>")
        lines.append("")

        // A duration card: what it moves, then how long — once. Right after
        // the draw the countdown IS the window, so it is the only time line.
        if card.effect.hasDurationEffect {
            lines.append(FortuneDisplay.effectLine(for: card.effect, lingo: lingo, locale: locale))
            if let secondsLeft = context.session.fortuneSecondsRemaining() {
                lines.append(lingo.localize("capital.fortune.applied.duration", locale: locale, interpolations: [
                    "remaining": Countdown.format(secondsLeft, lingo: lingo, locale: locale)
                ]))
            }
        }

        // A one-shot: the Wheel's odds first (the receipt alone would not say a
        // loss was possible), then what actually landed.
        let odds = FortuneDisplay.wheelLine(for: card.effect, lingo: lingo, locale: locale)
        if let odds { lines.append(odds) }
        let received = FortuneDisplay.oneShotParts(oneShot, lingo: lingo, locale: locale)
        if received.isEmpty == false {
            lines.append(lingo.localize("fortune.buff.instant", locale: locale) + ": "
                         + received.joined(separator: " · "))
        }
        // The balance whenever the card deals in silver — also when a loss was
        // clamped to nothing, because then it is the only line saying so.
        if card.effect.oneShotSilver != 0 || odds != nil {
            lines.append("🪙 " + lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
                "silver": "\(context.session.silver)"
            ]))
        }

        let text = lines.joined(separator: "\n")
        let backLabel = lingo.localize("capital.button.back_to_capital", locale: locale)
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: backLabel, callbackData: "fortune:back")
        ]])
        // The card is already drawn and paid when this runs, so the reveal is
        // the player's only receipt: a refused picture must not take it along.
        // On 2026-11-22 Telegram answered `400 IMAGE_PROCESS_FAILED` three times
        // (09:02, 12:15, 12:36) to the 3 MB card art; the effect stood in the
        // profile and the player never learned the card. `sendCachedPhoto` sends
        // the text alone then (`[PHOTO]` in the log) — this call's own fallback
        // until 2026-12-05.
        _ = try await sendCachedPhoto(
            assetPath: FortuneCatalog.assetPath(for: card.id),
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(keyboard),
            toUser: context.session,
            bot: context.bot
        )
    }

    /// Static helper — handles the `fortune:draw` callback. Lives here
    /// (vs as a member) so it can be invoked directly from the
    /// `onCallbackQuery` dispatcher.
    fileprivate static func handleFortuneDraw(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let ctrl = Controllers.capitalController
        let result = try await FortuneService.draw(for: context.session, on: context.db)
        switch result {
        case .success(let card, let applied):
            try await ctrl.renderFortuneReveal(card: card, oneShot: applied, context: context)
            // The reveal is a new message below; the screen under the tap still
            // offered «🔮 Тягнути карту», which invited the second tap of 11-22.
            // Redrawn, it names the card that runs and when the next comes.
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        case .onCooldown(let secondsLeft):
            let lingo = context.lingo
            let locale = context.session.locale
            let text = lingo.localize("capital.fortune.error.cooldown", locale: locale, interpolations: [
                "remaining": Countdown.format(secondsLeft, lingo: lingo, locale: locale)
            ])
            await ctrl.postStatusBanner("⏳ \(text)", context: context)
            // The screen under the tap still offered the draw, so it was stale:
            // redrawn, it names the card that runs and when the next one comes
            // (2026-11-22 — after a lost reveal this was the only way to learn it).
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        case .notEnoughSilver(let have, let need):
            let lingo = context.lingo
            let locale = context.session.locale
            let text = lingo.localize("capital.fortune.error.silver", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ])
            await ctrl.postStatusBanner("❌ \(text)", context: context)
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: Fortune — the dispel and the second card (2026-10-10)
    //
    // «🕯 Відчарувати» ends the free card's running effect for `dispelPrice`;
    // only then is «🔮 Друга карта» on sale, once, for `secondDrawPrice`, and
    // it is final (`FortuneStage`).
    // Both live on the fortune screen alone — not the reveal, whose photo stays
    // in chat for good, and not the profile, which opens anywhere.

    /// The fortune screen redrawn over the same photo — after a dispel, from
    /// the question's «Назад», and whenever a tap finds its offer gone, so the
    /// mis-tap is also what repairs the screen.
    private func editToFortune(messageId: Int, isPhoto: Bool, context: Context) async {
        let text = renderFortuneEntryBody(session: context.session, lingo: context.lingo)
        let keyboard = fortuneEntryKeyboard(session: context.session, lingo: context.lingo)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// The question before a dispel: it cannot be undone, and the button sits
    /// under whatever card runs, the Sun included. It only asks —
    /// `fortune:dispel_ok:<draw>` acts, and the draw it names is this card's,
    /// so an answer left in chat from an older card dispels nothing. Nothing
    /// left to dispel redraws the screen instead of asking about nothing.
    private func showFortuneDispelConfirm(messageId: Int, isPhoto: Bool, context: Context) async {
        guard let question = fortuneDispelQuestion(session: context.session, lingo: context.lingo) else {
            await editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context,
                               text: question.text, keyboard: question.keyboard)
    }

    /// The question's text and buttons — nil when nothing is left to dispel.
    /// Built apart from the edit so what the player reads is a value.
    private func fortuneDispelQuestion(session: User, lingo: Lingo) -> (text: String, keyboard: TGInlineKeyboardMarkup)? {
        guard let card = session.dispellableFortuneCard(),
              let token = FortuneService.fortuneDrawToken(of: session),
              let cooldown = session.fortuneCooldownRemaining() else { return nil }
        let locale = session.locale
        let price = FortuneCatalog.dispelPrice
        let text = lingo.localize("capital.fortune.dispel.confirm", count: price, locale: locale, interpolations: [
            "card": lingo.localize(card.nameKey, locale: locale),
            "price": "\(price)",
            "remaining": Countdown.format(cooldown, lingo: lingo, locale: locale)
        ]) + "\n\n" + RequirementLine.silver(have: session.silver, need: price, lingo: lingo, locale: locale)
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.dispel_confirm", locale: locale),
                                   callbackData: "fortune:dispel_ok:\(token)"),
            TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.back", locale: locale),
                                   callbackData: "fortune:show")
        ]])
        return (text, keyboard)
    }

    /// The answer to the question. Every outcome lands back on the screen: the
    /// second card's offer after a dispel, the card still running after a
    /// refusal, today's state after a stale answer.
    fileprivate static func handleFortuneDispel(token: Int, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let ctrl = Controllers.capitalController
        let lingo = context.lingo
        let locale = context.session.locale
        switch try await FortuneService.dispel(for: context.session, drawnAt: token, on: context.db) {
        case .dispelled(let card, let paid):
            await ctrl.postStatusBanner("✅ " + lingo.localize("capital.fortune.dispel.done", locale: locale, interpolations: [
                "card": lingo.localize(card.nameKey, locale: locale),
                "silver": FortuneDisplay.silver(-paid)
            ]), context: context)
        case .notEnoughSilver(let have, let need):
            await ctrl.postStatusBanner("❌ " + lingo.localize("capital.fortune.error.silver", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ]), context: context)
        case .nothingToDispel:
            break
        }
        await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// «🔮 Друга карта». A success is revealed exactly like the free draw. A
    /// button whose offer is gone — the second card already drawn, or the free
    /// card ready again — redraws the screen to what is on offer now.
    fileprivate static func handleFortuneSecond(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let ctrl = Controllers.capitalController
        switch try await FortuneService.drawSecond(for: context.session, on: context.db) {
        case .success(let card, let applied):
            try await ctrl.renderFortuneReveal(card: card, oneShot: applied, context: context)
            // As after the first card: the screen above no longer offers it.
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        case .notEnoughSilver(let have, let need):
            let lingo = context.lingo
            let locale = context.session.locale
            await ctrl.postStatusBanner("❌ " + lingo.localize("capital.fortune.error.silver", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ]), context: context)
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        case .notOffered:
            await ctrl.editToFortune(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: - Tavern (Phase 6.2 — menu + dice + darts)
    //
    // Entry screen is the existing tavern photo with caption (Royal Seal
    // lore) plus three inline buttons: [🍲 Menu] [🎲 Dice] [🎯 Darts].
    // Each sub-screen edits caption + keyboard in place (same image stays
    // throughout) and carries a [🔙 Back] returning to the entry.
    //
    // Gambling sends animated Telegram dice / dart emoji via `sendDice`,
    // reads the returned 1-6 value, and applies the silver delta. Two rolls
    // per player so a single round produces a 2-12 sum — more atmospheric
    // than a single roll. Between the player's two dice and the house's
    // two dice the runner sleeps ~4 s so the animations finish before the
    // result text lands.

    func showTavern(context: Context) async throws {
        // The tavern's own photo (`Assets/capital/tavern.jpg`), with the
        // tavern-specific inline keyboard ([🍲 Меню][🎲 Кості][🎯 Влучанка])
        // attached instead of the plain capital reply-keyboard. Goes
        // through `sendCachedPhoto` so the file_id cache applies (photo
        // kept in chat history).
        let lingo = context.lingo
        let locale = context.session.locale
        let title = lingo.localize(Location.tavern.titleKey, locale: locale)
        let body  = Self.tavernBody(session: context.session, lingo: lingo)
        let text  = ChatLink.under("<b>\(title)</b>\n\n\(body)", lingo: lingo, locale: locale)
        let inline = tavernEntryKeyboard(lingo: lingo, locale: locale)
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/capital/tavern.jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(inline),
            toUser: context.session,
            bot: context.bot
        )
    }

    // MARK: Entry-screen rendering

    private func tavernEntryKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let menu  = lingo.localize("capital.tavern.button.menu",  locale: locale)
        let dice  = lingo.localize("capital.tavern.button.dice",  locale: locale)
        let darts = lingo.localize("capital.tavern.button.darts", locale: locale)
        // Inline Back-to-capital insurance (see traderMenuKeyboard
        // comment) — re-attaches the reply keyboard if a chain of
        // inline messages caused the client to collapse it.
        let back  = lingo.localize("capital.button.back_to_capital", locale: locale)
        let quest = lingo.localize("quest.button.open", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: menu,  callbackData: "tavern:food"),
             TGInlineKeyboardButton(text: dice,  callbackData: "tavern:dice"),
             TGInlineKeyboardButton(text: darts, callbackData: "tavern:darts")],
            [TGInlineKeyboardButton(text: quest, callbackData: "quest:board:tavern")],
            [TGInlineKeyboardButton(text: back, callbackData: "capital:back")]
        ])
    }

    /// The tavern's description and the innkeeper's greeting — and, while a
    /// holiday's manor is open (2026-10-29), the rumour he passes on after it.
    static func tavernBody(session: User, lingo: Lingo) -> String {
        var body = lingo.localize(Location.tavern.bodyKey, gender: session.gender, locale: session.locale)
        if let event = EventCatalog.openManor() {
            body += "\n\n<i>" + lingo.localize(event.keys.tavern, gender: session.gender, locale: session.locale) + "</i>"
        }
        return body
    }

    private func editToTavernEntry(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let title = lingo.localize(Location.tavern.titleKey, locale: locale)
        let body  = Self.tavernBody(session: context.session, lingo: lingo)
        let text  = ChatLink.under("<b>\(title)</b>\n\n\(body)", lingo: lingo, locale: locale)
        let keyboard = tavernEntryKeyboard(lingo: lingo, locale: locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Menu (food list)

    private func renderTavernMenuBody(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize("capital.tavern.menu_title", locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(session.silver)"
        ])
        return "<b>\(title)</b>\n\n🪙 \(silverLabel)"
    }

    private func tavernMenuKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        for listing in TavernCatalog.food {
            guard let item = ItemCatalog.find(listing.itemId) else { continue }
            let iconPrefix = item.icon.map { "\($0) " } ?? ""
            let name = lingo.localize(item.nameKey, locale: locale)
            // Format: "🥔 Baked Potato · 🪙 20". The tap opens the dish's card;
            // buying is one more tap, on a screen that says what the dish does.
            let label = "\(iconPrefix)\(name) · 🪙 \(listing.priceSilver)"
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "tavern:food:card:\(listing.itemId)")])
        }
        let back = lingo.localize("capital.tavern.button.back", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "tavern:menu")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// The dish's card: what it is, what it restores, what it costs. [Buy]
    /// keeps the old one-tap purchase behind it.
    private func editToTavernFoodCard(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let item = ItemCatalog.find(itemId),
              let listing = TavernCatalog.food.first(where: { $0.itemId == itemId }) else {
            try await editToTavernMenu(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let price = lingo.localize("capital.trader.card.price", locale: locale, interpolations: [
            "price": "🪙 \(listing.priceSilver)"
        ])
        let silver = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(context.session.silver)"
        ])
        let text = ItemCard.body(item: item, lingo: lingo, locale: locale)
            + "\n\n\(price)\n🪙 \(silver)"
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
            // The balance the card shows (2026-12-05): a double tap bought two.
            TGInlineKeyboardButton(text: lingo.localize("capital.trader.card.buy", locale: locale),
                                   callbackData: "tavern:food:buy:\(itemId):\(context.session.silver)"),
            TGInlineKeyboardButton(text: lingo.localize("capital.trader.card.back", locale: locale),
                                   callbackData: "tavern:food")
        ]])
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    private func editToTavernMenu(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderTavernMenuBody(session: context.session, lingo: context.lingo)
        let keyboard = tavernMenuKeyboard(lingo: context.lingo, locale: context.session.locale)
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Dice / Darts wager screens

    private func renderWagerBody(session: User, lingo: Lingo, titleKey: String, subtitleKey: String) -> String {
        let locale = session.locale
        let title = lingo.localize(titleKey, locale: locale)
        let subtitle = lingo.localize(subtitleKey, locale: locale)
        let silverLabel = lingo.localize("capital.trader.silver_balance", locale: locale, interpolations: [
            "silver": "\(session.silver)"
        ])
        return "<b>\(title)</b>\n\n<i>\(subtitle)</i>\n\n🪙 \(silverLabel)"
    }

    private func wagerKeyboard(lingo: Lingo, locale: String, callbackPrefix: String) -> TGInlineKeyboardMarkup {
        var wagerRow: [TGInlineKeyboardButton] = []
        for wager in TavernCatalog.wagerTiers {
            let label = "🪙 \(wager)"
            wagerRow.append(TGInlineKeyboardButton(text: label, callbackData: "\(callbackPrefix):wager:\(wager)"))
        }
        let back = lingo.localize("capital.tavern.button.back", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            wagerRow,
            [TGInlineKeyboardButton(text: back, callbackData: "tavern:menu")]
        ])
    }

    private func editToTavernDice(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderWagerBody(
            session: context.session, lingo: context.lingo,
            titleKey: "capital.tavern.dice_title",
            subtitleKey: "capital.tavern.dice_subtitle"
        )
        let keyboard = wagerKeyboard(lingo: context.lingo, locale: context.session.locale, callbackPrefix: "tavern:dice")
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    private func editToTavernDarts(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let text = renderWagerBody(
            session: context.session, lingo: context.lingo,
            titleKey: "capital.tavern.darts_title",
            subtitleKey: "capital.tavern.darts_subtitle"
        )
        let keyboard = wagerKeyboard(lingo: context.lingo, locale: context.session.locale, callbackPrefix: "tavern:darts")
        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    // MARK: Gambling — two-phase flow (button-driven)
    //
    // Phase 1 — wager tap → `editToWagerConfirm`: shows a "Ready?" screen
    // with [🎲 Кинути кубік] / [🎯 Кинути дротик] + [❌ Скасувати]. No silver
    // movement yet — player can back out for free.
    //
    // Phase 2 — Roll button tap → `runRound`: debits the wager, runs the
    // full bot-driven sequence (player label → player dice → sleep →
    // innkeeper label → innkeeper dice → sleep → result + replay buttons).
    // All dice are bot-sent (Telegram doesn't let bots author messages as
    // the player); the text labels between pairs are how we distinguish
    // whose roll is whose visually.
    //
    // Throw counts: dice = 2 per side (sum 2-12), darts = 1 per side
    // (value 1-6, 6 = bullseye).

    /// Phase 1 — wager taken, show the Ready/Roll confirmation. Host can
    /// be a photo (initial wager screen) or text (result message after a
    /// previous round — handled identically here, edit-in-place either way).
    func editToWagerConfirm(emoji: String, wager: Int, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let gameKind = emoji == "🎲" ? "dice" : "darts"

        let titleKey = emoji == "🎲" ? "capital.tavern.dice_title" : "capital.tavern.darts_title"
        let title = lingo.localize(titleKey, locale: locale)
        // 🪙 + amount pre-built in Swift — Lingo's `%{var}` parser breaks
        // when a supplementary-plane emoji sits next to the variable.
        let wagerLine = lingo.localize("capital.tavern.gamble.wager_taken", locale: locale, interpolations: ["wager": "🪙 \(wager)"])
        let readyPrompt = lingo.localize("capital.tavern.gamble.ready_prompt", locale: locale)
        let text = "<b>\(title)</b>\n\n\(wagerLine)\n\n\(readyPrompt)"

        let rollKey = emoji == "🎲" ? "capital.tavern.gamble.button.roll_dice" : "capital.tavern.gamble.button.roll_dart"
        let rollLabel = lingo.localize(rollKey, locale: locale)
        let cancelLabel = lingo.localize("capital.tavern.gamble.button.cancel", locale: locale)
        // The roll names the round count it is drawn at (`runRound`).
        let round = await EphemeralChatState.shared.tavernRound(telegramId: context.session.telegramId)
        // Cancel goes back to the matching fresh wager view (`tavern:dice` /
        // `tavern:darts` callbacks already do that on tap).
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: rollLabel, callbackData: "tavern:roll:\(gameKind):\(wager):\(round)")],
            [TGInlineKeyboardButton(text: cancelLabel, callbackData: "tavern:\(gameKind)")]
        ])

        await editTraderScreen(messageId: messageId, isPhoto: isPhoto, context: context, text: text, keyboard: keyboard)
    }

    /// Phase 2 — debit the wager and run the full bot-sent rolling
    /// sequence: player label + N dice → sleep → innkeeper label + N dice
    /// → sleep → result message with [🔄 Replay][🔙 Back] buttons. N is 2
    /// for dice, 1 for darts (per design).
    ///
    /// `seenRound` is the round count the tapped button was drawn at
    /// (`EphemeralChatState.tavernRound`, 2026-12-05). A round moves the count,
    /// so the second tap of a double tap — or any older roll button — plays
    /// nothing: a photo host goes back to the stakes, as a round leaves it, and
    /// a text host loses its buttons. Only the newest result replays (the
    /// owner's pick): the one before it loses its buttons when the next is
    /// posted.
    func runRound(emoji: String, wager: Int, seenRound: Int?, hostMessageId: Int, isPhoto: Bool,
                  context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let telegramId = context.session.telegramId
        let chatId = TGChatId.chat(telegramId)

        guard seenRound == (await EphemeralChatState.shared.tavernRound(telegramId: telegramId)) else {
            if isPhoto {
                if emoji == "🎲" {
                    try await editToTavernDice(messageId: hostMessageId, isPhoto: true, context: context)
                } else {
                    try await editToTavernDarts(messageId: hostMessageId, isPhoto: true, context: context)
                }
            } else {
                await stripTavernButtons(messageId: hostMessageId, context: context)
            }
            return
        }

        // Silver could have changed between wager-tap and roll-tap (other
        // expense in a parallel session, etc) — re-validate.
        if context.session.silver < wager {
            let text = lingo.localize("capital.tavern.not_enough_silver", locale: locale, interpolations: [
                "have": "\(context.session.silver)", "need": "\(wager)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
            return
        }

        // Debit now. From this point on the round runs to completion —
        // no cancel mid-roll. Per-user dispatch serialises so the ~10 s
        // sequence below only blocks this player, and the second tap of a
        // double tap waits behind it and finds the count moved.
        await EphemeralChatState.shared.beginTavernRound(telegramId: telegramId)
        context.session.silver -= wager
        try await context.session.saveAndCache(in: context.db)

        let throwCount = emoji == "🎲" ? 2 : 1

        // Every message this round sprays into chat — labels, animated dice,
        // and (below) the result line. We collect their ids and hand them to
        // `TavernCleanupService` for deletion once they age past 24 h.
        // Telegram forbids bots from deleting a dice message in a private
        // chat until it's 24 h old, so the round stays visible as game
        // history and the sweep clears it the moment it becomes deletable.
        var roundMessageIds: [Int] = []

        // Player label + dice.
        let playerLabel = "\(emoji) " + lingo.localize("capital.tavern.gamble.player_throws", locale: locale)
        let playerLabelMsg = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: chatId, text: playerLabel, parseMode: .html
        ))
        roundMessageIds.append(playerLabelMsg.messageId)
        var playerValues: [Int] = []
        for _ in 0..<throwCount {
            let dice = try await context.bot.sendDice(params: TGSendDiceParams(chatId: chatId, emoji: emoji))
            roundMessageIds.append(dice.messageId)
            playerValues.append(dice.dice?.value ?? 1)
        }
        try? await Task.sleep(nanoseconds: 4_000_000_000)

        // Innkeeper label + dice.
        let houseLabel = "\(emoji) " + lingo.localize("capital.tavern.gamble.house_throws", locale: locale)
        let houseLabelMsg = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: chatId, text: houseLabel, parseMode: .html
        ))
        roundMessageIds.append(houseLabelMsg.messageId)
        var houseValues: [Int] = []
        for _ in 0..<throwCount {
            let dice = try await context.bot.sendDice(params: TGSendDiceParams(chatId: chatId, emoji: emoji))
            roundMessageIds.append(dice.messageId)
            houseValues.append(dice.dice?.value ?? 1)
        }
        try? await Task.sleep(nanoseconds: 4_000_000_000)

        // Resolve.
        let playerScore = playerValues.reduce(0, +)
        let houseScore = houseValues.reduce(0, +)
        let outcome = TavernService.resolveWager(playerScore: playerScore, houseScore: houseScore)
        let symbol: String
        let outcomeText: String
        switch outcome {
        case .win:
            context.session.silver += wager * 2
            try await context.session.saveAndCache(in: context.db)
            // Phase 9.2 — the tavernkeeper's "Щаслива рука" job counts outright
            // wins only; a tie pays the stake back but doesn't tick.
            try? await QuestService.record(.gambleWin, for: context.session, on: context.db)
            symbol = "✅"
            outcomeText = lingo.localize("capital.tavern.gamble.outcome_win", locale: locale, interpolations: ["wager": "+🪙 \(wager)"])
        case .lose:
            symbol = "❌"
            outcomeText = lingo.localize("capital.tavern.gamble.outcome_lose", locale: locale, interpolations: ["wager": "−🪙 \(wager)"])
        case .tie:
            context.session.silver += wager
            try await context.session.saveAndCache(in: context.db)
            symbol = "⚪"
            outcomeText = lingo.localize("capital.tavern.gamble.outcome_tie", locale: locale)
        }

        // The record the chat bot's card shows. Best-effort: the silver is
        // already settled, and a hiccup here must not cost the player the result.
        let played: TavernTally.Round
        switch outcome {
        case .win:  played = .win
        case .lose: played = .lose
        case .tie:  played = .tie
        }
        do {
            try await TavernRecord.note(played, wager: wager, game: emoji == "🎲" ? .dice : .darts, for: context.session, on: context.db)
        } catch {
            appState?.logger.error("[TAVERN] a round was not recorded: \(String(reflecting: error))")
        }

        // Score line — different template for 2-throw (dice) vs 1-throw
        // (darts) so the readout matches the game format.
        let scoreLine: String
        if throwCount == 2 {
            scoreLine = lingo.localize("capital.tavern.gamble.score_line_pair", locale: locale, interpolations: [
                "p1": "\(playerValues[0])", "p2": "\(playerValues[1])", "psum": "\(playerScore)",
                "b1": "\(houseValues[0])", "b2": "\(houseValues[1])", "bsum": "\(houseScore)"
            ])
        } else {
            scoreLine = lingo.localize("capital.tavern.gamble.score_line_single", locale: locale, interpolations: [
                "p1": "\(playerValues[0])", "b1": "\(houseValues[0])"
            ])
        }
        // Leading emoji prepended in Swift — the score line carries
        // %{var} interpolations and Lingo's parser breaks on a leading
        // surrogate-pair emoji in the template.
        let resultText = "\(emoji) \(scoreLine)\n\(symbol) \(outcomeText) · 🪙 \(context.session.silver)"

        // Result message carries replay + back buttons; the replay names the
        // round count this round left.
        let replayKind = emoji == "🎲" ? "dice" : "darts"
        let replayLabel = lingo.localize("capital.tavern.gamble.button.replay", locale: locale)
        let backLabel = lingo.localize("capital.tavern.button.back", locale: locale)
        let round = await EphemeralChatState.shared.tavernRound(telegramId: telegramId)
        let resultKeyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: replayLabel, callbackData: "tavern:roll:\(replayKind):\(wager):\(round)"),
            TGInlineKeyboardButton(text: backLabel,   callbackData: "tavern:menu")
        ]])
        let resultMsg = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: chatId,
            text: widenedForButtons(resultText, .inlineKeyboardMarkup(resultKeyboard)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(resultKeyboard)
        ))
        roundMessageIds.append(resultMsg.messageId)

        // Only the newest result replays: the previous one, and a text host
        // whose roll was just used, lose their buttons. Their words stay.
        var spent: Set<Int> = isPhoto ? [] : [hostMessageId]
        if let previous = await EphemeralChatState.shared.swapTavernResult(telegramId: telegramId,
                                                                          messageId: resultMsg.messageId) {
            spent.insert(previous)
        }
        for messageId in spent where messageId != resultMsg.messageId {
            await stripTavernButtons(messageId: messageId, context: context)
        }

        // Record the whole round for the 24 h cleanup sweep. Best-effort —
        // a DB hiccup just means this round lingers a little longer.
        try? await TavernCleanupService.record(messageIds: roundMessageIds, telegramId: context.session.telegramId, on: context.db)

        // For a photo host (initial wager screen) restore the wager view
        // so the player can scroll up and pick a different stake. A text
        // host (the previous result, or a stake's question drawn over one)
        // has already lost its buttons above — the new result message owns
        // replay/back.
        if isPhoto {
            if emoji == "🎲" {
                try await editToTavernDice(messageId: hostMessageId, isPhoto: true, context: context)
            } else {
                try await editToTavernDarts(messageId: hostMessageId, isPhoto: true, context: context)
            }
        }
    }

    /// Takes the buttons off a tavern message and leaves its words — a result
    /// whose replay is spent, or a stake's question already played.
    private func stripTavernButtons(messageId: Int, context: Context) async {
        _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(context.session.telegramId), messageId: messageId,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
    }

    // MARK: Food-purchase result banner

    private func postTavernBuyBanner(result: TavernService.BuyDishResult, itemId: String, context: Context) async {
        let lingo = context.lingo
        let locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        switch result {
        case .success(_, let silver):
            let text = lingo.localize("capital.tavern.bought", locale: locale, interpolations: [
                "item": itemName, "silver": "🪙 \(silver)"
            ])
            await postStatusBanner("✅ \(text)", context: context)
        case .notEnoughSilver(let have, let need):
            let text = lingo.localize("capital.tavern.not_enough_silver", locale: locale, interpolations: [
                "have": "\(have)", "need": "\(need)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
        case .inventoryFull(let free, _):
            let text = lingo.localize("capital.tavern.bag_full", count: free, locale: locale, interpolations: [
                "free": "\(free)"
            ])
            await postStatusBanner("❌ \(text)", context: context)
        case .unknownListing, .stale:
            // A stale buy: the first tap's banner already stands.
            break
        }
    }

    // MARK: - Keyboard

    /// Three keyboards behind one override, picked by `session.capitalStreet`
    /// — which is why the street is a column on `User` and not something an
    /// actor has to be asked for: this is called synchronously, including by
    /// `currentKeyboard(for:)` when a refusal has to carry the keyboard of
    /// the screen the player is actually on.
    ///
    /// The square holds no place of its own. Six rows became three, and each
    /// street has room for two more places before it is back to what one
    /// screen used to carry.
    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        let loc = session.locale
        func button(_ key: String) -> TGKeyboardButton {
            TGKeyboardButton(text: lingo.localize(key, locale: loc))
        }
        let utility = [Commands.inventory.button(for: session, lingo),
                       Commands.profile.button(for: session, lingo)]
        let back = button(Self.backToSquareButtonKey)

        let rows: [[TGKeyboardButton]]
        switch session.capitalStreet.flatMap(Street.init(rawValue:)) {
        case .lower:
            // The errands of an ordinary visit: sell, mend, eat, and the
            // fortune teller, whose 24h cooldown makes her one of them.
            rows = [
                [button(Location.trader.buttonKey), button(Location.master.buttonKey)],
                [button(Location.tavern.buttonKey), button(Location.fortune.buttonKey)],
                // The stable by the gate (2026-11-08, the owner's pick: a third
                // row on Поділ) — the wagon it hires carries what the trader buys.
                [button(Location.stable.buttonKey)],
                utility,
                [back]
            ]
        case .castle:
            // Everything with another player or the Crown on the far side.
            rows = [
                [button(Location.market.buttonKey), button(Location.arena.buttonKey)],
                [button("capital.button.guild"), button(Location.palace.buttonKey)],
                utility,
                [back]
            ]
        case nil:
            // The square: the two roads out of it, the road home and, beside it,
            // Settings (2026-12-06, the owner's pick — the square alone; the
            // streets keep their rows).
            rows = [
                [button(Street.castle.buttonKey), button(Street.lower.buttonKey)],
                utility,
                [button(Self.leaveButtonKey), Commands.settings.button(for: session, lingo)]
            ]
        }
        return TGReplyMarkup.replyKeyboardMarkup(
            TGReplyKeyboardMarkup(keyboard: rows, resizeKeyboard: true)
        )
    }
}
