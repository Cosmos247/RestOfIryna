//
//  CapitalController+Renames.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The Chancellery's rename charters (2026-12-16, the owner's quizzes,
//  `content/spec/spec-chancellery.md`): «📜 Грамота про зміну імені» and
//  «📜 Грамота про зміну назви маєтку». The card, the preview and the receipt
//  are caption edits of the palace's one bubble, as the class change's are;
//  only the question is a message of its own, because it waits for typed text.
//
//  card ─«✏️ Вписати …»→ question ─typed name→ preview ─«✅ Скріпити печаткою»→ banner
//
//  - The typed name is read by `CharterRename.read` — registration's rule and
//    lengths, the current name, a reply-keyboard label — and a nickname is
//    asked of `NameService` before the preview, so the preview never shows a
//    name the seal would refuse. A refusal edits the question in place and it
//    stays open, as the trader's quantity question does.
//  - The accepted name waits for the seal in `EphemeralChatState.heldRename`:
//    it does not fit a callback. The seal names the old name, the new one and
//    the price by `CharterRename.sealData`, so a stale or a second tap pays
//    nothing.
//  - Emoji stay out of the templates ahead of a placeholder (Lingo counts a
//    placeholder's offset in Characters): ✏️, ✅ and 🟡 are prepended here.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    /// The key segment of a target's own lines: `treasury.rename.<part>.*`.
    private func renameKeyPart(_ target: CharterRename.Target) -> String {
        switch target {
        case .nickname:   return "nickname"
        case .estateName: return "estate"
        }
    }

    /// Every reply-keyboard label of the game's common buttons, in every
    /// locale. A label passes the name rule («🏰 Маєток»), so it is a tap, not
    /// an answer (`CharterRename.Verdict.buttonLabel`).
    func replyButtonLabels(lingo: Lingo) -> Set<String> {
        Set(Commands.allCases.flatMap { $0.buttonsForAllLocales(lingo: lingo).map(\.text) })
    }

    // MARK: - The card

    func editToRenameCard(item: TreasuryItemDTO, messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let target = TreasuryKind(rawValue: item.kind)?.renames else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let screen = renameCardScreen(item: item, target: target, current: RenameService.current(target, of: context.session),
                                      balance: balance, lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The card's text and buttons — no database, so a test or a rehearsal
    /// reads the screen exactly as a player will. Shown whatever the balance:
    /// looking is free, and the seal refuses with the shortage.
    func renameCardScreen(item: TreasuryItemDTO, target: CharterRename.Target, current: String?, balance: Int,
                          lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let part = renameKeyPart(target)
        let text = "<b>\(lingo.localize(TreasuryCatalog.nameKey(item), locale: locale))</b>\n\n"
            + lingo.localize("treasury.rename.\(part).body", locale: locale) + "\n\n"
            + lingo.localize("treasury.rename.current", locale: locale,
                             interpolations: ["name": TelegramHTML.escaped(current ?? "")]) + "\n"
            + lingo.localize("treasury.price_label", locale: locale) + "\n"
            + RequirementLine.render(label: "🟡 " + lingo.localize("treasury.zlatnyks_label", locale: locale),
                                     have: balance, need: item.price)
        let rows = [
            [TGInlineKeyboardButton(text: lingo.localize("treasury.rename.\(part).ask", locale: locale),
                                    callbackData: "treasury:rename_ask:\(item.id)")],
            [TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_treasury", locale: locale),
                                    callbackData: "treasury:open")]
        ]
        return (text, rows)
    }

    // MARK: - The question

    /// The question's text: what to type and how long it may be, the lengths
    /// read from the rule, never typed into the copy.
    func renamePromptText(_ target: CharterRename.Target, lingo: Lingo, locale: String) -> String {
        "✏️ " + lingo.localize("treasury.rename.\(renameKeyPart(target)).prompt", count: target.length.upperBound,
                               locale: locale, interpolations: ["min": "\(target.length.lowerBound)",
                                                                "max": "\(target.length.upperBound)"])
    }

    private func renamePromptKeyboard(lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("treasury.rename.cancel", locale: locale),
                                   callbackData: "treasury:rename_cancel")
        ]])
    }

    /// «✏️ Вписати …» on the card, or «✏️ Інше …» on the preview — which draws
    /// the card back first (`redrawCard`), so no seal stays live above a new
    /// question. Any name held for an earlier preview is dropped.
    func openRenameQuestion(itemId: String, redrawCard: Bool, screenMessageId: Int, isPhoto: Bool,
                            context: Context) async throws {
        guard let item = TreasuryCatalog.find(itemId), let target = TreasuryKind(rawValue: item.kind)?.renames else {
            try await editToTreasury(messageId: screenMessageId, isPhoto: isPhoto, context: context)
            return
        }
        let telegramId = context.session.telegramId
        await EphemeralChatState.shared.dropHeldRename(telegramId: telegramId)
        if redrawCard {
            try await editToRenameCard(item: item, messageId: screenMessageId, isPhoto: isPhoto, context: context)
        }
        let locale = context.session.locale
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(telegramId),
            text: widenedForButtons(renamePromptText(target, lingo: context.lingo, locale: locale), .inlineKeyboardMarkup(renamePromptKeyboard(lingo: context.lingo, locale: locale))),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(renamePromptKeyboard(lingo: context.lingo, locale: locale))
        ))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingRenameQuestion(
            telegramId: telegramId,
            question: .init(itemId: item.id, promptMessageId: sent.messageId,
                            screenMessageId: screenMessageId, screenIsPhoto: isPhoto))
    }

    // MARK: - The answer

    /// The text typed while a rename question is open, read on the capital's
    /// router (`unmatched`). False when there is no question, or when the text
    /// is a reply-keyboard label: that falls through to the capital's usual
    /// handling, and the question stays open.
    func handleRenameAnswer(context: Context) async throws -> Bool {
        let telegramId = context.session.telegramId
        guard let text = context.update.message?.text,
              let question = await EphemeralChatState.shared.peekPendingRenameQuestion(telegramId: telegramId) else {
            return false
        }
        let lingo = context.lingo, locale = context.session.locale
        guard let item = TreasuryCatalog.find(question.itemId), let target = TreasuryKind(rawValue: item.kind)?.renames else {
            // The entry left the shelf by a reload: the question goes with it.
            _ = await EphemeralChatState.shared.takePendingRenameQuestion(telegramId: telegramId)
            await Self.removeStaleButtons(messageId: question.promptMessageId, chatId: .chat(telegramId), bot: context.bot)
            try await editToTreasury(messageId: question.screenMessageId, isPhoto: question.screenIsPhoto, context: context)
            return true
        }
        let part = renameKeyPart(target)
        let refusal: String
        switch CharterRename.read(text, current: RenameService.current(target, of: context.session), target: target,
                                  buttonLabels: replyButtonLabels(lingo: lingo)) {
        case .buttonLabel:
            return false
        case .violation(let violation):
            let reason: String
            switch violation {
            case .edgeSpace:         reason = "edge_space"
            case .consecutiveSpaces: reason = "consecutive_spaces"
            case .tooShort:          reason = "too_short"
            case .tooLong:           reason = "too_long"
            case .invalidCharacters: reason = "invalid_chars"
            }
            // Registration's own lines: the nickname's and the estate's.
            refusal = lingo.localize("registration.\(target == .nickname ? "nickname" : "estate").\(reason)", locale: locale)
        case .unchanged:
            refusal = lingo.localize("treasury.rename.\(part).unchanged", locale: locale)
        case .accepted(let name):
            if try await RenameService.isTaken(name, target, for: context.session, on: context.db) {
                refusal = Registration.takenLine(name, lingo: lingo, locale: locale)
                break
            }
            _ = await EphemeralChatState.shared.takePendingRenameQuestion(telegramId: telegramId)
            await Self.removeStaleButtons(messageId: question.promptMessageId, chatId: .chat(telegramId), bot: context.bot)
            await EphemeralChatState.shared.holdRename(telegramId: telegramId, .init(itemId: item.id, name: name))
            let screen = renamePreviewScreen(item: item, target: target,
                                             old: RenameService.current(target, of: context.session) ?? "",
                                             new: name, lingo: lingo, locale: locale)
            await editTreasuryScreen(screen.text, rows: screen.rows, messageId: question.screenMessageId,
                                     isPhoto: question.screenIsPhoto, context: context)
            return true
        }
        // Refused: the question says why, in place, and waits for another name.
        await editScreen(chatId: .chat(telegramId), messageId: question.promptMessageId, isPhoto: false,
                         text: renamePromptText(target, lingo: lingo, locale: locale) + "\n\n" + refusal,
                         replyMarkup: renamePromptKeyboard(lingo: lingo, locale: locale), bot: context.bot)
        return true
    }

    // MARK: - The preview

    func renamePreviewScreen(item: TreasuryItemDTO, target: CharterRename.Target, old: String, new: String,
                             lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let part = renameKeyPart(target)
        var line = lingo.localize("treasury.rename.\(part).confirm", locale: locale, interpolations: ["price": "🟡 \(item.price)"])
        if target == .nickname {
            line += " " + lingo.localize("treasury.rename.nickname.undo", locale: locale)
        }
        let text = "<b>📜 «\(TelegramHTML.escaped(old))» → «\(TelegramHTML.escaped(new))»</b>\n\n" + line
        let rows = [
            [TGInlineKeyboardButton(text: lingo.localize("treasury.button.change_class", locale: locale),
                                    callbackData: CharterRename.sealData(itemId: item.id, old: old, new: new, price: item.price))],
            [TGInlineKeyboardButton(text: lingo.localize("treasury.rename.\(part).again", locale: locale),
                                    callbackData: "treasury:rename_again:\(item.id)")]
        ]
        return (text, rows)
    }

    // MARK: - The seal

    /// «✅ Скріпити печаткою». It names the entry, the name the preview started
    /// from, the name it showed and the price it quoted; the name itself waits
    /// in `heldRename`. A refusal is the tap's only answer, as a modal; an
    /// unexpected throw is answered before it is rethrown, so the button never
    /// spins.
    func handleRenameSeal(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                          context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        func ack() async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        }
        func alert(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        guard let seal = CharterRename.parseSeal(data), let item = TreasuryCatalog.find(seal.itemId),
              let target = TreasuryKind(rawValue: item.kind)?.renames else {
            await ack()
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let now = CharterRename.stamp(RenameService.current(target, of: context.session))
        // The second of a double tap finds the name already the one sealed: the
        // first one's banner and screen stand.
        if now == seal.new, seal.old != seal.new {
            await ack()
            return
        }
        // Not the preview this player saw: another name to start from, another
        // price, or a held name a restart forgot. The card is drawn again.
        let held = await EphemeralChatState.shared.heldRename(telegramId: telegramId)
        guard now == seal.old, seal.price == item.price, let held, held.itemId == item.id,
              CharterRename.stamp(held.name) == seal.new else {
            await ack()
            try await editToRenameCard(item: item, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        do {
            let outcome = try await RenameService.perform(context.session, target, to: held.name, item: item, on: context.db)
            await EphemeralChatState.shared.dropHeldRename(telegramId: telegramId)
            await ack()
            await postStatusBanner("✅ " + lingo.localize("treasury.rename.\(renameKeyPart(target)).done", locale: locale,
                                                          interpolations: [
                "name": TelegramHTML.escaped(outcome.new),
                "paid": "🟡 −\(item.price)",
                "balance": "\(outcome.balanceAfter)"
            ]), context: context)
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
        } catch RenameService.Refusal.notEnough(let have, let need) {
            // The held name stays: a top-up on «💛 Донат» and the same seal works.
            await alert(CapitalController.zlatnykShortage(have: have, need: need, lingo: lingo, locale: locale))
        } catch RenameService.Refusal.taken {
            // Taken between the preview and the seal; nothing was paid.
            await EphemeralChatState.shared.dropHeldRename(telegramId: telegramId)
            await alert(Registration.takenLine(held.name, lingo: lingo, locale: locale))
            try await editToRenameCard(item: item, messageId: messageId, isPhoto: isPhoto, context: context)
        } catch RenameService.Refusal.unchanged {
            await EphemeralChatState.shared.dropHeldRename(telegramId: telegramId)
            await ack()
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
        } catch {
            await ack()
            throw error
        }
    }
}
