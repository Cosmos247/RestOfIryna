//
//  TavernTally.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  What one tavern round does to a player's record at that game (2026-12-22,
//  the chat bot's card, `spec-chat-bot.md` §3.2). A win grows the wins, the
//  streak and the silver won; a loss ends the running streak and adds its stake
//  to the silver lost; a tie — the stake handed back — touches nothing.
//

public struct TavernTally: Equatable, Sendable {
    public enum Round: Sendable { case win, lose, tie }

    public var wins = 0
    public var losses = 0
    /// The streak running now, and the longest ever.
    public var streak = 0
    public var bestStreak = 0
    /// Net of the stake: a win of 50 is 50 won, not the 100 handed over.
    public var silverWon = 0
    public var silverLost = 0

    public init(wins: Int = 0, losses: Int = 0, streak: Int = 0, bestStreak: Int = 0,
                silverWon: Int = 0, silverLost: Int = 0) {
        self.wins = wins
        self.losses = losses
        self.streak = streak
        self.bestStreak = bestStreak
        self.silverWon = silverWon
        self.silverLost = silverLost
    }

    public func after(_ round: Round, wager: Int) -> TavernTally {
        var next = self
        switch round {
        case .win:
            next.wins += 1
            next.streak += 1
            next.bestStreak = max(bestStreak, next.streak)
            next.silverWon += wager
        case .lose:
            next.losses += 1
            next.streak = 0
            next.silverLost += wager
        case .tie:
            break
        }
        return next
    }
}
