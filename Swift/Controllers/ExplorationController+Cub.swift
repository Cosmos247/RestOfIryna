//
//  ExplorationController+Cub.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The Christmas event's wolf cub on the walk (`content/spec/event-christmas-2026.md`
//  §4.1, §4.6, §4.7): the find on km 1–5 — the step's card and «🐾 Забрати
//  додому» on a message of its own under it, closed by the next step like the
//  winter meetings' — and, once the cub walks (from the puppy), its lines: at
//  the start of an active walk, under about one step in five, and on the death
//  screen. The chase-off is the fight's (`CombatController+Cub`).
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension ExplorationController {

    // MARK: - Whose cub, at what stage

    /// The holiday with a cub open now, the player's cub in it and its stage
    /// today — nil when there is no such holiday or no cub yet.
    static func playersCub(_ user: User, on db: any Database,
                           now: Date = Date()) async -> (event: GameEvent, cub: EventCub, stage: CubStage)? {
        guard let event = EventCatalog.openCub(at: now),
              let cub = try? await EventCub.find(for: user, eventId: event.id, on: db),
              let stage = event.cubStage(foundStamp: cub.foundDay, now: now) else { return nil }
        return (event, cub, stage)
    }

    /// What `rollStep` needs to decide the find on this step: the cub block and
    /// whether the step heads home — or nil when this step cannot bring it (not
    /// an active forest walk, no holiday with a cub, outside its km, or the
    /// player has one already). Called after the row has moved to the new km.
    func cubRoll(state: ExplorationState, homeward: Bool,
                 context: Context) async throws -> (dto: EventCubDTO, homeward: Bool)? {
        guard state.mode == .active, !state.isInManor,
              let event = EventCatalog.openCub(), let dto = event.dto.cub,
              state.stepsDeep >= dto.minKm, state.stepsDeep <= dto.maxKm else { return nil }
        guard try await EventCub.find(for: context.session, eventId: event.id, on: context.db) == nil else { return nil }
        return (dto, homeward)
    }

    // MARK: - The find

    /// The step card's line when the step brought the cub: the frozen she-wolf.
    static func cubSceneLine(lingo: Lingo, locale: String) -> String {
        guard let event = EventCatalog.openCub() else { return "" }
        return "🐾 " + lingo.localize(event.keys.cubFindScene, locale: locale)
    }

    /// After the step's card: the find's own message and its one button. The
    /// cub is found blind with four days or more left, grown with fewer (§4.3).
    func offerCub(context: Context, state: ExplorationState) async throws {
        guard let event = EventCatalog.openCub(), let plan = event.cubSchedule(foundStamp: GameDay.stamp()) else { return }
        let lingo = context.lingo
        let locale = context.session.locale
        let keys = event.keys
        let textKey = plan.firstStage == .blind ? keys.cubFindNewborn : keys.cubFindGrown
        let km = state.stepsDeep
        let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: "🐾 " + lingo.localize(keys.cubFindButton, locale: locale),
                                   callbackData: "explore:cub:take:\(km)")
        ]])
        let text = "🐾 " + lingo.localize(textKey, locale: locale)
        // The holiday's picture of the find, when it ships one (2026-12-06):
        // the same text as its caption; with no file, a text message as before.
        let messageId: Int
        if let art = event.artPath(.cubFind) {
            messageId = try await sendCachedPhoto(assetPath: art, caption: text, replyMarkup: .inlineKeyboardMarkup(markup),
                                                  toUser: context.session, bot: context.bot)
        } else {
            messageId = try await context.bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(context.session.telegramId),
                text: widenedForButtons(text, .inlineKeyboardMarkup(markup)),
                parseMode: .html,
                replyMarkup: .inlineKeyboardMarkup(markup)
            )).messageId
        }
        state.cubOfferKm = km
        state.cubOfferMessageId = messageId
        try await state.save(on: context.db)
    }

    /// Close the find's message as the walk moves on — every step, a step back,
    /// the door. Its button goes; its text says the cub stayed behind and will
    /// come again. Saves the row.
    func closeCubOffer(context: Context, state: ExplorationState) async {
        guard state.cubOfferMessageId != nil || state.cubOfferKm != nil else { return }
        if let messageId = state.cubOfferMessageId, let event = EventCatalog.openCub() {
            let text = "🐾 " + context.lingo.localize(event.keys.cubFindPassed, locale: context.session.locale)
            // A find sent with its picture is a caption (`editScreen` falls back
            // either way; this saves the failed first try).
            await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId,
                             isPhoto: event.artPath(.cubFind) != nil,
                             text: text, replyMarkup: nil, bot: context.bot)
        }
        state.clearCubOffer()
        try? await state.save(on: context.db)
    }

    /// `explore:cub:take:<km>` — the cub is taken home. One write makes the
    /// player's cub, stamped with today's game day; the message reads В8.
    func onCubTake(context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                   data: String) async throws {
        let parts = data.split(separator: ":").map(String.init)
        guard parts.count == 4, let km = Int(parts[3]) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return
        }
        // A refusal is a modal, which must be the tap's only answer, so this
        // handler answers late — and in the `catch` before a throw.
        do {
            let lingo = context.lingo
            let locale = context.session.locale
            let state = try await ExplorationState.current(for: context.session, on: context.db)
            guard let event = EventCatalog.openCub(),
                  let state, state.mode == .active, !state.isInCombat, !state.isInManor,
                  state.cubOfferKm == km, state.stepsDeep == km,
                  state.cubOfferMessageId == message.messageId else {
                // A second tap after the take finds the cub at home: no «stayed
                // in the drift» for it (the review of 2026-12-04).
                let home = await Self.playersCub(context.session, on: context.db) != nil
                let alert = home ? nil : EventCatalog.openCub().map { lingo.localize($0.keys.cubFindPassed, locale: locale) }
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                    callbackQueryId: query.id, text: alert, showAlert: alert != nil))
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(message.chat.id), messageId: message.messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
                return
            }
            try await EventCub.adopt(by: context.session, eventId: event.id, day: GameDay.stamp(), on: context.db)
            state.clearCubOffer()
            try await state.save(on: context.db)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await editScreen(message, text: "🐾 " + lingo.localize(event.keys.cubFindTaken, locale: locale),
                             replyMarkup: nil, bot: context.bot)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
    }

    // MARK: - The cub on the walk (from the puppy)

    /// The line at the start of an active walk (В14).
    static func cubEdgeLine(_ user: User, on db: any Database, lingo: Lingo, locale: String) async -> String? {
        guard let (event, _, stage) = await playersCub(user, on: db), stage.walks else { return nil }
        return "🐺 " + lingo.localize(event.keys.cubEdge(stage), locale: locale)
    }

    /// A line under about one step in five (В15), never on the find's own step.
    static func cubStepLine(_ user: User, on db: any Database, lingo: Lingo, locale: String) async -> String? {
        guard let (event, _, stage) = await playersCub(user, on: db), stage.walks,
              let chance = event.dto.cub?.stepLineChance, Double.random(in: 0..<1) < chance else { return nil }
        let number = Int.random(in: 1...EventKeys.cubStepLineCount)
        return "🐺 " + lingo.localize(event.keys.cubStepLine(number, wolf: stage == .wolf), locale: locale)
    }

    /// The death screen's line (В17): a death never takes the cub.
    static func cubDeathLine(_ user: User, on db: any Database, lingo: Lingo, locale: String) async -> String? {
        guard let (event, _, stage) = await playersCub(user, on: db), stage.walks else { return nil }
        return "🐺 " + lingo.localize(event.keys.cubDeath(wolf: stage == .wolf), locale: locale)
    }

    // MARK: - A flee onto the last km

    /// The guarantee's step is the one that lands on km 1 heading home; a flee
    /// that throws the player back onto km 1 skips it, and the next tap is the
    /// door. So a flee that lands there brings the cub the same way (§4.1),
    /// after the walk's screen is back. Called by `CombatController`.
    static func offerCubAfterFlee(context: Context, state: ExplorationState) async throws {
        let ctrl = Controllers.explorationController
        guard let roll = try await ctrl.cubRoll(state: state, homeward: true, context: context),
              CubMath.findsCub(km: state.stepsDeep, homeward: true, roll: 1, cub: roll.dto) else { return }
        try await context.bot.sendMessage(session: context.session,
                                          text: cubSceneLine(lingo: context.lingo, locale: context.session.locale),
                                          parseMode: .html, replyMarkup: nil)
        try await ctrl.offerCub(context: context, state: state)
    }
}
