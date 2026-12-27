//
//  ExplorationController.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.04.2026.
//
//  Active-mode exploration (Phase 3.1 MVP, 3.2 with per-room visit decay).
//
//  Flow:
//    Entry       — `showExploration` resumes existing ExplorationState or
//                  begins a fresh one at km 0. Sends a narrative + status card
//                  and sets the expedition reply keyboard:
//                    [🚶 Step fwd]  [🔙 Step back]
//                    [🎒 Bag]
//    Step fwd    — stepsDeep += 1. Roll an event at the new km with the room's
//                  prior visit count (tier 0 fresh → 1 reduced → 2+ bare).
//                  Record the visit. Save, render.
//    Step back   — stepsDeep -= 1. At km 0 pre-step: end expedition (never
//                  even entered). At km 1 pre-step: clean arrival home, no
//                  event roll. At km >= 2 pre-step: decrement, roll at the new
//                  km with prior visits, record the visit, render.
//    Bag         — inline consumables list (food + potion only). One-tap
//                  eat/use refreshes the message in place.
//    Death       — wipe the bag bar the bound class weapon, respawn at HP = 1
//                  (vigor kept), end state, drop back to main with a death
//                  screen.
//    /start      — redraws the walk screen; the forest is left on foot.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Exploration Controller Logic

final class ExplorationController: TGControllerBase, @unchecked Sendable {
    typealias T = ExplorationController

    // Localization keys for the expedition reply keyboard.
    private static let stepKey     = "exploration.button.step"
    private static let stepBackKey = "exploration.button.step_back"
    private static let bagKey      = "exploration.button.bag"

    // MARK: - Controller Lifecycle

    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()]    = onStart
            router[Commands.settings.command()] = onSettings
            router[Commands.profile.command()]  = onProfile
            router[Commands.explore.command()]  = onRefresh

            // Expedition keyboard buttons — register every supported locale text.
            for locale in SupportedLocale.allCases {
                let loc = locale.rawValue
                router[lingo.localize(Self.stepKey,     locale: loc)] = onStepForward
                router[lingo.localize(Self.stepBackKey, locale: loc)] = onStepBack
                router[lingo.localize(Self.bagKey,      locale: loc)] = onBag
            }

            // The profile is on the walk keyboard since 2026-09-16. Registering
            // `Commands.profile.command()` above only ever matched `/profile`
            // typed out; a reply-keyboard tap arrives as its localized TEXT and
            // needs its own registration, in every locale.
            let profileLocales = Commands.profile.buttonsForAllLocales(lingo: lingo)
            for button in profileLocales { router[button.text] = onProfile }

            // A stray Cancel press (from another controller's keyboard) is not
            // a way out of the forest — it re-renders the expedition, like
            // `/start`. See `onForceEnd`.
            let cancelLocales = Commands.cancel.buttonsForAllLocales(lingo: lingo)
            for button in cancelLocales { router[button.text] = onForceEnd }

            router.unmatched = unmatched
            router[.callback_query(data: nil)] = ExplorationController.onCallbackQuery
        }
        await processRouterForEachName(router)
    }

    public func onStart(context: Context) async throws -> Bool {
        // /start does NOT leave the forest any more — it redraws the expedition
        // screen and its keyboard. See `onForceEnd` for why the hatch closed.
        return try await onForceEnd(context: context)
    }

    private func onSettings(context: Context) async throws -> Bool {
        let ctrl = Controllers.settingsController
        try await ctrl.showSettingsMenu(context: context)
        context.session.routerName = ctrl.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onProfile(context: Context) async throws -> Bool {
        let ctrl = Controllers.mainController
        try await ctrl.showProfile(context: context)
        return true
    }

    private func onRefresh(context: Context) async throws -> Bool {
        try await showExploration(context: context)
        return true
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }
        try await showExploration(context: context)
        return true
    }

    /// `/menu` on the trail redraws the walk, as stray text does: the row says
    /// whether the buttons owed are the walk's, the fight's or the manor's.
    override func restoreKeyboard(context: Context) async throws {
        try await showExploration(context: context)
    }

    // MARK: - Public entry

    /// Branching entry into the exploration flow:
    ///   - Passive state with a ready report → deliver + delete state, player
    ///     lands back at main with the report message above them.
    ///   - Passive state still in flight → countdown status in the chat;
    ///     routerName stays at main so regen + nav keep working normally.
    ///   - Active state → resume with the expedition reply keyboard.
    ///   - No state → show the mode picker (active vs passive).
    public func showExploration(context: Context) async throws {
        // Phase 6.0: travel + capital guards. The wilderness only borders the
        // estate — the player can't head out from the capital without
        // returning home first. Travel countdown takes precedence so the
        // banner explains why the action is blocked.
        if let trip = try await TravelState.current(for: context.session, on: context.db) {
            try await CapitalController.showTravelInProgress(context: context, trip: trip)
            return
        }
        if context.session.location == "capital" {
            let notice = context.lingo.localize("exploration.blocked_in_capital", locale: context.session.locale)
            try await context.bot.sendMessage(
                session: context.session,
                text: notice,
                parseMode: .html,
                replyMarkup: currentKeyboard(for: context.session, lingo: context.lingo)
            )
            return
        }

        if let state = try await ExplorationState.current(for: context.session, on: context.db) {
            if state.isPassive {
                if state.hasReadyReport {
                    // Snapshot the report payload and wipe the state row FIRST.
                    // If we render before deleting and the delete then fails or
                    // is skipped, the player would see a duplicate report on
                    // the next Explore tap.
                    let reportJSON = state.reportJSON
                    try await state.delete(on: context.db)
                    try await deliverPassiveReport(context: context, reportJSON: reportJSON)
                } else {
                    try await showPassiveCountdown(context: context, state: state)
                }
                return
            }
            try await resumeActive(context: context, state: state)
            return
        }

        try await showModePicker(context: context)
    }

    /// Whether a forest edge left in the chat no longer stands: the player is
    /// on the road, in the capital, or already out — `showExploration`'s three
    /// answers before it draws an edge, asked again by every button the edge
    /// carries (2026-10-22).
    static func edgeIsStale(context: Context) async throws -> Bool {
        if try await TravelState.current(for: context.session, on: context.db) != nil { return true }
        if context.session.location == "capital" { return true }
        return try await ExplorationState.current(for: context.session, on: context.db) != nil
    }

    /// Send the expedition reply keyboard and a status card for an existing
    /// active expedition. Used when the player re-enters exploration after
    /// checking the bag, opening the estate, etc.
    private func resumeActive(context: Context, state: ExplorationState) async throws {
        // Re-entering the expedition while a beast is still standing on the row
        // would hand back the walking keyboard and leave the fight unreachable.
        // The fight is the screen the player owes an answer to, so it wins.
        if try await guardInCombat(context: context, state: state) { return }

        context.session.routerName = routerName
        try await context.session.saveAndCache(in: context.db)

        if state.isInManor {
            try await showManor(context: context, state: state, lead: nil)
            return
        }

        let lingo = context.lingo
        let locale = context.session.locale
        let intro = lingo.localize("exploration.resumed", locale: locale)
        let body = "\(intro)\n\n\(renderStatusCard(user: context.session, state: state, lingo: lingo, locale: locale))"
        let markup = generateControllerKB(session: context.session, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: markup)
        try await offerManorIfDue(context: context, state: state)
    }

    /// Start a fresh active expedition at km 0. Called from the mode picker
    /// when the player chooses reconnaissance.
    private func beginActive(context: Context) async throws {
        let state = try await ExplorationState.begin(for: context.session, on: context.db)
        // Out of the gate the resting clock stops — the tick would clear it on
        // the next interaction anyway, and doing it here means an expedition
        // the player never taps through cannot bank idle time either.
        try await HealingService.suspendResting(context.session, on: context.db)
        context.session.routerName = routerName
        try await context.session.saveAndCache(in: context.db)

        let lingo = context.lingo
        let locale = context.session.locale
        var intro = lingo.localize("exploration.started", locale: locale)
        // The cub, once it walks, comes along (§4.6).
        if let edge = await Self.cubEdgeLine(context.session, on: context.db, lingo: lingo, locale: locale) {
            intro += "\n" + edge
        }
        let body = "\(intro)\n\n\(renderStatusCard(user: context.session, state: state, lingo: lingo, locale: locale))"
        let markup = generateControllerKB(session: context.session, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: markup)
    }

    /// The forest edge's question — and, for a player at 0 Vigor, what hunger
    /// costs (2026-10-08).
    ///
    /// On the public test's second evening four of the five starving players
    /// had fought most of their fights at 0 Vigor, and no screen said what
    /// «😵 Голодні» costs. The edge is where a starving player decides to walk
    /// out anyway, so the answer is here and nowhere else in the forest (the
    /// owner's pick, over the step that runs out and over every starving step).
    ///
    /// The cost alone. The first build also named the food in the bag, with the
    /// path to its Eat button, or — with none anywhere — the forest and the
    /// Trader; the owner had both lines taken out before the deploy
    /// (2026-10-09). The percentages are the tuning table's, so the sentence
    /// cannot drift from what it describes.
    ///
    /// Then the armour a death would take, when there is any (`armorBlock`).
    /// The newcomer's line shows up to this level (2026-12-17, the owner's pick
    /// after the players' read: fifteen first deaths at levels 1–2 came deeper
    /// than the 3 km decree #1 asks — the boar at km 6–10, the moose at 12–16).
    static let newcomerAdviceMaxLevel = 3

    fileprivate static func modePrompt(for user: User, armor: EquipmentService.ArmorAtRisk, compassKm: Int? = nil,
                                       lingo: Lingo) -> String {
        let locale = user.locale
        var text = lingo.localize("exploration.mode.prompt", locale: locale)
        if user.level <= newcomerAdviceMaxLevel {
            text += "\n\n🧭 " + lingo.localize("exploration.edge.newcomer", locale: locale)
        }
        // The Compass's needle (2026-12-17, `spec-compass.md` §3.3): only with
        // a Compass in hand and a stash to point at.
        if let compassKm {
            text += "\n\n🧭 " + lingo.localize("compass.edge", locale: locale, interpolations: ["km": "\(compassKm)"])
        }
        if VigorService.isStarving(user) {
            // Whole percents: both are 0.05 and 0.25 today, and a sentence that
            // quotes "7.5%" is a retune nobody has asked for yet.
            func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }
            text += "\n\n😵 " + lingo.localize("exploration.hunger.state", locale: locale, interpolations: [
                "hp": percent(VigorService.starvationHPDrainPercent),
                "stats": percent(VigorService.starvationStatPenalty)
            ])
        }
        if let block = armorBlock(armor, lingo: lingo, locale: locale) {
            text += "\n\n" + block
        }
        return text
    }

    /// The armour a death would take, named where the player decides to walk
    /// out (2026-10-22): the edge, and the duration picker after it, because
    /// the governor carries the bag too.
    ///
    /// New players kept losing armour that sat in the bag (the owner's report):
    /// the Master puts what he sells there, his banner says only «куплено», and
    /// the first screen to name the rule was the death screen. Of four forms —
    /// this list alone, a question on the way out, the armour put on unasked at
    /// the door — the owner picked the list, the rule in one sentence and
    /// «🛡 Одягнути» (`wearRow`). Each piece is named as the bag names it, and
    /// a spare, its slot already worn, is listed and nothing more (the owner's
    /// pick: a swap would only put the other piece in the bag).
    fileprivate static func armorBlock(_ armor: EquipmentService.ArmorAtRisk, lingo: Lingo, locale: String) -> String? {
        guard !armor.rows.isEmpty else { return nil }
        var lines = ["⚠️ " + lingo.localize("exploration.armor.header", locale: locale)]
        for row in armor.rows {
            guard let item = ItemCatalog.find(row.itemId) else { continue }
            lines.append(RequirementLine.blockIndent
                         + ItemDisplay.gearRowLabel(item: item, state: row.gearState, lingo: lingo, locale: locale))
        }
        lines.append(lingo.localize("exploration.armor.note", locale: locale))
        return lines.joined(separator: "\n")
    }

    /// «🛡 Одягнути», first among the edge's buttons — so a habitual tap on the
    /// top one dresses rather than leaves — and only when it would put
    /// something on: a bag holding only spares gets the list without it.
    /// `screen` is the picker it redraws: `mode` or `dur`.
    fileprivate static func wearRow(_ armor: EquipmentService.ArmorAtRisk, screen: String,
                                    lingo: Lingo, locale: String) -> [[TGInlineKeyboardButton]] {
        guard !armor.toWear.isEmpty else { return [] }
        let label = lingo.localize("inventory.action.gear", locale: locale)
        return [[TGInlineKeyboardButton(text: label, callbackData: "explore:wear:\(screen)")]]
    }

    fileprivate static func modePickerKeyboard(_ armor: EquipmentService.ArmorAtRisk,
                                               lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let activeLabel  = lingo.localize("exploration.mode.active",  locale: locale)
        let passiveLabel = lingo.localize("exploration.mode.passive", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: wearRow(armor, screen: "mode", lingo: lingo, locale: locale) + [
            [TGInlineKeyboardButton(text: activeLabel,  callbackData: "explore:mode:active")],
            [TGInlineKeyboardButton(text: passiveLabel, callbackData: "explore:mode:passive")]
        ])
    }

    /// Mode picker: inline keyboard with [Reconnaissance] / [Expedition].
    /// Player stays in MainController's routerName so tapping any main-menu
    /// button (Profile, Estate, Capital, Inventory, Settings) works
    /// natively — those handlers call `dismissPendingPicker` at the top,
    /// which deletes this message from chat. The picker's `explore:mode:*`
    /// inline callbacks still land here because MainController.onCallbackQuery
    /// forwards every `explore:*`-prefixed callback to ExplorationController.
    fileprivate func showModePicker(context: Context) async throws {
        // Clean up any previously shown picker (user re-tapped Explore
        // without committing to a mode) so we never have two pickers live.
        await dismissPendingPicker(context: context)

        context.session.routerName = Controllers.mainController.routerName
        try await context.session.saveAndCache(in: context.db)

        let lingo = context.lingo
        let locale = context.session.locale
        let armor = try await EquipmentService.armorAtRisk(for: context.session, on: context.db)
        let compassKm = try await Self.compassKm(for: context.session, on: context.db)
        let prompt = Self.modePrompt(for: context.session, armor: armor, compassKm: compassKm, lingo: lingo)
        let inline = Self.modePickerKeyboard(armor, lingo: lingo, locale: locale)
        let params = TGSendMessageParams(
            chatId: .chat(context.session.telegramId),
            text: widenedForButtons(prompt, .inlineKeyboardMarkup(inline)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(inline)
        )
        let sent = try await context.bot.sendMessage(params: params)
        await EphemeralChatState.shared.setPicker(
            telegramId: context.session.telegramId,
            messageId: sent.messageId
        )
    }

    /// Duration picker edits the mode-picker message in place (same inline
    /// message, keyboard swapped). Three choices plus a Back that returns
    /// to the mode picker — and the armour block with «🛡 Одягнути» above
    /// them, as on the edge: the governor carries the bag too.
    fileprivate func editToDurationPicker(chatId: TGChatId, messageId: Int, bot: TGBot, session: User,
                                          lingo: Lingo, db: any Database) async throws {
        let locale = session.locale
        let left = PassiveExpeditionService.minutesLeftToday(for: session)
        let armor = try await EquipmentService.armorAtRisk(for: session, on: db)

        // The budget is part of the question, so it is on the screen that asks
        // it — a choice the player cannot afford should not be offered and
        // then refused.
        var prompt = lingo.localize("exploration.duration.prompt", gender: session.gender, locale: locale)
        prompt += "\n\n⏳ " + lingo.localize("exploration.duration.budget_left", locale: locale, interpolations: [
            "left": Countdown.format(left * 60, lingo: lingo, locale: locale),
            "total": Countdown.format(PassiveExpeditionService.dailyBudgetMinutes * 60, lingo: lingo, locale: locale)
        ])
        if left <= 0 {
            prompt += "\n" + lingo.localize("exploration.duration.budget_reset", locale: locale, interpolations: [
                "reset": Countdown.format(GameDay.secondsUntilNextRollover(), lingo: lingo, locale: locale)
            ])
        }
        if let block = Self.armorBlock(armor, lingo: lingo, locale: locale) {
            prompt += "\n\n" + block
        }

        var rows = Self.wearRow(armor, screen: "dur", lingo: lingo, locale: locale)
        for duration in PassiveDuration.allCases where PassiveExpeditionService.canAfford(duration, for: session) {
            // The label IS the duration and the depth it buys, so both are
            // formatted rather than written down: three locale strings saying
            // "30 хв" could not follow `time.scale`, and said so for three
            // months when it was 60. The depth is the run's own rule
            // (`PassiveExpeditionService.depth(of:)`, 2026-10-12), so the button
            // cannot promise a km the governor does not turn at.
            let label = lingo.localize("exploration.duration.option", locale: locale, interpolations: [
                "time": PassiveExpeditionService.formatDuration(duration, lingo: lingo, locale: locale),
                "km": "\(PassiveExpeditionService.depth(of: duration))"
            ])
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "explore:dur:\(duration.rawValue)")])
        }
        let backLabel = lingo.localize("exploration.duration.back", locale: locale)
        rows.append([TGInlineKeyboardButton(text: backLabel, callbackData: "explore:mode:pick")])

        await editScreen(
            chatId: chatId,
            messageId: messageId,
            isPhoto: false,
            text: prompt,
            replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: rows),
            bot: bot
        )
    }

    fileprivate func editToModePicker(chatId: TGChatId, messageId: Int, bot: TGBot, session: User,
                                      lingo: Lingo, db: any Database) async throws {
        let locale = session.locale
        let armor = try await EquipmentService.armorAtRisk(for: session, on: db)
        let compassKm = try await Self.compassKm(for: session, on: db)
        let prompt = Self.modePrompt(for: session, armor: armor, compassKm: compassKm, lingo: lingo)
        let inline = Self.modePickerKeyboard(armor, lingo: lingo, locale: locale)
        await editScreen(
            chatId: chatId,
            messageId: messageId,
            isPhoto: false,
            text: prompt,
            replyMarkup: inline,
            bot: bot
        )
    }

    /// Countdown status shown when the player re-opens exploration while a
    /// passive expedition is still running. Routername stays at whatever the
    /// player is currently at — the bot will push a report when the timer
    /// fires regardless of where the player is.
    ///
    /// Since 2026-10-12 it also says where the governor is and which way he is
    /// going («📍»), between the countdown and the closing line. None before
    /// his first stride. The countdown follows an early turn: the runner moves
    /// `endsAt` when he turns.
    fileprivate func showPassiveCountdown(context: Context, state: ExplorationState) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let remaining = state.secondsRemaining() ?? 0
        let time = PassiveExpeditionService.formatCountdown(remaining, lingo: lingo, locale: locale)
        // 📍 is two UTF-16 units: it rides in the value, never in the template.
        let position = PassiveExpeditionService.position(of: state).map { position in
            "\n\n📍 " + lingo.localize(
                position.returning ? "exploration.passive.position.back" : "exploration.passive.position.out",
                gender: context.session.gender, locale: locale, interpolations: ["km": "\(position.km)"])
        } ?? ""
        let text = lingo.localize("exploration.passive.inflight", locale: locale,
                                  interpolations: ["time": time, "position": position])
        try await context.bot.sendMessage(
            session: context.session,
            text: text,
            parseMode: .html,
            replyMarkup: nil
        )
    }

    /// Send the stored `PassiveReport` text and drop back to main. Takes
    /// the raw report JSON rather than the state row — the caller is
    /// responsible for having already deleted the state so even if this
    /// method throws, the state doesn't linger and cause a duplicate
    /// delivery on the next Explore tap.
    ///
    /// Rendered as a single combined message (home-again line + report body)
    /// with the main reply keyboard so Estate / Capital etc. are usable
    /// right away. Same shape as the scheduler push — except when the report
    /// names a «Принесено» list (2026-12-19): the keyboard then goes out on
    /// «👇 Оберіть, куди далі» first and the report carries «📦 Викласти на склад».
    fileprivate func deliverPassiveReport(context: Context, reportJSON: String?) async throws {
        let lingo = context.lingo
        let locale = context.session.locale

        context.session.routerName = Controllers.mainController.routerName
        try await context.session.saveAndCache(in: context.db)

        let homeText = lingo.localize("exploration.passive.closed_home", locale: locale)
        let text: String
        var decoded: PassiveReport?
        if let json = reportJSON,
           let data = json.data(using: .utf8),
           let report = try? JSONDecoder().decode(PassiveReport.self, from: data) {
            let reportText = PassiveExpeditionService.renderReport(report, gender: context.session.gender, lingo: lingo, locale: locale)
            text = "\(homeText)\n\n\(reportText)"
            decoded = report
        } else {
            text = homeText
        }
        // «📦 Викласти на склад» under the list (2026-12-19), the walk's door's
        // shape: the hub's keyboard on its own line, then the report with it.
        if let report = decoded,
           let offer = await HomeHaulScreen.offer(HomeHaulScreen.lines(from: report), text: text,
                                                  for: context.session, on: context.db) {
            try await Controllers.mainController.showMainMenu(context: context)
            try await HomeHaulScreen.send(text, offer: offer, to: context.session, bot: context.bot,
                                          db: context.db, lingo: lingo)
        } else {
            try await Controllers.mainController.showMainMenu(context: context, text: text)
        }

        // This is the re-delivery path — the scheduler's own push failed and
        // the player is collecting the report by tapping Explore. It owes them
        // the level-up bubble the push would have sent.
        if let report = decoded, report.levelsGained > 0 {
            try await context.bot.sendMessage(
                session: context.session,
                text: LevelUpBanner.text(for: context.session, newLevel: report.newLevel,
                                         growth: report.growth, lingo: lingo, locale: locale),
                parseMode: .html
            )
        }

        try await showCapitalHintIfNeeded(context: context)
    }

    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        let locale = session.locale
        let forward  = TGKeyboardButton(text: lingo.localize(Self.stepKey,     locale: locale))
        let backward = TGKeyboardButton(text: lingo.localize(Self.stepBackKey, locale: locale))
        let bag      = TGKeyboardButton(text: lingo.localize(Self.bagKey,      locale: locale))
        // Profile sits beside the bag rather than getting a key of its own: it
        // is the SAME button as on the main keyboard, so it reuses
        // `Commands.profile` and reads identically wherever the player meets
        // it. `onProfile` renders over the walk screen without touching
        // `routerName`, so the steps stay live underneath.
        let profile  = Commands.profile.button(for: session, lingo)
        let markup = TGReplyKeyboardMarkup(
            keyboard: [[forward, backward], [bag, profile]],
            resizeKeyboard: true
        )
        return .replyKeyboardMarkup(markup)
    }

    // MARK: - Step Forward

    private func onStepForward(context: Context) async throws -> Bool {
        guard let state = try await ExplorationState.current(for: context.session, on: context.db) else {
            // Shouldn't happen — expedition ended out-of-band. Re-enter.
            try await showExploration(context: context)
            return true
        }
        if try await guardInCombat(context: context, state: state) { return true }
        // A step sent before the Compass's find appeared is not a leaving (§3.5).
        if try await stashStepIsStale(context: context, state: state) { return true }
        // The meeting under the last step is behind now, whatever this step does.
        await closeWinterOffer(context: context, state: state)
        await closeCubOffer(context: context, state: state)
        await closeDeerOffer(context: context, state: state)
        // Leaving the Compass's km ends its stash (2026-12-17, `spec-compass.md` §3.5).
        await closeStashOffer(context: context, state: state)
        if state.isInManor {
            try await manorStepForward(context: context, state: state)
            return true
        }

        state.moveTo(km: state.stepsDeep + 1)
        let priorVisits = state.visitCount(state.stepsDeep)
        // The Compass's stash comes first: the player's own things (§3.4).
        let stashHere = try await stashDue(state: state, context: context)
        // The Christmas deer's km, going deeper (2026-12-03). It goes before the
        // cub: the deer comes once a day on its own km, the cub on any of 1–5.
        // Met without a fight since 2026-12-06 (`.deerMet`), and only on a walk
        // it is out on (`deerOnWalk`).
        let deerHere = stashHere ? false : await deerDue(state: state, context: context)
        let cub = (stashHere || deerHere) ? nil : try await cubRoll(state: state, homeward: false, context: context)

        let result = try await ExplorationService.rollStep(
            for: context.session,
            kmDepth: state.stepsDeep,
            priorVisits: priorVisits,
            mode: .active,
            tripsInARow: state.tripsInARow,
            meetings: ForestWinter.available(isWinter: ExplorationService.isWinter(), met: state.winterMet),
            cub: cub,
            deer: deerHere,
            stash: stashHere,
            on: context.db
        )
        state.recordVisit(state.stepsDeep)
        state.recordTripStreak(result.outcome)
        Self.recordStep(result, on: state)
        try await state.save(on: context.db)
        try await context.session.saveAndCache(in: context.db)
        try? await GuildTaskService.record(.paths, for: context.session, on: context.db)

        if context.session.hp <= 0 {
            try await handleDeath(context: context, result: result)
            return true
        }

        if case .encounterStarted(let enemy) = result.outcome {
            try await handOffToCombat(context: context, state: state, enemy: enemy,
                                      starvationHpLost: result.starvationHpLost)
            return true
        }

        try await renderOutcome(context: context, result: result, state: state, priorVisits: priorVisits)
        return true
    }

    // MARK: - Step Back

    /// Step Back:
    /// - km 0 → never left the estate: end expedition immediately (no roll).
    /// - km 1 → arrival at the estate door: end expedition, no roll.
    /// - km ≥ 2 → decrement and roll at the new km with prior visit count.
    private func onStepBack(context: Context) async throws -> Bool {
        guard let state = try await ExplorationState.current(for: context.session, on: context.db) else {
            try await showExploration(context: context)
            return true
        }
        if try await guardInCombat(context: context, state: state) { return true }
        if state.isInManor {
            try await manorRefuseStepBack(context: context, state: state)
            return true
        }
        // A step sent before the Compass's find appeared is not a leaving (§3.5).
        if try await stashStepIsStale(context: context, state: state) { return true }
        // The meeting under the last step is behind now — the door included.
        await closeWinterOffer(context: context, state: state)
        await closeCubOffer(context: context, state: state)
        await closeDeerOffer(context: context, state: state)
        await closeStashOffer(context: context, state: state)

        if state.stepsDeep <= 1 {
            try await handleHomeReached(context: context, state: state)
            return true
        }

        state.moveTo(km: state.stepsDeep - 1)
        let priorVisits = state.visitCount(state.stepsDeep)
        // The Compass's stash, homeward as well as deeper (§3.4).
        let stashHere = try await stashDue(state: state, context: context)
        // Heading home: the step onto km 1 is the find's last chance (§4.1).
        let cub = stashHere ? nil : try await cubRoll(state: state, homeward: true, context: context)

        let result = try await ExplorationService.rollStep(
            for: context.session,
            kmDepth: state.stepsDeep,
            priorVisits: priorVisits,
            mode: .active,
            tripsInARow: state.tripsInARow,
            meetings: ForestWinter.available(isWinter: ExplorationService.isWinter(), met: state.winterMet),
            cub: cub,
            stash: stashHere,
            on: context.db
        )
        state.recordVisit(state.stepsDeep)
        state.recordTripStreak(result.outcome)
        Self.recordStep(result, on: state)
        try await state.save(on: context.db)
        try await context.session.saveAndCache(in: context.db)
        try? await GuildTaskService.record(.paths, for: context.session, on: context.db)

        if context.session.hp <= 0 {
            try await handleDeath(context: context, result: result)
            return true
        }

        if case .encounterStarted(let enemy) = result.outcome {
            try await handOffToCombat(context: context, state: state, enemy: enemy,
                                      starvationHpLost: result.starvationHpLost)
            return true
        }

        try await renderOutcome(context: context, result: result, state: state, priorVisits: priorVisits)
        return true
    }

    /// What a step put in the bag goes on the walk's haul, which the manor door
    /// names (2026-10-23). Both step handlers call it before they save the row;
    /// a fight's drops are counted at victory (`CombatController.finishVictory`),
    /// and what an item's card eats or throws away (`BagCard.recordDeparture`,
    /// 2026-11-01) leaves it again. A new way for the walk to fill the bag must
    /// feed `state.recordHaul` too, or the door undercounts it — and a new way
    /// to empty it, or the door lists what is no longer there.
    ///
    /// The report's events and hunger are counted here too (2026-12-23), a fight
    /// at its end instead: `finishVictory`, the flee, the cub's chase, the death.
    private static func recordStep(_ result: StepResult, on state: ExplorationState) {
        state.recordHaul { haul in
            haul.starve(hpLost: result.starvationHpLost)
            if let event = walkEvent(result.outcome) { haul.meet(event) }
            switch result.outcome {
            case .loot(let itemId, _, let taken), .herb(let itemId, _, let taken):
                haul.take(itemId, quantity: taken)
            case .silver(let amount):
                haul.findSilver(amount)
            case .encounterWon(_, _, _, _, let drops):
                // Passive-only today; counted here so the switch is the whole answer.
                for drop in drops { haul.take(drop.itemId, quantity: drop.taken) }
            case .nothing, .trip, .encounterStarted, .encounterLost, .campfire, .sled, .cubFound, .deerMet, .stashFound:
                // A meeting's roast and pay feed the haul at their own taps
                // (`ExplorationController+Winter`).
                break
            }
        }
    }

    /// The step's row of «Події в поході»; nil for a beast met, whose fight has
    /// yet to end. Written out so a new outcome has to choose its row.
    private static func walkEvent(_ outcome: StepOutcome) -> WalkEvent? {
        switch outcome {
        case .nothing:          return .nothing
        case .loot:             return .loot
        case .herb:             return .herb
        case .silver:           return .silver
        case .trip:             return .trip
        case .campfire:         return .campfire
        case .sled:             return .sled
        case .cubFound:         return .cub
        case .deerMet:          return .deer
        case .stashFound:       return .stash
        case .encounterWon:     return .won
        case .encounterLost:    return .lost
        case .encounterStarted: return nil
        }
    }

    /// An expedition action attempted while a fight is still standing on the
    /// row. Returns `true` when it has handled the tap and the caller must not
    /// proceed.
    ///
    /// Reachable whenever a tap is routed here while the player belongs in
    /// combat — the classic case being a second tap read off the queue before
    /// the first one flipped `routerName`. Proceeding is the worse of the two
    /// options by some distance: the beast is left standing on the row while
    /// the player walks away from it, and an encounter one km on overwrites it
    /// outright. So the action is refused and the fight re-rendered instead,
    /// which re-asserts the combat keyboard — the tap that landed in the wrong
    /// place is then the same tap that repairs the screen.
    private func guardInCombat(context: Context, state: ExplorationState) async throws -> Bool {
        guard state.isInCombat,
              let enemy = state.combatEnemy(for: context.session) else { return false }

        appState?.logger.warning("""
            [COMBAT] \(context.session.telegramId) tried to walk at km \(state.stepsDeep) \
            with \(enemy.id) still standing — refused, re-rendering the fight
            """)

        let combatCtrl = Controllers.combatController
        if context.session.routerName != combatCtrl.routerName {
            context.session.routerName = combatCtrl.routerName
            try await context.session.saveAndCache(in: context.db)
        }
        try await combatCtrl.showCombat(context: context, state: state, enemy: enemy, intro: false)
        return true
    }

    /// Stamp combat fields on the expedition row, transition the player into
    /// CombatController, and send the intro screen with the class-flavoured
    /// keyboard. Called from the step handlers when `rollStep` rolls an
    /// encounter in active mode.
    func handOffToCombat(context: Context, state: ExplorationState, enemy: Enemy,
                                 starvationHpLost: Int) async throws {
        let uses = CombatService.initialUsesForUser(context.session)
        state.beginCombat(enemyId: enemy.id, hp: enemy.hp, specialAtkUses: uses.atk, specialDefUses: uses.def, superUses: uses.sup,
                          playerHP: context.session.hp)
        // The wolf cub, from the teen, may chase this beast once a walk (§4.6):
        // stamped on the row, which the fight's keyboard reads.
        let cubStands = await CombatController.stampCubChase(for: context.session, state: state, on: context.db,
                                                             lingo: context.lingo)
        try await state.save(on: context.db)

        let combatCtrl = Controllers.combatController
        context.session.routerName = combatCtrl.routerName
        try await context.session.saveAndCache(in: context.db)

        // Hunger bit on the step that found this enemy, and the fight screen has
        // no line for it. Say so before the beast does: the player is about to
        // pick a stance on less HP than they last saw.
        //
        // AFTER the fight is stamped, not before, even though it prints first: a
        // send that throws here leaves a player whose combat row is set and whose
        // screen never arrived, and `guardInCombat` re-renders that on the next
        // tap. Sending first would have made the same throw swallow the encounter
        // outright, which is a failure mode the hand-off did not have before.
        if let hunger = narrateStarvation(starvationHpLost, lingo: context.lingo, locale: context.session.locale) {
            try await context.bot.sendMessage(session: context.session, text: hunger, parseMode: .html, replyMarkup: nil)
        }
        if let cubStands {
            try await context.bot.sendMessage(session: context.session, text: cubStands, parseMode: .html, replyMarkup: nil)
        }

        try await combatCtrl.showCombat(context: context, state: state, enemy: enemy, intro: true)
    }

    // MARK: - Outcome rendering

    private func renderOutcome(context: Context, result: StepResult, state: ExplorationState, priorVisits: Int) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        var narrative = narrateStep(result, priorVisits: priorVisits, gender: context.session.gender, lingo: lingo, locale: locale)
        // The cub's line under about one step in five (§4.6), never on the
        // step that is its own find.
        var foundCub = false
        if case .cubFound = result.outcome { foundCub = true }
        var metDeer = false
        if case .deerMet = result.outcome { metDeer = true }
        // The Compass's find is the step's whole event (2026-12-17).
        var foundStash = false
        if case .stashFound = result.outcome { foundStash = true }
        if !foundCub, !metDeer, !foundStash,
           let line = await Self.cubStepLine(context.session, on: context.db, lingo: lingo, locale: locale) {
            narrative += "\n" + line
        }
        // The deer's tracks while it is ahead (2026-12-03), on a walk it is out on.
        if !foundCub, !metDeer, !foundStash, let tracks = await Self.deerTracksLine(context.session, state: state, on: context.db,
                                                                       lingo: lingo, locale: locale) {
            narrative += "\n" + tracks
        }
        let status = renderStatusCard(user: context.session, state: state, lingo: lingo, locale: locale)
        let text = "\(narrative)\n\n\(status)"
        let markup = generateControllerKB(session: context.session, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
        try await offerManorIfDue(context: context, state: state)
        try await offerWinterMeeting(context: context, state: state, outcome: result.outcome)
        if foundCub { try await offerCub(context: context, state: state) }
        if metDeer { try await Self.offerDeer(context: context, state: state) }
        if foundStash { try await offerStash(context: context, state: state) }
    }

    // MARK: - Bag

    private func onBag(context: Context) async throws -> Bool {
        let (text, inline) = try await renderBag(context: context)
        try await context.bot.sendMessage(
            session: context.session,
            text: text,
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(inline)
        )
        return true
    }

    /// The trail bag (2026-11-01, the owner's design): ONE list — the food
    /// first, potions with it, then the materials — one «Name × N» button per
    /// item and no action in the list; a name opens the item's card
    /// (`BagCard`, route `.trail`), where it is eaten or thrown away. The
    /// materials joined the list so a walk can throw them away, the owner's
    /// pick knowing that a full bag then stops being a limit. Gear stays the
    /// home bag's business.
    fileprivate func renderBag(context: Context) async throws -> (text: String, markup: TGInlineKeyboardMarkup) {
        let lingo = context.lingo
        let locale = context.session.locale
        let entries = try await InventoryEntry.list(for: context.session, on: context.db)

        func rank(_ type: ItemType) -> Int? {
            switch type {
            case .food:     return 0
            case .potion:   return 1
            case .material: return 2
            case .gear, .artifact: return nil
            }
        }
        var byId: [String: (item: Item, quantity: Int)] = [:]
        for entry in entries {
            guard let item = ItemCatalog.find(entry.itemId), rank(item.type) != nil else { continue }
            if let existing = byId[item.id] {
                byId[item.id] = (existing.item, existing.quantity + entry.quantity)
            } else {
                byId[item.id] = (item, entry.quantity)
            }
        }
        let sorted = byId.values.sorted { lhs, rhs in
            let left = rank(lhs.item.type) ?? .max, right = rank(rhs.item.type) ?? .max
            return left != right ? left < right : lhs.item.id < rhs.item.id
        }

        let title = lingo.localize("exploration.bag.title", locale: locale)
        let backLabel = lingo.localize("exploration.bag.back", locale: locale)

        // Occupancy in the title. The same two numbers the inventory root
        // prints — per-unit across every non-equipped row, against the bag
        // tier's cap — because a player comparing the two screens must not
        // read different ones. On the trail it answers what this screen could
        // not: whether the next drop still fits, while there is still food
        // here to eat and make room with.
        let slotsUsed = entries.filter { $0.equippedSlot == nil }.reduce(0) { $0 + $1.quantity }
        let cap = InventoryEntry.slotCap(for: context.session)
        // And the room left, as the bag screen says it (2026-11-04).
        let free = lingo.localize("inventory.free", locale: locale, interpolations: [
            "free": "\(InventoryEntry.freeSlots(used: slotsUsed, for: context.session))"
        ])
        let header = "🎒 <b>\(title)</b> (\(slotsUsed)/\(cap), \(free))"

        if sorted.isEmpty {
            let empty = lingo.localize("exploration.bag.empty", locale: locale)
            let text = "\(header)\n\n\(empty)"
            let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
                TGInlineKeyboardButton(text: backLabel, callbackData: "explore:back")
            ]])
            return (text, markup)
        }

        var rows: [[TGInlineKeyboardButton]] = sorted.map { row in
            let name = lingo.localize(row.item.nameKey, locale: locale)
            let iconPrefix = row.item.icon.map { "\($0) " } ?? ""
            return [TGInlineKeyboardButton(text: "\(iconPrefix)\(name) × \(row.quantity)",
                                           callbackData: "explore:info:\(row.item.id)")]
        }
        rows.append([TGInlineKeyboardButton(text: backLabel, callbackData: "explore:back")])

        return (header, TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    // MARK: - End / Death

    /// `/start`, and a stray Cancel press from another controller's keyboard.
    ///
    /// It used to force-end the expedition from any depth with the bag intact
    /// — an escape hatch for dev and stuck-player cases. Since the depth board
    /// is banked on ARRIVAL (2026-09-15) that hatch became the cheapest way to
    /// bank a record: walk to km 30, type `/start`, be home. So it re-renders
    /// the expedition instead, which also serves the case the hatch was really
    /// there for — a lost or stale keyboard — without ending the walk. The
    /// forest is left the way it is left: on foot, or not at all.
    private func onForceEnd(context: Context) async throws -> Bool {
        try await showExploration(context: context)
        return true
    }

    /// Clean arrival at the estate after Step Back from km 0 or km 1.
    /// Deletes the ExplorationState row and drops to main menu. On the very
    /// first successful return, also fires the one-shot capital hint.
    private func handleHomeReached(context: Context, state: ExplorationState) async throws {
        // The last stride, km 1 → the estate door. It rolls no event, so
        // `rollStep` never sees it, but the player walked it and the tally
        // should say so. Guarded because this also catches km 0 — the player who
        // opened the expedition screen and turned round without leaving.
        if state.stepsDeep >= 1 {
            context.session.recordStep()
            try? await GuildTaskService.record(.paths, for: context.session, on: context.db)
        }
        // The door is the ONLY place an active run banks its depth. Everything
        // above this line is a walk; only this line is a return.
        context.session.bankDepth(state.maxDepthKm)
        // Сонна настоянка lasts to the door (2026-11-07). Turning round at the
        // gate without leaving was no walk, so it waits for the next one.
        if state.maxDepthKm >= 1 { context.session.sleepWard = false }
        try await state.delete(on: context.db)
        var text = context.lingo.localize("exploration.returned", locale: context.session.locale)
        // «🏃 Звіт розвідки» (2026-12-23); the shorter «Принесено:» for a walk
        // begun before its events were counted.
        if let report = WalkReport.text(for: state, ending: .home(hp: context.session.hp), vigor: context.session.vigor,
                                        lingo: context.lingo, locale: context.session.locale)
            ?? Self.renderBrought(state: state, lingo: context.lingo, locale: context.session.locale) {
            text += "\n\n" + report
        }
        // «📦 Викласти на склад» under the list (2026-12-19): the message then
        // carries the button, so the hub's keyboard goes out on its own line
        // first. `goToMainMenu` saves the session, which persists the km above.
        if let offer = await HomeHaulScreen.offer(HomeHaulScreen.lines(from: state), text: text,
                                                   for: context.session, on: context.db) {
            try await goToMainMenu(context: context, text: nil)
            try await HomeHaulScreen.send(text, offer: offer, to: context.session, bot: context.bot,
                                          db: context.db, lingo: context.lingo)
        } else {
            try await goToMainMenu(context: context, text: text)
        }
        try await showCapitalHintIfNeeded(context: context)
    }

    /// «Принесено:» under the arrival line (2026-10-23, the owner's sample):
    /// what the walk put in the bag less what was eaten of it, in the passive
    /// report's rows, then the silver it found. What stayed in the forest is
    /// not listed — every step already said so. Since 2026-12-23 it stands only
    /// where `WalkReport` does not: a walk begun before the report counted, and
    /// a death in a holiday's manor. Nil — no block at all — for a
    /// player who turned round at the gate without leaving, and for a walk
    /// begun before the haul was counted, whose list would be partial. A death
    /// under Сонна настоянка brings the bag home, so it prints this too.
    fileprivate static func renderBrought(state: ExplorationState, lingo: Lingo, locale: String) -> String? {
        guard state.maxDepthKm >= 1, let haul = state.haul else { return nil }
        var lines = [lingo.localize("exploration.passive.report.loot_header", locale: locale)]
        if haul.isEmptyHanded {
            lines.append(lingo.localize("exploration.passive.report.no_loot", locale: locale))
        }
        for entry in haul.brought {
            lines.append(PassiveExpeditionService.broughtRow(itemId: entry.itemId, quantity: entry.quantity,
                                                             lingo: lingo, locale: locale))
        }
        if haul.silver > 0 {
            lines.append(PassiveExpeditionService.silverFoundLine(haul.silver, lingo: lingo, locale: locale))
        }
        // The walk's XP closes the list (2026-12-17) — the 🏕 report's own line.
        // 📖 rides outside the template: Lingo drops a `%{var}` after it.
        if haul.xp > 0 {
            lines.append("📖 " + lingo.localize("exploration.passive.report.xp", locale: locale,
                                               interpolations: ["xp": "\(haul.xp)"]))
        }
        return lines.joined(separator: "\n")
    }

    /// One-shot nudge toward the capital, sent the first time the player gets
    /// home with something in the bag. It leads with the job boards because a
    /// daily job does not start itself — it is taken at the NPC — so a player
    /// who never walks into town never sees one, and the counters would sit at
    /// zero all day with nothing on screen explaining why.
    ///
    /// Fires from BOTH ways home: walking back from an active expedition and
    /// collecting a passive report. It used to hang off the active walk alone,
    /// so a player who only ever sent the governor out on passive runs was
    /// never told the capital existed. Gated by `tutorialTraderHintShown` —
    /// the column keeps its original name; the hint it gates has grown.
    fileprivate func showCapitalHintIfNeeded(context: Context) async throws {
        guard !context.session.tutorialTraderHintShown else { return }
        let hint = context.lingo.localize("tutorial.capital_hint", locale: context.session.locale)
        try await context.bot.sendMessage(session: context.session, text: hint, parseMode: .html, replyMarkup: nil)
        context.session.tutorialTraderHintShown = true
        try await context.session.saveAndCache(in: context.db)
    }

    /// `text` nil sends the hub's own «👇 Оберіть, куди далі».
    private func goToMainMenu(context: Context, text: String?) async throws {
        let mainCtrl = Controllers.mainController
        try await mainCtrl.showMainMenu(context: context, text: text)
        context.session.routerName = mainCtrl.routerName
        try await context.session.saveAndCache(in: context.db)
    }

    /// Hard respawn: wipe the bag through `InventoryEntry.wipeOnDeath` (worn
    /// gear and the bound class weapon survive), set HP to 1 (vigor stays — per
    /// design), end the exploration state, and send a death screen as the
    /// main-menu text override.
    private func handleDeath(context: Context, result: StepResult) async throws {
        let cause = narrateStep(result, priorVisits: 0, gender: context.session.gender, lingo: context.lingo, locale: context.session.locale)
        try await Self.handleDeath(context: context, causeNarrative: cause)
    }

    /// Static death helper so CombatController can reuse the respawn sequence
    /// without duplicating it. The wipe itself is `InventoryEntry.wipeOnDeath`,
    /// the one the passive report calls too.
    static func handleDeath(context: Context, causeNarrative: String, manor: ManorDeath? = nil) async throws {
        let lingo = context.lingo
        let locale = context.session.locale

        // Where the player fell: the bag lies there for a walk with a Compass
        // (2026-12-17, `spec-compass.md` §3.1) — never in a holiday's manor,
        // which has no km of the forest.
        let walk = try await ExplorationState.current(for: context.session, on: context.db)
        let km = (manor == nil && walk?.isInManor == false) ? walk?.stepsDeep : nil
        let wipe = try await InventoryEntry.wipeOnDeath(for: context.session, km: km, on: context.db)
        // The ward kept the bag, so the walk's haul reached home with it (the
        // owner, 2026-11-07): the door's own list, read before the row goes.
        // «🏃 Звіт розвідки» (2026-12-23) stands under every death in the forest
        // and carries that list itself; a holiday's manor keeps its own screen.
        let report = manor == nil ? walk.flatMap {
            WalkReport.text(for: $0, ending: .death(warded: wipe.warded), vigor: context.session.vigor, lingo: lingo, locale: locale)
        } : nil
        var brought: String?
        if report == nil, wipe.warded, let state = walk {
            brought = renderBrought(state: state, lingo: lingo, locale: locale)
        }

        context.session.hp = 1
        try await ExplorationState.end(for: context.session, on: context.db)

        // What the forest took, by name (2026-09-27) — it used to say only
        // "everything you carried", which a player cannot check against a bag
        // they no longer have. The row's tier names the row.
        let lostLines = wipe.lost.map { loss -> String in
            let item = ItemCatalog.find(loss.itemId)
            let icon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: loss.tier), locale: locale) } ?? loss.itemId
            return "   \(icon)\(name) ×\(loss.quantity)"
        }
        // Сонна настоянка took the place of the list, on any death screen.
        let warded = wipe.warded ? lingo.localize("exploration.death.loss_warded", locale: locale) : nil
        // The walk's XP stays (2026-12-17, the owner's pick): named under what
        // the death took. Under the ward the door's list below names it, and the
        // report names it always.
        let xpKept = report == nil && (walk?.haul?.xp ?? 0) > 0 && !wipe.warded
            ? "\n📖 " + lingo.localize("exploration.death.xp", locale: locale,
                                        interpolations: ["xp": "\(walk?.haul?.xp ?? 0)"])
            : ""
        let deathText: String
        if let manor {
            // A holiday's manor (2026-10-29): the flask is named before the bag,
            // because it is what the death did NOT take.
            let keys = manor.event.keys
            let total = (try? await EventBlood.total(for: context.session, eventId: manor.event.id, on: context.db)) ?? 0
            let blood = "🩸 " + lingo.localize(keys.deathBlood, locale: locale, interpolations: [
                "run": "\(manor.run)", "total": "\(total)"
            ])
            let loss = (warded ?? (lostLines.isEmpty
                ? lingo.localize(keys.deathLossNone, locale: locale)
                : lingo.localize(keys.deathLoss, locale: locale) + "\n" + lostLines.joined(separator: "\n"))) + xpKept
            deathText = "💀 " + lingo.localize(keys.death, locale: locale, interpolations: [
                "cause": causeNarrative,
                "blood": blood,
                "loss": loss
            ])
        } else {
            let loss = (warded ?? (lostLines.isEmpty
                ? lingo.localize("exploration.death.loss_none", locale: locale)
                : lingo.localize("exploration.death.loss", locale: locale) + "\n" + lostLines.joined(separator: "\n"))) + xpKept
            deathText = "💀 " + lingo.localize("exploration.death", locale: locale, interpolations: [
                "cause": causeNarrative,
                "loss": loss
            ])
        }
        // The cub is not in the bag: it runs home first (§4.7).
        var finalText = (report ?? brought).map { deathText + "\n\n" + $0 } ?? deathText
        if manor == nil,
           let cubLine = await cubDeathLine(context.session, on: context.db, lingo: lingo, locale: locale) {
            finalText += "\n\n" + cubLine
        }
        let mainCtrl = Controllers.mainController
        // Under the ward the bag came home, so its list carries «📦 Викласти
        // на склад» as the door's does (the owner, 2026-12-19: «це ж рахується
        // як повернення»): the hub's keyboard on its own line first.
        // The session (the router, the 1 HP) is saved before the second
        // message, as the door does, so a send that fails cannot leave it unsaved.
        let lines = wipe.warded ? (walk.map(HomeHaulScreen.lines(from:)) ?? []) : []
        let offer = await HomeHaulScreen.offer(lines, text: finalText, for: context.session, on: context.db)
        try await mainCtrl.showMainMenu(context: context, text: offer == nil ? finalText : nil)
        context.session.routerName = mainCtrl.routerName
        try await context.session.saveAndCache(in: context.db)
        if let offer {
            try await HomeHaulScreen.send(finalText, offer: offer, to: context.session, bot: context.bot,
                                          db: context.db, lingo: lingo)
        }
    }

    // MARK: - Rendering helpers

    /// The walk's status card, under every step and every fight's last line
    /// (`CombatController` draws it through here). The unit lives in the locale
    /// line (2026-11-13: it was a Swift «km», Latin on the Ukrainian screen,
    /// where every other depth reads «%{km} км»); 🌲 stays outside the
    /// template, because Lingo drops every `%{}` after a multi-unit emoji.
    func renderStatusCard(user: User, state: ExplorationState, lingo: Lingo, locale: String) -> String {
        let depth = lingo.localize("exploration.depth_line", locale: locale,
                                   interpolations: ["km": "\(state.stepsDeep)"])
        let starving = VigorService.isStarving(user)
            ? " · " + lingo.localize("vigor.starving", locale: locale)
            : ""
        return """
        🌲 <b>\(depth)</b>
        ❤️ \(user.hp)/\(user.effectiveMaxHp)  🍖 \(VigorDisplay.pool(user))\(starving)
        """
    }

    /// The whole step, as separate lines: what the forest did, then what
    /// hunger did. Never one summed number — a player who reads "the root took
    /// 22" when the root took 11 has been told the wrong thing about the only
    /// mechanic they could have acted on.
    fileprivate func narrateStep(_ result: StepResult, priorVisits: Int, gender: String?, lingo: Lingo, locale: String) -> String {
        var lines = [narrateOutcome(result.outcome, priorVisits: priorVisits, gender: gender, lingo: lingo, locale: locale)]
        if let hunger = narrateStarvation(result.starvationHpLost, lingo: lingo, locale: locale) {
            lines.append(hunger)
        }
        return lines.joined(separator: "\n")
    }

    /// The hunger tick's own line, or nil when hunger took nothing. Every
    /// caller that can show HP leaving the player goes through this.
    func narrateStarvation(_ hpLost: Int, lingo: Lingo, locale: String) -> String? {
        guard hpLost > 0 else { return nil }
        // 🥀 prepended here, not in the template — Lingo drops interpolations
        // that follow a multi-UTF-16 emoji. ❤️ rides inside the value for the
        // same reason.
        return "🥀 " + lingo.localize("exploration.outcome.starvation", locale: locale, interpolations: [
            "hp": "❤️ −\(hpLost)"
        ])
    }

    /// Render the narrative for a rolled outcome. `.nothing` picks between
    /// three flavor variants based on the room's prior visit count (fresh /
    /// thinned / bare). Every other outcome uses a single narrative.
    fileprivate func narrateOutcome(_ outcome: StepOutcome, priorVisits: Int, gender: String?, lingo: Lingo, locale: String) -> String {
        switch outcome {
        case .nothing:
            let key: String
            switch priorVisits {
            case 0:  key = "exploration.outcome.nothing"
            case 1:  key = "exploration.outcome.nothing.revisited"
            default: key = "exploration.outcome.nothing.bare"
            }
            return lingo.localize(key, locale: locale)

        case .silver(let amount):
            // 🪙 twice on purpose: the leading one is the step's type marker,
            // the same job 🦵 and 💀 do below, and it is what the eye scans a
            // long walk for. The second marks the payout.
            //
            // BOTH are passed as interpolation values, neither sits in the
            // template. 🪙 is U+1FA99 — supplementary plane, two UTF-16 units —
            // and Lingo drops every `%{}` that follows one of those in the
            // template itself (.memory/localization.md §37). The sentence puts
            // the coin immediately before the amount, which is the worst case
            // for that bug and invisible in testing if you only try 2.
            // Winter has its own words for the find, and no other number
            // (`spec-winter-forest.md` §3.3).
            if ExplorationService.isWinter() {
                return Self.winterSilverLine(amount, lingo: lingo, locale: locale)
            }
            let noun = lingo.localize("unit.silver", count: amount, locale: locale)
            return "🪙 " + lingo.localize("exploration.outcome.silver", locale: locale,
                                          interpolations: [
                "icon": "🪙",
                "coins": "\(amount) \(noun)"
            ])

        case .loot(let itemId, let quantity, let taken):
            let label = itemLabelWithIcon(itemId, lingo: lingo, locale: locale)
            // Per-item foraging flavor text if one exists; Lingo returns the
            // key verbatim when no translation is registered, which we
            // detect and fall back to the generic loot.picked/full template.
            let findKey = "exploration.find.\(itemId)"
            let flavor = lingo.localize(findKey, locale: locale)
            if flavor != findKey {
                if taken == 0 {
                    // Nothing taken: the count goes without «+» and bold, which
                    // read as a gain once a find could be 4 ore (2026-11-22, the
                    // owner's pick). A partial find keeps «+N» for what it took.
                    let bagFull = lingo.localize("exploration.outcome.loot.bag_full", locale: locale)
                    return "\(flavor)\n\(quantity) \(label)\n<i>\(bagFull)</i>"
                }
                let qtyLine = "<b>+\(taken) \(label)</b>"
                guard taken < quantity else { return "\(flavor)\n\(qtyLine)" }
                return "\(flavor)\n\(qtyLine)\n<i>\(Self.lootLeftLine(quantity - taken, lingo: lingo, locale: locale))</i>"
            } else {
                return Self.lootLine(label: label, found: quantity, taken: taken, lingo: lingo, locale: locale)
            }

        case .herb(let itemId, let quantity, let taken):
            // The owner's line (2026-11-05): «🍃 Знахідка в траві — 🌿 Чебрець × 1.»
            // The plant is named after a dash because a name is stored in the
            // nominative only. 🍃 is prepended here, never in the template —
            // U+1F343 is two UTF-16 units, and Lingo drops every `%{}` after one.
            let label = itemLabelWithIcon(itemId, lingo: lingo, locale: locale)
            let key = taken > 0 ? "exploration.outcome.herb.picked" : "exploration.outcome.herb.full"
            return "🍃 " + lingo.localize(key, locale: locale, interpolations: [
                "item": label,
                "qty": "\(taken > 0 ? taken : quantity)"
            ])

        case .trip(let hpLost):
            // In winter the trip is ONLY the ice (the owner, 2026-12-01): its
            // chance and damage stay the root's (`spec-winter-forest.md` §3.2).
            if ExplorationService.isWinter() {
                return Self.winterTripLine(hpLost, lingo: lingo, locale: locale)
            }
            // Leading 🦵 is prepended here (post-interpolation) because Lingo
            // drops interpolations after a multi-UTF-16 emoji in the template.
            // ❤️ rides inside the `hp` interpolation value for the same reason.
            return "🦵 " + lingo.localize("exploration.outcome.trip", locale: locale, interpolations: [
                "hp": "❤️ −\(hpLost)"
            ])

        case .campfire(let beastId):
            return Self.campfireLine(beastId: beastId, lingo: lingo, locale: locale)

        case .sled:
            return Self.sledLine(lingo: lingo, locale: locale)

        case .cubFound:
            return Self.cubSceneLine(lingo: lingo, locale: locale)

        case .deerMet:
            return Self.deerMeetLine(lingo: lingo, locale: locale) ?? ""

        case .stashFound:
            return "🧭 " + lingo.localize("compass.step", locale: locale)

        case .encounterWon(let enemy, let rounds, let hpLost, let vigorLost, let loot):
            let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
            // ❤️ / 🍖 are passed as interpolation values rather than placed in
            // the template — Lingo drops `%{}` placeholders that follow a
            // multi-UTF-16 emoji in the template itself.
            let header = "⚔️ " + lingo.localize("exploration.outcome.encounter.won", count: rounds, locale: locale, interpolations: [
                "enemy": enemyName,
                "rounds": "\(rounds)",
                "hp": "❤️ −\(hpLost)",
                "vigor": "🍖 −\(vigorLost)"
            ])
            var parts = [header]
            for drop in loot {
                let label = itemLabelWithIcon(drop.itemId, lingo: lingo, locale: locale)
                parts.append(Self.lootLine(label: label, found: drop.quantity, taken: drop.taken,
                                           lingo: lingo, locale: locale))
            }
            return parts.joined(separator: "\n")

        case .encounterLost(let enemy, let rounds, _, _):
            let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
            return "💀 " + lingo.localize("exploration.outcome.encounter.lost", count: rounds, locale: locale, interpolations: [
                "enemy": enemyName,
                "rounds": "\(rounds)"
            ])

        case .encounterStarted(let enemy):
            // Step handlers transition to CombatController before reaching
            // narrateOutcome, so this branch is only used when the encounter
            // is rendered as a generic line (e.g. in a future activity log).
            let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
            return "⚔️ " + lingo.localize("combat.encounter.intro", locale: locale, interpolations: [
                "enemy": enemyName
            ])
        }
    }

    /// A drop without a flavor line — every kill drop, here and on the active
    /// fight's victory screen (`CombatController.finishVictory`). All taken,
    /// none taken, or the part that fit plus `lootLeftLine` under it.
    static func lootLine(label: String, found: Int, taken: Int, lingo: Lingo, locale: String) -> String {
        let key = taken > 0 ? "exploration.outcome.loot.picked" : "exploration.outcome.loot.full"
        let line = lingo.localize(key, locale: locale, interpolations: [
            "item": label,
            "qty": "\(taken > 0 ? taken : found)"
        ])
        guard taken > 0, taken < found else { return line }
        return "\(line)\n<i>\(lootLeftLine(found - taken, lingo: lingo, locale: locale))</i>"
    }

    /// «Сумка повна — ще 1 лишається на землі.» Present tense on purpose (the
    /// owner's pick, 2026-10-22): it agrees in number only, never with the
    /// item's gender, so one line serves every item; `count:` picks
    /// «лишається» / «лишаються».
    static func lootLeftLine(_ left: Int, lingo: Lingo, locale: String) -> String {
        lingo.localize("exploration.outcome.loot.partial", count: left, locale: locale,
                       interpolations: ["left": "\(left)"])
    }

    /// Prepend the item's glyph (e.g. 🪵 for pine lumber) to its localized
    /// name so loot lines read as "+2 🪵 Pine Lumber". Returns the bare
    /// name if the item has no icon or isn't in the catalog.
    func itemLabelWithIcon(_ itemId: String, lingo: Lingo, locale: String) -> String {
        guard let item = ItemCatalog.find(itemId) else { return itemId }
        let name = lingo.localize(item.nameKey, locale: locale)
        if let icon = item.icon {
            return "\(icon) \(name)"
        }
        return name
    }
}

// MARK: - Callback Queries

extension ExplorationController {
    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let message = query.message else { return false }
        guard let data = query.data else { return false }

        // Stale `combat:*` buttons (e.g. the inline keyboard left on the
        // last round's message after combat ended) land here once routerName
        // flips back to "exploration". Forward to CombatController so it can
        // surface a clean "combat is over" toast instead of the generic
        // router fallback.
        if data.hasPrefix("combat:") {
            return try await CombatController.onCallbackQuery(context: context)
        }

        // Anything that is not ours goes to MainController, which owns the
        // profile's own buttons — `journal:`, `gear:` and the `lb:` leaderboard
        // tabs — and carries a stale-inline-message fallback for buttons whose
        // screen is long gone. `CapitalController` ends exactly the same way
        // and for the same reason: the profile is reachable from both.
        //
        // Returning false instead is SILENCE, not a refusal. `Router.process`
        // only falls through to `unmatched` when `update.message != nil`, which
        // a callback query never has — so nothing would answer the query and
        // the button would spin forever. That is what the profile's two buttons
        // did on the trail for anyone who typed `/profile`; the Profile key on
        // the walk keyboard would have made it a daily complaint.
        //
        // A catch-all rather than a list of prefixes, so the next button added
        // to the profile works here without anyone remembering this file.
        // `explore:*` never leaves, so Main's own `explore:` forward cannot
        // bounce anything back.
        guard data.hasPrefix("explore:") else {
            return try await MainController.onCallbackQuery(context: context)
        }

        let ctrl = Controllers.explorationController
        let locale = context.session.locale
        let chatId = TGChatId.chat(message.chat.id)

        // A holiday manor's gate (2026-10-29): the entrance, its question and
        // its two answers. `explore:` so every controller's catch-all forwards
        // it here, wherever the player stands when they tap an old one.
        if data.hasPrefix("explore:manor") {
            try await ctrl.onManorButton(context: context, query: query, message: message, data: data)
            return true
        }

        // Dismiss the bag view.
        if data == "explore:back" {
            let deleteParams = TGDeleteMessageParams(chatId: chatId, messageId: message.messageId)
            _ = try? await context.bot.deleteMessage(params: deleteParams)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }

        // The close button of the passive reports before `ab374c6` (April): no
        // report has carried it since — a delivered report ends its own row.
        // It used to end WHATEVER row stood, so an old report in chat walked a
        // player out of an active walk, a running 🏕 run or a holiday manor for
        // free (the old-buttons read, 2026-12-06). Now it only takes its own
        // buttons away.
        if data == "explore:passive:close" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            await TGControllerBase.removeStaleButtons(message: message, chatId: chatId, bot: context.bot)
            return true
        }

        // Every button of the forest edge — the two ways out, «🛡 Одягнути»,
        // the duration picker's choices and its Back — asks `showExploration`'s
        // questions first (2026-10-22). These buttons outlive their screen:
        // `EphemeralChatState` forgets the picker on a restart, and a delete
        // Telegram refuses is swallowed by `dismissPendingPicker`, so an old
        // edge can stay in the chat with live buttons. The two ways out and the
        // durations used to check only for an expedition row (a stale tap, or a
        // race with the passive scheduler — never silently delete active
        // progress), so «🏃 Розвідка» on an old edge walked into the forest from
        // the capital or the road. A stale edge is taken away, and the player
        // gets what «🗺 Дослідити» shows from where they stand.
        if data.hasPrefix("explore:mode:") || data.hasPrefix("explore:dur:") || data.hasPrefix("explore:wear:"),
           try await edgeIsStale(context: context) {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let deleteParams = TGDeleteMessageParams(chatId: chatId, messageId: message.messageId)
            _ = try? await context.bot.deleteMessage(params: deleteParams)
            try await ctrl.showExploration(context: context)
            return true
        }

        // Mode picker → Active reconnaissance: begin a fresh active expedition.
        if data == "explore:mode:active" {
            let deleteParams = TGDeleteMessageParams(chatId: chatId, messageId: message.messageId)
            _ = try? await context.bot.deleteMessage(params: deleteParams)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.beginActive(context: context)
            return true
        }

        // Mode picker → Passive expedition: edit message in place to show
        // the duration picker.
        if data == "explore:mode:passive" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToDurationPicker(chatId: chatId, messageId: message.messageId, bot: context.bot,
                                                session: context.session, lingo: context.lingo, db: context.db)
            return true
        }

        // Duration picker Back button → edit message back to mode picker.
        if data == "explore:mode:pick" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToModePicker(chatId: chatId, messageId: message.messageId, bot: context.bot,
                                            session: context.session, lingo: context.lingo, db: context.db)
            return true
        }

        // «🛡 Одягнути» (2026-10-22): put on what fits an empty slot, redraw the
        // screen it was tapped on — the edge or the duration picker — so the
        // block lists whatever is still at risk, and name what went on in the
        // bag's own banner. A spare is left where it is (`DeathWipe.wearPlan`).
        if data.hasPrefix("explore:wear:") {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let worn = try await EquipmentService.wearArmorAtRisk(for: context.session, on: context.db)
            if data == "explore:wear:dur" {
                try await ctrl.editToDurationPicker(chatId: chatId, messageId: message.messageId, bot: context.bot,
                                                    session: context.session, lingo: context.lingo, db: context.db)
            } else {
                try await ctrl.editToModePicker(chatId: chatId, messageId: message.messageId, bot: context.bot,
                                                session: context.session, lingo: context.lingo, db: context.db)
            }
            let names = worn.compactMap { row in
                ItemCatalog.find(row.itemId).map { context.lingo.localize(ItemDisplay.nameKey(for: $0, tier: row.tier), locale: locale) }
            }
            if !names.isEmpty {
                let statusLine = "✅ " + context.lingo.localize("equip.success", locale: locale, interpolations: [
                    "item": names.joined(separator: ", ")
                ])
                await ctrl.postStatusBanner(statusLine, context: context)
            }
            return true
        }

        // Duration pick → start passive expedition.
        if data.hasPrefix("explore:dur:") {
            let raw = String(data.dropFirst("explore:dur:".count))
            guard let rawInt = Int(raw), let duration = PassiveDuration(rawValue: rawInt) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            // Authoritative check. The picker already hides what the day cannot
            // pay for, but a picker sitting in the chat from before an earlier
            // run is exactly the tap that would overspend the ceiling.
            guard PassiveExpeditionService.canAfford(duration, for: context.session) else {
                let text = context.lingo.localize("exploration.duration.budget_exhausted", locale: context.session.locale, interpolations: [
                    "reset": Countdown.format(GameDay.secondsUntilNextRollover(), lingo: context.lingo, locale: context.session.locale)
                ])
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                    callbackQueryId: query.id, text: text, showAlert: true))
                try await ctrl.editToDurationPicker(chatId: chatId, messageId: message.messageId, bot: context.bot,
                                                    session: context.session, lingo: context.lingo, db: context.db)
                return true
            }
            _ = try await PassiveExpeditionService.start(
                for: context.session,
                duration: duration,
                on: context.db,
                bot: context.bot,
                lingo: context.lingo
            )

            // Player stays at the estate while the expedition runs; routerName
            // flips to main so the main reply keyboard is authoritative again.
            context.session.routerName = Controllers.mainController.routerName
            try await context.session.saveAndCache(in: context.db)

            let timeText = PassiveExpeditionService.formatDuration(duration, lingo: context.lingo, locale: locale)
            let confirmation = context.lingo.localize("exploration.passive.started", gender: context.session.gender, locale: locale, interpolations: ["time": timeText])
            await editScreen(message, text: confirmation, bot: context.bot)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            // No extra keyboard-restoring message: the player came from the
            // main menu (picker never swapped the reply keyboard) so the
            // main keyboard is still in place.
            return true
        }

        // The trail bag (2026-11-01): a name opens the item's card over the
        // list — the bag's card, `BagCard` with the `explore:` prefix — and
        // «🔙 До списку» (`explore:items`) draws the list again. The card's
        // six verbs (`explore:eat:` was the list's own «🍴 Зʼїсти», so a bag
        // message from before eats one and lands on the card) ask the
        // governor's lock and tell the walk's haul what left the bag.
        if data.hasPrefix("explore:info:") {
            let itemId = String(data.dropFirst("explore:info:".count))
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard let item = ItemCatalog.find(itemId) else { return true }
            try await BagCard.redraw(item, route: .trail, message: message, context: context,
                                     list: { _ in try await ctrl.renderBag(context: context) })
            return true
        }
        if data == "explore:items" {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let (body, inline) = try await ctrl.renderBag(context: context)
            await editScreen(message, text: body, replyMarkup: inline, bot: context.bot)
            return true
        }
        if BagCard.isAction(data, route: .trail) {
            return try await BagCard.handle(data, query: query, message: message, context: context,
                                            route: .trail, list: { _ in try await ctrl.renderBag(context: context) })
        }

        // Winter's meetings (2026-12-01, `spec-winter-forest.md`): the hunter's
        // fire and the trader's sled, on the message under the step that met them.
        if data.hasPrefix("explore:fire:") || data.hasPrefix("explore:sled:") {
            try await ctrl.onWinterButton(context: context, query: query, message: message, data: data)
            return true
        }
        // The Compass's stash (2026-12-17, `spec-compass.md` §3.4): the find's
        // «🎒 Відкрити схованку», the list's lines and «📥 Взяти все».
        if data.hasPrefix(DeathStashPlan.prefix) {
            try await ctrl.onStashButton(context: context, query: query, message: message, data: data)
            return true
        }
        // The Christmas event's wolf cub (2026-12-03): «🐾 Забрати додому».
        if data.hasPrefix("explore:cub:take:") {
            try await ctrl.onCubTake(context: context, query: query, message: message, data: data)
            return true
        }
        // The Christmas deer's choice and the antler at the sled (2026-12-03).
        if data.hasPrefix("explore:deer:") {
            try await ctrl.onDeerButton(context: context, query: query, message: message, data: data)
            return true
        }
        if data.hasPrefix("explore:horn:") {
            try await ctrl.onAntlerSale(context: context, query: query, message: message, data: data)
            return true
        }

        return false
    }
}
