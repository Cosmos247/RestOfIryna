//
//  ChatBot.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The bot of the players' group (`spec-chat-bot.md`): a program of its own
//  beside the game, with its own token and a database role that reads one view
//  (`CardStore`). The thanks of the group are all it writes (`ThanksBook`).
//
//  Not the game's bot, because the game's dispatcher does not tell a group from
//  a private chat: a command there would run as a move in the game.
//

import AsyncHTTPClient
import Fluent
import FluentPostgresDriver
import Foundation
@preconcurrency import Lingo
import Logging
import NIOPosix
import ROIContent
import ROITelegram
import SwiftDotenv
import SwiftTelegramBot

@main
enum ChatBot {

    static func main() async throws {
        LoggingSystem.bootstrap { label in
            var handler = StreamLogHandler.standardOutput(label: label)
            handler.logLevel = .info
            return handler
        }
        let logger = Logger(label: "ArtaniaChat")
        do {
            try await run(logger: logger)
        } catch {
            // `reflecting`: PostgresNIO hides the reason from the plain description.
            logger.critical("The chat bot stopped: \(String(reflecting: error))")
            throw error
        }
    }

    private static func run(logger: Logger) async throws {
        // The repository's root: `.env`, `Localizations/` and `content/data/`.
        let projectPath = ProcessInfo.processInfo.environment["ROI_PROJECT_PATH"]
            ?? FileManager.default.currentDirectoryPath
        try Dotenv.configure(atPath: "\(projectPath)/.env", overwrite: false)

        // The game's token here would split the game's updates between two processes.
        let token = try Env.get("CHAT_BOT_TOKEN")
        guard token != (try Env.get("TELEGRAM_BOT_TOKEN", default: "")) else {
            throw EnvError(message: "CHAT_BOT_TOKEN is the game's own token — the chat bot needs a bot of its own.")
        }

        let arena = try JSONDecoder().decode(ArenaFileDTO.self, from: Data(
            contentsOf: URL(fileURLWithPath: "\(projectPath)/content/data/arena.json")))

        let databases = Databases(threadPool: .singleton, on: MultiThreadedEventLoopGroup.singleton)
        databases.use(.postgres(configuration: SQLPostgresConfiguration(
            hostname: try Env.get("DB_HOST", default: "localhost"),
            port: Int(try Env.get("DB_PORT", default: "5432")) ?? 5432,
            // No fallback to the game's role: that one can write.
            username: try Env.get("CHAT_DB_USER"),
            password: try Env.get("CHAT_DB_PASSWORD"),
            database: try Env.get("DB_NAME"),
            tls: .disable
        )), as: .psql)
        let db = databases.database(.psql, logger: logger, on: MultiThreadedEventLoopGroup.singleton.any())!

        let lingo = try Lingo(rootPath: "\(projectPath)/Localizations", defaultLocale: "en")

        // HTTP/1.1, the timeouts and the limiter OFF: the reasons are in `configure`.
        var http = HTTPClient.Configuration(timeout: .init(connect: .seconds(10), read: .seconds(60)))
        http.httpVersion = .http1Only
        let httpClient = HTTPClient(eventLoopGroupProvider: .shared(MultiThreadedEventLoopGroup.singleton),
                                    configuration: http)
        let bot = try await TGBot(
            connectionType: .longpolling(),
            tgClient: HummingbirdTGClient(httpClient: httpClient, logger: logger),
            tgURI: TGBot.standardTGURL,
            botId: token,
            apiRequestLimitLongPolling: nil,
            log: logger
        )
        // Without its name the bot could not tell «/card@itself» from another bot's.
        let username = try await bot.getMe().username
        let cards = CardStore(db: db, arena: arena)
        let thanks = ThanksBook(db: db)
        let usernames = Usernames()

        // The one group whose members are named and greeted. Never learned from an
        // update: anybody can add a bot to a group of theirs.
        let groupRaw = try Env.get("CHAT_GROUP_ID", default: "")
        let group = Int64(groupRaw)
        guard group != nil || groupRaw.isEmpty else { throw EnvError(message: "CHAT_GROUP_ID is not a number.") }
        func topicNumber(_ key: String) throws -> Int? {
            let raw = try Env.get(key, default: "")
            guard let number = Int(raw) else {
                guard raw.isEmpty else { throw EnvError(message: "\(key) is not a number.") }
                return nil
            }
            return number
        }
        let topic = try topicNumber("CHAT_WELCOME_TOPIC")
        let marketTopic = try topicNumber("CHAT_MARKET_TOPIC")
        let tags = group.map { NameTags(bot: bot, group: $0, cards: cards, usernames: usernames, logger: logger) }
        let words: @Sendable (String, [String: String]) -> String = {
            lingo.localize($0, locale: ChatBotDispatcher.locale, interpolations: $1)
        }
        let greeter = group.map { Greeter(bot: bot, group: $0, topic: topic, cards: cards, logger: logger, words: words) }
        var market: MarketWatch?
        if let group, let marketTopic {
            market = MarketWatch(bot: bot, group: group, topic: marketTopic, logger: logger, words: words)
        }
        if group == nil { logger.warning("[CHAT] CHAT_GROUP_ID is not set: /card alone, no names and no greetings") }

        try await bot.add(dispatcher: ChatBotDispatcher(bot: bot, username: username, group: group, welcomeTopic: topic,
                                                         cards: cards, thanks: thanks, usernames: usernames, tags: tags, greeter: greeter, market: market,
                                                         lingo: lingo, logger: logger))
        try await bot.start()
        PollWatchdog.start(logger: logger)
        logger.info("[CHAT] running as @\(username ?? "unknown")")

        if let tags { Task.detached { await tags.sweepForever() } }

        let commands = [TGBotCommand(command: ChatCommand.card.rawValue,
                                     description: lingo.localize("chatbot.cmd.card", locale: ChatBotDispatcher.locale))]
        _ = try? await bot.setMyCommands(params: TGSetMyCommandsParams(commands: commands))

        // Nothing else holds the process open.
        while true { try await Task.sleep(for: .seconds(3600)) }
    }
}

final class ChatBotDispatcher: TGDefaultDispatcher, @unchecked Sendable {

    /// The group speaks Ukrainian, and a card is read by all of it.
    static let locale = "uk"

    /// Telegram keeps updates for a stopped bot; a command this old is not answered.
    private static let staleAfter: TimeInterval = 10 * 60

    private let username: String?
    private let group: Int64?
    private let welcomeTopic: Int?
    private let cards: CardStore
    private let thanks: ThanksBook
    private let usernames: Usernames
    private let tags: NameTags?
    private let greeter: Greeter?
    private let market: MarketWatch?
    private let lingo: Lingo
    private let logger: Logger

    init(bot: TGBot, username: String?, group: Int64?, welcomeTopic: Int?, cards: CardStore, thanks: ThanksBook,
         usernames: Usernames, tags: NameTags?, greeter: Greeter?, market: MarketWatch?, lingo: Lingo, logger: Logger) {
        self.username = username
        self.group = group
        self.welcomeTopic = welcomeTopic
        self.cards = cards
        self.thanks = thanks
        self.usernames = usernames
        self.tags = tags
        self.greeter = greeter
        self.market = market
        self.lingo = lingo
        self.logger = logger
        super.init(bot: bot, logger: logger)
    }

    override func handle() async {
        await add(TGBaseHandler({ [weak self] update in
            guard let self, let message = update.message,
                  Date().timeIntervalSince1970 - Double(message.date) < Self.staleAfter else { return }
            if message.chat.id == self.group {
                for person in [message.from].compactMap({ $0 }) + (message.newChatMembers ?? []) { await self.usernames.learn(person) }
            }
            if let joined = message.newChatMembers, message.chat.id == self.group {
                let people = joined.filter { !$0.isBot }
                // The tag first: the greeting waits for others.
                for member in people { await self.tags?.joined(member.id) }
                await self.greeter?.joined(people)
                return
            }
            if let market = self.market, market.holds(message) {
                await market.watch(message)
                return
            }
            guard let command = ChatCommand.parse(message.text, botUsername: self.username) else {
                await self.noteThanks(in: message)
                return
            }
            // How the owner finds the numbers for `.env`.
            if self.group == nil || self.welcomeTopic == nil || self.market == nil, message.chat.type != .private {
                self.logger.info("[CHAT] a command from group \(message.chat.id), topic \(message.messageThreadId ?? 0)")
            }
            switch command {
            case .start:
                // The greeting is for a private chat; in the group it would be noise.
                guard message.chat.type == .private else { return }
                await self.reply(self.lingo.localize("chatbot.start", locale: Self.locale), to: message)
            case .card:
                await self.reply(await self.card(for: message), to: message)
            }
        }))
    }

    /// The sender's own card, or — when the command answers a player's message —
    /// that player's (the owner, 2026-12-22).
    private func card(for message: TGMessage) async -> String {
        let answered = Self.answered(by: message)
        let author = answered ?? message
        let missing = answered == nil ? "chatbot.card.unknown" : "chatbot.card.unknown_other"
        // An administrator writing as the group, or a channel: Telegram hides who it is.
        guard author.senderChat == nil, let sender = author.from, !sender.isBot else {
            return lingo.localize(answered == nil ? "chatbot.card.anonymous" : missing, locale: Self.locale)
        }
        do {
            guard let card = try await cards.card(telegramId: sender.id) else {
                return lingo.localize(missing, locale: Self.locale)
            }
            return card.text { self.lingo.localize($0, locale: Self.locale, interpolations: $1) }
        } catch {
            logger.error("[CHAT] could not read a card: \(String(reflecting: error))")
            return lingo.localize("chatbot.card.failed", locale: Self.locale)
        }
    }

    // MARK: - Thanks

    /// Counts a thanks given as an answer or by a tag (`spec-chat-bot.md` §3.8) and says
    /// so. One that does not count is passed over in silence. The players' own group
    /// alone: in another, anybody could thank themselves famous.
    private func noteThanks(in message: TGMessage) async {
        guard message.chat.id == group, ChatThanks.isThanks(message.text ?? message.caption),
              message.senderChat == nil, let from = message.from, !from.isBot,
              let thanked = await whomIsThanked(in: message, by: from) else { return }
        do {
            guard let noted = try await thanks.note(from: from.id, to: thanked.id, message: thanked.deed.messageId,
                                                    at: Date(timeIntervalSince1970: Double(message.date))) else { return }
            await reply(ChatThanks.text(nickname: noted.nickname, count: noted.count) {
                self.lingo.localize($0, locale: Self.locale, interpolations: $1)
            }, to: message, under: thanked.deed)
        } catch {
            logger.error("[CHAT] could not note a thanks: \(String(reflecting: error))")
        }
    }

    /// The author of the message answered: the deed is that message, and the bot's line
    /// goes under it, so that its author is the one Telegram tells. Otherwise the FIRST
    /// tag: the deed is the thanks itself, and the tag has told them already.
    private func whomIsThanked(in message: TGMessage, by from: TGUser) async -> (id: Int64, deed: TGMessage)? {
        if let answered = Self.answered(by: message), answered.from?.id != from.id {
            guard answered.senderChat == nil, let to = answered.from else { return nil }
            return (to.id, answered)
        }
        let tag = (message.entities ?? message.captionEntities ?? [])
            .filter { $0.type == .mention || $0.type == .textMention }.min { $0.offset < $1.offset }
        guard let tag, let name = ChatThanks.thankedTag(in: message.text ?? message.caption, at: tag.offset,
                                                        length: tag.length) else { return nil }
        // Somebody without a username is tagged by their account.
        guard let id = tag.type == .textMention ? tag.user?.id : await usernames.id(of: name) else { return nil }
        return (id, message)
    }

    /// The message a person answered. In a topic Telegram marks EVERY plain
    /// message as an answer to the one that opened the topic; that is no answer.
    /// An answer to a bot (its card, its greeting) asks for one's own card.
    private static func answered(by message: TGMessage) -> TGMessage? {
        guard let target = message.replyToMessage, target.forumTopicCreated == nil,
              target.messageId != message.messageThreadId else { return nil }
        if target.senderChat == nil, target.from?.isBot == true { return nil }
        return target
    }

    /// In the topic `message` was written in, under it — or under `target`, another
    /// message there.
    private func reply(_ text: String, to message: TGMessage, under target: TGMessage? = nil) async {
        do {
            _ = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(message.chat.id),
                messageThreadId: message.isTopicMessage == true ? message.messageThreadId : nil,
                text: text,
                parseMode: .html,
                replyParameters: TGReplyParameters(messageId: (target ?? message).messageId, allowSendingWithoutReply: true)
            ))
        } catch {
            logger.error("[CHAT] could not answer in \(message.chat.id): \(error)")
        }
    }
}
