//
//  GuildController+Requests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  A player asks to join a guild (`content/spec/spec-guild-house.md` §14): the
//  list of guilds, a guild's card with «✉️ Подати заявку», and the answer of the
//  leader or an officer — from «⚙️ Керування» → «✉️ Заявки», or from the notice
//  itself. The notice finds them anywhere, so its two buttons (`greq:`) are claimed
//  in `MainController.onCallbackQuery`, where every router's unknown taps arrive;
//  the rest (`guild:`) lives in the Guildhall alone.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension GuildController {

    static let requestPrefix = "greq:"

    // MARK: - The player's side

    /// «📜 Список гільдій»: a button a guild, its card behind it.
    func listScreen(context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale
        let guilds = try await Guild.all(on: context.db).prefix(30)
        let title = "<b>\(lingo.localize("guild.list.title", locale: locale))</b>\n\n"
        guard !guilds.isEmpty else { return (title + "<i>\(lingo.localize("guild.list.empty", locale: locale))</i>", []) }
        let rows = guilds.compactMap { guild in
            guild.id.map { [button("\(guild.emblem) \(guild.name)\(tagSuffix(guild.tag))", "guild:card:\($0.uuidString)")] }
        }
        return (title + lingo.localize("guild.list.hint", locale: locale), rows)
    }

    private func cardScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        func say(_ key: String, _ values: [String: String] = [:]) -> String { lingo.localize(key, locale: locale, interpolations: values) }
        guard let guildId = guild.id else { return try await listScreen(context: context) }
        let leader = try await User.find(guild.$leader.id, on: context.db)?.nickname ?? "—"
        var lines = ["\(guild.emblem) <b>\(guild.name)</b>\(tagSuffix(guild.tag))", "",
                     say("guild.card.leader", ["nick": leader]),
                     say("guild.home.house_line", ["level": "\(guild.houseLevel)"]),
                     say("guild.home.members_line", ["count": "\(try await guild.memberCount(on: context.db))", "cap": "\(guild.house.memberCap)"])]
        var rows: [[TGInlineKeyboardButton]] = []
        if user.$guild.id == nil {
            let request = try await GuildRequestService.request(of: user, on: context.db)
            if request?.$guild.id == guildId {
                lines += ["", say("guild.request.waiting")]
                rows.append([button(say("guild.card.withdraw"), "guild:unapply:\(guildId.uuidString)")])
            } else {
                // One request a player: what this one would take the place of.
                if let other = request?.$guild.id, let first = try await Guild.find(id: other, on: context.db) {
                    lines += ["", say("guild.request.replaces", ["name": first.name])]
                }
                rows.append([button(say("guild.card.apply"), "guild:apply:\(guildId.uuidString)")])
            }
        }
        return (lines.joined(separator: "\n"), rows + [[button(say("guild.back"), "guild:list")]])
    }

    // MARK: - The guild's side

    private func requestLine(_ player: User, guild: Guild, lingo: Lingo, locale: String) -> String {
        "✉️ " + lingo.localize("guild.request.asks", locale: locale, interpolations: [
            "nick": player.nickname ?? "—", "level": "\(player.level)", "name": guild.name])
    }

    private func requestsScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale
        let title = "<b>✉️ \(lingo.localize("guild.requests.title", locale: locale))</b>"
        let back = [button(lingo.localize("guild.back", locale: locale), "guild:manage")]
        guard let guildId = guild.id else { return (title, [back]) }
        let rows = try await GuildRequestService.waiting(for: guildId, on: context.db).prefix(50).compactMap { request in
            request.id.map { [button(lingo.localize("guild.requests.row", locale: locale, interpolations: [
                "nick": request.user.nickname ?? "—", "level": "\(request.user.level)"]), "guild:request:\($0.uuidString)")] }
        }
        return (title + (rows.isEmpty ? "\n\n<i>\(lingo.localize("guild.requests.empty", locale: locale))</i>" : ""), rows + [back])
    }

    /// What a decision says to whoever took it: a line, or a refusal that is a modal.
    private enum Answer { case done(String), refused(String, stays: Bool) }

    /// The deed, and the word of it to the player.
    private func decide(_ accept: Bool, _ requestId: UUID, context: Context) async throws -> Answer {
        let lingo = context.lingo, locale = context.session.locale
        switch try await GuildRequestService.decide(requestId, accept: accept, by: context.session, on: context.db) {
        case .accepted(let player, let guild):
            // Standing in the Guildhall, they hold the keyboard of one without a guild.
            let keyboard = player.routerName == routerName ? generateControllerKB(session: player, lingo: lingo) : nil
            await push("✅ " + lingo.localize("guild.invite.accepted", locale: player.locale, interpolations: [
                "name": guild.name, "tag": tagSuffix(guild.tag)]), toTelegramId: player.telegramId, replyMarkup: keyboard, context: context)
            return .done("✅ " + lingo.localize("guild.request.accepted", locale: locale, interpolations: ["nick": player.nickname ?? "—"]))
        case .declined(let player, let guild):
            await push(lingo.localize("guild.request.declined_push", locale: player.locale, interpolations: ["name": guild.name]),
                       toTelegramId: player.telegramId, context: context)
            return .done("❌ " + lingo.localize("guild.request.declined", locale: locale, interpolations: ["nick": player.nickname ?? "—"]))
        case .gone:          return .refused(lingo.localize("guild.request.gone", locale: locale), stays: false)
        case .notPermitted:  return .refused("❌ " + lingo.localize("guild.err.not_permitted", locale: locale), stays: false)
        case .full(let cap): return .refused("❌ " + lingo.localize("guild.err.guild_full", locale: locale, interpolations: ["cap": "\(cap)"]), stays: true)
        }
    }

    // MARK: - Callbacks

    /// True when `data` was a request's. A refusal is a modal, the tap's only answer,
    /// so each branch answers for itself — and a throw answers on its way out.
    func onRequestCallback(_ data: String, query: TGCallbackQuery, context: Context) async throws -> Bool {
        let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let known: Set<String> = ["list", "card", "apply", "unapply", "requests", "request", "reqok", "reqno"]
        guard parts.count >= 2, parts[0] == "guild", known.contains(parts[1]), let messageId = query.message?.messageId else { return false }
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        do {
            try await handleRequest(parts[1], id: parts.count > 2 ? UUID(uuidString: parts[2]) : nil, messageId: messageId, answer: answer, context: context)
        } catch {
            await answer()
            throw error
        }
        return true
    }

    private func handleRequest(_ verb: String, id: UUID?, messageId: Int, answer: (String?) async -> Void, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        func say(_ key: String, _ values: [String: String] = [:]) -> String { lingo.localize(key, locale: locale, interpolations: values) }
        func draw(_ screen: Screen) async { await edit(screen, messageId: messageId, context: context) }

        switch verb {
        case "card", "apply", "unapply":
            guard let id, let guild = try await Guild.find(id: id, on: context.db) else {
                await answer(say("guild.request.no_guild"))
                return await draw(try await listScreen(context: context))
            }
            if verb == "apply" {
                switch try await GuildRequestService.apply(to: id, by: user, on: context.db) {
                case .applied(let requestId, let managers):
                    await answer(nil)
                    for manager in managers { await tell(manager, of: user, requestId: requestId, guild: guild, context: context) }
                    await draw(try await cardScreen(guild, context: context))
                    return await postStatusBanner("✅ " + say("guild.request.sent", ["name": guild.name]), context: context)
                case .alreadyApplied:        await answer(nil)
                case .alreadyInGuild:        await answer("❌ " + say("guild.err.already_in"))
                case .levelTooLow(let need): await answer("❌ " + say("guild.err.join_level_too_low", ["need": "\(need)"]))
                case .full(let cap):         await answer("❌ " + say("guild.err.guild_full", ["cap": "\(cap)"]))
                case .gone:                  await answer(say("guild.request.no_guild"))
                }
            } else {
                if verb == "unapply" { try await GuildRequestService.withdraw(from: id, by: user, on: context.db) }
                await answer(nil)
            }
            await draw(try await cardScreen(guild, context: context))

        case "requests", "request", "reqok", "reqno":
            guard let guild = try await myGuild(context: context) else { return await answer(nil) }
            guard role(user).canManageMembers else { return await answer("❌ " + say("guild.err.not_permitted")) }
            if verb == "request", let id, let request = try await GuildRequestService.waiting(for: guild.id ?? id, on: context.db).first(where: { $0.id == id }) {
                await answer(nil)
                return await draw((requestLine(request.user, guild: guild, lingo: lingo, locale: locale),
                                   [[button(say("guild.request.yes"), "guild:reqok:\(id.uuidString)"), button(say("guild.request.no"), "guild:reqno:\(id.uuidString)")],
                                    [button(say("guild.back"), "guild:requests")]]))
            }
            if verb == "reqok" || verb == "reqno", let id {
                switch try await decide(verb == "reqok", id, context: context) {
                case .done(let line):
                    await answer(nil)
                    await draw(try await requestsScreen(guild, context: context))
                    return await postStatusBanner(line, context: context)
                case .refused(let alert, let stays):
                    await answer(alert)
                    if stays { return }
                }
            } else {
                await answer(verb == "request" ? say("guild.request.gone") : nil)
            }
            await draw(try await requestsScreen(guild, context: context))

        default:
            await answer(nil)
            await draw(try await listScreen(context: context))
        }
    }

    /// The notice to one manager, with the answer under it.
    private func tell(_ manager: User, of player: User, requestId: UUID, guild: Guild, context: Context) async {
        let lingo = context.lingo, locale = manager.locale
        await push(requestLine(player, guild: guild, lingo: lingo, locale: locale), toTelegramId: manager.telegramId,
                   replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[
                       button(lingo.localize("guild.request.yes", locale: locale), Self.requestPrefix + "ok:\(requestId.uuidString)"),
                       button(lingo.localize("guild.request.no", locale: locale), Self.requestPrefix + "no:\(requestId.uuidString)")]])),
                   context: context)
    }

    /// A tap under the notice, from whichever screen the manager stands on. The
    /// notice becomes its own answer; one that another manager has answered already
    /// says so and loses its buttons.
    static func onRequestNotice(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        let parts = data.dropFirst(requestPrefix.count).split(separator: ":").map(String.init)
        guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return await answer() }
        do {
            switch try await Controllers.guildController.decide(parts[0] == "ok", id, context: context) {
            case .done(let line):
                await answer()
                await editScreen(message, text: line, bot: context.bot)
            case .refused(let alert, let stays):
                await answer(alert)
                if !stays { await stripButtons(messageId: message.messageId, chatId: .chat(context.session.telegramId), bot: context.bot) }
            }
        } catch {
            await answer()
            throw error
        }
    }
}
