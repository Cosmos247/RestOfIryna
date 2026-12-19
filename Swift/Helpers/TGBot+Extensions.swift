//
//  TGBot+Extensions.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import Foundation
import Lingo
import SwiftTelegramBot

extension Context {
    var session: User {
        get { return   properties["session"]!  }
        set { properties["session"] = newValue }
    }
}

protocol TGControllerProtocol {
    var routerNames: [String] { get }
    func attachHandlers(to bot: TGBot, lingo: Lingo) async
    func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup?
}

public class TGControllerBase: @unchecked Sendable {
    public let routerName: String
    
    public init(routerName: String) {
        self.routerName = routerName
    }
    
    public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? { return nil }
    
    public func attachHandlers(to bot: SwiftTelegramBot.TGBot, lingo: Lingo) async { }
    
    public func unmatched(context: Context) async throws -> Bool {
        guard let message = context.update.message else { return false }
        let globalCommands = ["/help", "/terms", "/paysupport"]
        if let text = message.text {
            if text == "/settings", try await openSettings(context: context) { return false }
            if text == "/menu" || text == "/buttons" {
                try await restoreKeyboard(context: context)
                return false
            }
            return globalCommands.contains(text) == false
        } else {
            return true
        }
    }

    /// `/settings` typed on this screen: open Settings the way its ⚙️ button
    /// does — the menu AND the router. True when the command is answered here;
    /// false leaves it to the screen's own fallback.
    ///
    /// It was a global handler until 2026-12-06, beside the per-user chain: it
    /// sent the Settings keyboard and moved nobody, so on every screen but the
    /// menu and the walk the buttons under it reached the screen the player had
    /// been on (and on those two the menu came twice). A screen that cannot be
    /// left by a command overrides this — the fight, a live duel, the
    /// registration — and answers with itself, which also keeps its keyboard up.
    func openSettings(context: Context) async throws -> Bool {
        let settings = Controllers.settingsController
        try await settings.showSettingsMenu(context: context)
        context.session.routerName = settings.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }
    
    /// `/menu` (and its older name `/buttons`): give this screen's own reply
    /// keyboard back. Nothing else happens — a question left open keeps waiting
    /// for its answer.
    ///
    /// Both were global handlers until 2026-12-08, beside the per-user chain,
    /// and the screen got the same text: the trader's open «Скільки?» answered
    /// `/menu` with «не число», the menu drew itself twice, and the global half
    /// only knew the RESTING keyboard of a router — the arena's hub over a live
    /// duel, the forest fight's buttons over a training one. A screen whose
    /// keyboard depends on more than the session overrides this and redraws
    /// itself instead: the fight, the duel, the walk, the registration.
    func restoreKeyboard(context: Context) async throws {
        let session = context.session
        // On the road the nav keyboard carries Turn back where Explore normally
        // sits, and only a query knows. Two routers wear it mid-trip: the hub
        // and the bag (opening the bag flips routerName without touching what
        // is on screen).
        let wearsNavKeyboard = [Controllers.mainController.routerName,
                                Controllers.inventoryController.routerName]
        let markup: TGReplyMarkup?
        if wearsNavKeyboard.contains(routerName),
           try await TravelState.current(for: session, on: context.db) != nil {
            markup = Controllers.mainController.mainKeyboard(session: session, lingo: context.lingo, traveling: true)
        } else {
            markup = generateControllerKB(session: session, lingo: context.lingo)
        }
        guard let markup else { return }
        let restored = context.lingo.localize("keyboard.restored", locale: session.locale)
        try await context.bot.sendMessage(session: session, text: "⌨️ \(restored).", replyMarkup: markup)
    }

    /// An inline message whose button nothing acts on any more — the old
    /// game's, left in chat: delete it, and when Telegram refuses (a bot cannot
    /// delete a message over 48 h old) take its buttons away instead, which has
    /// no age limit, so it cannot be tapped again. Never throws: a throw out of
    /// a callback handler leaves the button spinning, which is what the plain
    /// `try await deleteMessage` did to every weeks-old button no router claims
    /// (the old-buttons read, 2026-12-06). The caller answers the tap.
    static func removeStaleButtons(message: TGMaybeInaccessibleMessage, chatId: TGChatId,
                                   bot: SwiftTelegramBot.TGBot) async {
        await removeStaleButtons(messageId: message.messageId, chatId: chatId, bot: bot)
    }

    static func removeStaleButtons(messageId: Int, chatId: TGChatId, bot: SwiftTelegramBot.TGBot) async {
        let deleted = (try? await bot.deleteMessage(params: TGDeleteMessageParams(
            chatId: chatId, messageId: messageId))) ?? false
        guard !deleted else { return }
        await stripButtons(messageId: messageId, chatId: chatId, bot: bot)
    }

    /// Take an inline message's buttons away and leave its text standing — no
    /// age limit, unlike a delete. Best effort, and never a throw: a throw out
    /// of a callback handler leaves the button spinning.
    static func stripButtons(messageId: Int, chatId: TGChatId, bot: SwiftTelegramBot.TGBot) async {
        _ = try? await bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: chatId, messageId: messageId, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
    }

    /// One open question at a time (2026-12-08): call it where a question that
    /// waits for typed text is asked — after its message went out, so a failed
    /// send leaves the old one standing, and BEFORE its own record is set.
    /// The older question leaves the chat, the carols' search by nick among
    /// them: it used to take the number typed for the trader as a nick.
    static func closeOpenQuestions(context: Context) async {
        let telegramId = context.session.telegramId
        var asked = await EphemeralChatState.shared.dropOpenQuestions(telegramId: telegramId)
        if let search = await CarolSearchPending.shared.take(telegramId) { asked.append(search.promptMessageId) }
        for messageId in asked {
            await removeStaleButtons(messageId: messageId, chatId: .chat(telegramId), bot: context.bot)
        }
    }

    /// «❌ Скасувати» under a question: the bubble that was TAPPED goes, and the
    /// bot stops waiting only when that is the question it waits on. Four of
    /// the five cancels used to delete whatever was pending instead — an older
    /// question's «Скасувати» took the newer one away and stayed itself — and
    /// the warehouse's forgot the newer question while leaving it on screen.
    static func cancelQuestion(messageId: Int, context: Context) async {
        let telegramId = context.session.telegramId
        await EphemeralChatState.shared.dropQuestion(telegramId: telegramId, askedIn: messageId)
        await removeStaleButtons(messageId: messageId, chatId: .chat(telegramId), bot: context.bot)
    }

    internal func processRouterForEachName(_ router: Router) async {
        // for routerName in routerNames {
        await store.set(router, forKey: routerName)
        // }
    }

    /// The reply keyboard that BELONGS to the player's current router.
    ///
    /// Every "you cannot do that from here" notice should carry it. A notice
    /// sent with no markup leaves whatever the last message put on screen, so
    /// a player whose keyboard has drifted — a background arrival, a tap read
    /// against a routerName that had already moved — is left tapping buttons
    /// for a place they are not in, with `/menu` the only way back. Answering
    /// the mis-tap with the right keyboard makes the refusal self-correcting.
    ///
    /// Nil when the router has no keyboard of its own (registration steps),
    /// which is the same "leave it alone" the callers had before.
    internal func currentKeyboard(for session: User, lingo: Lingo) -> TGReplyMarkup? {
        return Controllers.all
            .first { $0.routerName == session.routerName }?
            .generateControllerKB(session: session, lingo: lingo)
    }

    /// A bare number typed where no question is open.
    ///
    /// Every quantity in this game is asked AFTER a button — [🪙 Купити] on a
    /// trader card, [✏️ N] on a warehouse row, a vault row — so a number nobody
    /// asked for is the player answering one tap early. The fallback every
    /// `unmatched` ends in re-renders the controller's root (the estate and the
    /// bag, which render inline only, send the menu line instead), and for a number
    /// that threw away the screen the player was on: the server never knew
    /// which inline screen was open, so it could not redraw that one. A hint
    /// keeps it. Words still fall through to the re-render — stray text is
    /// usually a stale reply-keyboard tap, and the redraw is what repairs that
    /// keyboard; a number is never a button label.
    ///
    /// Call it AFTER the controller's own pending-prompt checks (an open prompt
    /// owns the number) and before the root fallback.
    internal func answerStrayNumber(context: Context) async -> Bool {
        guard let text = context.update.message?.text,
              Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) != nil else { return false }
        let hint = "🔢 " + context.lingo.localize("input.stray_number", locale: context.session.locale)
        await postStatusBanner(hint, context: context,
                               replyMarkup: currentKeyboard(for: context.session, lingo: context.lingo))
        return true
    }

    /// If a stale Exploration mode picker is still in chat, delete it.
    /// Called at the top of main-menu handlers so that tapping e.g. Profile
    /// while the picker is open cleanly removes the picker rather than
    /// leaving it as a ghost with live buttons.
    internal func dismissPendingPicker(context: Context) async {
        let telegramId = context.session.telegramId
        guard let messageId = await EphemeralChatState.shared.takePicker(telegramId: telegramId) else { return }
        let params = TGDeleteMessageParams(chatId: .chat(telegramId), messageId: messageId)
        _ = try? await context.bot.deleteMessage(params: params)
    }

    /// Emit a status banner (`✅ Crafted ...`, `❌ Not enough ...`, etc.) as
    /// a STANDALONE message under the current inline-keyboard screen, never
    /// inside its body. Replaces any prior banner from the same user — the
    /// previous banner is deleted before the new one is sent, so chat history
    /// only carries the latest status, not a growing log. Player-visible
    /// position is right above their text input field, where their attention
    /// already lives.
    ///
    /// Returns immediately on send failure (e.g. message permission revoked)
    /// — banners are advisory, not critical, so callers don't branch on the
    /// outcome.
    ///
    /// A banner that carries a REPLY keyboard is never deleted, so it is not
    /// remembered as the one to replace. Telegram drops the keyboard together
    /// with the message that brought it, so the next banner deleting it took
    /// the player's buttons away — after a training exit or the stray-number
    /// hint, the next harvest or craft left no keyboard at all (2026-10-20, a
    /// player's screenshot). An inline markup is part of the banner and goes
    /// with it.
    public func postStatusBanner(_ text: String, context: Context, replyMarkup: TGReplyMarkup? = nil) async {
        let telegramId = context.session.telegramId
        let chatId = TGChatId.chat(telegramId)

        if let prev = await EphemeralChatState.shared.takeLastStatusBanner(telegramId: telegramId) {
            let params = TGDeleteMessageParams(chatId: chatId, messageId: prev)
            _ = try? await context.bot.deleteMessage(params: params)
        }

        let params = TGSendMessageParams(
            chatId: chatId,
            text: widenedForButtons(text, replyMarkup),
            parseMode: .html,
            replyMarkup: replyMarkup
        )
        guard let sent = try? await context.bot.sendMessage(params: params) else { return }
        switch replyMarkup {
        case nil, .inlineKeyboardMarkup?: break
        default: return
        }
        await EphemeralChatState.shared.setLastStatusBanner(telegramId: telegramId, messageId: sent.messageId)
    }
}

extension TGMaybeInaccessibleMessage {
    public func getMessage() -> TGMessage? {
        switch self {
        case .message(let message):
            return message
        default:
            return nil
        }
    }
}

extension TGMessageOrigin {
    var isUserOrigin: Bool {
        if case .messageOriginUser = self { return true }
        return false
    }
    
    var isChatOrigin: Bool {
        if case .messageOriginChat = self { return true }
        return false
    }
    
    var originDate: Int? {
        switch self {
        case .messageOriginUser(let userModel): return userModel.date
        case .messageOriginChat(let chatModel): return chatModel.date
        default:                       return nil
        }
    }
}

extension TGMessage {
    public func extractCommand() -> String? {
        guard let text = text else { return nil }
        let components = text.components(separatedBy: "@")
        guard components.count == 2 else { return text }
        guard text.starts(with: "/") else { return text }
        guard let botName = components.last else { return text }
        return text.without(botName: botName)
    }
}

extension String {
    /// - Parameter botName: bot name to remove.
    /// - Returns: "/command@botName arguments" -> "/command arguments". Nil if bot name does not match `botName` parameter.
    public func without(botName: String) -> String? {
        let scanner = Scanner(string: self)
        scanner.caseSensitive = false
        scanner.charactersToBeSkipped = nil
        
        let whitespaceAndNewline = CharacterSet.whitespacesAndNewlines
        scanner.skipCharacters(from: whitespaceAndNewline)

        guard scanner.skipString("/") else {
            return self
        }
        
        let alphanumericCharacters = CharacterSet.alphanumerics
        guard scanner.skipCharacters(from: alphanumericCharacters) else {
            return self
        }

        let usernameSeparatorLocation = scanner.currentIndex

        let usernameSeparator = "@"
        guard scanner.skipString(usernameSeparator) else {
            return self
        }

        // A set of characters allowed in bot names
        let usernameCharacters = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyz" +
            "ABCDEFGHIJKLMNOPQRSTUVWXYZ" +
            "1234567890_")
        guard let username = scanner.scanCharacters(from: usernameCharacters) else {
            // Empty bot name. Treat as no bot name and process the comamnd.
            return self
        }
        
        guard username == botName else {
            // Another bot's message, skip it.
            return nil
        }
        
        let range = usernameSeparatorLocation...scanner.currentIndex
        let substring = String(self[range])
        return substring
    }

    public func hasPrefix(_ prefix: String, caseInsensitive: Bool) -> Bool {
        if caseInsensitive {
            return nil != self.range(of: prefix, options: [.caseInsensitive, .anchored])
        }
        return hasPrefix(prefix)
    }
    
    /// Converts a TSV‐encoded table returned by Unstructured’s `text` field
    /// into GitHub-flavoured Markdown (pipes and header rule).
    static func tableToMarkdown(tsv: String) -> String {
        // Each input row:  col1\tcol2\t…
        let rows: [String] = tsv
            .split(separator: "\n")
            .map { row in
                row.split(separator: "\t")
                    .map { cell in
                        // escape pipes so they don’t break the table
                        cell.replacingOccurrences(of: "|", with: "\\|")
                    }
                    .joined(separator: " | ")
            }

        guard !rows.isEmpty else { return "" }

        // Single-row table → treat as a one-row table without header
        if rows.count == 1 { return "| \(rows[0]) |" }

        // Build the header separator (---) matching the number of columns
        let header = rows[0]
        let colCount = header.filter { $0 == "|" }.count + 1
        let bar = Array(repeating: "---", count: colCount).joined(separator: " | ")

        var markdown = "| \(header) |\n| \(bar) |"
        for dataRow in rows.dropFirst() {
            markdown += "\n| \(dataRow) |"
        }
        return markdown
    }
}
