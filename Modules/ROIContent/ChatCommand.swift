//
//  ChatCommand.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The chat bot's reading of a message (`spec-chat-bot.md`): which of its
//  commands it is, if any. In a group a command may name its bot
//  («/card@SomeBot»), and one that names another bot is not ours.
//
//  The card also answers to a plain word (the owner, 2026-12-25): Telegram's apps
//  put the bot's name after a command picked from the list, and nothing after a
//  word. The word is the WHOLE message, so talk about cards wakes nobody.
//

import Foundation

public enum ChatCommand: String, CaseIterable, Sendable {
    case start
    case card

    static let cardWord = "картка"

    /// nil for anything that is neither a command of this bot's nor its word.
    /// `botUsername` is nil while the bot does not know its own name — then a
    /// command that names a bot is left alone rather than answered for somebody else.
    public static func parse(_ text: String?, botUsername: String?) -> ChatCommand? {
        if text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == cardWord { return .card }
        guard let word = text?.split(whereSeparator: \.isWhitespace).first, word.hasPrefix("/") else { return nil }
        let parts = word.dropFirst().split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard let own = botUsername, parts[1].lowercased() == own.lowercased() else { return nil }
        }
        return parts.first.flatMap { ChatCommand(rawValue: $0.lowercased()) }
    }
}
