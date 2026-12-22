//
//  SimulatorTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 30.08.2026.
//
//  Phase 8. The simulator's job is to be believed, so the parts of it that
//  could be quietly wrong are pinned here.
//
//  The load-bearing test is `testInversionsReproduceTheShippedRoster`. The
//  enemy generator claims the shipped bestiary's DEF, crit and dodge came off
//  the archetype targets rather than off somebody's spreadsheet — and if that
//  claim is false, every generated enemy the report measures is fiction. It is
//  checked against literal numbers copied out of `enemies.json`, so a drift in
//  either the curves or the inversion breaks it.
//

import XCTest
@testable import ROIContent
@testable import ROISim

final class SimulatorTests: XCTestCase {

    // The shipped curves, as `tuning/combat.json` carries them.
    private let mitigation = MitigationCurveDTO(cap: 0.70, kBase: 46.65, kPerLevel: 8.017)
    private let dodge = RatingCurveDTO(scale: 55.0, kBase: 43.32, kPerLevel: 3.682)
    private let crit = RatingCurveDTO(scale: 50.0, kBase: 51.89, kPerLevel: 3.213)
    private let accuracy = RatingCurveDTO(scale: 30.0, kBase: 33.38, kPerLevel: 1.457)

    private func curves() -> CombatCurvesDTO {
        CombatCurvesDTO(mitigation: mitigation, dodge: dodge, crit: crit, accuracy: accuracy)
    }

    private func combat(fleeMaxFailures: Int = 4, special: [SpecialAttackTuningDTO]? = nil) -> CombatTuningDTO {
        CombatTuningDTO(
            hitChance: HitChanceDTO(base: 85, min: 40, max: 95),
            curves: curves(),
            levelDiff: LevelDiffDTO(perLevel: 0.06, min: 0.25, max: 2.5),
            estateScaling: EstateScalingDTO(perTier: 0.1),
            critMultiplier: 1.5,
            variance: VarianceDTO(min: 0.9, max: 1.1),
            defendChipFraction: 0.3,
            trainingDummyEnemyId: "enemy.training_dummy",
            techniques: [TechniqueTuningDTO(kind: "special_atk", requiredLevel: 8, secondUseAtLevel: 17),
                         TechniqueTuningDTO(kind: "special_def", requiredLevel: 11, secondUseAtLevel: 20),
                         TechniqueTuningDTO(kind: "super", requiredLevel: 14, secondUseAtLevel: 21)],
            stances: StanceSectionDTO(durationRounds: 3, defaultActivationVigor: 4, byId: [
                StanceTuningDTO(id: "bloodlust", characterClass: "warrior", activationVigor: 4,
                                attackMultiplier: 1.35, defenseMultiplier: 1.15,
                                vigorMultiplier: 1.5)]),
            specialAttack: special ?? [SpecialAttackTuningDTO(
                characterClass: "warrior", vigor: 4, hitChanceModifier: -10, cannotMiss: false,
                zeroesDodge: false, effect: .armourBreak(rounds: 3))],
            specialDefense: SpecialDefenseSectionDTO(
                effectPersistRounds: 1, ironBulwarkChipFraction: 0.5, shadowVeilDodgeMultiplier: 2.0,
                shadowVeilChipFraction: 0.15,
                mirrorWardReflectFraction: 0.5,
                byClass: [SpecialDefenseClassDTO(characterClass: "warrior", vigor: 3)]),
            flee: FleeSectionDTO(
                maxFailures: fleeMaxFailures,
                byClass: [FleeTuningDTO(characterClass: "warrior", chance: 40, extraVigor: 0)]),
            defend: DefendTuningDTO(archerChipMultiplier: 0.5, archerDodgeMultiplier: 1.5,
                                     mageBarrierDamageFraction: 0.4, mageChipMultiplier: 0.5))
    }

    private func vigor() -> VigorTuningDTO {
        VigorTuningDTO(
            drain: VigorDrainDTO(walkRoom: 2, walkRoomDoubleSpeed: 4, combatRound: 2,
                                 combatAttack: 2, combatDefend: 1, combatFlee: 3, idle: 0),
            starvation: StarvationDTO(statPenalty: 0.25, hpDrainPercent: 0.05),
            healing: HealingTuningDTO(regenPerMinute: 0.05, maxIdleMinutes: 1440))
    }

    // MARK: - The generator's claim

    /// Every roster enemy's DEF, crit and dodge, rebuilt from its archetype's
    /// target percentages and its level. Values copied from `enemies.json` —
    /// the tier-2 roster of 2026-10-02 (`spec-bestiary.md` §10), №5–14 a level
    /// up since 2026-10-30 (§14), all fourteen spawnable creatures on the level
    /// each is actually on. `testTheFixtureIsTheShippedRoster` holds the copy
    /// to the file.
    /// (id, level, mitigation%, dodge%, crit%, shipped DEF, dodge, crit)
    private static let roster: [(String, Int, Double, Double, Double, Int, Int, Int)] = [
        ("wild_viper",    1, 10, 0,  0,   6,  0,  0),
        ("wild_eagle",    2, 12, 15, 12,  9, 19, 18),
        ("wild_boar",     3, 20, 3,  5,  18,  3,  7),
        ("rabid_fox",     4, 12, 15, 12, 11, 22, 20),
        ("wild_moose",    6, 20, 3,  5,  24,  4,  8),
        ("wild_stag",     7, 20, 3,  5,  26,  4,  8),
        ("wild_buffalo",  8, 32, 0,  5,  52,  0,  9),
        ("rabid_lynx",    9, 12, 15, 12, 16, 29, 26),
        ("rabid_wolf",   10, 20, 3,  5,  32,  5,  9),
        ("wild_tusker",  11, 32, 0,  5,  63,  0, 10),
        ("wild_bear",    12, 32, 0,  5,  67,  0, 10),
        ("wild_aurochs", 13, 32, 0,  5,  71,  0, 10),
        ("rabid_pack",   14, 12, 15, 12, 22, 36, 31),
        ("rabid_bear",   15, 25, 8,  15, 56, 17, 43),
    ]

    func testInversionsReproduceTheShippedRoster() {
        for (id, level, mit, dod, cri, wantDEF, wantDodge, wantCrit) in Self.roster {
            XCTAssertEqual(EnemyGenerator.defense(forMitigationPercent: mit, level: level,
                                                  curve: mitigation), wantDEF,
                           "\(id): DEF off the mitigation inversion")
            XCTAssertEqual(EnemyGenerator.rating(forPercent: dod, level: level, curve: dodge),
                           wantDodge, "\(id): dodge off the rating inversion")
            XCTAssertEqual(EnemyGenerator.rating(forPercent: cri, level: level, curve: crit),
                           wantCrit, "\(id): crit off the rating inversion")
        }
    }

    /// The copy above is only worth what it copies. A re-levelled roster
    /// (2026-10-30) left the inversion test green on the old levels, because it
    /// never read the file; this reads it.
    func testTheFixtureIsTheShippedRoster() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("content/data")
        let shipped = try ContentLoader.load(from: root).enemies.filter { ($0.depth?.max ?? 0) > 0 }
        XCTAssertEqual(shipped.count, Self.roster.count, "a spawnable creature is missing from the fixture")
        for (id, level, _, _, _, def, dodge, crit) in Self.roster {
            let enemy = try XCTUnwrap(shipped.first { $0.id == "enemy.\(id)" }, "\(id) is not in enemies.json")
            XCTAssertEqual(enemy.level, level, "\(id): level")
            XCTAssertEqual(enemy.stats.defense, def, "\(id): DEF")
            XCTAssertEqual(enemy.stats.dodge, dodge, "\(id): dodge")
            XCTAssertEqual(enemy.stats.crit, crit, "\(id): crit")
        }
    }

    /// The inversions must be the exact left inverse of the curves they undo —
    /// checked as a round trip, so neither side can drift alone.
    func testInversionsRoundTripThroughTheCurves() {
        for level in [1, 7, 20, 40] {
            for target in [3.0, 8.0, 15.0, 25.0] {
                let rating = EnemyGenerator.rating(forPercent: target, level: level, curve: dodge)
                let back = CombatMath.percent(dodge, rating: rating, level: level)
                XCTAssertEqual(back, target, accuracy: 0.6,
                               "dodge \(target)% at L\(level) came back as \(back)%")
            }
            for target in [10.0, 25.0, 40.0] {
                let def = EnemyGenerator.defense(forMitigationPercent: target, level: level,
                                                 curve: mitigation)
                let back = CombatMath.mitigation(defenderDEF: def, defenderLevel: level,
                                                 curve: mitigation) * 100
                XCTAssertEqual(back, target, accuracy: 0.6,
                               "mitigation \(target)% at L\(level) came back as \(back)%")
            }
        }
    }

    /// Nobody becomes untouchable however extreme the target, and an
    /// unreachable one saturates instead of dividing by zero.
    func testInversionsRefuseTheImpossible() {
        XCTAssertEqual(EnemyGenerator.defense(forMitigationPercent: 0, level: 10, curve: mitigation), 0)
        XCTAssertEqual(EnemyGenerator.rating(forPercent: 0, level: 10, curve: dodge), 0)
        // A dodge target at or above the curve's own scale cannot be bought.
        XCTAssertGreaterThan(EnemyGenerator.rating(forPercent: dodge.scale, level: 10, curve: dodge),
                             1_000_000)
        // …and past the mitigation cap, absorption still stops at the cap.
        let absurd = EnemyGenerator.defense(forMitigationPercent: 99, level: 10, curve: mitigation)
        XCTAssertLessThanOrEqual(
            CombatMath.mitigation(defenderDEF: absurd, defenderLevel: 10, curve: mitigation),
            mitigation.cap)
    }

    // MARK: - Determinism

    /// The same seed must roll the same fight, or nothing in the report is
    /// reproducible and "the numbers moved" stops being evidence.
    func testSameSeedSameFight() {
        let simulator = FightSimulator(combat: combat(), vigor: vigor())
        let player = CombatantStats(level: 10, maxHP: 200, attack: 30, defense: 40,
                                    crit: 10, dodge: 8, accuracy: 15)
        let enemy = CombatantStats(level: 10, maxHP: 160, attack: 22, defense: 30,
                                   crit: 6, dodge: 4)
        func run(_ seed: UInt64) -> [String] {
            var rng = SplitMix64(seed: seed)
            return (0..<50).map { _ in
                let o = simulator.fight(player: player, characterClass: "warrior",
                                        enemy: enemy, profile: .basic, using: &rng)
                return "\(o.won)/\(o.rounds)/\(o.hpLost)/\(o.vigorSpent)"
            }
        }
        XCTAssertEqual(run(99), run(99))
        XCTAssertNotEqual(run(99), run(100))
    }

    /// A fight the player cannot lose still ends, and one nobody can win is
    /// reported as a stalemate rather than as a win for the side that survived.
    func testStalemateIsNeitherAWinNorALoss() {
        let simulator = FightSimulator(combat: combat(), vigor: vigor(), maxRounds: 12)
        var rng = SplitMix64(seed: 7)
        let wall = CombatantStats(level: 10, maxHP: 100_000, attack: 0, defense: 400)
        let player = CombatantStats(level: 10, maxHP: 500, attack: 5, defense: 200)
        let outcome = simulator.fight(player: player, characterClass: "warrior",
                                      enemy: wall, profile: .basic, using: &rng)
        XCTAssertTrue(outcome.stalemate)
        XCTAssertFalse(outcome.won)
        XCTAssertEqual(outcome.rounds, 12)
    }

    // MARK: - Techniques

    /// The burn ticks after the enemy's blow, so both can fall in one round
    /// (2026-12-08, the owner's pick): the fire wins and the mage is left on 1 —
    /// never a victory at 0 HP, which is what the bot used to grant, and never
    /// the defeat this model used to count for the same round.
    func testAFireThatOutlivesTheMageWinsOnOneHP() {
        XCTAssertEqual([0, 1, 37].map(CombatMath.hpAfterBurnKill), [1, 1, 37])

        let soulfire = SpecialAttackTuningDTO(
            characterClass: "mage", vigor: 5, hitChanceModifier: 0, cannotMiss: true,
            zeroesDodge: false, effect: .burn(rounds: 3, fractionOfAttack: 5))
        let simulator = FightSimulator(combat: combat(special: [soulfire]), vigor: vigor())
        // The swing (at most 10 × 1.1 × 1.5) cannot take 40 HP and the first
        // tick (50) does; one blow of the enemy's takes the mage whole.
        let mage = CombatantStats(level: 10, maxHP: 100, attack: 10, defense: 0)
        let enemy = CombatantStats(level: 10, maxHP: 40, attack: 10_000, defense: 0)
        var bothFell = 0
        for seed in UInt64(1)...200 {
            var rng = SplitMix64(seed: seed)
            let outcome = simulator.fight(player: mage, characterClass: "mage",
                                          enemy: enemy, profile: .techniques, using: &rng)
            XCTAssertTrue(outcome.won, "seed \(seed): the fire finished the enemy")
            XCTAssertEqual(outcome.rounds, 1, "seed \(seed)")
            XCTAssertTrue([0, 99].contains(outcome.hpLost), "seed \(seed): lost \(outcome.hpLost)")
            if outcome.hpLost == 99 { bothFell += 1 }
        }
        XCTAssertGreaterThan(bothFell, 100, "the enemy's blow landed in too few rounds to prove anything")
    }

    /// Raising a stance is a strike (2026-09-27): the opening round swings with
    /// the stance up and is paid by the activation alone. Against a 1-HP enemy
    /// that swing ends the fight whenever it lands, and then the fight must have
    /// cost exactly the activation — 4, not the 4 + 6 of a free stance followed
    /// by a Bloodlust-surcharged Cleave, which is what the old model charged.
    func testStanceActivationIsItsOwnStrike() {
        let simulator = FightSimulator(combat: combat(), vigor: vigor())
        let player = CombatantStats(level: 21, maxHP: 300, attack: 60, defense: 40,
                                    crit: 10, dodge: 8, accuracy: 30)
        let enemy = CombatantStats(level: 21, maxHP: 1, attack: 1, defense: 0)
        var oneRound = 0
        for seed in UInt64(1)...200 {
            var rng = SplitMix64(seed: seed)
            let outcome = simulator.fight(player: player, characterClass: "warrior",
                                          enemy: enemy, profile: .techniques, using: &rng)
            XCTAssertTrue(outcome.won)
            if outcome.rounds == 1 {
                oneRound += 1
                XCTAssertEqual(outcome.vigorSpent, 4, "seed \(seed): the stance's strike was charged twice")
            }
        }
        // The swing hits at 95%, so a handful of seeds reach round two — but most
        // must end on the stance's own strike, or the strike is not happening.
        XCTAssertGreaterThan(oneRound, 150)
    }

    // MARK: - Escape

    /// The ceiling is the whole point: no run of bad luck may cost more than
    /// `maxFailures` failed escapes, because each one is an unmissable hit with
    /// nothing dealt back. Rolled at a 1% chance so the roll itself effectively
    /// never lands — what the loop measures is the ceiling alone.
    func testEscapeCannotFailMoreThanTheCeiling() {
        let rules = CombatRules(combat(fleeMaxFailures: 4))
        for seed in UInt64(1)...500 {
            var rng = SplitMix64(seed: seed)
            var failures = 0
            // Bounded by the ceiling itself, so a broken ceiling reports one
            // failure per seed rather than spinning out a wall of them.
            while failures <= rules.fleeMaxFailures,
                  !CombatMath.fleeSucceeds(chance: 1, priorFailures: failures,
                                           rules: rules, using: &rng) {
                failures += 1
            }
            XCTAssertLessThanOrEqual(failures, rules.fleeMaxFailures,
                                     "seed \(seed) failed past the ceiling")
        }
    }

    /// A ceiling of 0 is the documented way to switch the roll off entirely:
    /// the first attempt always works, whatever the class chance says.
    func testZeroCeilingAlwaysEscapesFirstTry() {
        let rules = CombatRules(combat(fleeMaxFailures: 0))
        var rng = SplitMix64(seed: 3)
        for _ in 0..<100 {
            XCTAssertTrue(CombatMath.fleeSucceeds(chance: 1, priorFailures: 0,
                                                  rules: rules, using: &rng))
        }
    }

    /// Below the ceiling the class chance still decides. A guarantee that fired
    /// early would delete the mechanic it exists to bound — so 40% has to stay
    /// 40% on the attempts the ceiling does not reach.
    func testBelowTheCeilingTheRollStillDecides() {
        let rules = CombatRules(combat(fleeMaxFailures: 4))
        var rng = SplitMix64(seed: 11)
        var escapes = 0
        for _ in 0..<2000 {
            if CombatMath.fleeSucceeds(chance: 40, priorFailures: 0, rules: rules, using: &rng) {
                escapes += 1
            }
        }
        // 800 expected, σ ≈ 22 — the bounds sit well past four of them, and the
        // seed is fixed anyway.
        XCTAssertGreaterThan(escapes, 700)
        XCTAssertLessThan(escapes, 900)

        // The rung immediately below the ceiling is the off-by-one that would
        // hide: at 1% it must still fail nearly always, or the guarantee is
        // firing an attempt early and the cap is really 3.
        var edge = SplitMix64(seed: 5)
        var escapesAtEdge = 0
        for _ in 0..<1000 {
            if CombatMath.fleeSucceeds(chance: 1, priorFailures: rules.fleeMaxFailures - 1,
                                       rules: rules, using: &edge) {
                escapesAtEdge += 1
            }
        }
        XCTAssertLessThan(escapesAtEdge, 50)   // ~10 expected at 1%
    }

    // MARK: - Percentiles

    func testNearestRankPercentiles() {
        let d = Distribution((1...100).map(Double.init))
        XCTAssertEqual(d.p50, 50, accuracy: 0.001)
        XCTAssertEqual(d.p90, 90, accuracy: 0.001)
        XCTAssertEqual(d.p99, 99, accuracy: 0.001)
        XCTAssertEqual(d.mean, 50.5, accuracy: 0.001)
        // A percentile is always a value that actually occurred.
        XCTAssertEqual(Distribution([5, 5, 5, 100]).p90, 100, accuracy: 0.001)
        XCTAssertEqual(Distribution([]).count, 0)
    }

    // MARK: - Progression

    /// The design's published XP costs. Same anchors `--content-digest` checks,
    /// pinned here so they survive without a database.
    func testXPCurveHitsTheDesignAnchors() {
        let curve = XPCurveDTO(coefficient: 11.4, exponent: 3.30, floorPerLevel: 120)
        for (level, want) in [(2, 120.0), (6, 2309.0), (11, 22746.0), (21, 224029.0)] {
            let got = Double(ProgressionMath.xpRequiredToReach(level, curve: curve, maxLevel: 40))
            XCTAssertEqual(got / want, 1.0, accuracy: 0.005, "xpToNext(L\(level - 1))")
        }
        XCTAssertEqual(ProgressionMath.xpRequiredToReach(1, curve: curve, maxLevel: 40), Int.max)
        XCTAssertEqual(ProgressionMath.xpRequiredToReach(41, curve: curve, maxLevel: 40), Int.max)
        // The total is the number that decides months-to-cap, and it is the sum
        // of exactly the levels that are payable.
        let total = ProgressionMath.totalXP(toReach: 40, curve: curve, maxLevel: 40)
        let byHand = (2...40).map { ProgressionMath.xpRequiredToReach($0, curve: curve, maxLevel: 40) }
            .reduce(0, +)
        XCTAssertEqual(total, byHand)
    }

    /// The late markup (the owner's, 2026-12-22): +15% a level past 15, ×2 at
    /// most. Levels 1–15 do not move — the top player stood at 15 that day —
    /// and no step past it is a wall.
    func testTheLateMarkupRampsFromLevelSixteen() {
        let bare = XPCurveDTO(coefficient: 11.4, exponent: 3.30, floorPerLevel: 120)
        let late = XPCurveDTO(coefficient: 11.4, exponent: 3.30, floorPerLevel: 120,
                              late: XPLateDTO(afterLevel: 15, perLevel: 0.15, max: 2))
        func leave(_ level: Int, _ curve: XPCurveDTO) -> Int {
            ProgressionMath.xpRequiredToReach(level + 1, curve: curve, maxLevel: 40)
        }
        for level in 1...15 { XCTAssertEqual(leave(level, late), leave(level, bare), "L\(level) moved") }
        for (level, want) in [(15, 86_697), (16, 123_367), (17, 170_345), (18, 229_442), (19, 302_630),
                              (20, 392_050), (21, 500_014), (22, 613_663), (39, 4_059_271)] {
            XCTAssertEqual(leave(level, late), want, "L\(level)")
        }
        for level in 22...39 {
            XCTAssertEqual(Double(leave(level, late)) / Double(leave(level, bare)), 2, accuracy: 0.0001, "L\(level) is at the ceiling")
        }
        for level in 15...38 {
            let step = Double(leave(level + 1, late)) / Double(leave(level, late))
            XCTAssertGreaterThan(step, 1, "L\(level + 1) is cheaper than L\(level)")
            XCTAssertLessThan(step, 1.45, "L\(level + 1) is a wall")
        }
        XCTAssertEqual(ProgressionMath.xpRequiredToReach(41, curve: late, maxLevel: 40), Int.max)
    }

    /// Proportional growth: a rating must keep pace with its own denominator,
    /// which is what the flat +1/level model failed to do.
    func testStatGrowthIsProportional() {
        let start = ClassStartDTO(characterClass: "warrior", hp: 120, attack: 10, defense: 12,
                                  crit: 5, dodge: 5, accuracy: 10, starterWeaponId: "gear.sword")
        let growth = StatGrowthDTO(hpPerLevel: 0.056, attackPerLevel: 0.1, ratingPerLevel: 0.085)
        let one = ProgressionMath.baseStats(start: start, growth: growth, level: 1)
        XCTAssertEqual(one.maxHp, 120)
        XCTAssertEqual(one.attack, 10)
        XCTAssertEqual(one.dodge, 5)
        let forty = ProgressionMath.baseStats(start: start, growth: growth, level: 40)
        XCTAssertEqual(forty.maxHp, 382)
        XCTAssertEqual(forty.attack, 49)
        XCTAssertEqual(forty.dodge, 22)
        // Below level 1 clamps rather than shrinking the character.
        XCTAssertEqual(ProgressionMath.baseStats(start: start, growth: growth, level: 0).maxHp, 120)
    }
}
