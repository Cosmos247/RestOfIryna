//
//  CapitalController+Smelt.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  «🔥 Виплавити залізо» at the Master (`content/spec/spec-master-smelts.md`):
//  the card — his words, the ore and the silver, one piece or «Усі (N)» — and the
//  tap; and his smelting lesson, which opens the player's own workshop to it.
//  A caption edit of his photo, as every screen of his is. The smelt itself
//  is `MasterSmeltService`.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// `master:smelt` — the card; `master:smeltok:<times>:<counted>` — the
    /// smelt. A refusal is a modal, which must be the tap's only answer, so the
    /// second answers late, and a throw answers on its way out.
    static func onSmeltCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                                context: Context) async throws {
        let ctrl = Controllers.capitalController
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        let parts = data.split(separator: ":").map(String.init)
        guard parts.count == 4, parts[1] == "smeltok", let times = Int(parts[2]), let seen = Int(parts[3]) else {
            await answer()
            try await ctrl.editToSmelt(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let lingo = context.lingo, locale = context.session.locale
        let result: MasterSmeltService.SmeltResult
        do {
            result = try await MasterSmeltService.smelt(times: times, seen: seen, for: context.session, on: context.db)
        } catch {
            await answer()
            throw error
        }
        switch result {
        case .stale:
            await answer()
            try await ctrl.editToSmelt(messageId: messageId, isPhoto: isPhoto, context: context)
        case .smelted:
            await answer()
            await ctrl.postStatusBanner(smeltedBanner(result, lingo: lingo, locale: locale), context: context)
            try await ctrl.editToSmelt(messageId: messageId, isPhoto: isPhoto, context: context)
        case .missingMaterials, .notEnoughSilver, .noRoom:
            await answer(smeltRefusal(result, lingo: lingo, locale: locale))
        }
    }

    /// «✅ Виплавлено N× 🔩 … — у сумку 🎒 · −🪙 M», the smelt's and the lesson's.
    private static func smeltedBanner(_ result: MasterSmeltService.SmeltResult, lingo: Lingo, locale: String) -> String {
        guard case .smelted(let itemId, let quantity, let toBag, let toWagon, let fee) = result else { return "" }
        let item = ItemCatalog.find(itemId)
        // Every emoji rides in as a value: Lingo drops a `%{}` that follows
        // one in its template.
        let key = toWagon == 0 ? "furnace.alert.smelted"
            : (toBag == 0 ? "capital.master.smelt.done_wagon" : "capital.master.smelt.done_split")
        let line = lingo.localize(key, locale: locale, interpolations: [
            "qty": "\(quantity)", "icon": item?.icon ?? "",
            "name": item.map { lingo.localize($0.nameKey, locale: locale) } ?? itemId,
            "bag": "\(toBag)", "bag_icon": "🎒", "wagon": "\(toWagon)", "wagon_icon": WagonDisplay.icon
        ])
        return "✅ \(line) · \(FortuneDisplay.silver(-fee))"
    }

    /// The modal of a smelt or a lesson that moved nothing; nil when it is none.
    private static func smeltRefusal(_ result: MasterSmeltService.SmeltResult, lingo: Lingo, locale: String) -> String? {
        switch result {
        case .missingMaterials(let shortages):
            return RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale)
        case .notEnoughSilver(let have, let need):
            return lingo.localize("capital.trader.not_enough_silver", locale: locale,
                                  interpolations: ["have": "\(have)", "need": "\(need)"])
        case .noRoom:
            return "🎒 " + lingo.localize("capital.master.smelt.no_room", locale: locale)
        case .smelted, .stale:
            return nil
        }
    }

    // MARK: - The lesson (2026-12-23, `spec-master-smelts.md` §8)

    /// `master:learnsmelt` — the card; `master:learnsmeltok` — the lesson. The
    /// yes carries no stamp: a lesson already taken is `.stale` by itself.
    static func onSmeltLessonCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                                      context: Context) async throws {
        let ctrl = Controllers.capitalController
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        guard data == "master:learnsmeltok" else {
            await answer()
            try await ctrl.editToSmeltLesson(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let lingo = context.lingo, locale = context.session.locale
        let result: MasterSmeltService.SmeltResult
        do {
            result = try await MasterSmeltService.lesson(for: context.session, on: context.db)
        } catch {
            await answer()
            throw error
        }
        switch result {
        case .smelted:
            await answer()
            await ctrl.postStatusBanner(smeltedBanner(result, lingo: lingo, locale: locale), context: context)
            // His words and what was learned are a message of their own, as the
            // weapon lesson's are: the next banner deletes the last one.
            let learned = "🔥 " + lingo.localize("capital.master.smelt_lesson.learned", locale: locale, interpolations: [
                "workshop": lingo.localize("capital.master.lesson.workshop", locale: locale)
            ])
            _ = try? await context.bot.sendMessage(
                session: context.session,
                text: lingo.localize("capital.master.smelt_lesson.done", locale: locale) + "\n\n" + learned, parseMode: .html)
            await ctrl.editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
        case .stale:
            await answer()
            await ctrl.editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
        case .missingMaterials, .notEnoughSilver, .noRoom:
            await answer(smeltRefusal(result, lingo: lingo, locale: locale))
        }
    }

    /// His words, the price of the lesson — the workshop's own recipe and his
    /// fee, counted in the bag and the wagon in town — and the ⚠️ of a taken job
    /// or the open decree that waits for the same ore or boards. A card with
    /// nothing left to teach goes back to the menu, which no longer offers it.
    private func editToSmeltLesson(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let card = try await MasterSmeltService.lessonCard(for: context.session, on: context.db) else {
            await editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        var lines = ["<b>\(lingo.localize("capital.master.smelt_lesson.title", locale: locale))</b>", "",
                     lingo.localize("capital.master.smelt_lesson.intro", locale: locale), "",
                     "<b>\(lingo.localize("capital.master.lesson.price", locale: locale))</b>"]
        lines += card.inputs.map {
            RequirementLine.item($0.itemId, have: $0.have, need: $0.need, lingo: lingo, locale: locale, indent: "")
        }
        lines.append(RequirementLine.silver(have: context.session.silver, need: card.silver, lingo: lingo, locale: locale, indent: ""))
        lines += await QuestWarning.lines(itemIds: card.inputs.map(\.itemId), for: context.session, on: context.db,
                                          lingo: lingo, locale: locale)
        lines += shelfLines(await MasterSmeltService.notes(for: context.session, on: context.db), lingo: lingo, locale: locale)
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                         text: lines.joined(separator: "\n"),
                         replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [
                             [TGInlineKeyboardButton(text: lingo.localize("capital.master.smelt_lesson.button", locale: locale),
                                                     callbackData: "master:learnsmeltok")],
                             [TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale),
                                                     callbackData: "master:menu")]
                         ]), bot: context.bot)
    }

    /// «⚠️ Відкритий указ» for ore the open decree wants on the shelf.
    private func shelfLines(_ notes: MasterSmeltService.Notes, lingo: Lingo, locale: String) -> [String] {
        notes.shelf.map { row in
            "⚠️ " + lingo.localize("capital.master.smelt.decree_shelf", locale: locale, interpolations: [
                "name": lingo.localize(row.decreeKey, locale: locale), "have": "\(row.have)", "need": "\(row.need)",
                "icon": ItemCatalog.find(row.itemId)?.icon ?? ""
            ])
        }
    }

    func editToSmelt(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let card = try await MasterSmeltService.card(for: context.session, on: context.db) else {
            await editToMasterMenu(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let warnings = await QuestWarning.lines(itemIds: card.inputs.map(\.itemId), for: context.session, on: context.db,
                                                lingo: lingo, locale: locale)
        let notes = await MasterSmeltService.notes(for: context.session, on: context.db)
        let screen = smeltScreen(card, silver: context.session.silver, warnings: warnings, notes: notes,
                                 lingo: lingo, locale: locale)
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto, text: screen.text,
                         replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: screen.rows), bot: context.bot)
    }

    /// The card's text and buttons — no database. Under the price: the ⚠️ of a
    /// taken job, and of the open decree, that waits for the ore; then an ℹ️ for
    /// each job and decree that asks for a smelt he does not count.
    private func smeltScreen(_ card: MasterSmeltService.Card, silver: Int, warnings: [String], notes: MasterSmeltService.Notes,
                             lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        var lines = ["<b>\(lingo.localize("capital.master.button.smelt", locale: locale))</b>", "",
                     lingo.localize("capital.master.smelt.words", locale: locale), ""]
        lines += card.inputs.map {
            RequirementLine.item($0.itemId, have: $0.have, need: $0.need, lingo: lingo, locale: locale, indent: "")
        }
        lines.append(RequirementLine.silver(have: silver, need: card.silver, lingo: lingo, locale: locale, indent: ""))
        lines += warnings
        lines += shelfLines(notes, lingo: lingo, locale: locale)
        var uncounted = notes.jobKeys.map { ("capital.master.smelt.not_the_job", $0) }
        if let decreeKey = notes.decreeKey { uncounted.append(("capital.master.smelt.not_the_decree", decreeKey)) }
        if !uncounted.isEmpty { lines.append("") }
        lines += uncounted.map { key, nameKey in
            "ℹ️ " + lingo.localize(key, locale: locale, interpolations: ["name": lingo.localize(nameKey, locale: locale)])
        }
        var rows = [[TGInlineKeyboardButton(text: lingo.localize("furnace.detail.button.smelt", locale: locale),
                                            callbackData: "master:smeltok:1:\(card.covered)")]]
        if let all = card.all {
            let label = lingo.localize("kitchen.detail.button.cook_all", locale: locale, interpolations: ["count": "\(all)"])
            rows.append([TGInlineKeyboardButton(text: "🔥 \(label) · 🪙 \(all * card.silver)",
                                                callbackData: "master:smeltok:\(all):\(card.covered)")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.master.button.back", locale: locale),
                                            callbackData: "master:menu")])
        return (lines.joined(separator: "\n"), rows)
    }
}
