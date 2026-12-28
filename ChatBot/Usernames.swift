//
//  Usernames.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 26.12.2026.
//
//  Whose `@username` is whose, for a thanks given by a tag (`spec-chat-bot.md`
//  §3.8): Telegram hands a bot the name alone and looks nobody up by it. Learned
//  from the names' sweep and from everybody who writes; kept in memory only.
//

import SwiftTelegramBot

actor Usernames {
    private var ids: [String: Int64] = [:]
    private var names: [Int64: String] = [:]

    /// The latest name wins, on both sides: people change them and take over old ones.
    func learn(_ user: TGUser) {
        let name = user.username?.lowercased()
        guard names[user.id] != name else { return }
        if let old = names[user.id], ids[old] == user.id { ids[old] = nil }
        names[user.id] = name
        if let name { ids[name] = user.id }
    }

    /// `tag` is «@name», in any case of letters.
    func id(of tag: String) -> Int64? {
        ids[tag.drop { $0 == "@" }.lowercased()]
    }
}
