//
//  HomeHaul.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  The list under a return's «📦 Викласти на склад» (2026-12-19, the owner's
//  picks): what the last walk home or 🏕 report printed under «Принесено:»,
//  kept past the expedition row the door deletes, because the button acts on
//  exactly that list. One settled a player — the latest return's: a newer
//  return's row is written beside it and replaces it once its message is out,
//  taking the older message's button away (`HomeHaulService.settle`). The tap
//  moves it and deletes the row.
//
//  `text` is the message as it was sent: the tap's answer edits it in place —
//  the list stays, the button goes, the result is its last line — and an HTML
//  message cannot be rebuilt from what Telegram hands back with the tap.
//
//  `items` holds item ids and is deliberately NOT read by `LiveReferenceQuery`
//  (an id a reload removed is skipped by the tap, like an item the bag no
//  longer holds). The table cascades with the player and is in
//  `WipeForRebalance.playerTables`.
//

import Fluent
import Foundation

public final class HomeHaul: Model, @unchecked Sendable {
    public static let schema = "home_hauls"

    @ID(key: .id)
    public var id: UUID?

    @Parent(key: "user_id")
    public var user: User

    /// `[HomeHaulMath.Line]` as JSON, in the list's order.
    @Field(key: "items")
    public var items: String

    /// The message as sent, HTML, before the tap's result line.
    @Field(key: "text")
    public var text: String

    /// The message that carries the button — nil until it is sent, and for
    /// good if the send failed.
    @OptionalField(key: "message_id")
    public var messageId: Int?

    @Timestamp(key: "created_at", on: .create)
    public var createdAt: Date?

    public init() {}

    public init(userID: UUID, lines: [HomeHaulMath.Line], text: String) {
        self.$user.id = userID
        self.items = HomeHaulMath.encode(lines)
        self.text = text
        self.messageId = nil
    }

    public var lines: [HomeHaulMath.Line]? { HomeHaulMath.decode(items) }
}
