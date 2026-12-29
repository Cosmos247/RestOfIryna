//
//  MainController.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Main Controller Logic
final class MainController: TGControllerBase, @unchecked Sendable {
    typealias T = MainController

    // MARK: - Controller Lifecycle
    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()]     = onStart
            router[Commands.settings.command()]  = onSettings
            router[Commands.profile.command()]   = onProfile
            router[Commands.explore.command()]   = onExplore
            router[Commands.estate.command()]    = onEstate
            router[Commands.capital.command()]   = onCapital
            router[Commands.inventory.command()] = onInventory

            let cancelLocales = Commands.cancel.buttonsForAllLocales(lingo: lingo)
            for button in cancelLocales { router[button.text] = onCancel }

            let settingsLocales = Commands.settings.buttonsForAllLocales(lingo: lingo)
            for button in settingsLocales { router[button.text] = onSettings }

            let profileLocales = Commands.profile.buttonsForAllLocales(lingo: lingo)
            for button in profileLocales { router[button.text] = onProfile }

            let exploreLocales = Commands.explore.buttonsForAllLocales(lingo: lingo)
            for button in exploreLocales { router[button.text] = onExplore }

            let estateLocales = Commands.estate.buttonsForAllLocales(lingo: lingo)
            for button in estateLocales { router[button.text] = onEstate }

            let capitalLocales = Commands.capital.buttonsForAllLocales(lingo: lingo)
            for button in capitalLocales { router[button.text] = onCapital }

            let inventoryLocales = Commands.inventory.buttonsForAllLocales(lingo: lingo)
            for button in inventoryLocales { router[button.text] = onInventory }

            // Only on screen while a trip is in flight, but registered always —
            // a keyboard left over from a trip that has already landed still
            // sends this text, and the handler answers it properly.
            let turnBackLocales = Commands.turnBack.buttonsForAllLocales(lingo: lingo)
            for button in turnBackLocales { router[button.text] = handleTurnBack }

            router.unmatched                     = unmatched
            router[.callback_query(data: nil)]   = MainController.onCallbackQuery
        }
        await processRouterForEachName(router)
    }

    public func onStart(context: Context) async throws -> Bool {
        await dismissPendingPicker(context: context)
        try await showMainMenu(context: context)
        return true
    }

    private func onCancel(context: Context) async throws -> Bool {
        return try await onStart(context: context)
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }
        return try await onStart(context: context)
    }

    private func onSettings(context: Context) async throws -> Bool {
        await dismissPendingPicker(context: context)
        let settingsController = Controllers.settingsController
        try await settingsController.showSettingsMenu(context: context)
        context.session.routerName = settingsController.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onProfile(context: Context) async throws -> Bool {
        await dismissPendingPicker(context: context)
        try await showProfile(context: context)
        return true
    }

    private func onExplore(context: Context) async throws -> Bool {
        if try await guardedByTravel(context: context, tapped: nil) { return true }
        let controller = Controllers.explorationController
        try await controller.showExploration(context: context)
        return true
    }

    private func onEstate(context: Context) async throws -> Bool {
        // showEstate owns the routerName transition so it can bail out with
        // a "governor away" notice without leaving routerName in the wrong
        // state.
        await dismissPendingPicker(context: context)
        if try await guardedByTravel(context: context, tapped: .estate) { return true }
        try await Controllers.estateController.showEstate(context: context)
        return true
    }

    private func onCapital(context: Context) async throws -> Bool {
        // showCapital owns the routerName transition so it can bail out with
        // a "governor away" notice without leaving routerName in the wrong
        // state.
        await dismissPendingPicker(context: context)
        if try await guardedByTravel(context: context, tapped: .capital) { return true }
        try await Controllers.capitalController.showCapital(context: context)
        return true
    }

    /// Turn around mid-trip. The walk back costs exactly what has been walked
    /// so far, so the button is cheapest the moment it appears and dearest one
    /// step short of arriving.
    ///
    /// A trip that has already landed leaves the button on screen until the
    /// next message replaces the keyboard, so a tap with no trip behind it is
    /// expected rather than exceptional — it just re-draws the hub.
    ///
    /// Internal rather than private because `InventoryController` routes its
    /// own Turn back tap here: the bag renders on an INLINE keyboard, so the
    /// road's reply keyboard survives underneath it and the button stays
    /// tappable on a screen this controller no longer owns. One trip, one
    /// implementation — the alternative was a second copy of the refund math
    /// living in the bag.
    func handleTurnBack(context: Context) async throws -> Bool {
        await dismissPendingPicker(context: context)
        guard let turned = try await TravelService.turnBack(
            for: context.session, on: context.db, bot: context.bot, lingo: context.lingo
        ) else {
            try await showMainMenu(context: context)
            return true
        }
        // A caroler's road back does not turn (2026-12-03): what is left of it,
        // never «turned back» (the review of 2026-12-04).
        if turned.carolLeg == "back" {
            try await CapitalController.showTravelInProgress(context: context, trip: turned)
            return true
        }
        try await CapitalController.showTurnedBack(context: context, trip: turned)
        return true
    }

    /// Returns `true` and posts the countdown banner if the player is
    /// currently on the road between estate and capital. Callers should
    /// short-circuit their own logic when this returns true — the player
    /// can't enter Estate / Capital / Explore while traveling. `tapped` is the
    /// place the button names (nil for Explore): the one they are coming from
    /// adds the way-back hint to the banner.
    private func guardedByTravel(context: Context, tapped: TravelDestination?) async throws -> Bool {
        guard let trip = try await TravelState.current(for: context.session, on: context.db) else { return false }
        try await CapitalController.showTravelInProgress(context: context, trip: trip, tapped: tapped)
        return true
    }

    private func onInventory(context: Context) async throws -> Bool {
        await dismissPendingPicker(context: context)
        let controller = Controllers.inventoryController
        try await controller.showInventory(context: context)
        context.session.routerName = controller.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    public func showMainMenu(context: Context, text: String? = nil) async throws {
        // A RETURN to the hub, never a greeting. Every way back lands here —
        // Settings' Back, `/start` from any screen, a stray word, a Turn back
        // left over from a finished trip — and the default used to be «👋 Вітаю,
        // <нік>!», so the bot said hello each time the player came back from a
        // menu (2026-10-20, the owner's line). Telegram attaches a reply
        // keyboard only to a message with text, so silence is not an option.
        // Registration's last step passes its own text and stays the one hello.
        let text = text ?? context.lingo.localize("main.menu.prompt", locale: context.session.locale)
        // `/start` and every unmatched tap land here, and they can land in the
        // middle of a trip — so this is one of the two paths that has to ask
        // rather than assume, or it would quietly take the Turn back button away.
        let traveling = try await TravelState.current(for: context.session, on: context.db) != nil
        let markup = mainKeyboard(session: context.session, lingo: context.lingo, traveling: traveling)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
    }

    /// The nav keyboard. Explore keeps its slot except on the road, where it is
    /// a dead key — `guardedByTravel` refuses it and answers with the countdown
    /// — so the trip lends that slot to Turn back instead. Same move the combat
    /// keyboard makes when it swaps Flee for Exit in training.
    ///
    /// `traveling` is passed IN rather than looked up: this has to stay
    /// synchronous (it is a `TGControllerBase` override) and the answer lives in
    /// a `travel_state` row. The callers that hold the trip pass true; the three
    /// async entry points that can land mid-trip ask the database (`showMainMenu`,
    /// `/menu`, and the restart broadcast); the rest get the plain keyboard, which
    /// self-heals — one tap on Estate or Capital re-sends the countdown banner,
    /// and that one knows.
    ///
    /// On the road the two place buttons go (2026-12-06, the owner: they did
    /// nothing there but print the countdown). Their handlers stay, so a
    /// keyboard left over from before the trip still answers with it.
    func mainKeyboard(session: User, lingo: Lingo, traveling: Bool = false) -> TGReplyMarkup {
        let first = traveling
            ? Commands.turnBack.button(for: session, lingo)
            : Commands.explore.button(for: session, lingo)
        var rows: [[TGKeyboardButton]] = [[first, Commands.inventory.button(for: session, lingo)]]
        if !traveling {
            rows.append([Commands.estate.button(for: session, lingo), Commands.capital.button(for: session, lingo)])
        }
        rows.append([Commands.profile.button(for: session, lingo), Commands.settings.button(for: session, lingo)])
        let markup = TGReplyKeyboardMarkup(keyboard: rows, resizeKeyboard: true)
        return TGReplyMarkup.replyKeyboardMarkup(markup)
    }

    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        return mainKeyboard(session: session, lingo: lingo)
    }

    // MARK: - Profile Display

    func showProfile(context: Context, editMessageId: Int? = nil) async throws {
        let equipped = try await EquipmentService.equipped(for: context.session, on: context.db)
        // From the database, never the session: the owner credits the column
        // by hand (`ZlatnykService`). A failed read shows no line rather than
        // a profile that never draws.
        let zlatnyks = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        // The Compasses (2026-12-19, the owner's picks): `users.compasses`, never
        // a field of `User`, read the same way — a failed read shows no line.
        let compasses = (try? await CompassService.count(of: context.session.requireID(), on: context.db)) ?? 0
        // The hired wagon (2026-11-08) — read here, rendered as a line below.
        let wagon = try await WagonService.status(for: context.session, on: context.db)
        // The hired Rysak (2026-11-09), the same way.
        let horse = try await HorseService.status(for: context.session, on: context.db)
        // «відновиться за N хв» (2026-11-22, the players' ask): only where the
        // rest runs — the dispatcher's own test, asked again here because the
        // profile opens anywhere — and only while the pool is short.
        let inExpedition = try await ExplorationState.current(for: context.session, on: context.db) != nil
        let onTheRoad = try await TravelState.current(for: context.session, on: context.db) != nil
        var guild: Guild?
        if let guildId = context.session.$guild.id { guild = try await Guild.find(id: guildId, on: context.db) }
        let healSeconds = HealingService.secondsToFull(
            context.session,
            canRest: HealingService.canRest(context.session, inExpedition: inExpedition, onTheRoad: onTheRoad)
        )
        let text = renderProfile(session: context.session, equipped: equipped, zlatnyks: zlatnyks,
                                 compasses: compasses, guild: guild, wagon: wagon,
                                 horse: horse, healSeconds: healSeconds, lingo: context.lingo)
        let keyboard = profileKeyboard(lingo: context.lingo, locale: context.session.locale)

        if let msgId = editMessageId {
            // The profile is a plain message, so text is the right field —
            // but it goes through `editScreen` anyway: an unhandled throw here
            // used to take the whole dispatch down, which the player saw as a
            // tap that did nothing at all.
            await editScreen(
                chatId: .chat(context.session.telegramId),
                messageId: msgId,
                isPhoto: false,
                text: text,
                replyMarkup: keyboard,
                bot: context.bot
            )
        } else {
            let markup = TGReplyMarkup.inlineKeyboardMarkup(keyboard)
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
        }
    }

    private func profileKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        // Phase 9.2 — the quest journal hangs off the profile rather than the
        // capital: it's a read-only status screen the player wants from
        // anywhere, not another capital location.
        let journal = TGInlineKeyboardButton(
            text: lingo.localize("journal.button.open", locale: locale),
            callbackData: "journal:open"
        )
        // Under the journal: the same bubble-editing trick, for the one thing
        // the profile could never show — which slots are filled and how worn
        // what is in them is. The profile's own line names the main hand only.
        let gear = TGInlineKeyboardButton(
            text: lingo.localize("gear.button.open", locale: locale),
            callbackData: "gear:open"
        )
        return TGInlineKeyboardMarkup(inlineKeyboard: [[journal], [gear]])
    }

    // MARK: - Equipment sheet
    //
    // Every slot an item can currently occupy, whether or not one does, with
    // the wear of what is in it. Durability lives on the inventory row and had
    // only ever been visible in the item's detail card and on the Master's
    // repair list — so a player could walk into the wilderness with broken
    // armour without a screen that would have told them.

    /// Slot order and glyph. Fixed here rather than derived from
    /// `EquipmentSlot.allCases` so the sheet reads head-to-foot then hands,
    /// which is how a person checks their own kit.
    /// The two accessory slots are deliberately absent: nothing in the game can
    /// fill them yet, so they were two permanent "(empty)" lines teaching the
    /// player nothing. Restoring them is this array plus their two locale keys.
    private static let gearSheetSlots: [(slot: EquipmentSlot, icon: String)] = [
        (.helmet, "🪖"), (.chest, "🧥"), (.legs, "👖"), (.boots, "🥾"),
        (.mainHand, "🗡"), (.offHand, "🛡")
    ]

    /// One outcome's wear as the sheet says it, read through `WearMath.shape`:
    /// a whole budget is its number («втеча — 1»), a fraction below one a
    /// chance («1 очко з шансом 50%»), anything else both. The percent sign
    /// rides in the value — no template in the locales carries a bare `%`.
    private static func wearPhrase(_ event: GearConditionService.WearEvent, lingo: Lingo, locale: String) -> String {
        let shape = WearMath.shape(of: event.budget)
        guard shape.chancePercent > 0 else { return String(shape.always) }
        let percent = "\(shape.chancePercent)%"
        if shape.always == 0 {
            return lingo.localize("gear.wear.chance", locale: locale, interpolations: ["percent": percent])
        }
        return lingo.localize("gear.wear.whole_or_more", locale: locale, interpolations: [
            "whole": String(shape.always), "more": String(shape.always + 1), "percent": percent
        ])
    }

    func showGear(context: Context, editMessageId: Int) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let equipped = try await EquipmentService.equipped(for: context.session, on: context.db)

        var lines = ["🛡 <b>" + lingo.localize("gear.title", locale: locale) + "</b>", ""]
        for (slot, icon) in Self.gearSheetSlots {
            let label = lingo.localize("profile.equipped.\(slot.rawValue)", locale: locale)
            guard let entry = equipped[slot], let item = ItemCatalog.find(entry.itemId) else {
                lines.append("\(icon) \(label): <i>\(lingo.localize("profile.equipped.empty", locale: locale))</i>")
                continue
            }
            let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: entry.tier), locale: locale)
            // The weapon's own icon in the main hand (2026-10-09), as in the
            // profile's line; the slot glyph stays for the armour and for an
            // empty hand.
            let shown = slot == .mainHand ? (item.icon ?? icon) : icon
            let enchant = entry.enchantLevel > 0 ? " +\(entry.enchantLevel)" : ""
            // Wear only for the slots a fight actually wears, and only once the
            // row carries a maximum: a "0/0" would read as broken.
            var condition = ""
            if GearConditionService.durableSlots.contains(slot.rawValue), entry.maxDurability > 0 {
                let warn = entry.durability == 0 ? " ⚠️" : ""
                condition = " · \(entry.durability)/\(entry.maxDurability)\(warn)"
            }
            lines.append("\(shown) \(label): <b>\(name)</b>\(enchant)\(condition)")
        }
        // How the kit wears (2026-10-24, the owner's sample): always under the
        // list, where the player is looking at the worn pieces. Every number is
        // read from what the game runs on — the wear budget, the shave — so a
        // `/reload` that moves one cannot leave the sheet describing the old rule.
        lines.append("")
        lines.append("🔧 <b>" + lingo.localize("gear.wear.title", locale: locale) + "</b>")
        lines.append(lingo.localize("gear.wear.fights", locale: locale, interpolations: [
            "win": Self.wearPhrase(.victory, lingo: lingo, locale: locale),
            "flee": Self.wearPhrase(.flee, lingo: lingo, locale: locale),
            "death": Self.wearPhrase(.defeat, lingo: lingo, locale: locale)
        ]))
        lines.append(lingo.localize("gear.wear.after", locale: locale, interpolations: [
            "shave": String(GearConditionService.repairMaxShave)
        ]))

        let back = TGInlineKeyboardButton(
            text: lingo.localize("journal.button.back", locale: locale),
            callbackData: "gear:back"
        )
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: editMessageId,
            isPhoto: false,
            text: lines.joined(separator: "\n"),
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [[back]]),
            bot: context.bot
        )
    }

    // MARK: - Quest Journal (Phase 9.2)
    //
    // Read-only digest of today's three capital jobs — what they are, how far
    // along each one is, what it pays. Nothing is claimable here: turn-in
    // stays at the NPC who gave the job, so the journal can never become a
    // remote-control for the capital.

    func showJournal(context: Context, editMessageId: Int) async throws {
        let text = try await renderJournal(context: context)
        let locale = context.session.locale
        // The pinned recipes (2026-10-10), above the boards and always shown —
        // at 0 too, so a player learns the notes exist. Counted through `live`,
        // which drops the finished ones first.
        let notes = try await RecipeNoteService.live(for: context.session, on: context.db)
        let recipes = RecipeNoteDisplay.journalButton(count: notes.count, lingo: context.lingo, locale: locale)
        // The boards open from here and return here, over the same bubble —
        // profile → journal → leaderboard is three screens and one message.
        let boards = TGInlineKeyboardButton(
            text: "🏆 " + context.lingo.localize("leaderboard.title", locale: locale),
            callbackData: "lb:\(LeaderboardBoard.level.slug)"
        )
        let back = TGInlineKeyboardButton(
            text: context.lingo.localize("journal.button.back", locale: locale),
            callbackData: "journal:back"
        )
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: editMessageId,
            isPhoto: false,
            text: text,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [[recipes], [boards], [back]]),
            bot: context.bot
        )
    }

    // MARK: - Recipe notes (2026-10-10)
    //
    // The price cards the player pinned with «📌 У нотатник», priced afresh on
    // every draw (`RecipeNoteDisplay`) — so the answer to "what does the next
    // reforge take?" is in the journal instead of a ride to the capital, which
    // is what the player who asked for it was making. Read-only like the
    // journal, apart from each note's «❌».

    func showRecipeNotes(context: Context, editMessageId: Int) async throws {
        let notes = try await RecipeNoteService.live(for: context.session, on: context.db)
        let stock = notes.isEmpty ? [:] : try await CraftingService.stock(for: context.session, on: context.db)
        // A plot note is priced at the player's next plot; read only when one is open.
        let plotNumber = notes.contains { $0.kind == .plot }
            ? try await PlotService.nextPlotNumber(for: context.session, on: context.db) : 1
        // A hired wagon rides to town with the player (2026-11-08), so the
        // Master's and the fortune teller's notes count its cargo beside the bag
        // while it is with them — what their cards will count when the player
        // gets there.
        var wagon: [String: Int] = [:]
        if let userId = context.session.id,
           let status = try await WagonService.status(for: context.session, on: context.db), status.ridesAlong {
            for pile in try await WagonService.cargo(for: userId, on: context.db) { wagon[pile.itemId, default: 0] += pile.quantity }
        }
        let screen = RecipeNoteDisplay.screen(notes: notes, user: context.session, stock: stock, wagon: wagon,
                                              plotNumber: plotNumber, lingo: context.lingo, locale: context.session.locale)
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: editMessageId,
            isPhoto: false,
            text: screen.text,
            replyMarkup: screen.keyboard,
            bot: context.bot
        )
    }

    // MARK: - Leaderboards (2026-09-12)
    //
    // Five boards behind the journal (four all-time, wealth a reading of now),
    // rendered as tabs that redraw the same message. Read-only by the same rule
    // the journal follows: a screen that shows standings must not become
    // somewhere to spend anything.
    //
    // Paged since 2026-10-17, ten rows a page: `lb:<board>` is a tab and opens
    // page 1, `lb:<board>:<page>` turns a page. A tab button left in chat from
    // before paging is the first form, so it still opens the board's first page.
    //
    // The word in the UI is «Рейтинги»; everything in code says Leaderboard,
    // because `rating` already means crit / dodge / accuracy here.

    func showLeaderboard(context: Context, board: LeaderboardBoard, page: Int = 1, editMessageId: Int) async throws {
        if board == .guilds {
            let guilds = try await LeaderboardService.guilds(page: page, for: context.session, on: context.db)
            await editScreen(
                chatId: .chat(context.session.telegramId), messageId: editMessageId, isPhoto: false,
                text: renderGuildBoard(guilds.rows, lingo: context.lingo, locale: context.session.locale),
                replyMarkup: leaderboardKeyboard(active: board, page: guilds.page, pageCount: guilds.pageCount,
                                                 lingo: context.lingo, locale: context.session.locale),
                bot: context.bot
            )
            return
        }
        let view = try await LeaderboardService.view(board, page: page, for: context.session, on: context.db)
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: editMessageId,
            isPhoto: false,
            text: renderLeaderboard(view, board: board, lingo: context.lingo, locale: context.session.locale),
            replyMarkup: leaderboardKeyboard(active: board, page: view.page, pageCount: view.pageCount,
                                             lingo: context.lingo, locale: context.session.locale),
            bot: context.bot
        )
    }

    /// Two rows of tabs, the page row when the board has more than one page,
    /// and a way back. The active board keeps its button — Telegram cannot grey
    /// one out, and removing it would make the grid jump under the thumb — so
    /// it is marked instead. The arrows wrap round for the same reason: an arrow
    /// that vanished at either end would move the row under the thumb too. The
    /// middle button only says where you are; a tap redraws the same page.
    private func leaderboardKeyboard(active: LeaderboardBoard, page: Int, pageCount: Int,
                                     lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        func tab(_ board: LeaderboardBoard) -> TGInlineKeyboardButton {
            let name = lingo.localize(board.titleKey, locale: locale)
            let label = board == active ? "· \(board.icon) \(name) ·" : "\(board.icon) \(name)"
            return TGInlineKeyboardButton(text: label, callbackData: "lb:\(board.slug)")
        }
        func turn(_ label: String, to target: Int) -> TGInlineKeyboardButton {
            TGInlineKeyboardButton(text: label, callbackData: "lb:\(active.slug):\(target)")
        }
        let back = TGInlineKeyboardButton(
            text: lingo.localize("leaderboard.button.back", locale: locale),
            callbackData: "lb:back"
        )
        // 🪙 Багатство on a row of its own (2026-10-17, the owner's pick), so the
        // four tabs above it keep the places a thumb already knows.
        var rows = [
            [tab(.level), tab(.honor)],
            [tab(.depth), tab(.distance)],
            // The guilds' beside it since 2026-12-27.
            [tab(.wealth), tab(.guilds)]
        ]
        // A holiday's flask (2026-10-29), while one is open (2026-11-02) — on a
        // row of its own under the five, so none of them moves under the thumb.
        if LeaderboardBoard.blood.isShown() {
            rows.append([tab(.blood)])
        }
        if pageCount > 1 {
            rows.append([
                turn("◀️", to: LeaderboardPaging.previous(page, pageCount: pageCount)),
                turn("\(page)/\(pageCount)", to: page),
                turn("▶️", to: LeaderboardPaging.next(page, pageCount: pageCount))
            ])
        }
        rows.append([back])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// «1. 🐺 [ВВК] Вовки» (2026-12-27, `spec-guild-house.md` §7) — the name
    /// and its signs alone, the owner's word. No medals: the order is only who was founded first. The
    /// viewer's own guild is bold, as the viewer is on the other boards.
    private func renderGuildBoard(_ rows: [GuildBoardRow], lingo: Lingo, locale: String) -> String {
        let board = LeaderboardBoard.guilds
        var lines = ["🏆 <b>\(lingo.localize("leaderboard.title", locale: locale))</b> · \(board.icon) <b>\(lingo.localize(board.titleKey, locale: locale))</b>",
                     "<i>\(lingo.localize(board.subtitleKey, locale: locale))</i>", ""]
        if rows.isEmpty { lines.append("<i>" + lingo.localize("leaderboard.guilds_empty", locale: locale) + "</i>") }
        for row in rows {
            let tag = row.tag.isEmpty ? "" : "[\(TelegramHTML.escaped(row.tag))] "
            let name = TelegramHTML.escaped(row.name)
            lines.append("\(row.place). \(row.emblem) \(tag)" + (row.isViewers ? "<b>\(name)</b>" : name))
        }
        return lines.joined(separator: "\n")
    }

    private func renderLeaderboard(_ view: LeaderboardView, board: LeaderboardBoard,
                                   lingo: Lingo, locale: String) -> String {

        // 🏆 and the board icon are prepended in Swift, never placed in a
        // template ahead of a `%{}` — Lingo drops interpolations that follow a
        // multi-UTF-16 emoji.
        var lines = ["🏆 <b>\(lingo.localize("leaderboard.title", locale: locale))</b> · \(board.icon) <b>\(lingo.localize(board.titleKey, locale: locale))</b>",
                     "<i>\(lingo.localize(board.subtitleKey, locale: locale))</i>",
                     ""]

        if view.rows.isEmpty {
            lines.append("<i>" + lingo.localize("leaderboard.empty", locale: locale) + "</i>")
            return lines.joined(separator: "\n")
        }

        for entry in view.rows {
            lines.append(leaderboardRow(entry, board: board, youLabel: nil, lingo: lingo, locale: locale))
        }

        // The viewer's own line, below a rule — on every page they are not
        // listed on. Printing them twice would read as two players.
        if let mine = view.viewer, !view.viewerOnPage {
            lines.append("")
            lines.append("— — — — —")
            lines.append(leaderboardRow(mine, board: board,
                                        youLabel: lingo.localize("leaderboard.you", locale: locale),
                                        lingo: lingo, locale: locale))
        } else if view.viewer == nil {
            lines.append("")
            lines.append("— — — — —")
            lines.append("<i>" + lingo.localize("leaderboard.unranked.\(board.rawValue)", locale: locale) + "</i>")
        }
        return lines.joined(separator: "\n")
    }

    /// One board row. `youLabel` replaces the name when this is the viewer's
    /// own line under the rule.
    private func leaderboardRow(_ entry: LeaderboardEntry, board: LeaderboardBoard, youLabel: String?,
                                lingo: Lingo, locale: String) -> String {
        let place: String
        switch entry.rank {
        case 1:  place = "🥇"
        case 2:  place = "🥈"
        case 3:  place = "🥉"
        default: place = "\(entry.rank)."
        }
        var value = "\(entry.value)"
        if let unitKey = board.unitKey {
            value += " " + lingo.localize(unitKey, locale: locale)
        }
        let name = youLabel ?? entry.name
        // The viewer's row is bold wherever it appears, including inside the
        // top ten — the number a player came for should not need hunting.
        // The class before the name (2026-12-19): «🥇 🏹 Teren — 11», «23. ⚔️ Ви —
        // 6» — outside the bold, which marks only the viewer's name.
        // The guild's tag stands between them since 2026-12-27: «🥇 🏹 [ВВК] Teren — 11».
        let shown = entry.prefix + (entry.isViewer ? "<b>\(name)</b>" : name)
        // A board that keeps other players' numbers private prints their place
        // and name only; the viewer's own row still carries theirs.
        guard entry.isViewer || board.showsOthersValues else { return "\(place) \(shown)" }
        return "\(place) \(shown) — \(value)"
    }

    private func renderJournal(context: Context) async throws -> String {
        let lingo = context.lingo
        let locale = context.session.locale

        // Title carries "намісник/намісниця" — gendered in uk, so it goes
        // through the gender overload (`.m`/`.f` in uk.json, plain key in en).
        var lines = ["📓 <b>" + lingo.localize("journal.title", gender: context.session.gender, locale: locale) + "</b>",
                     "<i>" + lingo.localize("journal.subtitle", locale: locale) + "</i>"]

        // The King's decree goes first, and it is the only thing here a player
        // can see before they have ever reached the capital — decrees 1 and 2
        // are walkable from the estate, and without this screen nothing would
        // tell them so.
        //
        // READ-ONLY, like everything else on this screen. The rule above the
        // NPC blocks holds for the Crown too: turn-in happens where the work
        // was given out, so the journal can never become a remote control for
        // the capital. It costs the player nothing — the chain is linear and
        // the third decree is "present yourself at the palace", so the first
        // three are turned in there in one visit anyway.
        if let standing = try await KingService.standing(for: context.session, on: context.db) {
            lines.append("")
            lines.append("👑 <b>" + lingo.localize("king.journal.title", locale: locale) + "</b>")
            lines.append(KingCard.block(standing, for: context.session, lingo: lingo, locale: locale))
            // ✅, not 💰: the reward line right above already carries the
            // gift, and two of them in a row read as one muddled sentence.
            if standing.isComplete {
                lines.append("✅ " + lingo.localize("king.journal.ready", locale: locale))
            }
        }

        for npc in QuestNPC.allCases {
            let status = try await QuestService.status(for: context.session, npc: npc, on: context.db)
            let npcLabel = lingo.localize("capital.button.\(npc.rawValue)", locale: locale)
            let questTitle = lingo.localize(status.def.titleKey, locale: locale)
            let reward = "💰 " + Self.rewardPhrase(status.reward, lingo: lingo, locale: locale)

            // One heading line per NPC, then the job in the board's own
            // sentence — `CapitalController.questRequirementLine`, so the two
            // screens cannot phrase one job two ways. No progress bar: none on
            // any screen since 2026-11-15 (the owner), the board's included.
            // The quoted description went with the old layout —
            // it said which item and how many, which the requirement line now
            // says itself.
            var block = ["", "<b>\(npcLabel)</b> — 🪶 \(questTitle)"]
            if status.claimed {
                block.append("✅ " + lingo.localize("journal.status.claimed", locale: locale))
            } else if !status.accepted {
                // An offer is read at the NPC; the journal only says it waits.
                block.append("📜 " + lingo.localize("journal.status.not_taken", locale: locale) + " · " + reward)
            } else {
                var requirement = CapitalController.questRequirementLine(status, lingo: lingo, locale: locale)
                if status.isActionable {
                    requirement += " — " + lingo.localize("journal.status.ready_short", locale: locale)
                }
                block.append(requirement)
                block.append(RequirementLine.blockIndent + reward)
            }
            // Same line the board carries: a job from an earlier day is why this
            // NPC has nothing new on offer.
            if status.carried {
                block.append("🔒 " + lingo.localize("quest.locked", locale: locale))
            }
            lines.append(contentsOf: block)
        }

        lines.append("")
        lines.append("🕛 " + lingo.localize("journal.resets_in", locale: locale, interpolations: [
            "time": Countdown.format(GameDay.secondsUntilNextRollover(), lingo: lingo, locale: locale)
        ]))
        lines.append("<i>" + lingo.localize("journal.hint", locale: locale) + "</i>")
        return lines.joined(separator: "\n")
    }

    /// Same reward formatting the capital quest board uses — one source so the
    /// journal and the board can never disagree about what a job pays.
    private static func rewardPhrase(_ reward: QuestReward, lingo: Lingo, locale: String) -> String {
        CapitalController.rewardPhrase(reward, lingo: lingo, locale: locale)
    }

    // MARK: - Profile Rendering

    private func renderProfile(session: User, equipped: [EquipmentSlot: InventoryEntry], zlatnyks: Int,
                               compasses: Int, guild: Guild? = nil,
                               wagon: WagonService.Status? = nil, horse: HorseService.Status? = nil,
                               healSeconds: Double? = nil, lingo: Lingo) -> String {
        let nickname = session.nickname ?? ""
        let cls = CharacterClass(rawValue: session.characterClass ?? "") ?? .warrior
        let className = lingo.localize("registration.class.\(cls.rawValue)", locale: session.locale)
        let estate = session.estateName ?? "?"
        let level = session.level
        let xp = session.xp
        let xpMax = session.xpToNextLevel
        let isMaxLevel = level >= User.maxLevel
        let hp = session.hp, maxHp = session.effectiveMaxHp
        let vigor = session.vigor, maxVigor = session.maxVigor
        let atk = session.effectiveAttack, def = session.effectiveDefense
        // All three rating stats print the RATING, and none of them prints a
        // `%`. This line used to read `12%` beside `effectiveCrit`, which is a
        // rating and never was a percentage: +5 crit is 4.16% at level 1 and
        // 1.35% at the cap, so the label was roughly true at the start and
        // threefold wrong at the end — the same rot a flat bonus has.
        //
        // Dropping the sign rather than converting keeps every screen in ONE
        // unit: an item grants a rating, the level-up banner reports the rating
        // gained, and this sheet shows the rating held, so all three add up
        // against each other. Printing what a rating is WORTH
        // (`CombatService.critPercent` and friends, which exist) is deferred
        // rather than rejected — and if it comes back, it belongs BESIDE the
        // rating, not instead of it, because the banner cannot follow: the
        // percentage falls on 26% of level-ups and a celebration screen must
        // not report a loss.
        let crit = session.effectiveCrit, dodge = session.effectiveDodge, acc = session.effectiveAccuracy
        // The noun agrees with the number through `unit.silver` (.one/.few/.many
        // in uk), the key the expedition reports already used. The profile had a
        // key of its own, a fixed «срібників», so every balance ending in 1–4
        // read wrong: «7262 срібників», «202 срібників» (2026-10-11).
        let silver = session.silver
        // The zlatnyks sit under the silver, and only while there are any
        // (the owner's pick, 2026-10-11): nothing reminds a free player of the
        // shop. 🟡, because 🪙 is the silver's and 👑 the palace's.
        let zlatnykLine = zlatnyks > 0
            ? "\n🟡 \(zlatnyks) " + lingo.localize("unit.zlatnyk", count: zlatnyks, locale: session.locale)
            : ""
        // The Compasses under the zlatnyks (2026-12-19, the owner's picks): «🧭 2
        // компаси», a balance like the two above it, and only while there are
        // any — the zlatnyks' own rule. Not in the bag: a death would take it.
        let compassLine = compasses > 0
            ? "\n🧭 \(compasses) " + lingo.localize("unit.compass", count: compasses, locale: session.locale)
            : ""
        let starvingSuffix = VigorService.isStarving(session) ? " · " + lingo.localize("vigor.starving", locale: session.locale) : ""
        // The rest's timer beside the HP, in whole minutes rounded up (the
        // owner, 2026-11-22: no seconds, no «повне»), so a player who comes back
        // when told finds the pool full. Nothing while full or away.
        let healSuffix = healSeconds.map { seconds in
            " · " + lingo.localize("profile.health.heals_in", locale: session.locale, interpolations: [
                "time": Countdown.format(HealingMath.minutesToFull(seconds: seconds) * 60,
                                         lingo: lingo, locale: session.locale)
            ])
        } ?? ""

        // Main-hand line. Empty string if nothing equipped.
        let mainHandLabel = lingo.localize("profile.equipped.main_hand", locale: session.locale)
        let mainHandName: String
        // The weapon's OWN icon — 🗡 sword, 🏹 bow, 🪄 staff — the one the bag
        // and the workshop already print (2026-10-09). A fixed 🗡 told an archer
        // and a mage they were holding a sword. 🗡 stays for an empty hand.
        var mainHandIcon = "🗡"
        if let entry = equipped[.mainHand], let item = ItemCatalog.find(entry.itemId) {
            // Tiered weapons resolve through ItemDisplay so the profile shows
            // "Sharpened Sword" etc. once the player upgrades.
            mainHandName = lingo.localize(ItemDisplay.nameKey(for: item, tier: entry.tier), locale: session.locale)
            mainHandIcon = item.icon ?? mainHandIcon
        } else {
            mainHandName = lingo.localize("profile.equipped.empty", locale: session.locale)
        }
        let mainHandLine = "\(mainHandIcon) \(mainHandLabel): \(mainHandName)"

        // Phase 6.4 — active fortune line. Renders when the
        // player has an unexpired tarot draw. 🔮 prefixed in Swift (Lingo
        // template parser breaks on leading supplementary-plane emoji + var).
        let fortuneLine: String?
        if let cardId = session.activeFortuneCardId,
           let card = FortuneCatalog.find(cardId),
           let secondsLeft = session.fortuneSecondsRemaining() {
            let cardName = lingo.localize(card.nameKey, locale: session.locale)
            // Same generated description the fortune screen prints, from the
            // same helper — a card must not read one way in the capital and
            // another here.
            let effects = card.effect.hasDurationEffect
                ? FortuneDisplay.effectLine(for: card.effect, lingo: lingo, locale: session.locale)
                : FortuneDisplay.oneShotLine(for: session, lingo: lingo, locale: session.locale)
            if card.effect.hasDurationEffect {
                let countdown = Countdown.format(secondsLeft, lingo: lingo, locale: session.locale)
                fortuneLine = "🔮 \(cardName) · \(countdown)\n\(effects)"
            } else {
                // One-shot: the stamped expiry is not an effect, so no clock.
                fortuneLine = "🔮 \(cardName) · \(effects)"
            }
        } else {
            fortuneLine = nil
        }

        let l = lingo
        let loc = session.locale
        // «🐺 Гільдія «Вовки» [ВВК] · Ватажок» under the estate (2026-12-29, the
        // owner's pick), and nothing without a guild.
        let guildLine = guild.map { guild in
            "\n\(guild.emblem) \(l.localize("profile.guild", locale: loc)) «\(TelegramHTML.escaped(guild.name))»"
                + "\(Controllers.guildController.tagSuffix(guild.tag)) · \(Controllers.guildController.rankName(session, lingo: l, locale: loc))"
        } ?? ""
        let xpBlock: String
        if isMaxLevel {
            xpBlock = "📖 \(l.localize("profile.xp", locale: loc)): \(l.localize("profile.xp.max", locale: loc))"
        } else {
            xpBlock = """
            📖 \(l.localize("profile.xp", locale: loc)): \(xp)/\(xpMax)
            \(emojiBar(xp, xpMax, fill: "🟦"))
            """
        }
        let body = """
        \(cls.icon()) <b>\(nickname)</b> — \(className)
        ✨ \(l.localize("profile.level", locale: loc)) \(level)

        \(xpBlock)

        ❤️ \(l.localize("profile.health", locale: loc)): \(hp)/\(maxHp)\(healSuffix)
        \(emojiBar(hp, maxHp, fill: "🟥"))

        🍖 \(l.localize("profile.vigor", locale: loc)): \(vigor)/\(maxVigor)\(starvingSuffix)
        \(emojiBar(vigor, maxVigor, fill: "🟧"))

        ⚔️ \(l.localize("profile.attack", locale: loc)): \(atk)    🛡 \(l.localize("profile.defense", locale: loc)): \(def)
        🎯 \(l.localize("profile.accuracy", locale: loc)): \(acc)    💨 \(l.localize("profile.dodge", locale: loc)): \(dodge)
        💥 \(l.localize("profile.crit", locale: loc)): \(crit)

        \(mainHandLine)
        🪙 \(silver) \(l.localize("unit.silver", count: silver, locale: loc))\(zlatnykLine)\(compassLine)
        🏰 \(l.localize("profile.estate", locale: loc)) «\(estate)»\(guildLine)
        """

        // Append the fortune line last, so the cosmetic "today's card"
        // stands out from the structural stats. Сонна настоянка sits under it
        // (2026-11-07, the owner): no clock runs on it and nothing else on the
        // screen would say that it is working.
        var text = body
        if let fl = fortuneLine {
            text += "\n\(fl)"
        }
        // Міцна настоянка чебрецю reads like a card: its name and clock, then
        // what it does, in the card's own words.
        if let left = session.vigorThriftSecondsRemaining(),
           let item = ItemCatalog.all.first(where: { $0.vigorThrift != nil }) {
            text += "\n🌿 \(l.localize(item.nameKey, locale: loc)) · "
                + Countdown.format(left, lingo: l, locale: loc)
                + "\n🍖 " + VigorDisplay.spare(percent: session.vigorThriftPercent, lingo: l, locale: loc)
        }
        if session.sleepWard {
            text += "\n🌸 " + l.localize("profile.sleep_ward", locale: loc)
        }
        // The hired wagon (2026-11-08, `spec-wagon.md` §4): «🫏 Віз: 150/200 ·
        // ще 2год 41хв», or «· оренда скінчилась» while a remainder waits on it.
        if let wagon {
            text += "\n" + WagonDisplay.statusLine(wagon, lingo: l, locale: loc)
        }
        // «🐴 Рисак: ще 2год 58хв» while its hire runs (`spec-horse.md` §3.4).
        if let horse {
            text += "\n" + HorseDisplay.statusLine(horse, lingo: l, locale: loc)
        }
        return text
    }

    // MARK: - Bar Helper

    private func emojiBar(_ current: Int, _ max: Int, length: Int = 10, fill: String = "🟩", empty: String = "⬛") -> String {
        let filled = max > 0 ? Int(Double(current) / Double(max) * Double(length)) : 0
        return String(repeating: fill, count: filled) + String(repeating: empty, count: length - filled)
    }
}

// MARK: - Callback Queries Processing
extension MainController {
    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let message = query.message else { return false }
        guard let data = query.data else { return false }

        // The two profile sub-screens — the quest journal and the equipment
        // sheet. Each opens over the profile message and returns to it; every
        // direction edits the same bubble, so the player never collects a stack
        // of profile screens.
        if data == "journal:open" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await Controllers.mainController.showJournal(context: context, editMessageId: message.messageId)
            return true
        }
        if data == "gear:open" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await Controllers.mainController.showGear(context: context, editMessageId: message.messageId)
            return true
        }
        // Leaderboard tabs and pages. `lb:back` returns to the journal rather
        // than the profile, so the chain the player walked in on is the chain
        // they walk back out of.
        if data.hasPrefix("lb:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let parts = data.dropFirst(3).split(separator: ":", maxSplits: 1)
            if let slug = parts.first, let asked = LeaderboardBoard.from(slug: String(slug)) {
                // A board without a tab now — the «🩸» of a closed holiday —
                // opens the first board instead of an empty one.
                let board = asked.isShown() ? asked : .level
                // A tab carries no page and opens page 1; the service clamps a
                // page the board no longer has.
                let page = board == asked && parts.count > 1 ? Int(parts[1]) ?? 1 : 1
                try await Controllers.mainController.showLeaderboard(context: context, board: board, page: page,
                                                                     editMessageId: message.messageId)
            } else {
                try await Controllers.mainController.showJournal(context: context, editMessageId: message.messageId)
            }
            return true
        }
        if data == "gear:back" || data == "journal:back" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await Controllers.mainController.showProfile(context: context, editMessageId: message.messageId)
            return true
        }
        // The pinned recipes behind the journal, over the same bubble; the way
        // back is `journal:open`. A note's «❌» answers with the card's own
        // toast once it actually removed something.
        if data == "notes:open" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await Controllers.mainController.showRecipeNotes(context: context, editMessageId: message.messageId)
            return true
        }
        if data.hasPrefix("notes:del:") {
            var removed = false
            do {
                if let id = UUID(uuidString: String(data.dropFirst("notes:del:".count))) {
                    removed = try await RecipeNoteService.remove(id, for: context.session, on: context.db)
                }
            } catch {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                throw error
            }
            let toast = removed ? context.lingo.localize("notes.toast.unpinned", locale: context.session.locale) : nil
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast))
            try await Controllers.mainController.showRecipeNotes(context: context, editMessageId: message.messageId)
            return true
        }

        // Exploration-related callbacks can land in main's router when the
        // passive-expedition scheduler pushes a report while the player is
        // viewing the main menu (routerName = "main" at that point). Forward
        // them to the exploration controller so its full cleanup runs —
        // otherwise the default below would just nuke the inline message and
        // leave the state row behind, causing a duplicate delivery on the
        // next Explore tap.
        if data.hasPrefix("explore:") {
            return try await ExplorationController.onCallbackQuery(context: context)
        }
        // Phase 5.1: training mode keeps routerName at whatever the player
        // was in (typically "main" or "estate") so reply-keyboard nav stays
        // unblocked. The combat inline buttons fire `combat:*` callbacks that
        // need to reach `CombatController.onCallbackQuery` from any router.
        if data.hasPrefix("combat:") {
            return try await CombatController.onCallbackQuery(context: context)
        }
        // Arena invite buttons can reach here if the challenged player is at the
        // main hub when they answer — forward to the ArenaController.
        if data.hasPrefix("arena:") {
            return try await ArenaController.onCallbackQuery(context: context)
        }
        // A trade's buttons, from a screen that is not the capital's (2026-12-08):
        // the invite and the trade's own screen are tapped from the Guildhall, the
        // Arena, Settings or the road. Never through the capital's whole
        // `onCallbackQuery`, which hands what it does not know back here.
        if data.hasPrefix("trade:"),
           try await CapitalController.onTradeFromElsewhere(data, query: query, message: message, context: context) {
            return true
        }
        // «🐎 Верхи» / «🫏 З возом» at the estate's door (2026-11-08): the player
        // may be on any router when they answer.
        if data.hasPrefix(CapitalController.roadCallbackPrefix) {
            try await CapitalController.onRoadCallback(data, query: query, message: message, context: context)
            return true
        }
        // The road card's «⏳ Статус» (2026-12-14): a popup with the time left,
        // from whichever screen the player has opened on the road.
        if data == CapitalController.tripStatusCallback {
            try await CapitalController.onTripStatus(query: query, message: message, context: context)
            return true
        }
        // A holiday's «🩸 Взяти флягу» under the palace's reveal (2026-10-30).
        // Taken wherever it is tapped while the manor is open, so it is claimed
        // here, where every router's unknown callbacks arrive — the default
        // below would delete the scribe's words.
        if data.hasPrefix(CapitalController.flaskCallbackPrefix) {
            try await CapitalController.onFlaskCallback(data, query: query, message: message, context: context)
            return true
        }
        // A holiday's prize (2026-11-01): claimed here for the same reason —
        // the King's words must not be deleted by the default below.
        if data.hasPrefix(CapitalController.rewardCallbackPrefix) {
            try await CapitalController.onRewardCallback(data, query: query, message: message, context: context)
            return true
        }
        // The caroler at the host's window (2026-12-06), from any screen.
        if data.hasPrefix(carolSingPrefix) {
            try await onCarolSingCallback(data, query: query, message: message, context: context)
            return true
        }
        // «💛 Донат»'s packs and terms (2026-12-04, `spec-stars.md`): the
        // player may have left ⚙️ Налаштування before tapping, and the default
        // below would delete the shop.
        if data.hasPrefix(StarShopScreen.callbackPrefix) {
            try await StarShopScreen.onCallback(data, query: query, message: message, context: context)
            return true
        }
        // The developer's gift question (2026-12-19, `GiftScreen`), from any screen.
        if data.hasPrefix(GiftScreen.callbackPrefix) {
            try await GiftScreen.onCallback(data, query: query, message: message, context: context)
            return true
        }
        // «📦 Викласти на склад» under a return's list (2026-12-19), tapped
        // from wherever the player now stands.
        if data.hasPrefix(HomeHaulScreen.callbackPrefix) {
            try await HomeHaulScreen.onCallback(data, query: query, message: message, context: context)
            return true
        }
        // The invite-a-friend programme's «🎁 Забрати» (2026-12-05,
        // `spec-referrals.md`), from the shop's screen or a milestone's notice.
        if data.hasPrefix(ReferralScreen.callbackPrefix) {
            try await ReferralScreen.onCallback(data, query: query, message: message, context: context)
            return true
        }
        // A request to join the guild (2026-12-29, `spec-guild-house.md` §14): the
        // notice finds its leader and officers wherever they are.
        if data.hasPrefix(GuildController.requestPrefix) {
            try await GuildController.onRequestNotice(data, query: query, message: message, context: context)
            return true
        }
        // The player's guide (2026-12-06, `spec-help.md`), opened from any screen
        // by `/help` and read from any other.
        if data.hasPrefix(HelpScreen.callbackPrefix) {
            await HelpScreen.onCallback(data, query: query, message: message, context: context)
            return true
        }

        // Default: a button nothing claims — answered, and its message deleted,
        // or only its buttons taken away when the message is too old to delete
        // (2026-12-06: the bare `try await deleteMessage` threw on every message
        // over 48 h old and left the button spinning — after a wipe, the whole
        // old game in every chat).
        //
        // And nobody waits for an answer to it any more (2026-12-08): «❌
        // Скасувати» under the warehouse's question, tapped from the profile,
        // took the question away and left the bot waiting — the next number
        // typed at the estate moved the cancelled item.
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        await TGControllerBase.cancelQuestion(messageId: message.messageId, context: context)
        return true
    }
}
