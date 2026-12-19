//
//  MealMathTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.11.2026.
//
//  The bag card's many-portion button, pinned on the sample the owner picked
//  it from (2026-11-01): a level-5 mage, a pool of 125, forest berries at +4
//  and the Governor's Feast at +72.
//

import XCTest
@testable import ROISim

final class MealMathTests: XCTestCase {

    private func berries(vigor: Int, held: Int) -> MealMath.Bulk? {
        MealMath.bulk(vigor: vigor, maxVigor: 125, vigorPerPortion: 4, held: held)
    }

    /// 105 missing takes 27 berries; four cannot fill it, so the button eats them all.
    func testFewerThanNeededEatsThemAll() {
        XCTAssertEqual(berries(vigor: 20, held: 4), .all(4))
    }

    func testEnoughFillsThePoolAndNoMore() {
        XCTAssertEqual(berries(vigor: 20, held: 30), .toFull(27))
        XCTAssertEqual(berries(vigor: 117, held: 30), .toFull(2))
    }

    /// The count rounds up: the last portion tops the pool out and loses the rest.
    func testTheLastPortionMayOverflow() {
        XCTAssertEqual(MealMath.bulk(vigor: 20, maxVigor: 125, vigorPerPortion: 72, held: 5), .toFull(2))
    }

    /// One portion is the plain «Зʼїсти»; a full pool and a lone unit get nothing.
    func testNoButtonWhenItWouldBeTheSingleTap() {
        XCTAssertNil(berries(vigor: 122, held: 30))
        XCTAssertNil(berries(vigor: 125, held: 30))
        XCTAssertNil(berries(vigor: 20, held: 1))
    }

    /// A food that restores no Vigor (a potion's HP, a raw ingredient) has no such button.
    func testNothingToFillWithoutVigor() {
        XCTAssertNil(MealMath.bulk(vigor: 20, maxVigor: 125, vigorPerPortion: 0, held: 6))
    }

    func testTheCountIsWhatTheButtonEats() {
        XCTAssertEqual(MealMath.Bulk.toFull(27).count, 27)
        XCTAssertEqual(MealMath.Bulk.all(4).count, 4)
    }

    // MARK: - The warehouse at the manor (2026-12-19, the owner's pick: the bag first)

    /// The quiz's sample: Vigor 40/130, 🌰 +5, three in the bag and twenty in
    /// the warehouse. The bag alone offered «Зʼїсти всі (3)»; with the
    /// warehouse the button reads «До повної снаги (18)» — three from the bag,
    /// fifteen from the warehouse.
    func testTheSampleFillsFromTheBagThenTheWarehouse() {
        XCTAssertEqual(MealMath.bulk(vigor: 40, maxVigor: 130, vigorPerPortion: 5, held: 3), .all(3))
        XCTAssertEqual(MealMath.bulk(vigor: 40, maxVigor: 130, vigorPerPortion: 5, held: 3 + 20), .toFull(18))
        let draw = MealMath.draw(portions: 18, bag: 3, stored: 20)
        XCTAssertEqual(draw.fromBag, 3)
        XCTAssertEqual(draw.fromStored, 15)
    }

    /// A bag that covers the meal leaves the warehouse untouched.
    func testABagThatCoversItLeavesTheWarehouse() {
        let draw = MealMath.draw(portions: 4, bag: 6, stored: 20)
        XCTAssertEqual(draw.fromBag, 4)
        XCTAssertEqual(draw.fromStored, 0)
    }

    /// Even all of both stores short of full: «Зʼїсти всі (N)» eats both whole.
    func testAllOfBothStores() {
        XCTAssertEqual(MealMath.bulk(vigor: 0, maxVigor: 130, vigorPerPortion: 5, held: 2 + 5), .all(7))
        let draw = MealMath.draw(portions: 7, bag: 2, stored: 5)
        XCTAssertEqual(draw.fromBag, 2)
        XCTAssertEqual(draw.fromStored, 5)
    }

    /// Away from the manor the warehouse counts 0, and the split is the bag
    /// alone; a meal larger than both stores is never paid in full.
    func testAwayFromTheManorItIsTheBag() {
        let draw = MealMath.draw(portions: 3, bag: 3, stored: 0)
        XCTAssertEqual(draw.fromBag, 3)
        XCTAssertEqual(draw.fromStored, 0)
        let short = MealMath.draw(portions: 10, bag: 3, stored: 4)
        XCTAssertEqual(short.fromBag + short.fromStored, 7, "the eat path refuses a meal the stores cannot pay")
    }
}
