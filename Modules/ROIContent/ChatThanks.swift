//
//  ChatThanks.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  Thanks in the players' group (`spec-chat-bot.md` §3.8): what counts as one, and
//  the line that answers it. The words are the chat's own: the owner's export of
//  the talk topic (12-25) held 200 thanks, and these forms are all of them.
//  Whose thanks reach whom, and how often, is the database's to say (`ThanksBook`).
//

import Foundation

public enum ChatThanks {
    /// A good deed is a message: one person thanks for it once, and any number of
    /// people may. Help often takes several messages, so the same two people wait this
    /// long between thanks. In the chat's own history the gaps between two of them are
    /// under half an hour (the same help) or over an hour and a half (another one).
    public static let pause: TimeInterval = 60 * 60

    /// «дякую» however long it is drawn out, «дякуємо», «дяка», «дяк», «мерсі»,
    /// «спасибі» in its spellings and «спс». Not «вдячні»: here that is a request
    /// («будемо вдячні за…»).
    private static let forms = #"(?<!\p{L})(дяк(а|у+ю+|у+ю*єм+о+)?|мерс[іи]|с?пас[иіы]б\p{L}*|спс)(?!\p{L})"#
    /// «ні, дякую» declines an offer; «чи ні? Дякую» does not.
    private static let refusal = #"(?<!\p{L})(ні|не|нє)[,\s]+"# + forms

    public static func isThanks(_ text: String?) -> Bool {
        guard let text = text?.lowercased() else { return false }
        return text.replacingOccurrences(of: refusal, with: " ", options: .regularExpression)
            .range(of: forms, options: .regularExpression) != nil
    }

    /// The tag a message thanks, given as Telegram gives it: a stretch of UTF-16. nil
    /// when its own line holds no thanks — a question that opens with a name and ends in
    /// «Дякую.» thanks nobody.
    public static func thankedTag(in text: String?, at offset: Int, length: Int) -> String? {
        guard let text, offset >= 0, length > 0,
              let start = text.utf16.index(text.startIndex, offsetBy: offset, limitedBy: text.endIndex),
              let end = text.utf16.index(start, offsetBy: length, limitedBy: text.endIndex),
              isThanks(String(text[text.lineRange(for: start..<end)])) else { return nil }
        return String(text[start..<end])
    }

    /// 10, 25, 50, 100 and every hundred after.
    static func isRound(_ count: Int) -> Bool {
        [10, 25, 50].contains(count) || (count > 0 && count.isMultiple(of: 100))
    }

    /// HTML, for the group: whom, and how many they have with this one.
    public static func text(nickname: String, count: Int, _ words: GovernorCard.Words) -> String {
        let values = ["name": TelegramHTML.escaped(nickname), "count": "\(count)"]
        return isRound(count) ? "🎉 " + words("chatbot.thanks.round", values) : "🤝 " + words("chatbot.thanks", values)
    }
}
