//
//  VigorMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  What one action takes from the pool (`content/spec/spec-vigor-chance.md`,
//  the owner's, 2026-12-22). A tarot card and Міцна настоянка чебрецю do not
//  lower the price any more: each is a CHANCE that the action takes nothing,
//  and the Devil a chance that it takes twice as much.
//
//  Until then they were multipliers on a price of 1–5, and rounding ate them: a
//  Defend at 1 never got cheaper, a flee at 3 lost a third instead of a half,
//  and a second saver on top of the first moved nothing, because no action
//  costs less than 1. A chance keeps the average exact at any price and any
//  number of them multiply.
//

import Foundation

public enum VigorMath {

    public enum Luck: Sendable, Equatable {
        case plain, spared, doubled
    }

    public struct Charge: Equatable, Sendable {
        public let amount: Int
        public let luck: Luck

        public init(amount: Int, luck: Luck) {
            self.amount = amount
            self.luck = luck
        }
    }

    /// A card's `vigorDrainMultiplier` is the AVERAGE it costs: ×0.5 is a 50%
    /// chance to spend nothing, ×1.5 a 50% chance to spend twice.
    public static func spareChance(multiplier: Double) -> Int {
        multiplier < 1 ? Int(((1 - multiplier) * 100).rounded()) : 0
    }

    public static func doubleChance(multiplier: Double) -> Int {
        multiplier > 1 ? Swift.min(100, Int(((multiplier - 1) * 100).rounded())) : 0
    }

    /// One action at `price`. The savers are asked first, each on its own roll;
    /// only an action none of them spared can be doubled.
    public static func charge<G: RandomNumberGenerator>(price: Int, spare: [Int], double: Int,
                                                        using rng: inout G) -> Charge {
        guard price > 0 else { return Charge(amount: 0, luck: .plain) }
        for percent in spare where percent > 0 {
            if Int.random(in: 0..<100, using: &rng) < percent { return Charge(amount: 0, luck: .spared) }
        }
        if double > 0, Int.random(in: 0..<100, using: &rng) < double {
            return Charge(amount: price * 2, luck: .doubled)
        }
        return Charge(amount: price, luck: .plain)
    }

    /// What `charge` takes on average — the number the design is argued in.
    public static func average(price: Int, spare: [Int], double: Int) -> Double {
        let paid = spare.reduce(1.0) { $0 * Double(100 - $1) / 100 }
        return Double(price) * paid * (1 + Double(double) / 100)
    }

    /// A price to plan many actions by: the average with the Devil in it and
    /// the savers left out, rounded up.
    public static func plannedCost(price: Int, double: Int) -> Int {
        Int(average(price: price, spare: [], double: double).rounded(.up))
    }
}
