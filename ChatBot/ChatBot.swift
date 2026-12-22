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
        try await bot.add(dispatcher: ChatBotDispatcher(bot: bot, username: username,
                                                         cards: CardStore(db: db, arena: arena), lingo: lingo, logger: logger))
        try await bot.start()
        PollWatchdog.start(logger: logger)
        logger.info("[CHAT] running as @\(username ?? "unknown")")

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
    private let cards: CardStore
    private let lingo: Lingo
    private let logger: Logger

    init(bot: TGBot, username: String?, cards: CardStore, lingo: Lingo, logger: Logger) {
        self.username = username
        self.cards = cards
        self.lingo = lingo
        self.logger = logger
        super.init(bot: bot, logger: logger)
    }

    override func handle() async {
        await add(TGBaseHandler({ [weak self] update in
            guard let self, let message = update.message,
                  let command = ChatCommand.parse(message.text, botUsername: self.username),
                  Date().timeIntervalSince1970 - Double(message.date) < Self.staleAfter else { return }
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

    /// The sender's own card: found by the Telegram account, so nobody can open another's.
    private func card(for message: TGMessage) async -> String {
        // An administrator writing as the group, or a channel: Telegram hides who it is.
        guard message.senderChat == nil, let sender = message.from, !sender.isBot else {
            return lingo.localize("chatbot.card.anonymous", locale: Self.locale)
        }
        do {
            guard let card = try await cards.card(telegramId: sender.id) else {
                return lingo.localize("chatbot.card.unknown", locale: Self.locale)
            }
            return card.text { self.lingo.localize($0, locale: Self.locale, interpolations: $1) }
        } catch {
            logger.error("[CHAT] could not read a card: \(String(reflecting: error))")
            return lingo.localize("chatbot.card.failed", locale: Self.locale)
        }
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
