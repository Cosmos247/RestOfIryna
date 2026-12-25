//
//  Greeter.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  Greets whoever joins the group (`spec-chat-bot.md` §3.6). People who come by
//  a link arrive one update each, so the first of them waits a few seconds for
//  the others and they are greeted together. Which text: `ChatGreeting`.
//  Nothing is stored: the last text is remembered until a restart.
//

import Foundation
import Logging
import ROIContent
import ROITelegram
import SwiftTelegramBot

actor Greeter {
    private static let gathers: Duration = .seconds(10)

    private let bot: TGBot
    private let group: Int64
    private let topic: Int?
    private let cards: CardStore
    private let words: @Sendable (_ key: String, _ values: [String: String]) -> String
    private let logger: Logger

    /// Joined and not greeted yet, in order.
    private var waiting: [TGUser] = []
    private var last: ChatGreeting.Kind?

    init(bot: TGBot, group: Int64, topic: Int?, cards: CardStore, logger: Logger,
         words: @escaping @Sendable (_ key: String, _ values: [String: String]) -> String) {
        self.bot = bot
        self.group = group
        self.topic = topic
        self.cards = cards
        self.logger = logger
        self.words = words
    }

    func joined(_ members: [TGUser]) async {
        let isFirst = waiting.isEmpty
        for member in members where !waiting.contains(where: { $0.id == member.id }) { waiting.append(member) }
        guard isFirst, !waiting.isEmpty else { return }
        try? await Task.sleep(for: Self.gathers)
        let everybody = waiting
        waiting = []
        for start in stride(from: 0, to: everybody.count, by: ChatGreeting.namesInOne) {
            await greet(Array(everybody[start..<min(start + ChatGreeting.namesInOne, everybody.count)]))
        }
    }

    private func greet(_ members: [TGUser]) async {
        let greeting: ChatGreeting
        if members.count == 1 {
            let newcomer = ChatGreeting.Newcomer(name: members[0].firstName, card: await card(of: members[0].id))
            var random = SystemRandomNumberGenerator()
            greeting = .choose(for: newcomer, members: await count(), at: Date(), last: last, using: &random)
        } else {
            greeting = .several(members.map(\.firstName))
        }
        last = greeting.kind
        do {
            _ = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(group), messageThreadId: topic, text: greeting.text(words), parseMode: .html))
        } catch {
            logger.error("[CHAT] could not greet \(members.count) newcomer(s): \(error)")
        }
    }

    // Without either of these there is still a greeting, only a plainer one.

    private func card(of id: Int64) async -> GovernorCard? {
        do { return try await cards.card(telegramId: id) } catch {
            logger.error("[CHAT] could not read a newcomer's card: \(String(reflecting: error))")
            return nil
        }
    }

    private func count() async -> Int? {
        do { return try await bot.getChatMemberCount(params: TGGetChatMemberCountParams(chatId: .chat(group))) } catch {
            logger.error("[CHAT] could not count the group: \(error)")
            return nil
        }
    }
}
