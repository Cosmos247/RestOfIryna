//
//  CombatService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.04.2026.
//
//  Phase 4.1: shared damage primitives for the interactive PvE controller AND
//  the passive-mode autobattle. The active controller calls `applyAttack` once
//  per round per direction (player→enemy, enemy→player); `resolveAutobattle`
//  loops the same primitives until one side falls.
//
//  Single source of truth for hit / miss / crit math — keeps active and
//  passive expeditions in numerical sync (no surprise where the same fight
//  resolves differently depending on mode).
//

import Foundation

/// The shape of a swing's result. Defined in `ROISim.CombatMath` since Phase 8
/// so the game and the simulator speak in the same outcomes; the alias is what
/// keeps every existing `case .miss` / `case .hit(let d)` call site unchanged.
public typealias AttackOutcome = CombatMath.AttackOutcome

public enum CombatService {

    // MARK: - Phase 5.3e — Technique unlock gates

    /// The three class-bound technique slots. Each player has exactly one
    /// of each (resolved by `characterClass`). Stored in `LearnedTechnique`
    /// by `rawValue` once the player visits the Training Ground at the
    /// required level.
    public enum TechniqueKind: String, CaseIterable, Sendable {
        case specialAtk = "special_atk"
        case specialDef = "special_def"
        case `super`    = "super"
    }

    /// Player level required to learn the technique kind.
    /// `tuning/combat.json` → `techniques[].requiredLevel`.
    public static func requiredLevel(for kind: TechniqueKind) -> Int {
        technique(kind).requiredLevel
    }

    /// Per-fight uses budget for the kind at the given player level: 1 until
    /// `secondUseAtLevel`, 2 from there on (the "use-count growth" perks of the
    /// upper levels in the Phase 5.3 unlock map).
    public static func initialUses(for kind: TechniqueKind, playerLevel: Int) -> Int {
        playerLevel >= technique(kind).secondUseAtLevel ? 2 : 1
    }

    private static func technique(_ kind: TechniqueKind) -> TechniqueTuningDTO {
        let content = Catalogs.current
        return content.required(content.techniqueTuning[kind], "technique \(kind.rawValue)")
    }

    /// Tuple of per-fight uses for a user — called by every `beginCombat`
    /// caller (active exploration, training dummy, registration rabid dog) so
    /// the budget always tracks the user's current level.
    public static func initialUsesForUser(_ user: User) -> (atk: Int, def: Int, sup: Int) {
        return (
            initialUses(for: .specialAtk, playerLevel: user.level),
            initialUses(for: .specialDef, playerLevel: user.level),
            initialUses(for: .super,      playerLevel: user.level)
        )
    }

    // Every constant below reads `tuning/combat.json`. All are computed `var`s,
    // never `static let`: a `static let` that touches `Catalogs.current` runs at
    // type-init and would trap before `ContentBootstrap.load` — the trap that
    // `FortuneCatalog.lookup` walked into during batch C.

    /// Base hit chance before accuracy/dodge modifiers (percent).
    public static var baseHitChance: Int { Catalogs.current.tuningCombat.hitChance.base }
    /// Floor and ceiling on hit chance so even a heavily out-statted side can
    /// land or miss occasionally (no 100/0 lock-ins).
    public static var minHitChance: Int { Catalogs.current.tuningCombat.hitChance.min }
    public static var maxHitChance: Int { Catalogs.current.tuningCombat.hitChance.max }
    /// Crit damage multiplier on a successful crit roll.
    public static var critMultiplier: Double { Catalogs.current.tuningCombat.critMultiplier }
    /// ±10% variance on every landed hit. `ClosedRange` TRAPS when built with
    /// min > max, so the validator rejects an inverted pair before install
    /// rather than letting the first attack of the session crash the bot.
    public static var varianceRange: ClosedRange<Double> {
        let variance = Catalogs.current.tuningCombat.variance
        return variance.min...variance.max
    }
    /// Defend's parry/counter chip damage as a fraction of a clean hit. Always
    /// lands, never crits — flavour is "you mostly hold the line but tag it".
    public static var defendChipFraction: Double { Catalogs.current.tuningCombat.defendChipFraction }

    /// Per-swing modifiers for the special techniques. The fields and what
    /// each one bends live on `CombatMath.AttackModifiers`; this alias is what
    /// keeps `CombatService.AttackModifiers()` reading the same at its call
    /// sites and in the tuning fingerprint.
    public typealias AttackModifiers = CombatMath.AttackModifiers

    // MARK: - Phase 5C curves
    //
    // Damage is ABSORBED, not subtracted. `max(1, ATK − DEF)` was scale-free:
    // one point of DEF was 7% of a hit at level 1 and 3% at level 21, so a
    // geared warrior took literally 1 damage from the strongest beast in the
    // game while a fresh mage took 28 from a boar. A ratio has no such cliff —
    // and it is what makes a flat +32 enchant stop being game-breaking.

    /// The per-swing scalars, lifted out of the live tuning table.
    ///
    /// Rebuilt on each call rather than cached: it is six field copies, and a
    /// `static let` here would be exactly the type-init trap this file warns
    /// about two comments up — plus it would survive a `/reload` and keep
    /// serving the previous bundle's numbers.
    private static var rules: CombatRules { CombatRules(Catalogs.current.tuningCombat) }

    /// Fraction of an incoming hit the defender absorbs.
    ///
    /// The denominator uses the DEFENDER's level: `K` is derived from the item
    /// budget curve of the character wearing that DEF, so it has to be read at
    /// their level, not the attacker's.
    public static func mitigation(defenderDEF: Int, defenderLevel: Int) -> Double {
        CombatMath.mitigation(defenderDEF: defenderDEF, defenderLevel: defenderLevel,
                              curve: Catalogs.current.tuningCombat.curves.mitigation)
    }

    /// Chance to evade, as a percentage. Read at the DODGER's level.
    public static func dodgePercent(rating: Int, level: Int) -> Double {
        CombatMath.dodgePercent(rating: rating, level: level,
                                curves: Catalogs.current.tuningCombat.curves)
    }

    /// Chance to crit, as a percentage. Read at the ATTACKER's level.
    public static func critPercent(rating: Int, level: Int) -> Double {
        CombatMath.critPercent(rating: rating, level: level,
                               curves: Catalogs.current.tuningCombat.curves)
    }

    /// Percentage points added to the base hit chance. Read at the ATTACKER's level.
    public static func accuracyPercent(rating: Int, level: Int) -> Double {
        CombatMath.accuracyPercent(rating: rating, level: level,
                                   curves: Catalogs.current.tuningCombat.curves)
    }

    /// Damage multiplier from the level gap.
    ///
    /// This is what sells "I have outgrown this zone", and it is the reason
    /// enemy stats can be frozen at design time. Scaling enemies to the player
    /// at runtime would make every gear upgrade evaporate the moment it is
    /// worn; a level term does the same job without touching the enemy table.
    /// (`estateScale(tier:)` below scales by the ESTATE, never the player.)
    public static func levelDiffMultiplier(attackerLevel: Int, defenderLevel: Int) -> Double {
        CombatMath.levelDiffMultiplier(attackerLevel: attackerLevel, defenderLevel: defenderLevel,
                                       spec: Catalogs.current.tuningCombat.levelDiff)
    }

    /// The forest's strength at an estate tier — ×1.0 at T1, +`perTier` a tier
    /// above it (`spec-bestiary.md` §11). Applied to a creature by
    /// `Enemy.scaled(forEstateTier:)`; exposed here for the digest and the
    /// screens that may one day quote it. Computed, never stored: it reads
    /// the live snapshot, so a `/reload` moves it.
    public static func estateScale(tier: Int) -> Double {
        CombatMath.estateScale(tier: tier, spec: Catalogs.current.tuningCombat.estateScaling)
    }

    /// Roll a single attack.
    ///
    /// Crit, dodge and accuracy arrive as RATINGS and are converted through the
    /// curves here; both levels are required because every curve's denominator
    /// grows with the level of whoever owns the stat. Before Phase 5 the enemy
    /// side of every roll passed literal `0/0/0`, so enemies never dodged,
    /// never crit and never missed.
    ///
    /// `modifiers.critBonus` is in PERCENTAGE POINTS, added after the curve —
    /// Vital Shot's +20 means twenty points of crit chance, not twenty rating.
    /// `modifiers.flatDamageBonus` is added AFTER absorption, so armour cannot
    /// eat it (it is still scale-free, which Phase 5D rebuilds).
    public static func applyAttack(
        attackerATK: Int,
        attackerCrit: Int,
        attackerAcc: Int,
        attackerLevel: Int,
        defenderDEF: Int,
        defenderDodge: Int,
        defenderLevel: Int,
        modifiers: AttackModifiers = AttackModifiers()
    ) -> AttackOutcome {
        // The flat argument list stays: every caller composes a swing out of
        // numbers no character actually has — a bloodlust-buffed ATK, an
        // armour-broken enemy DEF, an archer's dodge zeroed for the round — so
        // the two `CombatantStats` are assembled here rather than at the call
        // site, where they would read as characters and invite reuse.
        var rng = SystemRandomNumberGenerator()
        return CombatMath.applyAttack(
            attacker: CombatantStats(level: attackerLevel, attack: attackerATK,
                                     crit: attackerCrit, accuracy: attackerAcc),
            defender: CombatantStats(level: defenderLevel, defense: defenderDEF,
                                     dodge: defenderDodge),
            modifiers: modifiers, rules: rules, using: &rng)
    }

    /// Defend-mode chip damage. Always lands, never crits, scaled to
    /// `defendChipFraction × extraMultiplier` of a clean hit. Variance still
    /// applies so the number isn't pure deterministic. `extraMultiplier`
    /// defaults to 1.0 (the warrior's parry); the archer's knife and the
    /// mage's spark pass their own class multipliers.
    public static func chipDamage(attackerATK: Int, defenderDEF: Int, defenderLevel: Int,
                                  extraMultiplier: Double = 1.0) -> Int {
        var rng = SystemRandomNumberGenerator()
        return CombatMath.chipDamage(attackerATK: attackerATK, defenderDEF: defenderDEF,
                                     defenderLevel: defenderLevel,
                                     extraMultiplier: extraMultiplier,
                                     rules: rules, using: &rng)
    }

    /// The same chip at a fraction the caller names — Shadow Veil's knife,
    /// which stopped borrowing the archer's Defend chip in schema v28.
    public static func chipDamage(attackerATK: Int, defenderDEF: Int, defenderLevel: Int,
                                  fraction: Double) -> Int {
        var rng = SystemRandomNumberGenerator()
        return CombatMath.chipDamage(attackerATK: attackerATK, defenderDEF: defenderDEF,
                                     defenderLevel: defenderLevel, fraction: fraction,
                                     rules: rules, using: &rng)
    }

    /// One round of the Arena duel, both blows at once. The rule — blows
    /// rolled against the round's starting state, the cycle of Attack,
    /// Defend and technique, the heavier blow when both fall — is
    /// `DuelMath`'s; this supplies the live tuning (the forest's curves, the
    /// arena's own round numbers) and the system generator, like every roll
    /// above it.
    public static func resolveDuelRound(a: CombatantStats, aAction: DuelMath.Action, aForced: Bool,
                                        b: CombatantStats, bAction: DuelMath.Action, bForced: Bool) -> DuelMath.Round {
        var rng = SystemRandomNumberGenerator()
        return DuelMath.resolveRound(a: a, aAction: aAction, aForced: aForced,
                                     b: b, bAction: bAction, bForced: bForced,
                                     rules: rules, duel: ArenaCatalog.duelRules, using: &rng)
    }

    // MARK: - Phase 4.2 stance modifiers

    /// Per-round modifiers applied while a Super-technique stance is active.
    /// Composed by the caller on top of the player's effective stats, and every
    /// lift is a MULTIPLIER of the stat the character already has (Phase 8C):
    /// `buffedATK = round(effectiveATK × attackMultiplier)`.
    /// `vigorMultiplier` scales the vigor drain on each combat action.
    public typealias StanceModifiers = CombatMath.StanceModifiers

    /// Stance IDs persisted on `exploration_state.combat_stance`. Plain string
    /// constants (no enum) so adding more techniques later is a one-line
    /// change here + one branch in `stanceModifiers(for:)`.
    public enum StanceId {
        public static let bloodlust          = "bloodlust"           // warrior
        public static let hawksEye           = "hawks_eye"           // archer
        public static let arcaneResonance    = "arcane_resonance"    // mage
    }

    /// Activation vigor costs per stance — the price the player pays the
    /// moment they tap Super, on top of the round's regular drain. Mage
    /// "concentration burn" is more expensive than the warrior / archer
    /// supers (per Phase 4.2 spec).
    /// An id the table does not carry falls back to `defaultActivationVigor`,
    /// which is the `default:` arm of the switch this replaced — an unknown
    /// stance is charged, not free.
    public static func stanceActivationVigor(for stanceId: String) -> Int {
        let content = Catalogs.current
        return content.stanceById[stanceId]?.activationVigor
            ?? content.tuningCombat.stances.defaultActivationVigor
    }

    /// Default duration in rounds for a freshly activated stance.
    public static var stanceDurationRounds: Int { Catalogs.current.tuningCombat.stances.durationRounds }

    /// Numeric tunings for each stance. Returned `StanceModifiers.none` for
    /// unknown / nil stance ids so callers can compose unconditionally.
    public static func stanceModifiers(for stanceId: String?) -> StanceModifiers {
        // nil and unknown both fall to `.none`, exactly as the `default:` arm of
        // the switch this replaced did. Callers pass the stored
        // `combat_stance` column straight through, and it is nil far more often
        // than it is wrong.
        guard let stanceId, let row = Catalogs.current.stanceById[stanceId] else { return .none }
        return StanceModifiers(row)
    }

    /// Stance ID a given character class triggers when they tap Super.
    public static func stanceId(forClass cls: CharacterClass) -> String {
        let content = Catalogs.current
        return content.required(content.stanceIdByClass[cls], "stance for \(cls.rawValue)")
    }

    // MARK: - Phase 4.2 special attacks

    /// Tuning + modifier construction for the per-class Special Attack
    /// technique (Cleave / Vital Shot / Soulfire). Wrapped in a single
    /// helper so the controller stays narrative-only.
    public enum SpecialAttack {
        // Vigor costs (paid on every tap; stance vigor multiplier composes).
        // Kept as named constants because call sites outside this file read
        // them; the numbers themselves come from `tuning/combat.json`.
        public static var cleaveVigor:    Int { specialAttackVigor(forClass: .warrior) }
        public static var vitalShotVigor: Int { specialAttackVigor(forClass: .archer) }
        public static var soulfireVigor:  Int { specialAttackVigor(forClass: .mage) }
    }

    /// Vigor cost for a class's Special Attack.
    public static func specialAttackVigor(forClass cls: CharacterClass) -> Int {
        specialAttack(cls).vigor
    }

    private static func specialAttack(_ cls: CharacterClass) -> SpecialAttackTuningDTO {
        let content = Catalogs.current
        return content.required(content.specialAttackByClass[cls], "specialAttack for \(cls.rawValue)")
    }

    /// Roll modifiers for a class's Special Attack.
    /// - Warrior (Cleave): a hit-chance penalty; the armour break is its
    ///   effect, applied by the controller before the swing.
    /// - Archer (Vital Shot): cannot miss and always crits — at the STANDARD
    ///   multiplier since 2026-09-27, the owner's cap on any technique blow
    ///   (the validator refuses more). The long aim zeroes the player's dodge
    ///   for the counter (`specialAttackZeroesDodge`).
    /// - Mage (Soulfire): cannot miss; the burn is its effect.
    ///
    /// There is no "ignore armour" knob any more. All three techniques used to
    /// zero the defender's DEF, which an absorption model turns into a
    /// 0.44–0.59× trade: +11% damage against trash for +150% Vigor. The
    /// armour-piercing fantasy lives in `armourBreak`, whose worth RISES with
    /// the target's absorption instead of falling with it.
    public static func specialAttackModifiers(forClass cls: CharacterClass) -> AttackModifiers {
        CombatMath.modifiers(forSpecialAttack: specialAttack(cls))
    }

    /// The effect a class's Special Attack applies on top of its swing. The
    /// controller owns the round-lasting state, so it reads this and acts.
    public static func specialAttackEffect(forClass cls: CharacterClass) -> SpecialAttackEffectDTO {
        specialAttack(cls).effect
    }

    /// True if the player keeps no dodge on this round when they unleash this
    /// class's Special Attack — flagship case is the archer's Vital Shot,
    /// where the long aim leaves them open to the enemy counter.
    public static func specialAttackZeroesDodge(forClass cls: CharacterClass) -> Bool {
        specialAttack(cls).zeroesDodge
    }

    // MARK: - Phase 4.2.3 special defenses

    /// Tunings for the per-class Special Defense technique.
    public enum SpecialDefense {
        // Vigor costs.
        public static var ironBulwarkVigor: Int { specialDefenseVigor(forClass: .warrior) }
        public static var shadowVeilVigor:  Int { specialDefenseVigor(forClass: .archer) }
        public static var mirrorWardVigor:  Int { specialDefenseVigor(forClass: .mage) }

        /// Iron Bulwark's parry-counter chip damage as a fraction of a clean
        /// hit. Bigger than the basic parry's 40% — this is a heavier counter.
        public static var ironBulwarkChipFraction: Double {
            Catalogs.current.tuningCombat.specialDefense.ironBulwarkChipFraction
        }

        /// Shadow Veil's knife as a fraction of a clean hit. Its own number
        /// since schema v28: it was the archer's Defend chip, held at 15% when
        /// that chip went to 45% (2026-10-27), until the techniques are
        /// reworked together.
        public static var shadowVeilChipFraction: Double {
            Catalogs.current.tuningCombat.specialDefense.shadowVeilChipFraction
        }

        /// What Shadow Veil multiplies the archer's dodge by on the lingering
        /// buff round. A multiple of their OWN rating since Phase 8D: the flat
        /// +50 it replaced was 16 points of dodge chance at level 1 and 4 at
        /// the cap, so the technique quietly retired as the archer levelled.
        public static var shadowVeilDodgeMultiplier: Double {
            Catalogs.current.tuningCombat.specialDefense.shadowVeilDodgeMultiplier
        }

        /// Mirror Ward reflects this fraction of the rolled would-be enemy
        /// damage back as direct damage to the enemy (player takes nothing).
        /// The blow cannot miss the ward since 2026-09-27, so the ward always
        /// reflects — a miss used to spend the Vigor on nothing at all.
        public static var mirrorWardReflectFraction: Double {
            Catalogs.current.tuningCombat.specialDefense.mirrorWardReflectFraction
        }

        /// Persistent-effect duration in rounds. Only one round's worth of
        /// follow-up after activation by design.
        public static var effectPersistRounds: Int {
            Catalogs.current.tuningCombat.specialDefense.effectPersistRounds
        }
    }

    /// Vigor cost for a class's Special Defense.
    public static func specialDefenseVigor(forClass cls: CharacterClass) -> Int {
        let content = Catalogs.current
        return content.required(content.specialDefenseVigorByClass[cls],
                                "specialDefense for \(cls.rawValue)")
    }

    // MARK: - Phase 4.3 class-specific Flee

    /// Phase 4.3 replaces the flat 50% flee chance with a per-class tuning
    /// that maps to the class fantasy: warriors are heavy and lumbering,
    /// archers are mobile, mages flat-out teleport. The mage premium is
    /// paid in vigor (`fleeVigorExtra`) — a teleport isn't free.
    public enum Flee {
        public static var warriorChance: Int { fleeChance(forClass: .warrior) }
        public static var archerChance:  Int { fleeChance(forClass: .archer) }
        public static var mageChance:    Int { fleeChance(forClass: .mage) }

        /// Extra vigor drained on top of the base `combatFlee` cost when a
        /// mage attempts to teleport away. Layers on after the stance vigor
        /// multiplier so an Arcane-Resonance mage still pays the teleport tax.
        public static var mageVigorExtra: Int { fleeVigorExtra(forClass: .mage) }

        /// Failed attempts a single fight is allowed before the next one is
        /// free (2026-09-15). Class-independent on purpose: the chance is the
        /// class fantasy, this is the floor under every class's worst run.
        public static var maxFailures: Int {
            Catalogs.current.tuningCombat.flee.maxFailures
        }
    }

    /// Per-class success chance for a Flee attempt (1–100). Failure still
    /// triggers the existing forced full-damage counter — which is why the
    /// chance alone does not decide an escape: see `fleeSucceeds(forClass:
    /// priorFailures:)`, and never roll against this number directly.
    public static func fleeChance(forClass cls: CharacterClass) -> Int {
        flee(cls).chance
    }

    /// The whole escape decision: the per-class roll, floored by the per-fight
    /// pity ceiling.
    ///
    /// `priorFailures` is how many times THIS fight has already refused to let
    /// the player go. Once it reaches `Flee.maxFailures` the roll is skipped
    /// and the escape is granted — for every class, at every level, against
    /// every enemy.
    ///
    /// The controller asks THIS rather than comparing `fleeChance` itself: a
    /// roll and the ceiling over it are one rule, and a second copy of it is
    /// the copy that forgets the ceiling.
    public static func fleeSucceeds(forClass cls: CharacterClass, priorFailures: Int) -> Bool {
        var rng = SystemRandomNumberGenerator()
        return CombatMath.fleeSucceeds(chance: fleeChance(forClass: cls),
                                       priorFailures: priorFailures,
                                       rules: rules, using: &rng)
    }

    /// The HP the player stands on when the burn finishes the enemy — never 0
    /// (2026-12-08). The rule and the simulator's reading: `CombatMath`.
    public static func hpAfterBurnKill(_ hp: Int) -> Int { CombatMath.hpAfterBurnKill(hp) }

    /// Extra flat vigor drained beyond the base Flee cost. Zero for every class
    /// but the mage today — but stored per class, so making a second class pay
    /// a premium is a JSON edit rather than a new `case` here.
    public static func fleeVigorExtra(forClass cls: CharacterClass) -> Int {
        flee(cls).extraVigor
    }

    private static func flee(_ cls: CharacterClass) -> FleeTuningDTO {
        let content = Catalogs.current
        return content.required(content.fleeByClass[cls], "flee for \(cls.rawValue)")
    }

    // MARK: - Per-class Defend tunings (2026-05-15)
    //
    // Basic Defend used to share one mechanic across all classes: chip damage
    // back + doubled DEF for the round. Thematically that only matched the
    // warrior's "Parry". 2026-05-15 split it three ways, and 2026-10-27 set the
    // three to the owner's numbers, worth the same against an on-level beast:
    //
    //   • Warrior — chip 40% × ATK + 2× DEF (the canonical block; 30% before).
    //   • Archer  — chip 45% × ATK ("a knife while melting into shadow")
    //               + dodge ×2 for the round (15% and ×1.5 before; a flat +30
    //               until Phase 8D); DEF stays single.
    //   • Mage    — 30% damage reduction on the landed enemy hit (raw goes
    //               through DEF + dodge normally, then the final landed damage
    //               is multiplied by `mageBarrierDamageFraction`), and a spark
    //               of 30%. It had no chip at all ("the barrier is passive")
    //               until 2026-10-13, then 60% off and a 15% spark; the owner
    //               traded block for spark on 2026-10-27.
    public enum Defend {
        /// Multiplies `defendChipFraction`, so 1.125 = 45% of raw at the shipped
        /// 0.4. Shadow Veil's knife read this number from 2026-09-27 to
        /// 2026-10-27; it is `SpecialDefense.shadowVeilChipFraction` now.
        public static var archerChipMultiplier: Double {
            Catalogs.current.tuningCombat.defend.archerChipMultiplier
        }
        /// What the archer's Defend multiplies their dodge by for the round.
        /// A multiple rather than a flat bonus for the same reason as Shadow
        /// Veil — and it matters more here, because Defend costs no cooldown
        /// and is available every round from level 1.
        public static var archerDodgeMultiplier: Double {
            Catalogs.current.tuningCombat.defend.archerDodgeMultiplier
        }
        /// Fraction of incoming damage the mage actually takes. 0.7 = 30% off.
        public static var mageBarrierDamageFraction: Double {
            Catalogs.current.tuningCombat.defend.mageBarrierDamageFraction
        }
        /// Multiplies `defendChipFraction` for the barrier's spark, as
        /// `archerChipMultiplier` does for the knife: 0.75 = 30% of raw at the
        /// shipped 0.4. A chip ignores the level gap, so a big spark behind a big
        /// block makes "barrier every round" beat attacking a stronger beast —
        /// re-measure both together (`DefendTuningDTO.mageChipMultiplier` has
        /// the measurement).
        public static var mageChipMultiplier: Double {
            Catalogs.current.tuningCombat.defend.mageChipMultiplier
        }
    }

    // MARK: - Phase 5.1 training mode

    /// Enemy id used by the Training Ground plot. CombatController checks
    /// `state.combatEnemyId == trainingDummyEnemyId` to flip into training
    /// mode (Back button instead of Flee, no death/victory flow, dummy
    /// auto-revives when its HP hits 0).
    public static var trainingDummyEnemyId: String {
        Catalogs.current.tuningCombat.trainingDummyEnemyId
    }
}
