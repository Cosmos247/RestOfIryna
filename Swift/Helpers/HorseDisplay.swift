//
//  HorseDisplay.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 09.11.2026.
//
//  How the Rysak («🐴 Рисак», `content/spec/spec-horse.md` §4) is phrased where
//  more than one screen names it — and, while its part of the clock runs, the
//  Skakun («🏇 Скакун», 2026-12-17, `content/spec/spec-skakun.md` §3.6). The
//  time left goes through `Countdown`, like every other.
//
//  🐴 is prepended here, never typed ahead of a placeholder in a template:
//  Lingo drops a `%{var}` that follows a supplementary-plane emoji.
//

import Foundation
@preconcurrency import Lingo

enum HorseDisplay {
    static let icon = "🐴"
    /// The Skakun's own (the owner's pick, 2026-12-17, over the Rysak's 🐴).
    static let skakunIcon = "🏇"

    /// The icon of the hire as it stands: the Skakun's while its part runs.
    static func icon(for status: HorseService.Status, now: Date = Date()) -> String {
        status.isFast(now: now) ? skakunIcon : icon
    }

    /// «🐴 Рисак: ще 2год 58хв» — the profile's line. While the Skakun's part
    /// runs it names the Skakun and counts the Skakun's time:
    /// «🏇 Скакун: ще 6дн 23год».
    static func statusLine(_ status: HorseService.Status, lingo: Lingo, locale: String, now: Date = Date()) -> String {
        let fast = status.isFast(now: now)
        return "\(icon(for: status, now: now)) " + lingo.localize(fast ? "skakun.status.line" : "horse.status.line",
                                                                 locale: locale, interpolations: [
            "time": Countdown.format(fast ? status.fastSecondsLeft(now: now) : status.secondsLeft(now: now),
                                     lingo: lingo, locale: locale)
        ])
    }

    /// «Скакун ваш ще 6дн 23год, далі рисак ще 2год» — the Chancellery's card
    /// and the stable say what follows the Skakun (`spec-skakun.md` §3.6). Nil
    /// while no Skakun part runs.
    static func skakunYours(_ status: HorseService.Status?, lingo: Lingo, locale: String, now: Date = Date()) -> String? {
        guard let status, status.isFast(now: now) else { return nil }
        let time = Countdown.format(status.fastSecondsLeft(now: now), lingo: lingo, locale: locale)
        let rest = status.plainSecondsAfterFast(now: now)
        return rest > 0
            ? lingo.localize("skakun.yours_then", locale: locale, interpolations: [
                "time": time, "rest": Countdown.format(rest, lingo: lingo, locale: locale)])
            : lingo.localize("skakun.yours", locale: locale, interpolations: ["time": time])
    }
}
