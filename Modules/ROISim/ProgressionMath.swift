//
//  ProgressionMath.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 30.08.2026.
//
//  The XP curve, the level-gap scalers, the proportional stat line and the
//  vigor pool — as pure functions over `tuning/progression.json`.
//
//  Moved out of `User` in Phase 8 for the same reason the combat model moved
//  out of `CombatService`: measuring the pace to level 40 must not require a
//  Fluent row. `User` keeps its API and delegates, so there is still exactly
//  one implementation of each curve.
//

import Foundation
import ROIContent

public enum ProgressionMath {

    /// Level-1 stat line for a class, grown proportionally to `level`.
    ///
    /// Stats are a FUNCTION of level, not an accumulated pile of per-level
    /// bonuses: `base × (1 + rate × (L − 1))`. That is what lets a rating keep
    /// pace with its own diminishing-returns denominator — under the old flat
    /// +1/level a warrior's dodge percentage fell from 5.3% to 1.4% across a
    /// lifetime while the rating on the profile screen rose.
    ///
    /// Being a pure function of (class, level) also means a level-up cannot
    /// drift: it recomputes rather than accumulating, so a missed or
    /// double-applied grant self-heals on the next one.
    public static func baseStats(start: ClassStartDTO, growth: StatGrowthDTO, level: Int)
    -> (maxHp: Int, attack: Int, defense: Int, crit: Int, dodge: Int, accuracy: Int) {
        let steps = Double(Swift.max(0, level - 1))
        let hpScale = 1 + growth.hpPerLevel * steps
        let atkScale = 1 + growth.attackPerLevel * steps
        let ratingScale = 1 + growth.ratingPerLevel * steps
        return (
            maxHp:    Swift.max(1, Int((Double(start.hp) * hpScale).rounded())),
            attack:   Swift.max(0, Int((Double(start.attack) * atkScale).rounded())),
            defense:  Swift.max(0, Int((Double(start.defense) * ratingScale).rounded())),
            crit:     Swift.max(0, Int((Double(start.crit) * ratingScale).rounded())),
            dodge:    Swift.max(0, Int((Double(start.dodge) * ratingScale).rounded())),
            accuracy: Swift.max(0, Int((Double(start.accuracy) * ratingScale).rounded()))
        )
    }

    /// What a daily job actually pays a player of `level`, from the reward the
    /// content authors at level 1.
    ///
    /// Each of the three currencies grows on a curve of its own, which is what
    /// stops a reward from rotting the way a flat number does:
    ///   • **XP** grows as `L^xpExponent` (`economy.questRewards.xpExponent`). A
    ///     flat 80 XP was two thirds of a level at 1 and 0.04% of one at 20 —
    ///     the same reward, 1,800× the value. Until 2026-11-14 it rode `mobXP`'s
    ///     exponent (1.55), a job worth the same number of kills at every level;
    ///     since then a slower 1.25, level 1 unchanged, the high levels cut.
    ///   • **Vigor** rides the pool it refills (100 + 5L), so a portion stays
    ///     the same share of the bar it tops up.
    ///   • **Silver** grows linearly, and slowly: prices climb over a lifetime
    ///     but nothing like the XP curve, and quests are already the game's
    ///     largest silver faucet.
    public static func questReward(
        silver: Int, xp: Int, vigor: Int,
        level: Int,
        silverPerLevel: Double,
        xpExponent: Double,
        pool: VigorPoolDTO
    ) -> (silver: Int, xp: Int, vigor: Int) {
        let steps = Double(Swift.max(0, level - 1))
        let scaledSilver = Double(silver) * (1 + silverPerLevel * steps)
        let scaledXP = Double(xp) * pow(Double(Swift.max(1, level)), xpExponent)
        let poolNow = Double(maxVigor(at: level, pool: pool))
        let poolAtOne = Double(Swift.max(1, maxVigor(at: 1, pool: pool)))
        let scaledVigor = Double(vigor) * poolNow / poolAtOne
        return (
            silver: Int(scaledSilver.rounded()),
            xp: Int(scaledXP.rounded()),
            vigor: Int(scaledVigor.rounded())
        )
    }

    /// XP required to advance from `nextLevel - 1` → `nextLevel`:
    /// `max(round(c · L^e · late), floor · L)` where L is the level being left
    /// and `late` is the late levels' markup (`XPLateDTO`), 1 without one.
    ///
    /// Returns `Int.max` past `maxLevel` so callers can treat "no more XP
    /// needed" uniformly.
    public static func xpRequiredToReach(_ nextLevel: Int, curve: XPCurveDTO, maxLevel: Int) -> Int {
        guard nextLevel >= 2, nextLevel <= maxLevel else { return Int.max }
        let from = Double(nextLevel - 1)
        let late = curve.late?.multiplier(leaving: nextLevel - 1) ?? 1
        let power = (curve.coefficient * pow(from, curve.exponent) * late).rounded()
        return Swift.max(Int(power), curve.floorPerLevel * (nextLevel - 1))
    }

    /// Total XP from level 1 to `level`. The pace check's denominator — and
    /// the reason the curve is worth stating twice: a per-level cost that reads
    /// fine can still integrate to a number of months nobody will play.
    public static func totalXP(toReach level: Int, curve: XPCurveDTO, maxLevel: Int) -> Int {
        guard level >= 2 else { return 0 }
        var total = 0
        for step in 2...Swift.min(level, maxLevel) {
            let cost = xpRequiredToReach(step, curve: curve, maxLevel: maxLevel)
            guard cost != Int.max else { break }
            total += cost
        }
        return total
    }

    /// XP multiplier for killing a monster this far below your level.
    ///
    /// The first `freeLevels` of the gap cost nothing, each one past them takes
    /// `perLevel`, and `min` is the floor (`spec-bestiary.md` §17, 2026-12-25).
    /// Between 2026-10-02 and that day it was off (`perLevel` 0); before, it
    /// took 8% from the first level down to a tenth, and a roster that ends at
    /// level 15 walled the climb from about level 22. The floor is what keeps
    /// that from coming back: past it a deeper creature is still worth as many
    /// times a shallow one as its own reward says, so depth goes on paying.
    ///
    /// A creature ABOVE the player spends no free levels: its gap is negative
    /// and `max` caps what it may pay on top.
    public static func xpMultiplier(playerLevel: Int, monsterLevel: Int,
                                    spec: XPLevelDiffDTO) -> Double {
        let gap = playerLevel - monsterLevel
        let counted = gap > 0 ? Swift.max(0, gap - spec.freeLevels) : gap
        let raw = 1 - spec.perLevel * Double(counted)
        return Swift.max(spec.min, Swift.min(spec.max, raw))
    }

    /// XP a kill is worth to this player, after the level-gap scaling.
    public static func xpFromKill(xpReward: Int, monsterLevel: Int, playerLevel: Int,
                                  spec: XPLevelDiffDTO) -> Int {
        let scaled = Double(xpReward)
            * xpMultiplier(playerLevel: playerLevel, monsterLevel: monsterLevel, spec: spec)
        return Swift.max(0, Int(scaled.rounded()))
    }

    /// Vigor ceiling at a level. Grows with the player so the regen rate, read
    /// as a share of the pool, stays constant instead of decaying to nothing.
    public static func maxVigor(at level: Int, pool: VigorPoolDTO) -> Int {
        pool.maxVigor(at: level)
    }

}
