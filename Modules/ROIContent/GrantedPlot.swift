//
//  GrantedPlot.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.11.2026.
//
//  The plot every estate starts with (2026-11-01, `spec-progression.md` §8).
//  The owner's idea: a plot that opens together with the estate and that the
//  player never chooses — the hazel, in slot 1, yielding forest nuts — so the
//  first explorations have a little food at home and the plot loop is on the
//  screen before the player builds a plot of their own.
//
//  `plots.json` marks such a type `"granted" : true`. What follows from it,
//  each read here or beside the rule it bends:
//  - it stands in slot index 0, and the claim refuses that slot whatever
//    stands there (`PlotService`);
//  - the picker never offers it and the claim refuses it;
//  - it is planted RIPE when the estate is named, its harvest clock one full
//    fill back (`PlotFileDTO.fillIntervals`), with the ready push already
//    marked sent;
//  - it never counts as a plot the player built — not for the price's N
//    (`PlotBuildCost.nextPlotNumber`) and not for the King's `claim_plot`;
//  - `estate_upgrades.json` → `plotSlotsByTier` counts its slot, so every tier
//    lists one more slot than a player builds on, and `FoodBudget` adds its
//    yield to every estate instead of enumerating it as a choice.
//

import Foundation

public enum GrantedPlot {

    /// The slot a granted plot stands in — «Ділянка 1» on every screen.
    public static let slotIndex = 0

    // `intervalsToFill(capacity:ratePerInterval:)` read a fill off the hourly
    // rate until 2026-11-11. A full takes `PlotFileDTO.fillIntervals` at every
    // level since plots have levels, so the ripe clock is set that far back.
}

extension PlotFileDTO {
    /// The types the estate grants, in file order. The validator holds a
    /// bundle to at most one, since there is one slot to stand in.
    public var grantedTypes: [String] { types.filter(\.granted).map(\.type) }

    /// The rows a player can build, in file order — the picker's list, the
    /// build-price tables and `FoodBudget`'s choices.
    public var buildableTypes: [PlotTypeDTO] { types.filter { !$0.granted } }
}
