//
//  RationDisplay.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  «🍞 Королівський пайок» on the screens (`content/spec/spec-ration.md`): the
//  Crown feeds a young estate, so its governor spends about half the Vigor.
//  The discount itself is `VigorService.cost`; these are only its words, and
//  each line stands on one screen (`RationKeys`). The numbers are the guide's.
//

import Foundation
import Lingo

enum RationDisplay {

    /// Closes the registration's welcome, under the hazel's line.
    static func welcome(for user: User, lingo: Lingo) -> String? {
        guard VigorService.ration(for: user) != nil else { return nil }
        return line(RationKeys.welcome, lingo: lingo, locale: user.locale)
    }

    /// On the card of the upgrade that ends the ration, and on no other.
    static func last(for user: User, nextTier: Int, lingo: Lingo) -> String? {
        guard let ration = VigorService.ration(for: user), !ration.covers(estateTier: nextTier) else { return nil }
        return line(RationKeys.last, lingo: lingo, locale: user.locale)
    }

    /// The carter's farewell, a message of its own after the tier's banner.
    static func ended(previousTier: Int, newTier: Int, lingo: Lingo, locale: String) -> String? {
        guard let ration = Catalogs.current.tuningVigor.ration,
              ration.covers(estateTier: previousTier), !ration.covers(estateTier: newTier) else { return nil }
        return lingo.localize(RationKeys.ended, locale: locale)
    }

    /// Under anything else that spares Vigor — Міцна настоянка чебрецю, the
    /// Chariot, the Hanged Man: on the ration a step and a blow already cost 1,
    /// and nothing costs less.
    static func noStack(for user: User, lingo: Lingo) -> String? {
        guard VigorService.ration(for: user) != nil else { return nil }
        return line(RationKeys.noStack, lingo: lingo, locale: user.locale)
    }

    /// 🍞 is prepended here — the house rule for a leading emoji.
    private static func line(_ key: String, lingo: Lingo, locale: String) -> String {
        "🍞 " + lingo.localize(key, locale: locale)
    }
}
