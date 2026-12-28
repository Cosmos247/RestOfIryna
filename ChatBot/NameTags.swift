//
//  NameTags.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  The game's names beside the players' own in the group (`spec-chat-bot.md`
//  §3.4). A sweep goes over every registered player at boot and once an hour, so
//  a new name in the game reaches the group within the hour; a player who joins
//  is tagged at once. Every player is named — no command takes it off (the
//  owner, 2026-12-22).
//
//  Nothing is stored: Telegram itself says what tag a member wears.
//

import Foundation
import Logging
import ROIContent
import ROITelegram
import SwiftTelegramBot

actor NameTags {
    private enum Standing { case member(tag: String?), administrator, absent }

    private static let sweepEvery: Duration = .seconds(3600)
    private static let pace: Duration = .milliseconds(300)

    private let bot: TGBot
    private let group: Int64
    private let cards: CardStore
    private let usernames: Usernames
    private let logger: Logger
    /// The tag each player is known to wear.
    private var worn: [Int64: String] = [:]
    /// Players the group does not hold, and its administrators, whom Telegram
    /// lets no bot tag: not asked about again until a restart or a join.
    private var untaggable: Set<Int64> = []

    init(bot: TGBot, group: Int64, cards: CardStore, usernames: Usernames, logger: Logger) {
        self.bot = bot
        self.group = group
        self.cards = cards
        self.usernames = usernames
        self.logger = logger
    }

    // MARK: - The sweep

    func sweepForever() async {
        while !Task.isCancelled {
            await sweep()
            try? await Task.sleep(for: Self.sweepEvery)
        }
    }

    private func sweep() async {
        let players: [CardStore.Player]
        do { players = try await cards.players() } catch {
            logger.error("[TAGS] could not read the players: \(String(reflecting: error))")
            return
        }
        var set = 0
        for player in players where !untaggable.contains(player.telegramId) {
            guard let tag = ChatTag.from(nickname: player.nickname), worn[player.telegramId] != tag else { continue }
            do {
                if try await put(tag, on: player.telegramId) { set += 1 }
            } catch let error as TelegramAPIError where error.code == 429 {
                logger.warning("[TAGS] Telegram asks to slow down; the rest waits for the next sweep")
                break
            } catch let error as TelegramAPIError where error.message.contains("rights") || Self.isAboutTheGroup(error) {
                logger.error("[TAGS] the bot is not an administrator who manages tags in group \(group): \(error)")
                break
            } catch {
                logger.error("[TAGS] \(player.telegramId): \(error)")
            }
            try? await Task.sleep(for: Self.pace)
        }
        if set > 0 { logger.info("[TAGS] \(set) name(s) set") }
    }

    // MARK: - One player

    /// They have just joined; somebody who does not play is left as they are.
    func joined(_ id: Int64) async {
        untaggable.remove(id)
        worn[id] = nil
        do {
            guard let nickname = try await cards.card(telegramId: id)?.nickname,
                  let tag = ChatTag.from(nickname: nickname) else { return }
            _ = try await put(tag, on: id)
        } catch {
            logger.error("[TAGS] \(id) joined: \(String(reflecting: error))")
        }
    }

    /// True when the tag was changed.
    private func put(_ tag: String, on id: Int64) async throws -> Bool {
        switch try await standing(of: id) {
        case .administrator, .absent:
            untaggable.insert(id)
            return false
        case .member(let current):
            if current != tag {
                _ = try await bot.setChatMemberTag(params: TGSetChatMemberTagParams(chatId: .chat(group), userId: id, tag: tag))
            }
            worn[id] = tag
            return current != tag
        }
    }

    /// By the `status` word, never by the SDK's case alone: `left` has the same
    /// fields as `member`, and the SDK decodes it as one.
    private func standing(of id: Int64) async throws -> Standing {
        let member: TGChatMember
        do {
            member = try await bot.getChatMember(params: TGGetChatMemberParams(chatId: .chat(group), userId: id))
        } catch let error as TelegramAPIError where error.code == 400 && !Self.isAboutTheGroup(error) {
            return .absent      // somebody the group has never seen
        }
        switch member {
        case .chatMemberOwner(let value):
            await usernames.learn(value.user)
            return .administrator
        case .chatMemberAdministrator(let value):
            await usernames.learn(value.user)
            return .administrator
        case .chatMemberMember(let value):
            await usernames.learn(value.user)
            return value.status == "member" ? .member(tag: value.tag) : .absent
        case .chatMemberRestricted(let value): return value.isMember ? .member(tag: value.tag) : .absent
        case .chatMemberLeft, .chatMemberBanned: return .absent
        }
    }

    /// A wrong `CHAT_GROUP_ID`, or a group the bot is not in — not a missing player.
    private static func isAboutTheGroup(_ error: TelegramAPIError) -> Bool {
        error.message.contains("chat not found")
    }
}
