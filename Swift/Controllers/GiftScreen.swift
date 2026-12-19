//
//  GiftScreen.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  The developer's gifts (2026-12-19, the owner's ask and picks), for the
//  developer accounts only:
//    /silver <amount> <nick>          — silver on the player's balance;
//    /give <count> <item id> <nick>   — an item onto the player's WAREHOUSE (a
//                                       death cannot take it, a walk or a 🏕 run
//                                       does not stand in its way; refused when
//                                       the warehouse has no room — no account
//                                       is exempt from its cap);
//    /items <word>                    — the item ids that match a word.
//  Each asks first: a preview — the player, the sum or the item, and the exact
//  line the player will see — with «✅ Надіслати» / «❌ Скасувати». The ✅ takes
//  its question (`Questions`), so a double tap gives once and a restart
//  forgets it. The player gets the standard line alone, on the owner's word:
//  «🪙 Вам нараховано 500 срібників.» / «📦 На ваш склад покладено: 🍲 Юшка
//  мисливця × 3.»
//
//  The player's `User` is the session-cached one when there is one
//  (`sessionCache.peek`), as `/rename` takes it, so their next tap cannot write
//  the old balance back. A class weapon is never given: it belongs to the class.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

enum GiftScreen {

    static let callbackPrefix = "gift:"

    enum Gift: Sendable {
        case silver(amount: Int)
        case item(itemId: String, count: Int)
    }

    /// What a tap finds behind its token.
    enum Taken: Sendable {
        /// The question, taken now — the one tap that acts on it.
        case open(player: UUID, gift: Gift)
        /// Taken by an earlier tap (a double tap, ❌ after ✅): the message
        /// already says what happened, and must keep saying it.
        case done
        /// Never asked here — a restart forgot it, or another developer's.
        case unknown
    }

    /// The open questions, by token: one-time, so the ✅ that takes one gives
    /// and a later tap of it finds `.done` — never a «send it again» that would
    /// give twice (the audit, 2026-12-19).
    actor Questions {
        private var open: [String: (developer: Int64, player: UUID, gift: Gift)] = [:]
        private var taken: Set<String> = []

        func ask(_ gift: Gift, player: UUID, by developer: Int64) -> String {
            let token = String(UUID().uuidString.prefix(8))
            open[token] = (developer, player, gift)
            return token
        }

        func take(_ token: String, by developer: Int64) -> Taken {
            if let question = open[token], question.developer == developer {
                open[token] = nil
                taken.insert(token)
                return .open(player: question.player, gift: question.gift)
            }
            return taken.contains(token) ? .done : .unknown
        }
    }

    static let questions = Questions()

    // MARK: - The commands

    static func silver(update: TGUpdate, bot: TGBot, db: any Database, lingo: Lingo) async throws {
        guard let from = update.message?.from, developerUsers.contains(from.id) else { return }
        let session = try await User.cachedSession(for: from, db: db)
        let locale = session.locale
        guard let ask = GiftCommand.silver(GiftCommand.arguments(of: update.message?.text ?? "")) else {
            try await reply(lingo.localize("gift.silver.usage", locale: locale), to: session, bot: bot)
            return
        }
        guard let player = try await player(named: ask.nick, replyingTo: session, bot: bot, db: db, lingo: lingo) else { return }
        let text = playerLine(player, lingo: lingo, locale: locale) + "\n"
            + "🪙 " + lingo.localize("gift.silver.preview", locale: locale, interpolations: [
            "amount": silverAmount(ask.amount, lingo: lingo, locale: locale),
            "balance": "\(player.silver)"
        ]) + "\n\n" + lingo.localize("gift.sees", locale: locale)
            + "\n<i>" + silverNotice(ask.amount, lingo: lingo, locale: player.locale) + "</i>"
        try await askToConfirm(text, gift: .silver(amount: ask.amount), player: player, developer: session,
                               bot: bot, lingo: lingo)
    }

    static func give(update: TGUpdate, bot: TGBot, db: any Database, lingo: Lingo) async throws {
        guard let from = update.message?.from, developerUsers.contains(from.id) else { return }
        let session = try await User.cachedSession(for: from, db: db)
        let locale = session.locale
        guard let ask = GiftCommand.give(GiftCommand.arguments(of: update.message?.text ?? "")) else {
            try await reply(lingo.localize("gift.give.usage", locale: locale), to: session, bot: bot)
            return
        }
        if let refusal = refusal(itemId: ask.itemId, lingo: lingo, locale: locale) {
            try await reply(refusal, to: session, bot: bot)
            return
        }
        guard let player = try await player(named: ask.nick, replyingTo: session, bot: bot, db: db, lingo: lingo),
              let item = ItemCatalog.find(ask.itemId) else { return }
        let used = try await WarehouseService.slotsUsed(for: player, on: db)
        let cap = WarehouseService.capForLevel(player.estateLevel)
        guard used + ask.count <= cap else {
            try await reply("📦 " + noRoom(used: used, cap: cap, lingo: lingo, locale: locale), to: session, bot: bot)
            return
        }
        let text = playerLine(player, lingo: lingo, locale: locale) + "\n"
            + "📦 " + lingo.localize("gift.item.preview", locale: locale, interpolations: [
            "item": label(item, lingo: lingo, locale: locale),
            "count": "\(ask.count)",
            "used": "\(used)",
            "cap": "\(cap)"
        ]) + "\n\n" + lingo.localize("gift.sees", locale: locale)
            + "\n<i>" + itemNotice(item, count: ask.count, lingo: lingo, locale: player.locale) + "</i>"
        try await askToConfirm(text, gift: .item(itemId: item.id, count: ask.count), player: player, developer: session,
                               bot: bot, lingo: lingo)
    }

    /// `/items <word>`: every item whose id or name (in the developer's
    /// language) holds the word, with its id to copy into /give.
    static func items(update: TGUpdate, bot: TGBot, db: any Database, lingo: Lingo) async throws {
        guard let from = update.message?.from, developerUsers.contains(from.id) else { return }
        let session = try await User.cachedSession(for: from, db: db)
        let locale = session.locale
        let word = GiftCommand.arguments(of: update.message?.text ?? "").lowercased()
        guard !word.isEmpty else {
            try await reply(lingo.localize("gift.items.usage", locale: locale), to: session, bot: bot)
            return
        }
        let found = ItemCatalog.all
            .filter { $0.id.lowercased().contains(word) || lingo.localize($0.nameKey, locale: locale).lowercased().contains(word) }
            .sorted { $0.id < $1.id }
        guard !found.isEmpty else {
            try await reply(lingo.localize("gift.items.none", locale: locale,
                                           interpolations: ["word": TelegramHTML.escaped(word)]), to: session, bot: bot)
            return
        }
        let shown = 30
        var lines = found.prefix(shown).map { "\(label($0, lingo: lingo, locale: locale)) — <code>\($0.id)</code>" }
        if found.count > shown {
            lines.append(lingo.localize("gift.items.more", locale: locale, interpolations: ["n": "\(found.count - shown)"]))
        }
        try await reply(lines.joined(separator: "\n"), to: session, bot: bot)
    }

    // MARK: - The answer

    static func onCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                           context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale, bot = context.bot, db = context.db
        var answered = false
        func answer(_ alert: String? = nil) async {
            answered = true
            _ = try? await bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        do {
            // A player's tap on a stray copy, or a forged one, does nothing.
            guard developerUsers.contains(query.from.id) else { await answer(); return }
            let isYes = data.hasPrefix(callbackPrefix + "ok:")
            let token = String(data.dropFirst((callbackPrefix + (isYes ? "ok:" : "no:")).count))
            let question: (player: UUID, gift: Gift)
            switch await questions.take(token, by: query.from.id) {
            case .done:
                // The message already holds the receipt or «Скасовано»: leave it.
                await answer(lingo.localize("gift.already", locale: locale))
                return
            case .unknown:
                await answer(lingo.localize("gift.stale", locale: locale))
                await editScreen(message, text: lingo.localize("gift.stale", locale: locale), replyMarkup: nil, bot: bot)
                return
            case .open(let player, let gift):
                question = (player, gift)
            }
            guard isYes else {
                await answer()
                await editScreen(message, text: lingo.localize("gift.cancelled", locale: locale), replyMarkup: nil, bot: bot)
                return
            }
            guard let row = try await User.find(question.player, on: db) else {
                await answer(lingo.localize("gift.stale", locale: locale))
                await editScreen(message, text: lingo.localize("gift.stale", locale: locale), replyMarkup: nil, bot: bot)
                return
            }
            await answer()
            // A write that throws gives nothing (the balance is put back, the
            // warehouse's transaction rolls back), and the message says so —
            // the question is spent, so it cannot be tapped again.
            func failed(_ error: any Error) async -> any Error {
                await editScreen(message, text: lingo.localize("gift.failed", locale: locale), replyMarkup: nil, bot: bot)
                return error
            }
            let player = await sessionCache.peek(telegramId: row.telegramId) ?? row
            let nick = TelegramHTML.escaped(player.nickname ?? "")
            let notice: String
            var receipt: String
            switch question.gift {
            case .silver(let amount):
                player.silver += amount
                do {
                    try await player.saveAndCache(in: db)
                } catch {
                    // The session is the cached `User`: an unsaved credit must
                    // not stay in it for the player's next tap to write.
                    player.silver -= amount
                    throw await failed(error)
                }
                appState?.logger.info("[GIFT] \(amount) silver → \(player.telegramId) by \(query.from.id)")
                notice = silverNotice(amount, lingo: lingo, locale: player.locale)
                receipt = "✅ " + lingo.localize("gift.silver.done", locale: locale, interpolations: [
                    "nick": nick, "amount": silverAmount(amount, lingo: lingo, locale: locale), "balance": "\(player.silver)"
                ])
            case .item(let itemId, let count):
                guard let item = ItemCatalog.find(itemId), !WeaponUpgradeCatalog.isUpgradable(itemId) else {
                    await editScreen(message, text: lingo.localize("gift.stale", locale: locale), replyMarkup: nil, bot: bot)
                    return
                }
                // The room asked again, with the write, in one transaction.
                let cap = WarehouseService.capForLevel(player.estateLevel)
                let used: Int?
                do {
                    used = try await db.transaction { tx in
                        let before = try await WarehouseService.slotsUsed(for: player, on: tx)
                        guard before + count <= cap else { return nil }
                        try await WarehouseEntry.add(itemId, quantity: count, to: player, on: tx)
                        return before + count
                    }
                } catch {
                    throw await failed(error)
                }
                guard let used else {
                    let now = try await WarehouseService.slotsUsed(for: player, on: db)
                    await editScreen(message, text: "📦 " + noRoom(used: now, cap: cap, lingo: lingo, locale: locale),
                                     replyMarkup: nil, bot: bot)
                    return
                }
                appState?.logger.info("[GIFT] \(count)× \(itemId) → warehouse of \(player.telegramId) by \(query.from.id)")
                notice = itemNotice(item, count: count, lingo: lingo, locale: player.locale)
                receipt = "✅ " + lingo.localize("gift.item.done", locale: locale, interpolations: [
                    "nick": nick, "item": label(item, lingo: lingo, locale: locale), "count": "\(count)",
                    "used": "\(used)", "cap": "\(cap)"
                ])
            }
            let delivered = (try? await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(player.telegramId), text: notice, parseMode: .html))) != nil
            receipt += "\n" + lingo.localize(delivered ? "gift.delivered" : "gift.undelivered", locale: locale)
            await editScreen(message, text: receipt, replyMarkup: nil, bot: bot)
        } catch {
            // A throw ahead of the answer would spin the button.
            if !answered { await answer() }
            throw error
        }
    }

    // MARK: - Pieces

    /// «👤 Гравець: Teren · рівень 11» — the nick set after a colon, never
    /// declined (`CLAUDE.md`: a nick is nominative only).
    static func playerLine(_ player: User, lingo: Lingo, locale: String) -> String {
        "👤 " + lingo.localize("gift.player", locale: locale, interpolations: [
            "nick": TelegramHTML.escaped(player.nickname ?? ""), "level": "\(player.level)"
        ])
    }

    /// «🪙 Вам нараховано 500 срібників.» — the player's line, in the player's language.
    static func silverNotice(_ amount: Int, lingo: Lingo, locale: String) -> String {
        "🪙 " + lingo.localize("gift.silver.notice", locale: locale,
                              interpolations: ["amount": silverAmount(amount, lingo: lingo, locale: locale)])
    }

    /// «📦 На ваш склад покладено: 🍲 Юшка мисливця × 3.»
    static func itemNotice(_ item: Item, count: Int, lingo: Lingo, locale: String) -> String {
        "📦 " + lingo.localize("gift.item.notice", locale: locale, interpolations: [
            "item": label(item, lingo: lingo, locale: locale), "count": "\(count)"
        ])
    }

    /// «500 срібників».
    static func silverAmount(_ amount: Int, lingo: Lingo, locale: String) -> String {
        "\(amount) " + lingo.localize("unit.silver", count: amount, locale: locale)
    }

    /// «🍲 Юшка мисливця».
    static func label(_ item: Item, lingo: Lingo, locale: String) -> String {
        (item.icon.map { "\($0) " } ?? "") + lingo.localize(item.nameKey, locale: locale)
    }

    static func noRoom(used: Int, cap: Int, lingo: Lingo, locale: String) -> String {
        lingo.localize("gift.no_room", locale: locale, interpolations: [
            "used": "\(used)", "cap": "\(cap)", "free": "\(max(0, cap - used))"
        ])
    }

    /// Why an id cannot be given, or nil when it can.
    static func refusal(itemId: String, lingo: Lingo, locale: String) -> String? {
        guard ItemCatalog.find(itemId) != nil else {
            return lingo.localize("gift.unknown_item", locale: locale, interpolations: ["id": TelegramHTML.escaped(itemId)])
        }
        if WeaponUpgradeCatalog.isUpgradable(itemId) {
            return lingo.localize("gift.class_weapon", locale: locale)
        }
        return nil
    }

    /// The one player a nick names — through the unique key, as `/rename`
    /// finds one — as the session-cached `User` when there is one. Nil, having
    /// said why, when there is none or more than one.
    private static func player(named nick: String, replyingTo session: User, bot: TGBot, db: any Database,
                               lingo: Lingo) async throws -> User? {
        let locale = session.locale
        let ids = try await NameService.holders(of: nick, on: db)
        guard let id = ids.first, let row = try await User.find(id, on: db) else {
            try await reply(lingo.localize("gift.not_found", locale: locale,
                                           interpolations: ["nick": TelegramHTML.escaped(nick)]), to: session, bot: bot)
            return nil
        }
        guard ids.count == 1 else {
            try await reply(lingo.localize("gift.ambiguous", locale: locale, interpolations: [
                "nick": TelegramHTML.escaped(nick), "n": "\(ids.count)"
            ]), to: session, bot: bot)
            return nil
        }
        return await sessionCache.peek(telegramId: row.telegramId) ?? row
    }

    private static func askToConfirm(_ text: String, gift: Gift, player: User, developer: User, bot: TGBot,
                                     lingo: Lingo) async throws {
        guard let playerId = player.id else { return }
        let token = await questions.ask(gift, player: playerId, by: developer.telegramId)
        let locale = developer.locale
        let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("gift.button.send", locale: locale),
                                   callbackData: callbackPrefix + "ok:" + token),
            TGInlineKeyboardButton(text: lingo.localize("gift.button.cancel", locale: locale),
                                   callbackData: callbackPrefix + "no:" + token)
        ]])
        try await bot.sendMessage(session: developer, text: text, parseMode: .html,
                                  replyMarkup: .inlineKeyboardMarkup(markup))
    }

    private static func reply(_ text: String, to session: User, bot: TGBot) async throws {
        try await bot.sendMessage(session: session, text: text, parseMode: .html)
    }
}
