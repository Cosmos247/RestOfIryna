//
//  BrychkaCatalog.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 17.12.2026.
//
//  The Brychka (`stable.json` → `brychka`, `content/spec/spec-brychka.md`): a
//  façade over the snapshot, like `WagonCatalog` and `HorseCatalog`. It is the
//  wagon — the same places and cargo — hired for zlatnyks in the Chancellery,
//  and faster than anything silver buys.
//

import Foundation

public enum BrychkaCatalog {
    /// Offered at all: the file names it and it has a length to hire.
    public static var offered: Bool {
        Catalogs.current.brychkaTravelSeconds != nil && !lengths.isEmpty
    }

    /// Wall-clock seconds of a crossing while the Brychka rides along,
    /// compressed by `time.scale` like the road's own. Nil when none is offered.
    public static var travelSeconds: TimeInterval? {
        Catalogs.current.brychkaTravelSeconds.map { Double($0) / Catalogs.current.timeScale }
    }

    /// The lengths the Chancellery offers, shortest first.
    public static var lengths: [ZlatnykHireLengthDTO] { Catalogs.current.brychkaLengths }

    /// The length behind a button. Nil for an index a reload removed.
    public static func length(at index: Int) -> ZlatnykHireLengthDTO? {
        lengths.indices.contains(index) ? lengths[index] : nil
    }

    /// Wall-clock seconds a length lasts — game minutes, divided by `time.scale`.
    public static func seconds(of length: ZlatnykHireLengthDTO) -> TimeInterval {
        Double(length.minutes) * 60.0 / Catalogs.current.timeScale
    }

    /// The cheapest length's price — the list's «від 🟡 N».
    public static var cheapest: Int? { lengths.map(\.zlatnyks).min() }
}
