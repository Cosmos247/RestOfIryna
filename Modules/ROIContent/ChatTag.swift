//
//  ChatTag.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  A player's game name as Telegram's member tag (`spec-chat-bot.md` §3.4): at
//  most 16 characters and no emoji, where a nickname may have 20 and one at each
//  end. A long name loses whole words from its end first; a single word that is
//  still too long is cut.
//

public enum ChatTag {
    public static let maxLength = 16

    /// nil when nothing is left to show.
    public static func from(nickname: String) -> String? {
        let name = PlayerNameRules.coreName(nickname)
        guard name.count > maxLength else { return name.isEmpty ? nil : name }
        var words = name.split(separator: " ")
        while words.count > 1, words.joined(separator: " ").count > maxLength { words.removeLast() }
        return String(words.joined(separator: " ").prefix(maxLength))
    }
}
