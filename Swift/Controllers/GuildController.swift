//
//  GuildController.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.06.2026.
//
//  Phase 7.1 — the capital Guildhall. Reached from CapitalController's
//  `🏰 Гільдія` button, which flips `routerName` to "guild" (this controller
//  then owns the reply keyboard, mirroring how CombatController takes over).
//
//  Top-level navigation is a reply keyboard that branches on membership:
//    • guildless → [➕ Found] [📜 List] / [🔙 Capital]
//    • in guild  → [👥 Members] [🏦 Vault] / [🏰 House] [🪙 Treasury] /
//                  [⚙️ Manage] [🔙 Capital]
//  Drill-downs (found-name prompt, manage actions) use inline buttons + a
//  text-prompt via `EphemeralChatState.PendingGuildInput`.
//
//  The house, the common table, the board of tasks and the handing over are
//  `GuildController+House` (2026-12-27, `content/spec/spec-guild-house.md`).
//

import Foundation
import Lingo
import SwiftTelegramBot
import Fluent

final class GuildController: TGControllerBase, @unchecked Sendable {

    // MARK: - Lifecycle

    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()] = onStart

            for locale in SupportedLocale.allCases {
                router[lingo.localize("guild.button.back",   locale: locale)] = onBackToCapital
                router[lingo.localize("guild.button.found",  locale: locale)] = onFoundTapped
                router[lingo.localize("guild.button.list",   locale: locale)] = onListTapped
                router[lingo.localize("guild.button.roster", locale: locale)] = onRosterTapped
                router[lingo.localize("guild.button.manage",   locale: locale)] = onManageTapped
                router[lingo.localize("guild.button.vault",    locale: locale)] = onVaultTapped
                router[lingo.localize("guild.button.treasury", locale: locale)] = onTreasuryTapped
                router[lingo.localize("guild.button.house",    locale: locale)] = onHouseTapped
            }

            router[.callback_query(data: nil)] = GuildController.onCallbackQuery
            router.unmatched = unmatched
            let wordless = router.unsupportedContentType
            router.unsupportedContentType = { context in
                if try await self.takeWordlessEmblem(context: context) { return true }
                return try await wordless?(context) ?? false
            }
        }
        await processRouterForEachName(router)
    }

    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        let loc = session.locale
        let back = TGKeyboardButton(text: lingo.localize("guild.button.back", locale: loc))
        let rows: [[TGKeyboardButton]]
        if session.$guild.id == nil {
            rows = [[
                TGKeyboardButton(text: lingo.localize("guild.button.found", locale: loc)),
                TGKeyboardButton(text: lingo.localize("guild.button.list",  locale: loc))
            ], [back]]
        } else {
            rows = [[
                TGKeyboardButton(text: lingo.localize("guild.button.roster", locale: loc)),
                TGKeyboardButton(text: lingo.localize("guild.button.vault",  locale: loc))
            ], [
                TGKeyboardButton(text: lingo.localize("guild.button.house",    locale: loc)),
                TGKeyboardButton(text: lingo.localize("guild.button.treasury", locale: loc))
            ], [
                TGKeyboardButton(text: lingo.localize("guild.button.manage",   locale: loc)),
                back
            ]]
        }
        return .replyKeyboardMarkup(TGReplyKeyboardMarkup(keyboard: rows, resizeKeyboard: true))
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }

        // A guild text prompt is open — route the typed text by its kind
        // (guild name on found, or nickname/@username on invite).
        if let text = context.update.message?.text,
           let pending = await EphemeralChatState.shared.peekPendingGuildInput(telegramId: context.session.telegramId) {
            switch pending.kind {
            case .foundName:  try await handleFoundNameInput(text: text, pending: pending, context: context)
            case .foundTag(let name): try await handleFoundTagInput(text: text, name: name, pending: pending, context: context)
            // Under the price an emoji is a change of mind, as «🔙 Інший герб» is.
            case .foundEmblem(let name, let tag), .foundSeal(let name, let tag, _):
                try await handleFoundEmblemInput(text: text, name: name, tag: tag, pending: pending, context: context)
            case .heapItem(let heap, let itemId): try await handleHeapInput(text: text, .item(heap, itemId), pending: pending, context: context)
            case .heapSilver(let fromTreasury): try await handleHeapInput(text: text, .silver(fromTreasury: fromTreasury), pending: pending, context: context)
            case .inviteName: try await handleInviteNameInput(text: text, pending: pending, context: context)
            case .vaultDeposit(let itemId):  try await handleVaultQtyInput(text: text, itemId: itemId, deposit: true, pending: pending, context: context)
            case .vaultWithdraw(let itemId): try await handleVaultQtyInput(text: text, itemId: itemId, deposit: false, pending: pending, context: context)
            case .treasuryDeposit:  try await handleTreasuryInput(text: text, deposit: true, pending: pending, context: context)
            case .treasuryWithdraw: try await handleTreasuryInput(text: text, deposit: false, pending: pending, context: context)
            }
            return true
        }

        // A number before its vault or treasury button: hint, keep the screen.
        if await answerStrayNumber(context: context) { return true }

        // Anything else re-renders the guild home so the player isn't stuck.
        try await showGuildHome(context: context)
        return true
    }

    // MARK: - Top-level handlers

    public func onStart(context: Context) async throws -> Bool {
        try await Controllers.mainController.showMainMenu(context: context)
        context.session.routerName = Controllers.mainController.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onBackToCapital(context: Context) async throws -> Bool {
        // showCapital re-asserts routerName = "capital" and restores the capital
        // reply keyboard.
        try await Controllers.capitalController.showCapital(context: context)
        return true
    }

    // MARK: - Home

    /// Entry point from CapitalController (after it flips routerName to "guild").
    /// Renders the guildless splash or the in-guild dashboard, carrying the
    /// matching reply keyboard.
    func showGuildHome(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let kb = generateControllerKB(session: context.session, lingo: lingo)
        let text: String
        if let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) {
            text = try await dashboardText(guild: guild, viewer: context.session, context: context)
        } else {
            text = "<b>\(lingo.localize("guild.home.guildless_title", locale: locale))</b>"
                + "\n\n\(lingo.localize("guild.home.guildless_body", locale: locale))"
        }
        try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html, replyMarkup: kb)
        if context.session.$guild.id == nil { try await sendPendingInvites(context: context) }
    }

    /// If the guildless player has pending invites, list them with accept/decline
    /// inline buttons under the home splash.
    private func sendPendingInvites(context: Context) async throws {
        guard let userId = context.session.id else { return }
        let invites = try await GuildInvite.forInvitee(userId, on: context.db)
        guard !invites.isEmpty else { return }
        let lingo = context.lingo, locale = context.session.locale
        var rows: [[TGInlineKeyboardButton]] = []
        for inv in invites {
            guard let invId = inv.id, let guild = try await Guild.find(id: inv.$guild.id, on: context.db) else { continue }
            let label = "\(guild.name)\(tagSuffix(guild.tag))"
            rows.append([
                TGInlineKeyboardButton(text: lingo.localize("guild.invites.accept", locale: locale, interpolations: ["name": label]), callbackData: "guild:acceptinv:\(invId.uuidString)"),
                TGInlineKeyboardButton(text: lingo.localize("guild.invites.decline", locale: locale, interpolations: ["name": label]), callbackData: "guild:declineinv:\(invId.uuidString)")
            ])
        }
        guard !rows.isEmpty else { return }
        let body = "<b>\(lingo.localize("guild.invites.title", locale: locale))</b>"
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: rows)))
    }

    private func dashboardText(guild: Guild, viewer: User, context: Context) async throws -> String {
        let lingo = context.lingo, locale = viewer.locale
        let count = try await guild.memberCount(on: context.db)
        var body = "\(guild.emblem) <b>\(guild.name)</b>\(tagSuffix(guild.tag))"
        body += "\n\n👥 " + lingo.localize("guild.home.members_line", locale: locale, interpolations: [
            "count": "\(count)", "cap": "\(guild.house.memberCap)"
        ])
        body += "\n🏠 " + lingo.localize("guild.home.house_line", locale: locale, interpolations: ["level": "\(guild.houseLevel)"])
        body += "\n🪙 " + lingo.localize("guild.home.treasury_line", locale: locale, interpolations: ["silver": "\(guild.treasury)"])
        body += "\n" + lingo.localize("guild.home.your_role", locale: locale, interpolations: [
            "role": roleDisplay(viewer, lingo: lingo, locale: locale)
        ])
        if let motto = guild.motto, !motto.isEmpty { body += "\n\n<i>\(motto)</i>" }
        return body
    }

    // MARK: - Found

    private func onFoundTapped(context: Context) async throws -> Bool {
        let lingo = context.lingo, locale = context.session.locale
        // Pre-checks surfaced before the prompt so the player doesn't type a
        // name only to be rejected.
        if context.session.$guild.id != nil {
            await postStatusBanner("❌ \(lingo.localize("guild.err.already_in", locale: locale))", context: context)
            return true
        }
        if context.session.level < GuildCatalog.foundLevelGate {
            await postStatusBanner("❌ \(lingo.localize("guild.err.level_too_low", locale: locale, interpolations: ["need": "\(GuildCatalog.foundLevelGate)"]))", context: context)
            return true
        }
        if context.session.silver < GuildCatalog.foundCost {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_enough_silver", locale: locale, interpolations: ["need": "\(GuildCatalog.foundCost)", "have": "\(context.session.silver)"]))", context: context)
            return true
        }

        let prompt = namePrompt(lingo: lingo, locale: locale)
        let cancel = lingo.localize("guild.found.cancel", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(prompt, .inlineKeyboardMarkup(kb)), parseMode: .html, replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: .foundName, promptMessageId: sent.messageId)
        )
        return true
    }

    private func handleFoundNameInput(text: String, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let name = PlayerNameRules.normalized(text.trimmingCharacters(in: .whitespacesAndNewlines))

        // The player's name rule, at the guild's own length (2026-12-06, the
        // owner, `spec-names.md`): it was the length alone, so «<» or «&» in a
        // name broke every HTML message that printed it.
        let violation = PlayerNameRules.violation(of: name, length: GuildCatalog.nameMinLength...GuildCatalog.nameMaxLength,
                                                  emoji: false)
        if let violation {
            // Re-show the prompt in place with an error; keep pending for retry.
            let err: String
            switch violation {
            case .tooShort, .tooLong:
                err = lingo.localize("guild.found.invalid", count: GuildCatalog.nameMaxLength, locale: locale, interpolations: [
                    "min": "\(GuildCatalog.nameMinLength)", "max": "\(GuildCatalog.nameMaxLength)"
                ])
            case .consecutiveSpaces:
                err = lingo.localize("guild.found.consecutive_spaces", locale: locale)
            case .edgeSpace, .invalidCharacters:
                err = lingo.localize("guild.found.invalid_chars", locale: locale)
            }
            let base = namePrompt(lingo: lingo, locale: locale)
            let cancel = lingo.localize("guild.found.cancel", locale: locale)
            let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
            await editScreen(
                chatId: .chat(telegramId),
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: "\(base)\n\n❌ \(err)",
                replyMarkup: kb,
                bot: context.bot
            )
            return
        }

        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))

        // The name is asked about before the tag, so nobody types a tag for a
        // name that is taken; `found` asks both again.
        if try await Guild.named(name, on: context.db) != nil {
            await postStatusBanner("❌ \(lingo.localize("guild.err.name_taken", locale: locale))", context: context)
            return
        }
        try await askGuild(tagPrompt(name: name, lingo: lingo, locale: locale), kind: .foundTag(name: name), context: context)
    }

    private func namePrompt(lingo: Lingo, locale: String) -> String {
        lingo.localize("guild.found.name_prompt", count: GuildCatalog.nameMaxLength, locale: locale, interpolations: [
            "min": "\(GuildCatalog.nameMinLength)", "max": "\(GuildCatalog.nameMaxLength)", "cost": "🪙 \(GuildCatalog.foundCost)"])
    }

    private func tagPrompt(name: String, lingo: Lingo, locale: String) -> String {
        lingo.localize("guild.found.tag_prompt", locale: locale, interpolations: ["name": name, "length": "\(GuildCatalog.tagLength)"])
    }

    /// The three letters beside every member's name (§7): a bad or taken tag is
    /// asked again in the same message.
    private func handleFoundTagInput(text: String, name: String, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let tag = GuildTag.read(text, length: GuildCatalog.tagLength)
        var refusal: String?
        if let tag {
            if try await GuildService.tagIsTaken(tag, on: context.db) { refusal = lingo.localize("guild.err.tag_taken", locale: locale) }
        } else {
            refusal = lingo.localize("guild.found.tag_invalid", locale: locale, interpolations: ["length": "\(GuildCatalog.tagLength)"])
        }
        guard let tag, refusal == nil else {
            await editScreen(chatId: .chat(telegramId), messageId: pending.promptMessageId, isPhoto: false,
                             text: tagPrompt(name: name, lingo: lingo, locale: locale) + "\n\n❌ \(refusal ?? "")",
                             replyMarkup: cancelKeyboard(lingo: lingo, locale: locale), bot: context.bot)
            return
        }

        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))

        try await askGuild(emblemPrompt(name: name, tag: tag, lingo: lingo, locale: locale), kind: .foundEmblem(name: name, tag: tag),
                           context: context)
    }

    private func emblemPrompt(name: String, tag: String, lingo: Lingo, locale: String) -> String {
        lingo.localize("guild.found.emblem_prompt", locale: locale, interpolations: ["name": name, "tag": tagSuffix(tag)])
    }

    /// The emblem (§12), one emoji of the founder's own: a bad or taken one is asked
    /// again in the same message, a good one brings the whole guild and its price.
    private func handleFoundEmblemInput(text: String, name: String, tag: String, pending: EphemeralChatState.PendingGuildInput,
                                        context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        var refusal: String?
        let emblem = GuildEmblem.read(text)
        if let emblem {
            if try await GuildService.emblemIsTaken(emblem, on: context.db) { refusal = lingo.localize("guild.err.emblem_taken", locale: locale) }
        } else {
            refusal = lingo.localize("guild.found.emblem_invalid", locale: locale)
        }
        guard let emblem, refusal == nil else {
            try await redrawEmblemQuestion(name: name, tag: tag, refusal: refusal, messageId: pending.promptMessageId, context: context)
            return
        }

        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))
        let seal = ["\(emblem) <b>\(name)</b>\(tagSuffix(tag))", "", lingo.localize("guild.found.emblem_note", locale: locale), "",
                    RequirementLine.silver(have: context.session.silver, need: GuildCatalog.foundCost, lingo: lingo, locale: locale, indent: "")]
        try await askGuild(seal.joined(separator: "\n"), kind: .foundSeal(name: name, tag: tag, emblem: emblem), extra: [
            [TGInlineKeyboardButton(text: lingo.localize("guild.found.yes", locale: locale), callbackData: "guild:foundok")],
            [TGInlineKeyboardButton(text: lingo.localize("guild.found.other_emblem", locale: locale), callbackData: "guild:foundother")]
        ], context: context)
    }

    /// Telegram sends 🎲 🎯 🏀 ⚽ 🎳 🎰 alone as a dice, a message with no text, which
    /// never reaches `unmatched`. A sticker or a photo is asked again.
    private func takeWordlessEmblem(context: Context) async throws -> Bool {
        guard let message = context.update.message,
              let pending = await EphemeralChatState.shared.peekPendingGuildInput(telegramId: context.session.telegramId) else { return false }
        switch pending.kind {
        case .foundEmblem(let name, let tag), .foundSeal(let name, let tag, _):
            try await handleFoundEmblemInput(text: message.dice?.emoji ?? "", name: name, tag: tag, pending: pending, context: context)
            return true
        default:
            return false
        }
    }

    private func redrawEmblemQuestion(name: String, tag: String, refusal: String? = nil, messageId: Int, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: .foundEmblem(name: name, tag: tag), promptMessageId: messageId))
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: false,
                         text: emblemPrompt(name: name, tag: tag, lingo: lingo, locale: locale) + (refusal.map { "\n\n❌ \($0)" } ?? ""),
                         replyMarkup: cancelKeyboard(lingo: lingo, locale: locale), bot: context.bot)
    }

    /// «✅ Заснувати гільдію» and «🔙 Інший герб» under the price. What was typed is
    /// kept beside the question's own message, so a second tap — and a question that
    /// a restart forgot — finds nothing, pays nothing and goes.
    func answerFoundSeal(yes: Bool, messageId: Int?, context: Context) async throws {
        let telegramId = context.session.telegramId
        guard let messageId else { return }
        guard let pending = await EphemeralChatState.shared.peekPendingGuildInput(telegramId: telegramId),
              pending.promptMessageId == messageId, case .foundSeal(let name, let tag, let emblem) = pending.kind else {
            await Self.cancelQuestion(messageId: messageId, context: context)
            return
        }
        guard yes else { return try await redrawEmblemQuestion(name: name, tag: tag, messageId: messageId, context: context) }
        await Self.cancelQuestion(messageId: messageId, context: context)
        try await found(name: name, tag: tag, emblem: emblem, context: context)
    }

    private func found(name: String, tag: String, emblem: String, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let result = try await GuildService.found(name: name, tag: tag, emblem: emblem, for: context.session, on: context.db)
        switch result {
        case .success(_, let gname, let tag):
            await postStatusBanner("✅ \(lingo.localize("guild.found.success", locale: locale, interpolations: ["name": gname, "tag": tagSuffix(tag)]))", context: context)
            try await showGuildHome(context: context)
        case .alreadyInGuild:
            await postStatusBanner("❌ \(lingo.localize("guild.err.already_in", locale: locale))", context: context)
        case .levelTooLow(let need):
            await postStatusBanner("❌ \(lingo.localize("guild.err.level_too_low", locale: locale, interpolations: ["need": "\(need)"]))", context: context)
        case .notEnoughSilver(let have, let need):
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_enough_silver", locale: locale, interpolations: ["need": "\(need)", "have": "\(have)"]))", context: context)
        case .nameTaken:
            await postStatusBanner("❌ \(lingo.localize("guild.err.name_taken", locale: locale))", context: context)
        // Taken while the founder was choosing: only that step is asked again.
        case .tagTaken:
            await postStatusBanner("❌ \(lingo.localize("guild.err.tag_taken", locale: locale))", context: context)
            try await askGuild(tagPrompt(name: name, lingo: lingo, locale: locale), kind: .foundTag(name: name), context: context)
        case .emblemTaken:
            await postStatusBanner("❌ \(lingo.localize("guild.err.emblem_taken", locale: locale))", context: context)
            try await askGuild(emblemPrompt(name: name, tag: tag, lingo: lingo, locale: locale), kind: .foundEmblem(name: name, tag: tag),
                               context: context)
        }
    }

    // MARK: - A typed answer

    func cancelKeyboard(extra: [[TGInlineKeyboardButton]] = [], lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: extra + [[TGInlineKeyboardButton(
            text: lingo.localize("guild.found.cancel", locale: locale), callbackData: "guild:cancelfound")]])
    }

    /// Ask for typed text in a message of its own: the question goes out first,
    /// then the older one closes, then this one is what the bot waits for.
    func askGuild(_ prompt: String, kind: EphemeralChatState.PendingGuildInput.Kind, extra: [[TGInlineKeyboardButton]] = [],
                  context: Context) async throws {
        let kb = cancelKeyboard(extra: extra, lingo: context.lingo, locale: context.session.locale)
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(prompt, .inlineKeyboardMarkup(kb)), parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(kb)))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: kind, promptMessageId: sent.messageId))
    }

    // MARK: - Browse / roster

    private func onListTapped(context: Context) async throws -> Bool {
        try await send(try await listScreen(context: context), context: context)
        return true
    }

    private func onRosterTapped(context: Context) async throws -> Bool {
        let lingo = context.lingo, locale = context.session.locale
        guard let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return true
        }
        let members = try await guild.members(on: context.db)
        let ordered = members.sorted { roleRank($0.guildRole) < roleRank($1.guildRole) }
        var body = "<b>👥 \(lingo.localize("guild.roster.title", locale: locale, interpolations: ["name": guild.name]))</b>\n"
        for m in ordered {
            body += "\n" + rankSign(m.guildRole) + (m.nickname ?? "—")
        }
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: nil)
        return true
    }

    // MARK: - Manage (leave / disband)

    private func onManageTapped(context: Context) async throws -> Bool {
        let lingo = context.lingo, locale = context.session.locale
        guard context.session.$guild.id != nil else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return true
        }
        try await send(try await manageScreen(for: context.session, lingo: lingo, locale: locale, on: context.db), context: context)
        return true
    }

    func manageScreen(for user: User, lingo: Lingo, locale: String, on db: any Database) async throws -> Screen {
        let role = user.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        var rows: [[TGInlineKeyboardButton]] = []
        if role.canManageMembers {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("guild.manage.invite_btn", locale: locale), callbackData: "guild:invite")])
            rows.append([TGInlineKeyboardButton(text: lingo.localize("guild.manage.members_btn", locale: locale), callbackData: "guild:managemembers")])
            if let guildId = user.$guild.id {
                let waiting = try await GuildRequestService.count(for: guildId, on: db)
                rows.append([TGInlineKeyboardButton(text: "✉️ " + lingo.localize("guild.requests.title", locale: locale) + (waiting > 0 ? " (\(waiting))" : ""),
                                                    callbackData: "guild:requests")])
            }
        }
        if role == .leader {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("guild.manage.handover_btn", locale: locale), callbackData: "guild:handover")])
            rows.append([TGInlineKeyboardButton(text: lingo.localize("guild.manage.disband_btn", locale: locale), callbackData: "guild:disband")])
        } else {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("guild.manage.leave_btn", locale: locale), callbackData: "guild:leave")])
        }
        return ("<b>\(lingo.localize("guild.manage.title", locale: locale))</b>", rows)
    }

    func handleLeave(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        switch try await GuildService.leave(user: context.session, on: context.db) {
        case .left(let name):
            await postStatusBanner("🚪 \(lingo.localize("guild.left", locale: locale, interpolations: ["name": name]))", context: context)
            try await showGuildHome(context: context)
        case .notInGuild:
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
        case .leaderMustDisband:
            await postStatusBanner("❌ \(lingo.localize("guild.err.leader_must_disband", locale: locale))", context: context)
        }
    }

    func handleDisband(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        switch try await GuildService.disband(user: context.session, on: context.db) {
        case .disbanded(let name, let count):
            await postStatusBanner("💥 \(lingo.localize("guild.disbanded", locale: locale, interpolations: ["name": name, "count": "\(count)"]))", context: context)
            try await showGuildHome(context: context)
        case .notInGuild:
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
        case .notLeader:
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_leader", locale: locale))", context: context)
        }
    }

    // MARK: - Invite

    func startInvitePrompt(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let role = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard role.canManageMembers else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
            return
        }
        let prompt = lingo.localize("guild.invite.prompt", locale: locale)
        let cancel = lingo.localize("guild.found.cancel", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(prompt, .inlineKeyboardMarkup(kb)), parseMode: .html, replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: .inviteName, promptMessageId: sent.messageId)
        )
    }

    private func handleInviteNameInput(text: String, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let identifier = text.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))
        guard !identifier.isEmpty else { return }

        switch try await GuildService.invite(targetIdentifier: identifier, by: context.session, on: context.db) {
        case .invited(let tg, let loc, let nick, let gname, let gtag, let emblem, let inviter):
            let notice = "\(emblem) " + lingo.localize("guild.invite.push", locale: loc, interpolations: ["inviter": inviter, "name": gname, "tag": tagSuffix(gtag)])
            await push(notice, toTelegramId: tg, context: context)
            await postStatusBanner("✅ \(lingo.localize("guild.invite.sent", locale: locale, interpolations: ["nick": nick]))", context: context)
        case .notPermitted:  await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
        case .notInGuild:    await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
        case .targetNotFound: await postStatusBanner("❌ \(lingo.localize("guild.err.target_not_found", locale: locale))", context: context)
        case .targetSelf:    await postStatusBanner("❌ \(lingo.localize("guild.err.target_self", locale: locale))", context: context)
        case .targetInGuild: await postStatusBanner("❌ \(lingo.localize("guild.err.target_in_guild", locale: locale))", context: context)
        case .targetLevelTooLow(let need): await postStatusBanner("❌ \(lingo.localize("guild.err.target_level_too_low", locale: locale, interpolations: ["need": "\(need)"]))", context: context)
        case .guildFull(let cap): await postStatusBanner("❌ \(lingo.localize("guild.err.guild_full", locale: locale, interpolations: ["cap": "\(cap)"]))", context: context)
        case .alreadyInvited: await postStatusBanner("❌ \(lingo.localize("guild.err.already_invited", locale: locale))", context: context)
        }
    }

    func handleAcceptInvite(inviteId: UUID, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        switch try await GuildService.acceptInvite(inviteId: inviteId, user: context.session, on: context.db) {
        case .joined(let name, let tag):
            await postStatusBanner("✅ \(lingo.localize("guild.invite.accepted", locale: locale, interpolations: ["name": name, "tag": tagSuffix(tag)]))", context: context)
            try await showGuildHome(context: context)
        case .inviteGone:
            await postStatusBanner("❌ \(lingo.localize("guild.err.invite_gone", locale: locale))", context: context)
            try await showGuildHome(context: context)
        case .alreadyInGuild:
            await postStatusBanner("❌ \(lingo.localize("guild.err.already_in", locale: locale))", context: context)
        case .levelTooLow(let need):
            await postStatusBanner("❌ \(lingo.localize("guild.err.join_level_too_low", locale: locale, interpolations: ["need": "\(need)"]))", context: context)
        case .guildFull(let cap):
            await postStatusBanner("❌ \(lingo.localize("guild.err.guild_full", locale: locale, interpolations: ["cap": "\(cap)"]))", context: context)
        }
    }

    func handleDeclineInvite(inviteId: UUID, context: Context) async throws {
        try await GuildService.declineInvite(inviteId: inviteId, user: context.session, on: context.db)
        await postStatusBanner(context.lingo.localize("guild.invite.declined", locale: context.session.locale), context: context)
        try await showGuildHome(context: context)
    }

    // MARK: - Member management (kick / promote / demote)

    /// The list as a message of its own, or drawn over `messageId` — the way back from
    /// a member's card, and what is left after an expulsion.
    func showMemberManagement(over messageId: Int? = nil, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return
        }
        let actorRole = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard actorRole.canManageMembers else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
            return
        }
        // Those the viewer has a say over: everybody for the leader, plain members for
        // an officer. One button a person; what can be done is on their card.
        let rows = try await guild.members(on: context.db)
            .sorted { roleRank($0.guildRole) < roleRank($1.guildRole) }
            .filter { $0.id != context.session.id && roleRank($0.guildRole) > roleRank(context.session.guildRole) }
            .compactMap { member in
                member.id.map { [TGInlineKeyboardButton(text: rankSign(member.guildRole) + (member.nickname ?? "—"),
                                                        callbackData: "guild:member:\($0.uuidString)")] }
            }

        var body = "<b>\(lingo.localize("guild.members.title", locale: locale))</b>"
        if rows.isEmpty { body += "\n\n<i>\(lingo.localize("guild.members.empty", locale: locale))</i>" }
        if let messageId {
            await edit((body, rows), messageId: messageId, context: context)
        } else {
            try await send((body, rows), context: context)
        }
    }

    /// A member's card (the owner's pick, 2026-12-28): the rank, and each deed in words.
    func showMember(_ targetId: UUID, over messageId: Int?, context: Context) async throws {
        guard let messageId, let guild = try await myGuild(context: context) else { return }
        let lingo = context.lingo, locale = context.session.locale
        let actorRole = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard actorRole.canManageMembers else {
            return await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
        }
        guard let target = try await User.find(targetId, on: context.db), target.$guild.id == guild.id else {
            try await showMemberManagement(over: messageId, context: context)
            return await postStatusBanner("❌ \(lingo.localize("guild.err.target_not_in_guild", locale: locale))", context: context)
        }
        let targetRole = target.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        func row(_ text: String, _ data: String) -> [TGInlineKeyboardButton] { [TGInlineKeyboardButton(text: text, callbackData: data)] }
        var rows: [[TGInlineKeyboardButton]] = []
        var lines = ["<b>\(target.nickname ?? "—")</b>",
                     lingo.localize("guild.member.rank", locale: locale, interpolations: ["rank": roleDisplay(target, lingo: lingo, locale: locale)])]
        if actorRole == .leader, targetRole == .officer {
            rows.append(row(lingo.localize("guild.member.demote", locale: locale), "guild:demote:\(targetId.uuidString)"))
        } else if actorRole == .leader, targetRole == .member {
            let officers = try await guild.officerCount(on: context.db), places = guild.house.maxOfficers
            if officers < places {
                rows.append(row(lingo.localize("guild.member.promote", gender: target.gender, locale: locale), "guild:promote:\(targetId.uuidString)"))
            } else {
                // Why the button is not there.
                lines.append(lingo.localize("guild.member.places", locale: locale, interpolations: ["count": "\(officers)", "max": "\(places)"]))
            }
        }
        if roleRank(target.guildRole) > roleRank(context.session.guildRole) {
            rows.append(row(lingo.localize("guild.member.kick", locale: locale), "guild:kick:\(targetId.uuidString)"))
        }
        rows.append(row(lingo.localize("guild.back", locale: locale), "guild:members"))
        await edit((lines.joined(separator: "\n"), rows), messageId: messageId, context: context)
    }

    /// The yes under `askKick`, whose message becomes the list again.
    func handleKick(targetId: UUID, messageId: Int?, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        switch try await GuildService.kick(targetUserId: targetId, by: context.session, on: context.db) {
        case .kicked(let nick, let tg, let loc, let gname):
            await push("👢 " + lingo.localize("guild.kick.push", locale: loc, interpolations: ["name": gname]), toTelegramId: tg, context: context)
            try await showMemberManagement(over: messageId, context: context)
            await postStatusBanner("👢 \(lingo.localize("guild.kicked", locale: locale, interpolations: ["nick": nick]))", context: context)
        case .notPermitted:     await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
        // The second tap of a double tap: the list, and the first one's receipt stays.
        case .targetNotInGuild: try await showMemberManagement(over: messageId, context: context)
        case .cannotKickRank:
            try await showMemberManagement(over: messageId, context: context)
            await postStatusBanner("❌ \(lingo.localize("guild.err.cannot_kick_rank", locale: locale))", context: context)
        }
    }

    /// 🎖 and ⬇️ of the card: it is drawn over itself, and the receipt goes under it.
    func handleSetOfficer(targetId: UUID, makeOfficer: Bool, messageId: Int?, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let result = try await GuildService.setOfficer(targetUserId: targetId, makeOfficer: makeOfficer, by: context.session, on: context.db)
        switch result {
        case .promoted(_, let gender, let tg, let loc, let gname):
            await push(lingo.localize("guild.promoted.push", gender: gender, locale: loc, interpolations: ["name": gname]), toTelegramId: tg, context: context)
        case .demoted(_, let gender, let tg, let loc, let gname):
            await push(lingo.localize("guild.demoted.push", gender: gender, locale: loc, interpolations: ["name": gname]), toTelegramId: tg, context: context)
        case .notLeader, .targetNotInGuild, .officerCapReached, .invalidTransition: break
        }
        try await showMember(targetId, over: messageId, context: context)
        switch result {
        case .promoted(let nick, let gender, _, _, _):
            await postStatusBanner("🎖 \(lingo.localize("guild.promoted", gender: gender, locale: locale, interpolations: ["nick": nick]))", context: context)
        case .demoted(let nick, let gender, _, _, _):
            await postStatusBanner("⬇️ \(lingo.localize("guild.demoted", gender: gender, locale: locale, interpolations: ["nick": nick]))", context: context)
        case .notLeader:         await postStatusBanner("❌ \(lingo.localize("guild.err.not_permitted", locale: locale))", context: context)
        case .targetNotInGuild:  break   // `showMember` has said so
        case .officerCapReached(let max): await postStatusBanner("❌ \(lingo.localize("guild.err.officer_cap", locale: locale, interpolations: ["max": "\(max)"]))", context: context)
        // The rank is as asked already: the second tap of a double tap. The first one's receipt stays.
        case .invalidTransition: break
        }
    }

    /// Fire-and-forget push to another player's chat (invite / kick / role notices).
    func push(_ text: String, toTelegramId tg: Int64, replyMarkup: TGReplyMarkup? = nil, context: Context) async {
        _ = try? await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(tg), text: widenedForButtons(text, replyMarkup), parseMode: .html, replyMarkup: replyMarkup))
    }

    // MARK: - Vault (stackables only)

    private func onVaultTapped(context: Context) async throws -> Bool {
        try await showVault(context: context)
        return true
    }

    func showVault(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return
        }
        let rows = try await GuildVaultEntry.list(for: guildId, on: context.db)
            .filter { $0.quantity > 0 }
            .sorted { $0.itemId < $1.itemId }
        let used = rows.reduce(0) { $0 + $1.quantity }

        var body = "<b>\(lingo.localize("guild.vault.title", locale: locale))</b>"
        body += "\n" + lingo.localize("guild.vault.cap_line", locale: locale, interpolations: ["used": "\(used)", "cap": "\(guild.house.vaultUnitCap)"])
        if rows.isEmpty {
            body += "\n\n<i>\(lingo.localize("guild.vault.empty", locale: locale))</i>"
        } else {
            body += "\n"
            for r in rows { body += "\n\(itemLabel(r.itemId, qty: r.quantity, lingo: lingo, locale: locale))" }
        }

        let role = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        var actionRow = [TGInlineKeyboardButton(text: lingo.localize("guild.vault.deposit_btn", locale: locale), callbackData: "guild:vaultdeposit")]
        if role.canWithdrawVault {
            actionRow.append(TGInlineKeyboardButton(text: lingo.localize("guild.vault.withdraw_btn", locale: locale), callbackData: "guild:vaultwithdraw"))
        }
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [actionRow])))
    }

    func showVaultDepositPicker(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard context.session.$guild.id != nil else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return
        }
        let stacks = try await stackableBagItems(context: context)
        guard !stacks.isEmpty else {
            await postStatusBanner("❌ \(lingo.localize("guild.vault.empty_bag", locale: locale))", context: context)
            return
        }
        var kb: [[TGInlineKeyboardButton]] = []
        for s in stacks {
            kb.append([TGInlineKeyboardButton(text: itemLabel(s.itemId, qty: s.qty, lingo: lingo, locale: locale), callbackData: "guild:vdep:\(s.itemId)")])
        }
        let body = "<b>\(lingo.localize("guild.vault.deposit_pick", locale: locale))</b>"
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: kb)))
    }

    func showVaultWithdrawPicker(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let guildId = context.session.$guild.id else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return
        }
        let role = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        guard role.canWithdrawVault else {
            await postStatusBanner("❌ \(lingo.localize("guild.vault.err.cannot_withdraw", locale: locale))", context: context)
            return
        }
        let rows = try await GuildVaultEntry.list(for: guildId, on: context.db)
            .filter { $0.quantity > 0 }
            .sorted { $0.itemId < $1.itemId }
        guard !rows.isEmpty else {
            await postStatusBanner("❌ \(lingo.localize("guild.vault.empty", locale: locale))", context: context)
            return
        }
        var kb: [[TGInlineKeyboardButton]] = []
        for r in rows {
            kb.append([TGInlineKeyboardButton(text: itemLabel(r.itemId, qty: r.quantity, lingo: lingo, locale: locale), callbackData: "guild:vwd:\(r.itemId)")])
        }
        let body = "<b>\(lingo.localize("guild.vault.withdraw_pick", locale: locale))</b>"
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: kb)))
    }

    /// A tap on a deposit or withdraw picker row. With ONE unit on the side it
    /// is taken from (the bag, or the vault) the only answer "how many?" could
    /// get is 1, so that unit moves at once (2026-10-11 — a players' proposal,
    /// the owner's variant A); anything else opens the quantity prompt.
    func vaultMoveOrAsk(itemId: String, deposit: Bool, context: Context) async throws {
        let have: Int
        if deposit {
            have = try await WagonService.townTotal(of: itemId, for: context.session, on: context.db)
        } else {
            have = try await GuildVaultEntry.totalQuantity(of: itemId, for: context.session.$guild.id ?? UUID(), on: context.db)
        }
        guard have == 1 else {
            try await startVaultQtyPrompt(itemId: itemId, deposit: deposit, context: context)
            return
        }
        try await performVaultMove(itemId: itemId, deposit: deposit, quantity: 1, context: context)
    }

    func startVaultQtyPrompt(itemId: String, deposit: Bool, context: Context) async throws {
        let prompt = await vaultQtyPromptText(itemId: itemId, deposit: deposit, context: context)
        let cancel = context.lingo.localize("guild.found.cancel", locale: context.session.locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(prompt, .inlineKeyboardMarkup(kb)), parseMode: .html, replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        let kind: EphemeralChatState.PendingGuildInput.Kind = deposit ? .vaultDeposit(itemId: itemId) : .vaultWithdraw(itemId: itemId)
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: kind, promptMessageId: sent.messageId)
        )
    }

    private func vaultQtyPromptText(itemId: String, deposit: Bool, context: Context) async -> String {
        let lingo = context.lingo, locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        let have: Int
        if deposit {
            have = (try? await WagonService.townTotal(of: itemId, for: context.session, on: context.db)) ?? 0
            return lingo.localize("guild.vault.deposit_qty_prompt", locale: locale, interpolations: ["item": itemName, "have": "\(have)"])
        } else {
            let guildId = context.session.$guild.id ?? UUID()
            have = (try? await GuildVaultEntry.totalQuantity(of: itemId, for: guildId, on: context.db)) ?? 0
            return lingo.localize("guild.vault.withdraw_qty_prompt", locale: locale, interpolations: ["item": itemName, "have": "\(have)"])
        }
    }

    private func handleVaultQtyInput(text: String, itemId: String, deposit: Bool, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let n = Int(trimmed), n > 0 else {
            // Re-show the prompt in place with an error; keep pending for retry.
            let base = await vaultQtyPromptText(itemId: itemId, deposit: deposit, context: context)
            let err = lingo.localize("capital.market.invalid_number", locale: locale)
            let cancel = lingo.localize("guild.found.cancel", locale: locale)
            let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
            await editScreen(
                chatId: .chat(telegramId),
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: "\(base)\n\n❌ \(err)",
                replyMarkup: kb,
                bot: context.bot
            )
            return
        }

        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))
        try await performVaultMove(itemId: itemId, deposit: deposit, quantity: n, context: context)
    }

    /// Move `quantity` units between the bag and the vault and say what
    /// happened — the typed number's path and the lone unit's alike.
    private func performVaultMove(itemId: String, deposit: Bool, quantity n: Int, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let itemName = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        if deposit {
            switch try await GuildService.depositToVault(itemId: itemId, quantity: n, by: context.session, on: context.db) {
            case .deposited(_, let qty):
                await postStatusBanner("✅ \(lingo.localize("guild.vault.deposited", locale: locale, interpolations: ["item": itemName, "qty": "\(qty)"]))", context: context)
                try await showVault(context: context)
            case .notInGuild:        await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            case .notStackable:      await postStatusBanner("❌ \(lingo.localize("guild.vault.err.not_stackable", locale: locale))", context: context)
            case .notEnoughInBag(let have): await postStatusBanner("❌ \(lingo.localize("guild.vault.err.not_enough_bag", locale: locale, interpolations: ["have": "\(have)"]))", context: context)
            case .vaultFull(let free): await postStatusBanner("❌ \(lingo.localize("guild.vault.err.vault_full", locale: locale, interpolations: ["free": "\(free)"]))", context: context)
            }
        } else {
            switch try await GuildService.withdrawFromVault(itemId: itemId, quantity: n, by: context.session, on: context.db) {
            case .withdrawn(_, let qty):
                await postStatusBanner("✅ \(lingo.localize("guild.vault.withdrawn", locale: locale, interpolations: ["item": itemName, "qty": "\(qty)"]))", context: context)
                try await showVault(context: context)
            case .notInGuild:    await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            case .notPermitted:  await postStatusBanner("❌ \(lingo.localize("guild.vault.err.cannot_withdraw", locale: locale))", context: context)
            case .notEnoughInVault(let have): await postStatusBanner("❌ \(lingo.localize("guild.vault.err.not_enough_vault", locale: locale, interpolations: ["have": "\(have)"]))", context: context)
            case .bagFull(let free, let need, let withWagon): await postStatusBanner("❌ \(lingo.localize(withWagon ? "guild.vault.err.bag_and_wagon_full" : "guild.vault.err.bag_full", locale: locale, interpolations: ["free": "\(free)", "need": "\(need)"]))", context: context)
            }
        }
    }

    /// Stackable, non-equipped bag items grouped by id — the deposit candidates
    /// — and what the hired wagon carries while it is in town (2026-11-08).
    private func stackableBagItems(context: Context) async throws -> [(itemId: String, qty: Int)] {
        let rows = try await InventoryEntry.list(for: context.session, on: context.db)
        var totals: [String: Int] = [:]
        for row in rows where row.equippedSlot == nil {
            guard let item = ItemCatalog.find(row.itemId), item.stackable else { continue }
            totals[row.itemId, default: 0] += row.quantity
        }
        if let userId = context.session.id, try await WagonService.inTown(for: context.session, on: context.db) {
            for pile in try await WagonService.cargo(for: userId, on: context.db) {
                totals[pile.itemId, default: 0] += pile.quantity
            }
        }
        return totals.filter { $0.value > 0 }
            .map { (itemId: $0.key, qty: $0.value) }
            .sorted { $0.itemId < $1.itemId }
    }

    /// `<icon> <name> ×<qty>` — shared by the vault list + deposit/withdraw pickers.
    private func itemLabel(_ itemId: String, qty: Int, lingo: Lingo, locale: String) -> String {
        let item = ItemCatalog.find(itemId)
        let icon = item?.icon.map { "\($0) " } ?? ""
        let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
        return "\(icon)\(name) ×\(qty)"
    }

    // MARK: - Treasury (shared silver pool)

    private func onTreasuryTapped(context: Context) async throws -> Bool {
        try await showTreasury(context: context)
        return true
    }

    func showTreasury(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) else {
            await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            return
        }
        var body = "<b>\(lingo.localize("guild.treasury.title", locale: locale))</b>"
        body += "\n" + lingo.localize("guild.treasury.balance", locale: locale, interpolations: ["silver": "🪙 \(guild.treasury)"])

        let role = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        var actionRow = [TGInlineKeyboardButton(text: lingo.localize("guild.vault.deposit_btn", locale: locale), callbackData: "guild:treasdeposit")]
        if role.canWithdrawVault {
            actionRow.append(TGInlineKeyboardButton(text: lingo.localize("guild.vault.withdraw_btn", locale: locale), callbackData: "guild:treaswithdraw"))
        }
        try await context.bot.sendMessage(session: context.session, text: body, parseMode: .html, replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [actionRow])))
    }

    func startTreasuryPrompt(deposit: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        if !deposit {
            let role = context.session.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
            guard role.canWithdrawVault else {
                await postStatusBanner("❌ \(lingo.localize("guild.treasury.err.cannot_withdraw", locale: locale))", context: context)
                return
            }
        }
        let prompt = await treasuryPromptText(deposit: deposit, context: context)
        let cancel = lingo.localize("guild.found.cancel", locale: locale)
        let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(context.session.telegramId), text: widenedForButtons(prompt, .inlineKeyboardMarkup(kb)), parseMode: .html, replyMarkup: .inlineKeyboardMarkup(kb)
        ))
        let kind: EphemeralChatState.PendingGuildInput.Kind = deposit ? .treasuryDeposit : .treasuryWithdraw
        await Self.closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingGuildInput(
            telegramId: context.session.telegramId,
            input: EphemeralChatState.PendingGuildInput(kind: kind, promptMessageId: sent.messageId)
        )
    }

    private func treasuryPromptText(deposit: Bool, context: Context) async -> String {
        let lingo = context.lingo, locale = context.session.locale
        if deposit {
            return lingo.localize("guild.treasury.deposit_prompt", locale: locale, interpolations: ["have": "🪙 \(context.session.silver)"])
        }
        let guildId = context.session.$guild.id ?? UUID()
        let guild = try? await Guild.find(id: guildId, on: context.db)
        let balance = (guild ?? nil)?.treasury ?? 0
        return lingo.localize("guild.treasury.withdraw_prompt", locale: locale, interpolations: ["have": "🪙 \(balance)"])
    }

    private func handleTreasuryInput(text: String, deposit: Bool, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let telegramId = context.session.telegramId
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let n = Int(trimmed), n > 0 else {
            let base = await treasuryPromptText(deposit: deposit, context: context)
            let err = lingo.localize("capital.market.invalid_number", locale: locale)
            let cancel = lingo.localize("guild.found.cancel", locale: locale)
            let kb = TGInlineKeyboardMarkup(inlineKeyboard: [[TGInlineKeyboardButton(text: cancel, callbackData: "guild:cancelfound")]])
            await editScreen(
                chatId: .chat(telegramId),
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: "\(base)\n\n❌ \(err)",
                replyMarkup: kb,
                bot: context.bot
            )
            return
        }

        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))

        if deposit {
            switch try await GuildService.depositSilver(amount: n, by: context.session, on: context.db) {
            case .deposited(let amount, _):
                await postStatusBanner("✅ \(lingo.localize("guild.treasury.deposited", locale: locale, interpolations: ["silver": "🪙 \(amount)"]))", context: context)
                try await showTreasury(context: context)
            case .notInGuild:        await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            case .notEnoughSilver(let have): await postStatusBanner("❌ \(lingo.localize("guild.treasury.err.not_enough_silver", locale: locale, interpolations: ["have": "🪙 \(have)"]))", context: context)
            }
        } else {
            switch try await GuildService.withdrawSilver(amount: n, by: context.session, on: context.db) {
            case .withdrawn(let amount, _):
                await postStatusBanner("✅ \(lingo.localize("guild.treasury.withdrawn", locale: locale, interpolations: ["silver": "🪙 \(amount)"]))", context: context)
                try await showTreasury(context: context)
            case .notInGuild:    await postStatusBanner("❌ \(lingo.localize("guild.err.not_in_guild", locale: locale))", context: context)
            case .notPermitted:  await postStatusBanner("❌ \(lingo.localize("guild.treasury.err.cannot_withdraw", locale: locale))", context: context)
            case .notEnoughTreasury(let have): await postStatusBanner("❌ \(lingo.localize("guild.treasury.err.not_enough_treasury", locale: locale, interpolations: ["have": "🪙 \(have)"]))", context: context)
            }
        }
    }

    // MARK: - Callback dispatch

    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let data = query.data else { return false }
        let ctrl = Controllers.guildController
        func ack() async { _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id)) }
        func uuid(_ prefix: String) -> UUID? { UUID(uuidString: String(data.dropFirst(prefix.count))) }

        switch true {
        case data == "guild:cancelfound":
            // «❌ Скасувати» of every question here: those that wait for text, and the leaving and the disband.
            await ack()
            if let message = query.message { await cancelQuestion(messageId: message.messageId, context: context) }
            return true
        case data == "guild:foundok" || data == "guild:foundother":
            await ack(); try await ctrl.answerFoundSeal(yes: data == "guild:foundok", messageId: query.message?.messageId, context: context); return true
        case data == "guild:manage":
            // «🔙 Назад» of the list of heirs, drawn over the same message.
            await ack()
            if let messageId = query.message?.messageId, try await ctrl.myGuild(context: context) != nil {
                await ctrl.edit(try await ctrl.manageScreen(for: context.session, lingo: context.lingo, locale: context.session.locale, on: context.db),
                                messageId: messageId, context: context)
            }
            return true
        case data == "guild:leave":
            // Asked since 2026-12-27, as an expulsion is: only an invitation undoes either.
            await ack(); try await ctrl.askLeave(messageId: query.message?.messageId, context: context); return true
        case data.hasPrefix("guild:leaveok:"):
            await ack()
            if let messageId = query.message?.messageId { await Self.stripButtons(messageId: messageId, chatId: .chat(context.session.telegramId), bot: context.bot) }
            // The yes names the guild it was asked about; for another it changes nothing,
            // and the second tap of a double tap finds no guild and says nothing.
            if uuid("guild:leaveok:") == context.session.$guild.id { try await ctrl.handleLeave(context: context) }
            else if context.session.$guild.id != nil { try await ctrl.showGuildHome(context: context) }
            return true
        case data == "guild:disband":
            // Asked since the house (2026-12-27): it goes with the guild, for good.
            await ack(); try await ctrl.askDisband(messageId: query.message?.messageId, context: context); return true
        case data.hasPrefix("guild:disbandok:"):
            await ack()
            if let messageId = query.message?.messageId { await Self.stripButtons(messageId: messageId, chatId: .chat(context.session.telegramId), bot: context.bot) }
            if uuid("guild:disbandok:") == context.session.$guild.id { try await ctrl.handleDisband(context: context) }
            else if context.session.$guild.id != nil { try await ctrl.showGuildHome(context: context) }
            return true
        case data == "guild:invite":
            await ack(); try await ctrl.startInvitePrompt(context: context); return true
        case data == "guild:managemembers":
            await ack(); try await ctrl.showMemberManagement(context: context); return true
        case data == "guild:vault":
            await ack(); try await ctrl.showVault(context: context); return true
        case data == "guild:vaultdeposit":
            await ack(); try await ctrl.showVaultDepositPicker(context: context); return true
        case data == "guild:vaultwithdraw":
            await ack(); try await ctrl.showVaultWithdrawPicker(context: context); return true
        case data.hasPrefix("guild:vdep:"):
            await ack(); try await ctrl.vaultMoveOrAsk(itemId: String(data.dropFirst("guild:vdep:".count)), deposit: true, context: context); return true
        case data.hasPrefix("guild:vwd:"):
            await ack(); try await ctrl.vaultMoveOrAsk(itemId: String(data.dropFirst("guild:vwd:".count)), deposit: false, context: context); return true
        case data == "guild:treasury":
            await ack(); try await ctrl.showTreasury(context: context); return true
        case data == "guild:treasdeposit":
            await ack(); try await ctrl.startTreasuryPrompt(deposit: true, context: context); return true
        case data == "guild:treaswithdraw":
            await ack(); try await ctrl.startTreasuryPrompt(deposit: false, context: context); return true
        case data.hasPrefix("guild:acceptinv:"):
            await ack(); if let id = uuid("guild:acceptinv:") { try await ctrl.handleAcceptInvite(inviteId: id, context: context) }; return true
        case data.hasPrefix("guild:declineinv:"):
            await ack(); if let id = uuid("guild:declineinv:") { try await ctrl.handleDeclineInvite(inviteId: id, context: context) }; return true
        case data == "guild:members":
            await ack(); try await ctrl.showMemberManagement(over: query.message?.messageId, context: context); return true
        case data.hasPrefix("guild:member:"):
            await ack(); if let id = uuid("guild:member:") { try await ctrl.showMember(id, over: query.message?.messageId, context: context) }; return true
        case data.hasPrefix("guild:kick:"):
            await ack(); if let id = uuid("guild:kick:") { try await ctrl.askKick(targetId: id, messageId: query.message?.messageId, context: context) }; return true
        case data.hasPrefix("guild:kickok:"):
            await ack(); if let id = uuid("guild:kickok:") { try await ctrl.handleKick(targetId: id, messageId: query.message?.messageId, context: context) }; return true
        case data.hasPrefix("guild:promote:"):
            await ack(); if let id = uuid("guild:promote:") { try await ctrl.handleSetOfficer(targetId: id, makeOfficer: true, messageId: query.message?.messageId, context: context) }; return true
        case data.hasPrefix("guild:demote:"):
            await ack(); if let id = uuid("guild:demote:") { try await ctrl.handleSetOfficer(targetId: id, makeOfficer: false, messageId: query.message?.messageId, context: context) }; return true
        default:
            if try await ctrl.onHouseCallback(data, query: query, context: context) { return true }
            if try await ctrl.onRequestCallback(data, query: query, context: context) { return true }
            // Unknown (e.g. a stale inline button) — hand to MainController, same as
            // CapitalController, instead of shouting "unsupported content".
            return try await MainController.onCallbackQuery(context: context)
        }
    }

    // MARK: - Role display helpers

    /// ` [TAG]` suffix, or empty for a guild from before the founder chose one.
    /// Keeps display clean instead of showing `[]`.
    func tagSuffix(_ tag: String) -> String {
        tag.isEmpty ? "" : " [\(tag)]"
    }

    private func roleBadge(_ raw: String?) -> String {
        switch raw.flatMap({ GuildRole(rawValue: $0) }) ?? .member {
        case .leader:  return "👑"
        case .officer: return "🎖"
        case .member:  return "🧑"
        }
    }

    /// What stands before a name in a list: only the leader and the officers wear a
    /// sign there (the owner, 2026-12-27).
    private func rankSign(_ raw: String?) -> String { roleRank(raw) < roleRank(nil) ? roleBadge(raw) + " " : "" }

    private func roleDisplay(_ user: User, lingo: Lingo, locale: String) -> String {
        "\(roleBadge(user.guildRole)) \(rankName(user, lingo: lingo, locale: locale))"
    }

    /// The rank alone, the profile's too. «Хорунжий / Хорунжа», «Ратник / Ратниця»;
    /// «Ватажок» has one form (the owner, 2026-12-28).
    func rankName(_ user: User, lingo: Lingo, locale: String) -> String {
        let role = user.guildRole.flatMap { GuildRole(rawValue: $0) } ?? .member
        let key = "guild.role.\(role.rawValue)"
        return role == .leader ? lingo.localize(key, locale: locale) : lingo.localize(key, gender: user.gender, locale: locale)
    }

    /// Sort order for the roster: leader, then officers, then members.
    func roleRank(_ raw: String?) -> Int {
        switch raw.flatMap({ GuildRole(rawValue: $0) }) ?? .member {
        case .leader:  return 0
        case .officer: return 1
        case .member:  return 2
        }
    }
}
