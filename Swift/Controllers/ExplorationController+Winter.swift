//
//  ExplorationController+Winter.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.12.2026.
//
//  Winter on the walk (`content/spec/spec-winter-forest.md`): the trip's and the
//  silver's winter lines, and the two meetings — the hunter's fire (§3.4) and the
//  trader's sled (§3.5). A meeting is a step event with its own line on the step
//  card; its button sits on a second message under the card, because the card
//  carries the walk's reply keyboard. That message's id is kept on the walk's row
//  and the next step closes it (`closeWinterOffer`), by the house rule for a
//  bubble whose buttons must one day go.
//
//  Every tap asks whether the walk still stands at that meeting — the same kind,
//  the same km, the same message — and a yes carries what its question showed
//  (the fire's count and how much it had roasted, the sled's cost), so a stale or
//  second tap spends nothing. The fire roasts more than one thing (2026-12-24,
//  §2.19): its message stays open, with its receipts, while the embers hold a
//  portion and the bag something raw.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

/// The bag lost the meat between the count and the transaction — nothing is
/// written, and the tap's `catch` answers it.
private enum WinterRoastError: Error { case meatGone }

extension ExplorationController {

    // MARK: - The step card's lines (`narrateOutcome`)

    /// The trip's winter line (§3.2): the root's numbers, the ice's words.
    static func winterTripLine(_ hpLost: Int, lingo: Lingo, locale: String) -> String {
        let pick = WinterKeys.trips.randomElement() ?? WinterKeys.trips[0]
        // The icon is prepended here, never in the template: Lingo drops every
        // `%{}` that follows a supplementary-plane emoji in a template.
        return pick.icon + " " + lingo.localize(pick.key, locale: locale, interpolations: [
            "hp": "❤️ −\(hpLost)"
        ])
    }

    /// The silver find's winter line (§3.3), the noun declined by the amount.
    static func winterSilverLine(_ amount: Int, lingo: Lingo, locale: String) -> String {
        let pick = WinterKeys.silver.randomElement() ?? WinterKeys.silver[0]
        let noun = lingo.localize("unit.silver", count: amount, locale: locale)
        return pick.icon + " " + lingo.localize(pick.key, locale: locale, interpolations: [
            "icon": "🪙",
            "coins": "\(amount) \(noun)"
        ])
    }

    /// The fire's line, then the beast of the next band — named after a dash,
    /// in the nominative, by the house rule — or the hunter's «no deeper».
    static func campfireLine(beastId: String?, lingo: Lingo, locale: String) -> String {
        var lines = ["🔥 " + lingo.localize(WinterKeys.campfire, locale: locale)]
        if let beast = beastId.flatMap(EnemyCatalog.find) {
            lines.append(lingo.localize(WinterKeys.campfireBeast, locale: locale, interpolations: [
                "enemy": "\(beast.icon) " + lingo.localize(beast.nameKey, locale: locale)
            ]))
        } else {
            lines.append(lingo.localize(WinterKeys.campfireNoBeast, locale: locale))
        }
        return lines.joined(separator: "\n")
    }

    static func sledLine(lingo: Lingo, locale: String) -> String {
        "🛷 " + lingo.localize(WinterKeys.sled, locale: locale)
    }

    // MARK: - The meeting's message

    /// After the step's card: the meeting's own message, when the step met one.
    /// A meeting with a button is noted as met here — it comes once a walk. A
    /// fire with nothing to roast in the bag is a talk and is NOT counted (the owner,
    /// 2026-12-01): the meat comes from this walk's own boars and moose, mostly
    /// after the first fire would have rolled, so a talk must not spend the one
    /// roast a walk. The hunter may then talk more than once.
    func offerWinterMeeting(context: Context, state: ExplorationState, outcome: StepOutcome) async throws {
        let kind: WinterMeeting
        switch outcome {
        case .campfire: kind = .campfire
        case .sled:     kind = .sled
        default:        return
        }
        guard let (text, markup) = try await winterOffer(kind, km: state.stepsDeep, context: context) else {
            state.clearWinterOffer()
            try await state.save(on: context.db)
            return
        }
        state.winterMet.insert(kind)
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId),
            text: widenedForButtons(text, .inlineKeyboardMarkup(markup)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(markup)
        ))
        state.winterOffer = kind.rawValue
        state.winterOfferKm = state.stepsDeep
        state.winterOfferMessageId = sent.messageId
        try await state.save(on: context.db)
    }

    /// The meeting's message: its text and its buttons, or nil when the fire has
    /// nothing to roast. A button carries the km and what it shows.
    func winterOffer(_ kind: WinterMeeting, km: Int,
                     context: Context) async throws -> (String, TGInlineKeyboardMarkup)? {
        guard let winter = ExplorationService.winterTuning, let userId = context.session.id else { return nil }
        let lingo = context.lingo
        let locale = context.session.locale
        switch kind {
        case .campfire:
            let held = try await heldForFire(winter.campfire, userId: userId, context: context)
            let (text, markup) = await fireScreen(winter.campfire, roasted: [], held: held, km: km, context: context)
            return markup.map { (text, $0) }
        case .sled:
            let cost = VigorService.cost(base: winter.sled.vigorCost, for: context.session)
            let label = "💪 " + lingo.localize(WinterKeys.sledButton, locale: locale) + " · 🍖 \(cost)"
            var rows = [[TGInlineKeyboardButton(text: label, callbackData: "explore:sled:\(km):\(cost)")]]
            // The Christmas deer's antler (2026-12-03): the stranger buys it,
            // whether or not he is helped.
            if let horn = await Self.antlerSaleButton(context.session, km: km, on: context.db, lingo: lingo) {
                rows.append([horn])
            }
            return (lingo.localize(WinterKeys.sledOffer, locale: locale), TGInlineKeyboardMarkup(inlineKeyboard: rows))
        }
    }

    /// What the bag holds of everything the hunter roasts, by id.
    private func heldForFire(_ fire: CampfireTuningDTO, userId: UUID, context: Context) async throws -> [String: Int] {
        var held: [String: Int] = [:]
        for roast in fire.roasts {
            held[roast.input] = try await InventoryEntry.totalQuantity(of: roast.input, for: userId, on: context.db)
        }
        return held
    }

    /// The fire's message as it stands: the hunter's offer, or the receipts of
    /// what he has roasted with what the embers still take, and a button for
    /// each thing that still fits — none, and no markup, when he is done.
    private func fireScreen(_ fire: CampfireTuningDTO, roasted: [CampfireMath.Roasted], held: [String: Int], km: Int,
                            context: Context) async -> (text: String, markup: TGInlineKeyboardMarkup?) {
        let lingo = context.lingo
        let locale = context.session.locale
        let choices = CampfireMath.choices(roasted, held: held, fire: fire)
        let left = CampfireMath.left(roasted, fire: fire)
        var text = roasted.isEmpty
            ? lingo.localize(WinterKeys.campfireOffer, count: left, locale: locale, interpolations: ["n": "\(left)"])
            : fireReceipts(fire, roasted: roasted, lingo: lingo, locale: locale)
        guard !choices.isEmpty else { return (text, nil) }
        if !roasted.isEmpty {
            text += "\n\n" + lingo.localize(WinterKeys.campfireMore, locale: locale, interpolations: ["n": "\(left)"])
        }
        // A taken job that waits for the raw thing says so before the tap, as
        // the trader's card and every recipe card do (`QuestWarning`).
        let warnings = await QuestWarning.lines(itemIds: choices.map(\.roast.input), for: context.session,
                                                on: context.db, lingo: lingo, locale: locale)
        text = ([text] + warnings).joined(separator: "\n")
        let already = CampfireMath.total(roasted)
        let rows = choices.map { choice -> [TGInlineKeyboardButton] in
            let label = itemIcon(choice.roast.output)
                + lingo.localize(WinterKeys.campfireButton(choice.roast.input), locale: locale)
                + " \(itemIcon(choice.roast.input))×\(choice.count)"
            return [TGInlineKeyboardButton(
                text: label, callbackData: "explore:fire:\(km):\(choice.count):\(choice.roast.input):\(already)")]
        }
        return (text, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// The last roast's line, then one receipt for each thing roasted here.
    private func fireReceipts(_ fire: CampfireTuningDTO, roasted: [CampfireMath.Roasted],
                              lingo: Lingo, locale: String) -> String {
        let done = roasted.compactMap { entry in
            fire.roasts.first { $0.input == entry.input }.map { (roast: $0, count: entry.count) }
        }
        guard let last = done.last else { return lingo.localize(WinterKeys.campfireLeft, locale: locale) }
        let story = itemIcon(last.roast.output) + lingo.localize(WinterKeys.campfireDone(last.roast.input), locale: locale)
        let receipts = done.map { entry in
            "\(itemLabelWithIcon(entry.roast.input, lingo: lingo, locale: locale)) ×\(entry.count) → "
                + "\(itemLabelWithIcon(entry.roast.output, lingo: lingo, locale: locale)) ×\(entry.count)"
        }
        return ([story] + receipts).joined(separator: "\n")
    }

    private func itemIcon(_ itemId: String) -> String {
        ItemCatalog.find(itemId)?.icon.map { "\($0) " } ?? ""
    }

    /// What the meeting's message reads once the walk has moved on.
    private func winterLeftText(_ kind: WinterMeeting, lingo: Lingo, locale: String) -> String {
        switch kind {
        case .campfire: return "🔥 " + lingo.localize(WinterKeys.campfireLeft, locale: locale)
        case .sled:     return "🛷 " + lingo.localize(WinterKeys.sledPassed, locale: locale)
        }
    }

    /// Close the open meeting's message as the walk moves on — every step, a
    /// step back, the door. Its buttons go; its text says the meeting is behind.
    /// Saves the row: some callers end the walk or turn into the manor without
    /// saving it again.
    func closeWinterOffer(context: Context, state: ExplorationState) async {
        guard let kind = state.openWinterOffer else {
            // A help leaves the Christmas antler's sale on the sled's message
            // (2026-12-03), its id kept with no meeting open: the step closes
            // it too, keeping the words (the review of 2026-12-04).
            if let messageId = state.winterOfferMessageId {
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(context.session.telegramId), messageId: messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
                state.winterOfferMessageId = nil
                try? await state.save(on: context.db)
            }
            return
        }
        if let messageId = state.winterOfferMessageId {
            // A fire that has roasted something keeps its receipts; only its
            // embers and its buttons go.
            let roasted = state.campfireRoasted
            let text: String
            if kind == .campfire, !roasted.isEmpty, let fire = ExplorationService.winterTuning?.campfire {
                text = fireReceipts(fire, roasted: roasted, lingo: context.lingo, locale: context.session.locale)
            } else {
                text = winterLeftText(kind, lingo: context.lingo, locale: context.session.locale)
            }
            await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: false,
                             text: text, replyMarkup: nil, bot: context.bot)
        }
        state.clearWinterOffer()
        try? await state.save(on: context.db)
    }

    // MARK: - The taps

    /// `explore:fire:<km>:<count>:<input>:<roasted before>` and
    /// `explore:sled:<km>:<cost>`. A fire's button from before 2026-12-24 has the
    /// sled's four parts and means the first roast of a fresh fire.
    func onWinterButton(context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                        data: String) async throws {
        let parts = data.split(separator: ":").map(String.init)
        let kind: WinterMeeting? = parts.count == 4 || parts.count == 6
            ? (parts[1] == "fire" ? .campfire : (parts[1] == "sled" ? .sled : nil)) : nil
        guard let kind, let km = Int(parts[2]), let shown = Int(parts[3]) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return
        }
        // A refusal is a modal, which must be the tap's only answer, so this
        // handler answers late — and answers in the `catch` before a throw, or
        // the button would spin (the house rule for dead inline buttons).
        do {
            let state = try await ExplorationState.current(for: context.session, on: context.db)
            guard let state, state.mode == .active, !state.isInCombat, !state.isInManor,
                  state.openWinterOffer == kind, state.winterOfferKm == km, state.stepsDeep == km,
                  state.winterOfferMessageId == message.messageId,
                  let winter = ExplorationService.winterTuning else {
                try await refuseStaleWinterTap(kind, context: context, query: query, message: message)
                return
            }
            switch kind {
            case .campfire:
                let input = parts.count == 6 ? parts[4] : winter.campfire.roasts.first?.input ?? ""
                let before = parts.count == 6 ? Int(parts[5]) ?? 0 : 0
                try await roastAtFire(winter.campfire, input: input, shown: shown, before: before, state: state,
                                      context: context, query: query, message: message)
            case .sled:
                try await helpTheSled(winter.sled, shown: shown, state: state,
                                      context: context, query: query, message: message)
            }
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
    }

    /// The walk has left this meeting (or never had it): the alert says so and
    /// the button goes. Only the button — the text may already be the receipt
    /// of the tap before this one, which must not be overwritten.
    private func refuseStaleWinterTap(_ kind: WinterMeeting, context: Context,
                                      query: TGCallbackQuery, message: TGMaybeInaccessibleMessage) async throws {
        let key = kind == .campfire ? WinterKeys.campfireLeft : WinterKeys.sledLeft
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
            callbackQueryId: query.id,
            text: context.lingo.localize(key, locale: context.session.locale),
            showAlert: true))
        _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(message.chat.id), messageId: message.messageId,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
    }

    /// The hunter roasts `shown` of `input` (§3.4): out of the bag, into the bag
    /// roasted, in one transaction; the walk's haul names it at the door. The
    /// fire stays open while its embers and the bag have more (2026-12-24).
    private func roastAtFire(_ fire: CampfireTuningDTO, input: String, shown: Int, before: Int, state: ExplorationState,
                             context: Context, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage) async throws {
        guard let userId = context.session.id else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return
        }
        let roasted = state.campfireRoasted
        let held = try await heldForFire(fire, userId: userId, context: context)
        // The bag or the embers moved since the button was drawn (a discard, a
        // second tap): redraw the fire as it stands, without its buttons at none.
        guard let choice = CampfireMath.tap(input: input, shown: shown, before: before, roasted: roasted, held: held,
                                            fire: fire) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let (text, markup) = await fireScreen(fire, roasted: roasted, held: held, km: state.stepsDeep, context: context)
            await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
            return
        }
        let count = choice.count, output = choice.roast.output
        let after = CampfireMath.adding(count, of: input, to: roasted)
        var heldAfter = held
        heldAfter[input] = (held[input] ?? 0) - count
        let user = context.session
        // One unit out, one unit in, so the bag's room never changes — and the
        // pair, the haul and what the fire has roasted are ONE transaction: a failed
        // add must not eat the meat, and a roast written without its count would
        // let a second tap on the same button roast again.
        state.recordHaul { haul in
            haul.spend(input, quantity: count)
            haul.take(output, quantity: count)
        }
        if CampfireMath.choices(after, held: heldAfter, fire: fire).isEmpty {
            state.clearWinterOffer()
        } else {
            state.campfireRoasted = after
        }
        do {
            try await context.db.transaction { db in
                guard try await InventoryEntry.remove(input, quantity: count, from: user, on: db) else {
                    throw WinterRoastError.meatGone
                }
                try await InventoryEntry.add(output, quantity: count, to: user, on: db)
                try await state.save(on: db)
            }
        } catch InventoryError.inventoryFull {
            // A bag already over its cap (a 1:1 swap cannot overfill one that
            // fits): nothing was written; say so, and the offer stays.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id,
                text: context.lingo.localize("inventory.full", locale: context.session.locale),
                showAlert: true))
            return
        }

        let (text, markup) = await fireScreen(fire, roasted: after, held: heldAfter, km: state.stepsDeep, context: context)
        await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
    }

    /// A hand with the sled (§3.5): the Vigor through `VigorService.drain`, the
    /// pay on the session's `User` — unless the purse is empty, one help in
    /// `emptyPurseOneIn`, which nothing shows beforehand.
    private func helpTheSled(_ sled: SledTuningDTO, shown: Int, state: ExplorationState, context: Context,
                             query: TGCallbackQuery, message: TGMaybeInaccessibleMessage) async throws {
        let user = context.session
        let lingo = context.lingo, locale = user.locale
        let cost = VigorService.cost(base: sled.vigorCost, for: user)
        // The price moved since the button was drawn (a `/reload`): redraw the
        // button, spend nothing. A card's luck is rolled below and moves no price.
        guard cost == shown else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            if let (text, markup) = try await winterOffer(.sled, km: state.stepsDeep, context: context) {
                await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
            }
            return
        }
        guard user.vigor >= cost else {
            let line = RequirementLine.render(label: "🍖 " + lingo.localize("profile.vigor", locale: locale),
                                              have: user.vigor, need: cost, indent: "")
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: line, showAlert: true))
            return
        }
        let spent = VigorService.drain(user, base: sled.vigorCost)
        let roll = sled.emptyPurseOneIn > 0 ? Int.random(in: 0..<sled.emptyPurseOneIn) : 1
        let empty = WinterMath.purseIsEmpty(roll: roll, sled: sled)
        var pay = 0
        if !empty {
            let rewards = Catalogs.current.tuningEconomy.questRewards
            pay = WinterMath.sledPay(level: user.level, sled: sled, silverPerLevel: rewards.silverPerLevel,
                                     xpExponent: rewards.xpExponent,
                                     pool: Catalogs.current.tuningProgression.vigorPool)
            user.silver += pay
        }
        state.recordHaul { $0.findSilver(pay) }
        state.clearWinterOffer()
        // The antler's sale stays open after a help (2026-12-03): its message
        // stays the walk's, so the next step closes it (`closeWinterOffer`).
        let horn = await Self.antlerSaleButton(user, km: state.stepsDeep, on: context.db, lingo: lingo)
        if horn != nil { state.winterOfferMessageId = message.messageId }
        // The Vigor, the pay and the offer's close are ONE transaction: a pay
        // written without its close would let a second tap pay again. The
        // session cache takes the player after the commit (`saveAndCache`'s
        // second half).
        try await context.db.transaction { db in
            try await user.save(on: db)
            try await state.save(on: db)
        }
        await sessionCache.update(user)

        var receipt = "🍖 −\(spent)"
        if pay > 0 {
            receipt = "🪙 +\(pay) " + lingo.localize("unit.silver", count: pay, locale: locale) + " · " + receipt
        }
        let story = lingo.localize(empty ? WinterKeys.sledEmptyPurse : WinterKeys.sledHelped, locale: locale)
        await editScreen(message, text: "💪 " + story + "\n" + receipt,
                         replyMarkup: horn.map { TGInlineKeyboardMarkup(inlineKeyboard: [[$0]]) }, bot: context.bot)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
    }
}
