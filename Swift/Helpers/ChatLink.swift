//
//  ChatLink.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  «💬 Чат гри» — the players' chat as the last line of a screen: the capital's
//  square (2026-12-15), and since 2026-12-23, on the owner's pick, both streets,
//  the tavern's and the market's first screens and the restart notice. The address
//  is one key, `chat.url`, which the guide's «report» page links too.
//
//  A screen sent as TEXT must turn the link preview off, or Telegram draws the
//  chat's card under it: `sendCachedPhoto`'s text fallback does, and an edit
//  passes `linkPreview: false`.
//

import Foundation
import Lingo

enum ChatLink {

    /// `text` with the link under it — as it was while `chat.url` holds no https
    /// address (a missing key reads as the key itself).
    static func under(_ text: String, lingo: Lingo, locale: String) -> String {
        let url = lingo.localize("chat.url", locale: locale)
        guard url.hasPrefix("https://") else { return text }
        return text + "\n\n" + lingo.localize("capital.chat_link", locale: locale,
                                              interpolations: ["url": TelegramHTML.escaped(url)])
    }
}
