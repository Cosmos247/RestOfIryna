//
//  LeaderboardService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 12.09.2026.
//
//  The boards behind the journal's 🏆 screen: level, arena honor, the deepest
//  km ever reached, every km ever walked, (2026-10-17) the silver in the
//  purse, and (2026-10-29) a holiday's blood — that one only while the holiday
//  is open (2026-11-02).
//
//  NAMING — these are LEADERBOARDS, never "ratings". `rating` is already taken
//  in this codebase for crit / dodge / accuracy, which are converted through a
//  level curve and have a display rule of their own. The Ukrainian UI word is
//  «Рейтинги»; the code word is Leaderboard, so the two concepts cannot end up
//  sharing an identifier.
//
//  PERIOD — every board here is ALL-TIME, and that is the first period rather
//  than the only one: seasons are a decided future direction. A seasonal board
//  will be a second READING of the same metric with its own storage, never a
//  reset of `deepestKm` / `totalKmWalked`, because zeroing those would destroy
//  the all-time board in order to build the seasonal one. The wealth board is
//  the one exception: it reads the balance as it stands — spending drops a
//  player — so it is a reading of NOW, and a season never touches it.
//
//  RANK — how many players are strictly better on the board's OWN metric, plus
//  one, so ties share a place: two players on 31 km are both 🥇 and the next is
//  3rd. The secondary sort only ORDERS the display and never splits a rank.
//  The level board is the exception since 2026-12-17, on the owner's word: its
//  metric is the level THEN the XP within it (`LevelStanding` — «вище той, кому
//  менше досвіду до наступного рівня»), so two level-24 players are 1st and 2nd,
//  and the row still prints the level alone (his pick over the XP left, a
//  percentage and «gathered / needed»). Do not "fix" the two equal numbers on
//  different places back into a shared one.
//
//  PAGES (2026-10-17) — a board is read ten rows at a time, and a page's first
//  rank is COUNTED (strictly better + 1), never its offset + 1, because a tie
//  can straddle the page edge. The arithmetic is `LeaderboardPaging`'s. Every
//  sort ends on the row id, so equal rows keep one order between two taps and
//  a player cannot turn up on two pages, or on none. Since 2026-12-27 every
//  board, the guilds' too, shows its first fifty rows and no more
//  (`LeaderboardPaging.topRows`); a viewer below them keeps their own line.
//
//  COST — a COUNT of the board (for the page count) and the page itself,
//  whatever the player count: the rest of the page's ranks derive from its
//  first, since a rank only advances where the value changes. A third query —
//  the first row's rank — runs only past page 1, and a fourth only when the
//  viewer is not on the page shown: a viewer on it is read from the row already
//  loaded, which also guarantees their line and their listing cannot disagree.
//  The honor board needs one more when it misses, to find the viewer's arena
//  profile first. It once spent one COUNT per listed row; at a tap per screen
//  that is a round-trip budget worth not spending.
//

import Fluent
import Foundation

// MARK: - Boards

public enum LeaderboardBoard: String, CaseIterable, Sendable {
    case level
    case honor
    case depth
    case distance
    case wealth
    /// A holiday's flask (2026-10-29): the blood carried out of its manor,
    /// for the holiday open now (`EventCatalog.open`). Its tab shows only
    /// while one is (`isShown`).
    case blood
    /// The guilds themselves (2026-12-27, `spec-guild-house.md` §7) — for now
    /// in the order of founding, so without medals. Its rows are no players:
    /// `LeaderboardService.guilds` is its reading, `view` has none.
    case guilds

    /// Short, stable callback token. Kept separate from `rawValue` so a board
    /// can be renamed without invalidating every button already on a player's
    /// screen, and short because `callback_data` caps at 64 bytes.
    public var slug: String {
        switch self {
        case .level:    return "lvl"
        case .honor:    return "hon"
        case .depth:    return "dep"
        case .distance: return "dst"
        case .wealth:   return "wlt"
        case .blood:    return "bld"
        case .guilds:   return "gld"
        }
    }

    public static func from(slug: String) -> LeaderboardBoard? {
        LeaderboardBoard.allCases.first { $0.slug == slug }
    }

    /// Whether the board has a tab now. The blood board lives only while a
    /// holiday is open (2026-11-02, the owner): until then it stayed after the
    /// close, the latest holiday's result. The keyboard draws the tab by this
    /// rule, and a «🩸» left in chat after the close falls back by it.
    public func isShown(at now: Date = Date()) -> Bool {
        self != .blood || EventCatalog.openManor(at: now) != nil
    }

    public var icon: String {
        switch self {
        case .level:    return "⚔️"
        case .honor:    return "🎖"
        case .depth:    return "🌲"
        case .distance: return "🚶"
        // Silver's own sign; 💰 is what a player GETS (a reward, a claim).
        case .wealth:   return "🪙"
        case .blood:    return "🩸"
        case .guilds:   return "🏰"
        }
    }

    public var titleKey: String    { "leaderboard.board.\(rawValue)" }
    public var subtitleKey: String { "leaderboard.board.\(rawValue).sub" }

    /// Unit suffix appended to a value, or nil when the number speaks for
    /// itself (a level, an honor score).
    public var unitKey: String? {
        switch self {
        case .depth, .distance: return "leaderboard.unit.km"
        case .wealth:           return "leaderboard.unit.silver"
        case .blood:            return "leaderboard.unit.blood"
        case .level, .honor, .guilds: return nil
        }
    }

    /// Whether a row shows another player's number. The wealth board shows
    /// only places (the owner's pick, 2026-10-17): a purse on public display
    /// would be read at the market. The viewer's own row keeps its number —
    /// it tells nobody anything they could not see in their own profile.
    public var showsOthersValues: Bool { self != .wealth }
}

// MARK: - Rows

public struct LeaderboardEntry: Sendable {
    public let rank: Int
    /// The name the player chose at registration. Never the Telegram one —
    /// the profile screen has the same rule.
    public let name: String
    /// The player's class as its icon — ⚔️ 🏹 🔮, the profile's and the
    /// fight's — printed before the name (2026-12-19, the players' ask, the
    /// owner's yes). Empty for a row with no class, which a finished
    /// registration never is.
    public let classIcon: String
    /// The guild's tag, «[ВВК]» before the name since 2026-12-27, from the moment
    /// a player joins; empty without a guild. Filled for a whole page at once
    /// (`LeaderboardService.view`), off `guildId`.
    public fileprivate(set) var tag = ""
    fileprivate let guildId: UUID?
    public let value: Int
    public let isViewer: Bool

    /// What stands before the name on every board: the class, then the tag.
    public var prefix: String {
        [classIcon, tag.isEmpty ? "" : "[\(TelegramHTML.escaped(tag))]"].filter { !$0.isEmpty }.map { $0 + " " }.joined()
    }

    /// Every row is built from its player's own `User`, so the name and the
    /// class cannot come from two places. The name is the registration
    /// nickname, never the Telegram name — the profile greeting's rule; a
    /// registered row always has one, and the fallback keeps a half-written
    /// row from leaking a real name onto a public screen.
    init(rank: Int, user: User, value: Int, isViewer: Bool) {
        self.rank = rank
        self.name = user.nickname ?? "—"
        self.classIcon = CharacterClass(rawValue: user.characterClass ?? "")?.icon() ?? ""
        self.guildId = user.$guild.id
        self.value = value
        self.isViewer = isViewer
    }
}

/// One guild on the guilds' board.
struct GuildBoardRow: Sendable {
    let place: Int
    let name: String
    let tag: String
    let level: Int
    let members: Int
    let isViewers: Bool
}

/// What one board render needs: one page of rows, where that page sits, and
/// the viewer's own standing. `viewer` is nil when the viewer has no entry at
/// all — level 1 is a standing, but a player who has never walked has no depth
/// and no distance, and saying "0 km, last place" about someone who has not
/// started is worse than saying nothing.
public struct LeaderboardView: Sendable {
    public let rows: [LeaderboardEntry]
    public let viewer: LeaderboardEntry?
    /// The page shown, 1-based — the one asked for, clamped into the board.
    public let page: Int
    /// At least 1: an empty board is the one page that says so.
    public let pageCount: Int
    /// True when the viewer is one of the shown `rows`, so the caller knows
    /// not to print them a second time under the separator.
    public var viewerOnPage: Bool { rows.contains { $0.isViewer } }
}

public enum LeaderboardService {

    // MARK: - Public entry point

    /// One page of `board`. `page` is 1-based and clamped into the board, so a
    /// stale button naming a page that no longer exists shows the last one.
    public static func view(_ board: LeaderboardBoard, page: Int = 1,
                            for user: User, on db: any Database) async throws -> LeaderboardView {
        let view = try await rows(of: board, page: page, for: user, on: db)
        let ids = Set((view.rows + [view.viewer].compactMap { $0 }).compactMap(\.guildId))
        let tags = try await Guild.tags(of: ids, on: db)
        func tagged(_ entry: LeaderboardEntry) -> LeaderboardEntry {
            var entry = entry
            entry.tag = entry.guildId.flatMap { tags[$0] } ?? ""
            return entry
        }
        return LeaderboardView(rows: view.rows.map(tagged), viewer: view.viewer.map(tagged), page: view.page, pageCount: view.pageCount)
    }

    /// The guilds, the first founded first, ten a page.
    static func guilds(page requested: Int, for user: User, on db: any Database) async throws -> (rows: [GuildBoardRow], page: Int, pageCount: Int) {
        let at = place(requested, entries: try await Guild.query(on: db).count())
        let page = try await Guild.query(on: db).sort(\.$createdAt, .ascending).sort(\.$id)
            .offset(at.offset).limit(LeaderboardPaging.pageSize).all()
        var rows: [GuildBoardRow] = []
        for (index, guild) in page.enumerated() {
            rows.append(GuildBoardRow(place: at.offset + index + 1, name: guild.name, tag: guild.tag, level: guild.houseLevel,
                                      members: try await guild.memberCount(on: db), isViewers: guild.id == user.$guild.id))
        }
        return (rows, at.page, at.pageCount)
    }

    private static func rows(of board: LeaderboardBoard, page: Int, for user: User, on db: any Database) async throws -> LeaderboardView {
        switch board {
        case .guilds:   return LeaderboardView(rows: [], viewer: nil, page: 1, pageCount: 1)
        case .level:    return try await levelView(page: page, for: user, on: db)
        case .honor:    return try await honorView(page: page, for: user, on: db)
        case .depth:    return try await userMetricView(page: page, for: user, on: db, metric: \.$deepestKm, tiebreak: \.$totalKmWalked)
        case .distance: return try await userMetricView(page: page, for: user, on: db, metric: \.$totalKmWalked, tiebreak: \.$deepestKm)
        // An empty purse has no standing, like a walk never taken: 11 of 37
        // finished registrations held 0 on 2026-10-17, nearly all level 1.
        case .wealth:   return try await userMetricView(page: page, for: user, on: db, metric: \.$silver, tiebreak: \.$level)
        case .blood:    return try await bloodView(page: page, for: user, on: db)
        }
    }

    // MARK: - Ranking a sorted page

    /// Where a requested page lands on a board of `entries` rows.
    private static func place(_ requested: Int, entries: Int) -> (page: Int, pageCount: Int, offset: Int) {
        let pageCount = LeaderboardPaging.pageCount(entries: entries)
        let page = LeaderboardPaging.clamp(requested, pageCount: pageCount)
        return (page, pageCount, LeaderboardPaging.offset(ofPage: page))
    }

    /// Assign competition ranks to an already-sorted page, using each row's own
    /// board value. Page 1 starts at the maximum, so its first row is 1st;
    /// any later page asks `better` how many rows beat its first value, because
    /// a tie can straddle the edge (`LeaderboardPaging.ranks` has the rest).
    private static func ranked<T, V: Equatable>(_ page: [T], offset: Int, value: (T) -> V,
                                                better: (V) async throws -> Int) async throws -> [(rank: Int, item: T)] {
        guard let first = page.first else { return [] }
        let firstRank = offset == 0 ? 1 : try await better(value(first)) + 1
        let ranks = LeaderboardPaging.ranks(of: page.map(value), firstRank: firstRank, offset: offset)
        return Array(zip(ranks, page)).map { (rank: $0.0, item: $0.1) }
    }

    // MARK: - Level

    private static func levelView(page requested: Int, for user: User, on db: any Database) async throws -> LeaderboardView {
        let at = place(requested, entries: try await registered(on: db).count())
        let page = try await registered(on: db)
            .sort(\.$level, .descending)
            .sort(\.$xp, .descending)
            .sort(\.$id)
            .offset(at.offset)
            .limit(LeaderboardPaging.pageSize)
            .all()

        // Strictly ahead: a higher level, or the same level with more XP in it
        // (`LevelStanding.isAhead`, the owner's 2026-12-17).
        let better: (LevelStanding) async throws -> Int = { standing in
            try await registered(on: db).group(.or) { or in
                or.filter(\.$level > standing.level)
                or.group(.and) { same in
                    same.filter(\.$level == standing.level)
                    same.filter(\.$xp > standing.xp)
                }
            }.count()
        }
        let standing = { (u: User) in LevelStanding(level: u.level, xp: u.xp) }
        let rows = try await ranked(page, offset: at.offset, value: standing, better: better).map {
            LeaderboardEntry(rank: $0.rank, user: $0.item,
                             value: $0.item.level, isViewer: $0.item.id == user.id)
        }

        // Every finished registration has a level, so the viewer always ranks —
        // which is why there is no `leaderboard.unranked.level` string.
        let mine: LeaderboardEntry
        if let listed = rows.first(where: { $0.isViewer }) {
            mine = listed
        } else {
            mine = LeaderboardEntry(rank: try await better(standing(user)) + 1, user: user,
                                    value: user.level, isViewer: true)
        }
        return LeaderboardView(rows: rows, viewer: mine, page: at.page, pageCount: at.pageCount)
    }

    // MARK: - Honor

    private static func honorView(page requested: Int, for user: User, on db: any Database) async throws -> LeaderboardView {
        // The board reads arena_profiles rather than users: a profile is created
        // the first time a player opens the Ристалище, so its presence IS the
        // "has fought" filter. `.with` loads the owner for the name.
        let at = place(requested, entries: try await ArenaProfile.query(on: db).count())
        let page = try await ArenaProfile.query(on: db)
            .with(\.$user)
            .sort(\.$honor, .descending)
            .sort(\.$wins, .descending)
            .sort(\.$id)
            .offset(at.offset)
            .limit(LeaderboardPaging.pageSize)
            .all()

        let better: (Int) async throws -> Int = { honor in
            try await ArenaProfile.query(on: db).filter(\.$honor > honor).count()
        }
        let rows = try await ranked(page, offset: at.offset, value: \.honor, better: better).map {
            LeaderboardEntry(rank: $0.rank, user: $0.item.user,
                             value: $0.item.honor, isViewer: $0.item.$user.id == user.id)
        }

        var mine = rows.first(where: { $0.isViewer })
        if mine == nil,
           let userId = user.id,
           let profile = try await ArenaProfile.query(on: db).filter(\.$user.$id == userId).first() {
            mine = LeaderboardEntry(rank: try await better(profile.honor) + 1, user: user,
                                    value: profile.honor, isViewer: true)
        }
        return LeaderboardView(rows: rows, viewer: mine, page: at.page, pageCount: at.pageCount)
    }

    // MARK: - Blood (a holiday's flask)

    /// The open holiday's `event_blood`, most blood first. A player with none
    /// has no standing, like a walk never taken. Shaped like honor: its own
    /// table, `.with` for the name. The rows outlive the close — the palace
    /// pays the prizes against them — only the board does not.
    private static func bloodView(page requested: Int, for user: User, on db: any Database) async throws -> LeaderboardView {
        guard let event = EventCatalog.openManor() else {
            return LeaderboardView(rows: [], viewer: nil, page: 1, pageCount: 1)
        }
        func board() -> QueryBuilder<EventBlood> {
            EventBlood.query(on: db).filter(\.$eventId == event.id).filter(\.$total > 0)
        }
        let at = place(requested, entries: try await board().count())
        let page = try await board()
            .with(\.$user)
            .sort(\.$total, .descending)
            .sort(\.$id)
            .offset(at.offset)
            .limit(LeaderboardPaging.pageSize)
            .all()

        let better: (Int) async throws -> Int = { total in
            try await board().filter(\.$total > total).count()
        }
        let rows = try await ranked(page, offset: at.offset, value: \.total, better: better).map {
            LeaderboardEntry(rank: $0.rank, user: $0.item.user,
                             value: $0.item.total, isViewer: $0.item.$user.id == user.id)
        }

        var mine = rows.first(where: { $0.isViewer })
        if mine == nil {
            let total = try await EventBlood.total(for: user, eventId: event.id, on: db)
            if total > 0 {
                mine = LeaderboardEntry(rank: try await better(total) + 1, user: user,
                                        value: total, isViewer: true)
            }
        }
        return LeaderboardView(rows: rows, viewer: mine, page: at.page, pageCount: at.pageCount)
    }

    // MARK: - The plain-column boards (the two walking boards, wealth)

    /// Shared body for the boards that read a plain `User` column. A zero is
    /// excluded rather than listed last: a player who has never walked has no
    /// standing on a walking board, and a page of "0 km" from every account that
    /// ever registered would bury the players who did walk. An empty purse is
    /// left out the same way.
    private static func userMetricView(
        page requested: Int,
        for user: User,
        on db: any Database,
        metric: KeyPath<User, FieldProperty<User, Int>>,
        tiebreak: KeyPath<User, FieldProperty<User, Int>>
    ) async throws -> LeaderboardView {
        let at = place(requested, entries: try await registered(on: db).filter(metric > 0).count())
        let page = try await registered(on: db)
            .filter(metric > 0)
            .sort(metric, .descending)
            .sort(tiebreak, .descending)
            .sort(\.$id)
            .offset(at.offset)
            .limit(LeaderboardPaging.pageSize)
            .all()

        // No `metric > 0` here: every value this is asked about is above zero.
        let better: (Int) async throws -> Int = { value in
            try await registered(on: db).filter(metric > value).count()
        }
        let rows = try await ranked(page, offset: at.offset, value: { $0[keyPath: metric].wrappedValue },
                                    better: better).map {
            LeaderboardEntry(rank: $0.rank, user: $0.item,
                             value: $0.item[keyPath: metric].wrappedValue,
                             isViewer: $0.item.id == user.id)
        }

        let myValue = user[keyPath: metric].wrappedValue
        var mine = rows.first(where: { $0.isViewer })
        if mine == nil, myValue > 0 {
            mine = LeaderboardEntry(rank: try await better(myValue) + 1, user: user,
                                    value: myValue, isViewer: true)
        }
        return LeaderboardView(rows: rows, viewer: mine, page: at.page, pageCount: at.pageCount)
    }

    // MARK: - Helpers

    /// Everyone who finished registration. Half-registered rows hold a default
    /// level and no nickname, and would otherwise pad every board.
    private static func registered(on db: any Database) -> QueryBuilder<User> {
        User.query(on: db).filter(\.$registrationStep == User.registrationDoneStep)
    }

}
