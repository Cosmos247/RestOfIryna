//
//  CapitalController+Carols.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The carolers at the palace (`event-christmas-2026-part2.md` §1 C): «🌟
//  Колядувати» opens the lit windows (К2), ten a page (2026-12-24), a window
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

extension CapitalController {

    /// «🌟 Колядувати» on the palace card while the carols run.
    static func carolPalaceRow(lingo: Lingo, locale: String) -> [TGInlineKeyboardButton]? {
        guard let (event, _) = CarolService.open() else { return nil }
        return [TGInlineKeyboardButton(text: "🌟 " + lingo.localize(event.keys.carolButton, locale: locale),
                                       callbackData: "carol:list")]
    }

    /// `carol:list[:<page>]`, `carol:win:<host>:<page>`, `carol:go:<host>:<slot>:<page>`,
    /// `carol:palace`. The page is the list's the window was picked on, so the
    /// way back opens it again; the longest stays under 40 of Telegram's 64 bytes.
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
        // The list as it stands now: a page turned, the way back from a window,
        // and what «Оберіть інше вікно» needs under it (2026-12-24).
        func drawList(page: Int) async throws {
            try await drawWindowList(event: event, dto: dto, me: me, page: page, messageId: messageId, isPhoto: isPhoto,
                                     context: context)
        }
        let parts = data.split(separator: ":").map(String.init)
        func page(at index: Int) -> Int { parts.count > index ? Int(parts[index]) ?? 1 : 1 }
        switch parts.count >= 2 ? parts[1] : "" {
        case "palace":
            await answer()
            try await Controllers.capitalController.editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
        case "win":
            guard parts.count >= 3, let hostId = CarolService.uuid(parts[2]) else { await answer(); return }
            if let refusal = try await carolRefusal(hostId: hostId, me: me, event: event, dto: dto, context: context) {
                await answer(refusal.text)
                if refusal.windowTaken { try await drawList(page: page(at: 3)) }
                return
            }
            await answer()
            try await drawWindow(hostId: hostId, event: event, dto: dto, page: page(at: 3), messageId: messageId,
                                 isPhoto: isPhoto, context: context)
        case "go":
            guard parts.count >= 4, let hostId = CarolService.uuid(parts[2]), let slot = Int(parts[3]) else {
                await answer(); return
            }
            if let refusal = try await carolRefusal(hostId: hostId, me: me, event: event, dto: dto, context: context) {
                await answer(refusal.text)
                if refusal.windowTaken { try await drawList(page: page(at: 4)) }
                return
            }
            let result = try await CarolService.start(caroler: context.session, hostId: hostId, slot: slot,
                                                      on: context.db, bot: context.bot, lingo: lingo)
            switch result {
            case .failure(let refusal):
                await answer(refusalText(refusal.reason, hostId: hostId, event: event, context: context))
                if refusal.reason == .windowGone { try await drawList(page: page(at: 4)) }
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
            try await drawList(page: page(at: 2))
        }
    }

    /// К2: the lit windows, nobody's-today first, and the caroler's day. Ten a
    /// page with arrows naming the neighbouring page's range (2026-12-24, the
    /// owner, who took the search by nick out for it; thirty and no more before).
    private static func drawWindowList(event: GameEvent, dto: EventCarolsDTO, me: UUID, page requested: Int,
                                       messageId: Int, isPhoto: Bool, context: Context) async throws {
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
        let size = CarolMath.windowsPerPage
        let page = FriendPaging.clamp(requested, friends: rows.count, size: size)
        let shown = rows.dropFirst(FriendPaging.offset(ofPage: page, size: size)).prefix(size)
        var buttons: [[TGInlineKeyboardButton]] = shown.compactMap { row in
            guard let hostId = row.host.id else { return nil }
            // The host's nick, then the manor (2026-12-24, the owner) — no count
            // of today's carols on the button (2026-12-20); the order still puts
            // the windows nobody has caroled today first.
            let label = "🕯 " + lingo.localize(keys.carolRow, locale: locale, interpolations: [
                "nick": row.host.nickname ?? "", "estate": row.host.estateName ?? "",
            ])
            return [TGInlineKeyboardButton(text: label, callbackData: "carol:win:\(CarolService.short(hostId)):\(page)")]
        }
        var pager: [TGInlineKeyboardButton] = []
        if page > 1 {
            pager.append(TGInlineKeyboardButton(
                text: "◀️ " + FriendPaging.range(ofPage: page - 1, friends: rows.count, size: size),
                callbackData: "carol:list:\(page - 1)"))
        }
        if page < FriendPaging.pageCount(friends: rows.count, size: size) {
            pager.append(TGInlineKeyboardButton(
                text: FriendPaging.range(ofPage: page + 1, friends: rows.count, size: size) + " ▶️",
                callbackData: "carol:list:\(page + 1)"))
        }
        if !pager.isEmpty { buttons.append(pager) }
        buttons.append([TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                               callbackData: "carol:palace")])
        _ = await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                             text: lines.joined(separator: "\n"),
                             replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: buttons), bot: context.bot)
    }

    /// К6: the host's manor and what a carol would lift each plot by.
    private static func drawWindow(hostId: UUID, event: GameEvent, dto: EventCarolsDTO, page: Int, messageId: Int,
                                   isPhoto: Bool, context: Context) async throws {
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
                                           callbackData: "carol:go:\(CarolService.short(hostId)):\(plot.slotIndex):\(page)")]
        }
        buttons.append([TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                               callbackData: "carol:list:\(page)")])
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
}
