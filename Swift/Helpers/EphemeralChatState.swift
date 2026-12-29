//
//  EphemeralChatState.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 23.04.2026.
//
//  In-memory bookkeeping for transient bot state we want to track between
//  updates but never persist:
//
//    • Exploration picker — message ID of the inline picker shown on the
//      first Explore tap so we can delete it when the player navigates away.
//
//    • Warehouse withdraw-N — when the player taps the [✏️ N] button on a
//      warehouse row, we record (itemId + prompt message ID + warehouse
//      screen message ID). The very next text update is then interpreted
//      as the quantity to withdraw; cancel or completion clears the entry.
//
//  Intentionally NOT persisted. If the bot restarts mid-flow, any stale
//  prompt in the chat history is harmless — its inline [Cancel] button is
//  the only live affordance, and the controller treats a missing pending
//  entry as a no-op.
//

import Foundation

public actor EphemeralChatState {
    public static let shared = EphemeralChatState()

    private var pendingPickers: [Int64: Int] = [:]

    public func setPicker(telegramId: Int64, messageId: Int) {
        pendingPickers[telegramId] = messageId
    }

    public func takePicker(telegramId: Int64) -> Int? {
        pendingPickers.removeValue(forKey: telegramId)
    }

    // MARK: - Warehouse transfer-N (two-stage prompt)
    //
    // The `[✏️ N]` button opens a direction picker first (`Where? → To bag /
    // To warehouse`); the bot edits that same prompt into a quantity question
    // once direction is chosen, then awaits the player's typed number. Both
    // stages share one pending record per user, with `direction == nil`
    // representing the direction-picker stage and a set direction
    // representing the awaiting-number stage. Cancel works identically in
    // either stage — clear the entry and delete the prompt.

    public struct PendingWarehouseTransfer: Sendable {
        /// `put` / `take` move between the bag and the warehouse; `load` /
        /// `unload` between the warehouse and the wagon (2026-11-08).
        public enum Direction: String, Sendable { case put, take, load, unload }
        public let itemId: String
        public let promptMessageId: Int
        public let warehouseMessageId: Int
        /// Whether the warehouse screen is a photo caption rather than text.
        /// Recorded at the tap, because the number arrives as a plain message
        /// later and the screen it must refresh is no longer in hand — and
        /// guessing it wrong is what silently skipped the refresh: the estate
        /// root carries per-level artwork, so it is nearly always a caption.
        public let warehouseIsPhoto: Bool
        public var direction: Direction?
    }

    private var pendingWarehouseTransfers: [Int64: PendingWarehouseTransfer] = [:]

    public func setPendingWarehouseTransfer(
        telegramId: Int64,
        itemId: String,
        promptMessageId: Int,
        warehouseMessageId: Int,
        warehouseIsPhoto: Bool,
        direction: PendingWarehouseTransfer.Direction? = nil
    ) {
        pendingWarehouseTransfers[telegramId] = PendingWarehouseTransfer(
            itemId: itemId,
            promptMessageId: promptMessageId,
            warehouseMessageId: warehouseMessageId,
            warehouseIsPhoto: warehouseIsPhoto,
            direction: direction
        )
    }

    /// Bump direction on the existing pending entry (called when the player
    /// taps `[⬆️ To warehouse]` / `[⬇️ To bag]`). No-op if no pending entry
    /// exists — guards against stale callbacks where the state has already
    /// been cleared by a parallel cancel.
    public func setPendingWarehouseTransferDirection(
        telegramId: Int64,
        direction: PendingWarehouseTransfer.Direction
    ) {
        guard var current = pendingWarehouseTransfers[telegramId] else { return }
        current.direction = direction
        pendingWarehouseTransfers[telegramId] = current
    }

    public func peekPendingWarehouseTransfer(telegramId: Int64) -> PendingWarehouseTransfer? {
        pendingWarehouseTransfers[telegramId]
    }

    public func takePendingWarehouseTransfer(telegramId: Int64) -> PendingWarehouseTransfer? {
        pendingWarehouseTransfers.removeValue(forKey: telegramId)
    }

    // MARK: - Status banners (separate-message UX, 2026-05-15)
    //
    // Status confirmations (`✅ Crafted ...`, `❌ Not enough ...`, etc.) used
    // to live INSIDE the body of the screen they refreshed. The user reported
    // those banners as easy to miss — buried at the top (or bottom) of a long
    // item list, well above the inline keyboard where their eye sits. We now
    // emit them as standalone messages BELOW the inline-keyboard message and
    // track the latest one per user so a new banner deletes the stale one
    // instead of letting them stack up in chat history.

    private var lastStatusBanners: [Int64: Int] = [:]

    public func setLastStatusBanner(telegramId: Int64, messageId: Int) {
        lastStatusBanners[telegramId] = messageId
    }

    public func takeLastStatusBanner(telegramId: Int64) -> Int? {
        lastStatusBanners.removeValue(forKey: telegramId)
    }

    // MARK: - The road card (2026-10-08)
    //
    // A trip shows ONE picture card, however often the player turns back or
    // asks how long is left: each new card replaces the last
    // (`CapitalController.sendRoadCard`). Arrival forgets the id, so the
    // trip's final card stays in history and the next trip never deletes it.
    // Lost on a restart mid-trip, which costs one extra card at most.

    private var roadCards: [Int64: Int] = [:]

    public func setRoadCard(telegramId: Int64, messageId: Int) {
        roadCards[telegramId] = messageId
    }

    public func takeRoadCard(telegramId: Int64) -> Int? {
        roadCards.removeValue(forKey: telegramId)
    }

    // The line above the road card that carries the road's reply keyboard
    // (2026-12-14): the card's own markup is the inline «⏳ Статус» now, and
    // Telegram puts one markup on a message. Replaced with the card; deleted
    // at arrival, once the arrival's message has brought the next keyboard.

    private var roadHints: [Int64: Int] = [:]

    public func setRoadHint(telegramId: Int64, messageId: Int) {
        roadHints[telegramId] = messageId
    }

    public func takeRoadHint(telegramId: Int64) -> Int? {
        roadHints.removeValue(forKey: telegramId)
    }

    // MARK: - The tavern's rounds (2026-12-05)
    //
    // A double tap on a roll played two rounds at the same stake. Every roll
    // button now names the player's round count as it was drawn — the «Кинути»
    // of the stake's question and the «Зіграти ще раз» of a result — and a
    // round moves the count, so the second tap no longer matches
    // (`CapitalController.runRound`). Counting silver would not do: a tie
    // leaves the balance where it was.
    //
    // The count starts at a random number each boot, never 0 or the clock (the
    // Pi boots hours behind and NTP steps it): a button left in chat from
    // before a restart then matches the new count only by a one-in-a-billion
    // chance, so it is stale and the player picks the stake again — and the
    // worst a match could do is play one round on an explicit tap. The newest
    // result is remembered so its
    // buttons can be taken away when the next one is posted (the owner's pick:
    // only the newest result replays); a restart forgets it, and then an older
    // result loses its buttons when tapped.

    private let tavernBoot = Int.random(in: 1_000_000_000 ... 1_999_999_999)
    private var tavernRounds: [Int64: Int] = [:]
    private var tavernResults: [Int64: Int] = [:]

    public func tavernRound(telegramId: Int64) -> Int {
        tavernRounds[telegramId] ?? tavernBoot
    }

    public func beginTavernRound(telegramId: Int64) {
        tavernRounds[telegramId] = tavernRound(telegramId: telegramId) + 1
    }

    /// Records `messageId` as the newest result and returns the one before it.
    public func swapTavernResult(telegramId: Int64, messageId: Int) -> Int? {
        defer { tavernResults[telegramId] = messageId }
        return tavernResults[telegramId]
    }

    // MARK: - A caroler's card at the window (2026-12-06)
    //
    // The host's manor with «🎶 Заколядувати» under it. Kept so its button can
    // be taken away when the carol ends another way — a turn-back or 12:00.
    // Lost on a restart: the button still sings while the caroler stands at
    // that window (the trip row survives a restart); after the carol ended
    // another way it answers once, does nothing, and goes.

    private var carolCards: [Int64: Int] = [:]

    public func setCarolCard(telegramId: Int64, messageId: Int) {
        carolCards[telegramId] = messageId
    }

    public func takeCarolCard(telegramId: Int64) -> Int? {
        carolCards.removeValue(forKey: telegramId)
    }

    // MARK: - Trader bulk-N (Phase 6.1 polish)
    //
    // Tap of `[✏️ N]` on a trader buy/sell row opens a prompt asking for
    // a quantity. The next text update from this user is interpreted as
    // that number. Mirrors the warehouse withdraw-N / deposit-N flow:
    // invalid input (non-numeric / ≤0) edits the prompt in place and
    // keeps pending; cancel / successful trade / validation failure all
    // clear the entry.

    public struct PendingTraderTransfer: Sendable {
        public enum Direction: String, Sendable { case buy, sell }
        public let itemId: String
        public let direction: Direction
        /// Who the units go to on the sell side: the trader, or the fortune
        /// teller (2026-12-23). A purchase is always the trader's.
        public let buyer: TownBuyer
        public let promptMessageId: Int
        public let traderScreenMessageId: Int
        public let isPhoto: Bool
    }

    private var pendingTraderTransfers: [Int64: PendingTraderTransfer] = [:]

    public func setPendingTraderTransfer(telegramId: Int64, transfer: PendingTraderTransfer) {
        pendingTraderTransfers[telegramId] = transfer
    }

    public func peekPendingTraderTransfer(telegramId: Int64) -> PendingTraderTransfer? {
        pendingTraderTransfers[telegramId]
    }

    public func takePendingTraderTransfer(telegramId: Int64) -> PendingTraderTransfer? {
        pendingTraderTransfers.removeValue(forKey: telegramId)
    }

    // MARK: - Market listing (Phase 6.5 — two-stage prompt)
    //
    // Tap of an item in the Market sell-picker opens a "How many?" prompt;
    // once the player types a valid quantity the SAME prompt is edited into
    // a "Price for the whole lot?" question. One pending record per user
    // carries both stages — `.quantity` is the awaiting-count stage,
    // `.price` (with `quantity` filled in) is the awaiting-price stage.
    // Cancel / completion / validation failure clear the entry. Mirrors the
    // warehouse transfer-N two-stage shape.

    public struct PendingMarketListing: Sendable {
        public enum Stage: String, Sendable { case quantity, price }
        public let itemId: String
        public var stage: Stage
        public var quantity: Int?
        public let promptMessageId: Int
        public let marketScreenMessageId: Int
        public let isPhoto: Bool
    }

    private var pendingMarketListings: [Int64: PendingMarketListing] = [:]

    public func setPendingMarketListing(telegramId: Int64, listing: PendingMarketListing) {
        pendingMarketListings[telegramId] = listing
    }

    /// Advance to the price stage, stamping the chosen quantity. No-op if the
    /// pending entry was cleared by a parallel cancel.
    public func setPendingMarketListingQuantity(telegramId: Int64, quantity: Int) {
        guard var current = pendingMarketListings[telegramId] else { return }
        current.quantity = quantity
        current.stage = .price
        pendingMarketListings[telegramId] = current
    }

    public func peekPendingMarketListing(telegramId: Int64) -> PendingMarketListing? {
        pendingMarketListings[telegramId]
    }

    public func takePendingMarketListing(telegramId: Int64) -> PendingMarketListing? {
        pendingMarketListings.removeValue(forKey: telegramId)
    }

    // MARK: - Trade numeric input (Phase 6.5 — silver / stack quantity)
    //
    // During a live player-to-player trade the player can type a number for
    // two things: the silver amount to add (`.silver`) or how many of a
    // stackable item to offer (`.itemQty`). Tapping the relevant button opens
    // a prompt and stashes this record; the next text update is routed to the
    // trade input handler, which writes it into `TradeStore` and refreshes the
    // bag screen. Cancel / completion / a parallel teardown clear the entry.

    public struct PendingTradeInput: Sendable {
        public enum Kind: Sendable, Equatable { case silver; case itemQty(itemId: String) }
        public let kind: Kind
        public let promptMessageId: Int
        public let screenMessageId: Int
        public let isPhoto: Bool
    }

    private var pendingTradeInputs: [Int64: PendingTradeInput] = [:]

    public func setPendingTradeInput(telegramId: Int64, input: PendingTradeInput) {
        pendingTradeInputs[telegramId] = input
    }

    public func peekPendingTradeInput(telegramId: Int64) -> PendingTradeInput? {
        pendingTradeInputs[telegramId]
    }

    public func takePendingTradeInput(telegramId: Int64) -> PendingTradeInput? {
        pendingTradeInputs.removeValue(forKey: telegramId)
    }

    // MARK: - Guild text input (Phase 7.1 — guild name on found)
    //
    // Tapping «➕ Заснувати гільдію» opens a name prompt and stashes this record;
    // the next text update is routed to the found handler, which validates the
    // name and creates the guild. Cancel / completion / validation failure clear
    // the entry. Mirrors the market-listing prompt shape.

    public struct PendingGuildInput: Sendable {
        public enum Kind: Sendable, Equatable {
            case foundName
            /// The tag, asked once the name is read (2026-12-27).
            case foundTag(name: String)
            /// The emblem, asked once the tag is read (2026-12-29), and the question
            /// with the price under the whole of it.
            case foundEmblem(name: String, tag: String)
            case foundSeal(name: String, tag: String, emblem: String)
            case inviteName
            /// How much to add to a heap of the guild's house.
            case heapItem(heap: GuildHeap, itemId: String)
            case heapSilver(fromTreasury: Bool)
            case vaultDeposit(itemId: String)
            case vaultWithdraw(itemId: String)
            case treasuryDeposit
            case treasuryWithdraw
        }
        public let kind: Kind
        public let promptMessageId: Int
    }

    private var pendingGuildInputs: [Int64: PendingGuildInput] = [:]

    public func setPendingGuildInput(telegramId: Int64, input: PendingGuildInput) {
        pendingGuildInputs[telegramId] = input
    }

    public func peekPendingGuildInput(telegramId: Int64) -> PendingGuildInput? {
        pendingGuildInputs[telegramId]
    }

    public func takePendingGuildInput(telegramId: Int64) -> PendingGuildInput? {
        pendingGuildInputs.removeValue(forKey: telegramId)
    }

    // MARK: - The Chancellery's rename charters (2026-12-16, `spec-chancellery.md`)
    //
    // «✏️ Вписати нове ім'я» asks for typed text in a message of its own and
    // stashes the question; the next text on the capital's router is read as
    // the name. Once a name is accepted the question closes and the name waits
    // for the seal in `heldNames` — not a question any more, so another one
    // asked meanwhile does not take it. A restart forgets both: the seal then
    // finds no held name and draws the card again, nothing paid.

    public struct PendingRenameQuestion: Sendable {
        /// The `treasury.json` entry asked about.
        public let itemId: String
        public let promptMessageId: Int
        /// The palace bubble the Chancellery is drawn in, and whether it is a
        /// photo — recorded at the tap, because the name arrives as a plain
        /// message later.
        public let screenMessageId: Int
        public let screenIsPhoto: Bool
    }

    /// A name accepted and shown on the preview, waiting for the seal.
    public struct HeldRename: Sendable, Equatable {
        public let itemId: String
        public let name: String
    }

    private var pendingRenameQuestions: [Int64: PendingRenameQuestion] = [:]
    private var heldNames: [Int64: HeldRename] = [:]

    public func setPendingRenameQuestion(telegramId: Int64, question: PendingRenameQuestion) {
        pendingRenameQuestions[telegramId] = question
    }

    public func peekPendingRenameQuestion(telegramId: Int64) -> PendingRenameQuestion? {
        pendingRenameQuestions[telegramId]
    }

    public func takePendingRenameQuestion(telegramId: Int64) -> PendingRenameQuestion? {
        pendingRenameQuestions.removeValue(forKey: telegramId)
    }

    public func holdRename(telegramId: Int64, _ held: HeldRename) {
        heldNames[telegramId] = held
    }

    public func heldRename(telegramId: Int64) -> HeldRename? {
        heldNames[telegramId]
    }

    public func dropHeldRename(telegramId: Int64) {
        heldNames[telegramId] = nil
    }

    // MARK: - One open question (2026-12-08)
    //
    // Each question above waits for typed text in a record of its own, and
    // that let two wait at once: the trader's, the market's and the trade's are
    // asked in a fixed order, so a number typed for the newer question answered
    // the older one. A player has one open question now — whoever asks the next
    // one takes the rest away (`TGControllerBase.closeOpenQuestions`). A NEW
    // kind of question joins both functions below.

    /// Stop waiting for every open question. Returns the bubbles they were
    /// asked in, for the caller to take out of the chat.
    public func dropOpenQuestions(telegramId: Int64) -> [Int] {
        [
            pendingWarehouseTransfers.removeValue(forKey: telegramId)?.promptMessageId,
            pendingTraderTransfers.removeValue(forKey: telegramId)?.promptMessageId,
            pendingMarketListings.removeValue(forKey: telegramId)?.promptMessageId,
            pendingTradeInputs.removeValue(forKey: telegramId)?.promptMessageId,
            pendingGuildInputs.removeValue(forKey: telegramId)?.promptMessageId,
            pendingRenameQuestions.removeValue(forKey: telegramId)?.promptMessageId
        ].compactMap { $0 }
    }

    /// «❌ Скасувати» under the question asked in `messageId`: stop waiting for
    /// that one and for no other. An older question — or one a restart forgot —
    /// is nobody's, and the one being waited on stays open.
    public func dropQuestion(telegramId: Int64, askedIn messageId: Int) {
        if pendingWarehouseTransfers[telegramId]?.promptMessageId == messageId { pendingWarehouseTransfers[telegramId] = nil }
        if pendingTraderTransfers[telegramId]?.promptMessageId == messageId { pendingTraderTransfers[telegramId] = nil }
        if pendingMarketListings[telegramId]?.promptMessageId == messageId { pendingMarketListings[telegramId] = nil }
        if pendingTradeInputs[telegramId]?.promptMessageId == messageId { pendingTradeInputs[telegramId] = nil }
        if pendingGuildInputs[telegramId]?.promptMessageId == messageId { pendingGuildInputs[telegramId] = nil }
        if pendingRenameQuestions[telegramId]?.promptMessageId == messageId { pendingRenameQuestions[telegramId] = nil }
    }
}
