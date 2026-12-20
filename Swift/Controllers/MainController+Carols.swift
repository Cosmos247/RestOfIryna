//
//  MainController+Carols.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The caroler's «🎶 Заколядувати» at the host's window, claimed here, where
//  every router's unknown callbacks arrive. The host's answer — «🙏 Подякувати»
//  and «🎁 Обдарувати» (`crl:`), with the gift from the host's bag — was taken
//  out on 2026-12-20 (the owner): the caroler is paid at the carol
//  (`CarolService.sing`), and an old `crl:` button in chat is unclaimed —
//  Main's catch-all takes it away (deleted, or stripped past 48 h).
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension MainController {

    /// The caroler's «🎶 Заколядувати» under the host's manor (2026-12-06) —
    /// `crs:` + the carol's id without dashes. Claimed here: every router's
    /// unknown callbacks arrive here.
    static let carolSingPrefix = "crs:"

    /// The tap at the window: sung only while the caroler still stands at that
    /// carol's window. Anything else — a turn-back, 12:00, a second tap, a card
    /// from before a restart — takes the button away and does nothing.
    static func onCarolSingCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                                    context: Context) async throws {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        // Forget the kept card only if it is this one: an old card's tap must not
        // lose the id of the card standing now (the review of 2026-12-06).
        if let kept = await EphemeralChatState.shared.takeCarolCard(telegramId: context.session.telegramId),
           kept != message.messageId {
            await EphemeralChatState.shared.setCarolCard(telegramId: context.session.telegramId, messageId: kept)
        }
        _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(message.chat.id), messageId: message.messageId,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
        guard let carolId = CarolService.uuid(String(data.dropFirst(carolSingPrefix.count))),
              let trip = try await TravelState.current(for: context.session, on: context.db),
              trip.carolLeg == "window", trip.carolId == carolId else { return }
        // The `window` row goes first, so the 12:00 task armed on it finds
        // nothing; `sing` claims the carol, and a 12:00 that claimed it first
        // leaves `sing` nothing to do.
        try await trip.delete(on: context.db)
        await CarolService.sing(trip: trip, user: context.session, db: context.db, bot: context.bot, lingo: context.lingo)
    }
}
