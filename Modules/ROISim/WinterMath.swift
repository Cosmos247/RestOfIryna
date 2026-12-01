//
//  WinterMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.12.2026.
//
//  The trader's sled in a drift (`content/spec/spec-winter-forest.md` §3.5):
//  what the carter pays for a hand. The bot's payout and `roi-content spec
//  winter` both ask this, so the table cannot print a pay the game does not.
//  The scaling is a job's silver (`ProgressionMath.questReward`), never a curve
//  of its own.
//

import Foundation
import ROIContent

public enum WinterMath {

    /// The carter's pay at `level` when his purse is not empty: the authored
    /// level-1 silver, grown like a job's.
    public static func sledPay(level: Int, sled: SledTuningDTO,
                               silverPerLevel: Double, xpExponent: Double,
                               pool: VigorPoolDTO) -> Int {
        ProgressionMath.questReward(silver: sled.silver, xp: 0, vigor: 0, level: level,
                                    silverPerLevel: silverPerLevel, xpExponent: xpExponent,
                                    pool: pool).silver
    }

    /// The share of helps the carter pays for: 1 − 1/`emptyPurseOneIn`, or 1
    /// when the purse is never empty (0).
    public static func paidShare(_ sled: SledTuningDTO) -> Double {
        sled.emptyPurseOneIn > 0 ? 1 - 1 / Double(sled.emptyPurseOneIn) : 1
    }

    /// Is this help's purse empty? `roll` is a draw in `0..<emptyPurseOneIn`;
    /// the purse is empty on 0 — one help in `emptyPurseOneIn`.
    public static func purseIsEmpty(roll: Int, sled: SledTuningDTO) -> Bool {
        sled.emptyPurseOneIn > 0 && roll == 0
    }

    /// The chance a walk of `steps` rolls a meeting at least once, when it can
    /// come on every step at `weight` in `total` and once a walk.
    public static func chancePerWalk(weight: Int, total: Int, steps: Int) -> Double {
        guard total > 0, weight > 0, steps > 0 else { return 0 }
        return 1 - pow(1 - Double(weight) / Double(total), Double(steps))
    }
}
