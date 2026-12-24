//
//  CarolService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 03.12.2026.
//
//  The Christmas carolers (`content/spec/event-christmas-2026-part2.md` §1 C):
//  a host lights a window (a bowl of kutia), a caroler picks it at the palace,
//  picks the plot to praise there, walks the road, and on arrival the carol
//  lands — the plot +2 hours above capacity, a portion out of the bowl, 1 🌟
//  to the host at once with a message of news, and the caroler's 🌟 and kutia
//  at once too (2026-12-20, the owner: the host's «🎁 Обдарувати» /
//  «🙏 Подякувати» are gone; 12:00 pays only a carol the carol could not);
//  then the road back. Two players touch one plot and one window, so both
//  are changed by single SQL statements, never by saving a stale row.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SQLKit
import SwiftTelegramBot

enum CarolService {

    // MARK: - When

    /// The holiday whose carols run now: open and past the star.
    static func open(at now: Date = Date()) -> (event: GameEvent, dto: EventCarolsDTO)? {
        for event in EventCatalog.all {
            guard let dto = event.dto.carols, event.isOpen(at: now),
                  let starts = EventClock.date(dto.startsAt), now >= starts else { continue }
            return (event, dto)
        }
        return nil
    }

    // MARK: - Ids in callback data (64 bytes): a UUID without its dashes

    /// A UUID's 16 bytes as unpadded base64url — 22 characters, so a button
    /// that carries one (`crs:<carol>`, `carol:win:<host>`) stays well under
    /// 64 bytes.
    static func short(_ id: UUID) -> String {
        let bytes = withUnsafeBytes(of: id.uuid) { Data($0) }
        return bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func uuid(_ short: String) -> UUID? {
        var text = short.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        guard let data = Data(base64Encoded: text), data.count == 16 else { return nil }
        let b = [UInt8](data)
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    // MARK: - The window

    static func window(of userId: UUID, eventId: String, on db: any Database) async throws -> EventWindow? {
        try await EventWindow.query(on: db).filter(\.$user.$id == userId).filter(\.$eventId == eventId).first()
    }

    /// Whether this window may be lit now — the one question of the manor's
    /// button, its line and the lighting itself (`CarolMath.canLight`).
    static func canLight(_ window: EventWindow, dto: EventCarolsDTO) -> Bool {
        CarolMath.canLight(portions: window.portions, carolsToday: window.carols(on: GameDay.stamp()),
                           dailyCarols: dto.windowDailyCarols)
    }

    /// Whether the holiday still stands after the next 12:00 — a «можна після
    /// 12:00» is said only then.
    static func opensAgainAtNoon(_ event: GameEvent) -> Bool {
        GameDay.nextRollover().map { $0 < event.ends } ?? false
    }

    enum LightResult {
        case lit(portions: Int)
        case alreadyLit
        /// The window has had its day's carols (2026-12-24): not before 12:00.
        case doneToday
        case short([CraftingService.Shortage])
        case closed
    }

    /// Light the window: the bowl's items from the bag first, then the
    /// warehouse, in one transaction with the bowl.
    static func lightWindow(_ user: User, on db: any Database) async throws -> LightResult {
        guard let (event, dto) = open(), let userId = user.id else { return .closed }
        if let window = try await window(of: userId, eventId: event.id, on: db),
           !canLight(window, dto: dto) {
            return window.portions > 0 ? .alreadyLit : .doneToday
        }
        let stock = try await CraftingService.stock(for: user, on: db)
        let shortages = dto.bowlInputs.compactMap { input -> CraftingService.Shortage? in
            let have = stock[input.itemId]?.total ?? 0
            return have < input.count ? CraftingService.Shortage(itemId: input.itemId, need: input.count, have: have) : nil
        }
        if !shortages.isEmpty { return .short(shortages) }
        let today = GameDay.stamp()
        try await db.transaction { tx in
            for input in dto.bowlInputs {
                let fromBag = min(input.count, stock[input.itemId]?.bag ?? 0)
                if fromBag > 0, try await !InventoryEntry.remove(input.itemId, quantity: fromBag, from: user, on: tx) {
                    throw CarolError.stockMoved
                }
                let fromWarehouse = input.count - fromBag
                if fromWarehouse > 0,
                   try await !WarehouseEntry.remove(input.itemId, quantity: fromWarehouse, from: user, on: tx) {
                    throw CarolError.stockMoved
                }
            }
            if let window = try await EventWindow.query(on: tx).filter(\.$user.$id == userId)
                .filter(\.$eventId == event.id).first() {
                window.portions = dto.bowlPortions
                if window.day != today { window.day = today; window.carolsToday = 0 }
                try await window.save(on: tx)
            } else {
                try await EventWindow(userId: userId, eventId: event.id, portions: dto.bowlPortions, day: today).save(on: tx)
            }
        }
        return .lit(portions: dto.bowlPortions)
    }

    // MARK: - The palace's list

    struct WindowRow {
        let host: User
        let window: EventWindow
        let carolsToday: Int
    }

    /// The lit windows a caroler may go to now: not their own, with kutia, not
    /// full for today — those nobody has caroled today first.
    static func litWindows(for caroler: User, on db: any Database) async throws -> [WindowRow] {
        guard let (event, dto) = open(), let me = caroler.id else { return [] }
        let today = GameDay.stamp()
        let windows = try await EventWindow.query(on: db).filter(\.$eventId == event.id)
            .filter(\.$portions > 0).with(\.$user).all()
        return windows
            .filter { $0.$user.id != me && $0.carols(on: today) < dto.windowDailyCarols }
            .map { WindowRow(host: $0.user, window: $0, carolsToday: $0.carols(on: today)) }
            .sorted { ($0.carolsToday, $0.host.nickname ?? "") < ($1.carolsToday, $1.host.nickname ?? "") }
    }

    /// The carols a caroler has made (or set out for) on game day `today`.
    static func carolsToday(_ carolerId: UUID, eventId: String, today: String, on db: any Database) async throws -> Int {
        try await EventCarol.query(on: db).filter(\.$caroler.$id == carolerId).filter(\.$eventId == eventId)
            .filter(\.$day == today).filter(\.$status != EventCarol.Status.missed.rawValue).count()
    }

    static func sangAt(_ carolerId: UUID, hostId: UUID, eventId: String, today: String, on db: any Database) async throws -> Bool {
        try await EventCarol.query(on: db).filter(\.$caroler.$id == carolerId).filter(\.$host.$id == hostId)
            .filter(\.$eventId == eventId).filter(\.$day == today)
            .filter(\.$status != EventCarol.Status.missed.rawValue).first() != nil
    }

    // MARK: - A plot's praise

    /// What a carol would lift `plot` by, stream by stream, as «+7 🪵 +2 🟤».
    static func bonus(for plot: Plot, dto: EventCarolsDTO) -> [(itemId: String, amount: Int)] {
        guard let tuning = PlotCatalog.tuning(forRaw: plot.plotType, tier: plot.tier) else { return [] }
        return tuning.streams.map { stream in
            (stream.itemId, CarolMath.bonus(capacity: stream.capacity, hours: dto.bonusHours,
                                            hourSeconds: PlotCatalog.intervalSeconds, fillSeconds: PlotCatalog.fillSeconds))
        }
    }

    static func bonusLabel(_ parts: [(itemId: String, amount: Int)]) -> String {
        parts.filter { $0.amount > 0 }.map { part in
            "+\(part.amount)" + (ItemCatalog.find(part.itemId)?.icon.map { " \($0)" } ?? "")
        }.joined(separator: " ")
    }

    /// «🪚 Лісопилка» — the plot's icon and its level's name.
    static func plotName(_ plot: Plot, lingo: Lingo, locale: String) -> String {
        guard let type = PlotType(rawValue: plot.plotType) else { return plot.plotType }
        return PlotCatalog.icon(for: type) + " " + lingo.localize(PlotCatalog.nameKey(for: type, level: plot.tier), locale: locale)
    }

    /// The plot's name in the accusative, for «звеличує Лісопилку»: a feminine
    /// name in -а / -я takes -у / -ю; the others (inanimate) keep the nominative.
    static func plotNameAccusative(_ plot: Plot, lingo: Lingo, locale: String) -> String {
        guard let type = PlotType(rawValue: plot.plotType) else { return plot.plotType }
        var name = lingo.localize(PlotCatalog.nameKey(for: type, level: plot.tier), locale: locale)
        if locale == SupportedLocale.ua.rawValue,
           lingo.localize(PlotCatalog.genderKey(for: type, level: plot.tier), locale: locale) == "f",
           let last = name.last, !name.contains(" ") {
            if last == "а" { name = String(name.dropLast()) + "у" }
            if last == "я" { name = String(name.dropLast()) + "ю" }
        }
        return PlotCatalog.icon(for: type) + " " + name
    }

    // MARK: - Setting out

    enum StartRefusal {
        case closed, limit, sameHouse, windowGone, busy
    }

    /// Set out for a host's window with the plot chosen: the carol's row
    /// (`going`) and the road there — `roadSeconds` each way, whatever the
    /// Rysak or the wagon (2026-12-06, the owner: 30 s, «з колядкою час
    /// летить»; it was the normal crossing), stamped on the trip.
    static func start(caroler: User, hostId: UUID, slot: Int, on db: any Database, bot: TGBot,
                      lingo: Lingo) async throws -> Result<(EventCarol, TravelState), StartRefusalError> {
        guard let (event, dto) = open(), let me = caroler.id else { return .failure(.init(.closed)) }
        guard caroler.location == TravelDestination.capital.rawValue,
              try await TravelState.current(for: caroler, on: db) == nil,
              try await ExplorationState.current(for: caroler, on: db) == nil else { return .failure(.init(.busy)) }
        let today = GameDay.stamp()
        if try await carolsToday(me, eventId: event.id, today: today, on: db) >= dto.carolerDailyCarols {
            return .failure(.init(.limit))
        }
        if try await sangAt(me, hostId: hostId, eventId: event.id, today: today, on: db) { return .failure(.init(.sameHouse)) }
        guard let window = try await window(of: hostId, eventId: event.id, on: db), window.portions > 0,
              window.carols(on: today) < dto.windowDailyCarols else { return .failure(.init(.windowGone)) }
        let carol = EventCarol(eventId: event.id, carolerId: me, hostId: hostId, day: today, plotSlot: slot)
        try await carol.save(on: db)
        let crossing = Double(dto.roadSeconds)
        let trip = try await TravelState.begin(for: caroler, destination: .capital,
                                               endsAt: Date().addingTimeInterval(crossing),
                                               crossingSeconds: crossing, on: db)
        trip.carolId = carol.id
        trip.carolLeg = "out"
        try await trip.save(on: db)
        TravelService.scheduleArrival(stateId: trip.id, endsAt: trip.endsAt, db: db, bot: bot, lingo: lingo)
        return .success((carol, trip))
    }

    struct StartRefusalError: Error {
        let reason: StartRefusal
        init(_ reason: StartRefusal) { self.reason = reason }
    }

    /// Move a carol off `going` for exactly one ending — its arrival or a
    /// turn-back — in one statement, so the two can never both act on it (the
    /// arrival runs off the player's chain). False when it had left `going`.
    static func claimGoing(_ carolId: UUID, as status: EventCarol.Status, on db: any Database) async throws -> Bool {
        guard let sql = db as? any SQLDatabase else {
            guard let carol = try await EventCarol.find(carolId, on: db), carol.carolStatus == .going else { return false }
            carol.status = status.rawValue
            try await carol.save(on: db)
            return true
        }
        let rows = try await sql.raw("""
            UPDATE event_carols SET status = \(bind: status.rawValue)
            WHERE id = \(bind: carolId) AND status = \(bind: EventCarol.Status.going.rawValue)
            RETURNING id
            """).all()
        return !rows.isEmpty
    }

    // MARK: - At the window (2026-12-06, the owner's flow)

    /// The road there ends at the host's window: the caroler gets the host's
    /// manor — its picture at the host's level — with «🎶 Заколядувати» under
    /// it, and stands there until the tap (`sing`), a turn-back or 12:00, on a
    /// trip leg of its own (`window`) so the road's guards hold. A window that
    /// went dark on the way, or filled up, is sung at once — `sing` says so and
    /// walks the caroler back. Called by `TravelService` for the `out` leg.
    static func reachWindow(trip: TravelState, user: User, db: any Database, bot: TGBot, lingo: Lingo) async {
        guard let carolId = trip.carolId,
              let carol = try? await EventCarol.find(carolId, on: db), carol.carolStatus == .going,
              let event = EventCatalog.find(carol.eventId), let dto = event.dto.carols else {
            await sing(trip: trip, user: user, db: db, bot: bot, lingo: lingo)
            return
        }
        let today = GameDay.stamp()
        guard let window = try? await window(of: carol.$host.id, eventId: event.id, on: db), window.portions > 0,
              window.carols(on: today) < dto.windowDailyCarols,
              let host = try? await User.find(carol.$host.id, on: db) else {
            await sing(trip: trip, user: user, db: db, bot: bot, lingo: lingo)
            return
        }
        // This runs off the player's chain, so a «↩️» tapped this very moment may
        // already have dropped the carol and set out back (the review of
        // 2026-12-06): its row stands, and it owns the ending.
        if (try? await TravelState.current(for: user, on: db)) != nil { return }
        let crossing = trip.crossingSeconds ?? Double(dto.roadSeconds)
        guard let waiting = try? await TravelState.begin(for: user, destination: .capital,
                                                         endsAt: GameDay.nextRollover(after: Date())
                                                             ?? Date().addingTimeInterval(86_400),
                                                         crossingSeconds: crossing, on: db) else { return }
        waiting.carolId = carol.id
        waiting.carolLeg = "window"
        try? await waiting.save(on: db)
        // …or between that check and `begin`, which then deleted its road back:
        // the carol is no longer going, so the caroler walks back after all.
        if let now = try? await EventCarol.find(carolId, on: db), now.carolStatus != .going {
            try? await waiting.delete(on: db)
            if let back = try? await TravelState.begin(for: user, destination: .capital,
                                                       endsAt: Date().addingTimeInterval(crossing),
                                                       crossingSeconds: crossing, on: db) {
                back.carolId = carol.id
                back.carolLeg = "back"
                try? await back.save(on: db)
                TravelService.scheduleArrival(stateId: back.id, endsAt: back.endsAt, db: db, bot: bot, lingo: lingo)
            }
            return
        }
        TravelService.scheduleArrival(stateId: waiting.id, endsAt: waiting.endsAt, db: db, bot: bot, lingo: lingo)
        await sendWindowCard(carolId: carolId, host: host, event: event, to: user, bot: bot, lingo: lingo)
    }

    /// The host's manor at its level's picture, «🎶 Ви стоїте під засвіченим
    /// вікном…» and «🎶 Заколядувати» — sent on arriving, and again whenever a
    /// guard of the road answers a caroler standing there (the review of
    /// 2026-12-06: the card may be far up the chat, and the button is the only
    /// way to sing). Its id is kept so the button can be taken away.
    static func sendWindowCard(carolId: UUID, host: User, event: GameEvent, to user: User, bot: TGBot,
                               lingo: Lingo) async {
        let locale = user.locale
        let keys = event.keys
        let level = min(max(host.estateLevel, 1), 7)
        let caption = "🎶 " + lingo.localize(keys.carolAtWindow, locale: locale, interpolations: [
            "estate": TelegramHTML.escaped(host.estateName ?? ""),
        ])
        let button = TGInlineKeyboardButton(text: "🎶 " + lingo.localize(keys.carolSingButton, locale: locale),
                                            callbackData: MainController.carolSingPrefix + short(carolId))
        if let sent = try? await sendCachedPhoto(assetPath: "\(projectPath)/Assets/estate/level_\(level).jpg",
                                                 caption: caption,
                                                 replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[button]])),
                                                 toUser: user, bot: bot) {
            await EphemeralChatState.shared.setCarolCard(telegramId: user.telegramId, messageId: sent)
        }
    }

    /// Takes «🎶 Заколядувати» off the caroler's card, when it is known — a
    /// turn-back, 12:00, or the tap itself. Its words stay.
    static func closeCard(of user: User, bot: TGBot) async {
        guard let messageId = await EphemeralChatState.shared.takeCarolCard(telegramId: user.telegramId) else { return }
        _ = try? await bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
            chatId: .chat(user.telegramId), messageId: messageId, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: [])))
    }

    // MARK: - Singing

    /// The carol lands — or the window went dark (К8) — and the road back
    /// begins. Called by «🎶 Заколядувати» with the `window` leg already
    /// gone, and by `reachWindow` for a window that cannot take it.
    static func sing(trip: TravelState, user: User, db: any Database, bot: TGBot, lingo: Lingo) async {
        let locale = user.locale
        guard let carolId = trip.carolId,
              let carol = try? await EventCarol.find(carolId, on: db),
              let event = EventCatalog.find(carol.eventId), let dto = event.dto.carols else {
            try? await trip.delete(on: db)
            return
        }
        // The carol's one ending (the review of 2026-12-04): a turn-back that
        // got there first owns it, and walked the caroler back already.
        guard (try? await claimGoing(carolId, as: .missed, on: db)) == true else { return }
        // A carol counts on the day it is sung: one set out before 12:00 and
        // sung after it is the new day's — the window's count and the caroler's
        // (the review of 2026-12-04).
        let today = GameDay.stamp()
        carol.day = today
        let keys = event.keys
        let host = try? await User.find(carol.$host.id, on: db)
        let estate = host?.estateName ?? ""
        var lines: [String] = []
        // The window: one statement takes a portion and counts the carol, or
        // finds it dark or full.
        var portionsLeft: Int?
        var windowCarols = 0
        if let sql = db as? any SQLDatabase, let window = try? await window(of: carol.$host.id, eventId: event.id, on: db),
           let windowId = window.id {
            let rows = try? await sql.raw("""
                UPDATE event_windows SET portions = portions - 1,
                  carols_today = CASE WHEN day = \(bind: today) THEN carols_today + 1 ELSE 1 END,
                  day = \(bind: today)
                WHERE id = \(bind: windowId) AND portions > 0
                  AND (day <> \(bind: today) OR carols_today < \(bind: dto.windowDailyCarols))
                RETURNING portions, carols_today
                """).all()
            portionsLeft = try? rows?.first?.decode(column: "portions", as: Int.self)
            windowCarols = (try? rows?.first?.decode(column: "carols_today", as: Int.self)) ?? 0
        }
        let plot = try? await Plot.query(on: db).filter(\.$user.$id == carol.$host.id)
            .filter(\.$slotIndex == carol.plotSlot).first()
        if let host, portionsLeft != nil, let plot, let plotId = plot.id {
            // The carol: the plot's bonus (one statement), the host's light.
            let parts = bonus(for: plot, dto: dto)
            let first = parts.first?.amount ?? 0
            let second = parts.count > 1 ? parts[1].amount : 0
            if let sql = db as? any SQLDatabase {
                try? await sql.raw("""
                    UPDATE plots SET carol_bonus = COALESCE(carol_bonus, 0) + \(bind: first),
                      carol_bonus_second = COALESCE(carol_bonus_second, 0) + \(bind: second)
                    WHERE id = \(bind: plotId)
                    """).run()
            }
            carol.status = EventCarol.Status.pending.rawValue
            try? await carol.save(on: db)
            let hostTotal = (try? await EventLight.add(dto.hostLight, userId: carol.$host.id, eventId: event.id, on: db)) ?? 0
            let bonusText = bonusLabel(parts)
            // The caroler's line names the manor and stops (2026-12-06, the
            // owner); what grew is the host's news.
            lines.append("🎶 " + lingo.localize(keys.carolDone, locale: locale, interpolations: ["estate": estate]))
            // Paid at the carol (2026-12-20, the owner): the host's «Подякувати» /
            // «Обдарувати» are gone, and the 🌟 and the kutia come at once, in
            // this message. A payment that fails leaves the carol `pending`, so
            // the 12:00 sweep pays it as before.
            if let receipt = await credit(carol, status: .sung, hostNick: TelegramHTML.escaped(host.nickname ?? ""),
                                          estate: TelegramHTML.escaped(estate), db: db, bot: bot, lingo: lingo,
                                          announce: false) {
                lines.append(receipt)
            }
            let made = (try? await carolsToday(carol.$caroler.id, eventId: event.id, today: carol.day, on: db)) ?? 0
            let left = max(0, dto.carolerDailyCarols - made)
            lines.append(left > 0
                ? lingo.localize(keys.carolDoneLeft, count: left, locale: locale, interpolations: ["n": "\(left)"])
                : lingo.localize(keys.carolDoneNone, locale: locale))
            lines.append(lingo.localize(keys.carolDoneBack, locale: locale))
            // The day's first carol names the deer's km (О4).
            if made == 1, let deer = await ExplorationController.deerOut(user, on: db) {
                lines.append("🦌 " + lingo.localize(deer.event.keys.deerHint, locale: locale,
                                                   interpolations: ["km": "\(deer.row.km)"]))
            }
            await sendHostMessage(caroler: user, host: host, plot: plot, bonusText: bonusText,
                                  portionsLeft: portionsLeft ?? 0, windowCarols: windowCarols, hostTotal: hostTotal,
                                  event: event, dto: dto, bot: bot, lingo: lingo)
        } else {
            carol.status = EventCarol.Status.missed.rawValue
            try? await carol.save(on: db)
            // A caroler who stood at the window while it went out reads a line of
            // his own (2026-12-06, the owner's pick); «Поки ви йшли…» is the road's.
            lines.append("🎶 " + (trip.carolLeg == "window"
                ? lingo.localize(keys.carolWindowGoneWaiting, locale: locale)
                : lingo.localize(keys.carolWindowGone, locale: locale, interpolations: ["estate": estate])))
        }
        // The road back: a trip of its own, the same crossing.
        let crossing = trip.crossingSeconds ?? TravelService.travelSeconds
        if let back = try? await TravelState.begin(for: user, destination: .capital,
                                                   endsAt: Date().addingTimeInterval(crossing),
                                                   crossingSeconds: crossing, on: db) {
            back.carolId = carol.id
            back.carolLeg = "back"
            try? await back.save(on: db)
            TravelService.scheduleArrival(stateId: back.id, endsAt: back.endsAt, db: db, bot: bot, lingo: lingo)
        }
        _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(user.telegramId),
                                                                   text: lines.joined(separator: "\n"), parseMode: .html))
    }

    /// The host's message: who sang, what grew, the light and the bowl (К12).
    private static func sendHostMessage(caroler: User, host: User, plot: Plot, bonusText: String,
                                        portionsLeft: Int, windowCarols: Int, hostTotal: Int, event: GameEvent,
                                        dto: EventCarolsDTO, bot: TGBot, lingo: Lingo) async {
        let locale = host.locale
        let keys = event.keys
        let nick = TelegramHTML.escaped(caroler.nickname ?? "")
        let lines = [
            "🎶 " + lingo.localize(keys.carolHostCame, locale: locale, interpolations: [
                "nick": nick, "plot": plotNameAccusative(plot, lingo: lingo, locale: locale), "bonus": bonusText,
            ]),
            "🌟 " + lingo.localize(keys.lightGain, locale: locale,
                                  interpolations: ["n": "\(dto.hostLight)", "total": "🌟 \(hostTotal)"])
                + " " + lingo.localize(keys.carolHostBowlLeft, locale: locale, interpolations: ["bowl": "🥣 \(portionsLeft)"]),
        ]
        // News only since 2026-12-20 (the owner): no «Подякувати» / «Обдарувати»
        // — the caroler is paid at the carol.
        _ = try? await bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(host.telegramId), text: lines.joined(separator: "\n"), parseMode: .html))
        if portionsLeft == 0 {
            var empty = "🕯 " + lingo.localize(keys.windowEmpty, locale: locale)
            // A bowl begun yesterday can empty with a carol of today still to
            // come: then the button is back. With the day's carols done it is
            // not before 12:00 (2026-12-24, the owner) — unsaid on the last day.
            if CarolMath.canLight(portions: 0, carolsToday: windowCarols, dailyCarols: dto.windowDailyCarols) {
                empty += " " + lingo.localize(keys.windowEmptyAgain, locale: locale)
            } else if opensAgainAtNoon(event) {
                empty += " " + lingo.localize(keys.windowEmptyDone, locale: locale)
            }
            _ = try? await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(host.telegramId), text: empty, parseMode: .html))
        }
    }

    /// «🥣 Кутя, 🌟 світло».
    static func rewardParts(event: GameEvent, dto: EventCarolsDTO, lingo: Lingo, locale: String) -> String {
        let kutia = ItemCatalog.find(dto.kutiaItemId)
        let name = (kutia?.icon.map { "\($0) " } ?? "")
            + (kutia.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: 1), locale: locale) } ?? dto.kutiaItemId)
        return name + ", 🌟 " + lingo.localize(event.keys.lightWord, locale: locale)
    }

    // MARK: - The caroler is paid

    /// The caroler's 🌟 and kutia for `carol` — at the carol (`sung`, since
    /// 2026-12-20) or, for one the carol could not pay, at 12:00 / the farewell
    /// (`auto`). Once: the row's `credited_at` is written in the same
    /// transaction. Returns the receipt — sent to the caroler when `announce`,
    /// handed back to go into the carol's own message when not; nil when
    /// nothing was paid.
    @discardableResult
    static func credit(_ carol: EventCarol, status: EventCarol.Status, hostNick: String, estate: String,
                       db: any Database, bot: TGBot, lingo: Lingo, announce: Bool = true) async -> String? {
        guard carol.creditedAt == nil, let event = EventCatalog.find(carol.eventId), let dto = event.dto.carols,
              let caroler = try? await User.find(carol.$caroler.id, on: db) else { return nil }
        let live = await sessionCache.peek(telegramId: caroler.telegramId) ?? caroler
        let locale = live.locale
        let keys = event.keys
        var kutiaPlace: String?   // "warehouse", "bag", nil (lost)
        do {
            if try await WarehouseService.capForLevel(live.estateLevel)
                - WarehouseService.slotsUsed(for: live, on: db) >= 1 {
                kutiaPlace = "warehouse"
            } else if try await InventoryEntry.canAccept(dto.kutiaItemId, quantity: 1, for: live, on: db) {
                kutiaPlace = "bag"
            }
        } catch {}
        let place = kutiaPlace
        do {
            try await db.transaction { tx in
                guard let fresh = try await EventCarol.find(carol.id, on: tx), fresh.creditedAt == nil else {
                    throw CarolError.alreadyPaid
                }
                fresh.status = status.rawValue
                fresh.creditedAt = Date()
                try await fresh.save(on: tx)
                if place == "warehouse" {
                    try await WarehouseEntry.add(dto.kutiaItemId, quantity: 1, to: live, on: tx)
                } else if place == "bag" {
                    try await InventoryEntry.add(dto.kutiaItemId, quantity: 1, to: live, on: tx)
                }
            }
        } catch {
            return nil
        }
        carol.creditedAt = Date()
        carol.status = status.rawValue
        // A kutia put in the bag of a walk under way joins its haul.
        if kutiaPlace == "bag", let state = try? await ExplorationState.current(for: live, on: db), state.mode == .active {
            state.recordHaul { $0.take(dto.kutiaItemId, quantity: 1) }
            try? await state.save(on: db)
        }
        guard let userId = live.id else { return nil }
        let total = (try? await EventLight.add(dto.carolerLight, userId: userId, eventId: event.id, on: db)) ?? 0
        let parts = rewardParts(event: event, dto: dto, lingo: lingo, locale: locale)
        let values: [String: Any] = ["nick": hostNick, "estate": estate, "parts": parts, "total": "🌟 \(total)"]
        var text = status == .sung
            ? "🌟 " + lingo.localize(keys.carolDoneReward, locale: locale, interpolations: values)
            : "🌟 " + lingo.localize(keys.carolAuto, locale: locale, interpolations: values)
        if kutiaPlace == nil { text += "\n🥣 " + lingo.localize(keys.carolKutiaLost, locale: locale) }
        if announce {
            _ = try? await bot.sendMessage(params: TGSendMessageParams(chatId: .chat(live.telegramId), text: text,
                                                                       parseMode: .html))
        }
        return text
    }

    /// «🥚 Качине яйце ×3».
    static func itemCount(_ itemId: String, _ quantity: Int, lingo: Lingo, locale: String) -> String {
        let item = ItemCatalog.find(itemId)
        let name = (item?.icon.map { "\($0) " } ?? "")
            + (item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: 1), locale: locale) } ?? itemId)
        return "\(name) ×\(quantity)"
    }

    // MARK: - 12:00 and the farewell

    /// Every carol still unpaid from an earlier game day (or, with `all`, every
    /// one) is paid as `auto` — since 2026-12-20 only a carol whose payment
    /// failed at the carol — and the host's buttons of a carol sung before
    /// that change close (К15).
    static func settle(all: Bool = false, db: any Database, bot: TGBot, lingo: Lingo) async {
        let today = GameDay.stamp()
        var query = EventCarol.query(on: db).filter(\.$status == EventCarol.Status.pending.rawValue)
            .filter(\.$creditedAt == nil)
        if !all { query = query.filter(\.$day < today) }
        guard let due = try? await query.all() else { return }
        for carol in due {
            guard let event = EventCatalog.find(carol.eventId),
                  let host = try? await User.find(carol.$host.id, on: db),
                  let caroler = try? await User.find(carol.$caroler.id, on: db) else { continue }
            let hostNick = TelegramHTML.escaped(host.nickname ?? "")
            await credit(carol, status: .auto, hostNick: hostNick, estate: TelegramHTML.escaped(host.estateName ?? ""),
                         db: db, bot: bot, lingo: lingo)
            if let messageId = carol.hostMessageId, let dto = event.dto.carols {
                let parts = rewardParts(event: event, dto: dto, lingo: lingo, locale: host.locale)
                let text = "⌛ " + lingo.localize(event.keys.carolHostAuto, locale: host.locale, interpolations: [
                    "nick": TelegramHTML.escaped(caroler.nickname ?? ""), "parts": parts,
                ])
                await editScreen(chatId: .chat(host.telegramId), messageId: messageId, isPhoto: false, text: text,
                                 replyMarkup: nil, bot: bot)
            }
        }
    }

    /// The farewell: every carol paid, and every bowl's leftover back to its
    /// host's warehouse as its items, one of each a portion, up to the cap (К18).
    static func closeHoliday(_ event: GameEvent, db: any Database, bot: TGBot, lingo: Lingo) async {
        await settle(all: true, db: db, bot: bot, lingo: lingo)
        guard let dto = event.dto.carols,
              let windows = try? await EventWindow.query(on: db).filter(\.$eventId == event.id)
                .filter(\.$portions > 0).with(\.$user).all() else { return }
        for window in windows {
            let host = await sessionCache.peek(telegramId: window.user.telegramId) ?? window.user
            let portions = window.portions
            var room = WarehouseService.capForLevel(host.estateLevel)
                - ((try? await WarehouseService.slotsUsed(for: host, on: db)) ?? 0)
            var back: [String] = []
            for input in dto.bowlInputs {
                let amount = min(portions, max(0, room))
                guard amount > 0 else { continue }
                try? await WarehouseEntry.add(input.itemId, quantity: amount, to: host, on: db)
                room -= amount
                back.append(itemCount(input.itemId, amount, lingo: lingo, locale: host.locale))
            }
            window.portions = 0
            try? await window.save(on: db)
            guard !back.isEmpty else { continue }
            _ = try? await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(host.telegramId),
                text: "🕯 " + lingo.localize(event.keys.windowClosed, locale: host.locale,
                                             interpolations: ["parts": back.joined(separator: ", ")]),
                parseMode: .html))
        }
    }
}

enum CarolError: Error { case stockMoved, alreadyPaid }
