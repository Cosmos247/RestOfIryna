//
//  FriendPagingTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 20.12.2026.
//
//  «👥 Запросити друзів» lists every friend, twenty a page (2026-12-20, the
//  owner's pick over «…і ще N»): the arrows name the neighbouring page's range.
//

import XCTest
@testable import ROIContent

final class FriendPagingTests: XCTestCase {

    func testTwentyAPageAndNeverNone() {
        XCTAssertEqual(FriendPaging.pageSize, 20)
        XCTAssertEqual(FriendPaging.pageCount(friends: 0), 1)
        XCTAssertEqual(FriendPaging.pageCount(friends: 8), 1, "the screenshot's eight: one page, no arrows")
        XCTAssertEqual(FriendPaging.pageCount(friends: 20), 1)
        XCTAssertEqual(FriendPaging.pageCount(friends: 21), 2)
        XCTAssertEqual(FriendPaging.pageCount(friends: 45), 3)
    }

    func testTheOffsetIsThePagesBefore() {
        XCTAssertEqual(FriendPaging.offset(ofPage: 1), 0)
        XCTAssertEqual(FriendPaging.offset(ofPage: 3), 40)
        XCTAssertEqual(FriendPaging.offset(ofPage: 0), 0, "a nonsense page reads as the first")
    }

    /// A button left in chat can name a page the list no longer has.
    func testAStalePageLandsInsideTheList() {
        XCTAssertEqual(FriendPaging.clamp(5, friends: 45), 3)
        XCTAssertEqual(FriendPaging.clamp(0, friends: 45), 1)
        XCTAssertEqual(FriendPaging.clamp(-2, friends: 0), 1)
        XCTAssertEqual(FriendPaging.clamp(2, friends: 45), 2)
    }

    /// «◀️ 1–20», «21–40 ▶️», a short last page «41–45», a lone friend «41».
    func testTheArrowsNameTheirRange() {
        XCTAssertEqual(FriendPaging.range(ofPage: 1, friends: 45), "1–20")
        XCTAssertEqual(FriendPaging.range(ofPage: 2, friends: 45), "21–40")
        XCTAssertEqual(FriendPaging.range(ofPage: 3, friends: 45), "41–45")
        XCTAssertEqual(FriendPaging.range(ofPage: 3, friends: 41), "41")
    }

    /// The carolers' windows turn the same way, ten a page (2026-12-24, the owner).
    func testTheCarolersWindowsAreTenAPage() {
        let size = CarolMath.windowsPerPage
        XCTAssertEqual(size, 10)
        XCTAssertEqual(FriendPaging.pageCount(friends: 0, size: size), 1)
        XCTAssertEqual(FriendPaging.pageCount(friends: 10, size: size), 1, "ten windows: no arrows")
        XCTAssertEqual(FriendPaging.pageCount(friends: 34, size: size), 4)
        XCTAssertEqual(FriendPaging.clamp(4, friends: 21, size: size), 3, "windows went out: the last page left")
        XCTAssertEqual(FriendPaging.range(ofPage: 1, friends: 34, size: size), "1–10")
        XCTAssertEqual(FriendPaging.range(ofPage: 4, friends: 34, size: size), "31–34")
        // Every window stands on exactly one page.
        let windows = Array(1...34)
        let paged = (1...4).flatMap { windows.dropFirst(FriendPaging.offset(ofPage: $0, size: size)).prefix(size) }
        XCTAssertEqual(paged, windows)
    }
}
