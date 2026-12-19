//
//  MainController+Carols.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The host's answer to a carol (`event-christmas-2026-part2.md` §1 C 5–7):
//  «🙏 Подякувати» and «🎁 Обдарувати» on the message a carol sent the host,
//  wherever the host is — so claimed here, where every router's unknown
//  callbacks arrive. A gift is food or materials from the host's bag, its
//  quantity buttons ×1 · ×5 · Усі (N) (2026-12-03), into the caroler's
//  warehouse; the caroler's 🌟 and kutia come with either answer.
//
//  Callbacks (`crl:` + a carol's id without dashes): `t` thank, `g` the gift's
//  list (a message of its own under the question), `i:<item>` an item's
//  quantity, `q:<item>:<n>` give, `x` close the list.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension MainController {

    static let carolHostPrefix = "crl:"
    /// The caroler's «🎶 Заколядувати» under the host's manor (2026-12-06) —
    /// `crs:` + the carol's id without dashes. Claimed here for the same reason
    /// as the host's answer: every router's unknown callbacks arrive here.
    static let carolSingPrefix = "crs:"

    /// The tap at the window: sung only while the caroler still stands at that
    /// carol's window. Anything else — a turn-back, 12:00, a second tap, a card
    /// from before a restart — takes the button away and does nothing.
    static func onCarolSingCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                                    context: Context) async throws {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        // Forget the kept card only if it is this one: an old card's tap must not
        // lose the id of the card standing now (the review of 2026-12-06).
        if let kept = await EphemeralChatState.shared.takeCarolCard(telegramId: context.session.telegramId),
           kept != message.messageId {
            await EphemeralChatState.shared.setCarolCard(telegramId: context.session.telegramId, messageId: kept)
        }
        _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(message.chat.id), messageId: message.messageId,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
        guard let carolId = CarolService.uuid(String(data.dropFirst(carolSingPrefix.count))),
              let trip = try await TravelState.current(for: context.session, on: context.db),
              trip.carolLeg == "window", trip.carolId == carolId else { return }
        // The `window` row goes first, so the 12:00 task armed on it finds
        // nothing; `sing` claims the carol, and a 12:00 that claimed it first
        // leaves `sing` nothing to do.
        try await trip.delete(on: context.db)
        await CarolService.sing(trip: trip, user: context.session, db: context.db, bot: context.bot, lingo: context.lingo)
    }

    static func onCarolHostCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                                    context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        let parts = data.split(separator: ":").map(String.init)
        guard parts.count >= 3, let carolId = CarolService.uuid(parts[2]),
              let carol = try await EventCarol.find(carolId, on: context.db),
              carol.$host.id == context.session.id,
              let event = EventCatalog.find(carol.eventId), let dto = event.dto.carols,
              let caroler = try await User.find(carol.$caroler.id, on: context.db) else {
            await answer()
            return
        }
        let keys = event.keys
        let host = context.session
        let carolerNick = TelegramHTML.escaped(caroler.nickname ?? "")
        let hostNick = TelegramHTML.escaped(host.nickname ?? "")
        let estate = TelegramHTML.escaped(host.estateName ?? "")
        // Answered already (a tap, 12:00): the buttons go, nothing is paid twice.
        guard carol.creditedAt == nil, carol.carolStatus == .pending else {
            await answer()
            _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                chatId: .chat(message.chat.id), messageId: message.messageId,
                replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
            return
        }
        let rewardParts = CarolService.rewardParts(event: event, dto: dto, lingo: lingo, locale: locale)
        switch parts[1] {
        case "t":
            await answer()
            guard await CarolService.credit(carol, status: .thanked, hostNick: hostNick, estate: estate,
                                            db: context.db, bot: context.bot, lingo: lingo) else { return }
            let text = "🙏 " + lingo.localize(keys.carolHostThanked, locale: locale,
                                             interpolations: ["nick": carolerNick, "parts": rewardParts])
            await editScreen(message, text: text, replyMarkup: nil, bot: context.bot)

        case "g":
            if let run = try await InventoryController.passiveRun(holding: host, on: context.db) {
                await answer(InventoryController.passiveLockAlert(run, context: context))
                return
            }
            await answer()
            let items = try await giftableItems(host, on: context.db)
            var rows: [[TGInlineKeyboardButton]] = items.prefix(24).map { item in
                [TGInlineKeyboardButton(text: CarolService.itemCount(item.itemId, item.quantity, lingo: lingo, locale: locale),
                                        callbackData: "crl:i:\(parts[2]):\(item.itemId)")]
            }
            rows.append([TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                                callbackData: "crl:x:\(parts[2])")])
            try await context.bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(host.telegramId), text: widenedForButtons("🎁 " + lingo.localize(keys.giftPick, locale: locale), .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: rows))),
                parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: rows))))

        case "x":
            await answer()
            _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(message.chat.id),
                                                                                   messageId: message.messageId))

        case "i":
            guard parts.count == 4 else { await answer(); return }
            let itemId = parts[3]
            let have = try await giftableItems(host, on: context.db).first { $0.itemId == itemId }?.quantity ?? 0
            guard have > 0 else { await answer(); return }
            if have == 1 {
                try await give(itemId, 1, carol: carol, caroler: caroler, event: event, dto: dto, query: query,
                               message: message, context: context)
                return
            }
            await answer()
            var buttons = [TGInlineKeyboardButton(text: "×1", callbackData: "crl:q:\(parts[2]):\(itemId):1")]
            if have > 5 { buttons.append(TGInlineKeyboardButton(text: "×5", callbackData: "crl:q:\(parts[2]):\(itemId):5")) }
            buttons.append(TGInlineKeyboardButton(text: lingo.localize(keys.giftAll, locale: locale,
                                                                       interpolations: ["n": "\(have)"]),
                                                  callbackData: "crl:q:\(parts[2]):\(itemId):\(have)"))
            let markup = TGInlineKeyboardMarkup(inlineKeyboard: [buttons, [
                TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                       callbackData: "crl:x:\(parts[2])")]])
            let item = CarolService.itemCount(itemId, have, lingo: lingo, locale: locale)
            await editScreen(message, text: "🎁 " + item + "\n" + lingo.localize(keys.giftHowMany, locale: locale,
                                                                                 interpolations: ["n": "\(have)"]),
                             replyMarkup: markup, bot: context.bot)

        case "q":
            guard parts.count == 5, let n = Int(parts[4]), n > 0 else { await answer(); return }
            try await give(parts[3], n, carol: carol, caroler: caroler, event: event, dto: dto, query: query,
                           message: message, context: context)

        default:
            await answer()
        }
    }

    /// Food and materials in the host's bag, a line per item.
    private static func giftableItems(_ user: User, on db: any Database) async throws -> [(itemId: String, quantity: Int)] {
        guard let userId = user.id else { return [] }
        let rows = try await InventoryEntry.query(on: db).filter(\.$user.$id == userId).all()
        var totals: [String: Int] = [:]
        for row in rows where row.equippedSlot == nil {
            guard let item = ItemCatalog.find(row.itemId), item.type == .food || item.type == .material else { continue }
            totals[row.itemId, default: 0] += row.quantity
        }
        return totals.map { ($0.key, $0.value) }.sorted { $0.itemId < $1.itemId }
    }

    /// Give `n` of `itemId`: the caroler's warehouse must have the room (К13);
    /// the gift, the kutia and the 🌟 go in one transaction with the answer.
    private static func give(_ itemId: String, _ n: Int, carol: EventCarol, caroler: User, event: GameEvent,
                             dto: EventCarolsDTO, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                             context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let keys = event.keys
        let host = context.session
        // While a 🏕 run is out the bag is the governor's (the house rule) —
        // asked here as well as on the list, for a quantity tapped after the
        // run set out (the review of 2026-12-04).
        if let run = try await InventoryController.passiveRun(holding: host, on: context.db) {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: InventoryController.passiveLockAlert(run, context: context), showAlert: true))
            return
        }
        let have = try await giftableItems(host, on: context.db).first { $0.itemId == itemId }?.quantity ?? 0
        let live = await sessionCache.peek(telegramId: caroler.telegramId) ?? caroler
        let room = WarehouseService.capForLevel(live.estateLevel) - (try await WarehouseService.slotsUsed(for: live, on: context.db))
        guard have >= n else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return
        }
        // The gift and the kutia both need the guest's warehouse.
        guard room >= n + 1 else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: lingo.localize(keys.giftFull, locale: locale), showAlert: true))
            return
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        guard await CarolService.credit(carol, status: .gifted, gift: (itemId, n), giftFrom: host,
                                        hostNick: TelegramHTML.escaped(host.nickname ?? ""),
                                        estate: TelegramHTML.escaped(host.estateName ?? ""),
                                        db: context.db, bot: context.bot, lingo: lingo) else { return }
        // A gift given on an active walk left the walk's bag: the door's
        // «Принесено» must not count it (the house rule for the haul).
        if let walk = try? await ExplorationState.current(for: host, on: context.db), walk.mode == .active {
            walk.recordHaul { $0.drop(itemId, quantity: n) }
            try? await walk.save(on: context.db)
        }
        let parts = CarolService.itemCount(itemId, n, lingo: lingo, locale: locale) + ", "
            + CarolService.rewardParts(event: event, dto: dto, lingo: lingo, locale: locale)
        let text = "🎁 " + lingo.localize(keys.giftSent, locale: locale, interpolations: [
            "nick": TelegramHTML.escaped(caroler.nickname ?? ""), "parts": parts,
        ])
        await editScreen(message, text: text, replyMarkup: nil, bot: context.bot)
        // The question it answered closes too.
        if let questionId = carol.hostMessageId, questionId != message.messageId {
            _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                chatId: .chat(host.telegramId), messageId: questionId,
                replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
        }
    }
}
