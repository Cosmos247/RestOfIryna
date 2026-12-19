//
//  GiftCommandTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  The developer's /silver and /give (2026-12-19): the number first, so a
//  nickname may hold spaces and digits; nothing is read from a malformed line.
//

import XCTest
@testable import ROIContent

final class GiftCommandTests: XCTestCase {

    func testTheArgumentsFollowTheCommandWord() {
        XCTAssertEqual(GiftCommand.arguments(of: "/silver 500 Teren"), "500 Teren")
        XCTAssertEqual(GiftCommand.arguments(of: "/silver@artania_gamebot  500 Teren "), "500 Teren")
        XCTAssertEqual(GiftCommand.arguments(of: "/silver"), "")
    }

    func testSilverReadsTheAmountThenTheWholeNick() {
        XCTAssertEqual(GiftCommand.silver("500 Teren"), .init(amount: 500, nick: "Teren"))
        XCTAssertEqual(GiftCommand.silver("50 Сірий Вовк 7"), .init(amount: 50, nick: "Сірий Вовк 7"))
        XCTAssertEqual(GiftCommand.silver("1 7Wolf"), .init(amount: 1, nick: "7Wolf"))
    }

    func testSilverRefusesAMalformedLine() {
        for line in ["", "500", "Teren 500", "0 Teren", "-5 Teren", "1.5 Teren", "\(GiftCommand.maxSilver + 1) Teren"] {
            XCTAssertNil(GiftCommand.silver(line), line)
        }
        XCTAssertNotNil(GiftCommand.silver("\(GiftCommand.maxSilver) Teren"))
    }

    func testGiveReadsTheCountTheIdThenTheWholeNick() {
        XCTAssertEqual(GiftCommand.give("3 food.hunters_stew Teren"),
                       .init(count: 3, itemId: "food.hunters_stew", nick: "Teren"))
        XCTAssertEqual(GiftCommand.give("1 mat.iron_ore Сірий Вовк"),
                       .init(count: 1, itemId: "mat.iron_ore", nick: "Сірий Вовк"))
    }

    func testGiveRefusesAMalformedLine() {
        for line in ["", "3", "3 food.hunters_stew", "food.hunters_stew 3 Teren", "0 mat.clay Teren",
                     "\(GiftCommand.maxCount + 1) mat.clay Teren"] {
            XCTAssertNil(GiftCommand.give(line), line)
        }
    }
}
