//
//  HorseService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 09.11.2026.
//
//  The Rysak («🐴 Рисак», `content/spec/spec-horse.md`): hired at the stable on
//  Поділ, it shortens every trip set out while the hire runs, unless the wagon
//  rides along (`WagonMath.crossing` is the one reading of a road). A hire moves
//  no goods, so all this service knows is whether one runs, how to buy one and
//  which ended hires the watchman has not announced yet.
//
//  The Skakun («🏇 Скакун», 2026-12-17, `content/spec/spec-skakun.md`) is the
//  same row hired for zlatnyks in the Chancellery: a mark on its one clock
//  (`Horse.fastUntil`), its part always first, as fast as the Brychka and
//  carrying nothing — so it never speeds the wagon either.
//

import Fluent
import Foundation

public enum HorseService {

    public static func horse(for userId: UUID, on db: any Database) async throws -> Horse? {
        try await Horse.query(on: db).filter(\.$user.$id, .equal, userId).first()
    }

    /// A running hire as a screen sees it.
    public struct Status: Sendable {
        public let endsAt: Date
        /// Until when it is the Skakun (`spec-skakun.md` §3.2); nil if never.
        public var fastUntil: Date? = nil

        public func secondsLeft(now: Date = Date()) -> Int { max(0, Int(endsAt.timeIntervalSince(now).rounded())) }
        /// Its Skakun part runs now.
        public func isFast(now: Date = Date()) -> Bool { (fastUntil ?? .distantPast) > now }
        /// The Skakun part left, 0 when none runs.
        public func fastSecondsLeft(now: Date = Date()) -> Int {
            guard let fastUntil, fastUntil > now else { return 0 }
            return max(0, Int(fastUntil.timeIntervalSince(now).rounded()))
        }
        /// The plain Rysak after the Skakun part, 0 when nothing follows it.
        public func plainSecondsAfterFast(now: Date = Date()) -> Int {
            guard let fastUntil, fastUntil > now else { return 0 }
            return max(0, Int(endsAt.timeIntervalSince(fastUntil).rounded()))
        }
    }

    /// The hire while it runs; nil when there is none or it has run out.
    public static func status(for user: User, on db: any Database, now: Date = Date()) async throws -> Status? {
        guard let userId = user.id, let horse = try await horse(for: userId, on: db), horse.isRunning(at: now) else {
            return nil
        }
        return Status(endsAt: horse.endsAt, fastUntil: horse.fastUntil)
    }

    /// What a running hire gives `WagonMath.crossing`: the Rysak's crossing
    /// while any hire runs, and the Skakun's while its part does
    /// (`spec-skakun.md` §3.1) — both nil without one. The crossing's own order
    /// decides between them, and puts the wagon ahead of both.
    public static func rides(_ status: Status?, now: Date = Date()) -> (horse: TimeInterval?, skakun: TimeInterval?) {
        guard let status else { return (nil, nil) }
        return (HorseCatalog.travelSeconds, status.isFast(now: now) ? SkakunCatalog.travelSeconds : nil)
    }

    // MARK: - Hiring

    /// Hire the Rysak for the length at `lengthIndex`. A hire that still runs
    /// grows by the length; one that ran out starts again from now. Refused
    /// away from the capital and on the road, so a hire never touches a trip
    /// already under way. The silver and the row are one transaction, on a
    /// user row loaded inside it. `seenStamp` is what the question saw
    /// (`WagonMath.hireStamp`), so a second tap spends nothing.
    public static func hire(lengthIndex: Int, seenStamp: Int, for user: User, on db: any Database,
                            now: Date = Date()) async throws -> WagonService.HireResult {
        guard user.location == TravelDestination.capital.rawValue,
              try await TravelState.current(for: user, on: db) == nil else { return .notInTown }
        guard let length = HorseCatalog.length(at: lengthIndex) else { return .unknownLength }
        let userId = try user.requireID()
        guard WagonMath.hireStamp(end: try await horse(for: userId, on: db)?.endsAt, now: now) == seenStamp else { return .stale }
        guard user.silver >= length.silver else { return .notEnoughSilver(have: user.silver, need: length.silver) }
        let seconds = WagonCatalog.seconds(of: length)

        let outcome = try await db.transaction { tx -> (end: Date, left: Int)? in
            guard let row = try await User.find(userId, on: tx), row.silver >= length.silver else { return nil }
            let horse = try await horse(for: userId, on: tx) ?? Horse(userID: userId, endsAt: now)
            let end = WagonMath.end(after: horse.id == nil ? nil : horse.endsAt, now: now, adding: seconds)
            horse.endsAt = end
            try await horse.save(on: tx)
            row.silver -= length.silver
            try await row.save(on: tx)
            return (end, row.silver)
        }
        guard let outcome else { return .notEnoughSilver(have: user.silver, need: length.silver) }
        user.silver = outcome.left
        try await user.saveAndCache(in: db)
        return .hired(endsAt: outcome.end, length: length, silverLeft: outcome.left)
    }

    // MARK: - The Skakun (2026-12-17, `spec-skakun.md`)

    public enum SkakunResult: Sendable {
        case hired(fastUntil: Date, horseEnd: Date, length: ZlatnykHireLengthDTO, balanceLeft: Int)
        case notEnough(have: Int, need: Int)
        case unknownLength
        /// Asked away from the capital, or on the road — a Chancellery button left in chat.
        case notInTown
        /// The mark is no longer the one the question saw: the second of a
        /// double tap, or a question left in chat. Nothing is spent.
        case stale
    }

    /// Hire the Skakun for the length at `lengthIndex`, in ONE transaction: the
    /// zlatnyks (`ZlatnykService.spend`), the horse row — created if there is
    /// none, its clock and its mark grown by `WagonMath.fastHire` — and the
    /// purchase log. `seenStamp` is what the question saw of the mark
    /// (`WagonMath.hireStamp` on `fastUntil`), so a second tap spends nothing.
    /// A silver Rysak still running is not lost: it runs after the Skakun.
    public static func hireSkakun(lengthIndex: Int, seenStamp: Int, item: TreasuryItemDTO, for user: User,
                                  on db: any Database, now: Date = Date()) async throws -> SkakunResult {
        guard user.location == TravelDestination.capital.rawValue,
              try await TravelState.current(for: user, on: db) == nil else { return .notInTown }
        guard let length = SkakunCatalog.length(at: lengthIndex) else { return .unknownLength }
        let userId = try user.requireID()
        guard WagonMath.hireStamp(end: try await horse(for: userId, on: db)?.fastUntil, now: now) == seenStamp else {
            return .stale
        }
        let seconds = SkakunCatalog.seconds(of: length)
        let outcome = try await db.transaction { tx -> (fast: Date, end: Date, left: Int)? in
            guard let left = try await ZlatnykService.spend(length.zlatnyks, from: userId, on: tx) else { return nil }
            let horse = try await horse(for: userId, on: tx) ?? Horse(userID: userId, endsAt: now)
            let hired = WagonMath.fastHire(clockEnd: horse.id == nil ? nil : horse.endsAt, fastUntil: horse.fastUntil,
                                           now: now, adding: seconds)
            horse.endsAt = hired.clockEnd
            horse.fastUntil = hired.fastUntil
            try await horse.save(on: tx)
            try await ZlatnykPurchase(userId: userId, telegramId: user.telegramId, nickname: user.nickname,
                                      itemId: item.id, price: length.zlatnyks,
                                      detail: "\(length.minutes) min → fast until \(hired.fastUntil), horse until \(hired.clockEnd)",
                                      balanceAfter: left).save(on: tx)
            return (hired.fastUntil, hired.clockEnd, left)
        }
        guard let outcome else {
            let have = (try? await ZlatnykService.balance(of: userId, on: db)) ?? 0
            return .notEnough(have: have, need: length.zlatnyks)
        }
        appState?.logger.info("[TREASURY] skakun \(length.minutes) min by \(user.telegramId), 🟡 \(length.zlatnyks); fast until \(outcome.fast)")
        return .hired(fastUntil: outcome.fast, horseEnd: outcome.end, length: length, balanceLeft: outcome.left)
    }

    // MARK: - The end of a hire

    public struct EndedHire: Sendable {
        public let telegramId: Int64
        public let locale: String
        /// The hire ended as the Skakun — nothing plain after it — so the
        /// notice names the Skakun (`spec-skakun.md` §3.7).
        public var skakun: Bool = false
    }

    /// Hires that have run out and were not announced yet (§3.5). The marker is
    /// written here, before the watchman's push, so a crash between the two
    /// costs a notice rather than repeating one. A `save` writes only the marker:
    /// a hire bought meanwhile keeps its later end, and is armed by it. A row
    /// that will not save waits for the next sweep and costs the others nothing.
    public static func announceEnded(on db: any Database, now: Date = Date()) async throws -> [EndedHire] {
        let ended = try await Horse.query(on: db)
            .filter(\.$endsAt, .lessThanOrEqual, now)
            .with(\.$user)
            .all()
            .filter { $0.announcedEnd != $0.endsAt }
        var out: [EndedHire] = []
        for horse in ended {
            let user = await sessionCache.peek(telegramId: horse.user.telegramId) ?? horse.user
            horse.announcedEnd = horse.endsAt
            guard (try? await horse.save(on: db)) != nil else { continue }
            out.append(EndedHire(telegramId: user.telegramId, locale: user.locale,
                                 skakun: (horse.fastUntil.map { $0 >= horse.endsAt }) ?? false))
        }
        return out
    }
}
