//
//  StarShopScreen.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 04.12.2026.
//
//  «⚙️ Налаштування → 💛 Допомога грі»: zlatnyks for Telegram Stars
//  (`spec-stars.md`, signed off 2026-12-04). The screen is the balance, one
//  button per pack and the owner's donation contact; a pack opens a Telegram
//  invoice, and the player's first one is preceded by the terms and «✅
//  Погоджуюсь» (§2.8). Paying is Telegram's screen; what happens after it is
//  `StarShopService`.
//
//  Every button carries the pack and the price it showed (`StarPackOffer`), so
//  a `/reload` that moved either since the screen was drawn redraws the screen
//  instead of selling at a price nobody saw; «✅ Погоджуюсь» also carries the
//  terms' version it showed.
//
//  The buttons are claimed in `MainController.onCallbackQuery`, the catch-all
//  every controller hands its unknown callbacks to — the player may have left
//  ⚙️ Налаштування before tapping. `SettingsController` forwards them before its
//  own default, which deletes the message.
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

enum StarShopScreen {

    static let callbackPrefix = "stars:"

    // MARK: - The screen

    /// The shop: the balance read fresh, the packs, the invite-a-friend block
    /// (`ReferralScreen`, 2026-12-05) while that programme is open, the
    /// contact. With neither stars nor invitations, only the contact — what the
    /// screen was before them.
    static func render(balance: Int, referral: ReferralService.View?, session: User, lingo: Lingo)
        -> (text: String, markup: TGInlineKeyboardMarkup?) {
        let locale = session.locale
        let contact = lingo.localize("settings.support.text", locale: locale,
                                     interpolations: ["contact": lingo.localize("support.contact", locale: locale)])
        let shop = TreasuryCatalog.stars
        guard shop != nil || referral != nil else { return (contact, nil) }
        var text = "<b>\(lingo.localize("commands.support", locale: locale))</b>\n\n"
            + "🟡 " + lingo.localize("treasury.balance", locale: locale, interpolations: ["balance": "\(balance)"]) + "\n\n"
        if shop != nil { text += lingo.localize("stars.shop.lore", locale: locale) + "\n\n" }
        if let referral { text += ReferralScreen.block(referral, lingo: lingo, locale: locale) + "\n\n" }
        text += contact

        var rows: [[TGInlineKeyboardButton]] = []
        if let referral, !referral.pending.isEmpty {
            rows.append([ReferralScreen.claimButton(referral.pending, origin: .screen, lingo: lingo, locale: locale)])
        }
        if let shop {
            rows += shop.packs.map { pack -> [TGInlineKeyboardButton] in
                let offer = StarPackOffer(zlatnyks: pack, stars: shop.stars(for: pack))
                return [TGInlineKeyboardButton(text: "🟡 \(offer.zlatnyks) · ⭐ \(offer.stars)",
                                               callbackData: callbackPrefix + "pack:" + offer.callbackTail)]
            }
        }
        if let link = referral?.link, let share = ReferralScreen.shareButton(link: link, lingo: lingo, locale: locale) {
            rows.append([share])
        }
        return (text, rows.isEmpty ? nil : TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// The programme's block for `session`, or nil — closed, or a failed read,
    /// which costs the block and never the shop.
    static func referralView(for session: User, context: Context) async -> ReferralService.View? {
        do {
            return try await ReferralService.view(for: session.telegramId, on: context.db)
        } catch {
            appState?.logger.error("[REFERRAL] the screen's block failed for \(session.telegramId): \(error)")
            return nil
        }
    }

    /// The terms, as `/terms` prints them and as the first purchase asks.
    static func termsText(lingo: Lingo, locale: String) -> String {
        "<b>\(lingo.localize("stars.terms.title", locale: locale))</b>\n\n" + lingo.localize("stars.terms.body", locale: locale)
    }

    /// «⚙️ Налаштування → 💛 Допомога грі» — a new message under the settings
    /// menu, whose reply keyboard stays where it is.
    static func send(context: Context) async throws {
        let balance = try await ZlatnykService.balance(of: context.session.requireID(), on: context.db)
        let referral = await referralView(for: context.session, context: context)
        let (text, markup) = render(balance: balance, referral: referral, session: context.session, lingo: context.lingo)
        if let markup {
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html,
                                              replyMarkup: .inlineKeyboardMarkup(markup))
        } else {
            try await context.bot.sendMessage(session: context.session, text: text, parseMode: .html,
                                              replyMarkup: Controllers.settingsController.generateControllerKB(
                                                session: context.session, lingo: context.lingo))
        }
    }

    // MARK: - The buttons

    static func onCallback(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                           context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let tail = data.dropFirst(callbackPrefix.count)

        // `pack:<z>:<s>` — a pack tapped: the terms first if they are not
        // accepted, else the invoice.
        if tail.hasPrefix("pack:"), let offer = StarPackOffer(callbackTail: tail.dropFirst("pack:".count)) {
            guard let shop = TreasuryCatalog.stars, shop.sells(zlatnyks: offer.zlatnyks, forStars: offer.stars) else {
                try await packGone(query: query, message: message, context: context)
                return
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            guard (context.session.starsTermsVersion ?? 0) >= shop.termsVersion else {
                let accept = TGInlineKeyboardButton(
                    text: lingo.localize("stars.terms.accept", locale: locale),
                    callbackData: callbackPrefix + "terms:\(shop.termsVersion):" + offer.callbackTail)
                let back = TGInlineKeyboardButton(text: lingo.localize("commands.cancel", locale: locale),
                                                  callbackData: callbackPrefix + "back")
                _ = await editScreen(message, text: termsText(lingo: lingo, locale: locale),
                                     replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [[accept], [back]]),
                                     bot: context.bot)
                return
            }
            await sendInvoice(offer, context: context)
            return
        }

        // `terms:<version>:<z>:<s>` — «✅ Погоджуюсь». The version it showed
        // must still be the one in force; the screen goes back to the shop and
        // the invoice follows under it.
        if tail.hasPrefix("terms:") {
            let parts = tail.dropFirst("terms:".count).split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let version = Int(parts[0]), let offer = StarPackOffer(callbackTail: parts[1]),
                  let shop = TreasuryCatalog.stars, version == shop.termsVersion else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await redraw(message: message, context: context)
                return
            }
            guard shop.sells(zlatnyks: offer.zlatnyks, forStars: offer.stars) else {
                try await packGone(query: query, message: message, context: context)
                return
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            context.session.starsTermsVersion = version
            try await context.session.saveAndCache(in: context.db)
            try await redraw(message: message, context: context)
            await sendInvoice(offer, context: context)
            return
        }

        // `back`, and anything this build no longer knows: the shop again.
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await redraw(message: message, context: context)
    }

    /// The pack or its price moved since the button was drawn: say so, and
    /// show what is on sale now.
    private static func packGone(query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let toast = context.lingo.localize("stars.toast.pack_gone", locale: context.session.locale)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast))
        try await redraw(message: message, context: context)
    }

    static func redraw(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let balance = try await ZlatnykService.balance(of: context.session.requireID(), on: context.db)
        let referral = await referralView(for: context.session, context: context)
        let (text, markup) = render(balance: balance, referral: referral, session: context.session, lingo: context.lingo)
        _ = await editScreen(message, text: text, replyMarkup: markup, bot: context.bot)
    }

    // MARK: - The invoice

    /// Telegram's invoice for one pack (`spec-stars.md` §4.4): `XTR`, an empty
    /// provider token, one price, and a start parameter so a forwarded copy
    /// links to the bot instead of carrying a Pay button for someone else.
    static func sendInvoice(_ offer: StarPackOffer, context: Context) async {
        let lingo = context.lingo
        let locale = context.session.locale
        let title = "\(offer.zlatnyks) " + lingo.localize("unit.zlatnyk", count: offer.zlatnyks, locale: locale)
        let params = TGSendInvoiceParams(
            chatId: .chat(context.session.telegramId),
            title: title,
            description: lingo.localize("stars.invoice.description", locale: locale),
            payload: offer.payload,
            providerToken: "",
            currency: "XTR",
            prices: [TGLabeledPrice(label: title, amount: offer.stars)],
            startParameter: "zlatnyks")
        do {
            _ = try await context.bot.sendInvoice(params: params)
        } catch {
            appState?.logger.error("[STARS] sendInvoice failed for \(context.session.telegramId) \(offer.payload): \(error)")
            _ = try? await context.bot.sendMessage(session: context.session,
                                                   text: "❌ " + lingo.localize("stars.invoice.failed", locale: locale),
                                                   parseMode: .html)
        }
    }
}
