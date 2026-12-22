//
//  CapitalController+Tinctures.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 07.11.2026.
//
//  The fortune teller's tinctures (2026-11-07, the owner's idea,
//  `content/spec/spec-tinctures.md`): «🧪 Настоянки» on her screen opens this
//  one in the same bubble, and «🔙 Назад» leads back through her own
//  `fortune:show`. Every screen is a caption edit of her photo, so the list is
//  BUTTONS: a caption stops at 1,024.
//
//  The screens, each from the owner's approved sample:
//  - the list: the room, her words, one button per tincture;
//  - the card: what it does, then what it asks — counted in the BAG alone, as
//    the Master's are, because the capital has no warehouse — and her fee;
//    «🧪 Зварити» and «📌 У нотатник» under it;
//  - the brew: a banner, and the card redrawn with what is left. A refusal is a
//    modal and leaves the card standing.
//
//  The brew itself is `TinctureService`.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    // MARK: - Dispatch

    /// Every `tincture:` callback, answered exactly once. A shape this build
    /// does not know, or a recipe the content no longer holds, opens the list,
    /// the screen every one of them belongs to.
    static func onTinctureCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                                   context: Context) async throws {
        let ctrl = Controllers.capitalController
        let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let verb = parts.count > 1 ? parts[1] : ""
        // Only the brew carries a fourth part: what the card counted.
        let recipe = parts.count == 3 || (verb == "brew" && parts.count == 4) ? TinctureService.find(parts[2]) : nil
        switch (verb, recipe) {
        case ("brew", let recipe?):
            // A bare `tincture:brew:<id>` is from before 2026-12-05: it names
            // nothing it saw, so it only redraws the card.
            guard parts.count == 4, let seen = Int(parts[3]) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await ctrl.editToTinctureCard(recipe, messageId: messageId, isPhoto: isPhoto, context: context)
                return
            }
            try await ctrl.handleBrew(recipe, seen: seen, query: query, messageId: messageId, isPhoto: isPhoto, context: context)
        case ("pin", let recipe?):
            if try await RecipeNoteDisplay.toggle(.tincture(recipe.id), query: query, context: context) {
                try await ctrl.editToTinctureCard(recipe, messageId: messageId, isPhoto: isPhoto, context: context)
            }
        case ("card", let recipe?):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTinctureCard(recipe, messageId: messageId, isPhoto: isPhoto, context: context)
        default:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await ctrl.editToTinctures(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: - The list

    func editToTinctures(messageId: Int, isPhoto: Bool, context: Context) async {
        // Best-effort, like every edit here: a failed read only hides the marks.
        let held = (try? await TinctureService.heldForList(for: context.session, on: context.db)) ?? [:]
        let screen = tinctureScreen(held: held, silver: context.session.silver, lingo: context.lingo, locale: context.session.locale)
        await editTinctureScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The list's text and buttons — no database, so what the player reads is a
    /// value. A label leaves out the flask (the owner, 2026-11-09): the screen's
    /// title carries it, and the longest name would otherwise lose its «✅».
    func tinctureScreen(held: [String: Int], silver: Int, lingo: Lingo,
                        locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let text = "<b>\(lingo.localize("tincture.title", locale: locale))</b>\n\n"
            + lingo.localize("tincture.body", locale: locale) + "\n\n"
            + "<i>\(lingo.localize("tincture.quote", locale: locale))</i>"
        var rows = TinctureService.recipes.map { recipe in
            let label = itemLabel(recipe.output.itemId, lingo: lingo, locale: locale)
            let plain = label.hasPrefix("🧪") ? String(label.dropFirst()) : label
            return [TGInlineKeyboardButton(text: ReadyMark.label(plain, ready: ReadyChecks.recipe(recipe, held: held, silver: silver)),
                                           callbackData: "tincture:card:\(recipe.id)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.back", locale: locale),
                                            callbackData: "fortune:show")])
        return (text, rows)
    }

    // MARK: - The card

    func editToTinctureCard(_ recipe: Recipe, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let held = try await TinctureService.held(recipe, for: context.session, on: context.db)
        let pinned = try await RecipeNoteService.isPinned(.tincture(recipe.id), for: context.session, on: context.db)
        // Her own jobs wait for the venom, the feather and the herbs her
        // cauldron takes (2026-11-22, the owner's pick): the card says so
        // before the tap, as the bag's card and the trader do.
        var warnings = await QuestWarning.lines(itemIds: recipe.inputs.map(\.itemId), for: context.session,
                                                on: context.db, lingo: context.lingo, locale: context.session.locale)
        // On the King's ration the thrift adds next to nothing (2026-12-22):
        // said before the silver is spent.
        if ItemCatalog.find(recipe.output.itemId)?.vigorThrift != nil,
           let noStack = RationDisplay.noStack(for: context.session, lingo: context.lingo) {
            warnings.append(noStack)
        }
        guard let card = tinctureCard(recipe, held: held, silver: context.session.silver, pinned: pinned,
                                      warnings: warnings,
                                      lingo: context.lingo, locale: context.session.locale) else {
            await editToTinctures(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        await editTinctureScreen(card.text, rows: card.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// A card's text and buttons for what the bag holds and what the purse
    /// holds, with a `⚠️` line under the price for each taken job one of the
    /// ingredients feeds (`QuestWarning`) and the ration's 🍞 line. Nil when the recipe's output left
    /// the content.
    func tinctureCard(_ recipe: Recipe, held: [String: Int], silver: Int, pinned: Bool,
                      warnings: [String] = [],
                      lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]])? {
        guard let item = ItemCatalog.find(recipe.output.itemId) else { return nil }
        var lines = ["<b>\(itemLabel(item.id, lingo: lingo, locale: locale))</b>", ""]
        if let description = item.descriptionKey {
            lines += ["<i>\(lingo.localize(description, locale: locale))</i>", ""]
        }
        lines += [BagCard.effectLine(item, lingo: lingo, locale: locale), ""]
        lines += recipe.inputs.map {
            RequirementLine.item($0.itemId, have: held[$0.itemId] ?? 0, need: $0.quantity,
                                 lingo: lingo, locale: locale, indent: "")
        }
        lines.append(RequirementLine.silver(have: silver, need: recipe.silverFee, lingo: lingo, locale: locale, indent: ""))
        lines += warnings
        // The brew names what the card counted (`TinctureService.stamp`,
        // 2026-12-05): a double tap brewed twice, the second tap carrying the
        // same button.
        let seen = TinctureService.stamp(recipe, held: held, silver: silver)
        let rows: [[TGInlineKeyboardButton]] = [
            [TGInlineKeyboardButton(text: lingo.localize(recipe.category.actionButtonKey, locale: locale),
                                    callbackData: "tincture:brew:\(recipe.id):\(seen)")],
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "tincture:pin:\(recipe.id)", lingo: lingo, locale: locale),
            [TGInlineKeyboardButton(text: lingo.localize("capital.fortune.button.back", locale: locale),
                                    callbackData: recipe.category.backCallbackData)]
        ]
        return (lines.joined(separator: "\n"), rows)
    }

    // MARK: - The brew

    /// A refusal is a modal, which must be the tap's only answer, so this
    /// answers late, and a throw answers on its way out rather than spinning
    /// the button.
    private func handleBrew(_ recipe: Recipe, seen: Int, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                            context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        func alert(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        let result: TinctureService.BrewResult
        do {
            result = try await TinctureService.brew(recipe, seen: seen, for: context.session, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        switch result {
        case .stale:
            // The first tap brewed it and its banner stands; the card shows
            // what is left.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await editToTinctureCard(recipe, messageId: messageId, isPhoto: isPhoto, context: context)
        case .brewed(let itemId, let quantity, let fee):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            // 🧪 and 🪙 arrive inside values or after the template: Lingo drops
            // a `%{}` that follows an emoji in its template.
            let brewed = lingo.localize(recipe.category.craftedAlertKey, locale: locale, interpolations: [
                "item": itemLabel(itemId, lingo: lingo, locale: locale), "qty": "\(quantity)"
            ])
            await postStatusBanner("✅ \(brewed) · \(FortuneDisplay.silver(-fee))", context: context)
            try await editToTinctureCard(recipe, messageId: messageId, isPhoto: isPhoto, context: context)
        case .missingMaterials(let shortages):
            await alert(RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale))
        case .notEnoughSilver(let have, let need):
            await alert(lingo.localize("capital.trader.not_enough_silver", locale: locale,
                                       interpolations: ["have": "\(have)", "need": "\(need)"]))
        case .noRoom:
            await alert(lingo.localize("tincture.no_room", locale: locale))
        }
    }

    private func editTinctureScreen(_ text: String, rows: [[TGInlineKeyboardButton]], messageId: Int, isPhoto: Bool,
                                    context: Context) async {
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                         text: text, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: rows), bot: context.bot)
    }
}
