//
//  WalkReport.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  «🏃 Звіт розвідки» — the active walk's report, in the 🏕 expedition's shape (the
//  players' ask, the owner's two samples of 2026-12-23): the depth, HP and Vigor
//  before and after, the XP and the silver, the events, hunger, what was eaten,
//  and what came home. At the manor door it stands under the arrival line; on the
//  death screen under what the forest took, without HP (always 1) and, unless
//  Сонна настоянка kept the bag, without «Принесено».
//
//  Everything is read off the walk's haul (`ExpeditionHaul`), and every line the
//  two reports share is `PassiveExpeditionService`'s, so they cannot phrase one
//  thing two ways. A holiday's manor keeps its own death screen.
//

import Foundation
import Lingo

enum WalkReport {

    enum Ending {
        case home(hp: Int)
        case death(warded: Bool)
    }

    /// Nil — the caller prints its older lines — for a player who turned round at
    /// the gate, and for a walk begun before its events were counted.
    static func text(for state: ExplorationState, ending: Ending, vigor: Int, lingo: Lingo, locale: String) -> String? {
        guard state.maxDepthKm >= 1, let haul = state.haul, let start = haul.start else { return nil }
        func line(_ key: String, _ values: [String: Any] = [:]) -> String {
            lingo.localize("exploration.passive.report.\(key)", locale: locale, interpolations: values)
        }
        var lines = [lingo.localize("exploration.walk.report.title", locale: locale), "",
                     line("depth", ["km": "\(state.maxDepthKm)"])]
        if case .home(let hp) = ending { lines.append(line("hp", ["before": "\(start.hp)", "after": "\(hp)"])) }
        lines.append(line("vigor", ["before": "\(start.vigor)", "after": "\(vigor)"]))

        // 📖 rides outside the templates: Lingo drops a `%{var}` after it.
        var earned: [String] = []
        if haul.xp > 0 {
            if case .death = ending {
                earned.append("📖 " + lingo.localize("exploration.death.xp", locale: locale, interpolations: ["xp": "\(haul.xp)"]))
            } else {
                earned.append("📖 " + line("xp", ["xp": "\(haul.xp)"]))
            }
        }
        if haul.silver > 0 {
            earned.append(PassiveExpeditionService.silverFoundLine(haul.silver, lingo: lingo, locale: locale))
        }
        if !earned.isEmpty { lines += [""] + earned }

        lines += PassiveExpeditionService.eventLines(haul.events, lingo: lingo, locale: locale)
        lines += PassiveExpeditionService.hungerLines(steps: haul.starvationSteps, hpLost: haul.starvationHpLost,
                                                      lingo: lingo, locale: locale)
        lines += PassiveExpeditionService.eatenLines(haul.eaten, lingo: lingo, locale: locale)

        // The list comes last: «📦 Викласти на склад» writes its result under it.
        if case .death(warded: false) = ending { return lines.joined(separator: "\n") }
        lines += ["", line("loot_header")]
        lines += haul.brought.isEmpty ? [line("no_loot")] : haul.brought.map {
            PassiveExpeditionService.broughtRow(itemId: $0.itemId, quantity: $0.quantity, lingo: lingo, locale: locale)
        }
        return lines.joined(separator: "\n")
    }
}
