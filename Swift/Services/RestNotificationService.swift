//
//  RestNotificationService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 09.09.2026.
//
//  The watchman for the things that finish while nobody is looking.
//
//  HP regeneration is computed LAZILY, on interaction (`HealingService.tick`
//  runs before every dispatch), which means the instant a player reaches full
//  HP has no observer: the arithmetic that discovers it only runs when they
//  come back — by which time the news is stale. Same shape for the fortune
//  teller's next card and the 12:00 job rollover: both are moments that pass
//  with the app closed.
//
//  So this is one `Task.detached` that wakes every `restSweepInterval`
//  seconds and asks four questions of the players it loads. The fourth
//  (2026-10-04) is a task that became ready — a decree complete, a taken job
//  ready to hand in — which a player asked to be told about: nothing said so
//  except the journal they had to think of opening. A fifth (2026-10-11) asks
//  the database rather than the players: zlatnyks the owner credited by hand,
//  which no tap of the player's made, so nothing else would mention them.
//  The pattern is `PlotProductionService`'s, for its reason: one query plus a
//  few row updates per tick, rather than one sleeping task per player, which
//  would multiply with the roster.
//
//  Each notification needs to fire ONCE. Three of them carry a flag for it —
//  `fortuneReadyNotified`, `questRolloverStamp`, and the ready markers on the
//  progress rows (`QuestProgress.readyNotified`,
//  `KingProgress.readyNotifiedIndex`) — and HP carries an in-memory mark
//  instead (`RestedToFull`): the tick that makes a fill notes it, and the
//  sweep that announces it takes it.
//

import Fluent
import SQLKit
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

public enum RestNotificationService {

    /// How often the watchman wakes. `tuning/time.json` → `realTime`, next to
    /// the tavern and trade sweeps: a polling cadence, never scaled by
    /// `time.scale`.
    public static var sweepInterval: TimeInterval {
        Catalogs.current.tuningTime.realTime.restSweepInterval
    }

    /// How long a registration step stands before its one reminder
    /// (2026-12-16): `tuning/time.json` → `realTime`, never scaled.
    public static var registrationNudgeAfter: TimeInterval {
        Catalogs.current.tuningTime.realTime.registrationNudgeAfter
    }

    public static func startSweeper(on db: any Database, bot: TGBot, lingo: Lingo) {
        Task.detached {
            while true {
                do {
                    try await tick(on: db, bot: bot, lingo: lingo)
                } catch {
                    // Swallow — a transient DB blip must not kill the watchman.
                }
                try? await Task.sleep(nanoseconds: UInt64(sweepInterval * 1_000_000_000))
            }
        }
    }

    /// One pass over the players a notification could be owed to.
    public static func tick(on db: any Database, bot: TGBot, lingo: Lingo, now: Date = Date()) async throws {
        // Ahead of everything else: the accounts it visits are exactly the ones
        // the rest of the sweep leaves alone.
        await nudgeStalledRegistrations(db: db, bot: bot, lingo: lingo, now: now)
        // Registration is not a state to be notified in: the account has no
        // nickname, no estate and nothing to come back to yet.
        let users = try await User.query(on: db)
            .filter(\.$routerName, .notEqual, Controllers.registration.routerName)
            .all()
        guard users.isEmpty == false else { return }

        // One query for everyone out on the trail, rather than one per player:
        // an expedition suspends resting, and the watchman must not undo that.
        let onTheTrail = Set(try await ExplorationState.query(on: db).all().compactMap { $0.$user.id })
        // Same shape for the road. Resting is a place (2026-09-10), and the
        // sweep has to apply the same rule the dispatcher does or it would
        // heal — and then announce — the players it is meant to leave alone.
        let onTheRoad = Set(try await TravelState.query(on: db).all().compactMap { $0.$user.id })
        // Every rest that topped out since the last sweep, the players' own
        // taps included. Taken once, here, so a fill this sweep does not visit
        // (an account still in registration) is dropped, not announced later.
        let restedSinceLastSweep = await RestedToFull.shared.takeAll()

        for row in users {
            // Mutate the instance the dispatcher is holding, if there is one: a
            // copy of our own would write the fields it touches from values
            // read before the player's last tap, and `saveAndCache` would
            // install it as the session — undoing the tap made a second ago.
            let user = await sessionCache.peek(telegramId: row.telegramId) ?? row
            guard let userId = user.id else { continue }
            let canRest = HealingService.canRest(user,
                                                 inExpedition: onTheTrail.contains(userId),
                                                 onTheRoad: onTheRoad.contains(userId))
            await notifyFullHp(user: user, canRest: canRest,
                               filledSinceLastSweep: restedSinceLastSweep.contains(userId),
                               db: db, bot: bot, lingo: lingo)
            // The cards and the new day can fall on the same minute: a card
            // drawn between noon and 06:00 is ready again at the next 12:00,
            // the rollover's own minute. Then they are ONE message, cards first
            // (the owner's pick, 2026-10-09) — one push, not two in a row.
            let fortune = await fortuneReadyLine(user: user, db: db, lingo: lingo, now: now)
            let rollover = await questRolloverLine(user: user, db: db, lingo: lingo, now: now)
            let news = [fortune, rollover].compactMap { $0 }
            if news.isEmpty == false {
                await push(news.joined(separator: "\n"), to: user, bot: bot)
            }
            await notifyTasksReady(user: user, db: db, bot: bot, lingo: lingo)
        }
        await notifyZlatnyksCredited(db: db, bot: bot, lingo: lingo)
        // The invite-a-friend programme (2026-12-05): milestones newly reached.
        await ReferralService.sweep(db: db, bot: bot, lingo: lingo)
        await notifyEvents(users: users, db: db, bot: bot, lingo: lingo, now: now)
        // The Christmas carols (2026-12-03): a carol from an earlier game day
        // that its host never answered is paid now, and the host's buttons go.
        await CarolService.settle(db: db, bot: bot, lingo: lingo)
        await settleWagons(db: db, bot: bot, lingo: lingo, now: now)
        await announceEndedHorses(db: db, bot: bot, lingo: lingo, now: now)
    }

    // MARK: - A stalled registration (2026-12-16)

    /// One reminder per account whose registration step has stood
    /// `registrationNudgeAfter` (the owner, after the 12-16 read: 30 of 86
    /// accounts stood somewhere in it, five of them in the middle of the dog
    /// fight). Its line names the step (`RegistrationNudge.key`), its
    /// «▶️ Продовжити» shows the step again — mid-fight, the fight.
    ///
    /// The marker is written BEFORE the push, by a one-column update only an
    /// unmarked row passes — never a row save, which could write a stale copy
    /// over the player's own tap — so it goes once, whatever happens to the
    /// message. A blocked bot answers 403 and the account is not asked again.
    private static func nudgeStalledRegistrations(db: any Database, bot: TGBot, lingo: Lingo, now: Date) async {
        guard let sql = db as? any SQLDatabase else { return }
        let after = registrationNudgeAfter
        let cutoff: Date? = now.addingTimeInterval(-after)
        guard let rows = try? await User.query(on: db)
            .filter(\.$registrationStep < User.registrationDoneStep)
            .filter(\.$registrationNudgedAt == nil)
            .filter(\.$registrationStepAt <= cutoff)
            .all() else { return }
        for row in rows {
            guard let id = row.id,
                  RegistrationNudge.isDue(step: row.registrationStep, doneStep: User.registrationDoneStep,
                                          stepAt: row.registrationStepAt, nudgedAt: row.registrationNudgedAt,
                                          now: now, after: after),
                  let key = RegistrationNudge.key(forStep: row.registrationStep) else { continue }
            let marked = try? await sql.raw("""
                UPDATE users SET registration_nudged_at = \(bind: now)
                 WHERE id = \(bind: id) AND registration_nudged_at IS NULL
                RETURNING id
                """).first()
            guard marked != nil else { continue }
            let button = TGInlineKeyboardButton(text: lingo.localize("registration.nudge.resume", locale: row.locale),
                                                callbackData: RegistrationNudge.resumeCallback)
            do {
                _ = try await bot.sendMessage(params: TGSendMessageParams(
                    chatId: .chat(row.telegramId),
                    text: widenedForButtons(lingo.localize(key, locale: row.locale), .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[button]]))),
                    parseMode: .html,
                    replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[button]]))
                ))
                appState?.logger.info("[REG] \(row.telegramId) reminded at step \(row.registrationStep)")
            } catch {
                appState?.logger.info("[REG] \(row.telegramId) reminder at step \(row.registrationStep) not delivered: \(error)")
            }
        }
    }

    // MARK: - The wagon's end (2026-11-08)

    /// A hire that has run out (`spec-wagon.md` §3.5): the carter takes the
    /// cargo into the warehouse up to its cap, and the player is told once —
    /// the settlement's marker is written in the delivery's own transaction,
    /// before this push. What did not fit moves in on later sweeps, quietly, as
    /// room appears.
    private static func settleWagons(db: any Database, bot: TGBot, lingo: Lingo, now: Date) async {
        if let settled = try? await WagonService.settleEnded(on: db, now: now) {
            for done in settled {
                // A hire that ended as the Brychka names it (`spec-brychka.md` §3.6).
                var lines = ["\(WagonDisplay.icon) " + lingo.localize(done.brychka ? "brychka.ended.notice" : "wagon.ended.notice",
                                                                    locale: done.locale)]
                if done.moved > 0 {
                    lines.append(lingo.localize("wagon.ended.delivered", count: done.moved, locale: done.locale,
                                                interpolations: ["count": "\(done.moved)"]))
                }
                if done.left > 0 {
                    lines.append(lingo.localize("wagon.ended.left", count: done.left, locale: done.locale,
                                                interpolations: ["count": "\(done.left)"]))
                }
                await push(lines.joined(separator: " "), toChat: done.telegramId, bot: bot)
            }
        }
        try? await WagonService.settleRemainders(on: db, now: now)
    }

    // MARK: - The Rysak's end (2026-11-09)

    /// A hire that has run out (`spec-horse.md` §3.5): one line, once. The
    /// marker is written before this push; a hire moves no goods, so there is
    /// nothing else to settle.
    private static func announceEndedHorses(db: any Database, bot: TGBot, lingo: Lingo, now: Date) async {
        guard let ended = try? await HorseService.announceEnded(on: db, now: now) else { return }
        for done in ended {
            // A hire that ended as the Skakun names it (`spec-skakun.md` §3.7).
            await push(done.skakun
                       ? "\(HorseDisplay.skakunIcon) " + lingo.localize("skakun.ended.notice", locale: done.locale)
                       : "\(HorseDisplay.icon) " + lingo.localize("horse.ended.notice", locale: done.locale),
                       toChat: done.telegramId, bot: bot)
        }
    }

    // MARK: - Full HP

    /// Advance the rest clock, and announce a rest that topped out — once,
    /// within a sweep of the fill, whichever call made it.
    ///
    /// The regen itself goes through `HealingService.tick`, never a second
    /// copy of the arithmetic — so the watchman and the player's next tap can
    /// only ever agree. Until 2026-10-08 only a fill this sweep made was
    /// announced, on the theory that a player who fills up while tapping is
    /// looking at the number; most estate screens show no HP, and a new player
    /// waiting to heal taps around exactly there. `filledSinceLastSweep` is the
    /// tick's own record of the fills it made between sweeps (`RestedToFull`).
    ///
    /// Only while the player can still rest: one who topped out and walked
    /// straight out of the gate is not told about a rest already left behind.
    private static func notifyFullHp(user: User, canRest: Bool, filledSinceLastSweep: Bool,
                                     db: any Database, bot: TGBot, lingo: Lingo) async {
        var filled = filledSinceLastSweep
        if canRest, user.hp < user.effectiveMaxHp,
           (try? await HealingService.tick(user, canRest: canRest, on: db)) != nil,
           user.hp >= user.effectiveMaxHp {
            // This sweep's own fill. The tick noted it too, and that mark is
            // this same notice — taken now, or the next sweep repeats it.
            if let userId = user.id { _ = await RestedToFull.shared.take(userId) }
            filled = true
        }
        guard filled, canRest, user.hp >= user.effectiveMaxHp else { return }

        let locale = user.locale
        let body = lingo.localize("rest.full.notification", locale: locale, interpolations: [
            "hp": "\(user.hp)/\(user.effectiveMaxHp)"
        ])
        let vigor = lingo.localize("rest.full.vigor", locale: locale, interpolations: [
            "vigor": "\(user.vigor)/\(user.maxVigor)"
        ])
        await push("❤️ \(body)\n🍖 \(vigor)", to: user, bot: bot)
    }

    // MARK: - The cards are ready

    /// «Карти знову готові», once per draw, the moment the next card may be
    /// drawn (`User.fortuneAvailableAt`) — or nil. Returns the line rather
    /// than sending it: the caller joins it with the 12:00 rollover's when
    /// both fall in one sweep. The flag is written either way, as before: the
    /// push is best-effort and a blocked chat must not repeat it every minute.
    private static func fortuneReadyLine(user: User, db: any Database, lingo: Lingo, now: Date) async -> String? {
        guard user.lastFortuneDrawAt != nil, user.fortuneReadyNotified == false else { return nil }
        guard user.fortuneCooldownRemaining(now: now) == nil else { return nil }

        user.fortuneReadyNotified = true
        try? await user.saveAndCache(in: db)
        return "🔮 " + lingo.localize("fortune.ready.notification", locale: user.locale)
    }

    // MARK: - The board turned over

    /// The day rolls at 12:00 Kyiv and the three boards get new offers. Worth
    /// saying out loud since 2026-09-07, when a job stopped being handed out
    /// and started having to be TAKEN at the NPC: a player who never walks
    /// into town now loses the day rather than merely the trip.
    ///
    /// The stamp is the guard. A brand-new account is stamped without a
    /// message — it has not missed anything yet. Returns the line, like the
    /// cards' (see the caller), or nil.
    private static func questRolloverLine(user: User, db: any Database, lingo: Lingo, now: Date) async -> String? {
        let stamp = GameDay.stamp(now)
        guard user.questRolloverStamp != stamp else { return nil }
        let firstEverStamp = user.questRolloverStamp == nil

        user.questRolloverStamp = stamp
        try? await user.saveAndCache(in: db)
        guard firstEverStamp == false else { return nil }

        var body = lingo.localize("quest.rollover.notification", locale: user.locale)
        var icon = "📜"
        // A holiday's day reads its own text (2026-10-29) — the same news, the
        // boards included, told as the day it is.
        if let (event, day) = EventCatalog.rollover(onDay: stamp) {
            var values = EventNoticeText.timeValues(event, lingo: lingo, locale: user.locale)
            values["flask"] = await EventNoticeText.flaskSentence(event, for: user, db: db, lingo: lingo)
            body = lingo.localize(event.keys.rollover(day.id), locale: user.locale, interpolations: values)
            icon = day.icon
        }
        // Since 2026-09-19 a taken job survives the rollover and holds that
        // NPC's new offer back, so "new jobs on every board" needs qualifying
        // for a player who has one.
        if (try? await QuestService.hasCarriedJob(for: user, on: db, now: now)) == true {
            body += " " + lingo.localize("quest.rollover.locked", locale: user.locale)
        }
        // The Christmas event's wolf cub (2026-12-03, `event-christmas-2026.md`
        // §4.5): the reminder rides on this message, never a push of its own.
        if let cubLines = await cubRolloverLines(user: user, db: db, lingo: lingo, now: now) {
            body += "\n" + cubLines
        }
        // The deer, a new km every day until it is shot (part 2, О2).
        if let deer = await ExplorationController.deerToday(user, on: db, now: now), !deer.row.shot {
            body += "\n🦌 " + lingo.localize(deer.event.keys.deerDaily, locale: user.locale)
        }
        return "\(icon) \(body)"
    }

    /// The cub's lines for the 12:00 message while its holiday is open: the
    /// stage that begins today, then «waiting by the stove, hungry» — or, with
    /// no cub yet, that the sign still waits in the forest. The sweep runs once
    /// a minute, so a cub fed right after 12:00 is not called hungry.
    private static func cubRolloverLines(user: User, db: any Database, lingo: Lingo, now: Date) async -> String? {
        guard let event = EventCatalog.openCub(at: now) else { return nil }
        let keys = event.keys
        let stamp = GameDay.stamp(now)
        guard let cub = try? await EventCub.find(for: user, eventId: event.id, on: db),
              let plan = event.cubSchedule(foundStamp: cub.foundDay),
              let today = event.cubDay(ofStamp: stamp) else {
            return "🐾 " + lingo.localize(keys.cubDailyUnfound, locale: user.locale)
        }
        let stage = plan.stage(onDay: today)
        var lines: [String] = []
        if let starting = plan.stageStarting(onDay: today) {
            lines.append("🐺 " + lingo.localize(keys.cubStageNews(starting), locale: user.locale))
        }
        if cub.fedDay != stamp {
            lines.append("🐺 " + lingo.localize(keys.cubDaily(wolf: stage == .wolf), locale: user.locale))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    // MARK: - A task is ready

    /// A decree complete or a taken job ready to hand in, not announced yet.
    /// One message for however many turned ready since the last sweep, and it
    /// names none of them — the owner's pick (2026-10-04): it sends the player
    /// to the journal, which says what is ready and where to take it.
    ///
    /// Anywhere, the forest included: a delivery usually completes out there,
    /// and that is when knowing helps. Readiness is each board's own test
    /// (`KingService.standing`, `QuestService.liveDone`), so the notice cannot
    /// announce what the palace or the NPC would then refuse.
    ///
    /// The markers are written BEFORE the push and the push waits on them: a
    /// notice the sweep could not record would repeat every minute.
    private static func notifyTasksReady(user: User, db: any Database, bot: TGBot, lingo: Lingo) async {
        let decree = try? await KingService.readyUnannounced(for: user, on: db)
        let jobs = (try? await QuestService.readyUnannounced(for: user, on: db)) ?? []
        let count = (decree == nil ? 0 : 1) + jobs.count
        guard count > 0 else { return }

        do {
            if let decree { try await KingService.markAnnounced(decree, on: db) }
            try await QuestService.markAnnounced(jobs, on: db)
        } catch {
            return
        }
        let key = count == 1 ? "journal.ready.single" : "journal.ready.several"
        await push("📓 " + lingo.localize(key, locale: user.locale), to: user, bot: bot)
    }

    // MARK: - Zlatnyks credited

    /// «🟡 Вам нараховано 100 златників. Тепер у вас 110.» — once per change
    /// to the balance the owner makes in DBeaver, within a sweep of the edit.
    /// One query for the whole roster, and usually no rows: `ZlatnykService`
    /// reads the column the session cache never holds.
    ///
    /// The marker is written BEFORE the push, as the tasks' markers are: a
    /// notice the sweep could not record would repeat every minute. A
    /// correction downward is recorded and not announced.
    private static func notifyZlatnyksCredited(db: any Database, bot: TGBot, lingo: Lingo) async {
        // A wipe's carry-over registration could not claim (2026-12-04,
        // `spec-stars.md` §4.8) lands here first, so this sweep announces it.
        do {
            try await StarShopService.claimAllCarryovers(on: db)
        } catch {
            appState?.logger.error("[STARS] the sweep's carry-over claim failed: \(error)")
        }
        guard let changes = try? await ZlatnykService.unannounced(on: db) else { return }
        for change in changes {
            do {
                try await ZlatnykService.markAnnounced(change, on: db)
            } catch {
                continue
            }
            guard change.credited > 0 else { continue }
            let text = lingo.localize("zlatnyk.credited", count: change.credited, locale: change.locale,
                                      interpolations: ["amount": change.credited, "balance": change.balance])
            await push("🟡 " + text, toChat: change.telegramId, bot: bot)
        }
    }

    // MARK: - Sending

    /// Best-effort: a blocked bot or a closed chat must not stop the sweep for
    /// everyone behind this player in the loop.
    static func push(_ text: String, to user: User, bot: TGBot) async {
        await push(text, toChat: user.telegramId, bot: bot)
    }

    private static func push(_ text: String, toChat telegramId: Int64, bot: TGBot) async {
        _ = try? await bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(telegramId),
            text: text,
            parseMode: .html
        ))
    }
}
