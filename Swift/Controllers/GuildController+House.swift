//
//  GuildController+House.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 27.12.2026.
//
//  «🏰 Дім»: the guild's house (`content/spec/spec-guild-house.md`) — the site of
//  the next level, the common table and the board of tasks — and the handing over
//  of the guild. A reply-keyboard tap sends the house as a message; everything
//  behind it redraws that message in place. A gift is asked for in a message of
//  its own, as the vault's quantity is, and the screen it belongs to is sent anew
//  under its receipt.
//
//  Every line and button is built from `GuildHouseService` / `GuildTaskService`;
//  no emoji stands before a `%{}` in a template (Lingo drops what follows it).
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension GuildController {

    /// What a gift is made of and where it goes.
    enum Gift: Sendable {
        case item(GuildHeap, String)
        case silver(fromTreasury: Bool)

        var heap: GuildHeap {
            if case .item(let heap, _) = self { return heap }
            return .site
        }
    }

    typealias Screen = (text: String, rows: [[TGInlineKeyboardButton]])

    // MARK: - Entry

    func onHouseTapped(context: Context) async throws -> Bool {
        guard let guild = try await myGuild(context: context) else { return true }
        try await send(try await houseScreen(guild, context: context), context: context)
        return true
    }

    /// The viewer's guild, or its absence told.
    func myGuild(context: Context) async throws -> Guild? {
        if let guildId = context.session.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) { return guild }
        await postStatusBanner("❌ \(context.lingo.localize("guild.err.not_in_guild", locale: context.session.locale))", context: context)
        return nil
    }

    func send(_ screen: Screen, context: Context) async throws {
        let keyboard = screen.rows.isEmpty ? nil : TGReplyMarkup.inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: screen.rows))
        try await context.bot.sendMessage(session: context.session, text: screen.text, parseMode: .html, replyMarkup: keyboard)
    }

    func edit(_ screen: Screen, messageId: Int, context: Context) async {
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: false, text: screen.text,
                         replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: screen.rows), bot: context.bot)
    }

    private func role(_ user: User) -> GuildRole { user.guildRole.flatMap(GuildRole.init(rawValue:)) ?? .member }

    private func button(_ text: String, _ data: String) -> TGInlineKeyboardButton {
        TGInlineKeyboardButton(text: text, callbackData: data)
    }

    // MARK: - Callbacks

    /// True when `data` was the house's. A refusal is a modal, which must be the
    /// tap's only answer, so each branch answers for itself — and a throw answers
    /// on its way out.
    func onHouseCallback(_ data: String, query: TGCallbackQuery, context: Context) async throws -> Bool {
        let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, parts[0] == "guild", let messageId = query.message?.messageId else { return false }
        let known: Set<String> = ["house", "give", "giveall", "gives", "givesall", "table", "dish", "cook", "potcancel", "potcancelok",
                                  "ladle", "raise", "board", "claim", "handover", "handto", "handok"]
        guard known.contains(parts[1]) else { return false }

        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        // A line that shows for a moment and wants no tap: a portion is one of many.
        func toast(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: text))
        }
        do {
            try await handleHouse(parts, messageId: messageId, answer: answer, toast: toast, context: context)
        } catch {
            await answer()
            throw error
        }
        return true
    }

    private func handleHouse(_ parts: [String], messageId: Int, answer: (String?) async -> Void, toast: (String) async -> Void,
                             context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        func say(_ key: String, _ values: [String: String] = [:]) -> String { lingo.localize(key, locale: locale, interpolations: values) }
        guard let guildId = user.$guild.id, let guild = try await Guild.find(id: guildId, on: context.db) else {
            await answer("❌ " + say("guild.err.not_in_guild"))
            return
        }
        func redrawTable() async throws { await edit(try await tableScreen(guild, context: context), messageId: messageId, context: context) }

        switch parts[1] {
        case "house":
            await answer(nil)
            await edit(try await houseScreen(guild, context: context), messageId: messageId, context: context)

        case "raise" where parts.count == 3:
            switch try await GuildHouseService.raise(to: Int(parts[2]) ?? 0, by: user, on: context.db) {
            case .raised(let level):
                await answer(nil)
                try await announceHouse(level: level, context: context)
            case .stale:        await answer(nil)
            case .notPermitted: await answer("❌ " + say("guild.err.not_permitted"))
            }
            guard let now = try await Guild.find(id: guildId, on: context.db) else { return }
            await edit(try await houseScreen(now, context: context), messageId: messageId, context: context)

        // A gift: how much, then the gift itself.
        case "give" where parts.count == 4:
            guard let heap = GuildHeap.from(slug: parts[2]) else { return await answer(nil) }
            try await askGift(.item(heap, parts[3]), guild: guild, answer: answer, context: context)
        case "gives" where parts.count == 3:
            try await askGift(.silver(fromTreasury: parts[2] == "t"), guild: guild, answer: answer, context: context)
        case "giveall" where parts.count == 5:
            guard let heap = GuildHeap.from(slug: parts[2]), let count = Int(parts[4]) else { return await answer(nil) }
            try await giveAll(.item(heap, parts[3]), count: count, guild: guild, messageId: messageId, answer: answer, context: context)
        case "givesall" where parts.count == 4:
            guard let count = Int(parts[3]) else { return await answer(nil) }
            try await giveAll(.silver(fromTreasury: parts[2] == "t"), count: count, guild: guild, messageId: messageId,
                              answer: answer, context: context)

        // The common table.
        case "table":
            await answer(nil)
            try await redrawTable()
        case "dish" where parts.count == 3:
            await answer(nil)
            guard case .empty = try await GuildHouseService.pot(of: guildId, on: context.db),
                  let recipe = RecipeCatalog.find(parts[2]), recipe.category == .kitchen else { return try await redrawTable() }
            await edit(dishScreen(recipe, lingo: lingo, locale: locale), messageId: messageId, context: context)
        case "cook" where parts.count == 3:
            guard let recipe = RecipeCatalog.find(parts[2]) else { await answer(nil); return try await redrawTable() }
            switch try await GuildHouseService.start(recipe, by: user, on: context.db) {
            case .started, .gone: await answer(nil)
            case .busy:           await answer("🍲 " + say("guild.table.busy"))
            case .notLearned:     await answer(say("kitchen.alert.not_learned"))
            }
            try await redrawTable()
        case "potcancel":
            guard role(user).canManageMembers else { return await answer("❌ " + say("guild.err.not_permitted")) }
            await answer(nil)
            guard case .filling = try await GuildHouseService.pot(of: guildId, on: context.db) else { return try await redrawTable() }
            await edit((text: say("guild.table.cancel_ask"), rows: [[button(say("guild.table.cancel_yes"), "guild:potcancelok")],
                                                                   [button(say("guild.table.back"), "guild:table")]]),
                       messageId: messageId, context: context)
        case "potcancelok":
            switch try await GuildHouseService.cancelPot(by: user, on: context.db) {
            case .cancelled:
                await answer(nil)
                await postStatusBanner("✅ " + say("guild.table.cancelled"), context: context)
            case .gone:         await answer(nil)
            case .notPermitted: await answer("❌ " + say("guild.err.not_permitted"))
            case .noRoom(let free, let need):
                await answer("🏦 " + say("guild.table.no_room", ["free": "\(free)", "need": "\(need)"]))
            }
            try await redrawTable()
        case "ladle" where parts.count == 3:
            switch try await GuildHouseService.ladle(parts[2], by: user, on: context.db) {
            case .ladled(let recipe): await toast("+1 " + dishIcon(recipe) + dishName(recipe, lingo: lingo, locale: locale))
            case .noRoom(let withWagon):
                await answer("❌ " + say(withWagon ? "guild.vault.err.bag_and_wagon_full" : "guild.vault.err.bag_full", ["free": "0", "need": "1"]))
            case .stale: await answer(nil)
            }
            try await redrawTable()

        // The board of tasks.
        case "board":
            await answer(nil)
            await edit(try await boardScreen(guild, context: context), messageId: messageId, context: context)
        case "claim":
            let silver = try await GuildTaskService.claim(for: user, on: context.db)
            await answer(silver > 0 ? nil : say("guild.board.nothing"))
            if silver > 0 { await postStatusBanner("💰 " + say("guild.board.claimed", ["silver": "🪙 \(silver)"]), context: context) }
            await edit(try await boardScreen(guild, context: context), messageId: messageId, context: context)

        // Handing over (§8): the list, the question, the deed.
        case "handover":
            guard role(user) == .leader else { return await answer("❌ " + say("guild.err.not_leader")) }
            await answer(nil)
            await edit(try await handOverScreen(guild, context: context), messageId: messageId, context: context)
        case "handto" where parts.count == 3:
            guard role(user) == .leader else { return await answer("❌ " + say("guild.err.not_leader")) }
            guard let id = UUID(uuidString: parts[2]), let heir = try await User.find(id, on: context.db), heir.$guild.id == guildId else {
                return await answer("❌ " + say("guild.err.target_not_in_guild"))
            }
            await answer(nil)
            await edit((text: say("guild.handover.ask", ["name": guild.name, "nick": heir.nickname ?? "—"]),
                        rows: [[button(say("guild.handover.yes"), "guild:handok:\(id.uuidString)")], [button(say("guild.back"), "guild:handover")]]),
                       messageId: messageId, context: context)
        case "handok" where parts.count == 3:
            guard let id = UUID(uuidString: parts[2]) else { return await answer(nil) }
            switch try await GuildService.handOver(to: id, by: user, on: context.db) {
            case .handed(let nick, let telegramId, let heirLocale, let name):
                await answer(nil)
                await push("👑 " + lingo.localize("guild.handover.push", locale: heirLocale, interpolations: ["name": name]),
                           toTelegramId: telegramId, context: context)
                await Self.stripButtons(messageId: messageId, chatId: .chat(user.telegramId), bot: context.bot)
                await postStatusBanner("👑 " + say("guild.handover.done", ["nick": nick]), context: context)
                try await showGuildHome(context: context)
            case .notLeader:        await answer("❌ " + say("guild.err.not_leader"))
            case .targetNotInGuild: await answer("❌ " + say("guild.err.target_not_in_guild"))
            }
        default:
            await answer(nil)
        }
    }

    // MARK: - The house (§4)

    private func houseScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        var lines = ["\(guild.emblem) <b>" + lingo.localize("guild.house.title", locale: locale, interpolations: [
            "name": guild.name, "level": "\(guild.houseLevel)"]) + "</b>", ""]
        var rows: [[TGInlineKeyboardButton]] = []

        if let site = try await GuildHouseService.site(of: guild, on: context.db) {
            lines += ["🔨 " + lingo.localize(site.isGathered ? "guild.house.gathered" : "guild.house.building", locale: locale,
                                            interpolations: ["level": "\(site.level)"]), ""]
            lines += requirementLines(site.lines, lingo: lingo, locale: locale)
            if site.isGathered {
                if role(user).canManageMembers {
                    rows.append([button("🏰 " + lingo.localize("guild.house.raise", locale: locale, interpolations: ["level": "\(site.level)"]),
                                        "guild:raise:\(site.level)")])
                } else {
                    lines += ["", lingo.localize("guild.house.who_raises", locale: locale)]
                }
            }
            rows += try await giveRows(site.lines, heap: .site, context: context)
            if let silver = site.lines.first(where: { $0.itemId == GuildHeap.silverId }), silver.missing > 0 {
                if user.silver > 0 { rows.append([button(lingo.localize("guild.house.give_silver", locale: locale), "guild:gives:o")]) }
                if role(user).canWithdrawVault, guild.treasury > 0 {
                    rows.append([button(lingo.localize("guild.house.give_treasury", locale: locale) + " · \(guild.treasury)", "guild:gives:t")])
                }
            }
        } else {
            lines.append(lingo.localize("guild.house.finished", locale: locale))
        }

        // A room that is not open yet has no button, as everywhere in the game.
        if guild.houseLevel >= GuildCatalog.tableLevel {
            rows.append([button("🍲 " + lingo.localize("guild.table.title", locale: locale), "guild:table")])
        }
        if guild.houseLevel >= GuildCatalog.boardLevel {
            rows.append([button("📜 " + lingo.localize("guild.board.title", locale: locale), "guild:board")])
        }
        return (lines.joined(separator: "\n"), rows)
    }

    private func requirementLines(_ lines: [GuildHouseService.Line], lingo: Lingo, locale: String) -> [String] {
        lines.map {
            $0.itemId == GuildHeap.silverId
                ? RequirementLine.silver(have: $0.have, need: $0.need, lingo: lingo, locale: locale, indent: "")
                : RequirementLine.item($0.itemId, have: $0.have, need: $0.need, lingo: lingo, locale: locale, indent: "")
        }
    }

    /// A button for every material the heap still lacks and the viewer has, in
    /// the bag or on the wagon in town.
    private func giveRows(_ lines: [GuildHouseService.Line], heap: GuildHeap, context: Context) async throws -> [[TGInlineKeyboardButton]] {
        var rows: [[TGInlineKeyboardButton]] = []
        for line in lines where line.missing > 0 && line.itemId != GuildHeap.silverId {
            let held = try await WagonService.townTotal(of: line.itemId, for: context.session, on: context.db)
            guard held > 0 else { continue }
            rows.append([button(itemName(line.itemId, context: context, giving: held), "guild:give:\(heap.slug):\(line.itemId)")])
        }
        return rows
    }

    /// «🪵 Сосновий брус · у вас 38»; without `giving`, «🪵 Сосновий брус».
    private func itemName(_ itemId: String, context: Context, giving held: Int? = nil) -> String {
        let item = ItemCatalog.find(itemId), locale = context.session.locale
        let icon = item?.icon.map { "\($0) " } ?? ""
        let name = item.map { context.lingo.localize($0.nameKey, locale: locale) } ?? itemId
        guard let held else { return icon + name }
        return icon + context.lingo.localize("guild.heap.give", locale: locale, interpolations: ["item": name, "have": "\(held)"])
    }

    // MARK: - A gift

    /// What the giver holds of it and what the heap lacks, read afresh.
    private func state(of gift: Gift, guild: Guild, context: Context) async throws -> (held: Int, missing: Int) {
        let lines: [GuildHouseService.Line]
        if gift.heap == .site {
            lines = try await GuildHouseService.site(of: guild, on: context.db)?.lines ?? []
        } else if let guildId = guild.id, case .filling(_, _, let pot) = try await GuildHouseService.pot(of: guildId, on: context.db) {
            lines = pot
        } else {
            lines = []
        }
        switch gift {
        case .item(_, let itemId):
            return (try await WagonService.townTotal(of: itemId, for: context.session, on: context.db),
                    lines.first { $0.itemId == itemId }?.missing ?? 0)
        case .silver(let fromTreasury):
            return (fromTreasury ? guild.treasury : context.session.silver, lines.first { $0.itemId == GuildHeap.silverId }?.missing ?? 0)
        }
    }

    private func giftPrompt(_ gift: Gift, held: Int, missing: Int, context: Context) -> String {
        let lingo = context.lingo, locale = context.session.locale
        switch gift {
        case .item(_, let itemId):
            // Worded as the vault's question and the trade's are: the bare name in «».
            let name = ItemCatalog.find(itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? itemId
            return lingo.localize("guild.heap.ask", locale: locale, interpolations: ["item": name, "have": "\(held)", "missing": "\(missing)"])
        case .silver(let fromTreasury):
            return lingo.localize(fromTreasury ? "guild.heap.ask_treasury" : "guild.heap.ask_silver", locale: locale,
                                  interpolations: ["have": "🪙 \(held)", "missing": "🪙 \(missing)"])
        }
    }

    /// «Покласти N», N being all that fits: what the giver holds, or what is missing.
    private func giftAllRow(_ gift: Gift, count: Int, context: Context) -> [TGInlineKeyboardButton] {
        let label = "✅ " + context.lingo.localize("guild.heap.all", locale: context.session.locale, interpolations: ["count": "\(count)"])
        switch gift {
        case .item(let heap, let itemId): return [button(label, "guild:giveall:\(heap.slug):\(itemId):\(count)")]
        case .silver(let fromTreasury):   return [button(label, "guild:givesall:\(fromTreasury ? "t" : "o"):\(count)")]
        }
    }

    /// How much? A lone unit, or a heap that lacks one, is not asked about — the
    /// only answer is 1.
    private func askGift(_ gift: Gift, guild: Guild, answer: (String?) async -> Void, context: Context) async throws {
        if case .silver(fromTreasury: true) = gift, !role(context.session).canWithdrawVault {
            return await answer("❌ " + context.lingo.localize("guild.treasury.err.cannot_withdraw", locale: context.session.locale))
        }
        let (held, missing) = try await state(of: gift, guild: guild, context: context)
        let most = min(held, missing)
        guard most > 0 else { return await answer(context.lingo.localize("guild.heap.nothing", locale: context.session.locale)) }
        await answer(nil)
        if most == 1 { return try await perform(gift, quantity: 1, context: context) }
        let kind: EphemeralChatState.PendingGuildInput.Kind
        switch gift {
        case .item(let heap, let itemId): kind = .heapItem(heap: heap, itemId: itemId)
        case .silver(let fromTreasury):   kind = .heapSilver(fromTreasury: fromTreasury)
        }
        try await askGuild(giftPrompt(gift, held: held, missing: missing, context: context), kind: kind,
                           extra: [giftAllRow(gift, count: most, context: context)], context: context)
    }

    /// The button under the question. Its number is what the question counted:
    /// when that no longer stands — a second tap, another member's gift — the
    /// question goes and nothing is given.
    private func giveAll(_ gift: Gift, count: Int, guild: Guild, messageId: Int, answer: (String?) async -> Void, context: Context) async throws {
        let (held, missing) = try await state(of: gift, guild: guild, context: context)
        let stands = count > 0 && min(held, missing) == count
        await answer(stands ? nil : context.lingo.localize("guild.heap.nothing", locale: context.session.locale))
        await Self.cancelQuestion(messageId: messageId, context: context)
        guard stands else { return try await sendHome(of: gift.heap, context: context) }
        try await perform(gift, quantity: count, context: context)
    }

    func handleHeapInput(text: String, _ gift: Gift, pending: EphemeralChatState.PendingGuildInput, context: Context) async throws {
        let telegramId = context.session.telegramId
        guard let quantity = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), quantity > 0 else {
            guard let guild = try await myGuild(context: context) else { return }
            let (held, missing) = try await state(of: gift, guild: guild, context: context)
            let refusal = context.lingo.localize("capital.market.invalid_number", locale: context.session.locale)
            let most = min(held, missing)
            await editScreen(chatId: .chat(telegramId), messageId: pending.promptMessageId, isPhoto: false,
                             text: giftPrompt(gift, held: held, missing: missing, context: context) + "\n\n❌ \(refusal)",
                             replyMarkup: cancelKeyboard(extra: most > 0 ? [giftAllRow(gift, count: most, context: context)] : [],
                                                         lingo: context.lingo, locale: context.session.locale), bot: context.bot)
            return
        }
        _ = await EphemeralChatState.shared.takePendingGuildInput(telegramId: telegramId)
        _ = try? await context.bot.deleteMessage(params: TGDeleteMessageParams(chatId: .chat(telegramId), messageId: pending.promptMessageId))
        try await perform(gift, quantity: quantity, context: context)
    }

    /// The gift, its receipt, and the screen it belongs to. The last piece also
    /// tells whoever may raise the house that everything is there.
    private func perform(_ gift: Gift, quantity: Int, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let result: GuildHouseService.GiveResult
        let what: String
        switch gift {
        case .item(let heap, let itemId):
            result = try await GuildHouseService.give(itemId, quantity: quantity, to: heap, by: context.session, on: context.db)
            what = "× " + itemName(itemId, context: context)
        case .silver(let fromTreasury):
            result = try await GuildHouseService.giveSilver(quantity, fromTreasury: fromTreasury, by: context.session, on: context.db)
            what = " 🪙"
        }
        switch result {
        case .given(let count, let finished):
            // One banner: the next one would delete the receipt.
            var receipt = "✅ " + lingo.localize("guild.heap.given", locale: locale, interpolations: ["what": "\(count)\(what)"])
            if case .cooked(let recipeId, let portions) = finished, let recipe = RecipeCatalog.find(recipeId) {
                receipt += "\n🍲 " + lingo.localize("guild.table.cooked", locale: locale, interpolations: [
                    "dish": dishName(recipe, lingo: lingo, locale: locale), "portions": "\(portions)"])
            }
            await postStatusBanner(receipt, context: context)
            if case .gathered(let level) = finished { try await announceGathered(level: level, context: context) }
        case .nothing, .gone:
            await postStatusBanner("❌ " + lingo.localize("guild.heap.nothing", locale: locale), context: context)
        case .notPermitted:
            await postStatusBanner("❌ " + lingo.localize("guild.treasury.err.cannot_withdraw", locale: locale), context: context)
        }
        try await sendHome(of: gift.heap, context: context)
    }

    private func sendHome(of heap: GuildHeap, context: Context) async throws {
        guard let guild = try await myGuild(context: context) else { return }
        try await send(heap == .site ? try await houseScreen(guild, context: context) : try await tableScreen(guild, context: context),
                       context: context)
    }

    /// To the leader and the officers, the giver apart: their own screen says it.
    private func announceGathered(level: Int, context: Context) async throws {
        guard let guild = try await myGuild(context: context) else { return }
        for member in try await guild.members(on: context.db) where role(member).canManageMembers && member.id != context.session.id {
            let path = ["capital.button.street.castle", "capital.button.guild", "guild.button.house"]
                .map { context.lingo.localize($0, locale: member.locale) }.joined(separator: " → ")
            await push("🔨 " + context.lingo.localize("guild.house.gathered_push", locale: member.locale, interpolations: [
                "level": "\(level)", "path": path]), toTelegramId: member.telegramId, context: context)
        }
    }

    /// «🏰 Дім гільдії «Вовки» зведено до 2 рівня!» to every member, and what it opened.
    private func announceHouse(level: Int, context: Context) async throws {
        guard let guild = try await myGuild(context: context) else { return }
        for member in try await guild.members(on: context.db) {
            var text = "🏰 <b>" + context.lingo.localize("guild.house.raised", locale: member.locale, interpolations: [
                "name": guild.name, "level": "\(level)"]) + "</b>"
            let rooms = [(GuildCatalog.tableLevel, "🍲 ", "guild.table.title"), (GuildCatalog.boardLevel, "📜 ", "guild.board.title")]
                .filter { $0.0 == level }.map { $0.1 + context.lingo.localize($0.2, locale: member.locale) }
            if !rooms.isEmpty {
                text += "\n" + context.lingo.localize("guild.house.raised_room", locale: member.locale,
                                                      interpolations: ["room": rooms.joined(separator: ", ")])
            }
            await push(text, toTelegramId: member.telegramId, context: context)
        }
    }

    // MARK: - The common table (§5)

    /// «+42 🍖 · +11 ❤️», what is zero left out.
    private static func effect(vigor: Int, hp: Int) -> String {
        [(vigor, "🍖"), (hp, "❤️")].filter { $0.0 > 0 }.map { "+\($0.0) \($0.1)" }.joined(separator: " · ")
    }

    /// What a portion of the dish restores.
    private static func effect(of recipe: Recipe) -> String {
        var vigor = 0, hp = 0
        for effect in ItemCatalog.find(recipe.output.itemId)?.effects ?? [] {
            switch effect {
            case .restoreVigor(let amount): vigor += amount
            case .restoreHP(let amount):    hp += amount
            // Shares and wards are a tincture's, and no tincture is a dish.
            case .restoreVigorPercent, .restoreHPPercent, .sleepWard, .vigorThrift: break
            }
        }
        return effect(vigor: vigor, hp: hp)
    }

    private func dishName(_ recipe: Recipe, lingo: Lingo, locale: String) -> String {
        ItemCatalog.find(recipe.output.itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? recipe.output.itemId
    }

    private func dishIcon(_ recipe: Recipe) -> String {
        ItemCatalog.find(recipe.output.itemId)?.icon.map { "\($0) " } ?? ""
    }

    private func tableScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        func say(_ key: String, _ values: [String: String] = [:]) -> String { lingo.localize(key, locale: locale, interpolations: values) }
        let back = [button(say("guild.back"), "guild:house")]
        guard let guildId = guild.id, guild.houseLevel >= GuildCatalog.tableLevel else { return try await houseScreen(guild, context: context) }
        let title = "🍲 <b>" + say("guild.table.title") + "</b>"

        switch try await GuildHouseService.pot(of: guildId, on: context.db) {
        case .empty:
            let rows = try await GuildHouseService.dishes(for: user, on: context.db).map { recipe in
                [button("\(dishIcon(recipe))\(dishName(recipe, lingo: lingo, locale: locale)) · \(Self.effect(of: recipe))", "guild:dish:\(recipe.id)")]
            }
            return ([title, "", say("guild.table.empty", ["portions": "\(GuildCatalog.potPortions)"])].joined(separator: "\n"), rows + [back])

        case .filling(let recipe, let portions, let lines):
            let text = [title, "", dishTitle(recipe, portions: portions, lingo: lingo, locale: locale),
                        say("guild.table.portion", ["effect": Self.effect(of: recipe)]), ""]
                + requirementLines(lines, lingo: lingo, locale: locale)
            var rows = try await giveRows(lines, heap: .pot, context: context)
            if role(user).canManageMembers { rows.append([button(say("guild.table.cancel"), "guild:potcancel")]) }
            return (text.joined(separator: "\n"), rows + [back])

        case .ready(let recipe, let left, let portions):
            let dish = recipe.output.itemId
            let held = try await WagonService.townTotal(of: dish, for: user, on: context.db)
            let wagonInTown = try await WagonService.inTown(for: user, on: context.db)
            let room = try await WagonService.room(for: dish, user: user, wagonInTown: wagonInTown, on: context.db)
            let withWagon = wagonInTown && WagonService.carries(dish)
            let text = [title, "",
                        dishIcon(recipe) + say("guild.table.ready", ["dish": dishName(recipe, lingo: lingo, locale: locale), "left": "\(left)",
                                                                    "portions": "\(portions)"]),
                        say("guild.table.portion", ["effect": Self.effect(of: recipe)]), "",
                        say("guild.table.have", ["have": "\(held)"]),
                        say(withWagon ? "guild.table.free_wagon" : "guild.table.free", ["free": "\(room.bagFree + room.wagonFree)"])]
            return (text.joined(separator: "\n"), [[button(say("guild.table.ladle"), "guild:ladle:\(recipe.id)")], back])
        }
    }

    private func dishTitle(_ recipe: Recipe, portions: Int, lingo: Lingo, locale: String) -> String {
        dishIcon(recipe) + "<b>" + lingo.localize("guild.table.dish_title", locale: locale, interpolations: [
            "dish": dishName(recipe, lingo: lingo, locale: locale), "portions": "\(portions)"]) + "</b>"
    }

    /// The dish before the pot goes on: what a portion gives and what ten take.
    private func dishScreen(_ recipe: Recipe, lingo: Lingo, locale: String) -> Screen {
        let portions = GuildCatalog.potPortions
        let takes = recipe.inputs.map { input in
            let item = ItemCatalog.find(input.itemId)
            return "\(input.quantity * portions)× \(item?.icon.map { "\($0) " } ?? "")\(item.map { lingo.localize($0.nameKey, locale: locale) } ?? input.itemId)"
        }
        let text = [dishTitle(recipe, portions: portions, lingo: lingo, locale: locale),
                    lingo.localize("guild.table.portion", locale: locale, interpolations: ["effect": Self.effect(of: recipe)]), "",
                    lingo.localize("guild.table.needs", locale: locale)] + takes
        return (text.joined(separator: "\n"), [[button(lingo.localize("guild.table.cook", locale: locale), "guild:cook:\(recipe.id)")],
                                               [button(lingo.localize("guild.table.back", locale: locale), "guild:table")]])
    }

    // MARK: - The board of tasks (§6)

    private func boardScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale
        func say(_ key: String, _ values: [String: String] = [:]) -> String { lingo.localize(key, locale: locale, interpolations: values) }
        guard guild.houseLevel >= GuildCatalog.boardLevel else { return try await houseScreen(guild, context: context) }
        let board = try await GuildTaskService.board(guild: guild, viewer: context.session, on: context.db)
        let until = Countdown.format(GuildTaskService.secondsUntilNextWeek(), lingo: lingo, locale: locale)
        var lines = ["📜 <b>" + say("guild.board.title") + "</b> · " + say("guild.board.until", ["time": until])]
        for task in board.tasks {
            let state: String
            if task.claimed { state = say("guild.board.taken") }
            else if task.pays { state = say("guild.board.reward", ["silver": "🪙 \(GuildCatalog.taskSilver)"]) }
            else if task.mine >= task.math.half { state = say("guild.board.enough") }
            else { state = say("guild.board.to_half", ["left": "\(task.math.half - task.mine)"]) }
            lines += ["", say(task.kind.nameKey) + "  (\(task.total)/\(task.math.target))" + (task.isDone ? " ✅" : ""),
                      say("guild.board.mine", ["amount": "\(task.mine)"]) + " · " + state]
        }
        if board.owedLastWeek > 0 { lines += ["", say("guild.board.last_week", ["silver": "🪙 \(board.owedLastWeek)"])] }
        let owed = board.owed + board.owedLastWeek
        let claim = owed > 0 ? [[button("🎁 " + say("guild.board.claim", ["silver": "🪙 \(owed)"]), "guild:claim")]] : []
        return (lines.joined(separator: "\n"), claim + [[button(say("guild.back"), "guild:house")]])
    }

    // MARK: - Handing over, leaving, expelling, disbanding (§8)

    private func handOverScreen(_ guild: Guild, context: Context) async throws -> Screen {
        let lingo = context.lingo, locale = context.session.locale
        let members = try await guild.members(on: context.db).filter { $0.id != context.session.id }
            .sorted { roleRank($0.guildRole) < roleRank($1.guildRole) }
        let rows = members.compactMap { member in member.id.map { [button(member.nickname ?? "—", "guild:handto:\($0.uuidString)")] } }
        var text = "<b>\(lingo.localize("guild.handover.title", locale: locale))</b>"
        if rows.isEmpty { text += "\n\n<i>\(lingo.localize("guild.members.empty", locale: locale))</i>" }
        return (text, rows + [[button(lingo.localize("guild.back", locale: locale), "guild:manage")]])
    }

    func askLeave(messageId: Int?, context: Context) async throws {
        // The leader has no such button; an old message's gets its refusal, not a question.
        guard role(context.session) != .leader else { return try await handleLeave(context: context) }
        guard let messageId, let guild = try await myGuild(context: context), let guildId = guild.id else { return }
        let lingo = context.lingo, locale = context.session.locale
        await edit((text: "🚪 " + lingo.localize("guild.leave.ask", locale: locale, interpolations: ["name": guild.name]),
                    rows: [[button(lingo.localize("guild.leave.yes", locale: locale), "guild:leaveok:\(guildId.uuidString)")],
                           [button(lingo.localize("guild.found.cancel", locale: locale), "guild:cancelfound")]]),
                   messageId: messageId, context: context)
    }

    func askKick(targetId: UUID, messageId: Int?, context: Context) async throws {
        guard let messageId, let guild = try await myGuild(context: context) else { return }
        let lingo = context.lingo, locale = context.session.locale
        guard role(context.session).canManageMembers else {
            return await postStatusBanner("❌ " + lingo.localize("guild.err.not_permitted", locale: locale), context: context)
        }
        guard let target = try await User.find(targetId, on: context.db), target.$guild.id == guild.id else {
            try await showMemberManagement(over: messageId, context: context)
            return await postStatusBanner("❌ " + lingo.localize("guild.err.target_not_in_guild", locale: locale), context: context)
        }
        await edit((text: "👢 " + lingo.localize("guild.kick.ask", locale: locale, interpolations: ["nick": target.nickname ?? "—"]),
                    rows: [[button(lingo.localize("guild.kick.yes", locale: locale), "guild:kickok:\(targetId.uuidString)")],
                           [button(lingo.localize("guild.back", locale: locale), "guild:member:\(targetId.uuidString)")]]),
                   messageId: messageId, context: context)
    }

    func askDisband(messageId: Int?, context: Context) async throws {
        guard let messageId, let guild = try await myGuild(context: context), let guildId = guild.id else { return }
        let lingo = context.lingo, locale = context.session.locale
        await edit((text: "💥 " + lingo.localize("guild.disband.ask", locale: locale, interpolations: ["name": guild.name]),
                    rows: [[button(lingo.localize("guild.disband.yes", locale: locale), "guild:disbandok:\(guildId.uuidString)")],
                           [button(lingo.localize("guild.found.cancel", locale: locale), "guild:cancelfound")]]),
                   messageId: messageId, context: context)
    }
}
