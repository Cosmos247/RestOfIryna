//
//  ScreenWidthTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  Buttons as wide as their text (2026-12-19, a player's two screenshots: the
//  bag's «🍖 Їжа» cut «🌰 Лісові горіхи × 3» and «🧪 Настоянки» cut «🧪🌿
//  Настоянка чебрецю × 3»). The widening itself, on those two screens — and a
//  guard over the bot's sources: every direct send under inline buttons goes
//  through `widenedForButtons`, so a new screen cannot forget it.
//

import XCTest
@testable import ROIContent

final class ScreenWidthTests: XCTestCase {

    private let filler = String(ScreenWidth.filler)

    // MARK: - Measuring

    func testALetterIsOneAndAnEmojiTwo() {
        XCTAssertEqual(ScreenWidth.units("Їжа"), 3)
        XCTAssertEqual(ScreenWidth.units("🍖"), 2)
        XCTAssertEqual(ScreenWidth.units("⚔️"), 2, "a BMP sign asking for a picture")
        XCTAssertEqual(ScreenWidth.units("🧪🌼"), 4)
        XCTAssertEqual(ScreenWidth.units("🐈‍⬛"), 2, "a joined sequence is one picture")
        XCTAssertEqual(ScreenWidth.units("× 3"), 3)
    }

    func testThePlayerSeesNeitherTagsNorEntities() {
        XCTAssertEqual(ScreenWidth.visibleLines("🍖 <b>Їжа</b>\n<i>a &lt; b &amp; c</i>"), ["🍖 Їжа", "a < b & c"])
    }

    /// A row shares the bubble: two buttons ask twice their longer label.
    func testARowAsksForEachOfItsButtons() {
        let one = ScreenWidth.needed(rows: [["Картопля × 3"]])
        let two = ScreenWidth.needed(rows: [["Картопля × 3", "Так"]])
        XCTAssertEqual(two, 2 * one)
    }

    // MARK: - The two screenshots

    private let food = [["🌰 Лісові горіхи × 3"], ["🥔 Картопля × 3"], ["🥩 Сире м'ясо × 1"], ["🔙 До категорій"]]
    private let potions = [["🧪🌿 Настоянка чебрецю × 3"], ["🔙 До категорій"]]

    func testTheBagsCategoriesAreCarriedOutToTheirButtons() {
        for (title, rows) in [("🍖 <b>Їжа</b>", food), ("🧪 <b>Настоянки</b>", potions)] {
            let text = ScreenWidth.widened(title, rows: rows)
            XCTAssertTrue(text.hasPrefix(title), "the words and tags stay as they were")
            XCTAssertEqual(text.replacingOccurrences(of: filler, with: ""), title, "only the invisible run is added")
            let width = ScreenWidth.units(ScreenWidth.visibleLines(text)[0])
            XCTAssertGreaterThanOrEqual(width, ScreenWidth.needed(rows: rows), title)
        }
    }

    /// The negative: without the run the title is narrower than its widest
    /// button — the test above passes because of the widening.
    func testUnwidenedTheTitleIsTooNarrow() {
        XCTAssertLessThan(ScreenWidth.units("🍖 Їжа"), ScreenWidth.needed(rows: food))
    }

    // MARK: - What it leaves alone

    func testAWideTextIsLeftAsItWas() {
        let text = "🎒 <b>Сумка</b>\nНатисніть на річ, щоб відкрити її картку й побачити, що вона дає."
        XCTAssertEqual(ScreenWidth.widened(text, rows: food), text)
    }

    func testNoButtonsNothingAdded() {
        XCTAssertEqual(ScreenWidth.widened("🍖 <b>Їжа</b>", rows: []), "🍖 <b>Їжа</b>")
    }

    func testWideningTwiceAddsNothing() {
        let once = ScreenWidth.widened("🍖 <b>Їжа</b>", rows: food)
        XCTAssertEqual(ScreenWidth.widened(once, rows: food), once)
    }

    /// The run ends the FIRST line; the lines under it keep their place.
    func testTheRunEndsTheFirstLine() {
        let text = ScreenWidth.widened("<b>⬆️ Що покласти?</b>\nЗайнято: 12", rows: food)
        let lines = text.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("<b>⬆️ Що покласти?</b>") && lines[0].hasSuffix(filler), lines[0])
        XCTAssertEqual(lines[1], "Зайнято: 12")
    }

    /// Never past what a phone holds on a line — the run would wrap onto a
    /// blank line of its own — and never past Telegram's 4,096.
    func testTheCaps() {
        let huge = [[String(repeating: "Ж", count: 80)]]
        let text = ScreenWidth.widened("<b>Т</b>", rows: huge)
        XCTAssertLessThanOrEqual(ScreenWidth.units(ScreenWidth.visibleLines(text)[0]), ScreenWidth.maxUnits)
        let long = "<b>Т</b>\n" + String(repeating: "а\n", count: 2040)
        XCTAssertLessThanOrEqual(ScreenWidth.widened(long, rows: food).utf16.count, ScreenWidth.messageLimit)
    }

    // MARK: - The guard over the bot

    /// Every `TGSendMessageParams(…)` in the bot that carries a `replyMarkup`
    /// sends its text through `widenedForButtons` — a reply keyboard passes
    /// through it untouched, so the rule has no exceptions to remember.
    func testEveryDirectSendUnderButtonsIsWidened() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Swift")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        var checked = 0
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            var rest = Substring(source)
            while let start = rest.range(of: "TGSendMessageParams(") {
                let call = Self.balancedCall(rest[start.upperBound...])
                rest = rest[start.upperBound...]
                guard call.contains("replyMarkup:"), !call.contains("replyMarkup: nil") else { continue }
                checked += 1
                XCTAssertTrue(call.contains("widenedForButtons("),
                              "\(file.lastPathComponent): a send under buttons not widened — \(call.prefix(120))")
            }
        }
        XCTAssertGreaterThan(checked, 20, "the scan must find the sends it guards")
    }

    /// The arguments of a call, from just after its `(` to its matching `)`,
    /// string literals (and their interpolations) skipped.
    private static func balancedCall(_ text: Substring) -> Substring {
        var depth = 1
        var inString = false
        // The depth each open interpolation `\(` began at: its `)` returns
        // to the string it interrupted.
        var interpolations: [Int] = []
        var index = text.startIndex
        while index < text.endIndex {
            let c = text[index]
            let next = text.index(after: index)
            if inString {
                if c == "\\" {
                    if next < text.endIndex, text[next] == "(" {
                        interpolations.append(depth)
                        depth += 1
                        inString = false
                        index = text.index(after: next)
                        continue
                    }
                    index = next < text.endIndex ? text.index(after: next) : text.endIndex
                    continue
                }
                if c == "\"" { inString = false }
            } else if c == "\"" {
                inString = true
            } else if c == "(" {
                depth += 1
            } else if c == ")" {
                depth -= 1
                if let open = interpolations.last, open == depth {
                    interpolations.removeLast()
                    inString = true
                } else if depth == 0 {
                    return text[text.startIndex..<index]
                }
            }
            index = next
        }
        return text
    }
}
