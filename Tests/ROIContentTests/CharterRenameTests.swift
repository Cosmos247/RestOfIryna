//
//  CharterRenameTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The Chancellery's rename charters (2026-12-16, `spec-chancellery.md`): how a
//  typed answer is read, and the seal's stamp. Each verdict has its failing
//  case: the rule's refusals at both lengths, the current name, a button label
//  that the rule would pass, and the stamp telling two names apart inside
//  Telegram's 64 bytes.
//

import XCTest
@testable import ROIContent

final class CharterRenameTests: XCTestCase {

    private let labels: Set<String> = ["🏰 Маєток", "🏰 Estate", "🔙 Назад"]

    private func read(_ typed: String, current: String? = "Вовк",
                      _ target: CharterRename.Target = .nickname) -> CharterRename.Verdict {
        CharterRename.read(typed, current: current, target: target, buttonLabels: labels)
    }

    // MARK: - The answer

    func testANameTheRulePassesIsAcceptedAsItWillBeStored() {
        XCTAssertEqual(read("🐺 Сірий Вовк"), .accepted("🐺 Сірий Вовк"))
        // The rule's own normalization: three keyboard apostrophes, one stored.
        XCTAssertEqual(read("Дарʼя"), .accepted("Дар'я"))
    }

    func testTheRuleRefusesWithItsOwnReason() {
        // Registration's rule, edges included: a space there is refused, not trimmed.
        XCTAssertEqual(read(" Сірий Вовк"), .violation(.edgeSpace))
        XCTAssertEqual(read("В"), .violation(.tooShort))
        XCTAssertEqual(read(String(repeating: "в", count: 21)), .violation(.tooLong))
        XCTAssertEqual(read("Сірий  Вовк"), .violation(.consecutiveSpaces))
        XCTAssertEqual(read("Вовк<b>"), .violation(.invalidCharacters))
    }

    /// The nickname's 20 and the estate's 30 — registration's lengths.
    func testEachTargetHasRegistrationsLength() {
        let twentyFive = String(repeating: "я", count: 25)
        XCTAssertEqual(read(twentyFive, current: nil, .nickname), .violation(.tooLong))
        XCTAssertEqual(read(twentyFive, current: nil, .estateName), .accepted(twentyFive))
        XCTAssertEqual(CharterRename.Target.nickname.length, PlayerNameRules.nicknameLength)
        XCTAssertEqual(CharterRename.Target.estateName.length, PlayerNameRules.estateNameLength)
    }

    /// Exactly the current name buys nothing; the same unique key spelled
    /// otherwise is a rename.
    func testTheCurrentNameIsUnchangedButAnotherSpellingIsNot() {
        XCTAssertEqual(read("Вовк"), .unchanged)
        XCTAssertEqual(read("вовк"), .accepted("вовк"))
        XCTAssertEqual(read("🐺 Вовк"), .accepted("🐺 Вовк"))
        // No name yet (an estate never named): anything the rule passes.
        XCTAssertEqual(read("Тихий Яр", current: nil, .estateName), .accepted("Тихий Яр"))
    }

    /// «🏰 Маєток» passes the name rule; as a button's label it is a tap.
    func testAButtonLabelIsNotAnAnswer() {
        XCTAssertNil(PlayerNameRules.violation(of: "🏰 Маєток", length: PlayerNameRules.nicknameLength))
        XCTAssertEqual(read("🏰 Маєток"), .buttonLabel)
        XCTAssertEqual(read("🏰 Estate", current: nil, .estateName), .buttonLabel)
        XCTAssertEqual(read("🏰 Маєток Вовка", current: nil, .estateName), .accepted("🏰 Маєток Вовка"))
    }

    // MARK: - The seal

    func testTheStampTellsNamesApartAndIsStable() {
        XCTAssertEqual(CharterRename.stamp("Вовк"), CharterRename.stamp("Вовк"))
        XCTAssertNotEqual(CharterRename.stamp("Вовк"), CharterRename.stamp("вовк"))
        XCTAssertNotEqual(CharterRename.stamp("🐺 Вовк"), CharterRename.stamp("Вовк"))
        XCTAssertEqual(CharterRename.stamp(nil), CharterRename.stamp(""))
        for name in ["", "Вовк", "🐺 Сірий Вовк 🔥", String(repeating: "я", count: 30)] {
            let stamp = CharterRename.stamp(name)
            XCTAssertEqual(stamp.count, 8, name)
            XCTAssertTrue(stamp.allSatisfy(\.isHexDigit), name)
        }
    }

    /// The longest id the shelf has, the longest names and a four-digit price
    /// stay inside Telegram's 64 bytes, and read back as they were written.
    func testTheSealFitsACallbackAndReadsBack() {
        let old = "👨‍👩‍👧‍👦 " + String(repeating: "я", count: 20) + " 🏳️‍🌈"
        let new = String(repeating: "Ґ", count: 30)
        let data = CharterRename.sealData(itemId: "estate_name_change", old: old, new: new, price: 9999)
        XCTAssertLessThanOrEqual(data.utf8.count, 64, data)
        let seal = CharterRename.parseSeal(data)
        XCTAssertEqual(seal?.itemId, "estate_name_change")
        XCTAssertEqual(seal?.old, CharterRename.stamp(old))
        XCTAssertEqual(seal?.new, CharterRename.stamp(new))
        XCTAssertEqual(seal?.price, 9999)
        XCTAssertNil(CharterRename.parseSeal("treasury:rename_ok:name_change:abc"))
        XCTAssertNil(CharterRename.parseSeal("treasury:class_ok:class_change:warrior:mage:100"))
    }

    /// Every id the shelf holds fits the seal with a five-digit price.
    func testEveryShippedRenameFitsItsSeal() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("content/data")
        let items = try XCTUnwrap(ContentLoader.load(from: root).treasury).items
        let renames = items.filter { TreasuryKind(rawValue: $0.kind)?.renames != nil }
        XCTAssertEqual(renames.map(\.id), ["name_change", "estate_name_change"])
        for item in renames {
            XCTAssertLessThanOrEqual(
                CharterRename.sealData(itemId: item.id, old: "a", new: "b", price: 99_999).utf8.count, 64, item.id)
        }
        XCTAssertEqual(TreasuryKind.nameChange.renames, .nickname)
        XCTAssertEqual(TreasuryKind.estateNameChange.renames, .estateName)
        XCTAssertNil(TreasuryKind.classChange.renames)
    }
}
