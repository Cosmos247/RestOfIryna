//
//  TGDispatcher.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//

import Foundation
import Logging
import Fluent
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Main Unified Dispatcher

final class TGDispatcher: TGDefaultDispatcher, @unchecked Sendable {

    private let db: any Database
    let lingo: Lingo

    init(bot: TGBot, appState: AppState) {
        self.db = appState.db
        self.lingo = appState.lingo
        super.init(bot: bot, logger: appState.logger)
    }

    override func handle() async {
        // Register global commands controller
        let globalCommands = GlobalCommandsController(
            bot: bot,
            db: db,
            lingo: lingo
        )
        await globalCommands.registerHandlers(dispatcher: self)

        // Telegram's «do you accept this payment?» (2026-12-04, `spec-stars.md`
        // §4.5). It carries no message and no callback, so the catch-all below
        // returns on it — and an unanswered one fails the payment after 10 s.
        await addPreCheckoutHandler()

        // Register catch-all router handler
        await addRouterHandler()
    }

    // MARK: - Payments

    private func addPreCheckoutHandler() async {
        await add(TGBaseHandler({ [weak self] update in
            guard let self, let query = update.preCheckoutQuery else { return }
            await StarShopService.answerPreCheckout(query, bot: self.bot, db: self.db, lingo: self.lingo)
        }))
    }

    // MARK: - Router Handler (Lowest Priority - Catch-all)

    private func addRouterHandler() async {
        await add(TGBaseHandler({ [weak self] update in
            guard let self = self else { return }

            // A paid invoice (2026-12-04, `spec-stars.md` §4.6) — ahead of the
            // gate and of routing: the stars are already taken, and the screen
            // the player stands on would read the receipt as a stray message.
            // The player is the private chat itself: a service message may
            // carry no `from`, or the bot's own.
            if let message = update.message, message.successfulPayment != nil || message.refundedPayment != nil {
                let payer = message.from.flatMap { $0.isBot ? nil : $0 }
                    ?? TGUser(id: message.chat.id, isBot: false, firstName: message.chat.firstName ?? "?",
                              username: message.chat.username)
                if let payment = message.successfulPayment {
                    await StarShopService.receive(payment, from: payer, bot: self.bot, db: self.db, lingo: self.lingo)
                } else if let refund = message.refundedPayment {
                    await StarShopService.noteRefunded(refund, from: payer, db: self.db, lingo: self.lingo)
                }
                return
            }

            let unsafeMessage = update.editedMessage?.from ?? update.message?.from
            guard let entity = unsafeMessage ?? update.callbackQuery?.from else { return }

            // Check authorization. Someone who is not on the list gets exactly
            // one way in: a `/start` carrying a live invite token. Everything
            // else — a bare `/start`, a stale link, any other message — stops
            // here, before a `User` row is created, so a stranger tapping the
            // bot leaves nothing behind in the database.
            //
            // Unless the door is open (`ROI_OPEN_ACCESS`): then any message
            // puts them on the list and walks them on into registration.
            if !(await accessControl.isAllowed(entity.id, on: self.db)) {
                // A moved game keeps its door shut (`ROI_MOVED_TO`, the review of
                // 2026-12-06): an open door left in the old bot's `.env` would walk
                // every old player into the test game instead of pointing them on.
                if appState.openAccess && appState.movedTo == nil {
                    await self.admitThroughOpenDoor(entity, update: update)
                } else {
                    guard await self.redeemInvite(update: update, entity: entity) else { return }
                }
            }

            // Get user session with caching
            let session = try await User.cachedSession(for: entity, db: self.db)

            // A developer's `/news` is answered here, ahead of routing, so the
            // screen they stand on never reads the news as a stray message
            // (2026-11-04, `NewsBroadcast`).
            if await NewsBroadcast.intercept(update: update, from: entity, session: session,
                                             bot: self.bot, db: self.db, lingo: self.lingo) { return }

            // Route to appropriate controller
            let props: [String: Int64] = ["session": session.telegramId]
            let key = session.routerName

            try await store.process(
                key: key,
                update: update,
                properties: props,
                db: self.db,
                lingo: self.lingo
            )
        }))
    }

    // MARK: - Open Door

    /// Put an unlisted account on the list because the door is open.
    ///
    /// The row is written even though the door would let them in anyway: it
    /// is what keeps a player in once `ROI_OPEN_ACCESS` is taken away again,
    /// and it is the record of who came in through the public test.
    ///
    /// Says nothing to the player — the update goes on into routing and the
    /// registration screen is the greeting; «Запрошення прийнято» would answer
    /// an invitation nobody sent. A failed write is logged and the player is
    /// let through regardless: the door is open, and their next message,
    /// still a cache miss, tries the write again.
    private func admitThroughOpenDoor(_ entity: TGUser, update: TGUpdate) async {
        do {
            let added = try await accessControl.grant(entity.id,
                                                      username: entity.username,
                                                      source: .open,
                                                      on: self.db)
            guard added else { return }
            // A brand-new account: if it came by a friend's link, the
            // invitation is recorded now and never later (2026-12-05,
            // `spec-referrals.md` §4.3).
            await ReferralService.record(referred: entity.id, payload: Self.invitePayload(in: update), on: self.db)
            log.info("[ACCESS] admitted \(entity.id) (@\(entity.username ?? "no username")) through the open door")
            await notifyOwner("""
                [ACCESS] \(entity.id) (@\(entity.username ?? "no username")) \
                entered through the open door.
                """)
        } catch {
            log.error("[ACCESS] open door failed to record \(entity.id): \(error)")
        }
    }

    // MARK: - Invite Redemption

    /// Try to admit an unlisted account on the strength of a `/start` payload.
    ///
    /// - Returns: `true` when the account is now allowed and the update should
    ///   continue into normal routing (which lands them in registration),
    ///   `false` when it was refused and already told why.
    private func redeemInvite(update: TGUpdate, entity: TGUser) async -> Bool {
        let locale = Self.locale(for: entity)

        guard let payload = Self.invitePayload(in: update) else {
            if await pointToNewBot(entity, locale: locale, update: update) { return false }
            await refuse(entity, locale: locale, key: "access.invite.required",
                         icon: "\u{26D4}", reason: "no start payload")
            return false
        }

        switch InviteToken.verify(payload, secret: appState.inviteSecret) {
        case .valid(let issuedAt):
            do {
                let added = try await accessControl.grant(entity.id,
                                                          username: entity.username,
                                                          source: .invite,
                                                          on: self.db)
                let age = Int(Date().timeIntervalSince(issuedAt).rounded())
                log.info("""
                    [ACCESS] granted \(entity.id) (@\(entity.username ?? "no username")) \
                    via invite \(age)s old\(added ? "" : " — already on the list")
                    """)
                await send("\u{2705} " + lingo.localize("access.invite.granted", locale: locale),
                           to: entity.id)
                await notifyOwner("""
                    [ACCESS] \(entity.id) (@\(entity.username ?? "no username")) \
                    redeemed an invite and may now register.
                    """)
                return true
            } catch {
                log.error("[ACCESS] failed to grant \(entity.id): \(error)")
                await send("\u{274C} " + lingo.localize("access.invite.failed", locale: locale),
                           to: entity.id)
                return false
            }

        case .expired(let age):
            if await pointToNewBot(entity, locale: locale, update: update) { return false }
            await refuse(entity, locale: locale, key: "access.invite.expired",
                         icon: "\u{23F3}", reason: "invite \(Int(age.rounded()))s old")
            return false

        case .invalid:
            if await pointToNewBot(entity, locale: locale, update: update) { return false }
            await refuse(entity, locale: locale, key: "access.invite.required",
                         icon: "\u{26D4}", reason: "invite did not verify")
            return false
        }
    }

    /// The game has moved (`ROI_MOVED_TO`, 2026-12-06): an account the door
    /// would refuse — no invite, or an old one that no longer verifies — is
    /// shown the way to the new bot instead. Logged, not sent to the owner:
    /// after a move it is every old player's tap. An old button's tap is
    /// answered too, or it spins. `false` when the game has not moved.
    private func pointToNewBot(_ entity: TGUser, locale: String, update: TGUpdate) async -> Bool {
        guard let moved = appState.movedTo else { return false }
        log.info("[ACCESS] \(entity.id) pointed to @\(moved) (the game moved)")
        let body = lingo.localize("access.moved", locale: locale, interpolations: ["bot": moved])
        await send("🚚 " + body, to: entity.id)
        if let query = update.callbackQuery {
            _ = try? await bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        }
        return true
    }

    /// Turn someone away: tell them, log it, and tell the owner.
    ///
    /// `icon` is prepended in Swift rather than written into the template,
    /// because both refusal strings interpolate `%{id}` and Lingo drops every
    /// placeholder that follows a multi-UTF-16 character in the template (see
    /// `.memory/localization.md`).
    private func refuse(_ entity: TGUser, locale: String, key: String, icon: String, reason: String) async {
        let concern = """
            [D20] Unauthorized user tried to access: \(entity.id), \
            @\(entity.username ?? "\"No Username\"") — \(reason).
            """
        log.warning("\(concern)")
        let body = lingo.localize(key, locale: locale, interpolations: [
            "id": entity.id,
            "validity": Countdown.format(Int(InviteToken.validity.rounded()), lingo: lingo, locale: locale),
        ])
        await send("\(icon) \(body)", to: entity.id)
        await notifyOwner(concern)
    }

    private func send(_ text: String, to telegramId: Int64) async {
        let params = TGSendMessageParams(chatId: .chat(telegramId), text: text, parseMode: .html)
        _ = try? await bot.sendMessage(params: params)
    }

    private func notifyOwner(_ text: String) async {
        let params = TGSendMessageParams(chatId: .chat(mitya), text: text, disableNotification: true)
        _ = try? await bot.sendMessage(params: params)
    }

    // MARK: - Update parsing

    /// An invite token offered by this update — either as the payload of a
    /// `/start` deep link, or pasted into the chat on its own.
    ///
    /// **The pasted form is not a convenience.** A deep link only delivers its
    /// payload when the client actually sends `/start <token>`, and it does not
    /// always: a player who already has the chat open, or who simply types to
    /// the bot instead of tapping the link, arrives with no payload at all —
    /// observed live on 2026-09-08 as `no start payload`, with the invite
    /// unredeemable and the player stuck. The token is 16 letters precisely so
    /// it can survive being copied, forwarded and pasted by hand, so the gate
    /// accepts it that way too.
    ///
    /// Read straight off the raw text rather than through `Router`, because the
    /// router only runs for accounts that are already allowed — this is the
    /// check standing in front of it. Case is preserved deliberately: the
    /// command is matched case-insensitively, the token never is.
    static func invitePayload(in update: TGUpdate) -> String? {
        let raw = update.message?.text ?? update.editedMessage?.text
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        let parts = text.split(separator: " ", omittingEmptySubsequences: true)
        guard let command = parts.first?.lowercased() else { return nil }

        if command == "/start" || command.hasPrefix("/start@") {
            return parts.count >= 2 ? String(parts[1]) : nil
        }

        // A bare paste: one word, exactly a token's length. `verify` rejects
        // anything outside the alphabet or failing the tag, so this cannot
        // admit an accident — it only decides what is worth checking.
        guard parts.count == 1, text.count == InviteToken.tokenLength else { return nil }
        return text
    }

    /// Best guess at what language to refuse someone in. They have no `User`
    /// row yet — creating one for an account we are about to turn away is
    /// exactly what the gate is there to prevent — so the only signal is the
    /// client language Telegram reports.
    static func locale(for entity: TGUser) -> String {
        let code = entity.languageCode?.lowercased() ?? ""
        if code.hasPrefix("uk") || code.hasPrefix("ru") { return SupportedLocale.ua.rawValue }
        return SupportedLocale.en.rawValue
    }
}
