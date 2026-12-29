//
//  ForestMixTests.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.12.2026.
//
//  A beast past its own ground (`spec-bestiary.md` §18): 5% of the meetings for
//  each one behind, the rest for the km's own. The shares are the owner's pick,
//  read off the shipped files through the function the game picks with.
//

import XCTest
@testable import ROIContent
import ROISim

final class ForestMixTests: XCTestCase {

    private static let contentRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("content/data")

    private struct Forest {
        let ids: [String]
        let beasts: [ForestMix.Beast]
        let horizon: Int?
        let roaming: RoamingTuningDTO

        /// The share of every beast met at `km`, by short id.
        func shares(_ km: Int, _ roaming: RoamingTuningDTO? = nil) -> [String: Double] {
            let weights = ForestMix.weights(of: beasts, km: km, horizon: horizon, roaming: roaming ?? self.roaming)
            let total = weights.reduce(0, +)
            return Dictionary(uniqueKeysWithValues: zip(ids, weights).filter { $1 > 0 }.map { ($0, $1 / total) })
        }
    }

    private func shipped() throws -> ContentBundle { try ContentLoader.load(from: Self.contentRoot) }

    private func forest() throws -> Forest {
        let s = try shipped()
        let weight = Dictionary(uniqueKeysWithValues: s.enemyArchetypes.map { ($0.id, $0.spawnWeight) })
        let beasts = s.enemies.map {
            ForestMix.Beast(band: $0.depth?.closedRange ?? 0...0, beyondHorizon: $0.beyondHorizon,
                            weight: $0.spawnWeight ?? weight[$0.archetype] ?? 1)
        }
        return Forest(ids: s.enemies.map { $0.id.replacingOccurrences(of: "enemy.", with: "") }, beasts: beasts,
                      horizon: ForestHorizon.km(of: beasts.map(\.band).filter { $0 != 0...0 }),
                      roaming: try XCTUnwrap(s.tuning).exploration.roaming)
    }

    private func assertShares(_ got: [String: Double], _ expected: [String: Double], _ km: Int,
                              line: UInt = #line) {
        XCTAssertEqual(Set(got.keys), Set(expected.keys), "km \(km)", line: line)
        for (id, share) in expected { XCTAssertEqual(got[id] ?? 0, share, accuracy: 1e-9, "\(id) at km \(km)", line: line) }
    }

    /// The owner's numbers, as the spec's table was signed off.
    func testTheSignedOffShares() throws {
        let f = try forest()
        XCTAssertEqual(f.roaming, RoamingTuningDTO(each: 0.05, most: 0.65))
        assertShares(f.shares(1), ["wild_viper": 1], 1)
        assertShares(f.shares(5), ["wild_eagle": 0.95, "wild_viper": 0.05], 5)
        assertShares(f.shares(10), ["wild_boar": 0.54, "rabid_fox": 0.36, "wild_viper": 0.05, "wild_eagle": 0.05], 10)
        assertShares(f.shares(20), ["wild_buffalo": 0.7, "wild_viper": 0.05, "wild_eagle": 0.05, "wild_boar": 0.05,
                                    "rabid_fox": 0.05, "wild_moose": 0.05, "wild_stag": 0.05], 20)
        let deep = f.shares(45)
        XCTAssertEqual(deep.count, 14, "everyone is met beside the rabid bear")
        XCTAssertEqual(deep["rabid_bear"] ?? 0, 0.35, accuracy: 1e-9)
        for (id, share) in deep where id != "rabid_bear" { XCTAssertEqual(share, 0.05, accuracy: 1e-9, id) }
        // Past the horizon the two marked beasts are at home, so twelve are behind.
        for km in [50, 70, 500] {
            let far = f.shares(km)
            XCTAssertEqual(far["rabid_pack"] ?? 0, 0.4 * 40 / 48, accuracy: 1e-9)
            XCTAssertEqual(far["rabid_bear"] ?? 0, 0.4 * 8 / 48, accuracy: 1e-9)
            XCTAssertEqual(far["wild_viper"] ?? 0, 0.05, accuracy: 1e-9)
        }
    }

    /// Nobody is met before their own first km, nobody goes missing after it,
    /// and the dummy and the dog are met nowhere.
    func testNobodyComesEarlyAndNobodyGoesMissing() throws {
        let f = try forest()
        for km in 1...100 {
            let met = f.shares(km)
            XCTAssertEqual(met.values.reduce(0, +), 1, accuracy: 1e-9, "km \(km)")
            for (id, beast) in zip(f.ids, f.beasts) {
                let expected = beast.band != 0...0 && beast.band.lowerBound <= km
                XCTAssertEqual(met[id] != nil, expected, "\(id) at km \(km)")
            }
            XCTAssertNil(met["training_dummy"]); XCTAssertNil(met["rabid_dog"])
        }
    }

    /// `each` 0 is the forest of before to the bit — the same weights, so the
    /// same roll picks the same beast — and so is a km with nobody behind.
    func testOffIsTheForestOfBefore() throws {
        let f = try forest()
        for km in 1...100 {
            let before = f.beasts.map {
                $0.band != 0...0 && ForestHorizon.covers($0.band, beyondHorizon: $0.beyondHorizon, km: km, horizon: f.horizon)
                    ? $0.weight : 0
            }
            XCTAssertEqual(ForestMix.weights(of: f.beasts, km: km, horizon: f.horizon, roaming: .off), before, "km \(km)")
            let now = ForestMix.weights(of: f.beasts, km: km, horizon: f.horizon, roaming: f.roaming)
            if km <= 4 { XCTAssertEqual(now, before, "km \(km)") } else { XCTAssertNotEqual(now, before, "km \(km)") }
        }
    }

    /// Raised past the cap, the beasts behind share `most` evenly and the
    /// locals keep the rest.
    func testTheCap() throws {
        let f = try forest()
        let raised = RoamingTuningDTO(each: 0.1, most: 0.65)
        let bison = f.shares(20, raised), bear = f.shares(45, raised)
        XCTAssertEqual(bison["wild_buffalo"] ?? 0, 0.4, accuracy: 1e-9, "six at 10% are under the cap")
        XCTAssertEqual(bear["rabid_bear"] ?? 0, 0.35, accuracy: 1e-9)
        XCTAssertEqual(bear["wild_viper"] ?? 0, 0.05, accuracy: 1e-9)
    }

    /// A hole in the bands stays a hole: whoever is behind does not fill it.
    func testAKmWithoutLocalsBringsNobody() {
        let beasts = [ForestMix.Beast(band: 1...4, beyondHorizon: false, weight: 10),
                      .init(band: 8...9, beyondHorizon: true, weight: 10), .init(band: 0...0, beyondHorizon: false, weight: 10)]
        let on = RoamingTuningDTO(each: 0.05, most: 0.65)
        XCTAssertEqual(ForestMix.weights(of: beasts, km: 6, horizon: 9, roaming: on), [0, 0, 0])
        XCTAssertEqual(ForestMix.weights(of: beasts, km: 8, horizon: 9, roaming: on), [0.05, 0.95, 0])
        XCTAssertEqual(ForestMix.weights(of: beasts, km: 12, horizon: 9, roaming: on), [0.05, 0.95, 0], "the marked one is at home there")
    }

    // MARK: - The file and the validator

    /// Required: a file without it would quietly put the walls back.
    func testTheFileMustNameIt() throws {
        let url = Self.contentRoot.appendingPathComponent("tuning/exploration.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertNoThrow(try JSONDecoder().decode(ExplorationTuningDTO.self, from: JSONSerialization.data(withJSONObject: json)))
        json["roaming"] = nil
        XCTAssertThrowsError(try JSONDecoder().decode(ExplorationTuningDTO.self, from: JSONSerialization.data(withJSONObject: json)))
    }

    private func rules(_ each: Double, _ most: Double) throws -> [String] {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("mix-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: Self.contentRoot, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let url = copy.appendingPathComponent("tuning/exploration.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["roaming"] = ["each": each, "most": most]
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        return ContentValidator.validate(try ContentLoader.load(from: copy), localizations: nil).issues.map(\.rule)
            .filter { $0 == "tuning.exploration.roaming_range" }
    }

    func testTheRuleFailsOnItsMistakes() throws {
        for (each, most) in [(0.05, 0.65), (0, 0), (0, 0.65), (0.5, 0.5)] { XCTAssertEqual(try rules(each, most), [], "\(each) \(most)") }
        for (each, most) in [(-0.05, 0.65), (0.05, 1), (0.05, 0), (0.7, 0.65), (0.05, -1)] {
            XCTAssertEqual(try rules(each, most).count, 1, "\(each) \(most)")
        }
    }

    // MARK: - The opening's ledger

    /// The ledger prices the same forest: nothing moves on km 1–4, and past them
    /// the viper from behind makes a kill at km 5 worth a little less.
    func testTheOpeningReadsTheSameMix() throws {
        let content = GameContent(try shipped())
        let depths = try XCTUnwrap(OpeningLedger.measure(content: content, runs: 40, seed: 7)).depths
        XCTAssertEqual(depths.prefix(4).map(\.km), [1, 3, 5, 6])
        XCTAssertEqual(depths[0].xpPerKill, 13, accuracy: 0.001)
        XCTAssertEqual(depths[2].xpPerKill, 0.95 * 38 + 0.05 * 13, accuracy: 0.001)
        XCTAssertEqual(depths[2].mobLevels, [2], "the column lists who is at home")
    }
}
