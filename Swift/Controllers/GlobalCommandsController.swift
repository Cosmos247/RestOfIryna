//
//  GlobalCommandsController.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import Fluent
import Foundation      // Date / DateFormatter — the /link deadline
@preconcurrency import Lingo
import SwiftTelegramBot

/// Controller for global commands (/help, /settings, /buttons)
final class GlobalCommandsController: @unchecked Sendable {

    let bot: TGBot
    let db: any Database
    let lingo: Lingo

    init(bot: TGBot, db: any Database, lingo: Lingo) {
        self.bot = bot
        self.db = db
        self.lingo = lingo
    }

    // MARK: - Registration

    /// Register all global command handlers with the dispatcher
    func registerHandlers(dispatcher: TGDefaultDispatcher) async {
        await dispatcher.add(TGCommandHandler(commands: ["/help"]) { update in
            try await self.handleHelp(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/settings"]) { [weak self] update in
            try await self?.handleSettings(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/buttons"]) { [weak self] update in
            try await self?.handleButtons(update: update)
        })

        // `/menu` is the player-facing alias for `/buttons`. Surfaced via
        // `setMyCommands` in the Telegram hamburger menu so the player has a
        // discoverable escape hatch if the reply keyboard ever collapses or a
        // second device opens the chat with a stale keyboard from another
        // routerName.
        await dispatcher.add(TGCommandHandler(commands: ["/menu"]) { [weak self] update in
            try await self?.handleButtons(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/grant"]) { [weak self] update in
            try await self?.handleGrant(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/drain"]) { [weak self] update in
            try await self?.handleDrain(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/revoke"]) { [weak self] update in
            try await self?.handleRevoke(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/content"]) { [weak self] update in
            try await self?.handleContent(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/reload"]) { [weak self] update in
            try await self?.handleReload(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/link"]) { [weak self] update in
            try await self?.handleLink(update: update)
        })

        // `/rename` (2026-12-06, `spec-names.md` §5): a nickname, an estate's or a
        // guild's name, by a developer.
        await dispatcher.add(TGCommandHandler(commands: ["/rename"]) { [weak self] update in
            try await self?.handleRename(update: update)
        })

        // Zlatnyks for Telegram Stars (2026-12-04, `spec-stars.md`): Telegram
        // requires a bot that sells to answer `/terms` and `/paysupport`;
        // `/refund` is the developer's, the only way to return stars.
        await dispatcher.add(TGCommandHandler(commands: ["/terms"]) { [weak self] update in
            try await self?.handleTerms(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/paysupport"]) { [weak self] update in
            try await self?.handlePaySupport(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/refund"]) { [weak self] update in
            try await self?.handleRefund(update: update)
        })

        await dispatcher.add(TGCommandHandler(commands: ["/reconcile"]) { [weak self] update in
            try await self?.handleReconcile(update: update)
        })
    }

    // MARK: - Command Handlers

    private func handleHelp(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }

        // AUTH: Comment out this block to disable authorization
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)

        let helpText = generateHelpText(lingo: lingo, session: session)
        try await bot.sendMessage(session: session, text: helpText, parseMode: .html)
    }

    private func handleSettings(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }

        // AUTH: Comment out this block to disable authorization
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)

        let settingsController = Controllers.settingsController
        try await settingsController.showSettingsMenuLogic(bot: bot, session: session, lingo: lingo)

        // Use partial update for better performance
        try await session.saveAndCache(in: db)
    }

    private func handleButtons(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }

        // AUTH: Comment out this block to disable authorization
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)

        guard let controller = Controllers.all.first(where: { $0.routerName == session.routerName }) else { return }
        // The escape hatch has to restore the keyboard the player should have,
        // not the resting one: on the road the nav keyboard carries Turn back
        // where Explore normally sits, and only a query knows — so this one
        // asks, being async with a database in hand. Two routers wear that
        // keyboard and both are reachable mid-trip: the hub itself, and the bag
        // (opening it flips routerName without touching what is on screen).
        let wearsNavKeyboard = [Controllers.mainController.routerName,
                                Controllers.inventoryController.routerName]
        let markup: TGReplyMarkup?
        if wearsNavKeyboard.contains(controller.routerName),
           try await TravelState.current(for: session, on: db) != nil {
            markup = Controllers.mainController.mainKeyboard(session: session, lingo: lingo, traveling: true)
        } else {
            markup = controller.generateControllerKB(session: session, lingo: lingo)
        }
        if let markup {
            let keyboardRestored = lingo.localize("keyboard.restored", locale: session.locale)
            try await bot.sendMessage(session: session, text: "⌨️ \(keyboardRestored).", replyMarkup: markup)
        }
    }

    /// Escape text destined for a `parseMode: .html` message — through
    /// `TelegramHTML`, the one implementation (the registration welcome uses
    /// it too).
    ///
    /// Needed because `/reload` echoes VALIDATOR OUTPUT, which is arbitrary
    /// developer-facing prose rather than curated locale copy — and two rules
    /// legitimately say things like "expected min <= base <= max". Unescaped,
    /// Telegram rejects the whole message, so the one code path whose entire
    /// job is to explain a refusal would silently deliver nothing at all.
    private static func htmlEscaped(_ text: String) -> String {
        TelegramHTML.escaped(text)
    }

    /// Dev-only `/content` — what bundle is actually loaded right now.
    ///
    /// Reports the CONTENT HASH rather than a version string: a version is what
    /// someone remembered to type, the hash is what the process is really
    /// serving. It is the fastest way to answer "is this bot running the bundle
    /// I just edited".
    private func handleContent(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)
        let lines = [
            "\u{1F4E6} <b>\(Self.htmlEscaped(GameData.current.summaryLine))</b>",
            "",
            "<code>\(Self.htmlEscaped(ContentBootstrap.contentDirectory))</code>"
        ]
        try await bot.sendMessage(session: session, text: lines.joined(separator: "\n"), parseMode: .html)
    }

    /// Dev-only `/reload` — hot-swap the content bundle from disk.
    ///
    /// The whole safety story is the ORDER: parse → validate → live-check →
    /// build → install. Everything that can fail happens before anything is
    /// touched, and `install` is a reference store that cannot fail. A refused
    /// reload leaves the running game on exactly the snapshot it was serving,
    /// which is what makes this safe to run with players mid-expedition.
    ///
    /// Not reloaded: **Lingo**. `AppState.lingo` is a `let` captured by every
    /// controller, so new locale strings still need a restart — worth saying out
    /// loud, because "I reloaded and my new string is still missing" is the
    /// obvious first confusion.
    private func handleReload(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)
        do {
            let outcome = try await ContentBootstrap.reload(on: db, logger: appState?.logger ?? Logger(label: "reload"))
            var lines = ["\u{2705} <b>Content reloaded</b>", "",
                         "<code>\(Self.htmlEscaped(outcome.summaryLine))</code>"]
            if !outcome.warnings.isEmpty {
                lines.append("")
                lines.append("\u{26A0}\u{FE0F} \(outcome.warnings.count) warning(s):")
                for warning in outcome.warnings.prefix(5) {
                    lines.append("\u{2022} <code>\(Self.htmlEscaped(warning))</code>")
                }
            }
            lines.append("")
            lines.append("<i>Locale strings are not reloaded — those still need a restart.</i>")
            try await bot.sendMessage(session: session, text: lines.joined(separator: "\n"), parseMode: .html)
        } catch {
            let detail = Self.htmlEscaped(String("\(error)".prefix(1200)))
            let text = "\u{274C} <b>Reload refused — the running bundle is untouched.</b>\n\n<code>\(detail)</code>"
            try await bot.sendMessage(session: session, text: text, parseMode: .html)
        }
    }

    /// Dev-only `/link` — mint a fresh invite deep link.
    ///
    /// The link is the whole access-control surface of the closed test: it
    /// carries an encrypted timestamp (`InviteToken`), it is good for five
    /// minutes, and anyone who opens the bot through it inside that window is
    /// added to `allowed_users` and dropped into registration. It names nobody,
    /// so one link admits everyone the admin forwards it to before it goes
    /// stale — send it to a group, or mint a new one per person; both work.
    ///
    /// Deliberately NOT localized to the caller's Telegram language: this is a
    /// developer command with exactly one caller, and it uses his stored locale
    /// like every other screen he sees.
    private func handleLink(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)

        guard let username = appState.botUsername, !username.isEmpty else {
            let text = "\u{274C} " + lingo.localize("access.link.unavailable", locale: session.locale)
            try await bot.sendMessage(session: session, text: text, parseMode: .html)
            return
        }

        let issuedAt = Date()
        let token = InviteToken.make(secret: appState.inviteSecret, at: issuedAt)
        let url = "https://t.me/\(username)?start=\(token)"
        let validity = Countdown.format(Int(InviteToken.validity.rounded()), lingo: lingo, locale: session.locale)

        // The deadline as a wall clock, in the same zone every other daily
        // system uses. "Valid for 5 minutes" is not actionable once the message
        // has been sitting in the chat while you find the player to send it to;
        // "until 22:41" is.
        let clock = DateFormatter()
        clock.dateFormat = "HH:mm"
        clock.timeZone = TimeZone(identifier: GameDay.timeZoneID) ?? TimeZone(identifier: "UTC")!
        let until = clock.string(from: issuedAt.addingTimeInterval(InviteToken.validity))

        // Both forms are wrapped in <code>, which Telegram renders as
        // tap-to-copy — the point of the message is to be FORWARDED, and a
        // rendered hyperlink is the one thing you cannot cleanly copy out of a
        // chat. The bare token is not a duplicate of the link: a deep link
        // delivers its payload only when the client actually sends
        // `/start <token>`, and a player who already has the chat open, or who
        // just types to the bot, arrives with nothing (seen live as
        // `no start payload`). Pasting the code works from any state.
        let text = "\u{1F517} " + lingo.localize(
            "access.link.ready",
            locale: session.locale,
            interpolations: ["url": url, "code": token, "validity": validity, "until": until]
        )
        try await bot.sendMessage(session: session, text: text, parseMode: .html)
    }

    /// Dev-only `/grant <item_id> <quantity>` — gives items to the caller.
    /// Restricted to the mitya account (test profile).
    private func handleGrant(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard fromId.id == mitya else { return }
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let text = update.message?.text ?? ""
        let parts = text.components(separatedBy: " ").filter { !$0.isEmpty }

        guard parts.count >= 3, let quantity = Int(parts[2]), quantity > 0 else {
            let usage = lingo.localize("grant.usage", locale: locale)
            try await bot.sendMessage(session: session, text: usage, parseMode: .html)
            return
        }

        let itemId = parts[1]
        guard let item = ItemCatalog.find(itemId) else {
            let msg = lingo.localize("grant.unknown_item", locale: locale, interpolations: ["id": itemId])
            try await bot.sendMessage(session: session, text: msg, parseMode: .html)
            return
        }

        let itemName = lingo.localize(item.nameKey, locale: locale)
        do {
            try await InventoryEntry.add(itemId, quantity: quantity, to: session, on: db)
            let msg = lingo.localize("grant.success", locale: locale, interpolations: ["item": itemName, "qty": "\(quantity)"])
            try await bot.sendMessage(session: session, text: msg, parseMode: .html)
        } catch InventoryError.inventoryFull {
            let msg = lingo.localize("inventory.full", locale: locale)
            try await bot.sendMessage(session: session, text: msg, parseMode: .html)
        }
    }

    /// Dev-only `/drain <amount>` — drops the caller's vigor by N, clamped to 0.
    /// Restricted to the mitya account (test profile). Does not trigger starvation
    /// HP loss (that is a per-room transition effect, not a raw drain).
    private func handleDrain(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard fromId.id == mitya else { return }
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let text = update.message?.text ?? ""
        let parts = text.components(separatedBy: " ").filter { !$0.isEmpty }

        guard parts.count >= 2, let amount = Int(parts[1]), amount > 0 else {
            let usage = lingo.localize("drain.usage", locale: locale)
            try await bot.sendMessage(session: session, text: usage, parseMode: .html)
            return
        }

        let drained = VigorService.drain(session, amount: amount)
        try await session.saveAndCache(in: db)

        let msg = lingo.localize("drain.success", locale: locale, interpolations: [
            "amount": "\(drained)",
            "current": "\(session.vigor)",
            "max": "\(session.maxVigor)"
        ])
        try await bot.sendMessage(session: session, text: msg, parseMode: .html)
    }

    /// Dev-only `/revoke <item_id> <quantity>` — removes items from the caller's
    /// inventory. Restricted to the mitya account (test profile). Responds with
    /// "not enough" if the player doesn't have the requested quantity; nothing is
    /// partially removed in that case.
    private func handleRevoke(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard fromId.id == mitya else { return }
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }

        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let text = update.message?.text ?? ""
        let parts = text.components(separatedBy: " ").filter { !$0.isEmpty }

        guard parts.count >= 3, let quantity = Int(parts[2]), quantity > 0 else {
            let usage = lingo.localize("revoke.usage", locale: locale)
            try await bot.sendMessage(session: session, text: usage, parseMode: .html)
            return
        }

        let itemId = parts[1]
        guard let item = ItemCatalog.find(itemId) else {
            let msg = lingo.localize("revoke.unknown_item", locale: locale, interpolations: ["id": itemId])
            try await bot.sendMessage(session: session, text: msg, parseMode: .html)
            return
        }

        let removed = try await InventoryEntry.remove(itemId, quantity: quantity, from: session, on: db)
        let itemName = lingo.localize(item.nameKey, locale: locale)
        guard removed else {
            let msg = lingo.localize("revoke.not_enough", locale: locale, interpolations: ["item": itemName])
            try await bot.sendMessage(session: session, text: msg, parseMode: .html)
            return
        }

        let msg = lingo.localize("revoke.success", locale: locale, interpolations: ["item": itemName, "qty": "\(quantity)"])
        try await bot.sendMessage(session: session, text: msg, parseMode: .html)
    }

    // MARK: - Helper Methods

    private func generateHelpText(lingo: Lingo, session: User) -> String {

        let welcome = lingo.localize("welcome", locale: session.locale)
        let hereAreTheCommands = lingo.localize("here.are.commands", locale: session.locale)
        let helpMainMenu = lingo.localize("help.main.menu", locale: session.locale)
        let helpShowButtons = lingo.localize("help.show.buttons", locale: session.locale)
        let settingsButtons = lingo.localize("settings.title", locale: session.locale)

        let howToUse = lingo.localize("how.to.use", locale: session.locale)
        let howToShowButtons = lingo.localize("how.to.show.buttons", locale: session.locale)
        let howToSettings = lingo.localize("how.to.settings", locale: session.locale)

        let enjoyChatting = lingo.localize("enjoy.chatting", locale: session.locale)

        return """
        <b>RestOfIryna Help</b>

        \(welcome)!

        \(hereAreTheCommands):

        <b>/start</b> – 📟 \(helpMainMenu)
        <b>/buttons</b> – ⌨️ \(settingsButtons)
        <b>/settings</b> – ⚙️ \(helpShowButtons)

        <b>\(howToUse):</b>
        • \(howToShowButtons).
        • \(howToSettings).

        \(enjoyChatting).
        """
    }

    // MARK: - Stars (2026-12-04, `spec-stars.md`)

    // MARK: - /rename (2026-12-06, `spec-names.md` §5)

    /// Dev-only: `/rename <nick> | <new nick>`, `/rename estate <nick> | <new
    /// name>`, `/rename guild <guild> | <new name>`. The new name meets the
    /// character rule and, for a nickname, is not another player's; the
    /// player — every member, for a guild — is told by the King's Chancellery.
    /// A cached session is renamed in place (a background writer takes the
    /// session's `User`), so the player's next tap cannot write the old name back.
    private func handleRename(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }
        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        func reply(_ key: String, _ values: [String: String] = [:]) async throws {
            try await bot.sendMessage(session: session, text: lingo.localize(key, locale: locale, interpolations: values),
                                      parseMode: .html)
        }

        var rest = ((update.message?.text ?? "").split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init) ?? "")
            .trimmingCharacters(in: .whitespaces)
        enum Kind { case nick, estate, guild }
        var kind = Kind.nick
        let lowered = rest.lowercased()
        if lowered.hasPrefix("estate ") {
            kind = .estate; rest = String(rest.dropFirst("estate ".count)).trimmingCharacters(in: .whitespaces)
        } else if lowered.hasPrefix("guild ") {
            kind = .guild; rest = String(rest.dropFirst("guild ".count)).trimmingCharacters(in: .whitespaces)
        }
        let halves = rest.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard halves.count == 2, !halves[0].isEmpty, !halves[1].isEmpty else { try await reply("rename.usage"); return }
        let target = halves[0]
        let newName = PlayerNameRules.normalized(halves[1])

        let length: ClosedRange<Int>
        switch kind {
        case .nick:   length = PlayerNameRules.nicknameLength
        case .estate: length = PlayerNameRules.estateNameLength
        case .guild:  length = GuildCatalog.nameMinLength...GuildCatalog.nameMaxLength
        }
        if PlayerNameRules.violation(of: newName, length: length) != nil {
            try await reply("rename.invalid", ["name": TelegramHTML.escaped(newName)])
            return
        }

        if kind == .guild {
            guard let guild = try await Guild.named(target, on: db) else {
                try await reply("rename.not_found", ["name": TelegramHTML.escaped(target)]); return
            }
            if let other = try await Guild.named(newName, on: db), other.id != guild.id {
                try await reply("rename.taken", ["name": TelegramHTML.escaped(newName)]); return
            }
            let old = guild.name
            guard old != newName else { try await reply("rename.unchanged"); return }
            guild.name = newName
            try await guild.save(on: db)
            appState?.logger.info("[RENAME] guild «\(old)» → «\(newName)» by \(fromId.id)")
            for member in try await guild.members(on: db) {
                let text = "✏️ " + lingo.localize("rename.notice.guild", locale: member.locale,
                                                  interpolations: ["name": TelegramHTML.escaped(newName)])
                _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(member.telegramId), text: text,
                                                                           parseMode: .html))
            }
            try await reply("rename.done", ["old": TelegramHTML.escaped(old), "new": TelegramHTML.escaped(newName)])
            return
        }

        let ids = try await NameService.holders(of: target, on: db)
        guard let id = ids.first, let row = try await User.find(id, on: db) else {
            try await reply("rename.not_found", ["name": TelegramHTML.escaped(target)]); return
        }
        if ids.count > 1 {
            try await reply("rename.ambiguous", ["name": TelegramHTML.escaped(target), "n": "\(ids.count)"]); return
        }
        let player = await sessionCache.peek(telegramId: row.telegramId) ?? row
        let old: String
        switch kind {
        case .nick:
            if try await NameService.isTaken(newName, except: player.id, on: db) {
                try await reply("rename.taken", ["name": TelegramHTML.escaped(newName)]); return
            }
            old = player.nickname ?? ""
        case .estate:
            old = player.estateName ?? ""
        case .guild:
            return
        }
        guard old != newName else { try await reply("rename.unchanged"); return }
        if kind == .nick {
            // The index is the judge (`AddNicknameKey`): a registration that took
            // the name a moment ago refuses this save. On any failed save the
            // player — the cached session itself — is put back exactly as it was,
            // or their next tap's save would rename them silently.
            let before = (nickname: player.nickname, key: player.nicknameKey)
            player.setNickname(newName)
            do {
                try await player.saveAndCache(in: db)
            } catch {
                player.nickname = before.nickname
                player.nicknameKey = before.key
                guard NameService.isTakenByIndex(error) else { throw error }
                try await reply("rename.taken", ["name": TelegramHTML.escaped(newName)]); return
            }
        } else {
            player.estateName = newName
            try await player.saveAndCache(in: db)
        }
        appState?.logger.info("[RENAME] \(kind == .nick ? "nick" : "estate") «\(old)» → «\(newName)» by \(fromId.id)")
        let key = kind == .nick ? "rename.notice.nick" : "rename.notice.estate"
        let notice = "✏️ " + lingo.localize(key, locale: player.locale, interpolations: ["name": TelegramHTML.escaped(newName)])
        _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(player.telegramId), text: notice, parseMode: .html))
        try await reply("rename.done", ["old": TelegramHTML.escaped(old), "new": TelegramHTML.escaped(newName)])
    }

    /// `/terms` — the purchase terms, from any screen, accepted or not.
    private func handleTerms(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }
        let session = try await User.cachedSession(for: fromId, db: db)
        try await bot.sendMessage(session: session, text: StarShopScreen.termsText(lingo: lingo, locale: session.locale),
                                  parseMode: .html)
    }

    /// `/paysupport` — the player's last payments with their numbers, and the
    /// contact «💛 Допомога грі» names (§2.9, §4.10). Read from the ledger by
    /// Telegram account, so it answers across a wipe.
    private func handlePaySupport(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard await accessControl.isAllowed(fromId.id, on: db) else { return }
        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let payments = try await StarShopService.recent(for: fromId.id, on: db)

        let format = DateFormatter()
        format.dateFormat = "dd.MM HH:mm"
        format.timeZone = TimeZone(identifier: GameDay.timeZoneID) ?? TimeZone(identifier: "UTC")!

        var lines = ["<b>\(lingo.localize("stars.support.title", locale: locale))</b>", ""]
        if payments.isEmpty {
            lines.append(lingo.localize("stars.support.none", locale: locale))
        } else {
            lines.append(lingo.localize("stars.support.recent", locale: locale))
            for payment in payments {
                var row = "• " + lingo.localize("stars.support.row", locale: locale, interpolations: [
                    "date": format.string(from: payment.createdAt),
                    "zlatnyks": "🟡 \(payment.zlatnyks)",
                    "stars": "⭐ \(payment.stars)",
                    "charge": "<code>\(TelegramHTML.escaped(payment.chargeId))</code>"])
                if payment.refundedAt != nil {
                    row += " — " + lingo.localize("stars.support.refunded", locale: locale)
                }
                lines.append(row)
            }
        }
        lines.append("")
        lines.append(lingo.localize("stars.support.contact", locale: locale,
                                    interpolations: ["contact": lingo.localize("support.contact", locale: locale)]))
        try await bot.sendMessage(session: session, text: lines.joined(separator: "\n"), parseMode: .html)
    }

    /// `/refund <номер платежу>` — developers only (§2.7, §4.9): the stars go
    /// back only while the purchase's zlatnyks are all still on the balance,
    /// and are taken with them.
    private func handleRefund(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }
        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let parts = (update.message?.text ?? "").components(separatedBy: " ").filter { !$0.isEmpty }
        guard parts.count == 2 else {
            try await bot.sendMessage(session: session, text: lingo.localize("stars.dev.refund.usage", locale: locale),
                                      parseMode: .html)
            return
        }
        let reply: String
        switch try await StarShopService.refund(chargeId: parts[1], bot: bot, on: db) {
        case .refunded(let telegramId, let stars, let zlatnyks):
            reply = "✅ " + lingo.localize("stars.dev.refund.done", locale: locale, interpolations: [
                "stars": "⭐ \(stars)", "zlatnyks": "🟡 \(zlatnyks)"])
            let playerLocale = await StarShopService.locale(of: telegramId, on: db)
            let notice = "↩️ " + lingo.localize("stars.refunded", locale: playerLocale, interpolations: [
                "stars": "⭐ \(stars)", "zlatnyks": "🟡 \(zlatnyks)"])
            _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(telegramId), text: notice, parseMode: .html))
        case .notFound:
            reply = "❌ " + lingo.localize("stars.dev.refund.not_found", locale: locale)
        case .alreadyRefunded:
            reply = "❌ " + lingo.localize("stars.dev.refund.already", locale: locale)
        case .spent(let balance, let zlatnyks):
            reply = "❌ " + lingo.localize("stars.dev.refund.spent", locale: locale, interpolations: [
                "balance": "🟡 \(balance)", "zlatnyks": "🟡 \(zlatnyks)"])
        case .telegramRefused(let reason):
            reply = "❌ " + lingo.localize("stars.dev.refund.telegram", locale: locale, interpolations: [
                "error": TelegramHTML.escaped(reason)])
        }
        try await bot.sendMessage(session: session, text: reply, parseMode: .html)
    }

    /// `/reconcile` — developers only: credits every payment Telegram holds that
    /// the ledger lacks (`StarShopService.reconcile`, which also runs at boot).
    /// What a failed credit's report sends the developer to, instead of a hand
    /// credit that would leave the ledger without the payment.
    private func handleReconcile(update: TGUpdate) async throws {
        guard let fromId = update.message?.from ?? update.editedMessage?.from else { return }
        guard developerUsers.contains(fromId.id) else { return }
        let session = try await User.cachedSession(for: fromId, db: db)
        let locale = session.locale
        let reply: String
        do {
            let credited = try await StarShopService.reconcile(bot: bot, db: db, lingo: lingo)
            reply = "✅ " + lingo.localize("stars.dev.reconcile.done", locale: locale, interpolations: ["count": "\(credited)"])
        } catch {
            reply = "❌ " + lingo.localize("stars.dev.reconcile.failed", locale: locale, interpolations: [
                "error": TelegramHTML.escaped("\(error)")])
        }
        try await bot.sendMessage(session: session, text: reply, parseMode: .html)
    }
}
