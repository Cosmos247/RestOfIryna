//
//  CapitalController+Carols.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The carolers at the palace (`event-christmas-2026-part2.md` §1 C): «🌟
//  Колядувати» opens the lit windows (К2), a nick finds one (К3), a window
//  shows its manor and the plots a carol can praise (К6) — chosen here, before
//  the road (2026-12-03) — and a plot sets the caroler on the road (К5). Since
//  2026-12-06 the road ends at the host's window (`CarolService.reachWindow`)
//  and the carol is sung on its card's «🎶 Заколядувати» (`CarolService.sing`).
//  Every screen is the palace card's own message, redrawn in place.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

/// Who is typing a nick for the carols' search: the palace card the answer is
/// drawn on, and the message that asked — kept so a newer question can take it
/// out of the chat (`TGControllerBase.closeOpenQuestions`, 2026-12-08).
actor CarolSearchPending {
    typealias Search = (messageId: Int, isPhoto: Bool, promptMessageId: Int)
    static let shared = CarolSearchPending()
    private var waiting: [Int64: Search] = [:]
    func set(_ telegramId: Int64, messageId: Int, isPhoto: Bool, promptMessageId: Int) {
        waiting[telegramId] = (messageId, isPhoto, promptMessageId)
    }
    func take(_ telegramId: Int64) -> Search? { waiting.removeValue(forKey: telegramId) }
}

extension CapitalController {

    /// «🌟 Колядувати» on the palace card while the carols run.
    static func carolPalaceRow(lingo: Lingo, locale: String) -> [TGInlineKeyboardButton]? {
        guard let (event, _) = CarolService.open() else { return nil }
        return [TGInlineKeyboardButton(text: "🌟 " + lingo.localize(event.keys.carolButton, locale: locale),
                                       callbackData: "carol:list")]
    }

    /// `carol:list`, `carol:search`, `carol:win:<host>`, `carol:go:<host>:<slot>`, `carol:palace`.
    static func onCarolCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                         context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        guard let (event, dto) = CarolService.open(), let me = context.session.id else {
            await answer()
            try await Controllers.capitalController.editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let keys = event.keys
        // «Оберіть інше вікно» needs the windows under it (2026-12-24): the list
        // as it stands now, without the one that went out.
        func redrawList() async throws {
            try await drawWindowList(event: event, dto: dto, me: me, messageId: messageId, isPhoto: isPhoto,
                                     context: context)
        }
        let parts = data.split(separator: ":").map(String.init)
        switch parts.count >= 2 ? parts[1] : "" {
        case "palace":
            await answer()
            try await Controllers.capitalController.editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
        case "search":
            await answer()
            let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(context.session.telegramId),
                text: "🔎 " + lingo.localize(keys.carolSearchPrompt, locale: locale), parseMode: .html))
            // One open question at a time (2026-12-08): the nick typed next must
            // not answer the trader's «Скільки?» left open, nor the other way round.
            await closeOpenQuestions(context: context)
            await CarolSearchPending.shared.set(context.session.telegramId, messageId: messageId, isPhoto: isPhoto,
                                                promptMessageId: sent.messageId)
        case "win":
            guard parts.count == 3, let hostId = CarolService.uuid(parts[2]) else { await answer(); return }
            if let refusal = try await carolRefusal(hostId: hostId, me: me, event: event, dto: dto, context: context) {
                await answer(refusal.text)
                if refusal.windowTaken { try await redrawList() }
                return
            }
            await answer()
            try await drawWindow(hostId: hostId, event: event, dto: dto, messageId: messageId, isPhoto: isPhoto,
                                 context: context)
        case "go":
            guard parts.count == 4, let hostId = CarolService.uuid(parts[2]), let slot = Int(parts[3]) else {
                await answer(); return
            }
            if let refusal = try await carolRefusal(hostId: hostId, me: me, event: event, dto: dto, context: context) {
                await answer(refusal.text)
                if refusal.windowTaken { try await redrawList() }
                return
            }
            let result = try await CarolService.start(caroler: context.session, hostId: hostId, slot: slot,
                                                      on: context.db, bot: context.bot, lingo: lingo)
            switch result {
            case .failure(let refusal):
                await answer(refusalText(refusal.reason, hostId: hostId, event: event, context: context))
                if refusal.reason == .windowGone { try await redrawList() }
            case .success(let (_, trip)):
                await answer()
                context.session.routerName = Controllers.mainController.routerName
                context.session.capitalStreet = nil
                try await context.session.saveAndCache(in: context.db)
                let host = try await User.find(hostId, on: context.db)
                let left = Countdown.format(max(0, Int(trip.endsAt.timeIntervalSinceNow.rounded())), lingo: lingo,
                                            locale: locale)
                let road = "🎶 " + lingo.localize(keys.carolRoad, locale: locale, interpolations: [
                    "estate": TelegramHTML.escaped(host?.estateName ?? ""), "time": left,
                ])
                try await Self.sendRoadCard(context: context, text: road)
            }
        default:
            await answer()
            try await redrawList()
        }
    }

    /// К2: the lit windows, nobody's-today first, and the caroler's day.
    private static func drawWindowList(event: GameEvent, dto: EventCarolsDTO, me: UUID, messageId: Int, isPhoto: Bool,
                                context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let keys = event.keys
        let rows = try await CarolService.litWindows(for: context.session, on: context.db)
        let today = GameDay.stamp()
        let done = try await CarolService.carolsToday(me, eventId: event.id, today: today, on: context.db)
        let total = try await EventLight.total(userId: me, eventId: event.id, on: context.db)
        var lines = ["🌟 " + lingo.localize(keys.carolListHeader, locale: locale, interpolations: ["n": "\(rows.count)"])]
        lines.append(lingo.localize(keys.carolListToday, locale: locale, interpolations: [
            "done": "\(done)", "cap": "\(dto.carolerDailyCarols)", "total": "🌟 \(total)",
        ]))
        if rows.isEmpty { lines.append(""); lines.append(lingo.localize(keys.carolNoWindows, locale: locale)) }
        var buttons: [[TGInlineKeyboardButton]] = rows.prefix(30).compactMap { row in
            guard let hostId = row.host.id else { return nil }
            // The window and its host only — no count of today's carols on the
            // button (the owner, 2026-12-20); the order still puts the windows
            // nobody has caroled today first.
            let label = "🕯 " + lingo.localize(keys.carolRow, locale: locale, interpolations: [
                "estate": row.host.estateName ?? "", "nick": row.host.nickname ?? "",
            ])
            return [TGInlineKeyboardButton(text: label, callbackData: "carol:win:\(CarolService.short(hostId))")]
        }
        buttons.append([
            TGInlineKeyboardButton(text: "🔎 " + lingo.localize(keys.carolSearchButton, locale: locale), callbackData: "carol:search"),
            TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale), callbackData: "carol:palace"),
        ])
        _ = await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                             text: lines.joined(separator: "\n"),
                             replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: buttons), bot: context.bot)
    }

    /// К6: the host's manor and what a carol would lift each plot by.
    private static func drawWindow(hostId: UUID, event: GameEvent, dto: EventCarolsDTO, messageId: Int, isPhoto: Bool,
                            context: Context) async throws {
        guard let host = try await User.find(hostId, on: context.db) else { return }
        let lingo = context.lingo
        let locale = context.session.locale
        let keys = event.keys
        let plots = try await Plot.list(for: host, on: context.db).sorted { $0.slotIndex < $1.slotIndex }
        let title = "🏡 " + lingo.localize(keys.carolPickTitle, locale: locale, interpolations: [
            "estate": TelegramHTML.escaped(host.estateName ?? ""), "level": "\(host.estateLevel)",
            "who": lingo.localize(keys.carolHostWord, gender: host.gender, locale: locale),
            "nick": TelegramHTML.escaped(host.nickname ?? ""),
        ])
        let text = title + "\n" + lingo.localize(keys.carolPickPrompt, locale: locale)
        var buttons: [[TGInlineKeyboardButton]] = plots.compactMap { plot in
            let bonus = CarolService.bonusLabel(CarolService.bonus(for: plot, dto: dto))
            guard !bonus.isEmpty else { return nil }
            let label = CarolService.plotName(plot, lingo: lingo, locale: locale) + " · " + bonus
            return [TGInlineKeyboardButton(text: label,
                                           callbackData: "carol:go:\(CarolService.short(hostId)):\(plot.slotIndex)")]
        }
        buttons.append([TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                               callbackData: "carol:list")])
        _ = await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                             text: text, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: buttons), bot: context.bot)
    }

    /// Why this caroler cannot go to this window now (К4), or nil. `windowTaken`:
    /// the window went out, or had its day's carols, since the list was drawn.
    private static func carolRefusal(hostId: UUID, me: UUID, event: GameEvent, dto: EventCarolsDTO,
                              context: Context) async throws -> (text: String?, windowTaken: Bool)? {
        let today = GameDay.stamp()
        if try await CarolService.carolsToday(me, eventId: event.id, today: today, on: context.db) >= dto.carolerDailyCarols {
            return (refusalText(.limit, hostId: hostId, event: event, context: context), false)
        }
        if try await CarolService.sangAt(me, hostId: hostId, eventId: event.id, today: today, on: context.db) {
            let host = try await User.find(hostId, on: context.db)
            return (context.lingo.localize(event.keys.carolSameHouse, locale: context.session.locale,
                                           interpolations: ["estate": host?.estateName ?? ""]), false)
        }
        guard let window = try await CarolService.window(of: hostId, eventId: event.id, on: context.db),
              window.portions > 0, window.carols(on: today) < dto.windowDailyCarols else {
            return (refusalText(.windowGone, hostId: hostId, event: event, context: context), true)
        }
        return nil
    }

    private static func refusalText(_ reason: CarolService.StartRefusal, hostId: UUID, event: GameEvent,
                             context: Context) -> String? {
        let lingo = context.lingo
        let locale = context.session.locale
        switch reason {
        case .limit:
            let left = Countdown.format(GameDay.secondsUntilNextRollover(), lingo: lingo, locale: locale)
            return lingo.localize(event.keys.carolLimit, locale: locale, interpolations: ["time": left])
        case .closed: return lingo.localize(event.keys.carolNoWindows, locale: locale)
        case .windowGone: return lingo.localize(event.keys.carolWindowTaken, locale: locale)
        case .sameHouse: return nil
        // On the road or in the forest — a stale palace button; nothing to say.
        case .busy: return nil
        }
    }

    /// The nick typed for the carols' search (К3), or false when none is awaited.
    func handleCarolSearchInput(context: Context) async throws -> Bool {
        guard let text = context.update.message?.text,
              let pending = await CarolSearchPending.shared.take(context.session.telegramId),
              let (event, dto) = CarolService.open(), let me = context.session.id else { return false }
        let lingo = context.lingo
        let locale = context.session.locale
        let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = try await CarolService.litWindows(for: context.session, on: context.db)
        // By the key that makes nicknames unique (2026-12-06, `NameService`).
        let wantedKey = PlayerNameRules.uniqueKey(wanted)
        let match = rows.first { !wantedKey.isEmpty && PlayerNameRules.uniqueKey($0.host.nickname ?? "") == wantedKey }
            ?? rows.first { ($0.host.userName ?? "").lowercased() == wanted.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "@")) }
        guard let match, let hostId = match.host.id else {
            try await context.bot.sendMessage(session: context.session,
                                              text: "🔎 " + lingo.localize(event.keys.carolSearchNone, locale: locale),
                                              parseMode: .html)
            return true
        }
        if let refusal = try await Self.carolRefusal(hostId: hostId, me: me, event: event, dto: dto, context: context) {
            try await context.bot.sendMessage(session: context.session, text: refusal.text ?? "", parseMode: .html)
            return true
        }
        try await Self.drawWindow(hostId: hostId, event: event, dto: dto, messageId: pending.messageId,
                             isPhoto: pending.isPhoto, context: context)
        return true
    }
}
