//
//  MarketRules.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The one rule the chat bot holds in the group's «Базар» topic
//  (`spec-chat-bot.md` §3.7): a post carries one of three tags. Repeats, the
//  amount and the price, fraud and real money are people's to judge (the owner,
//  2026-12-22).
//

public enum MarketRules {
    private static let tags: Set<String> = ["#куплю", "#продам", "#обмін"]

    public static func isListing(_ text: String?) -> Bool {
        guard let text else { return false }
        return text.lowercased().split(separator: "#", omittingEmptySubsequences: false).dropFirst().contains { piece in
            tags.contains("#" + piece.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
        }
    }
}
