//
//  EventKeys.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.10.2026.
//
//  Every locale key a holiday prints, built from its ids (`events.json`). The
//  validator requires exactly this list in both locales and the bot renders
//  through the same functions, so a key cannot be required and never printed,
//  or printed and never required (auto-memory `feedback-rendered-keys-need-requirekey`).
//
//  The screen that renders each key is named beside it — a key the validator
//  requires is not a key anything renders (`CLAUDE.md`).
//

import Foundation

public struct EventKeys: Sendable {
    public let eventId: String

    public init(_ eventId: String) {
        self.eventId = eventId
    }

    private var stem: String { "event.\(eventId)" }

    // MARK: Notices — the watchman (`RestNotificationService`)

    /// A plain notice, or the finale's frame (`%{podium}`, `%{mine}`).
    public func notice(_ noticeId: String) -> String { "\(stem).notice.\(noticeId)" }
    /// The finale's line for a player who brought blood (`%{blood}`, `%{place}`).
    public var finaleMine: String { "\(stem).finale.mine" }
    /// The finale's line for a player who never went in.
    public var finaleNone: String { "\(stem).finale.none" }
    /// The 12:00 «new day» notice of a holiday day (`%{close}`, `%{deadline}`,
    /// `%{flask}`).
    public func rollover(_ rolloverId: String) -> String { "\(stem).rollover.\(rolloverId)" }
    /// The `%{flask}` of a holiday day's notice: the reader has taken the flask,
    /// or has not been to the palace for it yet (2026-10-30).
    public var rolloverFlaskTaken: String { "\(stem).flask.rollover.taken" }
    public var rolloverFlaskWaiting: String { "\(stem).flask.rollover.waiting" }

    // MARK: The palace — the reveal and the flask (`CapitalController`)

    /// The story, under the palace card while the manor is open, until the
    /// reader takes the flask (2026-10-30: the reveal is the palace's).
    public var palaceStory: String { "\(stem).palace.story" }
    /// The scribe's words as he hands the flask over (`%{deadline}`).
    public var palaceScribe: String { "\(stem).palace.scribe" }
    /// The button under the scribe's words.
    public var palaceTake: String { "\(stem).palace.take" }
    /// The banner once the flask is taken (`%{deadline}`).
    public var flaskTaken: String { "\(stem).flask.taken" }

    // MARK: The entrance — the walk at the entrance km (`ExplorationController`)

    public var entrance: String { "\(stem).entrance" }
    public var entranceButton: String { "\(stem).entrance.button" }
    /// Under the entrance in place of its button, for a walk without the flask.
    public var entranceNoFlask: String { "\(stem).entrance.no_flask" }
    /// An entrance button tapped after the close.
    public var entranceGone: String { "\(stem).entrance.gone" }
    /// An entrance button tapped away from the entrance km (an alert).
    public var entranceElsewhere: String { "\(stem).entrance.elsewhere" }
    public var confirm: String { "\(stem).confirm" }
    public var confirmBlood: String { "\(stem).confirm.blood" }
    /// What a death would take (`%{loss}`).
    public var confirmBag: String { "\(stem).confirm.bag" }
    public var confirmBagEmpty: String { "\(stem).confirm.bag_empty" }
    public var confirmEnter: String { "\(stem).confirm.enter" }
    public var confirmStay: String { "\(stem).confirm.stay" }

    // MARK: Inside — the manor screen and the fight (`ExplorationController`, `CombatController`)

    /// The manor's name over its gate, before the first step (depth 0).
    public var manorGate: String { "\(stem).manor.gate" }
    /// `%{depth}`.
    public var manorTitle: String { "\(stem).manor.title" }
    public func room(_ roomId: String) -> String { "\(stem).room.\(roomId)" }
    /// `%{run}`, `%{total}`.
    public var manorBlood: String { "\(stem).manor.blood" }
    /// «🔙 Крок назад» and a Flee typed into the fight.
    public var noWayBack: String { "\(stem).manor.no_way_back" }
    /// Whoever is inside at the close.
    public var closed: String { "\(stem).manor.closed" }
    public func creatureName(_ creatureId: String) -> String { "\(stem).creature.\(creatureId).name" }
    /// `%{enemy}`.
    public func encounter(_ creatureId: String, room roomId: String) -> String {
        "\(stem).creature.\(creatureId).encounter.\(roomId)"
    }
    /// `%{enemy}`, `%{blood}`.
    public func kill(_ creatureId: String) -> String { "\(stem).creature.\(creatureId).kill" }
    /// A find's description on the step that turns it up (2026-10-30); the
    /// receipt under it is the meal's (`vigor.restored`, `hp.restored`).
    public func findText(_ findId: String) -> String { "\(stem).find.\(findId)" }
    /// `%{cause}`, `%{blood}`, `%{loss}`.
    public var death: String { "\(stem).death" }
    /// `%{run}`, `%{total}`.
    public var deathBlood: String { "\(stem).death.blood" }
    public var deathLoss: String { "\(stem).death.loss" }
    public var deathLossNone: String { "\(stem).death.loss_none" }

    // MARK: The prizes — the palace after the close (`CapitalController+Rewards`)

    /// The King's words over a reader's prize (2026-11-01); 👑 is prepended in code.
    public var rewardKing: String { "\(stem).reward.king" }
    /// The rest of the prize screen is the same for every holiday, so its keys
    /// are not the event's own: the place line (`%{place}`, `%{blood}`), the
    /// button, the receipt (`%{parts}`) and its balance part (`%{amount}`,
    /// `%{balance}`), where the items went, and the two refusals (an alert:
    /// `%{need}`, `%{free}`; the button tapped away from the capital).
    public static let rewardPlace = "event.reward.place"
    public static let rewardButton = "event.reward.button"
    public static let rewardReceived = "event.reward.received"
    public static let rewardBalance = "event.reward.balance"
    public static let rewardInBag = "event.reward.in_bag"
    public static let rewardBagFull = "event.reward.bag_full"
    public static let rewardElsewhere = "event.reward.elsewhere"

    // MARK: The capital while the King is ill (`CapitalController`)

    public var palace: String { "\(stem).capital.palace" }
    /// Replaces the welcome's last sentence.
    public var welcomeTail: String { "\(stem).capital.welcome_tail" }
    public var tavern: String { "\(stem).capital.tavern" }
    public var fortune: String { "\(stem).capital.fortune" }

    // MARK: The wolf cub (2026-12-03, `event-christmas-2026.md`)
    //
    // Every icon (🐺 🐾 🥩 🤍) is prepended in Swift: Lingo drops a `%{}` that
    // follows a supplementary-plane emoji. From the young-wolf stage the noun
    // is «Вовк» and a past tense is masculine, so the lines that name the
    // animal come in two: `.cub` and `.wolf`.

    private var cubStem: String { "\(stem).cub" }

    // The walk's step card and the find's own message (`ExplorationController+Cub`).

    /// The step card's line: the frozen she-wolf (both finds).
    public var cubFindScene: String { "\(cubStem).find.scene" }
    /// The find's message, found blind (four days or more left) or grown.
    public var cubFindNewborn: String { "\(cubStem).find.newborn" }
    public var cubFindGrown: String { "\(cubStem).find.grown" }
    public var cubFindButton: String { "\(cubStem).find.button" }
    /// The message closed by the next step; also the alert of a stale «Забрати».
    public var cubFindPassed: String { "\(cubStem).find.passed" }
    public var cubFindTaken: String { "\(cubStem).find.taken" }

    // The 12:00 new-day message (`RestNotificationService`).

    public func cubDaily(wolf: Bool) -> String { "\(cubStem).daily.\(wolf ? "wolf" : "cub")" }
    public var cubDailyUnfound: String { "\(cubStem).daily.unfound" }
    /// The day a stage begins (puppy, teen, young wolf).
    public func cubStageNews(_ stage: CubStage) -> String { "\(cubStem).stage.\(stage.key).news" }

    // The card in «🏠 Дім» (`EstateController+Cub`).

    public func cubButton(wolf: Bool) -> String { "\(cubStem).button.\(wolf ? "wolf" : "cub")" }
    public func cubCardTitle(_ stage: CubStage) -> String { "\(cubStem).card.\(stage.key).title" }
    public func cubCardBody(_ stage: CubStage) -> String { "\(cubStem).card.\(stage.key).body" }
    /// `%{n}`.
    public var cubCardCare: String { "\(cubStem).card.care" }
    public var cubCardToday: String { "\(cubStem).card.today" }
    public var cubCardFed: String { "\(cubStem).card.fed" }
    public var cubCardDone: String { "\(cubStem).card.done" }
    public var cubCardFeed: String { "\(cubStem).card.feed" }
    public var cubCardStroke: String { "\(cubStem).card.stroke" }
    public func cubFed(_ stage: CubStage) -> String { "\(cubStem).fed.\(stage.key)" }
    public func cubStroked(_ stage: CubStage) -> String { "\(cubStem).stroked.\(stage.key)" }

    // The walk (`ExplorationController+Cub`): the start of an active walk, a
    // step card, and the death screen.

    public func cubEdge(_ stage: CubStage) -> String { "\(cubStem).edge.\(stage.key)" }
    /// One of `cubStepLineCount` lines under a step, numbered from 1.
    public func cubStepLine(_ number: Int, wolf: Bool) -> String {
        "\(cubStem).step.\(number).\(wolf ? "wolf" : "cub")"
    }
    public static let cubStepLineCount = 4
    public func cubDeath(wolf: Bool) -> String { "\(cubStem).death.\(wolf ? "wolf" : "cub")" }

    // The forest fight (`CombatController+Cub`): the line over the keyboard,
    // the button, and the ending (`%{enemy}`).

    public func cubChaseStand(wolf: Bool) -> String { "\(cubStem).chase.stand.\(wolf ? "wolf" : "cub")" }
    public var cubChaseButton: String { "\(cubStem).chase.button" }
    public func cubChaseDone(wolf: Bool) -> String { "\(cubStem).chase.done.\(wolf ? "wolf" : "cub")" }

    /// Every key the cub prints.
    public var cubKeys: [String] {
        var keys = [cubFindScene, cubFindNewborn, cubFindGrown, cubFindButton, cubFindPassed, cubFindTaken,
                    cubDailyUnfound, cubCardCare, cubCardToday, cubCardFed, cubCardDone, cubCardFeed, cubCardStroke,
                    cubChaseButton]
        for wolf in [false, true] {
            keys += [cubDaily(wolf: wolf), cubButton(wolf: wolf), cubDeath(wolf: wolf),
                     cubChaseStand(wolf: wolf), cubChaseDone(wolf: wolf)]
            keys += (1...Self.cubStepLineCount).map { cubStepLine($0, wolf: wolf) }
        }
        for stage in CubStage.allCases {
            keys += [cubCardTitle(stage), cubCardBody(stage), cubFed(stage), cubStroked(stage)]
            if stage != .blind { keys += [cubStageNews(stage), cubEdge(stage)] }
        }
        return keys
    }

    // MARK: Part 2 — the light, the carolers, the deer, the finale (2026-12-03,
    // `event-christmas-2026-part2.md`). Every icon is prepended in Swift; a
    // total that names 🌟 carries it inside its value, never before a `%{}`.

    // The light's receipt, on the bow, the host's carol and the caroler's
    // receipts (`%{n}`, `%{total}`), and its word inside a list of what came.
    public var lightGain: String { "\(stem).light.gain" }
    public var lightWord: String { "\(stem).light.word" }

    // The palace (`CapitalController+Carols`).
    public var carolButton: String { "\(stem).carol.button" }
    /// `%{n}`.
    public var carolListHeader: String { "\(stem).carol.list.header" }
    /// `%{done}`, `%{cap}`, `%{total}`.
    public var carolListToday: String { "\(stem).carol.list.today" }
    /// `%{nick}`, `%{estate}` — a window's button: the player first, then the
    /// manor (2026-12-24, the owner); no count on it (2026-12-20, the owner: «не треба писати кількість того,
    /// скільки разів в людини заколядували»; «· сьогодні ще ніхто» / «· сьогодні N з M» before).
    public var carolRow: String { "\(stem).carol.list.row" }
    public var carolNoWindows: String { "\(stem).carol.refuse.no_windows" }
    /// The window tapped went out or had its day's carols while the list stood
    /// on screen (2026-12-24): others may still shine, so never `carolNoWindows`.
    public var carolWindowTaken: String { "\(stem).carol.refuse.window_taken" }
    /// `%{time}`.
    public var carolLimit: String { "\(stem).carol.refuse.limit" }
    /// `%{estate}`.
    public var carolSameHouse: String { "\(stem).carol.refuse.same_house" }
    /// The window under the caroler's eyes (`%{estate}`, `%{level}`, `%{host}`).
    public var carolPickTitle: String { "\(stem).carol.pick.title" }
    /// «Господиня» / «Господар» — `.m` / `.f` in uk, by the host's gender.
    public var carolHostWord: String { "\(stem).carol.host_word" }
    public var carolPickPrompt: String { "\(stem).carol.pick.prompt" }

    // The road and the carol (`TravelService` + `CapitalController+Carols`).
    /// `%{estate}`, `%{time}`.
    public var carolRoad: String { "\(stem).carol.road" }
    /// `%{estate}`, `%{time}` — «⏳ Статус» on the way there (2026-12-24): the
    /// trip's row says «capital» on both legs, the caroler walks to the manor.
    public var carolRoadLeft: String { "\(stem).carol.road_left" }
    /// `%{estate}`. The plot that grew is the host's news alone (2026-12-06,
    /// the owner: the caroler's line names the manor and stops).
    public var carolDone: String { "\(stem).carol.done" }
    /// `%{n}` (by count) — carols left today; `carolDoneNone` when none.
    public var carolDoneLeft: String { "\(stem).carol.done.left" }
    public var carolDoneNone: String { "\(stem).carol.done.none" }
    public var carolDoneBack: String { "\(stem).carol.done.back" }
    /// `%{estate}`.
    public var carolWindowGone: String { "\(stem).carol.window_gone" }
    /// The window went out while the caroler stood at it (2026-12-06). No placeholder.
    public var carolWindowGoneWaiting: String { "\(stem).carol.window_gone_waiting" }
    /// The host's manor card at the end of the road (2026-12-06): `%{estate}`,
    /// and its button, «🎶» prepended in Swift.
    public var carolAtWindow: String { "\(stem).carol.at_window" }
    public var carolSingButton: String { "\(stem).carol.sing" }

    // The host's news (`CarolService.sendHostMessage`).
    /// `%{nick}`, `%{plot}`, `%{bonus}`.
    public var carolHostCame: String { "\(stem).carol.host.came" }
    /// `%{bowl}`.
    public var carolHostBowlLeft: String { "\(stem).carol.host.bowl_left" }
    /// `%{nick}`, `%{parts}` — the 12:00 sweep closing the host's question of a
    /// carol sung before 2026-12-20 (a row with `host_message_id`); a newer
    /// carol asks the host nothing. The host's «Подякувати» / «Обдарувати»,
    /// their question and the gift's screens went on 2026-12-20 (the owner).
    public var carolHostAuto: String { "\(stem).carol.host.auto" }

    // The caroler's receipts.
    /// `%{parts}`, `%{total}` — at the carol, in its own message (2026-12-20).
    public var carolDoneReward: String { "\(stem).carol.done.reward" }
    /// `%{estate}`, `%{parts}`, `%{total}` — the 12:00 sweep's.
    public var carolAuto: String { "\(stem).carol.auto" }
    public var carolKutiaLost: String { "\(stem).carol.kutia_lost" }

    // The host's window at the manor (`EstateController+Carols`).
    public var windowButton: String { "\(stem).window.button" }
    public var windowAskTitle: String { "\(stem).window.ask.title" }
    public var windowAskBody: String { "\(stem).window.ask.body" }
    public var windowAskLight: String { "\(stem).window.ask.light" }
    /// `%{bowl}`.
    public var windowLit: String { "\(stem).window.lit" }
    /// `%{bowl}`, `%{n}`, `%{cap}`.
    public var windowStatus: String { "\(stem).window.status" }
    /// The bowl's last portion went; one of the two below follows it — none on
    /// the holiday's last day, once its carols are done.
    public var windowEmpty: String { "\(stem).window.empty" }
    /// …with carols of today still to come: the same button lights it again.
    public var windowEmptyAgain: String { "\(stem).window.empty.again" }
    /// …with the day's carols done: not before 12:00 (2026-12-24, the owner).
    public var windowEmptyDone: String { "\(stem).window.empty.done" }
    /// The manor's line in the button's place, and the answer to an old button,
    /// once the window has had its day's carols (2026-12-24).
    public var windowDoneToday: String { "\(stem).window.done_today" }
    /// `%{parts}` — the finale's leftover.
    public var windowClosed: String { "\(stem).window.closed" }

    // The deer — the 12:00 message, the walk, the fight's end, the sled.
    public var deerDaily: String { "\(stem).deer.daily" }
    public func deerTrack(_ track: DeerTrack) -> String { "\(stem).deer.track.\(track.rawValue)" }
    /// `%{km}` — the day's first carol.
    public var deerHint: String { "\(stem).deer.hint" }
    /// The meeting's line — the deer alone (2026-12-06: no beast, no fight).
    public var deerScene: String { "\(stem).deer.scene" }
    public var deerChoice: String { "\(stem).deer.choice" }
    public var deerBow: String { "\(stem).deer.bow" }
    public var deerShoot: String { "\(stem).deer.shoot" }
    public var deerLeave: String { "\(stem).deer.leave" }
    public var deerBowed: String { "\(stem).deer.bowed" }
    public var deerShootAsk: String { "\(stem).deer.shoot.ask" }
    public var deerShootYes: String { "\(stem).deer.shoot.yes" }
    public var deerShootNo: String { "\(stem).deer.shoot.no" }
    public var deerShot: String { "\(stem).deer.shot" }
    /// `%{item}`.
    public var deerShotGot: String { "\(stem).deer.shot.got" }
    public var deerShotStored: String { "\(stem).deer.shot.stored" }
    public var deerLeft: String { "\(stem).deer.left" }
    public var deerSaleButton: String { "\(stem).deer.sale.button" }
    public var deerSaleBag: String { "\(stem).deer.sale.bag" }
    public var deerSaleWarehouse: String { "\(stem).deer.sale.warehouse" }
    /// `%{item}` — the manor, once after a sale from the warehouse.
    public var deerSaleNote: String { "\(stem).deer.sale.note" }

    // The finale (the watchman, `notice` of kind `farewell`).
    public var farewellDeer: String { "\(stem).farewell.deer" }
    public var farewellDeerCold: String { "\(stem).farewell.deer.cold" }
    public var farewellAlone: String { "\(stem).farewell.alone" }
    public var farewellAloneCold: String { "\(stem).farewell.alone.cold" }
    public var farewellNoCub: String { "\(stem).farewell.no_cub" }
    /// `%{n}` — the cub's care turned into light.
    public var farewellGain: String { "\(stem).farewell.gain" }
    /// `%{n}`.
    public var farewellTotal: String { "\(stem).farewell.total" }

    /// Every key part 2 prints, for the blocks the event has.
    public func partTwoKeys(carols: Bool, deer: Bool, farewell: Bool) -> [String] {
        var keys: [String] = []
        if carols || deer || farewell { keys += [lightGain, lightWord] }
        if carols {
            keys += [carolButton, carolListHeader, carolListToday, carolRow, carolNoWindows, carolWindowTaken,
                     carolLimit, carolSameHouse, carolPickTitle,
                     carolHostWord, carolPickPrompt, carolRoad, carolRoadLeft, carolDone, carolDoneLeft, carolDoneNone,
                     carolDoneBack, carolWindowGone, carolWindowGoneWaiting, carolAtWindow, carolSingButton, carolHostCame, carolHostBowlLeft,
                     carolHostAuto, carolDoneReward, carolAuto, carolKutiaLost,
                     windowButton, windowAskTitle, windowAskBody, windowAskLight, windowLit, windowStatus, windowEmpty,
                     windowEmptyAgain, windowEmptyDone, windowDoneToday,
                     windowClosed]
        }
        if deer {
            keys += [deerDaily, deerHint, deerScene, deerChoice, deerBow, deerShoot, deerLeave, deerBowed,
                     deerShootAsk, deerShootYes, deerShootNo, deerShot, deerShotGot, deerShotStored, deerLeft,
                     deerSaleButton, deerSaleBag, deerSaleWarehouse, deerSaleNote]
            keys += DeerTrack.allCases.map(deerTrack)
        }
        if farewell {
            keys += [farewellDeer, farewellDeerCold, farewellAlone, farewellAloneCold, farewellNoCub, farewellGain,
                     farewellTotal]
        }
        return keys
    }

    /// Every key the event prints, with the path in `events.json` that asks
    /// for it. The validator requires all of them in both locales.
    public static func required(for event: EventDTO, at index: Int) -> [(key: String, path: String)] {
        let keys = EventKeys(event.id)
        let base = "events[\(index)]"
        var out: [(String, String)] = []
        for (i, notice) in event.notices.enumerated() {
            // A farewell's text is each reader's own (`farewell*`, below).
            if notice.kind != EventNoticeKind.farewell.rawValue {
                out.append((keys.notice(notice.id), "\(base).notices[\(i)]"))
            }
            if notice.kind == EventNoticeKind.finale.rawValue {
                out.append((keys.finaleMine, "\(base).notices[\(i)]"))
                out.append((keys.finaleNone, "\(base).notices[\(i)]"))
            }
        }
        for (i, rollover) in event.rollovers.enumerated() {
            out.append((keys.rollover(rollover.id), "\(base).rollovers[\(i)]"))
        }
        // Every holiday day's notice is given its `%{flask}`, whichever day's
        // text asks for it.
        if !event.rollovers.isEmpty {
            out.append((keys.rolloverFlaskTaken, "\(base).rollovers"))
            out.append((keys.rolloverFlaskWaiting, "\(base).rollovers"))
        }
        // The manor and the capital's «King is ill» lines, only for a holiday
        // with a manor (2026-12-03: the Christmas event has none).
        if event.hasManor {
            for key in [keys.entrance, keys.entranceButton, keys.entranceNoFlask, keys.entranceGone, keys.entranceElsewhere,
                        keys.confirm, keys.confirmBlood, keys.confirmBag, keys.confirmBagEmpty,
                        keys.confirmEnter, keys.confirmStay, keys.manorGate, keys.manorTitle, keys.manorBlood, keys.noWayBack,
                        keys.closed, keys.death, keys.deathBlood, keys.deathLoss, keys.deathLossNone,
                        keys.palace, keys.welcomeTail, keys.tavern, keys.fortune,
                        keys.palaceStory, keys.palaceScribe, keys.palaceTake, keys.flaskTaken] {
                out.append((key, base))
            }
        }
        if event.cub != nil {
            for key in keys.cubKeys {
                out.append((key, "\(base).cub"))
            }
        }
        let farewell = event.notices.contains { $0.kind == EventNoticeKind.farewell.rawValue }
        for key in keys.partTwoKeys(carols: event.carols != nil, deer: event.deer != nil, farewell: farewell) {
            out.append((key, base))
        }
        for (i, room) in event.rooms.enumerated() {
            out.append((keys.room(room.id), "\(base).rooms[\(i)]"))
        }
        for (i, find) in event.findList.enumerated() {
            out.append((keys.findText(find.id), "\(base).finds[\(i)]"))
        }
        // The prize screen (2026-11-01), only for a holiday that pays one.
        if event.rewards != nil {
            for key in [keys.rewardKing, rewardPlace, rewardButton, rewardReceived, rewardBalance, rewardInBag,
                        rewardBagFull, rewardElsewhere] {
                out.append((key, "\(base).rewards"))
            }
        }
        for (i, creature) in event.creatures.enumerated() {
            let path = "\(base).creatures[\(i)]"
            out.append((keys.creatureName(creature.id), path))
            out.append((keys.kill(creature.id), path))
            for room in event.rooms {
                out.append((keys.encounter(creature.id, room: room.id), path))
            }
        }
        return out
    }
}
