//
//  ChatBot.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The bot of the players' group (`spec-chat-bot.md`): a program of its own
//  beside the game, with its own token and a database role that reads one view
//  (`CardStore`). It writes nothing to the database.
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
        let tags = group.map { NameTags(bot: bot, group: $0, cards: cards, logger: logger) }
        var market: MarketWatch?
        if let group, let marketTopic {
            market = MarketWatch(bot: bot, group: group, topic: marketTopic, logger: logger) {
                lingo.localize($0, locale: ChatBotDispatcher.locale, interpolations: $1)
            }
        }
        if group == nil { logger.warning("[CHAT] CHAT_GROUP_ID is not set: /card alone, no names and no greetings") }

        try await bot.add(dispatcher: ChatBotDispatcher(bot: bot, username: username, group: group, welcomeTopic: topic,
                                                         cards: cards, tags: tags, market: market, lingo: lingo, logger: logger))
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
    private let tags: NameTags?
    private let market: MarketWatch?
    private let lingo: Lingo
    private let logger: Logger

    init(bot: TGBot, username: String?, group: Int64?, welcomeTopic: Int?, cards: CardStore, tags: NameTags?,
         market: MarketWatch?, lingo: Lingo, logger: Logger) {
        self.username = username
        self.group = group
        self.welcomeTopic = welcomeTopic
        self.cards = cards
        self.tags = tags
        self.market = market
        self.lingo = lingo
        self.logger = logger
        super.init(bot: bot, logger: logger)
    }

    override func handle() async {
        await add(TGBaseHandler({ [weak self] update in
            guard let self, let message = update.message,
                  Date().timeIntervalSince1970 - Double(message.date) < Self.staleAfter else { return }
            if let joined = message.newChatMembers, message.chat.id == self.group {
                for member in joined where !member.isBot { await self.welcome(member) }
                return
            }
            if let market = self.market, market.holds(message) {
                await market.watch(message)
                return
            }
            guard let command = ChatCommand.parse(message.text, botUsername: self.username) else { return }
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

    /// The message a person answered. In a topic Telegram marks EVERY plain
    /// message as an answer to the one that opened the topic; that is no answer.
    /// An answer to a bot (its card, its greeting) asks for one's own card.
    private static func answered(by message: TGMessage) -> TGMessage? {
        guard let target = message.replyToMessage, target.forumTopicCreated == nil,
              target.messageId != message.messageThreadId else { return nil }
        if target.senderChat == nil, target.from?.isBot == true { return nil }
        return target
    }

    // MARK: - Newcomers

    /// One greeting for everybody, by their Telegram name (the owner's words,
    /// 2026-12-22); a player gets the game's name beside theirs as well.
    private func welcome(_ member: TGUser) async {
        guard let group else { return }
        let text = "👋 " + lingo.localize("chatbot.welcome", locale: Self.locale,
                                         interpolations: ["name": TelegramHTML.escaped(member.firstName)])
        do {
            _ = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(group), messageThreadId: welcomeTopic, text: text, parseMode: .html))
        } catch {
            logger.error("[CHAT] could not greet a newcomer: \(error)")
        }
        await tags?.joined(member.id)
    }

    /// Under the command itself, in the topic it was written in.
    private func reply(_ text: String, to message: TGMessage) async {
        do {
            _ = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(message.chat.id),
                messageThreadId: message.isTopicMessage == true ? message.messageThreadId : nil,
                text: text,
                parseMode: .html,
                replyParameters: TGReplyParameters(messageId: message.messageId, allowSendingWithoutReply: true)
            ))
        } catch {
            logger.error("[CHAT] could not answer in \(message.chat.id): \(error)")
        }
    }
}
