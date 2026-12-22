//
//  VigorService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 20.04.2026.
//
//  Pure functions for the vigor system (player's "satiety" meter — formerly
//  named "hunger"; the underlying DB column is still `hunger` to avoid a
//  destructive rename migration). Callers (exploration, combat, inventory)
//  invoke drain/consume and are responsible for persisting the user. No DB
//  writes happen here.
//
//  Values tagged ⚙️ TBD are initial GDD values and will be tuned later.
//

import Fluent
import Foundation

// MARK: - Vigor-draining actions

public enum VigorAction: String, CaseIterable, Sendable {
    case walkRoom
    case walkRoomDoubleSpeed
    /// Used by passive autobattle, where the player picks no actions and the
    /// simulation just resolves. Priced at PARITY with an active attack since
    /// Phase 5D: charging less was half of why the unattended mode measured
    /// 53% more efficient than the one that needs a human.
    case combatRound
    /// Active CombatController per-action costs (Phase 4.1).
    case combatAttack
    case combatDefend
    case combatFlee
    case idle
}

// MARK: - Consume result

public struct ConsumeResult: Sendable {
    public let vigorRestored: Int
    public let hpRestored: Int
    /// Сонна настоянка went to work (`User.sleepWard`).
    public let wardRaised: Bool
    /// Міцна настоянка чебрецю went to work: its percent and seconds, 0 otherwise.
    public let thriftPercent: Int
    public let thriftSeconds: Int

    public init(vigorRestored: Int, hpRestored: Int, wardRaised: Bool = false,
                thriftPercent: Int = 0, thriftSeconds: Int = 0) {
        self.vigorRestored = vigorRestored
        self.hpRestored = hpRestored
        self.wardRaised = wardRaised
        self.thriftPercent = thriftPercent
        self.thriftSeconds = thriftSeconds
    }
}

// MARK: - Service

public enum VigorService {

    // Drain costs per action — `tuning/vigor.json`. Computed `var`s, never
    // `static let`: a `static let` reading `Catalogs.current` runs at type-init,
    // before `ContentBootstrap.load`.
    public static var drainWalkRoom: Int { Catalogs.current.tuningVigor.drain.walkRoom }
    public static var drainWalkRoomDoubleSpeed: Int { Catalogs.current.tuningVigor.drain.walkRoomDoubleSpeed }
    public static var drainCombatRound: Int { Catalogs.current.tuningVigor.drain.combatRound }
    /// The tap governor as much as a cost: at level 40 this is what keeps a day
    /// of combat inside a human number of button presses. Not to be lowered
    /// "for convenience" without re-checking the taps-per-day budget.
    public static var drainCombatAttack: Int { Catalogs.current.tuningVigor.drain.combatAttack }
    public static var drainCombatDefend: Int { Catalogs.current.tuningVigor.drain.combatDefend }
    public static var drainCombatFlee: Int { Catalogs.current.tuningVigor.drain.combatFlee }

    /// Fraction subtracted from Attack and Defense while starving (0.25 = -25%).
    public static var starvationStatPenalty: Double { Catalogs.current.tuningVigor.starvation.statPenalty }
    /// Fraction of max HP lost per room transition while starving (0.05 = 5%).
    public static var starvationHPDrainPercent: Double { Catalogs.current.tuningVigor.starvation.hpDrainPercent }

    // MARK: - No regeneration (Phase 8E)
    //
    // Vigor does NOT come back on a clock. It is spent by walking and fighting
    // and returns only through food, quest rewards and the vigor a level-up
    // grants — which is what makes the pool, plus whatever is in the bag, the
    // real limit on how deep the wilderness can be walked and still walked out
    // of. `regenTick` and `regenPerMinute` lived here until Phase 8E, and the
    // comment that justified them is the reason they had to go: the trickle
    // deliberately did not pause during an expedition, so a player could stand
    // at km 25, wait six hours and refill. There was no depth gate, only
    // patience.
    //
    // HP regeneration is a different mechanic and stays: `HealingService` ticks
    // it, and it DOES pause out in the wilderness, because resting is something
    // you do at the manor.

    // MARK: - Queries

    public static func isStarving(_ user: User) -> Bool {
        return user.vigor <= 0
    }

    /// Vigor cost for the given action. Pure — does not mutate.
    public static func cost(of action: VigorAction) -> Int {
        switch action {
        case .walkRoom:             return drainWalkRoom
        case .walkRoomDoubleSpeed:  return drainWalkRoomDoubleSpeed
        case .combatRound:          return drainCombatRound
        case .combatAttack:         return drainCombatAttack
        case .combatDefend:         return drainCombatDefend
        case .combatFlee:           return drainCombatFlee
        case .idle:                 return Catalogs.current.tuningVigor.drain.idle
        }
    }

    // MARK: - Drain

    /// Drain vigor on the user for a given action. Clamps to 0. Mutates — caller must save.
    /// Returns the amount actually drained — 0 when luck spared it. The optional
    /// `multiplier` is used by stance buffs (e.g. Bloodlust ×1.5) — the action's
    /// base cost is scaled and rounded before the actual drain is applied.
    @discardableResult
    public static func drain(_ user: User, action: VigorAction, multiplier: Double = 1.0) -> Int {
        return drain(user, base: cost(of: action), multiplier: multiplier)
    }

    /// Drain a cost that is not a `VigorAction` — a technique, a stance's
    /// activation, the mage's flee — by the same price and the same luck.
    ///
    /// One call is one action and one roll (`VigorMath.charge`): the active card
    /// (the Chariot and the Hanged Man spare, the Devil doubles) and Міцна
    /// настоянка чебрецю. Every spend a card says it touches comes through here:
    /// until 2026-10-04 the techniques, the stance activation and the flee tax
    /// called `drain(_:amount:)` and the card never saw them. `drain(_:amount:)`
    /// stays for a number that is already final (the dev `/drain`).
    ///
    /// Luck is left on `user.vigorLuck` for the status card of this very tap.
    @discardableResult
    public static func drain(_ user: User, base: Int, multiplier: Double = 1.0) -> Int {
        user.vigorLuck = nil
        // An empty pool pays nothing, so there is nothing to spare.
        guard !isStarving(user) else { return 0 }
        let odds = odds(for: user)
        var rng = SystemRandomNumberGenerator()
        let charge = VigorMath.charge(price: cost(base: base, multiplier: multiplier, for: user),
                                      spare: odds.spare, double: odds.double, using: &rng)
        let taken = drain(user, amount: charge.amount)
        if charge.luck != .plain { user.vigorLuck = VigorMath.Charge(amount: taken, luck: charge.luck) }
        return taken
    }

    /// The PRICE of a spend, before luck and the pool's clamp: the stance, then
    /// the King's ration. A button that prints a cost (the sled's «💪 Підсобити ·
    /// 🍖 2») prints this — a chance to pay less is the card's to announce.
    public static func cost(base: Int, multiplier: Double = 1.0, for user: User) -> Int {
        let scaled = Double(base) * max(0.0, multiplier)
        guard let ration = ration(for: user) else { return Int(scaled.rounded()) }
        return MealMath.discountedCost(scaled, percentOff: ration.percentOff)
    }

    /// The most one action could take: the price, twice under the Devil. What
    /// a caller that must not run dry on the NEXT action asks (the passive
    /// governor's meal before a stride).
    public static func worstCost(of action: VigorAction, for user: User) -> Int {
        cost(base: cost(of: action), for: user) * (odds(for: user).double > 0 ? 2 : 1)
    }

    /// What an action costs over a long road: the Devil's average, and no
    /// saver's — the passive governor does not count on luck to get home.
    public static func roadCost(of action: VigorAction, for user: User) -> Int {
        VigorMath.plannedCost(price: cost(base: cost(of: action), for: user), double: odds(for: user).double)
    }

    /// The chances working on this player right now (`spec-vigor-chance.md`).
    static func odds(for user: User) -> (spare: [Int], double: Int) {
        let card = user.activeFortuneEffect?.vigorDrainMultiplier ?? 1.0
        var spare: [Int] = []
        if user.vigorThriftSecondsRemaining() != nil { spare.append(user.vigorThriftPercent) }
        let fromCard = VigorMath.spareChance(multiplier: card)
        if fromCard > 0 { spare.append(fromCard) }
        return (spare, VigorMath.doubleChance(multiplier: card))
    }

    /// The King's ration this player is on, or nil: the Crown feeds an estate
    /// up to `ration.maxEstateTier` (`spec-ration.md`). Read live off the tier,
    /// which nothing can raise while an expedition row stands.
    public static func ration(for user: User) -> RationTuningDTO? {
        guard let ration = Catalogs.current.tuningVigor.ration, ration.covers(estateTier: user.estateLevel) else { return nil }
        return ration
    }

    /// How much of an `amount` of Vigor would NOT fit the pool right now — the
    /// part a reward clamps away. Both payouts that grant Vigor
    /// (`KingService.report`, `QuestService.payOut`) write
    /// `min(maxVigor, vigor + amount)`, and this is the same arithmetic asked
    /// beforehand, so a screen can warn about the loss the tap would cause.
    ///
    /// A level-up inside the same payout does not move the answer: it raises
    /// the cap and the pool by the same step (`applyLevelDerivedStats`), so the
    /// room measured here is the room the payout meets.
    public static func overflow(of amount: Int, for user: User) -> Int {
        guard amount > 0 else { return 0 }
        return max(0, amount - max(0, user.maxVigor - user.vigor))
    }

    /// Drain an explicit amount. Used by dev tools (/drain) and any caller that wants
    /// finer control than the enum provides.
    @discardableResult
    public static func drain(_ user: User, amount: Int) -> Int {
        guard amount > 0 else { return 0 }
        let before = user.vigor
        user.vigor = max(0, user.vigor - amount)
        return before - user.vigor
    }

    // MARK: - Starvation HP loss

    /// Apply starvation HP loss for a single room transition. Returns amount of HP lost.
    /// No-op if not starving. Clamps HP to 0. Mutates — caller must save.
    @discardableResult
    public static func applyStarvationHPLoss(_ user: User) -> Int {
        guard isStarving(user) else { return 0 }
        let loss = max(1, Int((Double(user.effectiveMaxHp) * starvationHPDrainPercent).rounded()))
        let before = user.hp
        user.hp = max(0, user.hp - loss)
        return before - user.hp
    }

    // MARK: - Food / Potion consumption

    /// Consume an item's effects. Returns the result, or nil if every effect would be
    /// fully wasted (user already at cap for each restore type). Mutates user; caller
    /// must remove the item from inventory and save.
    public static func consume(_ item: Item, user: User) -> ConsumeResult? {
        // A tincture's share is read off the pool as it stands now, once, so the
        // prediction and the write cannot quote two numbers.
        func vigorAmount(_ effect: ItemEffect) -> Int {
            switch effect {
            case .restoreVigor(let amount):         return amount
            case .restoreVigorPercent(let percent): return MealMath.share(percent: percent, of: user.maxVigor)
            case .restoreHP, .restoreHPPercent, .sleepWard, .vigorThrift: return 0
            }
        }
        func hpAmount(_ effect: ItemEffect) -> Int {
            switch effect {
            case .restoreHP(let amount):         return amount
            case .restoreHPPercent(let percent): return MealMath.share(percent: percent, of: user.effectiveMaxHp)
            case .restoreVigor, .restoreVigorPercent, .sleepWard, .vigorThrift: return 0
            }
        }
        let wardWouldRise = item.raisesSleepWard && !user.sleepWard
        // One bottle at a time, whatever its Vigor half could still restore: a
        // second neither stacks nor restarts the hour (the owner's sample).
        let thrift = item.vigorThrift
        if thrift != nil, user.vigorThriftSecondsRemaining() != nil { return nil }

        // Predict to reject fully wasted consumption
        var predictedVigor = 0
        var predictedHP = 0
        for effect in item.effects {
            predictedVigor += min(vigorAmount(effect), max(0, user.maxVigor - user.vigor))
            predictedHP += min(hpAmount(effect), max(0, user.effectiveMaxHp - user.hp))
        }
        guard predictedVigor > 0 || predictedHP > 0 || wardWouldRise || thrift != nil else { return nil }

        var vigorRestored = 0
        var hpRestored = 0
        for effect in item.effects {
            let vigorBefore = user.vigor
            user.vigor = min(user.maxVigor, user.vigor + vigorAmount(effect))
            vigorRestored += user.vigor - vigorBefore
            let hpBefore = user.hp
            user.hp = min(user.effectiveMaxHp, user.hp + hpAmount(effect))
            hpRestored += user.hp - hpBefore
        }
        if wardWouldRise { user.sleepWard = true }
        if let thrift {
            user.vigorThriftPercent = thrift.percent
            // Not divided by `time.scale`: the hour is what every screen prints,
            // like a tarot card's window.
            user.vigorThriftUntil = Date().addingTimeInterval(TimeInterval(thrift.seconds))
        }
        return ConsumeResult(vigorRestored: vigorRestored, hpRestored: hpRestored, wardRaised: wardWouldRise,
                             thriftPercent: thrift?.percent ?? 0, thriftSeconds: thrift?.seconds ?? 0)
    }

    /// Eat up to `portions` units, one at a time through `consume` — the single
    /// tap's own arithmetic — stopping at the first unit that would restore
    /// nothing. Returns how many were eaten and what they restored together, or
    /// nil when not even the first one would restore anything. Mutates `user`;
    /// the caller removes `eaten` units from the bag and saves (2026-11-01, the
    /// bag card's «До повної снаги» / «Зʼїсти всі», counted by `MealMath`).
    public static func consume(_ item: Item, portions: Int, user: User) -> (eaten: Int, result: ConsumeResult)? {
        var eaten = 0
        var vigorRestored = 0
        var hpRestored = 0
        var wardRaised = false
        var thriftPercent = 0, thriftSeconds = 0
        while eaten < portions, let one = consume(item, user: user) {
            eaten += 1
            vigorRestored += one.vigorRestored
            hpRestored += one.hpRestored
            wardRaised = wardRaised || one.wardRaised
            if one.thriftPercent > 0 {
                thriftPercent = one.thriftPercent
                thriftSeconds = one.thriftSeconds
            }
        }
        guard eaten > 0 else { return nil }
        return (eaten, ConsumeResult(vigorRestored: vigorRestored, hpRestored: hpRestored, wardRaised: wardRaised,
                                     thriftPercent: thriftPercent, thriftSeconds: thriftSeconds))
    }

    /// What one portion restores to the Vigor pool before the pool's clamp —
    /// the `vigorPerPortion` that `MealMath.bulk` divides the gap by.
    public static func vigorPerPortion(of item: Item) -> Int {
        item.effects.reduce(0) { total, effect in
            if case .restoreVigor(let amount) = effect { return total + amount }
            return total
        }
    }

    /// True if this item type can be used by the player via "Use" buttons.
    public static func isConsumable(_ item: Item) -> Bool {
        return item.type == .food || item.type == .potion
    }
}

// MARK: - Effective stats on User

extension User {
    /// Attack after all active modifiers: base + equipped gear − starvation
    /// penalty + active fortune bonus (Phase 6.4, can be negative).
    /// Max HP after equipped gear. Unlike the other five, this one is NOT
    /// touched by the starvation penalty: hunger saps how hard you hit and how
    /// well you guard, not how much blood you have.
    public var effectiveMaxHp: Int {
        Swift.max(1, maxHp + gearHpBonus)
    }

    public var effectiveAttack: Int {
        let fortune = activeFortuneEffect?.attackBonus ?? 0
        return Self.applyVigorPenalty(base: attack + gearAttackBonus + fortune, user: self)
    }

    /// Defense after all active modifiers: base + equipped gear − starvation
    /// penalty + active fortune bonus.
    public var effectiveDefense: Int {
        let fortune = activeFortuneEffect?.defenseBonus ?? 0
        return Self.applyVigorPenalty(base: defense + gearDefenseBonus + fortune, user: self)
    }

    /// Crit / Dodge / Accuracy aren't affected by vigor in v1; gear +
    /// active fortune layer in.
    public var effectiveCrit: Int {
        return crit + gearCritBonus + (activeFortuneEffect?.critBonus ?? 0)
    }
    public var effectiveDodge: Int {
        return dodge + gearDodgeBonus + (activeFortuneEffect?.dodgeBonus ?? 0)
    }
    public var effectiveAccuracy: Int {
        return accuracy + gearAccuracyBonus + (activeFortuneEffect?.accuracyBonus ?? 0)
    }

    private static func applyVigorPenalty(base: Int, user: User) -> Int {
        guard VigorService.isStarving(user) else { return base }
        let penalised = Double(base) * (1.0 - VigorService.starvationStatPenalty)
        return max(1, Int(penalised.rounded()))
    }
}
