//
//  HomeHaulScreen.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  «📦 Викласти на склад» under a return's «Принесено:» (2026-12-19, a
//  player's ask; the owner's picks, on the sample shown):
//
//    👇 Оберіть, куди далі              ← the hub's keyboard, a line of its own
//    🏰 Ви повертаєтеся додому. …       ← the return, its list, and the button
//    Принесено: • 🪵 Сосновий брус × 6 …
//          [ 📦 Викласти на склад ]
//
//  A message carries one markup — the hub's reply keyboard OR inline buttons —
//  so the walk's door sends the keyboard on its own line first, as the road
//  card does (`CLAUDE.md`: a reply keyboard lives on its message). The 🏕
//  report the watchman pushes has no keyboard and wears the button itself.
//
//  A death under Сонна настоянка brings the bag home and prints the same
//  list, so it carries the button too (the owner, 2026-12-19: «це ж
//  рахується як повернення») — on the walk's death screen and the 🏕 report.
//
//  The tap edits the message in place: the list stays, the button goes, the
//  result is its last line — so no line of it ever sits above a button. It
//  acts only at the manor (`atManor`), and a newer return that reached the
//  chat takes the older message's button away (`HomeHaulService.settle`).
//  Claimed in `MainController`'s callback chain, which every controller ends
//  in, so a tap works from any screen.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

enum HomeHaulScreen {

    static let callbackPrefix = "haul:put:"

    /// The walk's list, as `WalkReport` prints it (`renderBrought` before it) —
    /// none for a walk that turned at the gate or began before hauls were counted.
    static func lines(from state: ExplorationState) -> [HomeHaulMath.Line] {
        guard state.maxDepthKm >= 1, let haul = state.haul else { return [] }
        return haul.brought.map { HomeHaulMath.Line(itemId: $0.itemId, quantity: $0.quantity) }
    }

    /// The 🏕 report's list, under the same condition
    /// `PassiveExpeditionService.renderReport` prints it on: a run home, or a
    /// death under Сонна настоянка, which took nothing. A death that took the
    /// bag has no list and no button.
    static func lines(from report: PassiveReport) -> [HomeHaulMath.Line] {
        guard !report.died || report.warded else { return [] }
        return report.loot.map { HomeHaulMath.Line(itemId: $0.itemId, quantity: $0.pickedQuantity) }
    }

    /// Where the warehouse is in reach: at the manor — not on a walk, on the
    /// road or in town, `HealingService.canRest`'s three states read off the
    /// rows. A 🏕 run whose report is written is home already, as the bag's
    /// lock reads it (`InventoryController.passiveRun`): the button goes out
    /// with that report, a moment before the run's row is ended. Shared by the
    /// haul's tap and the meal's warehouse (`BagCard.storedAtHome`).
    static func atManor(_ user: User, on db: any Database) async throws -> Bool {
        let walk = try await ExplorationState.current(for: user, on: db)
        let walking = walk.map { !($0.isPassive && $0.reportJSON != nil) } ?? false
        let traveling = try await TravelState.current(for: user, on: db) != nil
        return HealingService.canRest(user, inExpedition: walking, onTheRoad: traveling)
    }

    /// Record the offer; nil when there is nothing to offer or the write
    /// failed — the return then goes out as before, without a button.
    static func offer(_ lines: [HomeHaulMath.Line], text: String, for user: User,
                      on db: any Database) async -> UUID? {
        guard !lines.isEmpty else { return nil }
        do {
            return try await HomeHaulService.offer(lines, text: text, for: user, on: db)
        } catch {
            appState?.logger.warning("[HAUL] \(user.telegramId) offer not written: \(error) — sent without the button")
            return nil
        }
    }

    static func markup(_ id: UUID, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(
            text: lingo.localize("haul.button.put", locale: locale),
            callbackData: callbackPrefix + id.uuidString)]])
    }

    /// Send the return with its button, then settle the offer: its message's
    /// id kept, every older offer closed and its button taken away. A failed
    /// send discards the new offer — the older one and its button stand — and
    /// throws, as the plain send it stands in for did.
    static func send(_ text: String, offer: UUID, to user: User, bot: TGBot,
                     db: any Database, lingo: Lingo) async throws {
        let markup = markup(offer, lingo: lingo, locale: user.locale)
        let sent: TGMessage
        do {
            sent = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(user.telegramId), text: widenedForButtons(text, markup), parseMode: .html,
                replyMarkup: .inlineKeyboardMarkup(markup)))
        } catch {
            try? await HomeHaulService.discard(offer, on: db)
            throw error
        }
        let replaced = (try? await HomeHaulService.settle(offer, messageId: sent.messageId, for: user, on: db)) ?? []
        for old in replaced {
            await takeButtonAway(chatId: user.telegramId, messageId: old, bot: bot)
        }
    }

    /// A message's words stay; only its button goes.
    static func takeButtonAway(chatId: Int64, messageId: Int, bot: TGBot) async {
        _ = try? await bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(chatId), messageId: messageId,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
    }

    // MARK: - The tap

    static func onCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                           context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        var answered = false
        func answer(_ alert: String? = nil) async {
            answered = true
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        do {
            guard let id = UUID(uuidString: String(data.dropFirst(callbackPrefix.count))) else {
                await answer()
                await takeButtonAway(chatId: message.chat.id, messageId: message.messageId, bot: context.bot)
                return
            }
            // The warehouse is at the manor: not on a walk (the bag is the
            // governor's on a 🏕 run), not on the road, not in town.
            guard try await atManor(context.session, on: context.db) else {
                await answer("📦 " + lingo.localize("haul.put.away", locale: locale))
                return
            }
            switch try await HomeHaulService.put(id, for: context.session, on: context.db) {
            case .stale:
                await answer(lingo.localize("haul.put.stale", locale: locale))
                await takeButtonAway(chatId: message.chat.id, messageId: message.messageId, bot: context.bot)
            case .nothingLeft:
                await answer(lingo.localize("haul.put.nothing", locale: locale))
                await takeButtonAway(chatId: message.chat.id, messageId: message.messageId, bot: context.bot)
            case .full(let used, let cap):
                // 📦 rides outside the template: Lingo drops a `%{}` after it.
                await answer("📦 " + lingo.localize("estate.warehouse.deposit_all.full", locale: locale,
                                                    interpolations: ["used": "\(used)", "cap": "\(cap)"]))
            case .stashed(let moved, let partial, let used, let cap, let text):
                await answer()
                let counts = ["count": "\(moved)", "used": "\(used)", "cap": "\(cap)"]
                let result = partial
                    ? "📦 " + lingo.localize("estate.warehouse.deposit_all.partial", count: moved, locale: locale,
                                            interpolations: counts)
                    : "✅ " + lingo.localize("haul.put.done", count: moved, locale: locale, interpolations: counts)
                        + " · 📦 " + lingo.localize("haul.put.capacity", locale: locale, interpolations: counts)
                await editScreen(message, text: text + "\n\n" + result, replyMarkup: nil, bot: context.bot)
            }
        } catch {
            // A throw ahead of the answer would spin the button.
            if !answered { await answer() }
            throw error
        }
    }
}
