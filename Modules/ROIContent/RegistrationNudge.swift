//
//  RegistrationNudge.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The one reminder a stalled registration gets (2026-12-16, the owner's
//  picks after the day's read: 30 of 86 accounts stood somewhere between the
//  gender and the estate's name). Once per account, when its step has stood
//  `realTime.registrationNudgeAfter` (an hour); its line names the step, and
//  its «▶️ Продовжити» shows the step again — any `reg:` tap another step does
//  not own already does that, and mid-fight the combat router redraws the fight.
//
//  Pure, so the watchman's SQL selection and the tests ask one rule.
//

import Foundation

public enum RegistrationNudge {

    /// The `reg:` callback on the reminder's button. No step owns it, so the
    /// registration redraws the step the player stands on.
    public static let resumeCallback = "reg:resume"

    /// The reminder's line for a step: 0 (the language) and 1 (the gender) share
    /// one, as both ask who the player is. Nil once registration is done.
    public static func key(forStep step: Int) -> String? {
        switch step {
        case ...1: return "registration.nudge.gender"
        case 2:    return "registration.nudge.name"
        case 3:    return "registration.nudge.class"
        case 4:    return "registration.nudge.oath"
        case 5:    return "registration.nudge.dog"
        case 6:    return "registration.nudge.estate"
        default:   return nil
        }
    }

    /// Whether the reminder is owed: registration unfinished, none sent yet, and
    /// the current step stamped at least `after` seconds ago. A step never
    /// stamped (a row from before the stamp, the migration aside) is not owed.
    public static func isDue(step: Int, doneStep: Int, stepAt: Date?, nudgedAt: Date?, now: Date,
                             after: TimeInterval) -> Bool {
        guard step < doneStep, nudgedAt == nil, let stepAt else { return false }
        return now.timeIntervalSince(stepAt) >= after
    }
}
