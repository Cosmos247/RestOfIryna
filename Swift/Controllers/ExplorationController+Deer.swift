//
//  ExplorationController+Deer.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The Christmas event's wondrous deer on the walk (`event-christmas-2026-part2.md`
//  §1 B): each player's own km a day, tracks under about one step in four while
//  it is ahead, and its choice on a message of its own: «🙇 Вклонитися» (5 🌟),
//  «🏹 Стріляти» (asked first; the antler; never again this holiday), «🚶 Піти».
//  Walking past its choice ends its day. The antler sells to the stranger of the
//  winter sled for 100 🪙, from the bag or the warehouse.
//
//  2026-12-06, the owner: met WITHOUT a fight (its km's beast guarded it until
//  then), and never on the game day's first active walk — then on one walk in
//  ten (`deer.walkChance`, `DeerMath.isOut`), its tracks only on those walks.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension ExplorationController {

    // MARK: - The deer's day

    /// The holiday with a deer, open now and past the deer's start.
    static func openDeer(at now: Date = Date()) -> (event: GameEvent, dto: EventDeerDTO)? {
        for event in EventCatalog.all {
            guard let dto = event.dto.deer, event.isOpen(at: now),
                  let starts = EventClock.date(dto.startsAt), now >= starts else { continue }
            return (event, dto)
        }
        return nil
    }

    /// The player's deer row for today — its km drawn at the first read of a
    /// game day (2026-12-03: «a new km at 12:00»), never again once shot — a
    /// deer left standing too (2026-12-21, the owner: «з нового дня інший
    /// кілометр»). A km outside today's range — the 20-km cap came after its
    /// draw — is drawn again.
    static func deerToday(_ user: User, on db: any Database,
                          now: Date = Date()) async -> (event: GameEvent, dto: EventDeerDTO, row: EventDeer)? {
        guard let (event, dto) = openDeer(at: now), let userId = user.id else { return nil }
        let today = GameDay.stamp(now)
        let range = DeerMath.kmRange(deepestKm: user.deepestKm, deer: dto)
        do {
            if let row = try await EventDeer.query(on: db).filter(\.$user.$id == userId)
                .filter(\.$eventId == event.id).first() {
                if row.day != today, !row.shot {
                    row.day = today
                    row.km = Int.random(in: range)
                    row.outcome = nil
                    row.firstWalkId = nil
                    try await row.save(on: db)
                } else if !row.shot, !range.contains(row.km) {
                    row.km = Int.random(in: range)
                    try await row.save(on: db)
                }
                return (event, dto, row)
            }
            let row = EventDeer(userId: userId, eventId: event.id, day: today, km: Int.random(in: range))
            try await row.save(on: db)
            return (event, dto, row)
        } catch {
            return nil
        }
    }

    /// The deer still out today (not met — or left standing, 2026-12-21 — and
    /// not shot): its row, or nil.
    static func deerOut(_ user: User, on db: any Database) async -> (event: GameEvent, dto: EventDeerDTO, row: EventDeer)? {
        guard let today = await deerToday(user, on: db), !today.row.shot, today.row.dayOutcome?.endsDay != true else { return nil }
        return today
    }

    /// The deer still out today AND out on this active walk (2026-12-06): the
    /// day's first walk marks the row and never meets it; any other walk does
    /// on `walkChance` of walks, read off its own id. "The day's first" is the
    /// first walk STARTED in this game day (the owner's pick): one begun before
    /// 12:00 and still out after it is neither marked nor first.
    static func deerOnWalk(_ user: User, state: ExplorationState,
                           on db: any Database) async -> (event: GameEvent, dto: EventDeerDTO, row: EventDeer)? {
        guard state.mode == .active, let walkId = state.id, let out = await deerOut(user, on: db) else { return nil }
        let startedToday = state.createdAt.map { GameDay.stamp($0) == out.row.day } ?? true
        if startedToday, out.row.firstWalkId == nil {
            out.row.firstWalkId = walkId
            try? await out.row.save(on: db)
        }
        let first = startedToday && out.row.firstWalkId == walkId
        // 1 in 5, or 1 in 2 once the deer was left standing today (2026-12-21).
        let chance = DeerMath.walkChance(leftToday: out.row.dayOutcome == .left, deer: out.dto)
        return DeerMath.isOut(walkId: walkId, firstWalkOfDay: first, chance: chance) ? out : nil
    }

    /// Whether the step that just landed on the walk's km meets the deer: an
    /// active walk the deer is out on, going deeper, onto its km — and not a
    /// walk that met this day's deer already: one left standing stays out
    /// (2026-12-21), and a km can be walked onto twice.
    func deerDue(state: ExplorationState, context: Context) async -> Bool {
        guard !state.isInManor, let out = await Self.deerOnWalk(context.session, state: state, on: context.db),
              state.deerDay != out.row.day else {
            return false
        }
        return out.row.km == state.stepsDeep
    }

    /// The tracks under a step while the deer is ahead, on a walk it is out on:
    /// `trackChance` of the steps without a fight — a beast met opens its fight
    /// and no step is drawn — which is about one step in four (2026-12-24).
    static func deerTracksLine(_ user: User, state: ExplorationState, on db: any Database, lingo: Lingo,
                               locale: String) async -> String? {
        guard let out = await deerOnWalk(user, state: state, on: db), Double.random(in: 0..<1) < out.dto.trackChance,
              let track = DeerMath.track(km: state.stepsDeep, deerKm: out.row.km, deer: out.dto) else { return nil }
        return "🦌 " + lingo.localize(out.event.keys.deerTrack(track), locale: locale)
    }

    /// The step that meets the deer (О5): the deer alone, no beast since
    /// 2026-12-06.
    static func deerMeetLine(lingo: Lingo, locale: String) -> String? {
        guard let (event, _) = openDeer() else { return nil }
        return "🦌 " + lingo.localize(event.keys.deerScene, locale: locale)
    }

    /// The day ends with `outcome` (a choice) — `left` marks the deer left
    /// standing, which since 2026-12-21 keeps it out on its km until 12:00.
    static func endDeerDay(_ user: User, outcome: DeerOutcome, on db: any Database) async {
        guard let today = await deerToday(user, on: db), today.row.dayOutcome == nil else { return }
        today.row.outcome = outcome.rawValue
        if outcome == .shot { today.row.shot = true }
        try? await today.row.save(on: db)
    }

    // MARK: - The choice

    /// The kill's icon (2026-12-20, the owner: «Вбити» with each class's attack
    /// emoji, «🏹 Стріляти» before): the player's own attack button's — 🗡 · 🏹 ·
    /// ⚡ — read off its label, so the deer keeps no copy of it; the class icon
    /// should a label ever lose its emoji.
    static func killIcon(for user: User, lingo: Lingo) -> String {
        let cls = CharacterClass(rawValue: user.characterClass ?? "") ?? .warrior
        let label = lingo.localize(CombatController.attackKeyPrefix + cls.rawValue, locale: user.locale)
        let parts = label.split(separator: " ", maxSplits: 1)
        guard parts.count == 2, let icon = parts.first, icon.allSatisfy({ !$0.isLetter && !$0.isNumber }) else {
            return cls.icon()
        }
        return String(icon)
    }

    private func deerChoiceMarkup(_ event: GameEvent, killIcon: String, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: "🙇 " + lingo.localize(event.keys.deerBow, locale: locale), callbackData: "explore:deer:bow"),
            TGInlineKeyboardButton(text: killIcon + " " + lingo.localize(event.keys.deerShoot, locale: locale), callbackData: "explore:deer:shoot"),
            TGInlineKeyboardButton(text: "🚶 " + lingo.localize(event.keys.deerLeave, locale: locale), callbackData: "explore:deer:leave"),
        ]])
    }

    /// The step met the deer: its choice (О6), under the walk's screen
    /// (2026-12-06: at once, no fight before it). The day it belongs to is
    /// stamped on the walk, which the choice's taps check.
    static func offerDeer(context: Context, state: ExplorationState) async throws {
        guard let (event, _) = openDeer(), await deerOut(context.session, on: context.db) != nil else { return }
        state.deerDay = GameDay.stamp()
        let ctrl = Controllers.explorationController
        let lingo = context.lingo
        let locale = context.session.locale
        let text = "🦌 " + lingo.localize(event.keys.deerChoice, locale: locale)
        let markup = ctrl.deerChoiceMarkup(event, killIcon: killIcon(for: context.session, lingo: lingo), lingo: lingo, locale: locale)
        // The holiday's picture of the deer, when it ships one (2026-12-06):
        // the choice as its caption; with no file, a text message as before.
        let messageId: Int
        if let art = event.artPath(.deer) {
            messageId = try await sendCachedPhoto(assetPath: art, caption: text, replyMarkup: .inlineKeyboardMarkup(markup),
                                                  toUser: context.session, bot: context.bot)
        } else {
            messageId = try await context.bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(context.session.telegramId),
                text: widenedForButtons(text, .inlineKeyboardMarkup(markup)),
                parseMode: .html,
                replyMarkup: .inlineKeyboardMarkup(markup)
            )).messageId
        }
        state.deerOfferMessageId = messageId
        try await state.save(on: context.db)
    }

    /// The walk moves on past an open choice: the deer is left (О10). Saves the row.
    func closeDeerOffer(context: Context, state: ExplorationState) async {
        guard let messageId = state.deerOfferMessageId else { return }
        state.deerOfferMessageId = nil
        try? await state.save(on: context.db)
        // Walked past after 12:00: yesterday's deer, not the new day's.
        if state.deerDay == GameDay.stamp() {
            await Self.endDeerDay(context.session, outcome: .left, on: context.db)
        }
        if let (event, _) = Self.openDeer() {
            await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId,
                             isPhoto: event.artPath(.deer) != nil,
                             text: "🚶 " + context.lingo.localize(event.keys.deerLeft, locale: context.session.locale),
                             replyMarkup: nil, bot: context.bot)
        }
    }

    /// `explore:deer:bow|shoot|shootok|shootno|leave`.
    func onDeerButton(context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                      data: String) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let action = String(data.dropFirst("explore:deer:".count))
        do {
            let state = try await ExplorationState.current(for: context.session, on: context.db)
            // A choice tapped after 12:00 answers yesterday's deer: the new
            // day's, drawn on the same row, is not its to spend.
            guard let state, state.mode == .active, !state.isInCombat, state.deerOfferMessageId == message.messageId,
                  let out = await Self.deerOut(context.session, on: context.db), out.row.day == state.deerDay else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(message.chat.id), messageId: message.messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
                return
            }
            let keys = out.event.keys
            let kill = Self.killIcon(for: context.session, lingo: lingo)
            switch action {
            case "shoot":
                // An irreversible choice is asked first (the house rule).
                let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
                    TGInlineKeyboardButton(text: kill + " " + lingo.localize(keys.deerShootYes, locale: locale),
                                           callbackData: "explore:deer:shootok"),
                    TGInlineKeyboardButton(text: "🔙 " + lingo.localize(keys.deerShootNo, locale: locale),
                                           callbackData: "explore:deer:shootno"),
                ]])
                await editScreen(message, text: kill + " " + lingo.localize(keys.deerShootAsk, locale: locale),
                                 replyMarkup: markup, bot: context.bot)
            case "shootno":
                await editScreen(message, text: "🦌 " + lingo.localize(keys.deerChoice, locale: locale),
                                 replyMarkup: deerChoiceMarkup(out.event, killIcon: kill, lingo: lingo, locale: locale), bot: context.bot)
            case "bow":
                state.deerOfferMessageId = nil
                try await state.save(on: context.db)
                out.row.outcome = DeerOutcome.bowed.rawValue
                try await out.row.save(on: context.db)
                guard let userId = context.session.id else { break }
                let total = try await EventLight.add(out.dto.bowLight, userId: userId, eventId: out.event.id, on: context.db)
                let gain = "🌟 " + lingo.localize(keys.lightGain, locale: locale,
                                                 interpolations: ["n": "\(out.dto.bowLight)", "total": "🌟 \(total)"])
                let text = "🙇 " + lingo.localize(keys.deerBowed, locale: locale) + "\n" + gain
                // The deer answering the bow (2026-12-06, the owner's picture):
                // the message's photo changes with its caption; with no file, or
                // a choice that went as text, the text alone changes as before.
                if let art = out.event.artPath(.deerBow) {
                    await editScreen(message, art: art, text: text, replyMarkup: nil, bot: context.bot)
                } else {
                    await editScreen(message, text: text, replyMarkup: nil, bot: context.bot)
                }
            case "shootok":
                guard let text = try await shootDeer(out, state: state, context: context) else {
                    _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                        callbackQueryId: query.id, text: lingo.localize("capital.market.err.bag_full", locale: locale,
                                                                   interpolations: ["free": "0", "need": "1"]),
                        showAlert: true))
                    return
                }
                await editScreen(message, text: text, replyMarkup: nil, bot: context.bot)
            case "leave":
                state.deerOfferMessageId = nil
                try await state.save(on: context.db)
                out.row.outcome = DeerOutcome.left.rawValue
                try await out.row.save(on: context.db)
                await editScreen(message, text: "🚶 " + lingo.localize(keys.deerLeft, locale: locale),
                                 replyMarkup: nil, bot: context.bot)
            default:
                break
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
    }

    /// The shot: the antler into the bag (the walk's haul), else the warehouse,
    /// and the deer never again this holiday. Nil when neither store has room.
    private func shootDeer(_ out: (event: GameEvent, dto: EventDeerDTO, row: EventDeer), state: ExplorationState,
                           context: Context) async throws -> String? {
        let user = context.session
        let lingo = context.lingo
        let locale = user.locale
        let antler = out.dto.antlerItemId
        let toBag = try await InventoryEntry.canAccept(antler, quantity: 1, for: user, on: context.db)
        let warehouseRoom = WarehouseService.capForLevel(user.estateLevel)
            - (try await WarehouseService.slotsUsed(for: user, on: context.db))
        guard toBag || warehouseRoom >= 1 else { return nil }
        try await context.db.transaction { tx in
            if toBag {
                try await InventoryEntry.add(antler, quantity: 1, to: user, on: tx)
            } else {
                try await WarehouseEntry.add(antler, quantity: 1, to: user, on: tx)
            }
            out.row.outcome = DeerOutcome.shot.rawValue
            out.row.shot = true
            try await out.row.save(on: tx)
            state.deerOfferMessageId = nil
            if toBag { state.recordHaul { $0.take(antler, quantity: 1) } }
            try await state.save(on: tx)
        }
        let item = ItemCatalog.find(antler)
        let name = (item?.icon.map { "\($0) " } ?? "") + lingo.localize(item.map { ItemDisplay.nameKey(for: $0, tier: 1) } ?? antler,
                                                                        locale: locale)
        let got = lingo.localize(toBag ? out.event.keys.deerShotGot : out.event.keys.deerShotStored, locale: locale,
                                 interpolations: ["item": name])
        return Self.killIcon(for: user, lingo: lingo) + " " + lingo.localize(out.event.keys.deerShot, locale: locale) + "\n" + got
    }

    // MARK: - The antler at the sled

    /// The holiday whose deer leaves this antler, and where the player keeps
    /// one: the bag first. Any holiday with a deer — the sled comes all winter.
    static func heldAntler(_ user: User, on db: any Database) async -> (event: GameEvent, dto: EventDeerDTO, inBag: Bool)? {
        guard let userId = user.id else { return nil }
        for event in EventCatalog.all {
            guard let dto = event.dto.deer else { continue }
            let bag = (try? await InventoryEntry.totalQuantity(of: dto.antlerItemId, for: userId, on: db)) ?? 0
            if bag > 0 { return (event, dto, true) }
            let wh = (try? await WarehouseEntry.totalQuantity(of: dto.antlerItemId, for: userId, on: db)) ?? 0
            if wh > 0 { return (event, dto, false) }
        }
        return nil
    }

    /// «🦌 Продати Золотий ріг · 🪙 100» under the sled, when an antler is held.
    static func antlerSaleButton(_ user: User, km: Int, on db: any Database, lingo: Lingo) async -> TGInlineKeyboardButton? {
        guard let held = await heldAntler(user, on: db) else { return nil }
        let locale = user.locale
        let item = ItemCatalog.find(held.dto.antlerItemId)
        let name = item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: 1), locale: locale) } ?? held.dto.antlerItemId
        let label = "🦌 " + lingo.localize(held.event.keys.deerSaleButton, locale: locale) + " \(name) · 🪙 \(held.dto.antlerPrice)"
        return TGInlineKeyboardButton(text: label, callbackData: "explore:horn:\(km)")
    }

    /// `explore:horn:<km>` — the stranger buys the antler, always, for its
    /// price: from the bag in his hands, or from the warehouse «calling at the
    /// manor for it» (the manor says so once, О15).
    func onAntlerSale(context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                      data: String) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let km = Int(data.dropFirst("explore:horn:".count)) ?? -1
        do {
            let state = try await ExplorationState.current(for: context.session, on: context.db)
            guard let state, state.mode == .active, !state.isInCombat, state.stepsDeep == km,
                  state.winterMet.contains(.sled), state.winterOfferMessageId == message.messageId,
                  let userId = context.session.id,
                  let held = await Self.heldAntler(context.session, on: context.db) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(message.chat.id), messageId: message.messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
                return
            }
            let user = context.session
            let price = held.dto.antlerPrice
            try await context.db.transaction { tx in
                let removed = held.inBag
                    ? try await InventoryEntry.remove(held.dto.antlerItemId, quantity: 1, from: user, on: tx)
                    : try await WarehouseEntry.remove(held.dto.antlerItemId, quantity: 1, from: user, on: tx)
                guard removed else { throw CubSaleError.moved }
                guard let row = try await User.find(userId, on: tx) else { throw CubSaleError.moved }
                row.silver += price
                try await row.save(on: tx)
                user.silver = row.silver
                if !held.inBag {
                    try await EventDeer.query(on: tx).filter(\.$user.$id == userId).filter(\.$eventId == held.event.id)
                        .set(\.$saleNote, to: true).update()
                }
                if held.inBag { state.recordHaul { $0.drop(held.dto.antlerItemId, quantity: 1) } }
                state.recordHaul { $0.findSilver(price) }
                // Sold after a help: nothing is left on the message to close.
                if state.openWinterOffer == nil { state.winterOfferMessageId = nil }
                try await state.save(on: tx)
            }
            await sessionCache.update(user)
            let story = lingo.localize(held.inBag ? held.event.keys.deerSaleBag : held.event.keys.deerSaleWarehouse,
                                       locale: locale)
            let receipt = "🪙 +\(price) " + lingo.localize("unit.silver", count: price, locale: locale)
            // The sled's help, if it still stands, keeps its button.
            var rows: [[TGInlineKeyboardButton]] = []
            if state.openWinterOffer == .sled, let (_, markup) = try await winterOffer(.sled, km: km, context: context) {
                rows = markup.inlineKeyboard.filter { row in row.allSatisfy { !($0.callbackData ?? "").hasPrefix("explore:horn:") } }
            }
            try await context.bot.sendMessage(session: user, text: "🦌 " + story + "\n" + receipt, parseMode: .html,
                                              replyMarkup: nil)
            _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                chatId: .chat(message.chat.id), messageId: message.messageId,
                replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: rows)))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
    }

    /// The manor's line after an antler went from the warehouse (О15), once.
    static func takeAntlerSaleNote(_ user: User, on db: any Database, lingo: Lingo) async -> String? {
        guard let userId = user.id else { return nil }
        for event in EventCatalog.all {
            guard let dto = event.dto.deer,
                  let row = try? await EventDeer.query(on: db).filter(\.$user.$id == userId)
                    .filter(\.$eventId == event.id).first(), row.saleNote else { continue }
            row.saleNote = false
            try? await row.save(on: db)
            let item = ItemCatalog.find(dto.antlerItemId)
            let name = (item?.icon.map { "\($0) " } ?? "")
                + (item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: 1), locale: user.locale) } ?? dto.antlerItemId)
            return "🛷 " + lingo.localize(event.keys.deerSaleNote, locale: user.locale, interpolations: ["item": name])
        }
        return nil
    }
}

/// An antler that moved between the check and the sale.
private enum CubSaleError: Error { case moved }
