//
//  RegistrationFunnelTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The registration's three fixes of 2026-12-16 (the owner's picks after the
//  day's read — 30 of 86 accounts stood somewhere between the gender and the
//  estate's name): the Telegram profile's name offered on a button, the
//  «taken» hint built on the name's core, and the one reminder after an hour.
//  Each rule fails on purpose here; the copy each names exists in both
//  languages.
//

import XCTest
@testable import ROIContent

final class RegistrationFunnelTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func table(_ locale: String) throws -> [String: String] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Localizations/\(locale).json"))
        return try JSONDecoder().decode([String: String].self, from: data)
    }

    // MARK: - The profile's name on a button

    func testAProfileNameThatPassesTheRuleIsOffered() {
        XCTAssertEqual(PlayerNameRules.profileOffer("Oleksandr"), "Oleksandr")
        XCTAssertEqual(PlayerNameRules.profileOffer("  Макс "), "Макс")
        // Stored as it would be: the keyboard's apostrophe becomes U+0027.
        XCTAssertEqual(PlayerNameRules.profileOffer("Дарʼя"), "Дар'я")
    }

    func testAProfileNameTheRuleRefusesIsNotOffered() {
        XCTAssertNil(PlayerNameRules.profileOffer(nil))
        XCTAssertNil(PlayerNameRules.profileOffer("   "))
        XCTAssertNil(PlayerNameRules.profileOffer("℣iktor"))                 // a letter the rule does not know
        XCTAssertNil(PlayerNameRules.profileOffer("Я"))                      // too short
        XCTAssertNil(PlayerNameRules.profileOffer(String(repeating: "я", count: 21)))
        XCTAssertNil(PlayerNameRules.profileOffer("Alex&"))
    }

    // MARK: - The «taken» hint

    /// «Вовк 7», never «🐺 Вовк 🔥 7»: an emoji stands only at an end, so the
    /// example builds on the core — and the example itself passes the rule.
    func testTheTakenExampleBuildsOnTheCoreAndPassesTheRule() {
        XCTAssertEqual(PlayerNameRules.coreName("🐺 Вовк 🔥"), "Вовк")
        XCTAssertEqual(PlayerNameRules.coreName("Вовк"), "Вовк")
        for name in ["Вовк", "🐺 Вовк", "Вовк 🔥", "Дар'я", "Dark_Knight"] {
            let example = PlayerNameRules.coreName(name) + " 7"
            XCTAssertNil(PlayerNameRules.violation(of: example, length: PlayerNameRules.nicknameLength), example)
            XCTAssertNotEqual(PlayerNameRules.uniqueKey(example), PlayerNameRules.uniqueKey(name), example)
        }
        // What the hint does NOT suggest, and why: an emoji or a joiner leaves
        // the name the same name (`spec-names.md` §4).
        XCTAssertEqual(PlayerNameRules.uniqueKey("🐺 Вовк"), PlayerNameRules.uniqueKey("Вовк"))
        XCTAssertEqual(PlayerNameRules.uniqueKey("Во-вк"), PlayerNameRules.uniqueKey("Вовк"))
    }

    // MARK: - The one reminder

    func testEveryUnfinishedStepHasItsLineAndADoneOneNone() {
        XCTAssertEqual(RegistrationNudge.key(forStep: 0), "registration.nudge.gender")
        XCTAssertEqual(RegistrationNudge.key(forStep: 1), "registration.nudge.gender")
        XCTAssertEqual(RegistrationNudge.key(forStep: 2), "registration.nudge.name")
        XCTAssertEqual(RegistrationNudge.key(forStep: 3), "registration.nudge.class")
        XCTAssertEqual(RegistrationNudge.key(forStep: 4), "registration.nudge.oath")
        XCTAssertEqual(RegistrationNudge.key(forStep: 5), "registration.nudge.dog")
        XCTAssertEqual(RegistrationNudge.key(forStep: 6), "registration.nudge.estate")
        XCTAssertNil(RegistrationNudge.key(forStep: 7))
    }

    func testTheReminderIsDueOnceAfterTheHour() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func due(step: Int = 2, stepAt: Date?, nudgedAt: Date? = nil) -> Bool {
            RegistrationNudge.isDue(step: step, doneStep: 7, stepAt: stepAt, nudgedAt: nudgedAt, now: now, after: 3600)
        }
        XCTAssertTrue(due(stepAt: now.addingTimeInterval(-3600)))
        XCTAssertTrue(due(stepAt: now.addingTimeInterval(-86_400)))
        XCTAssertFalse(due(stepAt: now.addingTimeInterval(-3599)))            // not an hour yet
        XCTAssertFalse(due(stepAt: now.addingTimeInterval(-7200), nudgedAt: now.addingTimeInterval(-60)))  // sent
        XCTAssertFalse(due(step: 7, stepAt: now.addingTimeInterval(-7200)))   // registered
        XCTAssertFalse(due(stepAt: nil))                                      // never stamped
    }

    /// The hour is data (`tuning/time.json` → `realTime`), and the shipped
    /// one is the owner's.
    func testTheShippedDelayIsAnHour() throws {
        let bundle = try ContentLoader.load(from: Self.root.appendingPathComponent("content/data"))
        XCTAssertEqual(try XCTUnwrap(bundle.tuning).time.realTime.registrationNudgeAfter, 3600)
    }

    // MARK: - The copy

    func testEveryLineTheseFixesPrintExistsInBothLanguages() throws {
        let keys = (0...6).compactMap { RegistrationNudge.key(forStep: $0) } + [
            "registration.nudge.resume",
            "registration.nickname.type_hint", "registration.nickname.tg_taken", "registration.nickname.taken",
            "registration.estate.type_hint",
        ]
        for locale in ["uk", "en"] {
            let strings = try table(locale)
            for key in keys {
                XCTAssertNotNil(strings[key], "\(locale): \(key)")
            }
            // The «taken» line names the name and builds its example.
            XCTAssertTrue(strings["registration.nickname.taken"]?.contains("%{example}") == true, locale)
            XCTAssertTrue(strings["registration.nickname.type_hint"]?.contains("%{max}") == true, locale)
        }
    }

    /// «😻» as a name used to read «мінімум 2 символи» — two were typed. The
    /// line now says what counts (2026-12-17, the owner's pick), for the
    /// nickname and the estate alike; and the forest edge's newcomer line exists.
    func testTheTooShortLineSaysEmojiDoNotCount() throws {
        for locale in ["uk", "en"] {
            let strings = try table(locale)
            for key in ["registration.nickname.too_short", "registration.estate.too_short"] {
                let line = try XCTUnwrap(strings[key], "\(locale): \(key)")
                XCTAssertTrue(line.contains(locale == "uk" ? "емодзі" : "emoji"), "\(locale): \(key)")
            }
            XCTAssertNotNil(strings["exploration.edge.newcomer"], locale)
        }
        // Why the line is right: an emoji-only name has no core.
        XCTAssertEqual(PlayerNameRules.violation(of: "😻", length: PlayerNameRules.estateNameLength), .tooShort)
        XCTAssertEqual(PlayerNameRules.violation(of: "😼🙀", length: PlayerNameRules.estateNameLength), .tooShort)
    }
}
