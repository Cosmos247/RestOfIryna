//
//  CapitalController+Compass.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass in the Chancellery (2026-12-17, `content/spec/spec-compass.md`
//  §3.2): one-time, it finds the last death's bag on the km where the player
//  fell (the walk's half: `ExplorationController+Compass`). Every screen is a
//  caption edit of the palace's one bubble, as the Brychka's are.
//
//  card ─«🧭 Купити»→ question ─«✅ Купити»→ banner + the card again
//
//  The yes names its question: `treasury:compass_ok:<price>:<held>`, `held`
//  being how many Compasses the question saw. A price a `/reload` moved, and
//  the second of a double tap, redraw the card and spend nothing.
//
//  🧭 and 🟡 are prepended here or travel in values: Lingo drops a `%{var}`
//  that follows a supplementary-plane emoji in a template.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// The Chancellery's Compass entry, if the shelf holds one.
    static var compassItem: TreasuryItemDTO? {
        TreasuryCatalog.items.first { $0.kind == TreasuryKind.compass.rawValue }
    }

    // MARK: - The card

    func editToCompassCard(messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let item = Self.compassItem, let userId = context.session.id else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: userId, on: context.db)) ?? 0
        let held = try await CompassService.count(of: userId, on: context.db)
        let screen = compassCardScreen(item: item, held: held, balance: balance,
                                       lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The card's text and buttons — no database, so a test or a rehearsal
    /// reads the screen as a player will.
    func compassCardScreen(item: TreasuryItemDTO, held: Int, balance: Int, lingo: Lingo,
                           locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let text = [
            "<b>\(lingo.localize(TreasuryCatalog.nameKey(item), locale: locale))</b>",
            "",
            lingo.localize("compass.card.body", locale: locale),
            "",
            "🧭 " + lingo.localize("compass.card.held", locale: locale, interpolations: ["count": "\(held)"]),
            "🟡 " + lingo.localize("treasury.balance", locale: locale, interpolations: ["balance": "\(balance)"])
        ].joined(separator: "\n")
        let rows = [
            [TGInlineKeyboardButton(text: "🧭 " + lingo.localize("compass.button.buy", locale: locale) + " · 🟡 \(item.price)",
                                    callbackData: "treasury:compass_buy")],
            [TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_treasury", locale: locale),
                                    callbackData: "treasury:open")]
        ]
        return (text, rows)
    }

    // MARK: - The question

    func editToCompassQuestion(messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let item = Self.compassItem, let userId = context.session.id else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: userId, on: context.db)) ?? 0
        let held = try await CompassService.count(of: userId, on: context.db)
        let screen = compassQuestion(item: item, held: held, balance: balance,
                                     lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// «🧭 Купити компас за 20 златників?» and the price as the zlatnyks'
    /// `RequirementLine`.
    func compassQuestion(item: TreasuryItemDTO, held: Int, balance: Int, lingo: Lingo,
                         locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let question = lingo.localize("compass.question", count: item.price, locale: locale,
                                      interpolations: ["price": "\(item.price)"])
        let text = [
            "🧭 \(question)",
            "",
            RequirementLine.render(label: "🟡 " + lingo.localize("treasury.zlatnyks_label", locale: locale),
                                   have: balance, need: item.price)
        ].joined(separator: "\n")
        let rows = [[
            TGInlineKeyboardButton(text: lingo.localize("compass.button.confirm", locale: locale),
                                   callbackData: "treasury:compass_ok:\(item.price):\(held)"),
            TGInlineKeyboardButton(text: lingo.localize("stable.hire.cancel", locale: locale),
                                   callbackData: "treasury:item:\(item.id)")
        ]]
        return (text, rows)
    }

    // MARK: - The purchase

    /// `treasury:compass_ok:<price>:<held>`. The refusal is the tap's only
    /// answer, so the tap is answered late — in the `catch` too, so a throw
    /// never leaves the button spinning.
    func handleCompassBuy(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                          context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        do {
            let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            // The answer names its question: a price a reload moved since is
            // not what the player agreed to.
            guard parts.count == 4, let price = Int(parts[2]), let held = Int(parts[3]),
                  let item = Self.compassItem, item.price == price else {
                await answer()
                try await editToCompassCard(messageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            // Sold in the palace: a Chancellery button left in chat buys
            // nothing on the road, at home or in the forest.
            guard context.session.location == TravelDestination.capital.rawValue,
                  try await TravelState.current(for: context.session, on: context.db) == nil else {
                await answer(lingo.localize("compass.not_in_town", locale: locale))
                return
            }
            switch try await CompassService.buy(item: item, seenHeld: held, for: context.session, on: context.db) {
            case .bought(_, let left):
                await answer()
                try await editToCompassCard(messageId: messageId, isPhoto: isPhoto, context: context)
                await postStatusBanner("✅ " + lingo.localize("compass.done", locale: locale, interpolations: [
                    "paid": "🟡 −\(item.price)", "balance": "\(left)"
                ]), context: context)
            case .notEnough(let have, let need):
                await answer(lingo.localize("treasury.err.not_enough", locale: locale,
                                            interpolations: ["have": "\(have)", "need": "\(need)"]))
            case .stale:
                await answer()
                try await editToCompassCard(messageId: messageId, isPhoto: isPhoto, context: context)
            }
        } catch {
            await answer()
            throw error
        }
    }
}
