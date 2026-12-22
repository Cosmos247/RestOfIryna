//
//  VigorDisplay.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The Vigor pool on the fight's and the walk's status cards, and the one
//  phrasing of a chance on it (`content/spec/spec-vigor-chance.md`).
//

import Foundation
import Lingo

enum VigorDisplay {

    /// «25/110», with what the action just took when luck decided it: «25/110
    /// (−0)» when a card or a tincture spared it, «21/110 (−4)» when the Devil
    /// doubled it (the owner's form). An action at its plain price adds nothing.
    static func pool(_ user: User) -> String {
        let pool = "\(user.vigor)/\(user.maxVigor)"
        guard let luck = user.vigorLuck else { return pool }
        return pool + " (−\(luck.amount))"
    }

    /// «50% шанс не витратити снагу».
    static func spare(percent: Int, lingo: Lingo, locale: String) -> String {
        lingo.localize("vigor.chance.spare", locale: locale, interpolations: ["percent": "\(percent)"])
    }

    /// «50% шанс витратити вдвічі більше снаги».
    static func double(percent: Int, lingo: Lingo, locale: String) -> String {
        lingo.localize("vigor.chance.double", locale: locale, interpolations: ["percent": "\(percent)"])
    }
}
