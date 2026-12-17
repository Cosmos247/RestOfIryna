//
//  CapitalController+Brychka.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Brychka in the Chancellery (2026-12-17, `content/spec/spec-brychka.md`):
//  the wagon, hired for zlatnyks, faster than anything silver buys. The scribe
//  writes a «подорожня» — the old travel pass that gave a traveller the royal
//  post's horses (the owner's pick). Every screen is a caption edit of the
//  palace's one bubble, as the charters' are.
//
//  card ─length→ question ─«✅ Найняти»→ banner + the card again
//
//  The yes names its question: `treasury:brychka_ok:<index>:<price>:<seen>`,
//  `seen` being what the question saw of the Brychka's mark
//  (`WagonMath.hireStamp` on `fastUntil`). A length or a price a `/reload` moved,
//  and the second of a double tap, redraw the card and spend nothing.
//
//  🫏 and 🟡 are prepended here or travel in values: Lingo drops a `%{var}`
//  that follows a supplementary-plane emoji in a template.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// The Chancellery's Brychka entry, if the shelf holds one.
    static var brychkaItem: TreasuryItemDTO? {
        TreasuryCatalog.items.first { $0.kind == TreasuryKind.brychka.rawValue }
    }

    // MARK: - The card

    func editToBrychkaCard(messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let item = Self.brychkaItem, BrychkaCatalog.offered else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let wagon = try await WagonService.status(for: context.session, on: context.db)
        let screen = brychkaCardScreen(item: item, wagon: wagon, balance: balance,
                                       lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The card's text and buttons — no database, so a test or a rehearsal
    /// reads the screen as a player will. `wagon` is the wagon as it stands:
    /// while its Brychka part runs the card says so and what follows it, and
    /// the lengths carry a «+» — a length bought then adds to it.
    func brychkaCardScreen(item: TreasuryItemDTO, wagon: WagonService.Status?, balance: Int, lingo: Lingo, locale: String,
                           now: Date = Date()) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let fmt = { (seconds: TimeInterval) in Countdown.format(Int(seconds), lingo: lingo, locale: locale) }
        var lines = [
            "<b>\(lingo.localize(TreasuryCatalog.nameKey(item), locale: locale))</b>",
            "",
            lingo.localize("brychka.card.body", locale: locale, interpolations: [
                "cap": "\(WagonCatalog.capacity)",
                "road": fmt(BrychkaCatalog.travelSeconds ?? TravelService.travelSeconds),
                "base": fmt(TravelService.travelSeconds)
            ]),
            ""
        ]
        let fast = wagon?.isFast(now: now) == true
        if let yours = WagonDisplay.brychkaYours(wagon, lingo: lingo, locale: locale, now: now) {
            lines.append(WagonDisplay.icon + " " + yours)
        } else if let wagon, wagon.running {
            lines.append(WagonDisplay.statusLine(wagon, lingo: lingo, locale: locale, now: now))
        }
        lines.append("🟡 " + lingo.localize("treasury.balance", locale: locale, interpolations: ["balance": "\(balance)"]))
        var rows: [[TGInlineKeyboardButton]] = BrychkaCatalog.lengths.enumerated().map { index, length in
            let label = WagonDisplay.lengthLabel(minutes: length.minutes, lingo: lingo, locale: locale)
            return [TGInlineKeyboardButton(text: "\(WagonDisplay.icon) \(fast ? "+" : "")\(label) · 🟡 \(length.zlatnyks)",
                                           callbackData: "treasury:brychka_len:\(index)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_treasury", locale: locale),
                                            callbackData: "treasury:open")])
        return (lines.joined(separator: "\n"), rows)
    }

    // MARK: - The question

    func editToBrychkaQuestion(index: Int, messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let length = BrychkaCatalog.length(at: index) else {
            try await editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let wagon = try await WagonService.status(for: context.session, on: context.db)
        let horse = try await HorseService.status(for: context.session, on: context.db)
        let screen = brychkaQuestion(index: index, length: length, fastUntil: wagon?.fastUntil, balance: balance,
                                     skakunLeft: horse?.fastSecondsLeft(), lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// «🫏 Найняти бричку на 7 днів за 50 златників?» — «ще на» while it runs —
    /// and the price as the zlatnyks' `RequirementLine`. While the Skakun runs a
    /// line says it is not needed beside the Brychka (2026-12-17,
    /// `spec-skakun.md` §3.5) — nothing is refused.
    func brychkaQuestion(index: Int, length: ZlatnykHireLengthDTO, fastUntil: Date?, balance: Int, skakunLeft: Int? = nil,
                         lingo: Lingo, locale: String,
                         now: Date = Date()) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let label = WagonDisplay.lengthLabel(minutes: length.minutes, lingo: lingo, locale: locale)
        let seen = WagonMath.hireStamp(end: fastUntil, now: now)
        let question = lingo.localize(seen != 0 ? "brychka.question_more" : "brychka.question", count: length.zlatnyks,
                                      locale: locale, interpolations: ["length": label, "price": "\(length.zlatnyks)"])
        let text = ([
            "\(WagonDisplay.icon) \(question)"
        ] + hireWarning("brychka.warn.skakun", left: skakunLeft, lingo: lingo, locale: locale) + [
            "",
            RequirementLine.render(label: "🟡 " + lingo.localize("treasury.zlatnyks_label", locale: locale),
                                   have: balance, need: length.zlatnyks)
        ]).joined(separator: "\n")
        let rows = [[
            TGInlineKeyboardButton(text: lingo.localize("stable.hire.confirm", locale: locale),
                                   callbackData: "treasury:brychka_ok:\(index):\(length.zlatnyks):\(seen)"),
            TGInlineKeyboardButton(text: lingo.localize("stable.hire.cancel", locale: locale),
                                   callbackData: "treasury:item:\(Self.brychkaItem?.id ?? "brychka")")
        ]]
        return (text, rows)
    }

    // MARK: - The hire

    /// `treasury:brychka_ok:<index>:<price>:<seen>`. The refusal is the tap's
    /// only answer, so the tap is answered late — in the `catch` too, so a
    /// throw never leaves the button spinning.
    func handleBrychkaHire(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                           context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        do {
            let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            // The answer names its question: a length or a price a reload moved
            // since is not what the player agreed to.
            guard parts.count == 5, let index = Int(parts[2]), let price = Int(parts[3]), let seen = Int(parts[4]),
                  let item = Self.brychkaItem, let length = BrychkaCatalog.length(at: index), length.zlatnyks == price else {
                await answer()
                try await editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            switch try await WagonService.hireBrychka(lengthIndex: index, seenStamp: seen, item: item,
                                                      for: context.session, on: context.db) {
            case .hired(_, _, let hired, let left):
                await answer()
                try await editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
                let label = WagonDisplay.lengthLabel(minutes: hired.minutes, lingo: lingo, locale: locale)
                await postStatusBanner("✅ " + lingo.localize("brychka.done", locale: locale, interpolations: [
                    "length": label, "paid": "🟡 −\(hired.zlatnyks)", "balance": "\(left)"
                ]), context: context)
            case .notEnough(let have, let need):
                await answer(lingo.localize("treasury.err.not_enough", locale: locale,
                                            interpolations: ["have": "\(have)", "need": "\(need)"]))
            case .notInTown:
                await answer(lingo.localize("brychka.not_in_town", locale: locale))
            case .unknownLength, .stale:
                await answer()
                try await editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
            }
        } catch {
            await answer()
            throw error
        }
    }
}
