//
//  HelpScreen.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  The player's guide (`content/spec/spec-help.md`): `/help` and «⚙️ → 📖
//  Довідник» send the menu, and everything behind it edits that one message —
//  menu → section → topic, and «🔙 Назад» one step up. The pages are
//  `HelpPages` and the text `HelpBook`'s, which fills every number from the live
//  content; this file is the buttons.
//
//  `help:<section>` and `help:<section>:<topic>`; a bare `help:` is the menu. The
//  taps are claimed in `MainController.onCallbackQuery`, the catch-all every
//  controller forwards to, so the guide reads the same from any screen. Two
//  controllers forward it by hand, because they keep every tap for themselves:
//  the fight and the registration. The guide changes nothing a player has, so an
//  old one in the chat can always be tapped, and a button of a section that is
//  gone opens the menu.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

enum HelpScreen {

    static let callbackPrefix = "help:"

    /// The menu as a new message. An inline keyboard, so the buttons under the
    /// input field stay whatever they were.
    static func send(session: User, bot: TGBot, lingo: Lingo) async throws {
        guard let screen = render("", session: session, lingo: lingo) else { return }
        // No preview anywhere in the guide (2026-12-15): a page with the game's
        // chat link would otherwise carry the chat's card under it, and the
        // pages are edits of this one message.
        try await bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(session.telegramId), text: widenedForButtons(screen.text, .inlineKeyboardMarkup(screen.keyboard)), parseMode: .html,
            linkPreviewOptions: TGLinkPreviewOptions(isDisabled: true),
            replyMarkup: .inlineKeyboardMarkup(screen.keyboard)))
    }

    static func onCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                           context: Context) async {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        guard let screen = render(String(data.dropFirst(callbackPrefix.count)), session: context.session,
                                  lingo: context.lingo) else { return }
        _ = await editScreen(message, text: screen.text, replyMarkup: screen.keyboard, linkPreview: false, bot: context.bot)
    }

    // MARK: - Drawing

    private static func render(_ path: String, session: User, lingo: Lingo)
        -> (text: String, keyboard: TGInlineKeyboardMarkup)? {
        let locale = session.locale
        guard let book = HelpBook(content: GameData.current,
                                  passiveMinutes: PassiveDuration.allCases.map(\.rawValue),
                                  noteCapacity: RecipeNoteService.capacity,
                                  voice: voice(session: session, lingo: lingo)) else {
            appState?.logger.error("[HELP] the content carries no tuning — the guide cannot be drawn")
            return nil
        }

        let parts = path.split(separator: ":").map(String.init)
        let back = lingo.localize("commands.cancel", locale: locale)
        let text: String
        var buttons: [TGInlineKeyboardButton]
        // The arrows of a list on several pages, a row of their own above «🔙 Назад».
        var pager: [TGInlineKeyboardButton] = []
        var isMenu = false
        if let section = parts.first.flatMap(HelpPages.section) {
            if parts.count > 1, section.topics.contains(parts[1]) {
                let topic = parts[1]
                // `help:<section>:<topic>:<part>` (2026-12-19): the beasts by
                // the forest's bands, the estate's levels five at a time. A
                // part an old button names past the end opens the last.
                let labels = book.parts(section, topic: topic)
                let part = labels.isEmpty ? 0
                    : Swift.min(Swift.max(0, parts.count > 2 ? Int(parts[2]) ?? 0 : 0), labels.count - 1)
                text = book.page(section, topic: topic, part: part)
                let route = "\(callbackPrefix)\(section.id):\(topic):"
                if part > 0 {
                    pager.append(TGInlineKeyboardButton(text: "◀️ " + labels[part - 1], callbackData: route + "\(part - 1)"))
                }
                if part + 1 < labels.count {
                    pager.append(TGInlineKeyboardButton(text: labels[part + 1] + " ▶️", callbackData: route + "\(part + 1)"))
                }
                buttons = [TGInlineKeyboardButton(text: back, callbackData: callbackPrefix + section.id)]
            } else {
                text = book.page(section)
                buttons = section.topics.map {
                    TGInlineKeyboardButton(text: lingo.localize(section.titleKey(of: $0), locale: locale),
                                           callbackData: "\(callbackPrefix)\(section.id):\($0)")
                }
                // Last in the same grid: beside an odd topic, or a row of its own.
                buttons.append(TGInlineKeyboardButton(text: back, callbackData: callbackPrefix))
            }
        } else {
            text = book.menu()
            isMenu = true
            buttons = HelpPages.sections.map {
                TGInlineKeyboardButton(text: lingo.localize($0.titleKey, locale: locale),
                                       callbackData: callbackPrefix + $0.id)
            }
        }

        let unfilled = HelpBook.unfilled(in: text)
        if !unfilled.isEmpty {
            appState?.logger.error("[HELP] nothing fills \(unfilled) on \"\(path)\"")
        }
        var rows = stride(from: 0, to: buttons.count, by: 2).map { Array(buttons[$0..<min($0 + 2, buttons.count)]) }
        if !pager.isEmpty { rows.insert(pager, at: 0) }
        // «⚖️ Правила гри» (2026-12-15, the owner): a row of its own under the
        // menu's sections, opening the rules' telegra.ph page in Telegram.
        if isMenu, let rules = rulesButton(lingo: lingo, locale: locale) { rows.append([rules]) }
        return (text, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// The rules' link button, or nil while `rules.url` holds no https address
    /// — the owner's page comes later, and until then there is no button.
    private static func rulesButton(lingo: Lingo, locale: String) -> TGInlineKeyboardButton? {
        let url = lingo.localize("rules.url", locale: locale)
        guard url.hasPrefix("https://") else { return nil }
        return TGInlineKeyboardButton(text: lingo.localize("help.button.rules", locale: locale), url: url)
    }

    private static func voice(session: User, lingo: Lingo) -> HelpBook.Voice {
        let locale = session.locale
        let gender = session.gender
        return HelpBook.Voice(
            text: { key in
                HelpPages.genderedKeys.contains(key)
                    ? lingo.localize(key, gender: gender, locale: locale)
                    : lingo.localize(key, locale: locale)
            },
            counted: { lingo.localize($0, count: $1, locale: locale) },
            time: { Countdown.format($0, lingo: lingo, locale: locale) },
            decimalSeparator: locale == SupportedLocale.ua.rawValue ? "," : "."
        )
    }
}
