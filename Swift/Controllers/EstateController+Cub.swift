//
//  EstateController+Cub.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The wolf cub at the manor (`content/spec/event-christmas-2026.md` §4.2, §4.4):
//  its button in «🏠 Дім», its card — the stage's own picture swapped in place,
//  its line, «🤍 Турбота» and today's care — and the two taps. Care pays light,
//  never growth: a feeding takes the stage's portion of raw meat, bag first then
//  warehouse, in one transaction; a stroke is free; each once a game day, +1 🤍.
//  Every button carries the game day it was drawn for, so a second tap, or a tap
//  on a card left from yesterday, redraws the card and takes nothing.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

/// A feeding whose meat moved between the count and the write.
private enum CubFeedError: Error { case stockMoved }

extension EstateController {

    /// «🐺 Вовченя» (from the young wolf «🐺 Вовк») for «🏠 Дім», with what
    /// today's care still waits for after the name («🐺 Вовченя 🥩»,
    /// `CubMath.careMark`), or nil when the player has no cub in an open holiday.
    static func cubButtonLabel(for user: User, on db: any Database, lingo: Lingo) async -> String? {
        guard let (event, cub, stage) = await ExplorationController.playersCub(user, on: db) else { return nil }
        let name = "🐺 " + lingo.localize(event.keys.cubButton(wolf: stage == .wolf), locale: user.locale)
        let mark = CubMath.careMark(fedDay: cub.fedDay, strokedDay: cub.strokedDay, today: GameDay.stamp())
        return mark.map { "\(name) \($0)" } ?? name
    }

    /// `estate:home:cub`, `estate:cub:feed:<day>`, `estate:cub:stroke:<day>`.
    static func handleCub(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                          context: Context) async throws -> Bool {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        // The holiday closed, or the cub is gone: back to the house.
        guard let (event, cub, stage) = await ExplorationController.playersCub(context.session, on: context.db),
              let dto = event.dto.cub else {
            await answer()
            await redrawHome(message: message, context: context)
            return true
        }
        let today = GameDay.stamp()

        if data.hasPrefix("estate:cub:") {
            // The cub's card lives at the manor; while a walk stands the player
            // is not there, and the meat would come out of the walker's bag.
            if try await ExplorationState.current(for: context.session, on: context.db) != nil {
                await answer(alert: lingo.localize("estate.blocked_by_expedition", gender: context.session.gender,
                                                   locale: locale))
                return true
            }
            let parts = data.split(separator: ":").map(String.init)
            let action = parts.count == 4 ? parts[2] : ""
            let shownDay = parts.count == 4 ? parts[3] : ""
            if shownDay == today, action == "feed", cub.fedDay != today {
                let portion = dto.portion(stage)
                let stock = try await CraftingService.stock(for: context.session, on: context.db)[dto.itemId]
                    ?? CraftingService.StockLine(bag: 0, warehouse: 0)
                if stock.total < portion {
                    await answer(alert: RequirementLine.shortageModal(
                        [CraftingService.Shortage(itemId: dto.itemId, need: portion, have: stock.total)],
                        lingo: lingo, locale: locale))
                    return true
                }
                let user = context.session
                // A store that moved since the count throws, so the transaction
                // rolls back whole — never a bag emptied for a cub left unfed.
                let fed: Bool
                do {
                    try await context.db.transaction { tx in
                        let fromBag = min(portion, stock.bag)
                        if fromBag > 0, try await !InventoryEntry.remove(dto.itemId, quantity: fromBag, from: user, on: tx) {
                            throw CubFeedError.stockMoved
                        }
                        let fromWarehouse = portion - fromBag
                        if fromWarehouse > 0,
                           try await !WarehouseEntry.remove(dto.itemId, quantity: fromWarehouse, from: user, on: tx) {
                            throw CubFeedError.stockMoved
                        }
                        cub.care += 1
                        cub.fedDay = today
                        try await cub.save(on: tx)
                    }
                    fed = true
                } catch CubFeedError.stockMoved {
                    // The meat moved between the count and the write: the
                    // card is redrawn from what is there now.
                    cub.care = (try? await EventCub.find(for: user, eventId: event.id, on: context.db))?.care ?? cub.care
                    cub.fedDay = nil
                    fed = false
                }
                if fed {
                    await sendReaction(lingo.localize(event.keys.cubFed(stage), locale: locale), icon: "🥩",
                                       care: cub.care, event: event, context: context)
                }
            } else if shownDay == today, action == "stroke", cub.strokedDay != today {
                cub.care += 1
                cub.strokedDay = today
                try await cub.save(on: context.db)
                await sendReaction(lingo.localize(event.keys.cubStroked(stage), locale: locale), icon: "🤍",
                                   care: cub.care, event: event, context: context)
            }
            // Done, stale or repeated — the card as it stands now.
        }

        await answer()
        let (text, markup) = try await cubCard(event: event, cub: cub, stage: stage, today: today, context: context)
        let art = "\(projectPath)/Assets/events/\(event.id)/cub_\(stage.key).jpg"
        if FileManager.default.fileExists(atPath: art) {
            await editScreen(message, art: art, text: text, replyMarkup: markup, bot: context.bot)
        } else {
            await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
        }
        return true
    }

    /// The card: the stage's heading and line, «🤍 Турбота», today's care.
    private static func cubCard(event: GameEvent, cub: EventCub, stage: CubStage, today: String,
                                context: Context) async throws -> (String, TGInlineKeyboardMarkup) {
        let lingo = context.lingo
        let locale = context.session.locale
        let keys = event.keys
        let fed = cub.fedDay == today
        let stroked = cub.strokedDay == today
        var lines = [
            "<b>🐺 " + lingo.localize(keys.cubCardTitle(stage), locale: locale) + "</b>",
            lingo.localize(keys.cubCardBody(stage), locale: locale),
            "",
            "🤍 " + lingo.localize(keys.cubCardCare, locale: locale, interpolations: ["n": "\(cub.care)"]),
        ]
        if fed && stroked {
            lines.append(lingo.localize(keys.cubCardDone, locale: locale))
        } else {
            lines.append(lingo.localize(keys.cubCardToday, locale: locale))
            if fed {
                lines.append("🥩 " + lingo.localize(keys.cubCardFed, locale: locale))
            } else if let dto = event.dto.cub {
                let have = try await CraftingService.stock(for: context.session, on: context.db)[dto.itemId]?.total ?? 0
                lines.append(RequirementLine.item(dto.itemId, have: have, need: dto.portion(stage),
                                                  lingo: lingo, locale: locale, indent: ""))
            }
        }
        var actions: [TGInlineKeyboardButton] = []
        if !fed {
            actions.append(TGInlineKeyboardButton(text: "🥩 " + lingo.localize(keys.cubCardFeed, locale: locale),
                                                  callbackData: "estate:cub:feed:\(today)"))
        }
        if !stroked {
            actions.append(TGInlineKeyboardButton(text: "🤍 " + lingo.localize(keys.cubCardStroke, locale: locale),
                                                  callbackData: "estate:cub:stroke:\(today)"))
        }
        var rows: [[TGInlineKeyboardButton]] = actions.isEmpty ? [] : [actions]
        rows.append([TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale),
                                            callbackData: "estate:home")])
        return (lines.joined(separator: "\n"), TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// The cub's answer to the tap, a message of its own under the card, and
    /// the new «🤍 Турбота».
    private static func sendReaction(_ line: String, icon: String, care: Int, event: GameEvent,
                                     context: Context) async {
        let careLine = "🤍 " + context.lingo.localize(event.keys.cubCardCare, locale: context.session.locale,
                                                      interpolations: ["n": "\(care)"])
        _ = try? await context.bot.sendMessage(session: context.session, text: "\(icon) \(line)\n\(careLine)",
                                               parseMode: .html, replyMarkup: nil)
    }

    /// The house, as `estate:home` draws it.
    private static func redrawHome(message: TGMaybeInaccessibleMessage, context: Context) async {
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        let text = ctrl.homeText(lingo: context.lingo, locale: locale)
        let markup = await ctrl.homeMarkup(context: context)
        if let art = screenArt(for: "estate:home", estateLevel: context.session.estateLevel) {
            await editScreen(message, art: art, text: text, replyMarkup: markup, bot: context.bot)
        } else {
            await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
        }
    }
}
