//
//  TavernRecord.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  One player's record at one tavern game — a row a game, written where a round
//  is settled (`CapitalController.runRound`). The game itself shows it nowhere:
//  the chat bot's card reads it through the `chat_cards` view. The arithmetic is
//  `TavernTally`.
//

import Fluent
import Foundation

/// The raw values are what `chat_cards` joins on.
public enum TavernGame: String, Sendable {
    case dice, darts
}

public final class TavernRecord: Model, @unchecked Sendable {
    public static let schema = "tavern_records"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    /// `TavernGame` raw value.
    @Field(key: "game")
    public var game: String

    @Field(key: "wins")
    public var wins: Int

    @Field(key: "losses")
    public var losses: Int

    @Field(key: "streak")
    public var streak: Int

    @Field(key: "best_streak")
    public var bestStreak: Int

    @Field(key: "silver_won")
    public var silverWon: Int

    @Field(key: "silver_lost")
    public var silverLost: Int

    public init() {}

    public init(userID: UUID, game: TavernGame) {
        self.$user.id = userID
        self.game = game.rawValue
        self.tally = TavernTally()
    }

    public var tally: TavernTally {
        get {
            TavernTally(wins: wins, losses: losses, streak: streak, bestStreak: bestStreak,
                        silverWon: silverWon, silverLost: silverLost)
        }
        set {
            wins = newValue.wins
            losses = newValue.losses
            streak = newValue.streak
            bestStreak = newValue.bestStreak
            silverWon = newValue.silverWon
            silverLost = newValue.silverLost
        }
    }

    /// One settled round. A player's rounds run one after another (the per-user
    /// chain), so read-then-write cannot lose one.
    public static func note(_ round: TavernTally.Round, wager: Int, game: TavernGame,
                            for user: User, on db: any Database) async throws {
        guard round != .tie else { return }
        let userId = try user.requireID()
        let row = try await query(on: db).filter(\.$user.$id == userId).filter(\.$game == game.rawValue).first()
            ?? TavernRecord(userID: userId, game: game)
        row.tally = row.tally.after(round, wager: wager)
        try await row.save(on: db)
    }
}
