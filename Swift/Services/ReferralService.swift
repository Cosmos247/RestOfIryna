//
//  ReferralService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 05.12.2026.
//
//  The invite-a-friend programme (`spec-referrals.md`, signed off 2026-12-05):
//  a player's code, the invitation recorded at the invited account's first
//  contact, the milestones the watchman detects, and the claim.
//
//  **Keyed by Telegram account.** A code outlives a wipe; an invitation names
//  two accounts, either of which may be between a wipe and a registration.
//
//  **The milestone is detected and recorded by ONE statement**: an INSERT …
//  SELECT … ON CONFLICT DO NOTHING RETURNING into `referral_rewards`, whose
//  UNIQUE key (invited account, level, side) is the marker. What it returns is
//  exactly what was new, so the notices go out once — the marker is written
//  before the push, the house rule for every notice.
//
//  **The claim is the holiday prizes' shape** (`EventRewardService.claim`):
//  the database is the judge of what is still owed, the food goes into the bag
//  after a fit check in the writer's own units, the silver on a fresh row
//  adopted into the session. Never written into a bag by itself.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SQLKit
import SwiftTelegramBot

enum ReferralService {

    static var programme: ReferralFileDTO? { Catalogs.current.referrals }

    /// Whether invitations count now, and the screen shows the programme.
    static func isOpen(at now: Date = Date()) -> Bool {
        programme?.isOpen(at: now) ?? false
    }

    enum Side: String { case referrer, referred }

    // MARK: - The code and the link

    /// The account's code, made at its first look and kept by every wipe.
    static func code(for telegramId: Int64, on db: any Database) async throws -> String {
        guard let sql = db as? any SQLDatabase else { throw ReferralError.notSQL }
        func existing() async throws -> String? {
            try await sql.raw("SELECT code FROM referral_codes WHERE telegram_id = \(bind: telegramId)")
                .first()?.decode(column: "code", as: String.self)
        }
        if let code = try await existing() { return code }
        // A clash on either key does nothing: a second tap that raced this one
        // made the account's code (read below), or the random code is taken
        // (thirty-six to the eighth: try another).
        for _ in 0..<5 {
            try await sql.raw("""
                INSERT INTO referral_codes (telegram_id, code, created_at)
                VALUES (\(bind: telegramId), \(bind: ReferralCode.make()), \(bind: Date()))
                ON CONFLICT DO NOTHING
                """).run()
            if let code = try await existing() { return code }
        }
        throw ReferralError.noCode
    }

    /// `https://t.me/<bot>?start=r_…`; nil while the bot's username is unknown
    /// (`getMe` failed at boot).
    static func link(code: String) -> String? {
        guard let username = appState?.botUsername, !username.isEmpty else { return nil }
        return "https://t.me/\(username)?start=\(code)"
    }

    // MARK: - The invitation

    /// Records who invited `referred`, at that account's FIRST contact only
    /// (`TGDispatcher`'s open door, `added == true`), and only while the
    /// programme is open. A code that names nobody, or the account itself, is
    /// ignored; a second invitation never replaces the first.
    static func record(referred: Int64, payload: String?, now: Date = Date(), on db: any Database) async {
        guard isOpen(at: now), let payload, let code = ReferralCode.parse(payload),
              let sql = db as? any SQLDatabase else { return }
        do {
            try await sql.raw("""
                INSERT INTO referrals (referred_telegram_id, referrer_telegram_id, created_at)
                SELECT \(bind: referred), c.telegram_id, \(bind: now)
                FROM referral_codes c
                WHERE c.code = \(bind: code) AND c.telegram_id <> \(bind: referred)
                ON CONFLICT (referred_telegram_id) DO NOTHING
                """).run()
        } catch {
            appState?.logger.error("[REFERRAL] could not record \(referred) by \(code): \(error)")
        }
    }

    // MARK: - The tally

    struct Friend: Sendable {
        /// Nil while the friend has no player row past registration.
        let nick: String?
        let level: Int
        /// The milestones already reached, ascending.
        let reached: [Int]
    }

    struct View: Sendable {
        let link: String?
        let count: Int
        /// The page's friends, newest first (2026-12-20: every friend, in
        /// pages of `FriendPaging.pageSize`; the five newest before).
        let friends: [Friend]
        /// The page shown, from 1 — `FriendPaging.clamp` of the one asked.
        let page: Int
        let pending: Pending
    }

    /// What «👥 Запросити друзів» shows (until 2026-12-15 a block on «💛 Допомога грі»), or nil when there is nothing to show.
    ///
    /// The link — and with it the invitation — only while invitations can
    /// count: the programme open (`opensAt`) and the door open
    /// (`ROI_OPEN_ACCESS`; with it shut a friend's link is refused at the gate
    /// and nothing is recorded). The tally and «🎁 Забрати» stay whenever
    /// there are friends or rewards, so a moved `opensAt` or a shut door never
    /// hides what a player is owed (the 2026-12-05 audit).
    static func view(for telegramId: Int64, page requested: Int = 1, now: Date = Date(),
                     on db: any Database) async throws -> View? {
        guard programme != nil, let sql = db as? any SQLDatabase else { return nil }
        let canInvite = isOpen(at: now) && (appState?.openAccess ?? false)
        let count = try await sql.raw("""
            SELECT COUNT(*)::int AS n FROM referrals WHERE referrer_telegram_id = \(bind: telegramId)
            """).first()?.decode(column: "n", as: Int.self) ?? 0
        let page = FriendPaging.clamp(requested, friends: count)
        let rows = try await sql.raw("""
            SELECT r.referred_telegram_id AS id, u.nickname, u.level, u.router_name
            FROM referrals r LEFT JOIN users u ON u.telegram_id = r.referred_telegram_id
            WHERE r.referrer_telegram_id = \(bind: telegramId)
            ORDER BY r.created_at DESC, r.referred_telegram_id
            LIMIT \(bind: FriendPaging.pageSize) OFFSET \(bind: FriendPaging.offset(ofPage: page))
            """).all()
        let reachedRows = try await sql.raw("""
            SELECT referred_telegram_id AS id, level FROM referral_rewards
            WHERE telegram_id = \(bind: telegramId) AND side = \(bind: Side.referrer.rawValue)
            """).all()
        var reached: [Int64: [Int]] = [:]
        for row in reachedRows {
            reached[try row.decode(column: "id", as: Int64.self), default: []]
                .append(try row.decode(column: "level", as: Int.self))
        }
        let registration = Controllers.registration.routerName
        let friends = try rows.map { row -> Friend in
            let id = try row.decode(column: "id", as: Int64.self)
            let router = try row.decode(column: "router_name", as: String?.self)
            let registered = router != nil && router != registration
            return Friend(nick: registered ? try row.decode(column: "nickname", as: String?.self) : nil,
                          level: registered ? (try row.decode(column: "level", as: Int?.self) ?? 1) : 1,
                          reached: (reached[id] ?? []).sorted())
        }
        let pending = try await pending(for: telegramId, on: db)
        guard canInvite || count > 0 || !pending.isEmpty else { return nil }
        let link = canInvite ? link(code: try await code(for: telegramId, on: db)) : nil
        return View(link: link, count: count, friends: friends, page: page, pending: pending)
    }

    // MARK: - What is owed

    struct Pending: Sendable, Equatable {
        var silver = 0
        /// In milestone order, one entry per item id.
        var items: [EventRewardItemDTO] = []
        var units: Int { items.reduce(0) { $0 + $1.count } }
        var isEmpty: Bool { silver == 0 && items.isEmpty }
    }

    /// Sums the milestones at `levels`, read from the data NOW — a milestone a
    /// `/reload` removed pays nothing.
    static func amounts(for levels: [Int]) -> Pending {
        var pending = Pending()
        for level in levels {
            guard let milestone = programme?.milestone(at: level) else { continue }
            pending.silver += milestone.silver
            for item in milestone.items {
                if let index = pending.items.firstIndex(where: { $0.itemId == item.itemId }) {
                    pending.items[index] = EventRewardItemDTO(itemId: item.itemId, count: pending.items[index].count + item.count)
                } else {
                    pending.items.append(item)
                }
            }
        }
        return pending
    }

    static func pending(for telegramId: Int64, on db: any Database) async throws -> Pending {
        guard let sql = db as? any SQLDatabase else { return Pending() }
        let levels = try await sql.raw("""
            SELECT level FROM referral_rewards WHERE telegram_id = \(bind: telegramId) AND claimed_at IS NULL
            """).all().map { try $0.decode(column: "level", as: Int.self) }
        return amounts(for: levels)
    }

    // MARK: - The milestones (the watchman)

    /// Every milestone an invited account has newly reached: recorded for both
    /// sides in one statement per milestone, then announced (§4.4). An account
    /// still in registration is skipped; so is a notice to an account with no
    /// player row past registration — its reward waits on the screen.
    static func sweep(db: any Database, bot: TGBot, lingo: Lingo) async {
        guard let programme, let sql = db as? any SQLDatabase else { return }
        let registration = Controllers.registration.routerName
        for milestone in programme.milestones {
            let reached: [any SQLRow]
            do {
                reached = try await sql.raw("""
                    INSERT INTO referral_rewards (id, telegram_id, referred_telegram_id, level, side, created_at)
                    SELECT gen_random_uuid(), x.telegram_id, r.referred_telegram_id, \(bind: milestone.level), x.side, now()
                    FROM referrals r
                    JOIN users u ON u.telegram_id = r.referred_telegram_id
                    CROSS JOIN LATERAL (VALUES (r.referrer_telegram_id, \(bind: Side.referrer.rawValue)),
                                               (r.referred_telegram_id, \(bind: Side.referred.rawValue))) AS x(telegram_id, side)
                    WHERE u.level >= \(bind: milestone.level) AND u.router_name <> \(bind: registration)
                    ON CONFLICT (referred_telegram_id, level, side) DO NOTHING
                    RETURNING telegram_id, referred_telegram_id, level, side
                    """).all()
            } catch {
                appState?.logger.error("[REFERRAL] milestone \(milestone.level) sweep failed: \(error)")
                continue
            }
            for row in reached {
                guard let recipient = try? row.decode(column: "telegram_id", as: Int64.self),
                      let referred = try? row.decode(column: "referred_telegram_id", as: Int64.self),
                      let side = (try? row.decode(column: "side", as: String.self)).flatMap(Side.init(rawValue:))
                else { continue }
                appState?.logger.info("[REFERRAL] \(referred) reached \(milestone.level) — owed to \(recipient) (\(side.rawValue))")
                await announce(level: milestone.level, side: side, recipient: recipient, referred: referred,
                               db: db, bot: bot, lingo: lingo)
            }
        }
    }

    /// The milestone's notice with its «🎁 Забрати» (§2.14, §5.2).
    private static func announce(level: Int, side: Side, recipient: Int64, referred: Int64,
                                 db: any Database, bot: TGBot, lingo: Lingo) async {
        guard let sql = db as? any SQLDatabase,
              let row = try? await sql.raw("""
                  SELECT locale, router_name FROM users WHERE telegram_id = \(bind: recipient)
                  """).first(),
              let locale = try? row.decode(column: "locale", as: String.self),
              (try? row.decode(column: "router_name", as: String.self)) != Controllers.registration.routerName
        else { return }
        let text: String
        switch side {
        case .referred:
            text = "👥 " + lingo.localize("referral.notice.referred", locale: locale, interpolations: ["level": "\(level)"])
        case .referrer:
            let friend = try? await sql.raw("SELECT nickname, gender FROM users WHERE telegram_id = \(bind: referred)").first()
            let nick = (try? friend?.decode(column: "nickname", as: String?.self)) ?? nil
            let gender = (try? friend?.decode(column: "gender", as: String?.self)) ?? nil
            text = "👥 " + lingo.localize("referral.notice.referrer", gender: gender, locale: locale, interpolations: [
                "nick": TelegramHTML.escaped(nick ?? "?"), "level": "\(level)"])
        }
        let pending = (try? await pending(for: recipient, on: db)) ?? Pending()
        let markup = pending.isEmpty ? nil : TGInlineKeyboardMarkup(inlineKeyboard: [[
            ReferralScreen.claimButton(pending, origin: .notice, lingo: lingo, locale: locale)]])
        _ = try? await bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(recipient), text: widenedForButtons(text, markup.map { .inlineKeyboardMarkup($0) }), parseMode: .html, replyMarkup: markup.map { .inlineKeyboardMarkup($0) }))
    }

    // MARK: - The claim

    enum Refusal: Error {
        case nothingOwed
        case bagFull(need: Int, free: Int)
        /// On a walk or a 🏕 run: the bag is the walk's (§4.5).
        case inForest
    }

    struct Receipt: Sendable {
        let paid: Pending
        /// The purse after the claim; nil when no silver was paid.
        let silver: Int?
        /// Milestones still owed because the bag could not take their food.
        let left: Int
    }

    /// Pays `session` what it is owed, milestone by milestone, lowest first,
    /// while the bag can take the food: a player with many friends is never
    /// locked out because everything owed would not fit at once (the
    /// 2026-12-05 audit). What does not fit stays owed. Throws a `Refusal`
    /// when nothing can be paid; a throw inside the transaction undoes all.
    static func claim(_ session: User, now: Date = Date(), on db: any Database) async throws -> Receipt {
        // On a walk the bag is the walk's (its haul); a 🏕 run whose report is
        // already waiting at home is no longer in the forest.
        if let state = try await ExplorationState.current(for: session, on: db),
           !(state.isPassive && state.reportJSON != nil) {
            throw Refusal.inForest
        }
        let telegramId = session.telegramId
        let userId = try session.requireID()

        let (paid, silver, left) = try await db.transaction { tx -> (Pending, Int?, Int) in
            guard let sql = tx as? any SQLDatabase else { throw ReferralError.notSQL }
            // The rows still owed, locked: a second tap — or the notice's
            // button after the screen's — waits here and then finds them paid.
            let rows = try await sql.raw("""
                SELECT id, level FROM referral_rewards
                WHERE telegram_id = \(bind: telegramId) AND claimed_at IS NULL
                ORDER BY level, created_at
                FOR UPDATE
                """).all().map { (try $0.decode(column: "id", as: UUID.self), try $0.decode(column: "level", as: Int.self)) }
            guard !rows.isEmpty else { throw Refusal.nothingOwed }

            // The bag's own arithmetic (`InventoryEntry.add`): units, and a
            // developer account always fits.
            let free = session.isDeveloper ? Int.max
                : InventoryEntry.slotCap(for: session) - (try await InventoryEntry.slotsUsed(for: session, on: tx))
            var room = free
            var chosen: [(UUID, Int)] = []
            for row in rows {
                let units = programme?.milestone(at: row.1)?.units ?? 0
                if units <= room {
                    chosen.append(row)
                    room -= units
                }
            }
            guard !chosen.isEmpty else {
                let need = rows.map { programme?.milestone(at: $0.1)?.units ?? 0 }.min() ?? 0
                throw Refusal.bagFull(need: need, free: Swift.max(0, free))
            }
            for (id, _) in chosen {
                try await sql.raw("UPDATE referral_rewards SET claimed_at = \(bind: now) WHERE id = \(bind: id)").run()
            }
            let paid = amounts(for: chosen.map(\.1))
            for item in paid.items {
                try await InventoryEntry.add(item.itemId, quantity: item.count, to: session, on: tx)
            }
            var silver: Int?
            if paid.silver > 0 {
                guard let row = try await User.find(userId, on: tx) else { throw Refusal.nothingOwed }
                row.silver += paid.silver
                try await row.save(on: tx)
                silver = row.silver
            }
            return (paid, silver, rows.count - chosen.count)
        }
        if let silver {
            session.silver = silver
            await sessionCache.update(session)
        }
        return Receipt(paid: paid, silver: silver, left: left)
    }

    enum ReferralError: Error { case notSQL, noCode }
}
