//
//  HomeHaulTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  «📦 Викласти на склад» under a return's «Принесено:» (2026-12-19, the
//  owner's pick «в»: exactly the list). The arithmetic of one tap
//  (`HomeHaulMath.plan`), which `WarehouseService.deposit(listed:)` computes
//  from its own reads and then writes.
//

import XCTest
@testable import ROIContent

final class HomeHaulTests: XCTestCase {

    private typealias Line = HomeHaulMath.Line

    /// The sample shown to the owner: a walk's list, the bag right after the door.
    private let listed = [
        Line(itemId: "food.forest_berries", quantity: 4),
        Line(itemId: "mat.herb_thyme", quantity: 1),
        Line(itemId: "mat.hide", quantity: 2),
        Line(itemId: "mat.iron_ore", quantity: 3),
        Line(itemId: "mat.pine_lumber", quantity: 6),
        Line(itemId: "mat.trophy_fang", quantity: 1),
    ]
    private var bagAtTheDoor: [String: Int] {
        Dictionary(uniqueKeysWithValues: listed.map { ($0.itemId, $0.quantity) })
    }

    func testTheWholeListGoesWhenThereIsRoom() {
        let plan = HomeHaulMath.plan(listed: listed, inBag: bagAtTheDoor, room: 200 - 38)
        XCTAssertEqual(plan.moves, listed)
        XCTAssertEqual(plan.moved, 17)
        XCTAssertTrue(plan.left.isEmpty)
    }

    /// The owner's «в»: the list, not every unit of its items the bag holds —
    /// the brus carried from home before the walk stays in the bag.
    func testOnlyTheListedUnitsGoNotTheBagsWholePile() {
        var bag = bagAtTheDoor
        bag["mat.pine_lumber"] = 10
        bag["food.cooked_stew"] = 3
        let plan = HomeHaulMath.plan(listed: listed, inBag: bag, room: 500)
        XCTAssertEqual(plan.moves.first { $0.itemId == "mat.pine_lumber" }?.quantity, 6)
        XCTAssertNil(plan.moves.first { $0.itemId == "food.cooked_stew" }, "an unlisted dish stays in the bag")
        XCTAssertEqual(plan.moved, 17)
    }

    /// The room is filled in the list's order, the last line cut short; what
    /// did not fit is `left`, and the tap reports a partial move.
    func testTheRoomCutsTheListInItsOrder() {
        let plan = HomeHaulMath.plan(listed: listed, inBag: bagAtTheDoor, room: 6)
        XCTAssertEqual(plan.moves, [Line(itemId: "food.forest_berries", quantity: 4),
                                    Line(itemId: "mat.herb_thyme", quantity: 1),
                                    Line(itemId: "mat.hide", quantity: 1)])
        XCTAssertEqual(plan.left, [Line(itemId: "mat.hide", quantity: 1),
                                   Line(itemId: "mat.iron_ore", quantity: 3),
                                   Line(itemId: "mat.pine_lumber", quantity: 6),
                                   Line(itemId: "mat.trophy_fang", quantity: 1)])
        XCTAssertEqual(plan.moved, 6)
    }

    /// Eaten, sold or thrown away since the door: what is not in the bag is
    /// not moved, and it is not «left» either — the list is then done.
    func testWhatTheBagNoLongerHoldsIsSimplyNotThere() {
        var bag = bagAtTheDoor
        bag["food.forest_berries"] = 1
        bag["mat.iron_ore"] = nil
        let plan = HomeHaulMath.plan(listed: listed, inBag: bag, room: 200)
        XCTAssertEqual(plan.moves.first { $0.itemId == "food.forest_berries" }?.quantity, 1)
        XCTAssertNil(plan.moves.first { $0.itemId == "mat.iron_ore" })
        XCTAssertEqual(plan.moved, 11)
        XCTAssertTrue(plan.left.isEmpty)
    }

    /// A full warehouse moves nothing and keeps the whole list: the offer stands.
    func testAFullWarehouseMovesNothingAndKeepsTheList() {
        for room in [0, -5] {
            let plan = HomeHaulMath.plan(listed: listed, inBag: bagAtTheDoor, room: room)
            XCTAssertTrue(plan.moves.isEmpty, "room \(room)")
            XCTAssertEqual(plan.left, listed, "room \(room)")
        }
    }

    /// Nothing listed left in the bag: neither moved nor left — the offer closes.
    func testAnEmptiedBagLeavesNothing() {
        let plan = HomeHaulMath.plan(listed: listed, inBag: ["food.cooked_stew": 3], room: 200)
        XCTAssertTrue(plan.moves.isEmpty)
        XCTAssertTrue(plan.left.isEmpty)
    }

    func testTheRowKeepsTheListAndRefusesWhatItCannotRead() {
        XCTAssertEqual(HomeHaulMath.decode(HomeHaulMath.encode(listed)), listed)
        XCTAssertNil(HomeHaulMath.decode("not a list"))
    }
}
