//
//  CapitalController+Skakun.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Skakun in the Chancellery (2026-12-17, `content/spec/spec-skakun.md`):
//  the stable's horse, hired for zlatnyks — as fast as the Brychka, cheaper,
//  and carrying nothing, so it never speeds the wagon. The scribe writes a
//  «подорожня», as for the Brychka: at the royal stations a fresh horse waits.
//  Every screen is a caption edit of the palace's one bubble, as the
//  Brychka's are.
//
//  card ─length→ question ─«✅ Найняти»→ banner + the card again
//
//  The yes names its question: `treasury:skakun_ok:<index>:<price>:<seen>`,
//  `seen` being what the question saw of the Skakun's mark
//  (`WagonMath.hireStamp` on `fastUntil`). A length or a price a `/reload` moved,
//  and the second of a double tap, redraw the card and spend nothing.
//
//  🏇, 🐴 and 🟡 are prepended here or travel in values: Lingo drops a
//  `%{var}` that follows a supplementary-plane emoji in a template.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// The Chancellery's Skakun entry, if the shelf holds one.
    static var skakunItem: TreasuryItemDTO? {
        TreasuryCatalog.items.first { $0.kind == TreasuryKind.skakun.rawValue }
    }

    // MARK: - The card

    func editToSkakunCard(messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let item = Self.skakunItem, SkakunCatalog.offered else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let horse = try await HorseService.status(for: context.session, on: context.db)
        let screen = skakunCardScreen(item: item, horse: horse, balance: balance,
                                      lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The card's text and buttons — no database, so a test or a rehearsal
    /// reads the screen as a player will. `horse` is the hire as it stands:
    /// while the Skakun's part runs the card says so and what follows it, a
    /// running Rysak is named too, and the lengths carry a «+» — a length
    /// bought then adds to the Skakun.
    func skakunCardScreen(item: TreasuryItemDTO, horse: HorseService.Status?, balance: Int, lingo: Lingo, locale: String,
                          now: Date = Date()) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let fmt = { (seconds: TimeInterval) in Countdown.format(Int(seconds), lingo: lingo, locale: locale) }
        var lines = [
            "<b>\(lingo.localize(TreasuryCatalog.nameKey(item), locale: locale))</b>",
            "",
            lingo.localize("skakun.card.body", locale: locale, interpolations: [
                "road": fmt(SkakunCatalog.travelSeconds ?? TravelService.travelSeconds),
                "base": fmt(TravelService.travelSeconds),
                "wagon": fmt(WagonCatalog.travelSeconds)
            ]),
            ""
        ]
        let fast = horse?.isFast(now: now) == true
        if let yours = HorseDisplay.skakunYours(horse, lingo: lingo, locale: locale, now: now) {
            lines.append(HorseDisplay.skakunIcon + " " + yours)
        } else if let horse {
            lines.append(HorseDisplay.icon + " " + lingo.localize("stable.horse.yours", locale: locale, interpolations: [
                "time": Countdown.format(horse.secondsLeft(now: now), lingo: lingo, locale: locale)
            ]))
        }
        lines.append("🟡 " + lingo.localize("treasury.balance", locale: locale, interpolations: ["balance": "\(balance)"]))
        var rows: [[TGInlineKeyboardButton]] = SkakunCatalog.lengths.enumerated().map { index, length in
            let label = WagonDisplay.lengthLabel(minutes: length.minutes, lingo: lingo, locale: locale)
            return [TGInlineKeyboardButton(text: "\(HorseDisplay.skakunIcon) \(fast ? "+" : "")\(label) · 🟡 \(length.zlatnyks)",
                                           callbackData: "treasury:skakun_len:\(index)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_treasury", locale: locale),
                                            callbackData: "treasury:open")])
        return (lines.joined(separator: "\n"), rows)
    }

    // MARK: - The question

    func editToSkakunQuestion(index: Int, messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let length = SkakunCatalog.length(at: index) else {
            try await editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let horse = try await HorseService.status(for: context.session, on: context.db)
        let wagon = try await WagonService.status(for: context.session, on: context.db)
        let screen = skakunQuestion(index: index, length: length, fastUntil: horse?.fastUntil, balance: balance,
                                    brychkaLeft: wagon?.fastSecondsLeft(), lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// «🏇 Найняти скакуна на 7 днів за 30 златників?» — «ще на» while it runs —
    /// and the price as the zlatnyks' `RequirementLine`. While the Brychka runs
    /// a line says the road is already that fast with it (`spec-skakun.md`
    /// §3.5, the stable's line for the Rysak) — nothing is refused.
    func skakunQuestion(index: Int, length: ZlatnykHireLengthDTO, fastUntil: Date?, balance: Int, brychkaLeft: Int? = nil,
                        lingo: Lingo, locale: String,
                        now: Date = Date()) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let label = WagonDisplay.lengthLabel(minutes: length.minutes, lingo: lingo, locale: locale)
        let seen = WagonMath.hireStamp(end: fastUntil, now: now)
        let question = lingo.localize(seen != 0 ? "skakun.question_more" : "skakun.question", count: length.zlatnyks,
                                      locale: locale, interpolations: ["length": label, "price": "\(length.zlatnyks)"])
        let text = ([
            "\(HorseDisplay.skakunIcon) \(question)"
        ] + brychkaWarning("stable.warn.brychka_horse", left: brychkaLeft, lingo: lingo, locale: locale) + [
            "",
            RequirementLine.render(label: "🟡 " + lingo.localize("treasury.zlatnyks_label", locale: locale),
                                   have: balance, need: length.zlatnyks)
        ]).joined(separator: "\n")
        let rows = [[
            TGInlineKeyboardButton(text: lingo.localize("stable.hire.confirm", locale: locale),
                                   callbackData: "treasury:skakun_ok:\(index):\(length.zlatnyks):\(seen)"),
            TGInlineKeyboardButton(text: lingo.localize("stable.hire.cancel", locale: locale),
                                   callbackData: "treasury:item:\(Self.skakunItem?.id ?? "skakun")")
        ]]
        return (text, rows)
    }

    // MARK: - The hire

    /// `treasury:skakun_ok:<index>:<price>:<seen>`. The refusal is the tap's
    /// only answer, so the tap is answered late — in the `catch` too, so a
    /// throw never leaves the button spinning.
    func handleSkakunHire(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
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
                  let item = Self.skakunItem, let length = SkakunCatalog.length(at: index), length.zlatnyks == price else {
                await answer()
                try await editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            switch try await HorseService.hireSkakun(lengthIndex: index, seenStamp: seen, item: item,
                                                     for: context.session, on: context.db) {
            case .hired(_, _, let hired, let left):
                await answer()
                try await editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
                let label = WagonDisplay.lengthLabel(minutes: hired.minutes, lingo: lingo, locale: locale)
                await postStatusBanner("✅ " + lingo.localize("skakun.done", locale: locale, interpolations: [
                    "length": label, "paid": "🟡 −\(hired.zlatnyks)", "balance": "\(left)"
                ]), context: context)
            case .notEnough(let have, let need):
                await answer(lingo.localize("treasury.err.not_enough", locale: locale,
                                            interpolations: ["have": "\(have)", "need": "\(need)"]))
            case .notInTown:
                await answer(lingo.localize("skakun.not_in_town", locale: locale))
            case .unknownLength, .stale:
                await answer()
                try await editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
            }
        } catch {
            await answer()
            throw error
        }
    }
}
