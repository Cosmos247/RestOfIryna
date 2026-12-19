//
//  RecipeNoteTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  A recipe stays in the journal after it is made (2026-12-19, a player's ask,
//  the owner's pick): a dish, a workshop craft or a tincture is made again and
//  again, so its note keeps showing what the next one lacks until the player
//  takes it out by hand. Until then the craft funnel and the brew deleted it at
//  the first success (`recipeMade`, gone).
//
//  The journal lives in the bot's Fluent graph, out of this target's reach, so
//  this is a guard over the bot's sources: nothing but the player's own taps
//  (`toggle`, `remove`) and `live`'s reading of finished upgrades deletes a note.
//

import XCTest

final class RecipeNoteTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Swift")

    /// A file's code with its comment lines dropped, so a comment that names
    /// the journal is not mistaken for a call into it.
    private static func code(_ relative: String) throws -> String {
        let source = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        return source.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// Neither the craft funnel (the kitchen and the workshop) nor the fortune
    /// teller's brew reaches into the journal.
    func testNeitherACraftNorABrewTouchesTheJournal() throws {
        for file in ["Services/CraftingService.swift", "Services/TinctureService.swift"] {
            let code = try Self.code(file)
            XCTAssertTrue(code.contains("func "), "\(file) was read")
            XCTAssertFalse(code.contains("RecipeNoteService."), "\(file) calls into the journal")
            XCTAssertFalse(code.contains("RecipeNote.query"), "\(file) queries the journal")
        }
    }

    /// Outside the service the bot asks the journal only the player's own
    /// questions, and no direct query deletes a note.
    func testOnlyThePlayersTapsAndLiveRemoveANote() throws {
        let allowed: Set<String> = ["ToggleResult", "capacity", "isPinned", "live", "remove", "toggle"]
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Self.root, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "RecipeNoteService.swift" }
        XCTAssertGreaterThan(files.count, 100, "the scan must find the bot's sources")
        let member = try NSRegularExpression(pattern: #"RecipeNoteService\.([A-Za-z]+)"#)
        var calls = 0
        for file in files {
            let relative = String(file.path.dropFirst(Self.root.path.count + 1))
            let code = try Self.code(relative)
            let range = NSRange(code.startIndex..., in: code)
            for match in member.matches(in: code, range: range) {
                let name = String(code[Range(match.range(at: 1), in: code)!])
                calls += 1
                XCTAssertTrue(allowed.contains(name), "\(relative): RecipeNoteService.\(name) — a note leaves only by the player's hand")
            }
            // A direct query ends at its first terminal call; it may update
            // (the class change re-points a weapon note) but never delete.
            var rest = Substring(code)
            while let start = rest.range(of: "RecipeNote.query(") {
                rest = rest[start.upperBound...]
                let terminals = [".delete(", ".update(", ".all(", ".first(", ".count("]
                let first = terminals.compactMap { rest.range(of: $0) }.min { $0.lowerBound < $1.lowerBound }
                XCTAssertNotEqual(first.map { String(rest[$0]) }, ".delete(", "\(relative): a query deletes a note")
            }
        }
        XCTAssertGreaterThan(calls, 10, "the scan must find the journal's callers")
    }
}
