//
//  CombatController+Cub.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The wolf cub's chase-off (`content/spec/event-christmas-2026.md` §4.6): from
//  the teen stage, once a walk, «🐺 Прожени!» ends a forest fight. The beast
//  runs; there is no kill — no loot, no wear, no job, decree or board counter —
//  and the HP and Vigor already spent stay spent. It pays a share of the kill's
//  XP (`cub.chaseXpShare`, 2026-12-22, the owner), so its use is plain. The
//  player keeps the km (it is the beast that runs). `fight_log` records it as
//  `chased`.
//
//  The fight's keyboard is built synchronously with no database, so whether the
//  cub can chase in the fight standing now is stamped on the walk's row when the
//  fight begins (`ExplorationState.cubChased`: nil — it cannot; false — it can;
//  true — it has, on this walk).
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CombatController {

    /// The chase-off button, for a forest fight on a walk whose cub can chase.
    func cubChaseButton(session: User, state: ExplorationState?, lingo: Lingo) -> TGKeyboardButton? {
        guard let state, state.cubChased == false, !state.isInManor, !Self.isTraining(state),
              session.registrationStep >= User.registrationDoneStep,
              let event = EventCatalog.openCub() else { return nil }
        return TGKeyboardButton(text: "🐺 " + lingo.localize(event.keys.cubChaseButton, locale: session.locale))
    }

    /// Every chase-off label in every locale, for the text router.
    static func cubChaseLabels(lingo: Lingo) -> [String] {
        EventCatalog.all.filter { $0.dto.cub != nil }.flatMap { event in
            SupportedLocale.allCases.map { "🐺 " + lingo.localize(event.keys.cubChaseButton, locale: $0.rawValue) }
        }
    }

    /// When a forest fight begins: may the cub chase in it? Stamps the row and
    /// returns the line it stands with (В16's first line), or nil. The caller
    /// saves the row.
    static func stampCubChase(for user: User, state: ExplorationState, on db: any Database,
                              lingo: Lingo) async -> String? {
        guard state.cubChased != true else { return nil }
        guard !state.isInManor, !isTraining(state), user.registrationStep >= User.registrationDoneStep,
              let (event, _, stage) = await ExplorationController.playersCub(user, on: db), stage.chases else {
            state.cubChased = nil
            return nil
        }
        state.cubChased = false
        return "🐺 " + lingo.localize(event.keys.cubChaseStand(wolf: stage == .wolf), locale: user.locale)
    }

    /// «🐺 Прожени!» — the beast runs and the fight is over.
    func onCubChase(context: Context) async throws -> Bool {
        guard let (state, enemy) = try await loadCombat(context: context) else { return true }
        let player = context.session
        guard state.cubChased == false, !state.isInManor, !Self.isTraining(state),
              player.registrationStep >= User.registrationDoneStep,
              let (event, _, stage) = await ExplorationController.playersCub(player, on: context.db), stage.chases else {
            // Stale (used already, the holiday closed, not a forest fight): the
            // fight's own screen again, without the button.
            if state.cubChased == false { state.cubChased = nil; try await state.save(on: context.db) }
            try await showCombat(context: context, state: state, enemy: enemy, intro: false)
            return true
        }
        let lingo = context.lingo
        let locale = player.locale
        let enemyName = "\(enemy.icon) " + lingo.localize(enemy.nameKey, locale: locale)
        // Before `endCombat`, which clears the tally the row is built from.
        try? await FightLog.record(.chased, state: state, enemy: enemy, user: player, on: context.db)
        let full = User.xpFromKill(enemy, playerLevel: player.level)
        let xp = player.grantXP(event.dto.cub.map { CubMath.chaseXP(ofKill: full, cub: $0) } ?? 0)
        // The walk's XP, named at the door like a kill's.
        state.recordHaul { $0.meet(.chased); $0.gainXP(xp.xpAwarded) }
        state.endCombat()
        state.cubChased = true
        try await state.save(on: context.db)
        try await player.saveAndCache(in: context.db)
        var line = "🐺 " + lingo.localize(event.keys.cubChaseDone(wolf: stage == .wolf), locale: locale,
                                         interpolations: ["enemy": enemyName])
        if xp.xpAwarded > 0 {
            line += "\n📖 " + lingo.localize("combat.victory.xp", locale: locale, interpolations: ["xp": "\(xp.xpAwarded)"])
        }
        try await handBackToExploration(context: context, prefix: line)
        // Its own bubble under the result, as after a kill.
        if xp.levelsGained > 0 {
            try await context.bot.sendMessage(session: player,
                                              text: LevelUpBanner.text(for: player, newLevel: xp.newLevel, growth: xp.growth,
                                                                       lingo: lingo, locale: locale),
                                              parseMode: .html)
        }
        return true
    }
}
