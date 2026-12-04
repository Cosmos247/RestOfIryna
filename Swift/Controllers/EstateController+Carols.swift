//
//  EstateController+Carols.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The host's window at the manor (`event-christmas-2026-part2.md` §1 C 2):
//  «🕯 Засвітити вікно» on the manor's first screen while the carols run and the
//  window is dark, its question (К9: the bowl's items as `RequirementLine`s,
//  counted in the bag and the warehouse), the lighting (К10), and the window's
//  line on the manor's screen while it shines. The same screen says once that
//  the stranger came for an antler sold from the warehouse (О15).
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension EstateController {

    /// The manor screen's holiday lines: the window's state, and the antler's
    /// note once. Empty when there is nothing to say.
    static func rootHolidayLines(for user: User, on db: any Database, lingo: Lingo) async -> String {
        var lines: [String] = []
        if let (event, dto) = CarolService.open(), let userId = user.id,
           let window = try? await CarolService.window(of: userId, eventId: event.id, on: db), window.portions > 0 {
            lines.append("🕯 " + lingo.localize(event.keys.windowStatus, locale: user.locale, interpolations: [
                "bowl": "🥣 \(window.portions)", "n": "\(window.carols(on: GameDay.stamp()))",
                "cap": "\(dto.windowDailyCarols)",
            ]))
        }
        if let note = await ExplorationController.takeAntlerSaleNote(user, on: db, lingo: lingo) {
            lines.append(note)
        }
        return lines.isEmpty ? "" : "\n\n" + lines.joined(separator: "\n")
    }

    /// «🕯 Засвітити вікно» while the carols run and the window is dark.
    static func windowRow(for user: User, on db: any Database, lingo: Lingo) async -> [TGInlineKeyboardButton]? {
        guard let (event, _) = CarolService.open(), let userId = user.id else { return nil }
        if let window = try? await CarolService.window(of: userId, eventId: event.id, on: db), window.portions > 0 {
            return nil
        }
        return [TGInlineKeyboardButton(text: "🕯 " + lingo.localize(event.keys.windowButton, locale: user.locale),
                                       callbackData: "estate:window:ask")]
    }

    /// `estate:window:ask` (К9) and `estate:window:light`.
    static func handleWindow(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                             context: Context) async throws -> Bool {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        guard let (event, dto) = CarolService.open() else {
            await answer()
            return true
        }
        let keys = event.keys
        if data == "estate:window:light" {
            // A throw before the answer would spin the button (the house rule):
            // answer in the `catch`, then rethrow (the review of 2026-12-04).
            let outcome: CarolService.LightResult
            do {
                outcome = try await CarolService.lightWindow(context.session, on: context.db)
            } catch {
                await answer()
                throw error
            }
            switch outcome {
            case .short(let shortages):
                await answer(RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale))
                return true
            case .closed, .alreadyLit:
                await answer()
            case .lit(let portions):
                await answer()
                try await context.bot.sendMessage(session: context.session,
                                                  text: "🕯 " + lingo.localize(keys.windowLit, locale: locale,
                                                                              interpolations: ["bowl": "🥣 \(portions)"]),
                                                  parseMode: .html)
            }
            try await redrawRoot(message: message, context: context)
            return true
        }
        await answer()
        let stock = try await CraftingService.stock(for: context.session, on: context.db)
        var lines = ["🕯 <b>" + lingo.localize(keys.windowAskTitle, locale: locale) + "</b>",
                     lingo.localize(keys.windowAskBody, locale: locale)]
        for input in dto.bowlInputs {
            lines.append(RequirementLine.item(input.itemId, have: stock[input.itemId]?.total ?? 0, need: input.count,
                                              lingo: lingo, locale: locale, indent: ""))
        }
        let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: "🕯 " + lingo.localize(keys.windowAskLight, locale: locale),
                                   callbackData: "estate:window:light"),
            TGInlineKeyboardButton(text: lingo.localize("estate.back_home", locale: locale), callbackData: "estate:root"),
        ]])
        await editScreen(message, text: lines.joined(separator: "\n"), replyMarkup: markup, bot: context.bot)
        return true
    }

    /// The manor's first screen, as `estate:root` draws it.
    private static func redrawRoot(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let ctrl = Controllers.estateController
        let (text, markup) = try await ctrl.rootScreen(context: context)
        await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
    }
}
