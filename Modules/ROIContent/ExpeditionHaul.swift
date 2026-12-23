//
//  ExpeditionHaul.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.10.2026.
//
//  What an active walk brings home, named at the manor door (2026-10-23).
//
//  The passive report always said «Принесено:»; the active walk said only
//  «🏰 Ви повертаєтеся додому…», so a player who walked ten km had to scroll
//  the steps to know what the trip was worth. The owner asked for the same
//  list at the door, and picked its rules over two quizzes:
//  - a find eaten on the road was not brought home — the passive report's rule,
//    counted by item, so a berry from home eaten on the road nets the same way;
//  - silver found on the steps gets its own 🪙 line under the list;
//  - what stayed in the forest (a full bag) is NOT listed — every step already
//    said so, and the passive report keeps its own wording.
//  - (2026-11-01) what was thrown away on the walk was not brought home either —
//    the trail bag's card can discard, on the owner's word, and the door nets it
//    out by item exactly as it nets out a meal.
//  - (2026-12-17) the XP the walk earned closes the list — «📖 +340 досвіду»,
//    the 🏕 report's own line — and the death screen names it too, because a
//    death does not take it (the owner's two picks). It is what `grantXP`
//    landed, the tarot card's multiplier included, so it matches the fights'
//    own «+N досвіду» lines.
//
//  Pure Foundation, so the arithmetic is pinned by tests; the expedition row
//  carries it as JSON (`exploration_state.haul`).
//

import Foundation

/// What a step of a walk was, or how its fight ended (2026-12-23) — one row of
/// «Події в поході» in both reports, in the order they print it. The raw value
/// is the 🏕 report's bucket and the end of its label's key.
public enum WalkEvent: String, CaseIterable, Sendable {
    case nothing, loot, herb, silver
    case won = "encounter_won"
    /// The active walk's alone: the governor on his own never runs.
    case fled = "encounter_fled"
    /// The wolf cub chased the beast away.
    case chased = "encounter_chased"
    case lost = "encounter_lost"
    case trip
    /// The active walk's meetings.
    case campfire, sled, cub, deer, stash

    public var labelKey: String { "exploration.passive.outcome.\(rawValue)" }
}

public struct ExpeditionHaul: Codable, Sendable, Equatable {

    /// The HP and the Vigor the walk began with, for the report's «95 → 41»
    /// (2026-12-23). Nil on a walk begun before it: its events were not counted
    /// either, so it comes home with the older, shorter list.
    public struct Start: Codable, Sendable, Equatable {
        public let hp: Int
        public let vigor: Int

        public init(hp: Int, vigor: Int) {
            self.hp = hp
            self.vigor = vigor
        }
    }

    public let start: Start?

    /// `WalkEvent`'s raw value → how many. One a step; a step that found a beast
    /// is counted when its fight ends.
    public private(set) var events: [String: Int]

    /// Steps on which hunger bit, and the HP it took across them — apart from
    /// the events, as in the 🏕 report: hunger can land on any step.
    public private(set) var starvationSteps: Int
    public private(set) var starvationHpLost: Int

    /// Units that went into the bag, by item id — finds on the steps and drops
    /// from won fights. What did not fit is never counted.
    public private(set) var taken: [String: Int]

    /// Units eaten from the bag on the walk, by item id — whether found on this
    /// walk or carried from home.
    public private(set) var eaten: [String: Int]

    /// Units thrown away from the trail bag on the walk, by item id (2026-11-01).
    /// Absent from a haul written before it — decoded as none.
    public private(set) var dropped: [String: Int]

    /// Units used up on the walk some other way than eating or throwing away
    /// (2026-12-01): the raw meat the hunter's fire roasted. Absent from a haul
    /// written before it — decoded as none.
    public private(set) var spent: [String: Int]

    /// Silver found on the steps, and the carter's pay for a hand with his sled.
    public private(set) var silver: Int

    /// The XP the walk earned (2026-12-17): every grant on the walk, as landed.
    /// Absent from a haul written before it — decoded as none.
    public private(set) var xp: Int

    public init(start: Start? = nil) {
        self.start = start
        events = [:]
        starvationSteps = 0
        starvationHpLost = 0
        taken = [:]
        eaten = [:]
        dropped = [:]
        spent = [:]
        silver = 0
        xp = 0
    }

    private enum CodingKeys: String, CodingKey {
        case taken, eaten, dropped, spent, silver, xp
        case start, events, starvationSteps, starvationHpLost
    }

    /// A walk begun before 2026-11-01 carries a haul with no `dropped`, and a
    /// restart must not strand it: the key is optional on the way in.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        taken = try container.decode([String: Int].self, forKey: .taken)
        eaten = try container.decode([String: Int].self, forKey: .eaten)
        dropped = try container.decodeIfPresent([String: Int].self, forKey: .dropped) ?? [:]
        spent = try container.decodeIfPresent([String: Int].self, forKey: .spent) ?? [:]
        silver = try container.decode(Int.self, forKey: .silver)
        xp = try container.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        start = try container.decodeIfPresent(Start.self, forKey: .start)
        events = try container.decodeIfPresent([String: Int].self, forKey: .events) ?? [:]
        starvationSteps = try container.decodeIfPresent(Int.self, forKey: .starvationSteps) ?? 0
        starvationHpLost = try container.decodeIfPresent(Int.self, forKey: .starvationHpLost) ?? 0
    }

    /// Count a step, or the end of the fight a step began.
    public mutating func meet(_ event: WalkEvent) {
        events[event.rawValue, default: 0] += 1
    }

    /// Hunger bit on a step.
    public mutating func starve(hpLost: Int) {
        guard hpLost > 0 else { return }
        starvationSteps += 1
        starvationHpLost += hpLost
    }

    /// Units of `itemId` that went into the bag. Zero and below are ignored —
    /// a find the bag refused outright reports `taken: 0`.
    public mutating func take(_ itemId: String, quantity: Int) {
        guard quantity > 0 else { return }
        taken[itemId, default: 0] += quantity
    }

    /// Units of `itemId` eaten on the walk — one per tap of «🍴 Зʼїсти», N for
    /// the card's «До повної снаги (N)» / «Зʼїсти всі (N)».
    public mutating func eat(_ itemId: String, quantity: Int = 1) {
        guard quantity > 0 else { return }
        eaten[itemId, default: 0] += quantity
    }

    /// Units of `itemId` thrown away from the trail bag on the walk.
    public mutating func drop(_ itemId: String, quantity: Int) {
        guard quantity > 0 else { return }
        dropped[itemId, default: 0] += quantity
    }

    /// Units of `itemId` used up on the walk — the hunter's fire roasting raw
    /// meat (its 🍗 goes in through `take`).
    public mutating func spend(_ itemId: String, quantity: Int) {
        guard quantity > 0 else { return }
        spent[itemId, default: 0] += quantity
    }

    public mutating func findSilver(_ amount: Int) {
        guard amount > 0 else { return }
        silver += amount
    }

    /// XP a grant on the walk landed — `XPGrantResult.xpAwarded`, never the
    /// kill's base: the card's multiplier is part of what the player earned.
    public mutating func gainXP(_ amount: Int) {
        guard amount > 0 else { return }
        xp += amount
    }

    /// What came home: every item taken, less what was eaten, thrown away or
    /// used up of it, in item-id order — the passive report's order. An item
    /// gone down to nothing is left out.
    public var brought: [(itemId: String, quantity: Int)] {
        taken.keys.sorted().compactMap { id in
            let net = taken[id, default: 0] - eaten[id, default: 0] - dropped[id, default: 0]
                - spent[id, default: 0]
            return net > 0 ? (id, net) : nil
        }
    }

    /// Nothing to name: no item came home, no silver was found and no XP
    /// earned — a walk that only fought is not «з порожніми руками».
    public var isEmptyHanded: Bool {
        brought.isEmpty && silver == 0 && xp == 0
    }
}
