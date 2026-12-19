//
//  TravelService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.05.2026.
//
//  Phase 6.0 — the road between estate and capital. Once started, the player
//  is locked in until the timer elapses (no cancel — see plan-mode design
//  discussion). On arrival the service flips `User.location`, deletes the
//  `TravelState` row, and pushes a notification to the user's chat.
//
//  Mirrors the `PassiveExpeditionService` pattern (Task.detached + sleep,
//  `rescheduleInflight` on bot restart) but lighter — a single shot, no
//  per-step rolls, no inventory simulation. The body never blocks the
//  dispatcher: every wait happens off the request thread.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

public enum TravelService {

    /// How many minutes a single one-way trip takes.
    /// `tuning/time.json` → `gameTime.travelMinutes`.
    public static var travelMinutes: Int { Catalogs.current.tuningTime.gameTime.travelMinutes }

    /// Wall-clock seconds per one-way trip, compressed by `time.scale`.
    /// At scale 1 a "minute" is a minute; at the dev bundle's 60 it is a second.
    public static var travelSeconds: TimeInterval {
        return Double(travelMinutes) * 60.0 / Catalogs.current.timeScale
    }

    /// The crossing a trip set out now would take: the road's own, the slower
    /// one while a hired wagon rides along (2026-11-08, the owner: three
    /// minutes, not two — `stable.json` → `travelMinutes`), or the Rysak's while
    /// its hire runs and no wagon rides along (2026-11-09, `spec-horse.md`). A
    /// wagon left at home slows nothing, and a player with a Rysak may have no
    /// wagon row at all.
    public static func crossingSeconds(for user: User, on db: any Database, now: Date = Date()) async throws -> TimeInterval {
        guard let userId = user.id else { return travelSeconds }
        let wagon = try await WagonService.wagon(for: userId, on: db)
        let ridesAlong = wagon.map { WagonMath.ridesAlong(running: $0.isRunning(at: now), leftHome: $0.leftHome) } ?? false
        // The Rysak's, or the Skakun's while its part runs (2026-12-17, `spec-skakun.md` §3.1).
        let rides = HorseService.rides(try await HorseService.status(for: user, on: db, now: now), now: now)
        // The Brychka (2026-12-17, `spec-brychka.md` §3.3): its own crossing
        // while its part of the clock runs and the wagon rides along.
        let brychka = wagon?.isFast(at: now) == true ? BrychkaCatalog.travelSeconds : nil
        return WagonMath.crossing(road: travelSeconds, wagon: WagonCatalog.travelSeconds, ridesAlong: ridesAlong,
                                  horse: rides.horse, brychka: brychka, skakun: rides.skakun)
    }

    // MARK: - Start

    public enum StartFailure: Error, Sendable {
        case alreadyTraveling
        case dead
        case onExpedition
        case alreadyAtDestination
    }

    /// Begin a trip in the given direction. Validates guards (HP > 0, not
    /// already traveling, not on expedition, not already at destination),
    /// persists the `TravelState`, and arms a background task that flips
    /// `User.location` + pushes an arrival notification when the timer expires.
    ///
    /// Vigor is not a guard (2026-10-08). The road costs none, and the refusal
    /// at 0 was written in May, when Vigor still came back on its own clock.
    /// Since Phase 8E it does not, so the guard locked a starving player out of
    /// the capital — the Trader's food, and the jobs and decrees that pay Vigor
    /// — and, once there, kept them from coming home.
    ///
    /// `leavingWagon` is the answer at the estate's door («🐎 Верхи», §2.11).
    /// It decides both legs: the way back from town reads what it wrote.
    @discardableResult
    public static func start(
        for user: User,
        destination: TravelDestination,
        leavingWagon: Bool = false,
        on db: any Database,
        bot: TGBot,
        lingo: Lingo
    ) async throws -> TravelState {
        // Guards
        if try await TravelState.current(for: user, on: db) != nil {
            throw StartFailure.alreadyTraveling
        }
        if try await ExplorationState.current(for: user, on: db) != nil {
            throw StartFailure.onExpedition
        }
        if user.hp <= 0 { throw StartFailure.dead }
        if user.location == destination.rawValue { throw StartFailure.alreadyAtDestination }

        let now = Date()
        // Written at every departure from the estate, so a mark that outlived
        // its trip cannot decide this one.
        if destination == .capital, let userId = user.id {
            try await WagonService.setLeftHome(leavingWagon, userId: userId, on: db)
        }
        // Stamped on the row: the wagon's slower road while it rides along.
        let crossing = try await crossingSeconds(for: user, on: db, now: now)
        let endsAt = now.addingTimeInterval(crossing)
        let state = try await TravelState.begin(for: user, destination: destination, endsAt: endsAt,
                                                crossingSeconds: crossing, on: db)
        // Setting out stops the rest clock, the same way beginning an
        // expedition does. `tick` would clear it on the next interaction
        // anyway, but a trip is exactly the stretch a player can spend
        // tapping nothing — and the stamp is what makes the road cost time
        // rather than bank it.
        try await HealingService.suspendResting(user, on: db)
        scheduleArrival(stateId: state.id, endsAt: endsAt, db: db, bot: bot, lingo: lingo)
        return state
    }

    /// Turn around mid-trip: walk back the way already walked.
    ///
    /// The return leg is exactly as long as the elapsed part of the current
    /// one, so a player who sets out and changes their mind pays what the
    /// change of mind is worth and no more. Elapsed comes from
    /// `travelSeconds - remaining`, measured against `endsAt`. It read
    /// `createdAt` until 2026-09-11 — see the comment in the body for why that
    /// locates only a leg that began at an endpoint, and what it cost.
    ///
    /// The row is REPLACED, not edited: `TravelState.begin` deletes the old one
    /// and inserts a new id, and `arriveIfStillScheduled` looks its trip up by
    /// id — so the task still sleeping on the original arrival wakes, finds
    /// nothing, and returns. Editing in place would leave that task armed on the
    /// old clock and land the player early.
    ///
    /// Returns the new leg, or nil when there is no longer a trip to turn — the
    /// arrival can land in the gap between the tap and this call, since it runs
    /// outside the per-user dispatch chain.
    public static func turnBack(
        for user: User,
        on db: any Database,
        bot: TGBot,
        lingo: Lingo
    ) async throws -> TravelState? {
        guard let trip = try await TravelState.current(for: user, on: db) else { return nil }
        let now = Date()
        // A carol's road (2026-12-03): on the way there a turn-back drops the
        // carol and walks back to the capital; the road back is the capital's
        // already, so it does not turn.
        if trip.carolId != nil {
            if trip.carolLeg == "back" { return trip }
            // The carol's one ending: an arrival that got there first owns it
            // and set out on the road back (the review of 2026-12-04).
            if let carolId = trip.carolId, try await !CarolService.claimGoing(carolId, as: .missed, on: db) {
                return try await TravelState.current(for: user, on: db)
            }
            let crossing = trip.crossingSeconds ?? travelSeconds
            // At the window (2026-12-06) the whole road is behind: its row ends
            // at 12:00, not at the window, so `endsAt` cannot place the caroler.
            let atWindow = trip.carolLeg == "window"
            if atWindow { await CarolService.closeCard(of: user, bot: bot) }
            let walked = atWindow ? crossing : crossing - min(crossing, max(0, trip.endsAt.timeIntervalSince(now)))
            let state = try await TravelState.begin(for: user, destination: .capital,
                                                    endsAt: now.addingTimeInterval(walked),
                                                    crossingSeconds: crossing, on: db)
            // The carol's road back (the review of 2026-12-06): marked as one, so
            // a second «↩️» does not turn it into a 30-second road to the estate.
            state.carolId = trip.carolId
            state.carolLeg = "back"
            try await state.save(on: db)
            scheduleArrival(stateId: state.id, endsAt: state.endsAt, db: db, bot: bot, lingo: lingo)
            return state
        }
        // How far the player still is from the CURRENT destination — which is
        // what locates them on the road. `createdAt` cannot: it stamps when this
        // ROW was made, and a turn-back row is made in the MIDDLE of the road,
        // so its elapsed time measures how far the player has come back, not how
        // far they stand from either end. The two coincide only for a trip that
        // began at an endpoint, which is why one turn-back was right and the
        // second offered a two-minute road in five seconds — it read "walked
        // back for 5s" as "5s from the capital".
        //
        // `endsAt` is anchored to a destination, and a destination is always an
        // end, so it locates ANY row however it was made. The far end is then
        // just the crossing minus the near one. Clamped both ways: an arrival
        // owed while the bot was down reads as a negative remainder (the player
        // is at the far end, so walking back is the whole road), and no position
        // can be further than one crossing from either side.
        //
        // The crossing is the trip's own (2026-11-08): 3 min with a hired wagon,
        // 1 min 30 s on the Rysak, stamped when it set out and carried by every
        // leg after, so a turn-back is not priced against any other road.
        let crossing = trip.crossingSeconds ?? travelSeconds
        let remaining = min(crossing, max(0, trip.endsAt.timeIntervalSince(now)))
        let walked = crossing - remaining
        let origin: TravelDestination = trip.destination == .capital ? .estate : .capital
        let state = try await TravelState.begin(for: user, destination: origin,
                                                endsAt: now.addingTimeInterval(walked),
                                                crossingSeconds: crossing, on: db)
        scheduleArrival(stateId: state.id, endsAt: state.endsAt, db: db, bot: bot, lingo: lingo)
        return state
    }

    // MARK: - Scheduler

    /// Spawn a detached task that sleeps until `endsAt` and then runs the
    /// arrival flow. Safe to invoke from request handlers — never blocks.
    public static func scheduleArrival(
        stateId: UUID?,
        endsAt: Date,
        db: any Database,
        bot: TGBot,
        lingo: Lingo
    ) {
        guard let stateId = stateId else { return }
        Task.detached {
            let waitSeconds = max(0, endsAt.timeIntervalSinceNow)
            if waitSeconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(waitSeconds * 1_000_000_000))
            }
            await arriveIfStillScheduled(stateId: stateId, db: db, bot: bot, lingo: lingo)
        }
    }

    /// Startup sweep: every in-flight trip gets a fresh background task. Any
    /// trips whose `endsAt` has already passed during downtime fire
    /// immediately (the sleep becomes 0).
    public static func rescheduleInflight(
        on db: any Database,
        bot: TGBot,
        lingo: Lingo
    ) async throws {
        let trips = try await TravelState.allInflight(on: db)
        for trip in trips {
            scheduleArrival(stateId: trip.id, endsAt: trip.endsAt, db: db, bot: bot, lingo: lingo)
        }
    }

    // MARK: - Arrival

    /// Re-read the trip from the DB (it may have been deleted in the meantime,
    /// e.g. via dev tooling), flip the user's location, delete the trip row,
    /// and push the arrival message. Idempotent — re-running is a no-op once
    /// the trip is gone.
    private static func arriveIfStillScheduled(
        stateId: UUID,
        db: any Database,
        bot: TGBot,
        lingo: Lingo
    ) async {
        guard let state = try? await TravelState.query(on: db).filter(\.$id, .equal, stateId).first() else { return }
        do {
            try await state.$user.load(on: db)
        } catch {
            appState?.logger.warning("Travel arrival: failed to load user for state \(stateId): \(error)")
            return
        }
        // `saveAndCache` INSTALLS whatever object it saved as the session for
        // the next tap. A background writer holding its own freshly-loaded copy
        // therefore does not merely miss the tap the player made a second ago —
        // it installs the pre-tap values, and the next write of any of those
        // fields puts them back. Arrival writes the two fields that decide
        // which keyboard the player is looking at (`location`, `routerName`),
        // so losing that race is exactly "the capital screen opened and the
        // estate buttons stayed".
        // Take the live session object when one exists — the rule
        // `RestNotificationService` already follows.
        let user = await sessionCache.peek(telegramId: state.user.telegramId) ?? state.user
        let destination = state.destination

        // A Christmas carol's road there (2026-12-03): no arrival — the caroler
        // never left the capital's `location`. Since 2026-12-06 it ends at the
        // host's window, a card with «🎶 Заколядувати» and a `window` leg until
        // the tap (`CarolService.reachWindow`). The road back arrives as any
        // trip to the capital does.
        if state.carolId != nil, state.carolLeg == "out" {
            try? await state.delete(on: db)
            await CarolService.reachWindow(trip: state, user: user, db: db, bot: bot, lingo: lingo)
            return
        }
        // Still at the window at 12:00 (the owner's pick, 2026-12-06): the carol
        // is dropped — neither the caroler's day nor the window's is charged —
        // and the caroler stands in the capital, arrived as any trip there. A
        // tap that got there first owns the carol and its road back.
        if state.carolId != nil, state.carolLeg == "window", let carolId = state.carolId {
            // A tap deletes this row before it claims, so a row still standing
            // whose claim fails is a stale one (a turn-back raced the arrival at
            // the window, the review of 2026-12-06): it arrives all the same.
            let claimed = (try? await CarolService.claimGoing(carolId, as: .missed, on: db)) == true
            if !claimed, (try? await TravelState.find(stateId, on: db)) == nil { return }
            await CarolService.closeCard(of: user, bot: bot)
        }

        user.location = destination.rawValue
        // Player is back in town — set routerName so the next interaction
        // lands them in the right reply-keyboard automatically. For capital
        // arrivals, drop into the capital controller; for estate arrivals,
        // back to the main hub.
        user.routerName = destination == .capital
            ? Controllers.capitalController.routerName
            : Controllers.mainController.routerName

        do {
            try await user.saveAndCache(in: db)
            try await state.delete(on: db)
        } catch {
            appState?.logger.warning("Travel arrival: failed to commit user/state for \(stateId): \(error)")
            return
        }

        // The trip's last road card stays in history; forgetting it here is
        // what stops the next trip's first card from deleting it. Its
        // «⏳ Статус» goes (2026-12-14) — there is no road left to ask about.
        if let card = await EphemeralChatState.shared.takeRoadCard(telegramId: user.telegramId) {
            _ = try? await bot.editMessageReplyMarkup(params: TGEditMessageReplyMarkupParams(
                chatId: .chat(user.telegramId), messageId: card))
        }

        // Home again — start the rest clock at the arrival, not at the next
        // tap. No-op when it is already running, so the walk itself keeps
        // whatever it accrued.
        if destination == .estate {
            _ = try? await HealingService.beginResting(user, on: db)
            // Home, beside a wagon that waited: the mark has done its work.
            if let userId = user.id { try? await WagonService.setLeftHome(false, userId: userId, on: db) }
        }

        // Push the arrival notification — single user-facing message that
        // includes the reply-keyboard for wherever they just landed.
        do {
            try await pushArrival(user: user, destination: destination, bot: bot, lingo: lingo)
            // The line above the road card carried the road's keyboard; the
            // arrival's message has just brought the next one, so the line
            // can go (2026-12-14). Never before the push: deleting the message
            // that brought a reply keyboard takes the keyboard with it.
            if let hint = await EphemeralChatState.shared.takeRoadHint(telegramId: user.telegramId) {
                _ = try? await bot.deleteMessage(params: TGDeleteMessageParams(
                    chatId: .chat(user.telegramId), messageId: hint))
            }
        } catch {
            appState?.logger.warning("Travel arrival push failed: \(error)")
        }
    }

    private static func pushArrival(
        user: User,
        destination: TravelDestination,
        bot: TGBot,
        lingo: Lingo
    ) async throws {
        switch destination {
        case .capital:
            // Phase 6.1: capital arrival shows the full welcome screen
            // (photo + atmospheric caption + capital reply-keyboard) — the
            // arrival is implied by the screen showing up, no separate
            // "you've arrived" line needed. `travel.arrived.capital`
            // remains in the locales for forward compatibility.
            try await CapitalController.sendWelcome(toUser: user, bot: bot, lingo: lingo)
        case .estate:
            let text = lingo.localize("travel.arrived.estate", locale: user.locale)
            let kb = Controllers.mainController.generateControllerKB(session: user, lingo: lingo)
            _ = try await bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(user.telegramId),
                text: widenedForButtons(text, kb),
                parseMode: .html,
                replyMarkup: kb
            ))
        }
    }

    // MARK: - Status / formatting

    /// Time left on the road, on the one countdown format every screen uses.
    public static func formatCountdown(_ seconds: Int, lingo: Lingo, locale: String) -> String {
        return Countdown.format(seconds, lingo: lingo, locale: locale)
    }
}
