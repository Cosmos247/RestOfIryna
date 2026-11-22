//
//  QuestWarning.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.11.2026.
//
//  "This feeds a job you took" — one `⚠️` line per taken delivery job waiting
//  for an item, for every screen that is about to take that item away.
//
//  Lifted out of `CapitalController` on 2026-11-01, when the bag's item card
//  started to throw items away and to eat several at once: a sale into a job
//  and a discard of the job's berries are the same loss, so they are phrased
//  by one function rather than two. The trader and the market append the lines
//  to their prompts; the bag prints them on the card, before the tap, because
//  its many-portion button acts without a question of its own, and in both
//  discard questions. Since 2026-11-22 the fortune teller's tincture card and
//  every recipe card of the estate (the smelt, the ingot, the kitchen's dishes)
//  print them too, under their ingredient lines.
//
//  Advisory: a failed read prints nothing rather than blocking the screen.
//  The count is what the bag holds (`QuestService.acceptedDeliveries`), so it
//  can read past the target — the same number the trader has always shown.
//

import Fluent
import Foundation
import Lingo

enum QuestWarning {

    /// The warning lines for `itemId`, each starting with `⚠️`. Empty when no
    /// taken job waits for the item.
    static func lines(itemId: String, for user: User, on db: any Database,
                      lingo: Lingo, locale: String) async -> [String] {
        let jobs = (try? await QuestService.acceptedDeliveries(of: itemId, for: user, on: db)) ?? []
        return jobs.map { line(for: $0, lingo: lingo, locale: locale) }
    }

    /// The warning lines for every item a recipe would take, each job once:
    /// one job can wait for several of the inputs (the fortune teller's herbs
    /// take any of four plants, and Міцна настоянка brews with two of them).
    /// The fortune teller's cauldron and every recipe card of the estate print
    /// these (2026-11-22, the owner's picks): each eats what a taken job waits
    /// for — her plants and trophies, the ore, the iron, the boards, meat, nuts
    /// and berries — and none asked before.
    /// A job is told apart by its id, never by its rendered line: two jobs whose
    /// title and count happened to match would otherwise print as one.
    static func lines(itemIds: [String], for user: User, on db: any Database,
                      lingo: Lingo, locale: String) async -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for itemId in itemIds {
            let jobs = (try? await QuestService.acceptedDeliveries(of: itemId, for: user, on: db)) ?? []
            for job in jobs where seen.insert(job.def.id).inserted {
                out.append(line(for: job, lingo: lingo, locale: locale))
            }
        }
        return out
    }

    private static func line(for job: (def: QuestDef, done: Int, target: Int),
                             lingo: Lingo, locale: String) -> String {
        "⚠️ " + lingo.localize("capital.trader.bulkN.quest_warning", locale: locale, interpolations: [
            "job": lingo.localize(job.def.titleKey, locale: locale),
            "done": "\(job.done)",
            "target": "\(job.target)"
        ])
    }
}
