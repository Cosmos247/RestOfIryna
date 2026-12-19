//
//  ReferralScreen.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 05.12.2026.
//
//  The invite-a-friend programme on «⚙️ → 👥 Запросити друзів»
//  (`spec-referrals.md` §4.6, §5): the link, the friends who came and the
//  milestones they reached, the «🎁 Забрати» that heads the keyboard while
//  anything is owed, and «📤 Поділитися». A screen of its own since
//  2026-12-15 (the owner); from 2026-12-05 it was a block under the zlatnyks
//  on «💛 Допомога грі», which is «💛 Донат» now and sells only.
//
//  `ref:claim:s` is the screen's claim and `ref:claim:n` a milestone notice's;
//  both pay everything owed. Claimed in `MainController.onCallbackQuery`, as
//  the shop's `stars:` are, so a tap from any screen reaches it. An old shop
//  message's `ref:claim:s` redraws as this screen — the button was its.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

enum ReferralScreen {

    static let callbackPrefix = "ref:"

    enum Origin: String { case screen = "s", notice = "n" }

    // MARK: - The screen

    /// «⚙️ Налаштування → 👥 Запросити друзів»: the block, then «🎁 Забрати»
    /// while anything is owed and «📤 Поділитися» while the link can count.
    /// With nothing to show — the programme closed or the door shut, and no
    /// friend and no reward — one line says so (`ReferralService.view` is nil).
    static func render(_ view: ReferralService.View?, lingo: Lingo, locale: String)
        -> (text: String, markup: TGInlineKeyboardMarkup?) {
        guard let view else {
            return ("👥 " + lingo.localize("referral.screen.closed", locale: locale), nil)
        }
        var rows: [[TGInlineKeyboardButton]] = []
        // Every friend, twenty a page (2026-12-20, a player's ask): the arrows
        // under the list name the neighbouring page's range, as the guide's do.
        let pages = FriendPaging.pageCount(friends: view.count)
        if pages > 1 {
            var pager: [TGInlineKeyboardButton] = []
            if view.page > 1 {
                pager.append(TGInlineKeyboardButton(
                    text: "◀️ " + FriendPaging.range(ofPage: view.page - 1, friends: view.count),
                    callbackData: callbackPrefix + "page:\(view.page - 1)"))
            }
            if view.page < pages {
                pager.append(TGInlineKeyboardButton(
                    text: FriendPaging.range(ofPage: view.page + 1, friends: view.count) + " ▶️",
                    callbackData: callbackPrefix + "page:\(view.page + 1)"))
            }
            rows.append(pager)
        }
        if !view.pending.isEmpty {
            rows.append([claimButton(view.pending, origin: .screen, lingo: lingo, locale: locale)])
        }
        if let link = view.link, let share = shareButton(link: link, lingo: lingo, locale: locale) {
            rows.append([share])
        }
        return (block(view, lingo: lingo, locale: locale), rows.isEmpty ? nil : TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// A new message under the settings menu; with no inline button to carry,
    /// it brings the settings keyboard back, as the shop's does.
    static func send(context: Context) async throws {
        let view = try await ReferralService.view(for: context.session.telegramId, on: context.db)
        let (text, markup) = render(view, lingo: context.lingo, locale: context.session.locale)
        if let markup {
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html,
                                              replyMarkup: .inlineKeyboardMarkup(markup))
        } else {
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html,
                                              replyMarkup: Controllers.settingsController.generateControllerKB(
                                                session: context.session, lingo: context.lingo))
        }
    }

    /// The screen again in its own message — after a claim (the first page),
    /// or on an arrow's page.
    static func redraw(message: TGMaybeInaccessibleMessage, page: Int = 1, context: Context) async throws {
        let view = try await ReferralService.view(for: context.session.telegramId, page: page, on: context.db)
        let (text, markup) = render(view, lingo: context.lingo, locale: context.session.locale)
        _ = await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
    }

    // MARK: - The block

    /// The screen's lines; the tally alone while the programme is closed.
    static func block(_ view: ReferralService.View, lingo: Lingo, locale: String) -> String {
        let levels = (ReferralService.programme?.milestones ?? []).map { "\($0.level)" }
        let joined = levels.count > 1
            ? levels.dropLast().joined(separator: ", ") + " " + lingo.localize("referral.and", locale: locale) + " " + levels.last!
            : levels.first ?? ""
        var lines: [String] = []
        // The invitation itself only while it can count (`view.link`); a
        // closed programme or a shut door leaves the tally and the claim.
        if let link = view.link {
            if !levels.isEmpty {
                lines.append("👥 " + lingo.localize("referral.screen.intro", locale: locale, interpolations: ["levels": joined]))
                lines.append("")
            }
            lines.append(lingo.localize("referral.screen.link", locale: locale))
            lines.append(TelegramHTML.escaped(link))
            lines.append("")
        }
        if view.count == 0 {
            lines.append(lingo.localize("referral.screen.none", locale: locale))
        } else {
            lines.append(lingo.localize("referral.screen.count", locale: locale, interpolations: ["count": "\(view.count)"]))
            for friend in view.friends {
                let name = friend.nick.map(TelegramHTML.escaped) ?? lingo.localize("referral.screen.registering", locale: locale)
                var row = "• " + lingo.localize("referral.screen.friend", locale: locale, interpolations: [
                    "nick": name, "level": "\(friend.level)"])
                for level in friend.reached { row += " ✅ \(level)" }
                lines.append(row)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// «🎁 Забрати: 🪙 200 · 🍗 ×4».
    static func claimButton(_ pending: ReferralService.Pending, origin: Origin, lingo: Lingo, locale: String)
        -> TGInlineKeyboardButton {
        var parts: [String] = []
        if pending.silver > 0 { parts.append("🪙 \(pending.silver)") }
        for item in pending.items {
            let icon = ItemCatalog.find(item.itemId)?.icon ?? "📦"
            parts.append("\(icon) ×\(item.count)")
        }
        let text = "🎁 " + lingo.localize("referral.button.claim", locale: locale) + ": " + parts.joined(separator: " · ")
        return TGInlineKeyboardButton(text: text, callbackData: callbackPrefix + "claim:" + origin.rawValue)
    }

    /// «📤 Поділитися»: Telegram's own share sheet with the link and the line.
    static func shareButton(link: String, lingo: Lingo, locale: String) -> TGInlineKeyboardButton? {
        guard var components = URLComponents(string: "https://t.me/share/url") else { return nil }
        components.queryItems = [URLQueryItem(name: "url", value: link),
                                 URLQueryItem(name: "text", value: lingo.localize("referral.share.text", locale: locale))]
        // `URLComponents` leaves a `+` inside a value as it is, and the share
        // sheet would read it as a space.
        let query = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedQuery = query
        guard let url = components.url?.absoluteString else { return nil }
        return TGInlineKeyboardButton(text: "📤 " + lingo.localize("referral.button.share", locale: locale), url: url)
    }

    // MARK: - The claim

    static func onCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                           context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let origin = Origin(rawValue: String(data.dropFirst((callbackPrefix + "claim:").count))) ?? .screen
        func answer(_ alert: String? = nil) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: alert, showAlert: alert != nil))
        }
        // A notice's words stay; only its button goes.
        func settle() async throws {
            switch origin {
            case .notice:
                _ = try? await context.bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                    chatId: .chat(message.chat.id), messageId: message.messageId,
                    replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
            case .screen:
                try await redraw(message: message, context: context)
            }
        }
        // An arrow under the list: that page of friends, over the same message.
        if data.hasPrefix(callbackPrefix + "page:") {
            await answer()
            let page = Int(data.dropFirst((callbackPrefix + "page:").count)) ?? 1
            try await redraw(message: message, page: page, context: context)
            return
        }
        guard data.hasPrefix(callbackPrefix + "claim:") else {
            await answer()
            if origin == .screen { try await redraw(message: message, context: context) }
            return
        }
        do {
            if let run = try await InventoryController.passiveRun(holding: context.session, on: context.db) {
                await answer(InventoryController.passiveLockAlert(run, context: context))
                return
            }
            let receipt = try await ReferralService.claim(context.session, on: context.db)
            await answer()
            // The receipt first: the reward is paid, and a redraw that fails
            // must not swallow the only word of it.
            var banner = "🎁 " + receiptText(receipt.paid, lingo: lingo, locale: locale)
            if receipt.left > 0 { banner += "\n" + lingo.localize("referral.receipt.rest", locale: locale) }
            await Controllers.mainController.postStatusBanner(banner, context: context)
            // A notice keeps its button while something is still owed; the
            // screen is always redrawn to show what is left.
            if receipt.left == 0 || origin == .screen {
                try? await settle()
            }
        } catch ReferralService.Refusal.nothingOwed {
            await answer("🎁 " + lingo.localize("referral.alert.nothing", locale: locale))
            try? await settle()
        } catch ReferralService.Refusal.inForest {
            await answer("🌲 " + lingo.localize("referral.alert.forest", locale: locale))
        } catch ReferralService.Refusal.bagFull(let need, let free) {
            await answer(bagFullAlert(need: need, free: free, lingo: lingo, locale: locale))
        } catch InventoryError.inventoryFull {
            // The bag filled between the check and the write; nothing was paid.
            let used = (try? await InventoryEntry.slotsUsed(for: context.session, on: context.db)) ?? 0
            let cap = InventoryEntry.slotCap(for: context.session)
            let need = (try? await ReferralService.pending(for: context.session.telegramId, on: context.db))?.units ?? 0
            await answer(bagFullAlert(need: need, free: Swift.max(0, cap - used), lingo: lingo, locale: locale))
        } catch {
            await answer()
            throw error
        }
    }

    private static func bagFullAlert(need: Int, free: Int, lingo: Lingo, locale: String) -> String {
        "🎒 " + lingo.localize("referral.alert.bag_full", locale: locale,
                              interpolations: ["need": "\(need)", "free": "\(free)"])
    }

    /// «Отримано: 🪙 200 · 🍗 Смажене мʼясо ×4».
    static func receiptText(_ paid: ReferralService.Pending, lingo: Lingo, locale: String) -> String {
        var parts: [String] = []
        if paid.silver > 0 { parts.append("🪙 \(paid.silver)") }
        for item in paid.items {
            guard let dto = ItemCatalog.find(item.itemId) else { continue }
            let name = lingo.localize(dto.nameKey, locale: locale)
            parts.append((dto.icon.map { "\($0) " } ?? "") + "\(name) ×\(item.count)")
        }
        return lingo.localize("referral.receipt", locale: locale, interpolations: ["items": parts.joined(separator: " · ")])
    }
}
