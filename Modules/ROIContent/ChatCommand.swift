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

public enum ChatCommand: String, CaseIterable, Sendable {
    case start
    case card

    /// nil for anything that is not a command of this bot's. `botUsername` is
    /// nil while the bot does not know its own name — then a command that names
    /// a bot is left alone rather than answered for somebody else.
    public static func parse(_ text: String?, botUsername: String?) -> ChatCommand? {
        guard let word = text?.split(whereSeparator: \.isWhitespace).first, word.hasPrefix("/") else { return nil }
        let parts = word.dropFirst().split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard let own = botUsername, parts[1].lowercased() == own.lowercased() else { return nil }
        }
        return parts.first.flatMap { ChatCommand(rawValue: $0.lowercased()) }
    }
}
