//
//  FortuneDeck.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  How likely each tarot card is for a player of a level (2026-12-27, the
//  owner: «для гравців початківців взагалі не повинна випадати карта Диявол, а
//  для гравців високих рівнів шанс … був дуже маленьким»). Until then every
//  card was one in twenty-two at every level.
//
//  A card weighs 1. Two things in `fortune.json` change that:
//
//  - `minLevel` — below it the card is not in the deck at all (the Devil and
//    Death, from 10);
//  - `fade` — the weight slides in a straight line from 1 at `fromLevel` to
//    `weight` at `toLevel` and stays there (the Chariot and the Hanged Man,
//    which spare Vigor).
//
//  A card's chance is its weight over the whole deck's. What a card kept out by
//  `minLevel` leaves goes to the cards WITHOUT a `fade` alone (the owner, the
//  same day: «Не треба давати Колісниці чи повішеному збільшеного шансу») —
//  shared by all, the two would have come at 10% below level 10 against 9.1%
//  before. So a card that fades is never likelier than one in the whole deck.
//  The free card and the second one are dealt by the same weights
//  (`FortuneService.deal`).
//
//  Here, in pure Foundation, so the draw, the validator and the tests ask one
//  function — the reason `FortuneStage` lives in this module too.
//

import Foundation

/// What decides how likely a card is: the wire's card and the game's alike.
public protocol FortuneOdds {
    var minLevel: Int { get }
    var fade: FortuneFadeDTO? { get }
}

public enum FortuneDeck {

    /// What every card of the deck weighs for a player of `level`, in the deck's
    /// order: its own weight, and for a card without a `fade` its share of what
    /// the cards kept out by `minLevel` left.
    public static func weights(of cards: [some FortuneOdds], atLevel level: Int) -> [Double] {
        let own = cards.map { weight(minLevel: $0.minLevel, fade: $0.fade, atLevel: level) }
        let left = Double(cards.count { level < $0.minLevel })
        let heirs = zip(cards, own).count { $0.fade == nil && $1 > 0 }
        guard left > 0, heirs > 0 else { return own }
        return zip(cards, own).map { $0.fade == nil && $1 > 0 ? $1 + left / Double(heirs) : $1 }
    }

    /// What a card weighs by itself at `level`: 0 is not in the deck.
    public static func weight(minLevel: Int, fade: FortuneFadeDTO?, atLevel level: Int) -> Double {
        guard level >= minLevel else { return 0 }
        guard let fade, level > fade.fromLevel else { return 1 }
        guard level < fade.toLevel else { return fade.weight }
        let gone = Double(level - fade.fromLevel) / Double(fade.toLevel - fade.fromLevel)
        return 1 - (1 - fade.weight) * gone
    }

    /// The card a `roll` in 0..<1 falls on, as an index into `weights`. Nil when
    /// nothing weighs anything, which the validator refuses at every level.
    /// A card of weight 0 is never the answer, whatever the roll.
    public static func index(weights: [Double], roll: Double) -> Int? {
        var left = roll * weights.reduce(0, +)
        for (index, weight) in weights.enumerated() where weight > 0 {
            if left < weight { return index }
            left -= weight
        }
        // Rounding can leave a sliver past the last card.
        return weights.lastIndex { $0 > 0 }
    }

    /// One card's chance, 0…1, for a player of `level`.
    public static func chance(of id: String, in cards: [FortuneCardDTO], atLevel level: Int) -> Double {
        let weights = weights(of: cards, atLevel: level), total = weights.reduce(0, +)
        guard total > 0, let index = cards.firstIndex(where: { $0.id == id }) else { return 0 }
        return weights[index] / total
    }
}

extension FortuneCardDTO: FortuneOdds {
    /// By itself, without its share of what an absent card left.
    public func weight(atLevel level: Int) -> Double {
        FortuneDeck.weight(minLevel: minLevel, fade: fade, atLevel: level)
    }
}
