//
//  ReferralDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 05.12.2026.
//
//  `referrals.json` — the invite-a-friend programme (`spec-referrals.md`,
//  signed off 2026-12-05): when the account a player invited reaches each
//  milestone level, both sides are owed the same silver and food. The levels
//  and the amounts are data; what an invitation is and how it is paid is code.
//

import Foundation

public struct ReferralFileDTO: Codable, Sendable, Equatable {
    /// When invitations begin to count (ISO 8601 with its offset, like every
    /// time in `events.json`). Absent: they always count. Set to the wipe's
    /// moment, so an invitation made before the wipe — whose records the wipe
    /// takes — is never made at all.
    public let opensAt: String?
    /// In ascending level order.
    public let milestones: [ReferralMilestoneDTO]

    public init(opensAt: String? = nil, milestones: [ReferralMilestoneDTO]) {
        self.opensAt = opensAt
        self.milestones = milestones
    }

    /// Whether invitations count at `now`. An unreadable time counts as
    /// closed: the validator refuses one, so this is only a fixture's.
    public func isOpen(at now: Date) -> Bool {
        guard let opensAt else { return true }
        guard let date = EventClock.date(opensAt) else { return false }
        return now >= date
    }

    public func milestone(at level: Int) -> ReferralMilestoneDTO? {
        milestones.first { $0.level == level }
    }
}

/// What each side is owed when the invited account reaches `level`.
public struct ReferralMilestoneDTO: Codable, Sendable, Equatable {
    public let level: Int
    public let silver: Int
    public let items: [EventRewardItemDTO]

    public init(level: Int, silver: Int, items: [EventRewardItemDTO]) {
        self.level = level
        self.silver = silver
        self.items = items
    }

    /// The bag's units the items take.
    public var units: Int { items.reduce(0) { $0 + Swift.max(0, $1.count) } }
}

/// The code a player's invitation link carries: `r_` and eight characters of
/// a–z and 0–9 (`t.me/<bot>?start=r_k7q2m9xa`). Random, so the link does not
/// reveal the account; kept in `referral_codes`, which no wipe takes.
public enum ReferralCode {
    public static let prefix = "r_"
    public static let length = 8
    private static let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")

    public static func make<G: RandomNumberGenerator>(using generator: inout G) -> String {
        prefix + String((0..<length).map { _ in alphabet.randomElement(using: &generator)! })
    }

    public static func make() -> String {
        var generator = SystemRandomNumberGenerator()
        return make(using: &generator)
    }

    /// The code in a `/start` payload, or nil when the payload is not one.
    public static func parse(_ payload: String) -> String? {
        guard payload.hasPrefix(prefix) else { return nil }
        let body = payload.dropFirst(prefix.count)
        guard body.count == length, body.allSatisfy({ alphabet.contains($0) }) else { return nil }
        return payload
    }
}
