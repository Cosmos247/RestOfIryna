//
//  ChatGreeting.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  Which greeting a newcomer to the players' group gets (`spec-chat-bot.md`
//  §3.6): the owner's ten texts, chosen by what is known the moment somebody
//  joins. The most particular circumstance speaks, and never the same text twice
//  in a row — then the next circumstance does. Choosing and wording only: the
//  chat bot's `Greeter` gathers the people and sends.
//

import Foundation

public struct ChatGreeting: Sendable, Equatable {
    /// `(key, values)` → the line in the group's language.
    public typealias Words = (_ key: String, _ values: [String: String]) -> String

    public enum Kind: String, CaseIterable, Sendable {
        // For anybody; `chat` is the first greeting the bot had.
        case chat, scribe, guards
        // For somebody who already plays.
        case beginner, veteran, farWalker
        // For the hour.
        case night, morning
        // For the group itself.
        case several, round

        public var key: String {
            switch self {
            case .chat: "chatbot.welcome"
            case .guards: "chatbot.welcome.guard"
            case .farWalker: "chatbot.welcome.far_walker"
            default: "chatbot.welcome.\(rawValue)"
            }
        }

        /// Put on here: Lingo drops a `%{…}` after a two-unit emoji.
        var icon: String {
            switch self {
            case .chat: "👋"
            case .scribe: "📜"
            case .guards: "🏰"
            case .beginner: "🌱"
            case .veteran: "⚔️"
            case .farWalker: "🌲"
            case .night: "🌙"
            case .morning: "🌅"
            case .several: "👥"
            case .round: "🎉"
            }
        }
    }

    public struct Newcomer: Sendable {
        /// The name in Telegram, as typed there.
        public let name: String
        /// nil for somebody who does not play.
        public let card: GovernorCard?

        public init(name: String, card: GovernorCard?) {
            self.name = name
            self.card = card
        }
    }

    // The bounds are the build's own; the owner was not asked about them.
    public static let beginnerUpTo = 5
    public static let veteranFrom = 15
    public static let farFromKm = 25
    public static let roundEvery = 50
    static let nightHours: Set<Int> = [23, 0, 1, 2, 3, 4]
    static let morningHours: Set<Int> = [5, 6, 7, 8]
    /// The kingdom's clock (`tuning/time.json` → `dayTimeZoneId`; the chat bot
    /// does not load the tuning).
    static let timeZoneId = "Europe/Kyiv"
    /// Names in one message; a bigger crowd takes several.
    public static let namesInOne = 10

    public let kind: Kind
    let values: [String: String]

    /// `members` is the group's count with them in it, nil when it is not known.
    public static func choose(for newcomer: Newcomer, members: Int?, at date: Date, last: Kind?,
                              using random: inout some RandomNumberGenerator) -> ChatGreeting {
        var values = ["name": TelegramHTML.escaped(newcomer.name)]
        let tiers = [
            members.map { $0 > 0 && $0.isMultiple(of: roundEvery) } == true ? [.round] : [],
            newcomer.card.map(kinds(forPlayer:)) ?? [],
            kinds(atHour: hour(of: date)),
            [Kind.chat, .scribe, .guards],
        ]
        let kind = tiers.lazy.map { $0.filter { $0 != last } }.first { !$0.isEmpty }?
            .randomElement(using: &random) ?? .chat
        switch kind {
        case .beginner: values["estate"] = TelegramHTML.escaped(newcomer.card?.estateName ?? "")
        case .veteran: values["level"] = "\(newcomer.card?.level ?? 0)"
        case .farWalker: values["km"] = "\(newcomer.card?.deepestKm ?? 0)"
        case .round: values["count"] = "\(members ?? 0)"
        default: break
        }
        return ChatGreeting(kind: kind, values: values)
    }

    /// One text for people who joined together.
    public static func several(_ names: [String]) -> ChatGreeting {
        ChatGreeting(kind: .several, values: [
            "names": names.map { "<b>\(TelegramHTML.escaped($0))</b>" }.joined(separator: ", "),
        ])
    }

    /// HTML, for the group.
    public func text(_ words: Words) -> String {
        "\(kind.icon) \(words(kind.key, values))"
    }

    private static func kinds(forPlayer card: GovernorCard) -> [Kind] {
        if card.level <= beginnerUpTo { return [.beginner] }
        return (card.level >= veteranFrom ? [.veteran] : []) + (card.deepestKm >= farFromKm ? [.farWalker] : [])
    }

    private static func kinds(atHour hour: Int) -> [Kind] {
        if nightHours.contains(hour) { return [.night] }
        return morningHours.contains(hour) ? [.morning] : []
    }

    private static func hour(of date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneId) ?? .current
        return calendar.component(.hour, from: date)
    }
}
