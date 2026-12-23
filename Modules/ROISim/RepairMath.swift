//
//  RepairMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  What the Master asks for a repair — the one arithmetic for the question he
//  puts, the silver he takes and the digest's replay.
//
//  Both rates are data (`master.json`): armour pays a share of its price for
//  its whole STARTING durability, a weapon a rate a point. Halved together on
//  2026-12-23 (0.5 → 0.25, 1 → 0.5): on production 14 of the 27 active players
//  at levels 7–9 could not pay for mending all they wore
//  (`content/spec/spec-economy.md` §4).
//

import Foundation

public enum RepairMath {

    /// Armour from `missing` points short back to full.
    ///
    /// The divisor is what the piece STARTED with, never what repairs have left
    /// of its maximum: a point costs the same on a jerkin at 50 and on one worn
    /// down to 30, and only the number of points falls.
    public static func armour(price: Int, fraction: Double, missing: Int, startingDurability: Int) -> Int {
        guard missing > 0 else { return 0 }
        let cost = Double(price) * fraction * Double(missing) / Double(max(1, startingDurability))
        return max(1, Int(cost.rounded()))
    }

    /// A weapon has no price to take a share of, so it pays by the point.
    public static func weapon(missing: Int, perPoint: Double) -> Int {
        guard missing > 0 else { return 0 }
        return max(1, Int((Double(missing) * perPoint).rounded()))
    }
}
