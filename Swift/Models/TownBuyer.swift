//
//  TownBuyer.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.12.2026.
//
//  Who in town buys from the player's bag: the trader, and since 2026-12-23 the
//  fortune teller (`content/spec/spec-teller-buys.md`). The quantity question,
//  «💰 Продати всі» and the sale itself (`TraderService.sell`) are one for both
//  and ask this what a unit is worth. The raw value opens the buyer's callbacks
//  (`trader:sellall:…`, `teller:sellall:…`).
//

import Foundation

public enum TownBuyer: String, Sendable {
    case trader
    case teller

    /// Silver for one unit, or nil for a thing this buyer does not take — an
    /// old button after a `/reload` included.
    public func price(of itemId: String) -> Int? {
        switch self {
        case .trader: return TraderCatalog.find(itemId)?.sellPacketSilver
        case .teller: return FortuneCatalog.buys.first { $0.itemId == itemId }?.silver
        }
    }
}
