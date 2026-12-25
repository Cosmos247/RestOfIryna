//
//  CardStore.swift
//  ArtaniaChat
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  Reads a player's card from the game's `chat_cards` view (`CreateChatCards`,
//  `AddForestFalls`) and the thanks they were given (`chat_thanks`) — the two
//  things the chat bot's database role may read.
//

import Fluent
import FluentPostgresDriver
import Foundation
import ROIContent
import SQLKit

struct CardStore: Sendable {
    let db: any Database
    /// `arena.json`: the leagues, and the honor of a player never at the arena.
    /// That file alone and not the whole bundle, whose schema check would stop
    /// this bot whenever the game's content moved ahead of it.
    let arena: ArenaFileDTO

    private struct Row: Decodable {
        let nickname: String?
        let gender: String?
        let character_class: String?
        let level: Int
        let estate_name: String?
        let estate_level: Int
        let deepest_km: Int
        let forest_falls: Int
        let thanks: Int
        let guild_emblem: String?
        let guild_name: String?
        let honor: Int?
        let place: Int
        let darts_wins: Int
        let darts_best_streak: Int
        let darts_silver_won: Int
        let darts_silver_lost: Int
        let dice_wins: Int
        let dice_best_streak: Int
        let dice_silver_won: Int
        let dice_silver_lost: Int
    }

    struct Player: Sendable {
        let telegramId: Int64
        let nickname: String
    }

    /// Every registered player's account and name, for the tags.
    func players() async throws -> [Player] {
        guard let sql = db as? any SQLDatabase else { return [] }
        return try await sql.raw("SELECT telegram_id, nickname FROM chat_cards WHERE nickname IS NOT NULL").all().map {
            Player(telegramId: try $0.decode(column: "telegram_id", as: Int64.self),
                   nickname: try $0.decode(column: "nickname", as: String.self))
        }
    }

    /// nil when this Telegram account has not finished registration.
    func card(telegramId: Int64) async throws -> GovernorCard? {
        guard let sql = db as? any SQLDatabase else { return nil }
        guard let row = try await sql.raw("""
            SELECT c.*, (SELECT COUNT(*) FROM chat_thanks t WHERE t.to_telegram_id = c.telegram_id) AS thanks
            FROM chat_cards c WHERE c.telegram_id = \(bind: telegramId)
            """).first(decoding: Row.self) else { return nil }
        let honor = row.honor ?? arena.startingHonor
        return GovernorCard(
            nickname: row.nickname ?? "—",
            gender: row.gender,
            characterClass: row.character_class,
            level: row.level,
            estateName: row.estate_name ?? "—",
            estateLevel: row.estate_level,
            guild: row.guild_name.map { name in [row.guild_emblem, name].compactMap { $0 }.joined(separator: " ") },
            deepestKm: row.deepest_km,
            forestFalls: row.forest_falls,
            thanks: row.thanks,
            honor: honor,
            leagueKey: (arena.leagues.last { honor >= $0.fromHonor } ?? arena.leagues.first)?.key ?? "",
            place: row.place,
            darts: TavernTally(wins: row.darts_wins, bestStreak: row.darts_best_streak,
                               silverWon: row.darts_silver_won, silverLost: row.darts_silver_lost),
            dice: TavernTally(wins: row.dice_wins, bestStreak: row.dice_best_streak,
                              silverWon: row.dice_silver_won, silverLost: row.dice_silver_lost)
        )
    }
}
