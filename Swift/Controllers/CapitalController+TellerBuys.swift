//
//  CapitalController+TellerBuys.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  What the fortune teller buys (`content/spec/spec-teller-buys.md`): «💸 Продати»
//  on her screen opens this list in the same bubble — a caption edit of her photo
//  — and «🔙 Назад» leads back through her own `fortune:show`. One list, no
//  categories: the herbs and the trophies she pays for (`fortune.json` → `buys`)
//  that the player has in the bag or on the wagon in town.
//
//  The quantity question, «💰 Продати всі» and the sale are the trader's
//  (`openTraderBulkPrompt`, `handleTraderSellAll`, `TraderService.sell`) with
//  `TownBuyer.teller` as the buyer. One thing differs, on the owner's word: a
//  lone unit is asked about too, by a yes or no of its own that says she sells
//  nothing back (`tellerPriceOfLoneUnit`).
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// Every `teller:` callback, answered exactly once: `teller:list`,
    /// `teller:sell:<item>`, `teller:sellall:<item>:<count>`, `teller:cancelN`.
    /// Anything else opens the list.
    static func onTellerCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                                 context: Context) async throws {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        let ctrl = Controllers.capitalController
        let parts = data.split(separator: ":").map(String.init)
        switch (parts.count > 1 ? parts[1] : "", parts.count) {
        case ("cancelN", 2):
            await cancelQuestion(messageId: messageId, context: context)
        case ("sellall", 4):
            guard let count = Int(parts[3]) else { return }
            try await ctrl.handleTraderSellAll(itemId: parts[2], count: count, buyer: .teller,
                                               promptMessageId: messageId, context: context)
        case ("sell", 3):
            // An old row — sold out since, or dropped by a `/reload` — asks
            // nothing: the list is drawn as it stands.
            let stock = try await WagonService.townStock(of: parts[2], for: context.session, on: context.db)
            guard TownBuyer.teller.price(of: parts[2]) != nil, stock.bag + stock.wagon > 0 else {
                try await ctrl.editToTellerBuys(messageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            try await ctrl.openTraderBulkPrompt(direction: .sell, buyer: .teller, itemId: parts[2],
                                                traderScreenMessageId: messageId, isPhoto: isPhoto, context: context)
        default:
            try await ctrl.editToTellerBuys(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    func editToTellerBuys(messageId: Int, isPhoto: Bool, context: Context) async throws {
        var held: [(item: Item, price: Int, bag: Int, wagon: Int)] = []
        for row in FortuneCatalog.buys {
            guard let item = ItemCatalog.find(row.itemId) else { continue }
            let stock = try await WagonService.townStock(of: row.itemId, for: context.session, on: context.db)
            if stock.bag + stock.wagon > 0 { held.append((item, row.silver, stock.bag, stock.wagon)) }
        }
        let screen = tellerBuysScreen(held: held, silver: context.session.silver,
                                      lingo: context.lingo, locale: context.session.locale)
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                         text: screen.text, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: screen.rows),
                         bot: context.bot)
    }

    /// The list's text and buttons for what the player holds — no database.
    private func tellerBuysScreen(held: [(item: Item, price: Int, bag: Int, wagon: Int)], silver: Int, lingo: Lingo,
                                  locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        var lines = ["<b>\(lingo.localize("teller.title", locale: locale))</b>", "",
                     lingo.localize("teller.body", locale: locale), "",
                     "<i>\(lingo.localize("teller.quote", locale: locale))</i>", "",
                     "🪙 " + lingo.localize("capital.trader.silver_balance", locale: locale,
                                           interpolations: ["silver": "\(silver)"])]
        if held.isEmpty { lines += ["", lingo.localize("teller.empty", locale: locale)] }
        var rows = held.map { row in
            [TGInlineKeyboardButton(text: sellRowLabel(row.item, bag: row.bag, wagon: row.wagon, price: row.price,
                                                       lingo: lingo, locale: locale),
                                    callbackData: "teller:sell:\(row.item.id)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.back", locale: locale),
                                            callbackData: "fortune:show")])
        return (lines.joined(separator: "\n"), rows)
    }
}
