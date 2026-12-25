//
//  QuietRestartTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//

import XCTest
@testable import ROIContent

final class QuietRestartTests: XCTestCase {
    /// The mark serves one boot: with none a restart speaks, after one it speaks again.
    func testTheMarkServesOneRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let mark = folder.appendingPathComponent(".quiet-restart")
        func take() -> Bool { QuietRestart.take(in: folder.path) { XCTFail("\($0)") } }

        XCTAssertFalse(take())
        XCTAssertTrue(FileManager.default.createFile(atPath: mark.path, contents: nil))
        XCTAssertTrue(take())
        XCTAssertFalse(FileManager.default.fileExists(atPath: mark.path))
        XCTAssertFalse(take())
    }
}
