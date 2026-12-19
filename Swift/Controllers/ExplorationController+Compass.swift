//
//  ExplorationController+Compass.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Compass on the walk (2026-12-17, `content/spec/spec-compass.md`): the
//  last death's bag lies on the km where the player fell, and a walk with a
//  Compass in hand finds it there.
//
//  - the forest edge names the km (`compassKm`), only with a Compass and a stash;
//  - the step onto that km is the find (`stashDue` → `rollStep(stash:)` →
//    `.stashFound`), and the find is a message of its own under the step, its
//    km and id on the walk's row — the cub's and the winter meetings' shape;
//  - «🎒 Відкрити схованку» edits that message into the list: a line a row,
//    «📥 Взяти все, що влізе», the bag's room; the player may stay, eat,
//    discard and open it again;
//  - the next step, either way, ends it (`closeStashOffer`): the stash goes
//    with what is left in it and one Compass is spent (§3.5) — but only for a
//    stash the player OPENED (2026-12-18, the owner): walked past unopened,
//    the Compass and the stash both stay.
//
//  Every button asks that the walk still stands on the km, the find is still
//  open and the tap is on the find's own message — a stale one strips itself.
//  🧭, 🎒 and 📥 are prepended here: Lingo drops a `%{var}` that follows a
//  supplementary-plane emoji in a template.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension ExplorationController {

    /// The most rows the list draws: Telegram takes 100 buttons, and a list
    /// longer than a screen helps nobody. What is taken makes room for the rest.
    static let stashListMaxRows = 40

    // MARK: - The edge

    /// The km the edge's needle points at: the stash's, while the player holds
    /// a Compass (§3.3) — nil otherwise, and the edge says nothing.
    static func compassKm(for user: User, on db: any Database) async throws -> Int? {
        guard let userId = user.id,
              let stash = try await DeathStashService.stash(for: userId, on: db),
              try await CompassService.count(of: userId, on: db) > 0 else { return nil }
        return stash.km
    }

    // MARK: - The find

    /// Whether the step that has just moved the row is the find: an active
    /// walk, not a holiday's manor, no find open, the stash on this very km and
    /// a Compass in hand. Called after `moveTo`.
    func stashDue(state: ExplorationState, context: Context) async throws -> Bool {
        guard state.mode == .active, !state.isInManor, state.stashOfferKm == nil else { return false }
        return try await Self.compassKm(for: context.session, on: context.db) == state.stepsDeep
    }

    /// After the step's card: the find's own message and its one button. It
    /// carries the list's warning too: a player who walks on without opening
    /// it loses the stash all the same (§2.5), so the first message must say so.
    func offerStash(context: Context, state: ExplorationState) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let km = state.stepsDeep
        let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: "🎒 " + lingo.localize("compass.button.open", locale: locale),
                                   callbackData: DeathStashPlan.data(.open, km: km))
        ]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId),
            text: widenedForButtons("🧭 " + lingo.localize("compass.find", locale: locale)
                + "\n⚠️ " + lingo.localize("compass.find.warning", locale: locale), .inlineKeyboardMarkup(markup)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(markup)
        ))
        state.stashOfferKm = km
        state.stashOfferMessageId = sent.messageId
        try await state.save(on: context.db)
    }

    /// A flee throws the player back one km (`CombatController`): landing on
    /// the stash's km finds it as a step onto it would (§3.4).
    static func offerStashAfterFlee(context: Context, state: ExplorationState) async throws {
        let ctrl = Controllers.explorationController
        guard try await ctrl.stashDue(state: state, context: context) else { return }
        try await context.bot.sendMessage(session: context.session,
                                          text: "🧭 " + context.lingo.localize("compass.step", locale: context.session.locale),
                                          parseMode: .html, replyMarkup: nil)
        try await ctrl.offerStash(context: context, state: state)
    }

    /// A step tapped BEFORE the find appeared — the second of several quick
    /// «Крок» taps — must not end a stash the player never saw (the review of
    /// 2026-12-17; the owner's rule is «як тільки він ЙДЕ»). In a private chat
    /// both sides share one message counter, so a step whose message id is
    /// below the find's was sent before the find was shown: it is answered
    /// with the find's own lines again and moves nothing. True when handled.
    func stashStepIsStale(context: Context, state: ExplorationState) async throws -> Bool {
        guard let offerId = state.stashOfferMessageId,
              let incoming = context.update.message?.messageId, incoming < offerId else { return false }
        let lingo = context.lingo
        let locale = context.session.locale
        try await context.bot.sendMessage(session: context.session,
                                          text: "🧭 " + lingo.localize("compass.find", locale: locale)
                                              + "\n⚠️ " + lingo.localize(state.stashOpened == true ? "compass.stash.warning"
                                                                                                    : "compass.find.warning",
                                                                          locale: locale),
                                          parseMode: .html, replyMarkup: nil)
        return true
    }

    /// The walk left the km (§3.5) — every step, a step back, the door. An
    /// OPENED stash goes with what is left and one Compass is spent; one walked
    /// past unopened stays, and so does the Compass (2026-12-18). Either way the
    /// find's message says so without its buttons. Saves the row.
    func closeStashOffer(context: Context, state: ExplorationState) async {
        guard state.stashOfferKm != nil || state.stashOfferMessageId != nil else { return }
        let lingo = context.lingo
        let locale = context.session.locale
        var leaving = DeathStashService.Leaving.nothing
        if let userId = context.session.id {
            do {
                leaving = try await DeathStashService.leave(for: userId, opened: state.stashOpened, on: context.db)
            } catch {
                appState?.logger.warning("[COMPASS] \(context.session.telegramId) — the stash did not end: \(error)")
            }
        }
        if let messageId = state.stashOfferMessageId {
            let key: String
            switch leaving {
            case .passed:               key = "compass.passed"
            case .ended(let left):      key = left > 0 ? "compass.gone_left" : "compass.gone"
            case .nothing:              key = "compass.gone"
            }
            await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: false,
                             text: "🧭 " + lingo.localize(key, locale: locale), replyMarkup: nil, bot: context.bot)
        }
        appState?.logger.info("[COMPASS] \(context.session.telegramId) left km \(state.stashOfferKm ?? -1): \(leaving)")
        state.clearStashOffer()
        try? await state.save(on: context.db)
    }

    // MARK: - The list

    /// The list's text and buttons. `items` are the stash's rows; `free` the
    /// bag's room. An emptied stash says so and keeps no button: the Compass
    /// is spent when the player walks on (§3.5).
    func stashListScreen(items: [DeathStashItem], free: Int, km: Int, lingo: Lingo,
                         locale: String) -> (text: String, markup: TGInlineKeyboardMarkup) {
        let warning = "⚠️ " + lingo.localize("compass.stash.warning", locale: locale)
        guard !items.isEmpty else {
            return ("🎒 " + lingo.localize("compass.stash.empty", locale: locale) + "\n\n" + warning,
                    TGInlineKeyboardMarkup(inlineKeyboard: []))
        }
        let text = [
            "🎒 <b>\(lingo.localize("compass.stash.title", locale: locale))</b> · "
                + lingo.localize("compass.stash.free", locale: locale, interpolations: ["free": "\(free)"]),
            lingo.localize("compass.stash.hint", locale: locale),
            "",
            warning
        ].joined(separator: "\n")
        let byId = Dictionary(uniqueKeysWithValues: items.compactMap { item in item.id.map { ($0.uuidString, item) } })
        var rows: [[TGInlineKeyboardButton]] = DeathStashPlan.ordered(DeathStashService.lines(items))
            .prefix(Self.stashListMaxRows)
            .compactMap { line in
                guard let item = byId[line.id] else { return nil }
                return [TGInlineKeyboardButton(text: Self.stashLabel(item, lingo: lingo, locale: locale),
                                               callbackData: DeathStashPlan.data(.take(rowId: line.id), km: km))]
            }
        rows.append([TGInlineKeyboardButton(text: "📥 " + lingo.localize("compass.button.take_all", locale: locale),
                                            callbackData: DeathStashPlan.data(.takeAll, km: km))])
        return (text, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// A stash row as the bag names it: a piece with its wear and enchant
    /// (`gearRowLabel`), a pile with its count.
    static func stashLabel(_ item: DeathStashItem, lingo: Lingo, locale: String) -> String {
        guard let def = ItemCatalog.find(item.itemId) else { return "\(item.itemId) ×\(item.quantity)" }
        if !def.stackable {
            return ItemDisplay.gearRowLabel(item: def, state: item.gearState, lingo: lingo, locale: locale)
        }
        let icon = def.icon.map { "\($0) " } ?? ""
        return icon + lingo.localize(ItemDisplay.nameKey(for: def, tier: item.tier), locale: locale) + " ×\(item.quantity)"
    }

    /// `explore:stash:…` — open, take a row, take all. A refusal is a modal,
    /// which must be the tap's only answer, so this handler answers late — and
    /// in the `catch` before a throw.
    func onStashButton(context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                       data: String) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(_ text: String? = nil, alert: Bool = false) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: alert && text != nil))
        }
        do {
            let state = try await ExplorationState.current(for: context.session, on: context.db)
            guard let (action, km) = DeathStashPlan.parse(data),
                  let state, state.mode == .active, !state.isInCombat, !state.isInManor,
                  state.stashOfferKm == km, state.stepsDeep == km, state.stashOfferMessageId == message.messageId,
                  let userId = context.session.id,
                  let stash = try await DeathStashService.stash(for: userId, on: context.db), stash.km == km,
                  let stashId = stash.id else {
                await answer(lingo.localize("compass.stale", locale: locale), alert: true)
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(message.chat.id), messageId: message.messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
                return
            }
            // Opening — or taking, which only an opened list offers — commits the
            // Compass: leaving the km after it spends it (2026-12-18).
            if state.stashOpened != true {
                state.stashOpened = true
                try await state.save(on: context.db)
            }
            switch action {
            case .open:
                await answer()
            case .take(let rowId):
                guard let id = UUID(uuidString: rowId) else { await answer(); break }
                switch try await DeathStashService.take(rowId: id, stashId: stashId, for: context.session, on: context.db) {
                case .took(let itemId, let tier, let units):
                    state.recordHaul { $0.take(itemId, quantity: units) }
                    try await state.save(on: context.db)
                    let label = ItemCatalog.find(itemId).map {
                        ($0.icon.map { "\($0) " } ?? "") + lingo.localize(ItemDisplay.nameKey(for: $0, tier: tier), locale: locale)
                    } ?? itemId
                    await answer(lingo.localize("compass.taken", locale: locale, interpolations: ["item": "\(label) ×\(units)"]))
                case .noRoom(let free):
                    await answer(lingo.localize("compass.no_room", locale: locale, interpolations: ["free": "\(free)"]),
                                 alert: true)
                    return
                case .gone:
                    await answer()
                }
            case .takeAll:
                let moved = try await DeathStashService.takeAll(stashId: stashId, for: context.session, on: context.db)
                if moved.isEmpty {
                    // Nothing moved: the bag is full — or the stash is already
                    // empty (the second of a double tap), and then the list is
                    // drawn again with no alert.
                    if try await DeathStashService.items(of: stash, on: context.db).isEmpty {
                        await answer()
                    } else {
                        let free = try await InventoryEntry.freeSlots(for: context.session, on: context.db)
                        await answer(lingo.localize("compass.no_room", locale: locale, interpolations: ["free": "\(free)"]),
                                     alert: true)
                        return
                    }
                } else {
                    state.recordHaul { haul in for step in moved { haul.take(step.itemId, quantity: step.units) } }
                    try await state.save(on: context.db)
                    let units = moved.reduce(0) { $0 + $1.units }
                    await answer(lingo.localize("compass.taken_all", count: units, locale: locale,
                                                interpolations: ["count": "\(units)"]))
                }
            }
            let items = try await DeathStashService.items(of: stash, on: context.db)
            let free = try await InventoryEntry.freeSlots(for: context.session, on: context.db)
            let screen = stashListScreen(items: items, free: free, km: km, lingo: lingo, locale: locale)
            await editScreen(message, text: screen.text, replyMarkup: screen.markup, bot: context.bot)
        } catch {
            await answer()
            throw error
        }
    }
}
