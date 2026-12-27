//
//  CombatController.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.04.2026.
//
//  Phase 4.1 interactive PvE combat ("Standoff" duel). Triggered when an
//  active-mode `rollStep` returns `.encounterStarted(enemy)` —
//  ExplorationController stamps the combat fields on the expedition row,
//  flips `routerName = "combat"`, then calls `showCombat`.
//
//  Round flow:
//    Player taps Attack / Defend / Flee → drain vigor for the action,
//    resolve via CombatService.applyAttack (or chipDamage / direct hit for
//    Defend / failed Flee respectively), update enemy HP on the state row
//    and player HP on the User, render narrative + status + same keyboard.
//
//  End conditions:
//    - Enemy HP ≤ 0 → award loot via ExplorationService.awardEncounterDrops,
//      send victory narrative, clear combat fields, hand player back to
//      ExplorationController at the same km (encounter consumed).
//    - Player HP ≤ 0 → ExplorationController.handleDeath (wipe the bag bar
//      worn gear and the bound class weapon, hp = 1, back to estate).
//    - Successful flee → clear combat fields, decrement stepsDeep by 1,
//      hand player back to ExplorationController one room shallower.
//    - Failed flee → enemy lands a forced hit (no dodge, no crit), combat
//      continues. If that forced hit kills the player, treat as defeat.
//
//  Class identity (Phase 4.1) lives entirely in the button labels — the
//  mechanics are identical across classes, but the existing stat differences
//  (warrior tank / archer crit-acc / mage crit) already make the same fight
//  feel different. Class-specific Defend / Flee techniques are deferred to 4.2.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

final class CombatController: TGControllerBase, @unchecked Sendable {
    typealias T = CombatController

    // Locale key prefixes — combined with `<class>` to get the actual key.
    /// Also the deer's «Вбити» icon (`ExplorationController.killIcon`).
    static let attackKeyPrefix     = "combat.button.attack."
    private static let defendKeyPrefix     = "combat.button.defend."
    private static let fleeKeyPrefix       = "combat.button.flee."
    private static let superKeyPrefix      = "combat.button.super."
    private static let specialAtkKeyPrefix = "combat.button.special_atk."
    private static let specialDefKeyPrefix = "combat.button.special_def."

    // MARK: - Class-flavoured emoji prefixes
    //
    // Lingo's `%{var}` parser breaks if the localised string LEADS with an
    // emoji (UTF-16 surrogate pair messes up its index walk), so we keep
    // every interpolated narrative emoji-free and prepend the icon here.

    private static func superEmoji(for cls: CharacterClass) -> String {
        switch cls {
        case .warrior: return "🩸"
        case .archer:  return "🦅"
        case .mage:    return "✨"
        }
    }

    private static func specialAtkHitEmoji(for cls: CharacterClass) -> String {
        switch cls {
        case .warrior: return "🪓"
        case .archer:  return "🎯"
        case .mage:    return "🔥"
        }
    }

    private static func specialDefEmoji(for cls: CharacterClass) -> String {
        switch cls {
        case .warrior: return "🏰"
        case .archer:  return "🌑"
        case .mage:    return "🪞"
        }
    }

    // MARK: - Lifecycle

    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()] = onStart
            // Combat actions are reply-keyboard buttons that REPLACE the main
            // keyboard for the duration of the fight, so we match them by text
            // (per class × locale) just like exploration's [Step]/[Bag] buttons.
            for locale in SupportedLocale.allCases {
                let loc = locale.rawValue
                for cls in CharacterClass.allCases {
                    let c = cls.rawValue
                    router[lingo.localize(Self.attackKeyPrefix     + c, locale: loc)] = onAttack
                    router[lingo.localize(Self.defendKeyPrefix     + c, locale: loc)] = onDefend
                    router[lingo.localize(Self.fleeKeyPrefix       + c, locale: loc)] = onFlee
                    router[lingo.localize(Self.specialAtkKeyPrefix + c, locale: loc)] = onSpecialAttack
                    router[lingo.localize(Self.specialDefKeyPrefix + c, locale: loc)] = onSpecialDefense
                    router[lingo.localize(Self.superKeyPrefix      + c, locale: loc)] = onSuper
                }
                router[lingo.localize("combat.button.techniques",    locale: loc)] = onTechMenu
                router[lingo.localize("combat.tech.back",            locale: loc)] = onTechBack
                router[lingo.localize("combat.button.training_exit", locale: loc)] = onTrainingExit
            }
            // The wolf cub's chase-off (2026-12-03), its label in every locale.
            for label in Self.cubChaseLabels(lingo: lingo) {
                router[label] = onCubChase
            }
            // Legacy fallback: inline combat buttons lingering in chat history
            // from before the reply-keyboard switch still emit callbacks.
            router[.callback_query(data: nil)] = T.onCallbackQuery
            router.unmatched = unmatched
        }
        await processRouterForEachName(router)
    }

    /// `/start` during a fight. In registration it still drops the player back
    /// to the rabid-dog prompt (the registration-bound retry path), because the
    /// tutorial fight is not an expedition and a stuck beginner has nowhere
    /// else to go.
    ///
    /// In a real fight it re-renders the fight instead of ending it. It used to
    /// delete the expedition row — leaving the forest from inside a fight, bag
    /// intact — which since 2026-09-15 would also have been the way to bank a
    /// depth record without walking home: the hatch `ExplorationController`
    /// closed would simply have moved one screen in. A fight is left by
    /// winning, fleeing or dying.
    public func onStart(context: Context) async throws -> Bool {
        if context.session.registrationStep < User.registrationDoneStep {
            if let state = try await ExplorationState.current(for: context.session, on: context.db) {
                try await state.delete(on: context.db)
            }
            try await Registration.handleCombatEnd(context: context, won: false)
            return true
        }
        guard let state = try await ExplorationState.current(for: context.session, on: context.db),
              let enemy = state.combatEnemy(for: context.session) else {
            // No fight to redraw — an out-of-band end. Falling back to the main
            // menu is the honest answer, and no expedition row is left behind.
            try await ExplorationState.end(for: context.session, on: context.db)
            let mainCtrl = Controllers.mainController
            context.session.routerName = mainCtrl.routerName
            try await context.session.saveAndCache(in: context.db)
            try await mainCtrl.showMainMenu(context: context, text: nil)
            return true
        }
        try await showCombat(context: context, state: state, enemy: enemy, intro: false)
        return true
    }

    /// A fight is not left by a command: `/settings` gets the in-combat notice
    /// below, with the fight's keyboard.
    override func openSettings(context: Context) async throws -> Bool { false }

    /// `/menu` gets that notice too: its keyboard is built from the fight's own
    /// row, so a training one keeps «🚪 Вийти» and no flee button that does nothing.
    override func restoreKeyboard(context: Context) async throws {
        try await sendInCombatNotice(context: context)
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }
        // Free-form text (or any input that isn't a combat button / global
        // command) gets the in-combat notice — the combat reply keyboard is
        // already in place to drive the fight.
        try await sendInCombatNotice(context: context)
        return true
    }

    /// Combat owns a reply keyboard that replaces the main one for the fight.
    /// State isn't available here (sync, no db), so this returns the default
    /// (non-training) layout — used by refusals (`currentKeyboard`) and the
    /// configure.swift fallback. The actual round messages build the state-aware keyboard via
    /// `combatReplyKeyboard` so the training-mode Exit button shows correctly.
    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        return combatReplyKeyboard(session: session, state: nil, lingo: lingo)
    }

    /// True if the active combat is a Training Ground session. Detected by
    /// the persisted enemy id; flipped on by EstateController when the
    /// player taps the training plot.
    static func isTraining(_ state: ExplorationState) -> Bool {
        return state.combatEnemyId == CombatService.trainingDummyEnemyId
    }

    /// Enemy DEF the player's swing should subtract. In training mode this
    /// is forced to 0 so the player sees their raw ATK damage with no
    /// reduction; outside training the regular Iron-Bulwark armor-split
    /// debuff still applies.
    static func playerSwingEnemyDEF(_ enemy: Enemy, state: ExplorationState) -> Int {
        if isTraining(state) { return 0 }
        return state.hasEnemyDefDebuff ? 0 : enemy.defense
    }

    /// Main combat reply keyboard: Attack / Defend on the top row, Techniques +
    /// Flee on the bottom. It REPLACES whatever reply keyboard was visible
    /// before combat (exploration's, or none during registration) and is
    /// restored to the prior controller's keyboard on victory / flee / death.
    /// Attack / Defend / Flee are class-flavoured; Techniques is a static
    /// label that opens a sub-keyboard. In training mode the Flee slot is
    /// replaced with an Exit button that leaves cleanly to the Plot list.
    private func combatReplyKeyboardMarkup(session: User, state: ExplorationState?, lingo: Lingo) -> TGReplyKeyboardMarkup {
        let cls = CharacterClass(rawValue: session.characterClass ?? "") ?? .warrior
        let locale = session.locale
        let attack = TGKeyboardButton(text: lingo.localize(Self.attackKeyPrefix + cls.rawValue, locale: locale))
        let defend = TGKeyboardButton(text: lingo.localize(Self.defendKeyPrefix + cls.rawValue, locale: locale))
        let trailing: TGKeyboardButton?
        if let state = state, Self.isTraining(state) {
            trailing = TGKeyboardButton(text: lingo.localize("combat.button.training_exit", locale: locale))
        } else if state?.isInManor == true {
            // A holiday's manor is left by dying (2026-10-29): no class's flee
            // stands on its keyboard. A flee typed anyway is refused in `onFlee`.
            trailing = nil
        } else {
            trailing = TGKeyboardButton(text: lingo.localize(Self.fleeKeyPrefix + cls.rawValue, locale: locale))
        }
        // The wolf cub's chase-off (2026-12-03): a row of its own under the
        // fight's, while the cub can chase in this fight.
        let cubRow: [[TGKeyboardButton]] = cubChaseButton(session: session, state: state, lingo: lingo).map { [[$0]] } ?? []
        // The techniques row only exists once the first kind is unlockable
        // (the lowest `requiredLevel`). Below that the menu behind it has nothing to list but its
        // own "nothing yet" note, so the button is a dead key on the busiest
        // screen in the game. Level, not the learned set: reaching the level is
        // what "unlocked" means on the Training Ground, and the check has to
        // stay synchronous — `generateControllerKB` has no database.
        guard Self.techniquesUnlocked(for: session) else {
            let rows = trailing.map { [[attack, defend], [$0]] } ?? [[attack, defend]]
            return TGReplyKeyboardMarkup(keyboard: rows + cubRow, resizeKeyboard: true)
        }
        let tech = TGKeyboardButton(text: lingo.localize("combat.button.techniques", locale: locale))
        return TGReplyKeyboardMarkup(keyboard: [[attack, defend], [tech] + (trailing.map { [$0] } ?? [])] + cubRow,
                                     resizeKeyboard: true)
    }

    /// True once the player's level reaches the earliest technique gate.
    /// Computed, never a `static let` — it reads `tuning/combat.json` through
    /// the live snapshot, and a stored property would run before it loads.
    private static func techniquesUnlocked(for session: User) -> Bool {
        let firstGate = CombatService.TechniqueKind.allCases
            .map { CombatService.requiredLevel(for: $0) }
            .min() ?? 0
        return session.level >= firstGate
    }

    /// Wrapper for sendMessage callers that want a full TGReplyMarkup.
    /// State threaded through so the training-mode branch can swap Flee for
    /// an Exit button (see `combatReplyKeyboardMarkup`).
    private func combatReplyKeyboard(session: User, state: ExplorationState?, lingo: Lingo) -> TGReplyMarkup {
        return .replyKeyboardMarkup(combatReplyKeyboardMarkup(session: session, state: state, lingo: lingo))
    }

    // MARK: - Public entry

    /// Render the combat screen. `intro=true` for the first message of a
    /// fresh fight (sends the encounter narrative line); `intro=false` for
    /// re-renders that just want to re-display the keyboard + status.
    public func showCombat(context: Context, state: ExplorationState, enemy: Enemy, intro: Bool) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        let enemyHP = state.combatEnemyHP ?? enemy.hp

        var lines: [String] = []
        if intro, let manor = Self.manorIntro(state: state, enemyName: enemyName, lingo: lingo, locale: locale) {
            lines.append(contentsOf: manor)
        } else if intro {
            lines.append("⚔️ " + lingo.localize("combat.encounter.intro", locale: locale, interpolations: [
                "enemy": enemyName
            ]))
        }
        lines.append(renderStatusCard(user: context.session, enemy: enemy, enemyHP: enemyHP, state: state, lingo: lingo, locale: locale))
        let text = lines.joined(separator: "\n\n")

        let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
    }

    // MARK: - Callback dispatch

    /// Legacy fallback for inline combat buttons that linger in chat history
    /// from before the reply-keyboard switch. Combat is now driven by the
    /// reply keyboard, so we just dismiss the spinner and re-present the live
    /// fight (with the reply keyboard) — or route the player out if the fight
    /// already ended.
    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        // The guide is read mid-fight like anywhere else (2026-12-06): what a
        // technique does is a question asked exactly here. Ahead of the redraw
        // below, which answers every other tap with the fight.
        // A developer's gift question (2026-12-19) is answered mid-fight too.
        if query.data?.hasPrefix(HelpScreen.callbackPrefix) == true
            || query.data?.hasPrefix(GiftScreen.callbackPrefix) == true {
            return try await MainController.onCallbackQuery(context: context)
        }
        let ctrl = Controllers.combatController
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        if let state = try await ExplorationState.current(for: context.session, on: context.db),
           state.isInCombat,
           let enemy = state.combatEnemy(for: context.session) {
            // Could be forwarded from another controller's router (e.g. a
            // pre-switch training session still on routerName "estate") — make
            // sure the player is on the combat router so the reply keyboard's
            // buttons actually reach this controller.
            if context.session.routerName != ctrl.routerName {
                context.session.routerName = ctrl.routerName
                try await context.session.saveAndCache(in: context.db)
            }
            try await ctrl.showCombat(context: context, state: state, enemy: enemy, intro: false)
        } else {
            try await ctrl.sendInCombatNotice(context: context)
        }
        return true
    }

    /// Defensive toast for the case where a stale callback (from an older
    /// message whose submenu still showed a now-spent technique button)
    /// fires after the per-fight budget for that technique is exhausted.
    /// Live submenus rebuild from state so the buttons are hidden — this
    /// only catches stale-message taps.
    private func sendNoUsesLeftToast(context: Context) async throws {
        let text = "🚫 " + context.lingo.localize("combat.tech.no_uses_left", locale: context.session.locale)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html)
    }

    /// Phase 5.3e — if the player hasn't learned the given technique kind,
    /// send a notice pointing them at the Training Ground and return `true`
    /// so the caller bails out before executing. Returns `false` when the
    /// technique is learned (caller continues normally). Normally unreachable
    /// from the submenu (unlearned techniques are hidden), but guards against
    /// a free-typed label matching an unlearned technique.
    private func sendLockedToastIfUnlearned(kind: CombatService.TechniqueKind, context: Context) async throws -> Bool {
        if try await LearnedTechnique.has(kind.rawValue, for: context.session, on: context.db) {
            return false
        }
        let required = CombatService.requiredLevel(for: kind)
        // 🔒 prepended in Swift — leading supplementary-plane emoji breaks
        // Lingo's `%{var}` parser (see .memory/localization.md).
        // The building level that teaches it — since 2026-09-27 a technique is
        // bought with the Training Ground, gated by its own player level.
        let rung = TrainingGroundCatalog.level(teaching: kind.rawValue) ?? 1
        let text = "🔒 " + context.lingo.localize("combat.tech.locked", locale: context.session.locale, interpolations: [
            "rung": "\(rung)",
            "level": "\(required)"
        ])
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html)
        return true
    }

    /// Sent in response to anything that isn't a valid combat action while
    /// combat is in progress: pre-combat reply-keyboard taps, stale inline
    /// buttons, free-form text. Just a one-line nudge — the fight's status card
    /// is already above, so duplicating it here would only spam the chat.
    ///
    /// It does carry the combat keyboard, though. Reaching this line at all
    /// means the player tapped something that is not a combat button, and the
    /// likeliest reason is that they still have the PREVIOUS screen's keyboard
    /// in front of them — so the nudge that explains the refusal is also what
    /// puts the right buttons back.
    private func sendInCombatNotice(context: Context) async throws {
        guard let state = try await ExplorationState.current(for: context.session, on: context.db),
              state.isInCombat,
              let enemy = state.combatEnemy(for: context.session) else {
            // Combat state vanished — bail back to exploration entry.
            context.session.routerName = Controllers.explorationController.routerName
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.explorationController.showExploration(context: context)
            return
        }
        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        let text = "⚔️ " + lingo.localize("combat.in_progress", locale: locale, interpolations: ["enemy": enemyName])
        let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
    }

    // MARK: - Action handlers

    private func onAttack(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        let mods = CombatService.stanceModifiers(for: state.combatStance)
        // Training mode is consequence-free: no vigor drain, no enemy counter.
        if !Self.isTraining(state) {
            let spent = VigorService.drain(context.session, action: .combatAttack, multiplier: mods.vigorMultiplier)
            state.tally { $0.vigorSpent += spent }
        }
        try await strikeRound(context: context, state: state, enemy: enemy, source: .attack, leadLines: [])
        return true
    }

    /// One ordinary swing and the enemy's answer: the body of Attack, and since
    /// 2026-09-27 of raising a stance too, whose tap IS this strike. `source`
    /// tells the fight log which of the two it was; `leadLines` go above the
    /// swing (the stance's own line). Vigor is the caller's — Attack pays for
    /// the swing, and the stance's activation already has.
    private func strikeRound(context: Context, state: ExplorationState, enemy: Enemy,
                             source: FightBlowSource, leadLines: [String]) async throws {
        let isTraining = Self.isTraining(state)
        let mods = CombatService.stanceModifiers(for: state.combatStance)

        // Player strikes — stance modifiers folded into ATK / Crit / Acc.
        // Iron Bulwark's "armor split" debuff (if active) zeroes enemy DEF.
        // Training mode forces a clean hit (no miss, no DEF reduction) so
        // the player can read their raw damage off the dummy.
        let player = context.session
        let buffedATK = Int((Double(player.effectiveAttack) * mods.attackMultiplier).rounded())
        let effectiveEnemyDEF = Self.playerSwingEnemyDEF(enemy, state: state)
        var swingMods = CombatService.AttackModifiers()
        if isTraining { swingMods.cannotMiss = true }
        let playerHit = CombatService.applyAttack(
            attackerATK: buffedATK,
            attackerCrit: Int((Double(player.effectiveCrit) * mods.critMultiplier).rounded()),
            attackerAcc: Int((Double(player.effectiveAccuracy) * mods.accuracyMultiplier).rounded()),
            attackerLevel: player.level,
            defenderDEF: effectiveEnemyDEF,
            defenderDodge: enemy.dodge,
            defenderLevel: enemy.level,
            modifiers: swingMods
        )
        let hpBefore = state.combatEnemyHP ?? enemy.hp
        var enemyHP = hpBefore
        let playerLine = renderPlayerHit(playerHit, enemy: enemy, lingo: context.lingo, locale: context.session.locale, enemyHPAfter: { d in
            enemyHP = max(0, enemyHP - d)
            return enemyHP
        })
        let inStance = state.hasActiveStance
        state.tally {
            $0.actions += 1
            $0.dealt(playerHit.damage, removed: hpBefore - enemyHP, by: source, inStance: inStance)
        }

        if enemyHP <= 0 {
            state.tally { $0.killingBlow = source }
            try await finishVictory(context: context, state: state, enemy: enemy, headerLines: leadLines + [playerLine])
            return
        }

        if isTraining {
            // Skip the enemy counter entirely — dummy never strikes back.
            try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: leadLines + [playerLine])
            return
        }

        // Enemy counter — DEF / Dodge get the stance buffs, plus Shadow Veil's
        // lingering dodge buff if active. Every lift composes as a MULTIPLE of
        // the player's own rating and the product rounds once, the way
        // `CombatMath.buffed` rounds each stat once.
        let veilDodge = state.hasPlayerDodgeBuff ? CombatService.SpecialDefense.shadowVeilDodgeMultiplier : 1.0
        let enemyHit = CombatService.applyAttack(
            attackerATK: enemy.attack, attackerCrit: enemy.crit, attackerAcc: enemy.accuracy,
            attackerLevel: enemy.level,
            defenderDEF: Int((Double(player.effectiveDefense) * mods.defenseMultiplier).rounded()),
            defenderDodge: Int((Double(player.effectiveDodge) * mods.dodgeMultiplier * veilDodge).rounded()),
            defenderLevel: player.level
        )
        let enemyLine = renderEnemyHit(enemyHit, enemy: enemy, lingo: context.lingo, locale: context.session.locale)
        switch enemyHit {
        case .miss: break
        case .hit(let d), .crit(let d): player.hp = max(0, player.hp - d)
        }

        try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP,
                              lines: leadLines + [playerLine, enemyLine])
    }

    private func onDefend(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        let isTraining = Self.isTraining(state)

        let mods = CombatService.stanceModifiers(for: state.combatStance)
        if !isTraining {
            let spent = VigorService.drain(context.session, action: .combatDefend, multiplier: mods.vigorMultiplier)
            state.tally { $0.vigorSpent += spent }
        }

        // Per-class basic Defend (2026-05-15; the owner's numbers 2026-10-27):
        //   • Warrior — chip 40% × ATK + 2× DEF for the round (the canonical
        //     parry: tags the enemy with the shield, eats most of the swing).
        //   • Archer  — chip 45% × ATK (knife flick while melting into cover)
        //               + dodge ×2 for the round; DEF stays single since the
        //               fantasy is evasion, not armor.
        //   • Mage    — chip 30% × ATK (the barrier sparks back; since
        //               2026-10-13 — it struck nothing before); enemy attack
        //               rolls normally through single DEF + dodge, then the
        //               landed damage is multiplied by 0.7 (30% off) before
        //               being applied to HP.
        // Iron Bulwark's armor-split debuff (if active) is consumed by chip;
        // training mode forces enemy DEF to 0 for a clean chip number.
        let player = context.session
        let cls = CharacterClass(rawValue: player.characterClass ?? "") ?? .warrior
        let buffedATK = Int((Double(player.effectiveAttack) * mods.attackMultiplier).rounded())
        let effectiveEnemyDEF = Self.playerSwingEnemyDEF(enemy, state: state)

        let chip: Int
        switch cls {
        case .warrior:
            chip = CombatService.chipDamage(attackerATK: buffedATK, defenderDEF: effectiveEnemyDEF, defenderLevel: enemy.level)
        case .archer:
            chip = CombatService.chipDamage(attackerATK: buffedATK, defenderDEF: effectiveEnemyDEF, defenderLevel: enemy.level, extraMultiplier: CombatService.Defend.archerChipMultiplier)
        case .mage:
            chip = CombatService.chipDamage(attackerATK: buffedATK, defenderDEF: effectiveEnemyDEF, defenderLevel: enemy.level, extraMultiplier: CombatService.Defend.mageChipMultiplier)
        }
        let hpBefore = state.combatEnemyHP ?? enemy.hp
        let enemyHP = max(0, hpBefore - chip)
        let inStance = state.hasActiveStance
        state.tally {
            $0.actions += 1
            $0.dealt(chip, removed: hpBefore - enemyHP, by: .defend, inStance: inStance)
            if enemyHP <= 0 { $0.killingBlow = .defend }
        }
        // Every class's Defend strikes now, so the line is chosen by class, not
        // by whether a chip landed: the barrier's spark is not «Ви тримаєте
        // удар», and it never deals 0 (`chipDamage` floors at 1).
        let lineInterpolations = [
            "enemy": "\(enemy.icon) " + context.lingo.localize(enemy.nameKey, locale: context.session.locale),
            "damage": "\(chip)"
        ]
        // The archer's has been its own since 2026-10-23, when the button became
        // «💨 Ухилитися»: a dodge is not «Ви тримаєте удар».
        let playerLine: String
        switch cls {
        case .warrior:
            playerLine = "🛡 " + context.lingo.localize("combat.defend.absorbed", locale: context.session.locale,
                                                       interpolations: lineInterpolations)
        case .archer:
            playerLine = "💨 " + context.lingo.localize("combat.defend.dodge", locale: context.session.locale,
                                                       interpolations: lineInterpolations)
        case .mage:
            playerLine = "🌀 " + context.lingo.localize("combat.defend.barrier", locale: context.session.locale,
                                                       interpolations: lineInterpolations)
        }

        if enemyHP <= 0 {
            try await finishVictory(context: context, state: state, enemy: enemy, headerLines: [playerLine])
            return true
        }

        if isTraining {
            try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: [playerLine])
            return true
        }

        // Enemy strikes back. Per-class mitigation:
        //   • Warrior: defender DEF is doubled this round (existing behavior).
        //   • Archer:  defender DEF stays normal, but dodge is multiplied.
        //   • Mage:    defender DEF + dodge stay normal; final landed damage
        //              is multiplied by `Defend.mageBarrierDamageFraction`
        //              after the applyAttack roll.
        let veilDodge = state.hasPlayerDodgeBuff ? CombatService.SpecialDefense.shadowVeilDodgeMultiplier : 1.0
        let defenderDEF: Int
        let defendDodgeMultiplier: Double
        switch cls {
        case .warrior:
            defenderDEF = Int((Double(player.effectiveDefense) * mods.defenseMultiplier).rounded()) * 2
            defendDodgeMultiplier = 1.0
        case .archer:
            defenderDEF = Int((Double(player.effectiveDefense) * mods.defenseMultiplier).rounded())
            defendDodgeMultiplier = CombatService.Defend.archerDodgeMultiplier
        case .mage:
            defenderDEF = Int((Double(player.effectiveDefense) * mods.defenseMultiplier).rounded())
            defendDodgeMultiplier = 1.0
        }
        let enemyHit = CombatService.applyAttack(
            attackerATK: enemy.attack, attackerCrit: enemy.crit, attackerAcc: enemy.accuracy,
            attackerLevel: enemy.level,
            defenderDEF: defenderDEF,
            defenderDodge: Int((Double(player.effectiveDodge) * mods.dodgeMultiplier
                                * veilDodge * defendDodgeMultiplier).rounded()),
            defenderLevel: player.level
        )
        let mitigatedHit: AttackOutcome
        if cls == .mage {
            switch enemyHit {
            case .miss:
                mitigatedHit = .miss
            case .hit(let d):
                mitigatedHit = .hit(damage: max(1, Int((Double(d) * CombatService.Defend.mageBarrierDamageFraction).rounded())))
            case .crit(let d):
                mitigatedHit = .crit(damage: max(1, Int((Double(d) * CombatService.Defend.mageBarrierDamageFraction).rounded())))
            }
        } else {
            mitigatedHit = enemyHit
        }
        let enemyLine = renderEnemyHit(mitigatedHit, enemy: enemy, lingo: context.lingo, locale: context.session.locale)
        switch mitigatedHit {
        case .miss: break
        case .hit(let d), .crit(let d): player.hp = max(0, player.hp - d)
        }

        try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: [playerLine, enemyLine])
        return true
    }

    private func onFlee(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        // Defensive — Flee button is replaced by Back in training mode, so
        // a stale callback is the only way this fires. Bail without effect.
        if Self.isTraining(state) {
            return true
        }
        if state.isInManor, let event = state.manorEventId.flatMap(EventCatalog.find) {
            let line = "🔙 " + context.lingo.localize(event.keys.noWayBack, locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: line, parseMode: .html)
            try await showCombat(context: context, state: state, enemy: enemy, intro: false)
            return true
        }

        let player = context.session
        let cls = CharacterClass(rawValue: player.characterClass ?? "") ?? .warrior
        let mods = CombatService.stanceModifiers(for: state.combatStance)
        // Per-class extra vigor (mage teleport tax) on top, scaled by the same
        // stance multiplier so Arcane Resonance still pays the toll — ONE spend,
        // because one tap is one roll of the card's or the tincture's chance.
        let spent = VigorService.drain(player, base: VigorService.cost(of: .combatFlee) + CombatService.fleeVigorExtra(forClass: cls),
                                       multiplier: mods.vigorMultiplier)
        state.tally {
            $0.actions += 1
            $0.vigorSpent += spent
        }

        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)

        // Read off the ROW, not counted here: the ceiling belongs to the fight,
        // and a player who taps Flee, trades two rounds and taps again is still
        // in the same one. `beginCombat` sets it to 0 and `endCombat` clears it,
        // so a fresh encounter always starts the count over.
        let priorFailures = state.combatFleeFails ?? 0
        if CombatService.fleeSucceeds(forClass: cls, priorFailures: priorFailures) {
            var line = "💨 " + lingo.localize("combat.flee.success", locale: locale, interpolations: [
                "enemy": enemyName
            ])

            if context.session.registrationStep < User.registrationDoneStep {
                // Registration: fleeing the rabid dog is a soft retry — same as
                // defeat. The state row is deleted by handleCombatEnd's caller
                // path (we wipe it here directly to keep the invariant clean).
                try await state.delete(on: context.db)
                try await player.saveAndCache(in: context.db)
                try await context.bot.sendMessage(session: context.session, text: line, parseMode: .html)
                try await Registration.handleCombatEnd(context: context, won: false)
                return true
            }

            // Before `endCombat`, which clears the tally the row is built from.
            try? await FightLog.record(.flee, state: state, enemy: enemy, user: player, on: context.db)

            // Phase 6.5: a flee wears the kit more than a win, less than a death.
            let brokeOnFlee = try await GearConditionService.wear(.flee, for: player, on: context.db)
            for broken in Self.brokenGearLines(brokeOnFlee, lingo: lingo, locale: locale) {
                line += "\n\(broken)"
            }

            // Step out of the encounter: clear combat fields, walk back one km.
            // Through `moveTo` like every other depth change — it only lowers
            // here, so the run's high-water mark is untouched, but a rule with
            // one exception is a rule nobody checks.
            state.endCombat()
            state.recordHaul { $0.meet(.fled) }
            state.moveTo(km: max(0, state.stepsDeep - 1))
            try await state.save(on: context.db)
            try await player.saveAndCache(in: context.db)

            try await handBackToExploration(context: context, prefix: line)
            // A flee back onto km 1 must not skip the cub's guaranteed find (§4.1).
            try? await ExplorationController.offerCubAfterFlee(context: context, state: state)
            // Nor a flee back onto the Compass's km its stash (2026-12-17, `spec-compass.md` §3.4).
            try? await ExplorationController.offerStashAfterFlee(context: context, state: state)
            return true
        }

        // Failed — enemy lands a forced hit "in the back", combat continues.
        // The player's own armor is halved: turning to run means dropping your
        // guard, so DEF only counts at 50%. The stance DEF buff still applies.
        //
        // Routed through `applyAttack` since Phase 8C. This was the LAST
        // `max(1, ATK − DEF)` left in the game — Phase 5C replaced subtraction
        // with absorption everywhere else, and absorption made DEF values large
        // (a level-40 warrior carries 217 where the old model expected ~30), so
        // even half of it exceeded every enemy's attack. The "forced
        // full-damage hit" was dealing literally 1 HP to every class at every
        // level, which made a failed escape free.
        //
        // `cannotMiss` gives the guaranteed hit the spec asks for (dodge is
        // bypassed with it, so Shadow Veil cannot save a failed flee), and the
        // crit RATING is passed as 0 rather than the enemy's — "no crit roll"
        // is part of the same spec, and zeroing the rating is how you say that
        // to a curve rather than to a branch.
        let halvedDEF = player.effectiveDefense / 2
        let buffedDEF = Int((Double(halvedDEF) * mods.defenseMultiplier).rounded())
        var fleeMods = CombatService.AttackModifiers()
        fleeMods.cannotMiss = true
        let backstab = CombatService.applyAttack(
            attackerATK: enemy.attack, attackerCrit: 0, attackerAcc: enemy.accuracy,
            attackerLevel: enemy.level,
            defenderDEF: buffedDEF, defenderDodge: 0, defenderLevel: player.level,
            modifiers: fleeMods
        )
        let damage = max(1, backstab.damage)
        player.hp = max(0, player.hp - damage)

        // Bumped before `finishRound`, which is what persists the row — and
        // which may hand straight off to `handleCombatDeath`. A counter written
        // after the save is a counter the fatal attempt never records.
        state.combatFleeFails = priorFailures + 1

        let line = "❌ " + lingo.localize("combat.flee.fail", locale: locale, interpolations: [
            "enemy": enemyName,
            "damage": "\(damage)"
        ])

        let enemyHP = state.combatEnemyHP ?? enemy.hp
        try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: [line])
        return true
    }

    /// Open the Techniques sub-keyboard. Reply keyboards can't be edited in
    /// place, so this sends a fresh message carrying the technique buttons —
    /// only the ones the player can use RIGHT NOW (learned AND with uses left).
    /// Unlearned / spent techniques are hidden. Remaining uses are shown in the
    /// message body (the buttons stay static-labelled so text routing matches).
    /// When nothing is available, the main combat keyboard is re-sent with a
    /// short note instead of an empty submenu.
    private func onTechMenu(context: Context) async throws -> Bool {
        guard let state = try await ExplorationState.current(for: context.session, on: context.db),
              state.isInCombat else {
            try await sendInCombatNotice(context: context)
            return true
        }
        let learned = try await LearnedTechnique.allIds(for: context.session, on: context.db)
        let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        let locale = context.session.locale
        let lingo = context.lingo

        var techRow: [TGKeyboardButton] = []
        var bodyLines: [String] = []
        if learned.contains(CombatService.TechniqueKind.specialAtk.rawValue), let uses = state.combatSpecialAtkUses, uses > 0 {
            let label = lingo.localize(Self.specialAtkKeyPrefix + cls.rawValue, locale: locale)
            techRow.append(TGKeyboardButton(text: label))
            bodyLines.append("\(label) × \(uses)")
        }
        if learned.contains(CombatService.TechniqueKind.specialDef.rawValue), let uses = state.combatSpecialDefUses, uses > 0 {
            let label = lingo.localize(Self.specialDefKeyPrefix + cls.rawValue, locale: locale)
            techRow.append(TGKeyboardButton(text: label))
            bodyLines.append("\(label) × \(uses)")
        }
        var superRow: [TGKeyboardButton] = []
        if learned.contains(CombatService.TechniqueKind.super.rawValue), let uses = state.combatSuperUses, uses > 0 {
            let label = lingo.localize(Self.superKeyPrefix + cls.rawValue, locale: locale)
            superRow.append(TGKeyboardButton(text: label))
            bodyLines.append("\(label) × \(uses)")
        }

        if techRow.isEmpty && superRow.isEmpty {
            // Nothing usable — keep the main keyboard, explain why.
            let text = lingo.localize("combat.tech.none_available", locale: locale)
            let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
            return true
        }

        var rows: [[TGKeyboardButton]] = []
        if !techRow.isEmpty { rows.append(techRow) }
        if !superRow.isEmpty { rows.append(superRow) }
        rows.append([TGKeyboardButton(text: lingo.localize("combat.tech.back", locale: locale))])
        let markup = TGReplyKeyboardMarkup(keyboard: rows, resizeKeyboard: true)

        let text = ([lingo.localize("combat.tech.prompt", locale: locale)] + bodyLines).joined(separator: "\n")
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: .replyKeyboardMarkup(markup))
        return true
    }

    /// Close the Techniques sub-keyboard — re-send the combat status card with
    /// the main combat reply keyboard (state read live so the trailing button
    /// is Flee, or Exit in training mode).
    private func onTechBack(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        let lingo = context.lingo
        let locale = context.session.locale
        let status = renderStatusCard(user: context.session, enemy: enemy, enemyHP: state.combatEnemyHP ?? enemy.hp, state: state, lingo: lingo, locale: locale)
        let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: status, parseMode: .html, replyMarkup: markup)
        return true
    }

    /// Phase 5.1: clean exit from a Training Ground session. Wipes the
    /// ExplorationState row that was holding the dummy fight, restores the
    /// estate routerName + main reply keyboard (combat replaced it while
    /// sparring), and re-renders the Training Ground's screen. No HP / vigor / inventory changes — training is
    /// consequence-free.
    private func onTrainingExit(context: Context) async throws -> Bool {
        if let state = try await ExplorationState.current(for: context.session, on: context.db) {
            try await state.delete(on: context.db)
        }
        let estate = Controllers.estateController
        context.session.routerName = estate.routerName
        try await context.session.saveAndCache(in: context.db)

        let lingo = context.lingo
        let locale = context.session.locale
        let prefix = "🥋 " + lingo.localize("estate.plot.alert.training_exited", locale: locale)
        // Back to the Training Ground's own screen — the fight started there
        // since the ground became a room of the house (2026-09-27).
        let learned = try await LearnedTechnique.allIds(for: context.session, on: context.db)
        let body = estate.renderTrainingGround(session: context.session, learned: learned, lingo: lingo, locale: locale)
        let upgradeReady = ReadyChecks.training(context.session, held: try await ReadyChecks.held(for: context.session, on: context.db))
        let markup = estate.trainingGroundKeyboard(session: context.session, upgradeReady: upgradeReady, lingo: lingo, locale: locale)
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(markup))
        // The ground's screen carries inline markup, so the combat reply keyboard
        // would otherwise linger — restore the main keyboard on the banner.
        let mainKB = estate.generateControllerKB(session: context.session, lingo: lingo)
        await estate.postStatusBanner(prefix, context: context, replyMarkup: mainKB)
        return true
    }

    /// Phase 4.2.3 class Special Defense — Iron Bulwark (warrior) / Shadow
    /// Veil (archer) / Mirror Ward (mage). All three skip the regular enemy
    /// counter (full block / dodge / reflect) and all three strike back: the
    /// bulwark's counter, the veil's knife and the ward's reflection. The veil
    /// used to strike nothing and the ward nothing on a miss, so the Vigor went
    /// on a round with no blow in it — both closed on 2026-09-27. Iron Bulwark
    /// and Shadow Veil also apply a 1-round persistent effect that the next
    /// player action will consume (armor-split DEF debuff / lingering dodge buff).
    private func onSpecialDefense(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        if try await sendLockedToastIfUnlearned(kind: .specialDef, context: context) { return true }
        guard state.hasSpecialDefUse else {
            try await sendNoUsesLeftToast(context: context)
            return true
        }
        state.consumeSpecialDef()
        let isTraining = Self.isTraining(state)

        let player = context.session
        let cls = CharacterClass(rawValue: player.characterClass ?? "") ?? .warrior
        let stanceMods = CombatService.stanceModifiers(for: state.combatStance)

        // Vigor drain — base special-defense cost × stance vigor multiplier, then
        // the spend's luck. Skipped in training mode.
        if !isTraining {
            let baseVigor = CombatService.specialDefenseVigor(forClass: cls)
            let spent = VigorService.drain(player, base: baseVigor, multiplier: stanceMods.vigorMultiplier)
            state.tally { $0.vigorSpent += spent }
        }

        let lingo = context.lingo
        let locale = player.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)

        let hpBefore = state.combatEnemyHP ?? enemy.hp
        var enemyHP = hpBefore
        let struck: Int

        switch cls {
        case .warrior:
            // Iron Bulwark: 100% block + heavier chip damage to enemy + apply
            // 1-round armor-split debuff for the follow-up swing. Training
            // mode zeroes the dummy's DEF for a clean chip-damage readout.
            let buffedATK = Int((Double(player.effectiveAttack) * stanceMods.attackMultiplier).rounded())
            let bulwarkEnemyDEF = Self.playerSwingEnemyDEF(enemy, state: state)
            let chip = CombatService.chipDamage(attackerATK: buffedATK, defenderDEF: bulwarkEnemyDEF, defenderLevel: enemy.level)
            // The basic chipDamage is the parry's 40% of base — Iron Bulwark
            // scales it up to 50% (defendChipFraction = 0.4, ironBulwarkChipFraction = 0.5).
            struck = max(1, Int((Double(chip) * (CombatService.SpecialDefense.ironBulwarkChipFraction / CombatService.defendChipFraction)).rounded()))
            // Apply armor-split for the next swing (after the tick).
            state.applyEnemyDefDebuff(rounds: CombatService.SpecialDefense.effectPersistRounds + 1)

        case .archer:
            // Shadow Veil: full dodge this round (no enemy counter), a knife on
            // the way out, then a lingering dodge buff for the next round. The
            // knife was the plain Defend's own chip («💨 Ухилитися») until
            // 2026-10-27, when that chip went 15% → 45%: the owner held the veil
            // at 15% until the techniques are reworked, so it reads its own
            // number now.
            let buffedATK = Int((Double(player.effectiveAttack) * stanceMods.attackMultiplier).rounded())
            let veilEnemyDEF = Self.playerSwingEnemyDEF(enemy, state: state)
            struck = CombatService.chipDamage(attackerATK: buffedATK, defenderDEF: veilEnemyDEF,
                                              defenderLevel: enemy.level,
                                              fraction: CombatService.SpecialDefense.shadowVeilChipFraction)
            state.applyPlayerDodgeBuff(rounds: CombatService.SpecialDefense.effectPersistRounds + 1)

        case .mage:
            // Mirror Ward: the would-be enemy hit cannot miss the ward, and a
            // fraction of it goes back. Player takes 0.
            var wardMods = CombatService.AttackModifiers()
            wardMods.cannotMiss = true
            let wouldBeHit = CombatService.applyAttack(
                attackerATK: enemy.attack, attackerCrit: enemy.crit, attackerAcc: enemy.accuracy,
                attackerLevel: enemy.level,
                defenderDEF: Int((Double(player.effectiveDefense) * stanceMods.defenseMultiplier).rounded()),
                defenderDodge: 0,
                defenderLevel: player.level,
                modifiers: wardMods
            )
            struck = max(1, Int((Double(wouldBeHit.damage) * CombatService.SpecialDefense.mirrorWardReflectFraction).rounded()))
        }
        enemyHP = max(0, enemyHP - struck)
        // One template shape for all three: the enemy's name is the subject
        // after a dash, the only place a nominative-only name can stand.
        let activateLine = "\(Self.specialDefEmoji(for: cls)) " + lingo.localize("combat.special_def.\(cls.rawValue).activate", locale: locale, interpolations: [
            "enemy": enemyName,
            "damage": "\(struck)"
        ])
        let inStance = state.hasActiveStance
        state.tally {
            $0.actions += 1
            $0.specialDefUses += 1
            $0.dealt(struck, removed: hpBefore - enemyHP, by: .specialDef, inStance: inStance)
            if enemyHP <= 0 { $0.killingBlow = .specialDef }
        }

        if enemyHP <= 0 {
            try await finishVictory(context: context, state: state, enemy: enemy, headerLines: [activateLine])
            return true
        }

        // The "rounds" we set above is +1 to compensate for the immediate
        // tick in finishRound. After tick: warrior debuff = 1, archer buff = 1.
        // Next round consumes them; the round after that they're at 0.
        try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: [activateLine])
        return true
    }

    /// Phase 4.2.2 class Special Attack — Cleave (warrior) / Vital Shot
    /// (archer) / Soulfire (mage). Resolves a full round (player swing +
    /// enemy counter), composing per-class `AttackModifiers` with the active
    /// stance's `StanceModifiers` so e.g. Bloodlust's +ATK still feeds
    /// Cleave's armor-piercing damage. Vital Shot zeroes the player's dodge
    /// for the counter — long aim leaves them open.
    private func onSpecialAttack(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        if try await sendLockedToastIfUnlearned(kind: .specialAtk, context: context) { return true }
        guard state.hasSpecialAtkUse else {
            try await sendNoUsesLeftToast(context: context)
            return true
        }
        state.consumeSpecialAtk()
        let isTraining = Self.isTraining(state)

        let player = context.session
        let cls = CharacterClass(rawValue: player.characterClass ?? "") ?? .warrior
        let stanceMods = CombatService.stanceModifiers(for: state.combatStance)

        // Vigor drain — base special-attack cost × stance vigor multiplier, then
        // the spend's luck. Skipped in training mode (consequence-free practice).
        if !isTraining {
            let baseVigor = CombatService.specialAttackVigor(forClass: cls)
            let spent = VigorService.drain(player, base: baseVigor, multiplier: stanceMods.vigorMultiplier)
            state.tally { $0.vigorSpent += spent }
        }

        // Player swing — stance buffs + special-attack modifiers compose.
        // Iron Bulwark's armor-split debuff (if active) zeroes enemy DEF here too.
        // Training mode also forces cannotMiss so even Cleave's −10 hit
        // penalty never produces a miss against the dummy.
        let buffedATK = Int((Double(player.effectiveAttack) * stanceMods.attackMultiplier).rounded())
        var swingMods = CombatService.specialAttackModifiers(forClass: cls)
        if isTraining {
            swingMods.cannotMiss = true
            swingMods.hitChanceModifier = 0  // override Cleave's penalty
        }
        // Phase 5D — the effect lands BEFORE the swing, so armour break also
        // sunders for this blow. Applying it afterwards would make the first
        // hit of an armour-breaking technique the one hit armour still stops.
        let effect = CombatService.specialAttackEffect(forClass: cls)
        switch effect {
        case .armourBreak(let rounds):
            state.applyEnemyDefDebuff(rounds: rounds)
        case .guaranteedCrit:
            break   // carried entirely by `swingMods`
        case .burn(let rounds, let fractionOfAttack):
            // Frozen from the ATK behind THIS cast: a stance expiring mid-burn
            // must not retroactively weaken a fire already lit.
            let perTick = max(1, Int((Double(buffedATK) * fractionOfAttack).rounded()))
            state.applyEnemyBurn(rounds: rounds, damage: perTick)
        }
        let sunderedEnemyDEF = Self.playerSwingEnemyDEF(enemy, state: state)
        let playerHit = CombatService.applyAttack(
            attackerATK: buffedATK,
            attackerCrit: Int((Double(player.effectiveCrit) * stanceMods.critMultiplier).rounded()),
            attackerAcc: Int((Double(player.effectiveAccuracy) * stanceMods.accuracyMultiplier).rounded()),
            attackerLevel: player.level,
            defenderDEF: sunderedEnemyDEF,
            defenderDodge: enemy.dodge,
            defenderLevel: enemy.level,
            modifiers: swingMods
        )

        let lingo = context.lingo
        let locale = player.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        let keyPrefix = "combat.special_atk.\(cls.rawValue)"

        let hpBefore = state.combatEnemyHP ?? enemy.hp
        var enemyHP = hpBefore
        let playerLine: String
        switch playerHit {
        case .miss:
            playerLine = "💨 " + lingo.localize("\(keyPrefix).miss", locale: locale, interpolations: ["enemy": enemyName])
        case .hit(let d):
            enemyHP = max(0, enemyHP - d)
            playerLine = "\(Self.specialAtkHitEmoji(for: cls)) " + lingo.localize("\(keyPrefix).hit", locale: locale, interpolations: ["enemy": enemyName, "damage": "\(d)"])
        case .crit(let d):
            enemyHP = max(0, enemyHP - d)
            playerLine = "💥 " + lingo.localize("\(keyPrefix).crit", locale: locale, interpolations: ["enemy": enemyName, "damage": "\(d)"])
        }

        let openingLines = [playerLine]
        let inStance = state.hasActiveStance
        state.tally {
            $0.actions += 1
            $0.specialAtkUses += 1
            $0.dealt(playerHit.damage, removed: hpBefore - enemyHP, by: .specialAtk, inStance: inStance)
            if enemyHP <= 0 { $0.killingBlow = .specialAtk }
        }

        if enemyHP <= 0 {
            try await finishVictory(context: context, state: state, enemy: enemy, headerLines: openingLines)
            return true
        }

        if isTraining {
            try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: openingLines)
            return true
        }

        // Enemy counter — Vital Shot's "long aim" zeroes player dodge.
        // Shadow Veil lingering buff still applies (even Vital Shot benefits
        // from it as a base; the long-aim penalty still wins to 0 if active).
        let veilDodge = state.hasPlayerDodgeBuff ? CombatService.SpecialDefense.shadowVeilDodgeMultiplier : 1.0
        let dodgeForCounter = CombatService.specialAttackZeroesDodge(forClass: cls)
            ? 0
            : Int((Double(player.effectiveDodge) * stanceMods.dodgeMultiplier * veilDodge).rounded())
        let enemyHit = CombatService.applyAttack(
            attackerATK: enemy.attack, attackerCrit: enemy.crit, attackerAcc: enemy.accuracy,
            attackerLevel: enemy.level,
            defenderDEF: Int((Double(player.effectiveDefense) * stanceMods.defenseMultiplier).rounded()),
            defenderDodge: dodgeForCounter,
            defenderLevel: player.level
        )
        let enemyLine = renderEnemyHit(enemyHit, enemy: enemy, lingo: lingo, locale: locale)
        switch enemyHit {
        case .miss: break
        case .hit(let d), .crit(let d): player.hp = max(0, player.hp - d)
        }

        try await finishRound(context: context, state: state, enemy: enemy, enemyHP: enemyHP, lines: [playerLine, enemyLine])
        return true
    }

    /// Phase 4.2 Super-technique activation: drains the activation vigor,
    /// stamps the stance fields and strikes — the tap IS the round's attack,
    /// swung with the stance already up, and the enemy answers as it does to
    /// any attack. Until 2026-09-27 it was a free action that charged Vigor and
    /// hit nothing, which is what the owner asked to fix. The stance's count
    /// starts on this strike, so it still powers exactly three actions.
    /// Tapping Super while a stance is already active is a no-op + toast.
    private func onSuper(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        if try await sendLockedToastIfUnlearned(kind: .super, context: context) { return true }
        guard state.hasSuperUse else {
            try await sendNoUsesLeftToast(context: context)
            return true
        }
        let lingo = context.lingo
        let locale = context.session.locale

        if state.hasActiveStance {
            let text = "🌀 " + lingo.localize("combat.super.already_active", locale: locale)
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html)
            return true
        }

        state.consumeSuper()

        let player = context.session
        let cls = CharacterClass(rawValue: player.characterClass ?? "") ?? .warrior
        let stanceId = CombatService.stanceId(forClass: cls)
        // The activation pays for the strike below as well — it is one tap.
        // Skipped in training mode (consequence-free practice).
        if !Self.isTraining(state) {
            let spent = VigorService.drain(player, base: CombatService.stanceActivationVigor(for: stanceId))
            state.tally { $0.vigorSpent += spent }
        }
        state.tally { $0.stanceUses += 1 }
        state.beginStance(stanceId, rounds: CombatService.stanceDurationRounds)

        // No numbers in the line: the owner's call on 2026-09-27 — the player
        // does not need the stance decoded, and the rounds left are on the
        // status card anyway.
        let activate = "\(Self.superEmoji(for: cls)) " + lingo.localize("combat.super.\(cls.rawValue).activate", locale: locale)
        try await strikeRound(context: context, state: state, enemy: enemy, source: .stance, leadLines: [activate])
        return true
    }

    // MARK: - Round helpers

    /// Persist round results, tick the active stance + defense effects (if
    /// any), check for player death, render the round screen. Stance ticks
    /// happen AFTER the round resolves with the buff still active — so a
    /// 3-round stance powers exactly 3 actions, with the expire narrative
    /// emitted on the 3rd round's tick. Defense effects (Iron Bulwark armor
    /// split, Shadow Veil dodge) tick the same way: the action that
    /// triggered them is the activation round; the next action consumes
    /// them; the action after that finds them gone.
    private func finishRound(context: Context, state: ExplorationState, enemy: Enemy, enemyHP: Int, lines: [String]) async throws {
        state.combatEnemyHP = enemyHP
        // Bump the per-fight round counter BEFORE rendering so the very
        // first action ends up showing "Раунд 1" in the status card. Reads
        // defensively from nil for pre-AddCombatRound fights mid-flight.
        state.combatRound = (state.combatRound ?? 0) + 1

        var allLines = lines
        let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior

        // Burn ticks HERE rather than inside the technique that lit it, because
        // every action funnels through this point: a fire that only advanced
        // when the mage cast again would not be a damage-over-time effect at
        // all. Absorption is not consulted — that is the whole reason the
        // technique was rebuilt around it.
        let burnDamage = state.tickEnemyBurn()
        var remainingEnemyHP = enemyHP
        if burnDamage > 0 {
            remainingEnemyHP = max(0, remainingEnemyHP - burnDamage)
            state.combatEnemyHP = remainingEnemyHP
            let inStance = state.hasActiveStance
            state.tally {
                $0.dealt(burnDamage, removed: enemyHP - remainingEnemyHP, by: .burn, inStance: inStance)
                if remainingEnemyHP <= 0 { $0.killingBlow = .burn }
            }
            let enemyName = "\(enemy.icon) " + context.lingo.localize(enemy.nameKey, locale: context.session.locale)
            allLines.append("🔥 " + context.lingo.localize("combat.burn.tick", locale: context.session.locale,
                                                           interpolations: ["enemy": enemyName,
                                                                            "damage": "\(burnDamage)"]))
            if remainingEnemyHP <= 0 {
                // The enemy's blow came before the fire and may have taken the
                // last HP: the fire still wins, and the player walks on with 1
                // (2026-12-08). Before the victory, which logs and saves the HP.
                context.session.hp = CombatService.hpAfterBurnKill(context.session.hp)
                try await finishVictory(context: context, state: state, enemy: enemy, headerLines: allLines)
                return
            }
        }

        if state.tickStance() {
            allLines.append("\(Self.superEmoji(for: cls)) " + context.lingo.localize("combat.super.\(cls.rawValue).expire", locale: context.session.locale))
        }
        state.tickDefenseEffects()

        try await state.save(on: context.db)
        try await context.session.saveAndCache(in: context.db)

        // The round's own lines go with the death: they hold the blow that
        // killed. Dropping them here meant the screen before read ❤️ 45/150 and
        // the next one «Ви полягли», with nothing in between (2026-09-27).
        if context.session.hp <= 0 {
            try await handleCombatDeath(context: context, state: state, enemy: enemy,
                                        roundLines: allLines, enemyHP: remainingEnemyHP)
            return
        }

        let lingo = context.lingo
        let locale = context.session.locale
        // After the burn: the card used to draw the HP from before the tick,
        // so on a burn round it contradicted the line right above it.
        let status = renderStatusCard(user: context.session, enemy: enemy, enemyHP: remainingEnemyHP, state: state, lingo: lingo, locale: locale)
        let text = (allLines + [status]).joined(separator: "\n\n")
        let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
    }

    /// Award loot, send the victory message, clear combat fields, hand the
    /// player back to ExplorationController at the same km. The encounter
    /// has been "consumed" — the room's visit count is still recorded so
    /// re-entry uses the visit-decay tier. During registration the same
    /// flow is used but the row is deleted (no expedition follows) and we
    /// hand off to `Registration.handleCombatEnd`. In training mode the
    /// dummy auto-revives instead — see `reviveTrainingDummy`.
    private func finishVictory(context: Context, state: ExplorationState, enemy: Enemy, headerLines: [String]) async throws {
        if Self.isTraining(state) {
            try await reviveTrainingDummy(context: context, state: state, enemy: enemy, headerLines: headerLines)
            return
        }
        if let event = state.manorEventId.flatMap(EventCatalog.find),
           let ref = EventCreatureRef(enemyId: enemy.id) {
            try await finishManorVictory(context: context, state: state, enemy: enemy, event: event,
                                         creatureId: ref.creatureId, headerLines: headerLines)
            return
        }
        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)

        let drops = try await ExplorationService.awardEncounterDrops(for: context.session, enemy: enemy, on: context.db)
        // What went in the bag joins the walk's haul, named at the manor door.
        // Saved with `endCombat` below; the registration dog's row is deleted.
        state.recordHaul { haul in
            haul.meet(.won)
            for drop in drops { haul.take(drop.itemId, quantity: drop.taken) }
        }

        var parts = headerLines
        parts.append("🏆 " + lingo.localize("combat.victory", locale: locale, interpolations: [
            "enemy": enemyName
        ]))
        for drop in drops {
            let label = itemLabelWithIcon(drop.itemId, lingo: lingo, locale: locale)
            parts.append(ExplorationController.lootLine(label: label, found: drop.quantity, taken: drop.taken,
                                                        lingo: lingo, locale: locale))
        }
        let prefix = parts.joined(separator: "\n")

        if context.session.registrationStep < User.registrationDoneStep {
            // Registration tutorial fight (rabid dog) — delete the row entirely
            // (it's not a real expedition), send the result, then bounce to
            // estate naming. No XP grant: the tutorial fight is narrative-only.
            try await state.delete(on: context.db)
            try await context.session.saveAndCache(in: context.db)
            try await context.bot.sendMessage(session: context.session, text: prefix, parseMode: .html)
            try await Registration.handleCombatEnd(context: context, won: true)
            return
        }

        // Written before the XP below, so the row carries the level the fight
        // was fought at rather than the one it paid out.
        try? await FightLog.record(.win, state: state, enemy: enemy, user: context.session, on: context.db)

        // Phase 6.5: equipped armor takes a small durability hit on a win.
        let brokeOnWin = try await GearConditionService.wear(.victory, for: context.session, on: context.db)

        // Phase 9.2: feeds the Master's "Випробування клинка" job. Training
        // dummies never reach here (finishVictory bails at the top), so every
        // tick is a real beast. Best-effort — a quest write must not break the
        // victory flow.
        try? await QuestService.record(.beastKill, for: context.session, on: context.db)
        try? await KingService.record(.beastKill, for: context.session, on: context.db)
        try? await GuildTaskService.record(.hunt, for: context.session, on: context.db)

        // Phase 5.3a: grant XP from the kill, append level-up + estate-up
        // banners to the victory message. Training dummies have xpReward = 0
        // so they're naturally a no-op (and never reach this branch anyway —
        // training bails at the top of finishVictory).
        let xpResult = context.session.grantXP(
            User.xpFromKill(enemy, playerLevel: context.session.level))
        // The walk's XP, named at the door and on the death screen (2026-12-17).
        state.recordHaul { $0.gainXP(xpResult.xpAwarded) }
        // Monsters drop no coin (Phase 8C). Every silver faucet in the game is
        // now a player-facing system with a sink attached — quests, the trader,
        // the tavern, the market, the arena — which is what a corpse full of
        // coin quietly worked against.
        var withXP = parts
        // A piece reaching 0 is a cliff, not a slope — armour stops
        // contributing entirely and a weapon halves — so it is said in the
        // fight's own message rather than left for the player to notice on the
        // equipment sheet three fights later.
        withXP.append(contentsOf: Self.brokenGearLines(brokeOnWin, lingo: lingo, locale: locale))
        if xpResult.xpAwarded > 0 {
            withXP.append("📖 " + lingo.localize("combat.victory.xp", locale: locale, interpolations: [
                "xp": "\(xpResult.xpAwarded)"
            ]))
        }
        let finalPrefix = withXP.joined(separator: "\n")

        state.endCombat()
        try await state.save(on: context.db)
        try await context.session.saveAndCache(in: context.db)

        try await handBackToExploration(context: context, prefix: finalPrefix)

        // The level-up gets its own bubble, sent last so it sits under the
        // kill report and the status card rather than inside them.
        if xpResult.levelsGained > 0 {
            try await context.bot.sendMessage(
                session: context.session,
                text: LevelUpBanner.text(for: context.session, newLevel: xpResult.newLevel,
                                         growth: xpResult.growth, lingo: lingo, locale: locale),
                parseMode: .html
            )
        }
    }

    /// A kill in a holiday's manor (2026-10-29): the forest's win — the log, the
    /// wear, the jobs' and the decrees' beast, the XP — with blood in place of
    /// loot, and the manor's screen in place of the forest's. The blood goes
    /// into the flask (`EventBlood`) before the screen that names it.
    private func finishManorVictory(context: Context, state: ExplorationState, enemy: Enemy, event: GameEvent,
                                    creatureId: String, headerLines: [String]) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)

        try? await FightLog.record(.win, state: state, enemy: enemy, user: context.session, on: context.db)
        let broke = try await GearConditionService.wear(.victory, for: context.session, on: context.db)
        try? await QuestService.record(.beastKill, for: context.session, on: context.db)
        try? await KingService.record(.beastKill, for: context.session, on: context.db)
        try? await GuildTaskService.record(.hunt, for: context.session, on: context.db)
        let xpResult = context.session.grantXP(User.xpFromKill(enemy, playerLevel: context.session.level))
        state.recordHaul { $0.meet(.won); $0.gainXP(xpResult.xpAwarded) }

        var parts = headerLines
        if event.isOver(at: Date()) {
            // A fight that outlasted the close pays no blood: the gate shut at
            // the hour the finale names, and its podium must stay the last word.
            // The win itself stands; `showManor` walks the player out under it.
            parts.append("🏆 " + lingo.localize("combat.victory", locale: locale, interpolations: ["enemy": enemyName]))
        } else {
            let poured = try await ManorService.pourKill(context.session, state: state, event: event,
                                                         creatureId: creatureId, on: context.db)
            // 🩸 rides inside the value: Lingo drops a placeholder that follows a
            // multi-unit emoji in the template.
            parts.append("🏆 " + lingo.localize(event.keys.kill(creatureId), locale: locale, interpolations: [
                "enemy": enemyName,
                "blood": "🩸 +\(poured.blood)"
            ]))
        }
        parts.append(contentsOf: Self.brokenGearLines(broke, lingo: lingo, locale: locale))
        if xpResult.xpAwarded > 0 {
            parts.append("📖 " + lingo.localize("combat.victory.xp", locale: locale, interpolations: [
                "xp": "\(xpResult.xpAwarded)"
            ]))
        }

        state.endCombat()
        try await state.save(on: context.db)
        let exploration = Controllers.explorationController
        context.session.routerName = exploration.routerName
        try await context.session.saveAndCache(in: context.db)
        try await exploration.showManor(context: context, state: state, lead: parts.joined(separator: "\n"))

        if xpResult.levelsGained > 0 {
            try await context.bot.sendMessage(
                session: context.session,
                text: LevelUpBanner.text(for: context.session, newLevel: xpResult.newLevel,
                                         growth: xpResult.growth, lingo: lingo, locale: locale),
                parseMode: .html
            )
        }
    }

    /// A manor fight's first lines (2026-10-29): the room's line when this step
    /// entered a new room past the first (whose line the gate already said),
    /// then the creature's own entrance in that room. Nil outside a manor.
    static func manorIntro(state: ExplorationState, enemyName: String, lingo: Lingo, locale: String) -> [String]? {
        guard let event = state.manorEventId.flatMap(EventCatalog.find),
              let ref = state.combatEnemyId.flatMap(EventCreatureRef.init(enemyId:)),
              let depth = state.manorDepth,
              let room = event.dto.room(forDepth: depth) else { return nil }
        var lines: [String] = []
        if depth == room.fromDepth, depth > 1 {
            lines.append(lingo.localize(event.keys.room(room.id), locale: locale))
        }
        lines.append("⚔️ " + lingo.localize(event.keys.encounter(ref.creatureId, room: room.id), locale: locale,
                                            interpolations: ["enemy": enemyName]))
        return lines
    }

    /// Training Ground branch of `finishVictory`. Resets the dummy's HP to
    /// full and re-renders the combat screen with a "dummy restored" notice
    /// — the player keeps training without any "victory" UX (no loot, no
    /// hand-off back to exploration). Per-fight technique budget is NOT
    /// reset here; the player has to tap Back and re-enter to refresh it.
    private func reviveTrainingDummy(context: Context, state: ExplorationState, enemy: Enemy, headerLines: [String]) async throws {
        state.combatEnemyHP = enemy.hp
        try await state.save(on: context.db)
        try await context.session.saveAndCache(in: context.db)

        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        var lines = headerLines
        lines.append("🥋 " + lingo.localize("combat.training.dummy_revived", locale: locale, interpolations: [
            "enemy": enemyName
        ]))
        lines.append(renderStatusCard(user: context.session, enemy: enemy, enemyHP: enemy.hp, state: state, lingo: lingo, locale: locale))
        let text = lines.joined(separator: "\n\n")
        let markup = combatReplyKeyboard(session: context.session, state: state, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
    }

    /// Defeat handler — shares the inventory wipe + HP reset with
    /// ExplorationController.handleDeath. During registration the player
    /// instead gets a soft retry (full HP, re-show the rabid-dog prompt) since
    /// dying mid-tutorial would otherwise leave them at HP=1 and unable to
    /// finish the fight.
    ///
    /// `roundLines` are the last round as it would have printed — the player's
    /// action, the blow that killed, a burn tick — and `enemyHP` is what the
    /// enemy had left, so the death screen says how close the fight was.
    private func handleCombatDeath(context: Context, state: ExplorationState, enemy: Enemy,
                                   roundLines: [String], enemyHP: Int) async throws {
        if context.session.registrationStep < User.registrationDoneStep {
            try await state.delete(on: context.db)
            try await Registration.handleCombatEnd(context: context, won: false)
            return
        }

        // Before the death wipe below, which resets HP and ends the expedition
        // the tally lives on.
        try? await FightLog.record(.death, state: state, enemy: enemy, user: context.session, on: context.db)

        // The report under the death reads the walk off its row, so the lost
        // fight is on the row before `handleDeath` ends it.
        state.recordHaul { $0.meet(.lost) }
        try await state.save(on: context.db)

        // Phase 6.5: a defeat wears equipped armor the hardest of the three
        // ends. Equipped gear survives the death wipe, only its durability drops.
        let brokeOnLoss = try await GearConditionService.wear(.defeat, for: context.session, on: context.db)

        let lingo = context.lingo
        let locale = context.session.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        // ❤️ rides inside the value: it is two UTF-16 units, and Lingo drops a
        // placeholder that follows one in the template.
        let defeat = "⚔️ " + lingo.localize("combat.defeat", locale: locale, interpolations: ["enemy": enemyName])
            + " " + lingo.localize("combat.defeat.enemy_left", locale: locale, interpolations: [
                "hp": "❤️ \(enemyHP)/\(enemy.hp)"
            ])
        let cause = roundLines + [defeat] + Self.brokenGearLines(brokeOnLoss, lingo: lingo, locale: locale)
        try await ExplorationController.handleDeath(context: context, causeNarrative: cause.joined(separator: "\n"),
                                                    manor: ManorDeath(state: state))
    }

    /// "🛡 Кольчуга лісника зламалась" — one line per piece that reached zero
    /// durability in the fight just resolved. Empty when nothing broke, so the
    /// caller can append it unconditionally.
    fileprivate static func brokenGearLines(_ pieces: [GearConditionService.BrokenPiece], lingo: Lingo, locale: String) -> [String] {
        return pieces.compactMap { piece in
            guard let item = ItemCatalog.find(piece.itemId) else { return nil }
            let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: piece.tier), locale: locale)
            return "⚠️ " + ItemDisplay.localize("gear.broken.notice", agreeingWith: item,
                                                lingo: lingo, locale: locale,
                                                interpolations: ["item": name])
        }
    }

    /// After victory or successful flee: switch routerName back to
    /// ExplorationController and re-render the active expedition view so
    /// the player sees `[Step fwd] [Step back] / [Bag]` again.
    func handBackToExploration(context: Context, prefix: String) async throws {
        let exploration = Controllers.explorationController
        context.session.routerName = exploration.routerName
        try await context.session.saveAndCache(in: context.db)

        // Send the combat result line first with the exploration keyboard
        // restored, then a status card so the player knows their km.
        let lingo = context.lingo
        let locale = context.session.locale
        guard let state = try await ExplorationState.current(for: context.session, on: context.db) else {
            // Expedition row evaporated — drop to main with just the prefix.
            try await Controllers.mainController.showMainMenu(context: context, text: prefix)
            return
        }
        if state.isInManor {
            try await exploration.showManor(context: context, state: state, lead: prefix)
            return
        }

        // The walk's own card — one implementation since 2026-11-13, when its
        // copy here still printed a Latin «km» on the Ukrainian screen.
        let status = exploration.renderStatusCard(user: context.session, state: state, lingo: lingo, locale: locale)
        let text = "\(prefix)\n\n\(status)"
        let markup = exploration.generateControllerKB(session: context.session, lingo: lingo)
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: markup)
        try await exploration.offerManorIfDue(context: context, state: state)
    }

    // MARK: - Loaders

    /// Look up the live combat state and resolve the enemy at the estate's
    /// strength (`ExplorationState.combatEnemy(for:)` — every combat tap reads
    /// the creature through it). If the state is missing or stale (combat
    /// fields cleared, enemy id no longer in catalog) we bail back to the
    /// exploration entry view.
    func loadCombat(context: Context) async throws -> (ExplorationState, Enemy)? {
        guard let state = try await ExplorationState.current(for: context.session, on: context.db),
              state.isInCombat,
              let enemy = state.combatEnemy(for: context.session) else {
            // Stale: combat already ended but the router still points here.
            // Tell the player and recover a usable keyboard by routing back to
            // the exploration entry.
            let text = context.lingo.localize("combat.ended", locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html)
            context.session.routerName = Controllers.explorationController.routerName
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.explorationController.showExploration(context: context)
            return nil
        }
        return (state, enemy)
    }

    // MARK: - Rendering

    private func renderStatusCard(user: User, enemy: Enemy, enemyHP: Int, state: ExplorationState, lingo: Lingo, locale: String) -> String {
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        // The player's line is named the way the creature's is — icon, name,
        // dash — with the class icon and «Ви» (2026-10-09, the owner's pick).
        // Unnamed, «❤️ 8/95» under «🐍 Гадюка — ❤️ 52/55» read as the viper's
        // second line, and a public-test player asked for the two to be told
        // apart. The arena labels the viewer «Ви» the same way.
        let cls = CharacterClass(rawValue: user.characterClass ?? "") ?? .warrior
        let you = "\(cls.icon()) " + lingo.localize("combat.you", locale: locale)
        let starving = VigorService.isStarving(user)
            ? " · " + lingo.localize("vigor.starving", locale: locale)
            : ""
        var lines: [String] = []
        // Round counter is shown once the player has taken at least one
        // action — the encounter intro screen (round 0) stays clean. 🌀
        // prepended here in Swift since Lingo's `%{var}` parser breaks on a
        // leading supplementary-plane emoji in the template.
        if let round = state.combatRound, round > 0 {
            lines.append("🌀 " + lingo.localize("combat.round", locale: locale, interpolations: ["n": "\(round)"]))
        }
        lines.append(contentsOf: [
            "\(enemyName) — ❤️ \(enemyHP)/\(enemy.hp)",
            "\(you) — ❤️ \(user.hp)/\(user.effectiveMaxHp)  🍖 \(VigorDisplay.pool(user))\(starving)"
        ])
        if let rounds = state.combatStanceRoundsLeft, state.combatStance != nil, rounds > 0 {
            let label = lingo.localize(Self.superKeyPrefix + cls.rawValue, locale: locale)
            lines.append("\(label) — \(rounds)")
        }
        if let rounds = state.combatEnemyDefDebuff, rounds > 0 {
            lines.append("🛡 " + lingo.localize("combat.effect.armor_split", count: rounds, locale: locale,
                                                interpolations: ["rounds": "\(rounds)"]))
        }
        if let rounds = state.combatPlayerDodgeBuff, rounds > 0 {
            // The multiplier is interpolated rather than written into the copy:
            // `shadowVeilDodgeMultiplier` is a tuning value that `/reload` can
            // change under a running bot, and a sentence that says "doubled"
            // would quietly start lying. `%g` drops the trailing zero, so ×2.0
            // reads "×2" and ×1.5 reads "×1.5".
            let veil = CombatService.SpecialDefense.shadowVeilDodgeMultiplier
            // Named as the button names it, «Тінь лісу» (2026-12-05, the owner's
            // pick: it read «Серпанок тіні» here alone).
            lines.append("🌑 " + lingo.localize("combat.effect.shadow_veil", count: rounds, locale: locale, interpolations: [
                "rounds": "\(rounds)",
                "multiplier": String(format: "%g", veil)
            ]))
        }
        return lines.joined(separator: "\n")
    }

    /// Convert a player AttackOutcome into a localized round line. The closure
    /// hands the caller the new enemy HP after damage so the caller can check
    /// for victory.
    private func renderPlayerHit(_ outcome: AttackOutcome, enemy: Enemy, lingo: Lingo, locale: String, enemyHPAfter: (Int) -> Int) -> String {
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        switch outcome {
        case .miss:
            _ = enemyHPAfter(0)
            return "💨 " + lingo.localize("combat.you.miss", locale: locale, interpolations: ["enemy": enemyName])
        case .hit(let d):
            _ = enemyHPAfter(d)
            return "⚔️ " + lingo.localize("combat.you.hit", locale: locale, interpolations: [
                "enemy": enemyName,
                "damage": "\(d)"
            ])
        case .crit(let d):
            _ = enemyHPAfter(d)
            return "💥 " + lingo.localize("combat.you.crit", locale: locale, interpolations: [
                "enemy": enemyName,
                "damage": "\(d)"
            ])
        }
    }

    private func renderEnemyHit(_ outcome: AttackOutcome, enemy: Enemy, lingo: Lingo, locale: String) -> String {
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        switch outcome {
        case .miss:
            return "💨 " + lingo.localize("combat.enemy.miss", locale: locale, interpolations: ["enemy": enemyName])
        case .hit(let d):
            return "🩸 " + lingo.localize("combat.enemy.hit", locale: locale, interpolations: [
                "enemy": enemyName,
                "damage": "\(d)"
            ])
        case .crit(let d):
            return "💥 " + lingo.localize("combat.enemy.crit", locale: locale, interpolations: [
                "enemy": enemyName,
                "damage": "\(d)"
            ])
        }
    }

    private func itemLabelWithIcon(_ itemId: String, lingo: Lingo, locale: String) -> String {
        guard let item = ItemCatalog.find(itemId) else { return itemId }
        let name = lingo.localize(item.nameKey, locale: locale)
        if let icon = item.icon {
            return "\(icon) \(name)"
        }
        return name
    }
}
