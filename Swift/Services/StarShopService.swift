//
//  StarShopService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 04.12.2026.
//
//  Zlatnyks bought for Telegram Stars (`spec-stars.md`, signed off 2026-12-04).
//  Every write to the money lives here: the pre-checkout's one read, the credit
//  of a payment, the developer's refund, and the balance a wipe carries to the
//  account's next registration.
//
//  **Keyed by Telegram account, never by the player row.** The ledger
//  (`star_payments`) and the carry-over (`zlatnyk_carryover`) outlive a wipe,
//  which deletes `users`; a payment made while no row stands lands in the
//  carry-over instead of nowhere.
//
//  **The balance is `users.zlatnyks`, never a `User` field** (`ZlatnykService`'s
//  header): every statement here moves it by a delta in SQL, and a credit moves
//  `zlatnyks_announced` with it, because the receipt IS the announcement — the
//  watchman would otherwise say «Вам нараховано» a second time. The
//  carry-over's claim moves the balance ALONE, so the watchman announces it.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SQLKit
import SwiftTelegramBot

enum StarShopService {

    // MARK: - Before the payment

    /// Why a pre-checkout is refused — Telegram shows the player the reason.
    enum Refusal: Equatable {
        /// The invoice names a pack or a price not on sale now.
        case packGone
        /// No player row past registration to credit.
        case notRegistered
        /// The current terms are not accepted.
        case termsNotAccepted
        /// The read itself failed: refused rather than taking stars it may not
        /// be able to credit.
        case unavailable
    }

    /// The pre-checkout's one read (`spec-stars.md` §4.5) — answered within
    /// Telegram's 10 seconds, or the payment is cancelled.
    static func refusal(for offer: StarPackOffer?, currency: String, totalAmount: Int,
                        payerId: Int64, on db: any Database) async -> (Refusal?, locale: String) {
        guard let sql = db as? any SQLDatabase else { return (.unavailable, "uk") }
        let row: (any SQLRow)?
        do {
            row = try await sql.raw("""
                SELECT router_name, locale, stars_terms_version FROM users WHERE telegram_id = \(bind: payerId)
                """).first()
        } catch {
            return (.unavailable, "uk")
        }
        let locale = (try? row?.decode(column: "locale", as: String.self)) ?? "uk"
        guard let shop = TreasuryCatalog.stars, let offer, currency == "XTR", totalAmount == offer.stars,
              shop.sells(zlatnyks: offer.zlatnyks, forStars: offer.stars) else { return (.packGone, locale) }
        guard let row, (try? row.decode(column: "router_name", as: String.self)) != Controllers.registration.routerName
        else { return (.notRegistered, locale) }
        let accepted = (try? row.decode(column: "stars_terms_version", as: Int?.self)) ?? nil
        guard let accepted, accepted >= shop.termsVersion else { return (.termsNotAccepted, locale) }
        return (nil, locale)
    }

    /// Answers Telegram's `pre_checkout_query`. Never throws: an unanswered
    /// query is a payment that hangs for 10 seconds and fails.
    static func answerPreCheckout(_ query: TGPreCheckoutQuery, bot: TGBot, db: any Database, lingo: Lingo) async {
        let offer = StarPackOffer(payload: query.invoicePayload)
        let (refusal, locale) = await refusal(for: offer, currency: query.currency, totalAmount: query.totalAmount,
                                              payerId: query.from.id, on: db)
        var message: String?
        if let refusal {
            let place = lingo.localize("commands.support", locale: locale)
            switch refusal {
            case .packGone:         message = lingo.localize("stars.refusal.pack_gone", locale: locale, interpolations: ["place": place])
            case .notRegistered:    message = lingo.localize("stars.refusal.not_registered", locale: locale)
            case .termsNotAccepted: message = lingo.localize("stars.refusal.terms", locale: locale, interpolations: ["place": place])
            case .unavailable:      message = lingo.localize("stars.refusal.error", locale: locale)
            }
            appState?.logger.info("[STARS] pre-checkout refused \(query.from.id) \(query.invoicePayload): \(refusal)")
        }
        do {
            _ = try await bot.answerPreCheckoutQuery(params: TGAnswerPreCheckoutQueryParams(
                preCheckoutQueryId: query.id, ok: refusal == nil, errorMessage: message))
        } catch {
            appState?.logger.error("[STARS] answerPreCheckoutQuery failed for \(query.from.id): \(error)")
        }
    }

    // MARK: - The payment

    enum Credit: Equatable {
        /// On the player's balance, which now reads this.
        case credited(balance: Int)
        /// No player row: kept in the carry-over for the next registration.
        case carried
        /// This charge is already in the ledger — an update delivered twice.
        case duplicate
    }

    /// The ledger row and the balance, in ONE transaction (§4.6). The insert
    /// that finds the charge already there credits nothing.
    static func credit(chargeId: String, payerId: Int64, offer: StarPackOffer, on db: any Database) async throws -> Credit {
        try await db.transaction { tx in
            guard let sql = tx as? any SQLDatabase else { throw StarShopError.notSQL }
            let inserted = try await sql.raw("""
                INSERT INTO star_payments (id, telegram_id, charge_id, stars, zlatnyks, created_at)
                VALUES (\(bind: UUID()), \(bind: payerId), \(bind: chargeId), \(bind: offer.stars),
                        \(bind: offer.zlatnyks), \(bind: Date()))
                ON CONFLICT (charge_id) DO NOTHING
                RETURNING id
                """).first()
            guard inserted != nil else { return .duplicate }
            if let row = try await sql.raw("""
                UPDATE users SET zlatnyks = zlatnyks + \(bind: offer.zlatnyks),
                                 zlatnyks_announced = zlatnyks_announced + \(bind: offer.zlatnyks)
                WHERE telegram_id = \(bind: payerId)
                RETURNING zlatnyks
                """).first() {
                return .credited(balance: try row.decode(column: "zlatnyks", as: Int.self))
            }
            try await sql.raw("""
                INSERT INTO zlatnyk_carryover (telegram_id, zlatnyks) VALUES (\(bind: payerId), \(bind: offer.zlatnyks))
                ON CONFLICT (telegram_id) DO UPDATE SET zlatnyks = zlatnyk_carryover.zlatnyks + EXCLUDED.zlatnyks
                """).run()
            return .carried
        }
    }

    /// A `successful_payment` message, taken ahead of routing (`TGDispatcher`).
    /// The stars are already taken, so every failure here is reported to the
    /// developers with the payment's number — never swallowed.
    static func receive(_ payment: TGSuccessfulPayment, from payer: TGUser, bot: TGBot, db: any Database, lingo: Lingo) async {
        let charge = payment.telegramPaymentChargeId
        let locale = await self.locale(of: payer.id, on: db)
        guard payment.currency == "XTR", let offer = StarPackOffer(payload: payment.invoicePayload) else {
            appState?.logger.error("[STARS] payment \(charge) from \(payer.id) has no pack: \(payment.currency) \(payment.invoicePayload)")
            await reportToDevelopers(key: "stars.dev.credit_failed", lingo: lingo, prefix: "⚠️ ", interpolations: [
                "id": "\(payer.id)", "stars": "⭐ \(payment.totalAmount)", "charge": "<code>\(TelegramHTML.escaped(charge))</code>"])
            return
        }
        if payment.totalAmount != offer.stars {
            appState?.logger.error("[STARS] payment \(charge): paid \(payment.totalAmount) ⭐, the payload says \(offer.stars) — crediting the payload")
        }
        let credit: Credit
        do {
            credit = try await self.credit(chargeId: charge, payerId: payer.id, offer: offer, on: db)
        } catch {
            appState?.logger.error("[STARS] payment \(charge) from \(payer.id) NOT credited: \(error)")
            await reportToDevelopers(key: "stars.dev.credit_failed", lingo: lingo, prefix: "⚠️ ", interpolations: [
                "id": "\(payer.id)", "stars": "⭐ \(payment.totalAmount)", "charge": "<code>\(TelegramHTML.escaped(charge))</code>"])
            return
        }
        guard credit != .duplicate else {
            appState?.logger.info("[STARS] payment \(charge) delivered again — already credited")
            return
        }
        await announce(credit, offer: offer, payer: payer, charge: charge, locale: locale,
                       devKey: "stars.dev.bought", bot: bot, lingo: lingo)
    }

    /// The receipt to the player and the silent report to the developers, for
    /// a payment just written to the ledger — by its update or by the
    /// reconciliation.
    private static func announce(_ credit: Credit, offer: StarPackOffer, payer: TGUser, charge: String, locale: String,
                                 devKey: String, bot: TGBot, lingo: Lingo) async {
        let amount = zlatnyks(offer.zlatnyks, lingo: lingo, locale: locale)
        switch credit {
        case .duplicate:
            return
        case .credited(let balance):
            appState?.logger.info("[STARS] \(payer.id) bought \(offer.zlatnyks) 🟡 for \(offer.stars) ⭐ · \(charge) · balance \(balance)")
            await send("✅ " + lingo.localize("stars.receipt", locale: locale, interpolations: [
                "amount": amount, "balance": "\(balance)"]), to: payer.id, bot: bot)
        case .carried:
            appState?.logger.info("[STARS] \(payer.id) paid \(offer.stars) ⭐ with no player row — \(offer.zlatnyks) 🟡 carried over · \(charge)")
            await send("✅ " + lingo.localize("stars.receipt.carried", locale: locale, interpolations: ["amount": amount]),
                       to: payer.id, bot: bot)
        }
        let nick = payer.username.map { "@\($0)" } ?? payer.firstName
        await reportToDevelopers(key: devKey, lingo: lingo, prefix: "⭐ ", interpolations: [
            "nick": TelegramHTML.escaped(nick), "id": "\(payer.id)", "zlatnyks": "🟡 \(offer.zlatnyks)",
            "stars": "⭐ \(offer.stars)", "charge": "<code>\(TelegramHTML.escaped(charge))</code>"])
    }

    // MARK: - The reconciliation

    /// Credits every invoice payment Telegram holds that the ledger lacks
    /// (2026-12-04, the audit). The SDK moves the poll's offset the moment
    /// `getUpdates` returns and runs the handler afterwards, so a restart or a
    /// crash in between confirms a `successful_payment` to Telegram that was
    /// never credited — and a credit whose write failed is the same gap. Run
    /// at boot and by `/reconcile`.
    ///
    /// A transaction's id IS the payment's `telegram_payment_charge_id`, and a
    /// refund carries the id of what it refunded, so a refunded payment is
    /// skipped. `credit` is idempotent, so a payment whose own update lands at
    /// the same moment is credited once, by whichever writes first.
    /// - Returns: how many payments it credited.
    static func reconcile(bot: TGBot, db: any Database, lingo: Lingo) async throws -> Int {
        guard let sql = db as? any SQLDatabase else { throw StarShopError.notSQL }
        var transactions: [TGStarTransaction] = []
        while true {
            let page = try await bot.getStarTransactions(params: TGGetStarTransactionsParams(
                offset: transactions.count, limit: 100)).transactions
            transactions += page
            if page.count < 100 { break }
        }
        let known = Set(try await sql.raw("SELECT charge_id FROM star_payments").all()
            .map { try $0.decode(column: "charge_id", as: String.self) })
        let refunded = Set(transactions.filter { $0.receiver != nil }.map(\.id))
        var credited = 0
        for transaction in transactions where !known.contains(transaction.id) && !refunded.contains(transaction.id) {
            guard case .transactionPartnerUser(let partner)? = transaction.source,
                  partner.transactionType == "invoice_payment" else { continue }
            guard let payload = partner.invoicePayload, let offer = StarPackOffer(payload: payload) else {
                appState?.logger.error("[STARS] reconcile: payment \(transaction.id) from \(partner.user.id) names no pack")
                continue
            }
            let result = try await credit(chargeId: transaction.id, payerId: partner.user.id, offer: offer, on: db)
            guard result != .duplicate else { continue }
            credited += 1
            appState?.logger.error("[STARS] reconcile credited a missed payment \(transaction.id) from \(partner.user.id)")
            let locale = await self.locale(of: partner.user.id, on: db)
            await announce(result, offer: offer, payer: partner.user, charge: transaction.id, locale: locale,
                           devKey: "stars.dev.reconciled", bot: bot, lingo: lingo)
        }
        return credited
    }

    /// A `refunded_payment` service message. A refund `/refund` made is in the
    /// ledger already; anything else (a chargeback the buyer won) is only
    /// reported — nothing is taken by itself (§4.9). The check waits a moment:
    /// the update can arrive before `/refund`'s own transaction commits.
    static func noteRefunded(_ refund: TGRefundedPayment, from payer: TGUser, db: any Database, lingo: Lingo) async {
        try? await Task.sleep(for: .seconds(10))
        let charge = refund.telegramPaymentChargeId
        let recorded = await (try? refundedAt(chargeId: charge, on: db)) ?? nil
        guard recorded == nil else { return }
        appState?.logger.error("[STARS] Telegram reports a refund /refund did not make: \(payer.id) \(refund.totalAmount) ⭐ · \(charge)")
        let nick = payer.username.map { "@\($0)" } ?? payer.firstName
        await reportToDevelopers(key: "stars.dev.unexpected_refund", lingo: lingo, prefix: "⚠️ ", interpolations: [
            "nick": TelegramHTML.escaped(nick), "id": "\(payer.id)", "stars": "⭐ \(refund.totalAmount)",
            "charge": "<code>\(TelegramHTML.escaped(charge))</code>"])
    }

    private static func refundedAt(chargeId: String, on db: any Database) async throws -> Date? {
        guard let sql = db as? any SQLDatabase else { return nil }
        let row = try await sql.raw("SELECT refunded_at FROM star_payments WHERE charge_id = \(bind: chargeId)").first()
        return try row?.decode(column: "refunded_at", as: Date?.self)
    }

    // MARK: - The ledger, read

    struct Payment: Sendable {
        let chargeId: String
        let stars: Int
        let zlatnyks: Int
        let createdAt: Date
        let refundedAt: Date?
    }

    /// The account's latest payments, newest first — `/paysupport`.
    static func recent(for telegramId: Int64, limit: Int = 5, on db: any Database) async throws -> [Payment] {
        guard let sql = db as? any SQLDatabase else { return [] }
        let rows = try await sql.raw("""
            SELECT charge_id, stars, zlatnyks, created_at, refunded_at FROM star_payments
            WHERE telegram_id = \(bind: telegramId)
            ORDER BY created_at DESC
            LIMIT \(bind: limit)
            """).all()
        return try rows.map { row in
            Payment(chargeId: try row.decode(column: "charge_id", as: String.self),
                    stars: try row.decode(column: "stars", as: Int.self),
                    zlatnyks: try row.decode(column: "zlatnyks", as: Int.self),
                    createdAt: try row.decode(column: "created_at", as: Date.self),
                    refundedAt: try row.decode(column: "refunded_at", as: Date?.self))
        }
    }

    // MARK: - The refund (developer-only)

    enum RefundOutcome {
        case refunded(telegramId: Int64, stars: Int, zlatnyks: Int)
        case notFound
        case alreadyRefunded
        /// The purchase's zlatnyks are no longer all on the balance (§2.7).
        case spent(balance: Int, zlatnyks: Int)
        case telegramRefused(String)
    }

    private struct TelegramRefusedRefund: Error { let reason: String }

    /// `/refund <charge>` (§4.9): ONE transaction — the ledger row locked, the
    /// purchase's zlatnyks taken back (from the player's balance, or from the
    /// carry-over when a wipe stands between), Telegram's refund, the row
    /// marked. A Telegram refusal rolls the whole of it back.
    static func refund(chargeId: String, bot: TGBot, on db: any Database) async throws -> RefundOutcome {
        do {
            return try await db.transaction { tx in
                guard let sql = tx as? any SQLDatabase else { throw StarShopError.notSQL }
                guard let row = try await sql.raw("""
                    SELECT id, telegram_id, stars, zlatnyks, refunded_at FROM star_payments
                    WHERE charge_id = \(bind: chargeId)
                    FOR UPDATE
                    """).first() else { return .notFound }
                guard try row.decode(column: "refunded_at", as: Date?.self) == nil else { return .alreadyRefunded }
                let id = try row.decode(column: "id", as: UUID.self)
                let telegramId = try row.decode(column: "telegram_id", as: Int64.self)
                let stars = try row.decode(column: "stars", as: Int.self)
                let zlatnyks = try row.decode(column: "zlatnyks", as: Int.self)

                let fromBalance = try await sql.raw("""
                    UPDATE users SET zlatnyks = zlatnyks - \(bind: zlatnyks),
                                     zlatnyks_announced = zlatnyks_announced - \(bind: zlatnyks)
                    WHERE telegram_id = \(bind: telegramId) AND zlatnyks >= \(bind: zlatnyks)
                    RETURNING zlatnyks
                    """).first()
                if fromBalance == nil {
                    let fromCarryover = try await sql.raw("""
                        UPDATE zlatnyk_carryover SET zlatnyks = zlatnyks - \(bind: zlatnyks)
                        WHERE telegram_id = \(bind: telegramId) AND zlatnyks >= \(bind: zlatnyks)
                        RETURNING zlatnyks
                        """).first()
                    guard fromCarryover != nil else {
                        // What stands instead: the balance, or — with no player
                        // row, between a wipe and a registration — the carry-over.
                        let balance = try await sql.raw("""
                            SELECT COALESCE((SELECT zlatnyks FROM users WHERE telegram_id = \(bind: telegramId)),
                                            (SELECT zlatnyks FROM zlatnyk_carryover WHERE telegram_id = \(bind: telegramId)),
                                            0) AS zlatnyks
                            """).first()?.decode(column: "zlatnyks", as: Int.self) ?? 0
                        return .spent(balance: balance, zlatnyks: zlatnyks)
                    }
                    try await sql.raw("DELETE FROM zlatnyk_carryover WHERE telegram_id = \(bind: telegramId) AND zlatnyks = 0").run()
                }

                // An error that says the charge is ALREADY refunded means the
                // stars are back with the player — a refund whose answer was
                // lost (a timeout, a failed commit after it) or a chargeback —
                // so the zlatnyks go too: running `/refund` again settles an
                // unclear outcome instead of repeating it (the 2026-12-04 audit).
                do {
                    _ = try await bot.refundStarPayment(params: TGRefundStarPaymentParams(
                        userId: telegramId, telegramPaymentChargeId: chargeId))
                } catch let refusal as TelegramAPIError where refusal.message.contains("CHARGE_ALREADY_REFUNDED") {
                    appState?.logger.info("[STARS] /refund \(chargeId): Telegram had already refunded it — the zlatnyks follow")
                } catch {
                    throw TelegramRefusedRefund(reason: "\(error)")
                }
                try await sql.raw("UPDATE star_payments SET refunded_at = \(bind: Date()) WHERE id = \(bind: id)").run()
                return .refunded(telegramId: telegramId, stars: stars, zlatnyks: zlatnyks)
            }
        } catch let refused as TelegramRefusedRefund {
            return .telegramRefused(refused.reason)
        }
    }

    // MARK: - The wipe's carry-over

    /// Moves what a wipe carried over onto the account's new row, in ONE
    /// statement, at registration's end (§4.8). The announced marker stays
    /// where it is, so the watchman tells the player «Вам нараховано N
    /// златників» on its next sweep.
    static func claimCarryover(for user: User, on db: any Database) async throws {
        guard let sql = db as? any SQLDatabase, let userId = user.id else { return }
        try await sql.raw("""
            WITH carried AS (
                DELETE FROM zlatnyk_carryover WHERE telegram_id = \(bind: user.telegramId) RETURNING zlatnyks
            )
            UPDATE users SET zlatnyks = users.zlatnyks + carried.zlatnyks
            FROM carried
            WHERE users.id = \(bind: userId)
            """).run()
    }

    /// Every carry-over whose account has registered again, onto its row, in
    /// ONE statement — the watchman's retry for a claim registration could not
    /// make (the 2026-12-04 audit). Usually no rows at all.
    static func claimAllCarryovers(on db: any Database) async throws {
        guard let sql = db as? any SQLDatabase else { return }
        try await sql.raw("""
            WITH carried AS (
                DELETE FROM zlatnyk_carryover c
                USING users u
                WHERE c.telegram_id = u.telegram_id AND u.router_name <> \(bind: Controllers.registration.routerName)
                RETURNING c.telegram_id, c.zlatnyks
            )
            UPDATE users SET zlatnyks = users.zlatnyks + carried.zlatnyks
            FROM carried
            WHERE users.telegram_id = carried.telegram_id
            """).run()
    }

    // MARK: - Helpers

    enum StarShopError: Error { case notSQL }

    /// «🟡 100 златників».
    static func zlatnyks(_ count: Int, lingo: Lingo, locale: String) -> String {
        "🟡 \(count) " + lingo.localize("unit.zlatnyk", count: count, locale: locale)
    }

    /// The account's locale, or Ukrainian when it has no row.
    static func locale(of telegramId: Int64, on db: any Database) async -> String {
        guard let sql = db as? any SQLDatabase else { return "uk" }
        let row = try? await sql.raw("SELECT locale FROM users WHERE telegram_id = \(bind: telegramId)").first()
        return (try? row?.decode(column: "locale", as: String.self)) ?? "uk"
    }

    private static func send(_ text: String, to telegramId: Int64, bot: TGBot) async {
        _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(telegramId), text: text, parseMode: .html))
    }

    /// Every developer, silently (§2.10) — in each one's own locale.
    static func reportToDevelopers(key: String, lingo: Lingo, prefix: String = "", interpolations: [String: Any]) async {
        guard let bot = appState?.bot, let db = appState?.db else { return }
        for developer in developerUsers {
            let locale = await locale(of: developer, on: db)
            let text = prefix + lingo.localize(key, locale: locale, interpolations: interpolations)
            _ = try? await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(developer), text: text, parseMode: .html, disableNotification: true))
        }
    }
}
