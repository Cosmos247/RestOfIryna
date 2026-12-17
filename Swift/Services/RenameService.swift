//
//  RenameService.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 16.12.2026.
//
//  The Chancellery's rename charters (2026-12-16, the owner's quizzes,
//  `content/spec/spec-chancellery.md`): for zlatnyks, the scribe rewrites the
//  player's nickname or the estate's name.
//  - Only the price limits how often; nothing is free.
//  - The old nickname is free at once: the key moves with the name
//    (`User.setNickname`), and nobody holds it after.
//  - A nickname is unique by `PlayerNameRules`'s key: asked here, and the
//    UNIQUE index on `users.nickname_key` judges a name taken a moment ago.
//    Estate names may repeat.
//
//  What the player typed is read by `CharterRename` before it reaches here;
//  this is the write, after `ClassChangeService.perform`'s shape.
//

import Fluent
import Foundation

public enum RenameService {

    public enum Refusal: Error, Equatable {
        /// The name held now — a second tap after the first committed finds it.
        case unchanged
        /// Another player holds the nickname, by the check or by the index.
        case taken
        case notEnough(have: Int, need: Int)
    }

    public struct Outcome: Sendable {
        public let old: String
        public let new: String
        public let balanceAfter: Int
    }

    /// The name a target names on a player.
    static func current(_ target: CharterRename.Target, of user: User) -> String? {
        switch target {
        case .nickname:   return user.nickname
        case .estateName: return user.estateName
        }
    }

    /// Whether another player holds `name` — asked when the name is typed, so
    /// the preview never shows a name the seal would refuse. Estate names may
    /// repeat.
    static func isTaken(_ name: String, _ target: CharterRename.Target, for user: User,
                        on db: any Database) async throws -> Bool {
        guard target == .nickname else { return false }
        return try await NameService.isTaken(name, except: user.id, on: db)
    }

    /// Pays and rewrites the name in ONE transaction: the zlatnyks, the
    /// player's row and the purchase log commit together or not at all. The
    /// work is done on a row loaded inside the transaction, and copied onto
    /// `session` — the cached object itself — only once it has committed, so a
    /// refused save leaves the session as it was.
    public static func perform(_ session: User, _ target: CharterRename.Target, to newName: String,
                               item: TreasuryItemDTO, on db: any Database) async throws -> Outcome {
        let userId = try session.requireID()
        let result: (row: User, old: String, left: Int)
        do {
            result = try await db.transaction { tx -> (User, String, Int) in
                // Cannot be missing: it is the session's own row.
                guard let row = try await User.find(userId, on: tx) else { throw Refusal.unchanged }
                // The database is the judge, and it is asked before the price:
                // a second tap after the first has committed finds the name
                // already written and is told so, whatever the balance left.
                let old = current(target, of: row) ?? ""
                guard old != newName else { throw Refusal.unchanged }
                if try await isTaken(newName, target, for: row, on: tx) { throw Refusal.taken }
                guard let left = try await ZlatnykService.spend(item.price, from: userId, on: tx) else {
                    let have = (try? await ZlatnykService.balance(of: userId, on: tx)) ?? 0
                    throw Refusal.notEnough(have: have, need: item.price)
                }
                switch target {
                case .nickname:   row.setNickname(newName)
                case .estateName: row.estateName = newName
                }
                try await row.save(on: tx)
                // The log keeps who bought it as they were called then.
                let buyer = target == .nickname ? old : row.nickname
                try await ZlatnykPurchase(userId: userId, telegramId: row.telegramId, nickname: buyer,
                                          itemId: item.id, price: item.price, detail: "\(old) → \(newName)",
                                          balanceAfter: left).save(on: tx)
                return (row, old, left)
            }
        } catch let refusal as Refusal {
            throw refusal
        } catch let error where target == .nickname && NameService.isTakenByIndex(error) {
            // A name taken a moment ago: the index refused the save, and the
            // transaction took the zlatnyks back with it.
            throw Refusal.taken
        }
        switch target {
        case .nickname:
            session.nickname = result.row.nickname
            session.nicknameKey = result.row.nicknameKey
        case .estateName:
            session.estateName = result.row.estateName
        }
        await sessionCache.update(session)
        appState?.logger.info("[TREASURY] \(item.id) «\(result.old)» → «\(newName)» by \(session.telegramId), 🟡 \(item.price)")
        return Outcome(old: result.old, new: newName, balanceAfter: result.left)
    }
}
