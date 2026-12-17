//
//  StableDTO.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 08.11.2026.
//
//  `stable.json` (schema v33, 2026-11-08, `content/spec/spec-wagon.md`) — what
//  the stable on Поділ hires out:
//  - the wagon («🫏 Віз»): a second store for anything the warehouse takes, that
//    rides with the player between the estate and the capital — and slows the
//    road while it does (the owner, the same day: three minutes, not two);
//  - the Rysak («🐴 Рисак», 2026-11-09, `content/spec/spec-horse.md`): a faster
//    horse for the same road, which never speeds the wagon up.
//
//  The lengths and their prices are the owner's: the longest is the cheapest
//  per minute, a rule the validator holds for both offers, so a `/reload` that
//  breaks it is refused rather than installed.
//

import Foundation

public struct StableFileDTO: Codable, Sendable, Equatable {
    public let horse: HorseDTO
    public let wagon: WagonDTO
    /// The Brychka (2026-12-17, `content/spec/spec-brychka.md`): the same
    /// wagon, hired for zlatnyks in the Chancellery and faster than anything
    /// silver buys. Optional, so an older bundle still decodes and offers none.
    public let brychka: ZlatnykHireDTO?
    /// The Skakun (2026-12-17, `content/spec/spec-skakun.md`): the Rysak's
    /// row, hired for zlatnyks in the Chancellery — as fast as the Brychka,
    /// cheaper, and carrying nothing. Optional, like the Brychka.
    public let skakun: ZlatnykHireDTO?

    public init(horse: HorseDTO, wagon: WagonDTO, brychka: ZlatnykHireDTO? = nil, skakun: ZlatnykHireDTO? = nil) {
        self.horse = horse
        self.wagon = wagon
        self.brychka = brychka
        self.skakun = skakun
    }
}

/// A hire sold for zlatnyks in the Chancellery — the Brychka
/// (`spec-brychka.md`) and the Skakun (`spec-skakun.md`): its crossing and its
/// lengths. Places it has none of its own: the Brychka IS the wagon, cargo and
/// all, and the Skakun carries nothing.
public struct ZlatnykHireDTO: Codable, Sendable, Equatable {
    /// A crossing between the estate and the capital while it runs, in game
    /// seconds — the Brychka's while it rides along, the Skakun's alone.
    public let travelSeconds: Int
    /// The lengths, shortest first.
    public let lengths: [ZlatnykHireLengthDTO]

    public init(travelSeconds: Int, lengths: [ZlatnykHireLengthDTO]) {
        self.travelSeconds = travelSeconds
        self.lengths = lengths
    }
}

/// One length of a zlatnyk hire, paid in the Chancellery.
public struct ZlatnykHireLengthDTO: Codable, Sendable, Equatable {
    /// Game minutes, authored at time scale 1 and divided by it where used.
    public let minutes: Int
    /// What this length costs, in zlatnyks.
    public let zlatnyks: Int

    public init(minutes: Int, zlatnyks: Int) {
        self.minutes = minutes
        self.zlatnyks = zlatnyks
    }
}

public struct HorseDTO: Codable, Sendable, Equatable {
    /// A crossing between the estate and the capital on the Rysak, in game
    /// seconds — the wagon's whole minutes cannot say 1 min 30 s. Always
    /// shorter than the road's own crossing.
    public let travelSeconds: Int
    /// The rental lengths, shortest first.
    public let lengths: [WagonLengthDTO]

    public init(travelSeconds: Int, lengths: [WagonLengthDTO]) {
        self.travelSeconds = travelSeconds
        self.lengths = lengths
    }
}

public struct WagonDTO: Codable, Sendable, Equatable {
    /// Places, in units — the bag's own accounting.
    public let capacity: Int
    /// A crossing between the estate and the capital while the wagon rides along, in
    /// game minutes — never shorter than the road's own `travelMinutes`.
    public let travelMinutes: Int
    /// The rental lengths, shortest first.
    public let lengths: [WagonLengthDTO]

    public init(capacity: Int, travelMinutes: Int, lengths: [WagonLengthDTO]) {
        self.capacity = capacity
        self.travelMinutes = travelMinutes
        self.lengths = lengths
    }
}

/// One rental length at the stable, the wagon's and the Rysak's alike.
public struct WagonLengthDTO: Codable, Sendable, Equatable {
    /// Game minutes, authored at time scale 1 and divided by it where used.
    public let minutes: Int
    /// What this length costs, paid at the stable.
    public let silver: Int

    public init(minutes: Int, silver: Int) {
        self.minutes = minutes
        self.silver = silver
    }
}
