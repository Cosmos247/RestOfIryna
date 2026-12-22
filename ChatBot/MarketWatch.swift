//
//  MarketWatch.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  Keeps the group's «Базар» topic to listings (`spec-chat-bot.md` §3.7,
//  `MarketRules`): what is not one is deleted, and a word of explanation stands
//  in its place for half a minute. Administrators are never touched, nor anything
//  posted while the bot was not running. In doubt the post stays: without the
//  list of administrators nothing is judged.
//

import Foundation
import Logging
import ROIContent
import ROITelegram
import SwiftTelegramBot

actor MarketWatch {
    private static let noticeStands: Duration = .seconds(30)
    private static let administratorsKnownFor: TimeInterval = 10 * 60
    /// An album is several messages and its caption sits on one of them.
    private static let albumGathers: Duration = .seconds(3)

    private let bot: TGBot
    private let group: Int64
    let topic: Int
    private let words: @Sendable (_ key: String, _ values: [String: String]) -> String
    private let logger: Logger
    private let startedAt = Date()

    private var rules = MarketRules()
    private var administrators: (ids: Set<Int64>, readAt: Date)?
    /// Album → whether its caption was a listing that stays.
    private var albums: [String: Bool] = [:]
    /// Author → when they were last told, so a burst earns one notice.
    private var told: [Int64: Date] = [:]

    init(bot: TGBot, group: Int64, topic: Int, logger: Logger,
         words: @escaping @Sendable (_ key: String, _ values: [String: String]) -> String) {
        self.bot = bot
        self.group = group
        self.topic = topic
        self.logger = logger
        self.words = words
    }

    /// True when the post was judged — a member's post in the topic, which then
    /// gets no other answer. False hands it on: a service message, an
    /// administrator, or a post older than this run.
    func judges(_ message: TGMessage) async -> Bool {
        guard message.chat.id == group, message.isTopicMessage == true, message.messageThreadId == topic,
              Self.isPost(message), Double(message.date) >= startedAt.timeIntervalSince1970 else { return false }
        // Written as the group itself (an anonymous administrator) or by its channel.
        if message.isAutomaticForward == true || message.senderChat?.id == group { return false }
        guard let author = message.from else { return false }
        // Someone writing as a channel arrives under a bot's name.
        guard message.senderChat != nil || !author.isBot else { return false }
        guard let known = await currentAdministrators(), !known.contains(author.id) else { return false }

        let text = message.text ?? message.caption
        if let album = message.mediaGroupId, text == nil {
            try? await Task.sleep(for: Self.albumGathers)
            if albums[album] != true { await remove(message, author: author, because: "chatbot.market.not_listing") }
            return true
        }

        let verdict = rules.judge(text, by: message.senderChat?.id ?? author.id, at: Date())
        if let album = message.mediaGroupId {
            if albums.count > 500 { albums.removeAll() }
            albums[album] = verdict == .listing || verdict == .listingWithoutNumbers
        }
        switch verdict {
        case .listing: break
        case .listingWithoutNumbers: await tell(author, "chatbot.market.no_numbers")
        case .notAListing: await remove(message, author: author, because: "chatbot.market.not_listing")
        case .duplicate: await remove(message, author: author, because: "chatbot.market.duplicate")
        }
        return true
    }

    /// Something a person posted; a pin, a renamed topic and the like are not.
    private static func isPost(_ m: TGMessage) -> Bool {
        m.text != nil || m.caption != nil || m.photo != nil || m.video != nil || m.animation != nil
            || m.sticker != nil || m.voice != nil || m.videoNote != nil || m.audio != nil || m.document != nil
            || m.poll != nil || m.location != nil || m.contact != nil || m.dice != nil || m.story != nil
    }

    private func currentAdministrators() async -> Set<Int64>? {
        if let known = administrators, Date().timeIntervalSince(known.readAt) < Self.administratorsKnownFor { return known.ids }
        do {
            let members = try await bot.getChatAdministrators(params: TGGetChatAdministratorsParams(chatId: .chat(group)))
            var ids: Set<Int64> = []
            for member in members {
                switch member {
                case .chatMemberOwner(let value): ids.insert(value.user.id)
                case .chatMemberAdministrator(let value): ids.insert(value.user.id)
                default: break
                }
            }
            administrators = (ids, Date())
            return ids
        } catch {
            logger.error("[MARKET] could not read the administrators: \(error)")
            return administrators?.ids
        }
    }

    private func remove(_ message: TGMessage, author: TGUser, because key: String) async {
        do {
            _ = try await bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(group), messageId: message.messageId))
        } catch {
            // Without the right to delete there is nothing to explain.
            logger.error("[MARKET] could not delete \(message.messageId): \(error)")
            return
        }
        await tell(author, key)
    }

    /// Names the author with a link, so Telegram tells them; gone in `noticeStands`.
    private func tell(_ author: TGUser, _ key: String) async {
        let now = Date()
        told = told.filter { now.timeIntervalSince($0.value) < 60 }
        guard told[author.id] == nil else { return }
        told[author.id] = now
        let name = "<a href=\"tg://user?id=\(author.id)\"><b>\(TelegramHTML.escaped(author.firstName))</b></a>"
        var values = ["name": name]
        if key == "chatbot.market.duplicate" { values["hours"] = "\(MarketRules.repeatAfterHours)" }
        do {
            let notice = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(group), messageThreadId: topic, text: "📜 " + words(key, values), parseMode: .html))
            let (bot, group) = (bot, group)
            Task.detached {
                try? await Task.sleep(for: Self.noticeStands)
                _ = try? await bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(group), messageId: notice.messageId))
            }
        } catch {
            logger.error("[MARKET] could not explain: \(error)")
        }
    }
}
