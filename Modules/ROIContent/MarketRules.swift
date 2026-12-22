//
//  MarketRules.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The rules of the group's «Базар» topic as the chat bot reads them
//  (`spec-chat-bot.md` §3.7): a listing carries one of three tags, and the same
//  listing of the same player stands once in twelve hours. Fraud and dealing for
//  real money are people's to judge — the bot looks for neither (the owner,
//  2026-12-22).
//

import Foundation

public struct MarketRules: Sendable {
    public enum Verdict: Equatable, Sendable {
        case listing
        /// Stays, with a word of advice: something to buy or sell, and no number.
        case listingWithoutNumbers
        case notAListing
        case duplicate
    }

    public static let repeatAfterHours = 12

    private static let deals: Set<String> = ["#куплю", "#продам"]
    private static let swap = "#обмін"

    /// Author → the listing's words → when it went up.
    private var standing: [Int64: [String: Date]] = [:]

    public init() {}

    /// Judges a post and remembers it if it is a listing that stays.
    public mutating func judge(_ text: String?, by author: Int64, at now: Date) -> Verdict {
        let tags = Self.hashtags(in: text ?? "")
        let isDeal = !tags.isDisjoint(with: Self.deals)
        guard let text, isDeal || tags.contains(Self.swap) else { return .notAListing }

        let window = TimeInterval(Self.repeatAfterHours * 3600)
        var own = (standing[author] ?? [:]).filter { now.timeIntervalSince($0.value) < window }
        let words = Self.words(of: text)
        guard own[words] == nil else { return .duplicate }
        own[words] = now
        standing[author] = own
        return isDeal && !text.contains(where: \.isNumber) ? .listingWithoutNumbers : .listing
    }

    private static func hashtags(in text: String) -> Set<String> {
        var tags: Set<String> = []
        for piece in text.lowercased().split(separator: "#", omittingEmptySubsequences: false).dropFirst() {
            tags.insert("#" + piece.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
        }
        return tags
    }

    /// Letters and digits alone: another space, sign or emoji is the same listing.
    private static func words(of text: String) -> String {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }
}
