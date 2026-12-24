//
//  EstateController.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.04.2026.
//
//  Estate screen — tree navigation over the manor and the plot of land.
//
//  Layout:
//    Root          — header (estate name + level) + description + artwork placeholder,
//                    two inline buttons: [🏠 House] [🌾 Plot].
//    House         — three inline buttons: [🛠 Workshop] [🍳 Kitchen] [📦 Warehouse],
//                    plus a back button to Root.
//    Workshop/Kitchen/Warehouse/Plot — stubs (coming-soon) with a back button.
//
//  Per-level artwork (Assets/estate/level_<N>.jpg) is optional for now — the code
//  tries to load it but falls back to a text-only message when missing. The user
//  will drop files in as they're drawn.
//

import Foundation
import Fluent
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Estate Controller Logic
final class EstateController: TGControllerBase, @unchecked Sendable {
    typealias T = EstateController

    // MARK: - Controller Lifecycle
    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()] = onStart

            let cancelLocales = Commands.cancel.buttonsForAllLocales(lingo: lingo)
            for button in cancelLocales { router[button.text] = onCancel }

            // Main-nav pass-through — the main reply keyboard stays visible while the
            // player is in Estate, so presses must continue to navigate correctly.
            let exploreLocales = Commands.explore.buttonsForAllLocales(lingo: lingo)
            for button in exploreLocales { router[button.text] = onExplore }

            let capitalLocales = Commands.capital.buttonsForAllLocales(lingo: lingo)
            for button in capitalLocales { router[button.text] = onCapital }

            let profileLocales = Commands.profile.buttonsForAllLocales(lingo: lingo)
            for button in profileLocales { router[button.text] = onProfile }

            let settingsLocales = Commands.settings.buttonsForAllLocales(lingo: lingo)
            for button in settingsLocales { router[button.text] = onSettings }

            let inventoryLocales = Commands.inventory.buttonsForAllLocales(lingo: lingo)
            for button in inventoryLocales { router[button.text] = onInventory }

            let estateLocales = Commands.estate.buttonsForAllLocales(lingo: lingo)
            for button in estateLocales { router[button.text] = onRefresh }

            router.unmatched = unmatched
            router[.callback_query(data: nil)] = EstateController.onCallbackQuery
        }
        await processRouterForEachName(router)
    }

    public func onStart(context: Context) async throws -> Bool {
        let mainController = Controllers.mainController
        try await mainController.showMainMenu(context: context)
        context.session.routerName = mainController.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onCancel(context: Context) async throws -> Bool {
        return try await onStart(context: context)
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard try await super.unmatched(context: context) else { return false }
        // Custom-quantity transfer is mid-flight: the player tapped [✏️ N]
        // and the next text update is their answer. Consume it BEFORE the
        // generic fallback so a typed number doesn't bounce them
        // back to the estate root. Only treat the text as a quantity once
        // the player has actually picked a direction. Before that the picker
        // repeats itself with a hint: this stage used to fall through to
        // showEstate, which sent the estate root over the warehouse and left
        // the picker live but out of sight — the button reads "N", so typing
        // the number first is the natural mistake, not a rare one.
        if let pending = await EphemeralChatState.shared.peekPendingWarehouseTransfer(telegramId: context.session.telegramId) {
            if pending.direction != nil {
                try await EstateController.handleWarehouseTransferNText(pending: pending, context: context)
            } else {
                await EstateController.remindWarehouseTransferDirection(pending: pending, context: context)
            }
            return true
        }
        if await answerStrayNumber(context: context) { return true }
        // A word or a button from another keyboard gets the menu keyboard back.
        // Every estate screen is an inline photo, so re-rendering one — what
        // this used to do — never carried a reply keyboard: a player who had
        // lost theirs got the same photo for every word typed, and one holding
        // the fight's buttons kept them (2026-10-20, players' screenshots). The
        // router stays put: every button on the menu keyboard is registered here.
        try await Controllers.mainController.showMainMenu(context: context)
        return true
    }

    // MARK: - Main-nav pass-through

    private func onExplore(context: Context) async throws -> Bool {
        let ctrl = Controllers.explorationController
        try await ctrl.showExploration(context: context)
        return true
    }

    private func onCapital(context: Context) async throws -> Bool {
        try await Controllers.capitalController.showCapital(context: context)
        return true
    }

    private func onProfile(context: Context) async throws -> Bool {
        let ctrl = Controllers.mainController
        try await ctrl.showProfile(context: context)
        context.session.routerName = ctrl.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onSettings(context: Context) async throws -> Bool {
        let ctrl = Controllers.settingsController
        try await ctrl.showSettingsMenu(context: context)
        context.session.routerName = ctrl.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onInventory(context: Context) async throws -> Bool {
        let ctrl = Controllers.inventoryController
        try await ctrl.showInventory(context: context)
        context.session.routerName = ctrl.routerName
        try await context.session.saveAndCache(in: context.db)
        return true
    }

    private func onRefresh(context: Context) async throws -> Bool {
        try await showEstate(context: context)
        return true
    }

    // MARK: - Public entry

    public func showEstate(context: Context) async throws {
        // Guard: estate is inaccessible while the governor is in the field.
        // Same rule for active and passive — if an ExplorationState row
        // exists, the manor is locked until the expedition ends.
        if try await ExplorationState.current(for: context.session, on: context.db) != nil {
            let notice = context.lingo.localize("estate.blocked_by_expedition", gender: context.session.gender, locale: context.session.locale)
            try await context.bot.sendMessage(
                session: context.session,
                text: notice,
                parseMode: .html,
                replyMarkup: currentKeyboard(for: context.session, lingo: context.lingo)
            )
            return
        }

        // Phase 6.0: travel + location guards. If the player is already on
        // the road, just show the countdown. If they're physically in the
        // capital, tapping Estate starts the return trip (rather than
        // pretending the manor is accessible from across the kingdom).
        if let trip = try await TravelState.current(for: context.session, on: context.db) {
            try await CapitalController.showTravelInProgress(context: context, trip: trip, tapped: .estate)
            return
        }
        if context.session.location == "capital" {
            try await CapitalController.beginTrip(destination: .estate, context: context)
            return
        }

        // Entering estate — own the routerName transition so callers don't
        // have to (and can't mis-transition when we bail out above).
        context.session.routerName = routerName
        try await context.session.saveAndCache(in: context.db)

        let (text, inline) = try await rootScreen(context: context)

        // Per-level artwork at `Assets/estate/level_<N>.jpg`.
        // `sendCachedPhoto` reuses Telegram's file_id cache; the photo is
        // kept in chat so the player keeps a record of past estate visits.
        let level = context.session.estateLevel
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/estate/level_\(level).jpg",
            caption: text,
            replyMarkup: .inlineKeyboardMarkup(inline),
            toUser: context.session,
            bot: context.bot
        )
    }

    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        // Reuse main's reply keyboard so `/menu` restores nav while in estate.
        return Controllers.mainController.generateControllerKB(session: session, lingo: lingo)
    }

    // MARK: - View rendering

    /// The manor's first screen — its text and buttons — with the Christmas
    /// window's line and button while the carols run (2026-12-03).
    func rootScreen(context: Context) async throws -> (String, TGInlineKeyboardMarkup) {
        let session = context.session
        let stock = try await CraftingService.stock(for: session, on: context.db)
        let text = renderRoot(session: session, lingo: context.lingo)
            + (try await Self.hungerLine(for: session, stock: stock, context: context))
            + (await Self.rootHolidayLines(for: session, on: context.db, lingo: context.lingo))
        let upgradeReady = ReadyChecks.estateUpgrade(session, held: stock.mapValues(\.total))
        var inline = rootKeyboard(estateLevel: session.estateLevel, upgradeReady: upgradeReady, lingo: context.lingo,
                                  locale: session.locale)
        if let row = await Self.windowRow(for: session, on: context.db, lingo: context.lingo) {
            inline = TGInlineKeyboardMarkup(inlineKeyboard: inline.inlineKeyboard + [row])
        }
        return (text, inline)
    }

    /// The way to the food, for a governor who stands at 0 Vigor with some at
    /// hand (2026-12-22, the owner's pick): on 12-22 25 of the 29 starving
    /// players held a full pool of it. Only what is eaten as it is, and only at
    /// home; the bag first, because a card opens only on what the bag holds —
    /// food that lies in the warehouse alone has to be taken from there.
    private static func hungerLine(for session: User, stock: [String: CraftingService.StockLine],
                                   context: Context) async throws -> String {
        guard VigorService.isStarving(session) else { return "" }
        let food = stock.filter { id, _ in
            ItemCatalog.find(id).map { $0.type == .food && VigorService.vigorPerPortion(of: $0) > 0 } ?? false
        }
        guard food.values.contains(where: { $0.total > 0 }),
              try await HomeHaulScreen.atManor(session, on: context.db) else { return "" }
        let lingo = context.lingo, locale = session.locale
        func label(_ key: String) -> String { lingo.localize(key, locale: locale) }
        let path = food.values.contains { $0.bag > 0 }
            ? "\(label("commands.inventory")) → \(ItemType.food.icon) \(label("inventory.type.food"))"
            : "\(label("estate.home")) → \(label("estate.warehouse"))"
        return "\n\n🍖 " + lingo.localize("estate.hunger", locale: locale, interpolations: ["path": path])
    }

    fileprivate func renderRoot(session: User, lingo: Lingo) -> String {
        let locale = session.locale
        let title = lingo.localize("estate.title", locale: locale)
        let estateName = session.estateName ?? "?"
        let level = session.estateLevel
        let levelLabel = lingo.localize("estate.level_label", locale: locale)
        let description = lingo.localize("estate.description", locale: locale)
        return "🏰 <b>\(title) «\(estateName)»</b>\n\(levelLabel): <b>\(level)</b>\n\n\(description)"
    }

    fileprivate func rootKeyboard(estateLevel: Int, upgradeReady: Bool, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let home = lingo.localize("estate.home", locale: locale)
        let plot = lingo.localize("estate.plot", locale: locale)
        var rows: [[TGInlineKeyboardButton]] = [[
            TGInlineKeyboardButton(text: home, callbackData: "estate:home"),
            TGInlineKeyboardButton(text: plot, callbackData: "estate:plot")
        ]]
        // Phase 5.3c — upgrade button on top, hidden once the estate hits the
        // catalog's max tier. Player still has to pay materials + meet the
        // player-level gate (`EstateUpgradeService` validates both).
        if EstateUpgradeCatalog.canUpgrade(from: estateLevel) {
            let upgrade = ReadyMark.label(lingo.localize("estate.upgrade.button", locale: locale), ready: upgradeReady)
            rows.insert([TGInlineKeyboardButton(text: upgrade, callbackData: "estate:upgrade:detail")], at: 0)
        }
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Estate upgrade views (Phase 5.3c)

    /// Detail screen body for the `[🏠 Upgrade estate]` button. Shows the
    /// current tier name (or "fully upgraded" if at cap), then the next-tier
    /// preview block: tier name, player-level requirement, and a `📜 Materials`
    /// list with per-input have/need indicators pulled from the combined
    /// inventory + warehouse pool.
    fileprivate func renderEstateUpgrade(
        session: User,
        invSnapshot: [String: Int],
        whSnapshot: [String: Int],
        lingo: Lingo,
        locale: String
    ) -> String {
        let title = lingo.localize("estate.upgrade.title", locale: locale)
        let currentTier = session.estateLevel
        let currentName = lingo.localize("estate.tier.\(currentTier).name", locale: locale)
        let currentHeader = lingo.localize("estate.upgrade.current_header", locale: locale, interpolations: [
            "tier": "\(currentTier)",
            "name": currentName
        ])

        var lines: [String] = ["<b>\(title)</b>", "", currentHeader]

        guard let nextStep = EstateUpgradeCatalog.nextStep(from: currentTier) else {
            lines.append("")
            lines.append(lingo.localize("estate.upgrade.max_tier", locale: locale))
            return lines.joined(separator: "\n")
        }

        // Next-tier preview.
        let nextName = lingo.localize("estate.tier.\(nextStep.toTier).name", locale: locale)
        let arrow = lingo.localize("weapon.upgrade.delta_arrow", locale: locale)
        lines.append("")
        lines.append("\(arrow) " + lingo.localize("estate.upgrade.next_header", locale: locale, interpolations: [
            "tier": "\(nextStep.toTier)",
            "name": nextName
        ]))
        // The King's ration ends with this step (2026-12-22): said before the tap.
        if let last = RationDisplay.last(for: session, nextTier: nextStep.toTier, lingo: lingo) {
            lines.append(last)
        }

        // Player-level requirement.
        lines.append("")
        lines.append(RequirementLine.render(
            label: lingo.localize("estate.upgrade.level_label", locale: locale),
            have: session.level, need: nextStep.requiredPlayerLevel, indent: ""))

        // Materials list.
        lines.append("")
        lines.append("<b>" + lingo.localize("estate.upgrade.recipe_header", locale: locale) + "</b>")
        for input in nextStep.inputs {
            let have = (invSnapshot[input.itemId, default: 0]) + (whSnapshot[input.itemId, default: 0])
            lines.append(RequirementLine.item(input.itemId, have: have, need: input.quantity,
                                              lingo: lingo, locale: locale))
        }

        // Phase 5.3c — silver cost line. Hidden when the step is silver-free
        // (early transitions). Drawn outside the materials block so the
        // player sees the wallet check as a separate gate.
        if nextStep.silverCost > 0 {
            lines.append("")
            lines.append(RequirementLine.silver(have: session.silver, need: nextStep.silverCost,
                                                lingo: lingo, locale: locale, indent: ""))
        }

        return lines.joined(separator: "\n")
    }

    /// `<prefix><tier>`: the tier the screen showed, so a second tap pays nothing.
    fileprivate static let estateUpgradeConfirmPrefix = "estate:upgrade:confirm:"
    /// The workshop's reforge and the bag's sewing name the tier their card
    /// showed (2026-12-05), as the estate's does.
    fileprivate static let weaponUpgradeConfirmPrefix = "weapon:upgrade:confirm:"
    fileprivate static let bagUpgradeConfirmPrefix = "bag:upgrade:confirm:"

    /// Detail-screen keyboard. At max tier, only Back. Otherwise [🏠 Upgrade],
    /// the journal's «📌» and Back. Upgrade button is always shown — the handler
    /// validates player level + materials and surfaces a modal alert on
    /// failure, so the player reads exactly what's missing instead of guessing
    /// why the button is grey. `pinned` is nil when there is no step to pin.
    fileprivate func estateUpgradeKeyboard(canUpgrade: Bool, tier: Int, pinned: Bool?, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if canUpgrade {
            let upgrade = lingo.localize("estate.upgrade.button.confirm", locale: locale)
            rows.append([TGInlineKeyboardButton(text: upgrade, callbackData: "\(Self.estateUpgradeConfirmPrefix)\(tier)")])
        }
        if let pinned {
            rows.append(RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "estate:upgrade:pin", lingo: lingo, locale: locale))
        }
        let back = lingo.localize("estate.back_root", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:root")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// «🏠 Дім» — its text and its buttons, for `estate:home` and for the cub's
    /// card when its holiday has gone.
    func homeText(lingo: Lingo, locale: String) -> String {
        renderHome(lingo: lingo, locale: locale)
    }

    func homeMarkup(context: Context) async -> TGInlineKeyboardMarkup {
        let session = context.session
        var trainingReady = false
        if session.trainingGroundLevel == 0, session.estateLevel >= EstateTierGates.trainingGround,
           let held = try? await ReadyChecks.held(for: session, on: context.db) {
            trainingReady = ReadyChecks.training(session, held: held)
        }
        let cubLabel = await Self.cubButtonLabel(for: session, on: context.db, lingo: context.lingo)
        return homeKeyboard(estateLevel: session.estateLevel, trainingReady: trainingReady, cubLabel: cubLabel,
                            lingo: context.lingo, locale: session.locale)
    }

    fileprivate func renderHome(lingo: Lingo, locale: String) -> String {
        let title = lingo.localize("estate.home", locale: locale)
        let description = lingo.localize("estate.home.description", locale: locale)
        return "<b>\(title)</b>\n\n\(description)"
    }

    /// Phase 5.3c — gate House rooms by estate tier. T1 shows only Warehouse
    /// (the starter "shed" inside the wooden hut); Kitchen unlocks at T2, the
    /// Workshop at T3. Locked buttons are simply absent — the callback
    /// handlers also defend with a modal alert if a stale callback fires
    /// (e.g. the player tapped a button rendered before they regressed).
    /// `trainingReady`: the Training Ground is unbuilt and its build card is all
    /// green. Once built, this button only opens the room.
    fileprivate func homeKeyboard(estateLevel: Int, trainingReady: Bool, cubLabel: String? = nil, lingo: Lingo,
                                  locale: String) -> TGInlineKeyboardMarkup {
        let workshop = lingo.localize("estate.workshop", locale: locale)
        let kitchen = lingo.localize("estate.kitchen", locale: locale)
        let warehouse = lingo.localize("estate.warehouse", locale: locale)
        let back = lingo.localize("estate.back_root", locale: locale)
        var rows: [[TGInlineKeyboardButton]] = []
        if estateLevel >= EstateTierGates.workshop {
            rows.append([TGInlineKeyboardButton(text: workshop, callbackData: "estate:home:workshop")])
        }
        if estateLevel >= EstateTierGates.kitchen {
            rows.append([TGInlineKeyboardButton(text: kitchen, callbackData: "estate:home:kitchen")])
        }
        rows.append([TGInlineKeyboardButton(text: warehouse, callbackData: "estate:home:warehouse")])
        // 2026-09-27 — the Training Ground moved off the plots into the house.
        if estateLevel >= EstateTierGates.trainingGround {
            let training = ReadyMark.label(lingo.localize("estate.training.title", locale: locale), ready: trainingReady)
            rows.append([TGInlineKeyboardButton(text: training, callbackData: "estate:home:training")])
        }
        // The Christmas event's wolf cub (2026-12-03), while it lives here.
        if let cubLabel {
            rows.append([TGInlineKeyboardButton(text: cubLabel, callbackData: "estate:home:cub")])
        }
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:root")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Warehouse views

    func renderWarehouseRoot(slotsUsed: Int, slotsCap: Int, lingo: Lingo, locale: String) -> String {
        let title = lingo.localize("estate.warehouse", locale: locale)
        let description = lingo.localize("estate.warehouse.description", locale: locale)
        // Phase 5.3c — show capacity. Cap grows with estate tier; existing
        // over-cap warehouses still render the actual count even past the
        // limit so the player sees the full picture.
        // 📦 prepended in Swift — Lingo's `%{var}` parser breaks on leading
        // surrogate-pair emoji in the template (see .memory/localization.md).
        let capLine = "📦 " + lingo.localize("estate.warehouse.capacity", locale: locale, interpolations: [
            "used": "\(slotsUsed)",
            "cap": "\(slotsCap)"
        ])
        return "<b>\(title)</b>\n\n\(description)\n\n\(capLine)"
    }

    /// Category grid mirroring the inventory's root layout — all five ItemType
    /// categories, each a button with a live count of what's in the warehouse.
    func warehouseRootKeyboard(entries: [WarehouseEntry], lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var countsByType: [ItemType: Int] = [:]
        for entry in entries {
            guard let item = ItemCatalog.find(entry.itemId) else { continue }
            countsByType[item.type, default: 0] += entry.quantity
        }

        let typeOrder: [ItemType] = [.food, .material, .potion, .gear, .artifact]
        var rows: [[TGInlineKeyboardButton]] = []
        var currentRow: [TGInlineKeyboardButton] = []

        for type in typeOrder {
            let count = countsByType[type, default: 0]
            let name = lingo.localize("inventory.type.\(type.rawValue)", locale: locale)
            let label = "\(type.icon) \(name) (\(count))"
            currentRow.append(TGInlineKeyboardButton(text: label, callbackData: "estate:wh:\(type.rawValue)"))
            if currentRow.count == 2 {
                rows.append(currentRow)
                currentRow = []
            }
        }
        if !currentRow.isEmpty { rows.append(currentRow) }

        let backToHouse = lingo.localize("estate.back_home", locale: locale)
        rows.append([TGInlineKeyboardButton(text: backToHouse, callbackData: "estate:home")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// Category drill-down: text header only. The real content lives in the inline
    /// keyboard. Empty-state check is type-aware because gear uses per-row display
    /// while other types use aggregate rows.
    fileprivate func renderWarehouseCategory(type: ItemType, invEntries: [InventoryEntry], whEntries: [WarehouseEntry], lingo: Lingo, locale: String) -> String {
        let warehouse = lingo.localize("estate.warehouse", locale: locale)
        let category = lingo.localize("inventory.type.\(type.rawValue)", locale: locale)
        let header = "<b>\(warehouse) / \(type.icon) \(category)</b>"

        let empty: Bool
        if type == .gear {
            let invHasGear = invEntries.contains {
                ItemCatalog.find($0.itemId)?.type == .gear && $0.equippedSlot == nil
            }
            let whHasGear = whEntries.contains {
                ItemCatalog.find($0.itemId)?.type == .gear
            }
            empty = !(invHasGear || whHasGear)
        } else {
            empty = EstateController.warehouseCategoryRows(type: type, inventory: invEntries, warehouse: whEntries).isEmpty
        }

        if empty {
            let emptyText = lingo.localize("estate.warehouse.empty", locale: locale)
            return "\(header)\n\n\(emptyText)"
        }
        return header
    }

    /// One button per item — or, for gear, per copy — and no actions in the list
    /// (2026-11-01, the owner's design): a name opens the item's card
    /// (`handleWarehouseCard`), where the moves live. A stackable reads «Name ·
    /// 🎒N / 📦M»; a gear copy its tier-aware name, enchant and wear, ending in
    /// 🎒 (in the bag) or 📦 (in the warehouse) — the owner's pick over words.
    /// Until then a stackable carried `[⬆️ +1] [⬇️ +1] [✏️ N]` under its name and
    /// a gear row its one move; those buttons, still in chat, keep working.
    fileprivate func warehouseCategoryKeyboard(type: ItemType, invEntries: [InventoryEntry], whEntries: [WarehouseEntry], lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var keyboard: [[TGInlineKeyboardButton]] = []

        if type == .gear {
            // Each copy is its own piece (2026-09-27): the label carries the
            // ROW's name, enchant and wear, and the move button carries the
            // row's id. By item id, a tap moved the oldest copy, which is a
            // stable answer but not the one the player chose. The info button
            // carries it too (2026-10-21): a laddered weapon is described per
            // tier, and the tier is the copy's.
            func label(_ item: Item, _ state: GearState) -> String {
                let icon = item.icon.map { "\($0) " } ?? ""
                let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: state.tier), locale: locale)
                var condition = ""
                if let slot = item.slot, GearConditionService.armorSlots.contains(slot.rawValue), state.enchantLevel > 0 {
                    condition += " +\(state.enchantLevel)"
                }
                if let slot = item.slot, GearConditionService.durableSlots.contains(slot.rawValue) {
                    condition += " \(state.durability)/\(state.maxDurability)"
                }
                return "\(icon)\(name)\(condition)"
            }
            func byPiece(_ lhs: (id: String, state: GearState), _ rhs: (id: String, state: GearState)) -> Bool {
                if lhs.id != rhs.id { return lhs.id < rhs.id }
                if lhs.state.maxDurability != rhs.state.maxDurability { return lhs.state.maxDurability > rhs.state.maxDurability }
                return lhs.state.durability > rhs.state.durability
            }

            let invGear: [(entry: InventoryEntry, item: Item)] = invEntries.compactMap { entry in
                guard let item = ItemCatalog.find(entry.itemId), item.type == .gear else { return nil }
                guard entry.equippedSlot == nil else { return nil }
                return (entry, item)
            }.sorted { byPiece(($0.item.id, $0.entry.gearState), ($1.item.id, $1.entry.gearState)) }

            let whGear: [(entry: WarehouseEntry, item: Item)] = whEntries.compactMap { entry in
                guard let item = ItemCatalog.find(entry.itemId), item.type == .gear else { return nil }
                return (entry, item)
            }.sorted { byPiece(($0.item.id, $0.entry.gearState), ($1.item.id, $1.entry.gearState)) }

            for pair in invGear {
                let target = pair.entry.id?.uuidString ?? pair.item.id
                keyboard.append([
                    TGInlineKeyboardButton(text: label(pair.item, pair.entry.gearState) + " 🎒", callbackData: "estate:wh:info:\(target)")
                ])
            }
            for pair in whGear {
                let target = pair.entry.id?.uuidString ?? pair.item.id
                keyboard.append([
                    TGInlineKeyboardButton(text: label(pair.item, pair.entry.gearState) + " 📦", callbackData: "estate:wh:info:\(target)")
                ])
            }
        } else {
            let rows = EstateController.warehouseCategoryRows(type: type, inventory: invEntries, warehouse: whEntries)
            for row in rows {
                let name = lingo.localize(row.item.nameKey, locale: locale)
                let iconPrefix = row.item.icon.map { "\($0) " } ?? ""
                let infoLabel = "\(iconPrefix)\(name) · 🎒\(row.inventoryCount) / 📦\(row.warehouseCount)"
                keyboard.append([
                    TGInlineKeyboardButton(text: infoLabel, callbackData: "estate:wh:info:\(row.item.id)")
                ])
            }
        }

        // Bulk action: deposit every unequipped unit of this category in one tap.
        // Equipped gear is filtered out by the service. Sits below all per-item
        // rows so it doesn't push individual transfers off the screen.
        let depositAllLabel = lingo.localize("estate.warehouse.button.deposit_all", locale: locale)
        keyboard.append([TGInlineKeyboardButton(text: depositAllLabel, callbackData: "estate:wh:depositall:\(type.rawValue)")])

        let back = lingo.localize("estate.back_root", locale: locale)
        keyboard.append([TGInlineKeyboardButton(text: back, callbackData: "estate:home:warehouse")])
        return TGInlineKeyboardMarkup(inlineKeyboard: keyboard)
    }

    /// Combine backpack + warehouse rows into a per-item-id summary. Only the
    /// requested `type` is kept. Inventory count excludes equipped rows because
    /// they can't be deposited. Items with zero on both sides are dropped.
    fileprivate static func warehouseCategoryRows(
        type: ItemType,
        inventory: [InventoryEntry],
        warehouse: [WarehouseEntry]
    ) -> [WarehouseCategoryRow] {
        var invCounts: [String: Int] = [:]
        var whCounts: [String: Int] = [:]
        var items: [String: Item] = [:]

        for row in inventory {
            guard let item = ItemCatalog.find(row.itemId), item.type == type else { continue }
            guard row.equippedSlot == nil else { continue }
            invCounts[item.id, default: 0] += row.quantity
            items[item.id] = item
        }
        for row in warehouse {
            guard let item = ItemCatalog.find(row.itemId), item.type == type else { continue }
            whCounts[item.id, default: 0] += row.quantity
            items[item.id] = item
        }

        let ids = Set(invCounts.keys).union(whCounts.keys)
        return ids.sorted().compactMap { id in
            guard let item = items[id] else { return nil }
            return WarehouseCategoryRow(
                item: item,
                inventoryCount: invCounts[id, default: 0],
                warehouseCount: whCounts[id, default: 0]
            )
        }
    }

    // MARK: - Plot drill-down (Phase 5.1)

    /// Body of the plot drill-down — header + one line per slot. Each
    /// claimed slot shows its current accumulation; empty slots are tagged.
    /// Keyboard `plotListKeyboard` carries the action buttons. Internal
    /// (not fileprivate) so CombatController's training-exit can refresh
    /// the same view after a Back tap.
    fileprivate func renderPlotList(plots: [Plot], session: User, lingo: Lingo, locale: String) -> String {
        let slotsAllowance = PlotService.slotsForLevel(session.estateLevel)
        let title = lingo.localize("estate.plot.list.title", locale: locale)
        let header = lingo.localize("estate.plot.list.header", locale: locale, interpolations: [
            "claimed":   "\(plots.count)",
            "allowance": "\(slotsAllowance)"
        ])
        var lines: [String] = ["🌾 <b>\(title)</b>", header, ""]
        let plotsBySlot = Dictionary(uniqueKeysWithValues: plots.map { ($0.slotIndex, $0) })
        for slot in 0..<slotsAllowance {
            if let plot = plotsBySlot[slot], let type = PlotType(rawValue: plot.plotType) {
                let icon = PlotCatalog.icon(for: type)
                // The name the plot wears at its level (2026-11-11).
                let typeName = lingo.localize(PlotCatalog.nameKey(for: type, level: plot.tier), locale: locale)
                let streams = PlotService.streams(for: plot)
                if let main = streams.first {
                    // Production plot — show the main stream's count and ready-mark.
                    let itemIcon = ItemCatalog.find(main.itemId)?.icon ?? ""
                    let readyMark = main.amount >= main.capacity ? lingo.localize("estate.plot.ready_mark", locale: locale) : ""
                    // A second stream (the mine's ore) right after the main
                    // count: " · <b>3/6</b> 🟤". Empty for a one-stream plot so
                    // the row stays clean. Each stream's carols (2026-12-24)
                    // stand right after its own count, as on the plot's card.
                    let carols = PlotService.carolBonus(of: plot)
                    func carolMark(_ index: Int) -> String {
                        CarolMath.bonusMark(index < carols.count ? carols[index] : 0)
                    }
                    let bonusSegment = carolMark(0) + streams.enumerated().dropFirst().map { index, stream in
                        " · <b>\(stream.amount)/\(stream.capacity)</b> \(ItemCatalog.find(stream.itemId)?.icon ?? "")"
                            + carolMark(index)
                    }.joined()
                    lines.append(lingo.localize("estate.plot.row.claimed", locale: locale, interpolations: [
                        "icon":  icon,
                        "slot":  "\(slot + 1)",
                        "type":  typeName,
                        "level": "\(plot.tier)",
                        "amount": "\(main.amount)",
                        "cap":   "\(main.capacity)",
                        "item":  itemIcon,
                        "bonus": bonusSegment,
                        "ready": readyMark
                    ]))
                } else {
                    // Non-producing plot (Training Ground et al.) — flat row.
                    lines.append(lingo.localize("estate.plot.row.training", locale: locale, interpolations: [
                        "icon": icon,
                        "slot": "\(slot + 1)",
                        "type": typeName
                    ]))
                }
            } else {
                lines.append(lingo.localize("estate.plot.row.empty", locale: locale, interpolations: [
                    "slot": "\(slot + 1)"
                ]))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Keyboard for the plot list: one button per slot (Harvest for claimed,
    /// Claim for empty), paired in rows of 2 to keep the keyboard compact,
    /// plus a Back row at the bottom. Internal so CombatController's
    /// training-exit can rebuild the keyboard.
    fileprivate func plotListKeyboard(plots: [Plot], session: User, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let slotsAllowance = PlotService.slotsForLevel(session.estateLevel)
        let plotsBySlot = Dictionary(uniqueKeysWithValues: plots.map { ($0.slotIndex, $0) })
        // A built plot's button is its own icon and name (2026-11-04, the
        // owner: «🌳 Ліщина», not «🚜 Ділянка 1»); a type standing more than
        // once adds its ordinal within the type, «🌾 Ферма (1)», «🌾 Ферма (2)».
        let types: [PlotType?] = (0..<slotsAllowance).map { slot in
            plotsBySlot[slot].flatMap { PlotType(rawValue: $0.plotType) }
        }
        let ordinals = PlotOrdinal.of(types)
        var buttons: [TGInlineKeyboardButton] = []
        for slot in 0..<slotsAllowance {
            if let type = types[slot] {
                // Every plot type produces since the Training Ground moved
                // into the house (2026-09-27). The name is the level's
                // (2026-11-11); the ordinal still counts within the TYPE.
                let icon = PlotCatalog.icon(for: type)
                let name = lingo.localize(PlotCatalog.nameKey(for: type, level: plotsBySlot[slot]?.tier ?? 1), locale: locale)
                let label = (icon.isEmpty ? "" : "\(icon) ") + name + (ordinals[slot].map { " (\($0))" } ?? "")
                buttons.append(TGInlineKeyboardButton(text: label, callbackData: "estate:plot:harvest:\(slot)"))
            } else {
                let label = lingo.localize("estate.plot.button.claim", locale: locale, interpolations: ["slot": "\(slot + 1)"])
                buttons.append(TGInlineKeyboardButton(text: label, callbackData: "estate:plot:claim:\(slot)"))
            }
        }
        var rows: [[TGInlineKeyboardButton]] = stride(from: 0, to: buttons.count, by: 2).map {
            Array(buttons[$0..<min($0 + 2, buttons.count)])
        }
        let back = lingo.localize("estate.back_root", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:root")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// Body of the plot-type picker shown after the player taps "Claim slot N".
    /// Phase 5.3c: Training Ground hidden until estate T3.
    fileprivate func renderPlotPicker(slot: Int, estateLevel: Int, lingo: Lingo, locale: String) -> String {
        let header = lingo.localize("estate.plot.picker.header", locale: locale, interpolations: [
            "slot": "\(slot + 1)"
        ])
        var lines: [String] = ["<b>\(header)</b>", ""]
        // The types a player builds — never the hazel the estate grants
        // (2026-11-01), which stands in slot 1 of every estate already.
        for type in PlotCatalog.buildableTypes {
            let icon = PlotCatalog.icon(for: type)
            let typeName = lingo.localize(PlotCatalog.nameKey(for: type), locale: locale)
            if let tuning = PlotCatalog.tuning(for: type) {
                // Production plot — show what a full holds at level 1, the plot
                // the player would build. "cap" was an English literal in a
                // Ukrainian sentence until 2026-09-15; the label is a locale key
                // («ємність» / "capacity" since 2026-11-01). Since 2026-11-11 a
                // level is a quantity a full, not a rate an hour.
                let capLabel = lingo.localize("estate.plot.capacity_label", locale: locale)
                let main = tuning.primary
                let itemName = ItemCatalog.find(main.itemId).map { lingo.localize($0.nameKey, locale: locale) } ?? main.itemId
                lines.append("\(icon) <b>\(typeName)</b> — \(itemName), \(capLabel) \(main.capacity)")
                // A second stream gets its own line, built from the level's
                // yield rather than written into the copy — the Mine's iron was
                // invisible here until 2026-09-15, so a player chose a plot
                // without knowing half of what it produces. Icons are Optional;
                // unwrap, never interpolate.
                for bonus in tuning.streams.dropFirst() {
                    let bonusItem = ItemCatalog.find(bonus.itemId)
                    let bonusIcon = bonusItem?.icon.map { "\($0) " } ?? ""
                    let bonusName = bonusItem.map { lingo.localize($0.nameKey, locale: locale) } ?? bonus.itemId
                    let also = lingo.localize("estate.plot.bonus_prefix", locale: locale)
                    lines.append("     \(also) \(bonusIcon)\(bonusName), \(capLabel) \(bonus.capacity)")
                }
            } else {
                // Non-producing plot (Training Ground) — name only; its blurb
                // goes on the shared line below, like everyone else's.
                lines.append("\(icon) <b>\(typeName)</b>")
            }
            // The lore, for EVERY type. Until 2026-09-15 this branch ran only
            // for plots that produce nothing, so four of the five blurbs were
            // written, translated, required by the validator — and rendered
            // nowhere. Indented under the numbers, like the bonus line.
            lines.append("     \(lingo.localize(PlotCatalog.descriptionKey(for: type), locale: locale))")
        }
        return lines.joined(separator: "\n")
    }

    /// The card behind a claimed slot: what this plot IS, and what is standing
    /// on it right now.
    ///
    /// Opened by a tap on the slot, ALWAYS — an empty plot used to answer with
    /// a toast that vanished, so the one screen a player visits daily said
    /// nothing about the plot it belonged to. The destination buttons sit on
    /// this card rather than behind it, which keeps the harvest exactly as many
    /// taps as it has always been: slot → where.
    /// `now` is passed in rather than taken here: the caller decides whether
    /// the destination buttons appear, and a second `Date()` could read one
    /// unit more than the text does.
    fileprivate func renderPlotCard(slot: Int, type: PlotType, tuning: PlotTuning, plot: Plot,
                                    at now: Date, lingo: Lingo, locale: String) -> String {
        let icon = PlotCatalog.icon(for: type)
        // The name and the level (2026-11-11): «Ділянка 3 · Рудня · рівень 2».
        let typeName = lingo.localize(PlotCatalog.nameKey(for: type, level: plot.tier), locale: locale)
        let header = lingo.localize("estate.plot.card.header_level", locale: locale, interpolations: [
            "slot": "\(slot + 1)", "type": typeName, "level": "\(plot.tier)"
        ])

        // One row per stream, standing amount against its own ceiling. Icons
        // are Optional — unwrap, never interpolate raw.
        func stream(_ state: PlotService.StreamState) -> String {
            let item = ItemCatalog.find(state.itemId)
            let itemIcon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? state.itemId
            return "\(itemIcon)\(name) — <b>\(state.amount)/\(state.capacity)</b>"
        }

        let states = PlotService.streams(for: plot, at: now)
        // The Christmas carols' bonus (2026-12-03), apart from the plot's own.
        let bonus = PlotService.carolBonus(of: plot)
        var lines = [
            "\(icon) \(header)",
            "",
            lingo.localize(PlotCatalog.descriptionKey(for: type), locale: locale),
            ""
        ]
        lines += states.enumerated().map { index, state in
            stream(state) + CarolMath.bonusMark(index < bonus.count ? bonus[index] : 0)
        }
        // A full takes the same time at every level, so the card says how long
        // instead of a rate an hour — 12 a full is 2.4 an hour, which no row of
        // whole units could print (2026-11-11). `Countdown` writes the duration.
        lines.append(lingo.localize("estate.plot.fill_time", locale: locale, interpolations: [
            "time": Countdown.format(Int(tuning.fillSeconds.rounded()), lingo: lingo, locale: locale)
        ]))
        if PlotCatalog.stepCost(for: type, toLevel: plot.tier + 1) == nil {
            lines.append(lingo.localize("estate.plot.top_level", locale: locale))
        }
        if states.allSatisfy({ $0.amount == 0 }), bonus.allSatisfy({ $0 == 0 }) {
            lines.append("")
            // 💤 in Swift, not in the template — the house rule for a leading
            // emoji, and the same one the toast this replaces followed.
            lines.append("💤 " + lingo.localize("estate.plot.card.empty", locale: locale))
        }
        return lines.joined(separator: "\n")
    }

    /// Card keyboard. The two destinations only appear when there is something
    /// to take; «⬆️ Покращити до рівня N» while a step is left (2026-11-11),
    /// with «✅» after it when everything its card asks for is in hand; the way
    /// back is always there, and goes where the picker's own Back goes.
    fileprivate func plotCardKeyboard(slot: Int, hasYield: Bool, nextLevel: Int?, upgradeReady: Bool,
                                      lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if hasYield {
            rows.append([
                TGInlineKeyboardButton(text: lingo.localize("estate.plot.harvest.button.to_bag", locale: locale),
                                       callbackData: "estate:plot:hvbag:\(slot)"),
                TGInlineKeyboardButton(text: lingo.localize("estate.plot.harvest.button.to_warehouse", locale: locale),
                                       callbackData: "estate:plot:hvwh:\(slot)")
            ])
        }
        if let nextLevel {
            // ⬆️ in Swift: a two-unit emoji ahead of `%{level}` breaks Lingo.
            let label = "⬆️ " + lingo.localize("estate.plot.button.upgrade", locale: locale,
                                              interpolations: ["level": "\(nextLevel)"])
            rows.append([TGInlineKeyboardButton(text: ReadyMark.label(label, ready: upgradeReady),
                                                callbackData: "estate:plot:up:\(slot)")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("estate.plot.card.back", locale: locale),
                                            callbackData: "estate:plot")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// The card for a type the player has PICKED but not yet built: the same
    /// shape as `renderPlotCard`, minus the standing amounts (there are none
    /// yet) and plus the line saying the choice cannot be taken back.
    ///
    /// It exists because claiming a slot was one tap on a button paired with
    /// its neighbour, and **nothing in the codebase deletes a `Plot` row or
    /// changes its type** — `PlotService` has `claim` and `harvest` and no
    /// third verb. A slip of the finger cost the slot for the life of the
    /// account. Every other buildable thing already reads list → detail → act
    /// (estate, weapon and bag upgrades; every purchase in the capital leads
    /// with `ItemCard`), so this is the plot picker joining them, not a new
    /// idea. Reported 2026-09-17.
    ///
    /// Since 2026-10-24 a plot costs materials, and the card lists them through
    /// `RequirementLine` above the warning: `inputs` is
    /// `PlotService.buildCost`, `stock` is `CraftingService.stock` — the two
    /// readings `PlotService.claim` pays from.
    fileprivate func renderPlotBuildConfirm(slot: Int, type: PlotType, inputs: [MaterialCostDTO],
                                            stock: [String: CraftingService.StockLine],
                                            lingo: Lingo, locale: String) -> String {
        let icon = PlotCatalog.icon(for: type)
        let typeName = lingo.localize(PlotCatalog.nameKey(for: type), locale: locale)
        let header = lingo.localize("estate.plot.card.header", locale: locale, interpolations: [
            "slot": "\(slot + 1)", "type": typeName
        ])
        let capLabel = lingo.localize("estate.plot.capacity_label", locale: locale)

        // The ceiling only — a plot that does not exist yet has nothing
        // standing in it. Icons are Optional; unwrap, never interpolate raw.
        func stream(_ stream: PlotStream) -> String {
            let item = ItemCatalog.find(stream.itemId)
            let itemIcon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? stream.itemId
            return "\(itemIcon)\(name) — \(capLabel) \(stream.capacity)"
        }

        var lines = [
            "\(icon) \(header)",
            "",
            lingo.localize(PlotCatalog.descriptionKey(for: type), locale: locale)
        ]
        // Level 1, the plot the player would build — every stream it yields,
        // like the picker, and how long a full takes (2026-11-11).
        if let tuning = PlotCatalog.tuning(for: type) {
            lines.append("")
            lines += tuning.streams.map(stream)
            lines.append(lingo.localize("estate.plot.fill_time", locale: locale, interpolations: [
                "time": Countdown.format(Int(tuning.fillSeconds.rounded()), lingo: lingo, locale: locale)
            ]))
        }
        if !inputs.isEmpty {
            lines.append("")
            lines.append("<b>" + lingo.localize("estate.upgrade.recipe_header", locale: locale) + "</b>")
            for input in inputs {
                lines.append(RequirementLine.item(input.itemId, have: stock[input.itemId]?.total ?? 0,
                                                  need: input.quantity, lingo: lingo, locale: locale))
            }
        }
        lines.append("")
        // ⚠️ in Swift, not in the template — the house rule for a leading emoji.
        lines.append("⚠️ " + lingo.localize("estate.plot.build.warning", locale: locale))
        return lines.joined(separator: "\n")
    }

    /// Confirm keyboard: «✅ Будувати», the journal's «📌», «🔙 Назад» — each on a
    /// row of its own (the owner's layout, 2026-11-01; Build and Back shared a
    /// row before the pin came). Back goes to the PICKER, not the plot list: the
    /// player who lands here by mistake wants a different type, not a different
    /// screen. The yes carries `number`, the plot number the card was priced at
    /// (`PlotBuildCost`, 2026-12-06): a card left in chat by the game before a
    /// wipe would otherwise build at whatever the next plot costs now, unseen.
    fileprivate func plotBuildConfirmKeyboard(slot: Int, type: PlotType, number: Int, pinned: Bool,
                                              lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: lingo.localize("estate.plot.build.button.confirm", locale: locale),
                                    callbackData: "estate:plot:build:\(slot):\(type.rawValue):\(number)")],
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "estate:plot:pin:\(slot):\(type.rawValue)",
                                     lingo: lingo, locale: locale),
            [TGInlineKeyboardButton(text: lingo.localize("estate.plot.build.button.back", locale: locale),
                                    callbackData: "estate:plot:claim:\(slot)")]
        ])
    }

    /// Picker keyboard — one button per plot type + Back to plot list. Phase
    /// 5.3c: Training Ground hidden until estate T3.
    fileprivate func plotPickerKeyboard(slot: Int, estateLevel: Int, ready: Set<PlotType>, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        var pair: [TGInlineKeyboardButton] = []
        for type in PlotCatalog.buildableTypes {
            let icon = PlotCatalog.icon(for: type)
            let typeName = lingo.localize(PlotCatalog.nameKey(for: type), locale: locale)
            let label = ReadyMark.label("\(icon) \(typeName)", ready: ready.contains(type))
            pair.append(TGInlineKeyboardButton(text: label, callbackData: "estate:plot:type:\(slot):\(type.rawValue)"))
            if pair.count == 2 {
                rows.append(pair)
                pair = []
            }
        }
        if !pair.isEmpty { rows.append(pair) }
        let back = lingo.localize("estate.plot.picker.back", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:plot")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Workshop (Phase 5.2)

    /// Compact workshop list — title + atmospheric description. Recipes only
    /// appear as inline buttons; tapping one opens its detail screen
    /// (`craft:detail:<recipe.id>`). Buttons stay grouped by category through
    /// their declaration order in `RecipeCatalog.all`.
    fileprivate func renderWorkshop(lingo: Lingo, locale: String) -> String {
        let title = lingo.localize("estate.workshop", locale: locale)
        let intro = lingo.localize("workshop.description", locale: locale)
        return "<b>\(title)</b>\n\(intro)"
    }

    /// Workshop keyboard — one `[<icon> <name>]` button per recipe (opens detail)
    /// + Back. Buttons are grouped visually by category via their declaration
    /// order in `RecipeCatalog.all`. The tannery's armour patterns are not
    /// listed since 2026-09-28 — nobody crafts armour, the Master sells it.
    /// Kitchen recipes never appear here (they live in the Kitchen view, gated
    /// by the room's T2 unlock).
    fileprivate func workshopKeyboard(held: [String: Int], silver: Int, weaponReady: Bool, bagReady: Bool,
                                      learned: Set<String>, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        // Phase 5.2.2 weapon-upgrade entry. One universal button at the top —
        // the player has only one upgradable weapon (their class starter),
        // so the detail screen resolves it dynamically; no class-specific
        // labels needed here.
        let upgradeLabel = ReadyMark.label(lingo.localize("weapon.upgrade.button", locale: locale), ready: weaponReady)
        rows.append([TGInlineKeyboardButton(text: upgradeLabel, callbackData: "weapon:upgrade:detail")])

        // Phase 5.3d bag-upgrade entry. Same universal-button pattern; the
        // detail screen reads `User.bagTier` dynamically. The button stays
        // visible at max tier so the detail screen can render the "fully
        // upgraded" message.
        let bagUpgradeLabel = ReadyMark.label(lingo.localize("bag.upgrade.button", locale: locale), ready: bagReady)
        rows.append([TGInlineKeyboardButton(text: bagUpgradeLabel, callbackData: "bag:upgrade:detail")])

        // 2026-09-27 — taking a piece apart, the reverse of its pattern and the
        // only way to be rid of armour worn to 1/1. The armour patterns stayed
        // in the data for this when crafting armour went (2026-09-28).
        let salvageLabel = lingo.localize("workshop.salvage.button", locale: locale)
        rows.append([TGInlineKeyboardButton(text: salvageLabel, callbackData: "estate:salvage:list")])

        for recipe in RecipeCatalog.all {
            // Kitchen recipes belong to the Kitchen view. The furnace's smelt is
            // the Workshop's, listed beside the ingot (2026-11-12: the owner took
            // away the furnace's own screen).
            if recipe.category == .kitchen { continue }
            // Armour patterns are kept for salvage, not listed (2026-09-28).
            guard recipe.category.isCraftable else { continue }
            let outputItem = ItemCatalog.find(recipe.output.itemId)
            let outputIcon = outputItem?.icon ?? ""
            let outputName = outputItem.map { lingo.localize($0.nameKey, locale: locale) } ?? recipe.output.itemId
            let iconSegment = outputIcon.isEmpty ? "" : "\(outputIcon) "
            // The smelt is listed before it is learned — its tap says who teaches
            // it — but never as ready.
            let known = !recipe.category.requiresLearning || learned.contains(recipe.id)
            let label = ReadyMark.label("\(iconSegment)\(outputName)",
                                        ready: known && ReadyChecks.recipe(recipe, held: held, silver: silver))
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "craft:detail:\(recipe.id)")])
        }
        let back = lingo.localize("estate.back_home", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:home")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// Recipe detail body — output header, lore description (when set), recipe
    /// inputs, and stat bonuses (when the output is gear). Used both for the
    /// initial detail view and for the in-place refresh after a successful craft
    /// (the `✅ Crafted ...` banner is appended to the bottom by the caller so
    /// it's visible without scrolling past a tall recipe list).
    fileprivate func renderRecipeDetail(recipe: Recipe, stock: [String: CraftingService.StockLine],
                                       warnings: [String] = [],
                                       lingo: Lingo, locale: String) -> String {
        let outputItem = ItemCatalog.find(recipe.output.itemId)
        let outputIcon = outputItem?.icon ?? ""
        let outputName = outputItem.map { lingo.localize($0.nameKey, locale: locale) } ?? recipe.output.itemId

        // The smelt's card (2026-11-11; on the workshop's list since 2026-11-12):
        // the iron, then what goes in and what comes out, then the lines it
        // counts — the iron's own lore talks of ingots and would only confuse
        // the card that makes iron.
        if recipe.category == .furnace {
            func part(_ itemId: String, _ quantity: Int) -> String {
                let item = ItemCatalog.find(itemId)
                let icon = item?.icon.map { "\($0) " } ?? ""
                return "\(quantity)× \(icon)\(item.map { lingo.localize($0.nameKey, locale: locale) } ?? itemId)"
            }
            var lines = [(outputIcon.isEmpty ? "" : "\(outputIcon) ") + "<b>\(outputName)</b>", ""]
            lines.append(recipe.inputs.map { part($0.itemId, $0.quantity) }.joined(separator: " + ")
                         + " → " + part(recipe.output.itemId, recipe.output.quantity))
            lines.append("")
            lines.append("<b>" + lingo.localize("workshop.detail.recipe", locale: locale) + "</b>")
            for input in recipe.inputs {
                lines.append(RequirementLine.item(input.itemId, have: stock[input.itemId]?.total ?? 0,
                                                  need: input.quantity, lingo: lingo, locale: locale))
            }
            lines += warnings
            return lines.joined(separator: "\n")
        }

        var lines: [String] = ["\(outputIcon) <b>\(outputName)</b>"]

        if let descKey = outputItem?.descriptionKey {
            let desc = lingo.localize(descKey, locale: locale)
            lines.append("")
            lines.append("<i>\(desc)</i>")
        }

        // Recipe section.
        lines.append("")
        lines.append("<b>" + lingo.localize("workshop.detail.recipe", locale: locale) + "</b>")
        // Each input carries what the player actually holds. The number is the
        // COMBINED bag + warehouse total, because that is what `craft` spends —
        // quoting the bag alone would refuse to add up against the button. Both
        // read `CraftingService.stock`, so they cannot drift apart.
        //
        // Added 2026-09-16 from a player report: the only place this figure
        // appeared was the shortage modal, so the way to read your own pantry
        // was to try to cook and fail. A screen that answers a question only
        // when you get it wrong is a screen that has the answer and is sitting
        // on it.
        for input in recipe.inputs {
            let have = stock[input.itemId]?.total ?? 0
            lines.append(RequirementLine.item(input.itemId, have: have, need: input.quantity,
                                              lingo: lingo, locale: locale))
        }
        // `QuestWarning`'s lines, under the ingredients they are about
        // (2026-11-22: every recipe card).
        lines += warnings

        // Stats section — gear (gearStats). Mutually exclusive with effects
        // in v1 (no current item is both equippable and consumable).
        if let stats = outputItem?.gearStats {
            var statLines: [String] = []
            if stats.attack != 0 {
                statLines.append("   +\(stats.attack) ⚔️ \(lingo.localize("workshop.stats.attack", locale: locale))")
            }
            if stats.defense != 0 {
                statLines.append("   +\(stats.defense) 🛡 \(lingo.localize("workshop.stats.defense", locale: locale))")
            }
            if stats.hp != 0 {
                statLines.append("   +\(stats.hp) ❤️ \(lingo.localize("profile.health", locale: locale))")
            }
            if stats.crit != 0 {
                statLines.append("   +\(stats.crit) 💥 \(lingo.localize("workshop.stats.crit", locale: locale))")
            }
            if stats.dodge != 0 {
                statLines.append("   +\(stats.dodge) 💨 \(lingo.localize("workshop.stats.dodge", locale: locale))")
            }
            if stats.accuracy != 0 {
                statLines.append("   +\(stats.accuracy) 🎯 \(lingo.localize("workshop.stats.accuracy", locale: locale))")
            }
            if !statLines.isEmpty {
                lines.append("")
                lines.append("<b>" + lingo.localize("workshop.detail.stats", locale: locale) + "</b>")
                lines.append(contentsOf: statLines)
            }
        }

        // Effects section — consumables (food/potion). Each `ItemEffect` is
        // rendered as a single line with a per-effect icon.
        if let effects = outputItem?.effects, !effects.isEmpty {
            var effectLines: [String] = []
            for effect in effects {
                switch effect {
                case .restoreVigor(let n):
                    effectLines.append("   +\(n) 🍖 \(lingo.localize("workshop.effect.vigor", locale: locale))")
                case .restoreHP(let n):
                    effectLines.append("   +\(n) ❤️ \(lingo.localize("workshop.effect.hp", locale: locale))")
                // The fortune teller brews these; no recipe of the estate's makes one.
                case .restoreVigorPercent, .restoreHPPercent, .sleepWard, .vigorThrift:
                    break
                }
            }
            if !effectLines.isEmpty {
                lines.append("")
                lines.append("<b>" + lingo.localize("workshop.detail.effects", locale: locale) + "</b>")
                lines.append(contentsOf: effectLines)
            }
        }

        return lines.joined(separator: "\n")
    }

    /// Detail-screen keyboard — primary action (Craft / Cook), the kitchen's
    /// batches beside it, the journal's «📌», Back-to-room. Action verb and back
    /// target both come from `recipe.category` so the same keyboard works for
    /// Workshop and Kitchen; `offer` is `.none` for the workshop.
    ///
    /// The single craft and «×5» carry `seen`, what the card counted
    /// (`CraftingService.stamp`, 2026-12-05): a double tap made two, the second
    /// tap carrying the same button. «Усі (N)» needs none — its N is its check.
    fileprivate func recipeDetailKeyboard(recipe: Recipe, pinned: Bool, offer: CraftMath.Offer, seen: Int,
                                          lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let action = lingo.localize(recipe.category.actionButtonKey, locale: locale)
        let back = lingo.localize("workshop.detail.button.back", locale: locale)
        var rows = [[TGInlineKeyboardButton(text: action, callbackData: "craft:\(recipe.id):\(seen)")]]
        // «🍳 ×5» and «🍳 Усі (N)» (2026-11-04, the owner's pick), each on a row
        // of its own under the plain button — a column, on the owner's word
        // («Постав кнопки в стовпчик»), not the bag's one row. The 🍳 is
        // prepended here: a two-unit emoji ahead of `%{count}` breaks Lingo's
        // interpolation.
        let batchIcon = recipe.category.batchIcon
        if let preset = offer.preset {
            let label = lingo.localize("kitchen.detail.button.cook_n", locale: locale,
                                       interpolations: ["count": "\(preset)"])
            rows.append([TGInlineKeyboardButton(text: "\(batchIcon) \(label)", callbackData: "craft:n:\(recipe.id):\(preset):\(seen)")])
        }
        if let all = offer.all {
            let label = lingo.localize("kitchen.detail.button.cook_all", locale: locale,
                                       interpolations: ["count": "\(all)"])
            rows.append([TGInlineKeyboardButton(text: "\(batchIcon) \(label)", callbackData: "craft:all:\(recipe.id):\(all)")])
        }
        rows.append(RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "craft:pin:\(recipe.id)", lingo: lingo, locale: locale))
        rows.append([TGInlineKeyboardButton(text: back, callbackData: recipe.category.backCallbackData)])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Kitchen (Phase 5.2.1)

    /// Compact kitchen list — title + atmospheric description. Recipes appear
    /// only as inline buttons via `kitchenKeyboard`. If the player has not
    /// learned any kitchen recipes yet, the empty-state hint is shown
    /// instead so the room never looks broken.
    fileprivate func renderKitchen(learnedKitchenCount: Int, lingo: Lingo, locale: String) -> String {
        let title = lingo.localize("estate.kitchen", locale: locale)
        let intro = lingo.localize("kitchen.description", locale: locale)
        var body = "<b>\(title)</b>\n\(intro)"
        if learnedKitchenCount == 0 {
            body += "\n\n" + lingo.localize("kitchen.empty", locale: locale)
        }
        return body
    }

    /// Kitchen keyboard — one `[<icon> <name>]` button per **learned** kitchen
    /// recipe + Back. Empty list (no learned kitchen recipes) just shows the
    /// Back button.
    fileprivate func kitchenKeyboard(learnedRecipeIds: Set<String>, held: [String: Int], silver: Int,
                                     lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        for recipe in RecipeCatalog.recipes(in: .kitchen) where learnedRecipeIds.contains(recipe.id) {
            let outputItem = ItemCatalog.find(recipe.output.itemId)
            let outputIcon = outputItem?.icon ?? ""
            let outputName = outputItem.map { lingo.localize($0.nameKey, locale: locale) } ?? recipe.output.itemId
            let iconSegment = outputIcon.isEmpty ? "" : "\(outputIcon) "
            let label = ReadyMark.label("\(iconSegment)\(outputName)", ready: ReadyChecks.recipe(recipe, held: held, silver: silver))
            rows.append([TGInlineKeyboardButton(text: label, callbackData: "craft:detail:\(recipe.id)")])
        }
        let back = lingo.localize("estate.back_home", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:home")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }
}

/// Summary row for a single item in the warehouse category drill-down.
fileprivate struct WarehouseCategoryRow {
    let item: Item
    let inventoryCount: Int
    let warehouseCount: Int
}

// MARK: - Callback Queries

extension EstateController {
    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let message = query.message else { return false }
        guard let data = query.data else { return false }
        // Safety net for stale `combat:*` inline callbacks lingering in chat
        // history (e.g. an old round message tapped while browsing the estate).
        // Combat is now reply-keyboard driven and flips routerName to "combat"
        // even for training, so this no longer carries live combat — it just
        // forwards to CombatController's legacy handler to recover gracefully.
        if data.hasPrefix("combat:") {
            return try await CombatController.onCallbackQuery(context: context)
        }
        // Phase 5.2 Workshop crafting. These callbacks live outside the `estate:`
        // namespace so they must be matched BEFORE the prefix guard below:
        //   craft:detail:<recipe.id>        — opens the recipe's detail screen
        //   craft:n:<recipe.id>:<count>:<seen> — the kitchen's «🍳 ×5» (2026-11-04)
        //   craft:all:<recipe.id>:<count>   — the kitchen's «🍳 Усі (N)»
        //   craft:<recipe.id>:<seen>        — performs one craft (issued from the
        //                                     detail screen's [🔨 Craft] button)
        // `<seen>` is what the card counted (`CraftingService.stamp`, 2026-12-05).
        // The journal's «📌» on the estate's price cards (2026-10-10) — each in
        // its card's namespace, so `craft:pin:` goes ahead of the bare `craft:`,
        // and so do the two batches.
        if data.hasPrefix("craft:pin:") {
            return try await handleCraftPin(data: data, query: query, message: message, context: context)
        }
        if data == "weapon:upgrade:pin" || data == "estate:upgrade:pin" || data == "bag:upgrade:pin" {
            return try await handleUpgradePin(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("craft:detail:") {
            return try await handleCraftDetail(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("craft:n:") || data.hasPrefix("craft:all:") {
            return try await handleCraftBatch(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("craft:") {
            return try await handleCraft(data: data, query: query, message: message, context: context)
        }
        // Phase 5.2.2 weapon upgrade — also lives outside the `estate:` namespace.
        //   weapon:upgrade:detail   — open the upgrade detail screen for the
        //                             player's current weapon
        //   weapon:upgrade:confirm:<tier> — perform one upgrade step (issued by the
        //                             [🔨 Upgrade] button on the detail screen;
        //                             `<tier>` is the one it showed, 2026-12-05)
        if data == "weapon:upgrade:detail" {
            return try await handleWeaponUpgradeDetail(query: query, message: message, context: context)
        }
        if data == "weapon:upgrade:confirm" || data.hasPrefix(weaponUpgradeConfirmPrefix) {
            return try await handleWeaponUpgradeConfirm(data: data, query: query, message: message, context: context)
        }
        // Phase 5.3c estate upgrade — own detail / confirm screens.
        if data == "estate:upgrade:detail" {
            return try await handleEstateUpgradeDetail(query: query, message: message, context: context)
        }
        if data == "estate:upgrade:confirm" || data.hasPrefix(estateUpgradeConfirmPrefix) {
            return try await handleEstateUpgradeConfirm(data: data, query: query, message: message, context: context)
        }
        // Phase 5.3d bag upgrade — same shape as the weapon/estate upgrades.
        if data == "bag:upgrade:detail" {
            return try await handleBagUpgradeDetail(query: query, message: message, context: context)
        }
        if data == "bag:upgrade:confirm" || data.hasPrefix(bagUpgradeConfirmPrefix) {
            return try await handleBagUpgradeConfirm(data: data, query: query, message: message, context: context)
        }
        // Anything that doesn't belong to the estate's own callback namespace
        // (e.g. `journal:` from the profile, stale `explore:*` from a passive
        // report pushed while the player is in the estate, `fortune:*` insurance)
        // is forwarded to MainController, which owns those prefixes and falls
        // back to deleting truly unknown inline messages. Returning `false`
        // here used to surface "Unsupported content type." to the player.
        guard data.hasPrefix("estate:") else {
            return try await MainController.onCallbackQuery(context: context)
        }

        let ctrl = Controllers.estateController
        let locale = context.session.locale

        if data.hasPrefix("estate:salvage:") {
            return try await handleSalvage(data: data, query: query, message: message, context: context)
        }
        // The Training Ground, a house room since 2026-09-27. The plot-based
        // ground's buttons (`estate:plot:train:<slot>`, `estate:training:learn:`)
        // still sit in chat history, and they land here on the building's screen.
        if data == "estate:home:training" || data.hasPrefix("estate:training:") || data.hasPrefix("estate:plot:train:") {
            return try await handleTraining(data: data, query: query, message: message, context: context)
        }
        // The Christmas carols' window (2026-12-03).
        if data.hasPrefix("estate:window:") {
            return try await Self.handleWindow(data: data, query: query, message: message, context: context)
        }
        // The Christmas event's wolf cub (2026-12-03): its card and its two taps.
        if data == "estate:home:cub" || data.hasPrefix("estate:cub:") {
            return try await handleCub(data: data, query: query, message: message, context: context)
        }

        let text: String
        let inline: TGInlineKeyboardMarkup

        // The warehouse's buttons outlive the warehouse (2026-11-01): a screen
        // left in chat moved the bag the governor carries — a find put away
        // from the forest is a find a death cannot take. The estate's door
        // refuses while an expedition row stands, so its warehouse does too.
        // Only the typed prompt's Cancel stays open, to close what is open.
        if data.hasPrefix("estate:wh:") || data.hasPrefix("estate:wg:"), data != "estate:wh:cancelN",
           try await ExplorationState.current(for: context.session, on: context.db) != nil {
            let notice = context.lingo.localize("estate.blocked_by_expedition", gender: context.session.gender, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: notice, showAlert: true))
            return true
        }

        // The warehouse as list → card (2026-11-01, the owner's design): a
        // name opens the item's card, where the moves, «✏️» and — for gear —
        // «🛡 Одягнути» live.
        if data.hasPrefix("estate:wh:info:") {
            return try await handleWarehouseCard(data: data, query: query, message: message, context: context)
        }
        // The wagon in the yard (2026-11-08, `spec-wagon.md` §3.3).
        if data.hasPrefix("estate:wg:") {
            return try await handleWagonCallback(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:wh:put1:") || data.hasPrefix("estate:wh:putall:")
            || data.hasPrefix("estate:wh:take1:") || data.hasPrefix("estate:wh:takeall:") {
            return try await handleWarehouseCardMove(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:wh:typeput:") || data.hasPrefix("estate:wh:typetake:") {
            return try await handleWarehouseTypedEntry(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:wh:wear:") {
            return try await handleWarehouseWear(data: data, query: query, message: message, context: context)
        }

        // Bulk deposit — must be matched before the per-item `deposit:` /
        // `withdraw:` prefixes since "depositall" technically starts with
        // "deposit". Order keeps the routing unambiguous.
        if data.hasPrefix("estate:wh:depositall:") {
            return try await handleWarehouseDepositAll(data: data, query: query, message: message, context: context)
        }

        // Custom-quantity transfer flow — two-stage prompt. Must be matched
        // before the per-item `withdraw:` prefix since "transferN" technically
        // doesn't overlap, but we group all `transfer*` checks first for
        // routing clarity. Direction-choice callbacks (`transferPut:` /
        // `transferTake:`) edit the prompt in place and stamp direction onto
        // the pending entry; the cancel callback works in either stage.
        if data.hasPrefix("estate:wh:transferN:") {
            return try await handleWarehouseTransferNEntry(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:wh:transferPut:") || data.hasPrefix("estate:wh:transferTake:") {
            return try await handleWarehouseTransferDirection(data: data, query: query, message: message, context: context)
        }
        if data == "estate:wh:cancelN" {
            return try await handleWarehouseTransferNCancel(query: query, message: message, context: context)
        }

        if data.hasPrefix("estate:wh:deposit:") || data.hasPrefix("estate:wh:withdraw:") {
            return try await handleWarehouseTransfer(data: data, query: query, message: message, context: context)
        }

        // Phase 5.1 plot actions: claim a slot, pick a type, or harvest. The
        // claim/type/harvest handlers do their own messaging (modal alerts on
        // failure, inline status banner on success) and return early.
        if data.hasPrefix("estate:plot:claim:") {
            return try await handlePlotClaimPicker(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:type:") {
            return try await handlePlotTypeChosen(data: data, query: query, message: message, context: context)
        }
        // The QUESTION keeps the old `type:` callback and the BUILD gets the new
        // one, deliberately: a picker message still sitting in chat history then
        // leads to the question rather than silently building on a slot that can
        // never be rebuilt. A stale button should land on the safe path.
        if data.hasPrefix("estate:plot:build:") {
            return try await handlePlotBuildConfirmed(data: data, query: query, message: message, context: context)
        }
        // The build card's «📌» (2026-11-01) — it writes a journal note, never a plot.
        if data.hasPrefix("estate:plot:pin:") {
            return try await handlePlotPin(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:harvest:") {
            return try await handlePlotHarvest(data: data, query: query, message: message, context: context)
        }
        // A plot's step up (2026-11-11): the card, the yes, the «📌».
        if data.hasPrefix("estate:plot:up:") {
            return try await handlePlotUpgradeCard(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:upok:") {
            return try await handlePlotUpgradeConfirm(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:uppin:") {
            return try await handlePlotUpgradePin(data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:hvbag:") {
            return try await handlePlotHarvestTo(destination: .bag, data: data, query: query, message: message, context: context)
        }
        if data.hasPrefix("estate:plot:hvwh:") {
            return try await handlePlotHarvestTo(destination: .warehouse, data: data, query: query, message: message, context: context)
        }

        if data.hasPrefix("estate:wh:") {
            // Warehouse category drill-down (e.g. estate:wh:food).
            let typeRaw = String(data.dropFirst("estate:wh:".count))
            guard let type = ItemType(rawValue: typeRaw) else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            let invEntries = try await InventoryEntry.list(for: context.session, on: context.db)
            let whEntries = try await WarehouseEntry.list(for: context.session, on: context.db)
            text = ctrl.renderWarehouseCategory(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
            inline = ctrl.warehouseCategoryKeyboard(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        } else {
            switch data {
            case "estate:root":
                (text, inline) = try await ctrl.rootScreen(context: context)
            case "estate:home":
                text = ctrl.homeText(lingo: context.lingo, locale: locale)
                inline = await ctrl.homeMarkup(context: context)
            case "estate:home:workshop" where context.session.estateLevel < EstateTierGates.workshop:
                // Stale callback: room not unlocked yet. Surface a clean alert
                // and leave the screen as-is. 🔒 prepended in Swift — leading
                // supplementary-plane emoji breaks Lingo's `%{var}` parser.
                let alert = "🔒 " + context.lingo.localize("estate.locked.room", locale: locale, interpolations: [
                    "tier": "\(EstateTierGates.workshop)"
                ])
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                    callbackQueryId: query.id, text: alert, showAlert: true
                ))
                return true
            case "estate:home:kitchen" where context.session.estateLevel < EstateTierGates.kitchen:
                let alert = "🔒 " + context.lingo.localize("estate.locked.room", locale: locale, interpolations: [
                    "tier": "\(EstateTierGates.kitchen)"
                ])
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                    callbackQueryId: query.id, text: alert, showAlert: true
                ))
                return true
            case "estate:plot":
                let plots = try await PlotService.estatePlots(for: context.session, on: context.db)
                text = ctrl.renderPlotList(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
                inline = ctrl.plotListKeyboard(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
            case "estate:home:workshop":
                text = ctrl.renderWorkshop(lingo: context.lingo, locale: locale)
                let held = try await ReadyChecks.held(for: context.session, on: context.db)
                inline = ctrl.workshopKeyboard(held: held, silver: context.session.silver,
                                               weaponReady: try await ReadyChecks.weaponUpgrade(context.session, held: held, on: context.db),
                                               bagReady: ReadyChecks.bagUpgrade(context.session, held: held),
                                               learned: try await LearnedRecipe.allIds(for: context.session, on: context.db),
                                               lingo: context.lingo, locale: locale)
            case "estate:home:kitchen":
                let learnedIds = try await LearnedRecipe.allIds(for: context.session, on: context.db)
                // Always-available starters union with player-learned recipes.
                let availableIds = learnedIds.union(RecipeCatalog.starterRecipeIds)
                let availableKitchen = RecipeCatalog.recipes(in: .kitchen).filter { availableIds.contains($0.id) }.count
                text = ctrl.renderKitchen(learnedKitchenCount: availableKitchen, lingo: context.lingo, locale: locale)
                inline = ctrl.kitchenKeyboard(learnedRecipeIds: availableIds,
                                              held: try await ReadyChecks.held(for: context.session, on: context.db),
                                              silver: context.session.silver, lingo: context.lingo, locale: locale)
            case "estate:home:warehouse":
                // Per-unit (2026-05-12): sums quantities, not rows — and names
                // the wagon in the yard (2026-11-08) while there is one.
                let root = try await Self.warehouseRootScreen(context: context)
                text = root.text
                inline = root.markup
            default:
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
        }

        // The estate root is level artwork, so this screen is usually a caption
        // rather than text — `editScreen` reads which off the message itself.
        // A room with a picture of its own swaps it in, and the house and the
        // root put the manor back; the swap happens only when the message shows
        // something else, so every other redraw is still a caption edit.
        if let art = Self.screenArt(for: data, estateLevel: context.session.estateLevel) {
            await editScreen(message, art: art, text: text, replyMarkup: inline, bot: context.bot)
        } else {
            await editScreen(message, text: text, replyMarkup: inline, bot: context.bot)
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        return true
    }

    /// The picture a screen of the estate's one message wears (2026-11-10).
    /// A room's own is `Assets/estate/<room>.jpg`; the house and the root wear
    /// the manor the message was sent with, which is what takes a room's
    /// picture off again on the way out. Nil leaves the picture alone — a
    /// room's sub-screens, and every room without art yet. A new room's
    /// picture is a file and a line here.
    static func screenArt(for callback: String, estateLevel: Int) -> String? {
        switch callback {
        case "estate:home:warehouse":
            return "\(projectPath)/Assets/estate/warehouse.jpg"
        case "estate:home:training":
            return "\(projectPath)/Assets/estate/training.jpg"
        case "estate:home:kitchen":
            return "\(projectPath)/Assets/estate/kitchen.jpg"
        case "estate:home:workshop":
            return "\(projectPath)/Assets/estate/workshop.jpg"
        case "estate:home", "estate:root", "estate:plot":
            return "\(projectPath)/Assets/estate/level_\(estateLevel).jpg"
        default:
            // A built plot's card: `plot:<type>` → `plot_<type>.jpg`, so a
            // plot type's picture is a dropped file (the sawmill is `forest`).
            // A type without one keeps the manor the plot list wears.
            guard callback.hasPrefix("plot:") else { return nil }
            return "\(projectPath)/Assets/estate/plot_\(callback.dropFirst("plot:".count)).jpg"
        }
    }

    // MARK: - The warehouse's cards (2026-11-01)

    /// `estate:wh:info:<target>` — the item's card, drawn over the list (it
    /// used to answer with the description in a modal). A gear ROW's id opens
    /// that copy's card wherever it lies; a stackable's item id its card; a
    /// gear item id — a button from before rows had ids — the gear list, which
    /// names every copy. A target that is gone redraws its list.
    static func handleWarehouseCard(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        let target = String(data.dropFirst("estate:wh:info:".count))
        if let rowId = UUID(uuidString: target) {
            if let card = try await warehouseGearCard(rowId: rowId, context: context) {
                await editScreen(message, text: card.text, replyMarkup: card.markup, bot: context.bot)
            } else {
                try await redrawWarehouseGear(message: message, context: context)
            }
            return true
        }
        guard let item = ItemCatalog.find(target) else { return true }
        if item.type == .gear {
            try await redrawWarehouseGear(message: message, context: context)
            return true
        }
        try await redrawWarehouseItem(item, message: message, context: context)
        return true
    }

    /// A stackable's card: its description, «🎒 У сумці: N · 📦 На складі: M»,
    /// then a row each way — «⬆️ 📦 1» «⬆️ Усі (N)» «⬆️ ✏️» and «⬇️ 🎒 1»
    /// «⬇️ Усі (M)» «⬇️ ✏️» — the ✏️ in each row asking straight for a number,
    /// its direction already chosen (the owner's pick: no «Куди?»). A side that
    /// holds none has no row; a side holding one has only its «1». Nothing is
    /// thrown away here — the owner: only from a bag. Nil when neither side
    /// holds any.
    fileprivate static func warehouseCard(for item: Item, context: Context) async throws
    -> (text: String, markup: TGInlineKeyboardMarkup)? {
        guard let userId = context.session.id else { return nil }
        let inBag = try await InventoryEntry.totalQuantity(of: item.id, for: userId, on: context.db)
        let inWarehouse = try await WarehouseEntry.totalQuantity(of: item.id, for: userId, on: context.db)
        guard inBag + inWarehouse > 0 else { return nil }
        let lingo = context.lingo, locale = context.session.locale

        let icon = item.icon.map { "\($0) " } ?? ""
        var lines = ["\(icon)<b>\(lingo.localize(item.nameKey, locale: locale))</b>"]
        if let descKey = item.descriptionKey {
            lines.append("")
            lines.append("<i>\(lingo.localize(descKey, locale: locale))</i>")
        }
        lines.append("")
        lines.append("🎒 " + lingo.localize("inventory.card.in_bag", locale: locale, interpolations: ["count": "\(inBag)"])
                     + " · 📦 " + lingo.localize("estate.warehouse.card.in_wh", locale: locale,
                                                interpolations: ["count": "\(inWarehouse)"]))

        func row(held: Int, oneKey: String, arrow: String, verb: String) -> [TGInlineKeyboardButton] {
            var buttons = [TGInlineKeyboardButton(text: lingo.localize(oneKey, locale: locale),
                                                  callbackData: "estate:wh:\(verb)1:\(item.id)")]
            if held >= 2 {
                buttons.append(TGInlineKeyboardButton(
                    text: "\(arrow) " + lingo.localize("estate.warehouse.card.all", locale: locale,
                                                       interpolations: ["count": "\(held)"]),
                    callbackData: "estate:wh:\(verb)all:\(item.id)"))
                buttons.append(TGInlineKeyboardButton(text: "\(arrow) ✏️", callbackData: "estate:wh:type\(verb):\(item.id)"))
            }
            return buttons
        }
        var rows: [[TGInlineKeyboardButton]] = []
        if inBag > 0 {
            rows.append(row(held: inBag, oneKey: "estate.warehouse.card.put_one", arrow: "⬆️", verb: "put"))
        }
        if inWarehouse > 0 {
            rows.append(row(held: inWarehouse, oneKey: "estate.warehouse.card.take_one", arrow: "⬇️", verb: "take"))
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("inventory.card.back", locale: locale),
                                            callbackData: "estate:wh:\(item.type.rawValue)")])
        return (lines.joined(separator: "\n"), TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// A gear copy's card — the bag's own text (`BagCard.gearText`) — with
    /// «🛡 Одягнути» and its one move: «⬆️ 📦» for a copy in the bag
    /// (none for a class weapon, which never goes to the warehouse), «⬇️ 🎒»
    /// for one in the warehouse (the words went on 2026-11-05, the owner). Nil when the row is gone or worn.
    fileprivate static func warehouseGearCard(rowId: UUID, context: Context) async throws
    -> (text: String, markup: TGInlineKeyboardMarkup)? {
        guard let userId = context.session.id else { return nil }
        let lingo = context.lingo, locale = context.session.locale
        let state: GearState
        let item: Item
        let move: TGInlineKeyboardButton?
        if let row = try await InventoryEntry.query(on: context.db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$id, .equal, rowId)
            .first() {
            guard row.equippedSlot == nil, let found = ItemCatalog.find(row.itemId) else { return nil }
            state = row.gearState
            item = found
            move = WeaponUpgradeCatalog.isUpgradable(found.id) ? nil : TGInlineKeyboardButton(
                text: lingo.localize("estate.warehouse.transfer_n.dir_put", locale: locale),
                callbackData: "estate:wh:deposit:\(rowId.uuidString)")
        } else if let row = try await WarehouseEntry.query(on: context.db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$id, .equal, rowId)
            .first(), let found = ItemCatalog.find(row.itemId) {
            state = row.gearState
            item = found
            move = TGInlineKeyboardButton(
                text: lingo.localize("estate.warehouse.transfer_n.dir_take", locale: locale),
                callbackData: "estate:wh:withdraw:\(rowId.uuidString)")
        } else {
            return nil
        }

        var actions: [TGInlineKeyboardButton] = []
        if item.slot != nil {
            actions.append(TGInlineKeyboardButton(text: lingo.localize("inventory.action.gear", locale: locale),
                                                  callbackData: "estate:wh:wear:\(rowId.uuidString)"))
        }
        if let move { actions.append(move) }
        var rows: [[TGInlineKeyboardButton]] = []
        if !actions.isEmpty { rows.append(actions) }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("inventory.card.back", locale: locale),
                                            callbackData: "estate:wh:\(ItemType.gear.rawValue)")])
        return (BagCard.gearText(item: item, state: state, lingo: lingo, locale: locale),
                TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// The category's list, as the drill-down draws it.
    fileprivate static func warehouseList(type: ItemType, context: Context) async throws
    -> (text: String, markup: TGInlineKeyboardMarkup) {
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        let invEntries = try await InventoryEntry.list(for: context.session, on: context.db)
        let whEntries = try await WarehouseEntry.list(for: context.session, on: context.db)
        return (ctrl.renderWarehouseCategory(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale),
                ctrl.warehouseCategoryKeyboard(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale))
    }

    /// The stackable's card while either side holds any, else its list;
    /// `statusLine` goes out as the banner under it.
    fileprivate static func redrawWarehouseItem(_ item: Item, message: TGMaybeInaccessibleMessage,
                                                context: Context, statusLine: String? = nil) async throws {
        let screen: (text: String, markup: TGInlineKeyboardMarkup)
        if let card = try await warehouseCard(for: item, context: context) {
            screen = card
        } else {
            screen = try await warehouseList(type: item.type, context: context)
        }
        await editScreen(message, text: screen.text, replyMarkup: screen.markup, bot: context.bot)
        if let statusLine {
            await Controllers.estateController.postStatusBanner(statusLine, context: context)
        }
    }

    /// `estate:wh:put1|putall|take1|takeall:<itemId>` — the card's moves. «1»
    /// moves one; «Усі» moves the whole side, or as much as the other side
    /// takes: the writer's own refusal names the room left (`depositN` /
    /// `withdrawN` → `.warehouseFull(free)` / `.inventoryFull(free)`), and that
    /// much moves — the same arithmetic as the writer, never a second copy of
    /// it — with the banner naming what stayed. No room at all is a modal, as
    /// a full store always was.
    static func handleWarehouseCardMove(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let lingo = context.lingo, locale = context.session.locale
        let isPut = data.hasPrefix("estate:wh:put")
        let isAll = data.hasPrefix("estate:wh:putall:") || data.hasPrefix("estate:wh:takeall:")
        let prefix = isPut ? (isAll ? "estate:wh:putall:" : "estate:wh:put1:")
                           : (isAll ? "estate:wh:takeall:" : "estate:wh:take1:")
        let itemId = String(data.dropFirst(prefix.count))
        func refuse(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        guard let item = ItemCatalog.find(itemId), item.type != .gear, let userId = context.session.id else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }
        let itemName = lingo.localize(item.nameKey, locale: locale)

        do {
            var banner: String?
            if !isAll {
                if isPut {
                    switch try await WarehouseService.deposit(itemId: itemId, for: context.session, on: context.db) {
                    case .success:
                        banner = "✅ " + lingo.localize("estate.warehouse.deposited", locale: locale, interpolations: ["item": itemName])
                    case .warehouseFull:
                        await refuse(lingo.localize("estate.warehouse.full", locale: locale)); return true
                    case .notTransferable:
                        await refuse(lingo.localize("estate.warehouse.not_transferable", locale: locale)); return true
                    case .nothingToDeposit:
                        break
                    }
                } else {
                    switch try await WarehouseService.withdraw(itemId: itemId, for: context.session, on: context.db) {
                    case .success:
                        banner = "✅ " + lingo.localize("estate.warehouse.withdrawn", locale: locale, interpolations: ["item": itemName])
                    case .inventoryFull:
                        await refuse(lingo.localize("inventory.full", locale: locale)); return true
                    case .nothingToWithdraw:
                        break
                    }
                }
            } else if isPut {
                let held = try await InventoryEntry.totalQuantity(of: itemId, for: userId, on: context.db)
                var moved = 0
                if held > 0 {
                    switch try await WarehouseService.depositN(itemId: itemId, quantity: held, for: context.session, on: context.db) {
                    case .success:
                        moved = held
                    case .warehouseFull(let free) where free > 0:
                        if case .success = try await WarehouseService.depositN(itemId: itemId, quantity: free,
                                                                               for: context.session, on: context.db) {
                            moved = free
                        }
                    case .warehouseFull:
                        await refuse(lingo.localize("estate.warehouse.full", locale: locale)); return true
                    case .notTransferable:
                        await refuse(lingo.localize("estate.warehouse.not_transferable", locale: locale)); return true
                    case .notEnoughInBag:
                        break
                    }
                }
                if moved == held, moved > 0 {
                    banner = "✅ " + lingo.localize("estate.warehouse.deposit_n.success", locale: locale,
                                                   interpolations: ["item": itemName, "n": "\(moved)"]) + " ⬆️"
                } else if moved > 0 {
                    let used = try await WarehouseService.slotsUsed(for: context.session, on: context.db)
                    banner = "📦 " + lingo.localize("estate.warehouse.card.put_partial", locale: locale, interpolations: [
                        "item": itemName, "n": "\(moved)", "left": "\(held - moved)",
                        "used": "\(used)", "cap": "\(WarehouseService.capForLevel(context.session.estateLevel))"
                    ])
                }
            } else {
                let held = try await WarehouseEntry.totalQuantity(of: itemId, for: userId, on: context.db)
                var moved = 0
                if held > 0 {
                    switch try await WarehouseService.withdrawN(itemId: itemId, quantity: held, for: context.session, on: context.db) {
                    case .success:
                        moved = held
                    case .inventoryFull(let free) where free > 0:
                        if case .success = try await WarehouseService.withdrawN(itemId: itemId, quantity: free,
                                                                                for: context.session, on: context.db) {
                            moved = free
                        }
                    case .inventoryFull:
                        await refuse(lingo.localize("inventory.full", locale: locale)); return true
                    case .notEnoughInWarehouse:
                        break
                    }
                }
                if moved == held, moved > 0 {
                    banner = "✅ " + lingo.localize("estate.warehouse.withdraw_n.success", locale: locale,
                                                   interpolations: ["item": itemName, "n": "\(moved)"]) + " ⬇️"
                } else if moved > 0 {
                    let used = try await InventoryEntry.slotsUsed(for: context.session, on: context.db)
                    banner = "🎒 " + lingo.localize("estate.warehouse.card.take_partial", locale: locale, interpolations: [
                        "item": itemName, "n": "\(moved)", "left": "\(held - moved)",
                        "used": "\(used)", "cap": "\(InventoryEntry.slotCap(for: context.session))"
                    ])
                }
            }
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await redrawWarehouseItem(item, message: message, context: context, statusLine: banner)
            return true
        } catch {
            // A refusal is the tap's modal, so the tap is answered late — and a
            // throw before it must not leave the button spinning.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
    }

    /// `estate:wh:typeput|typetake:<itemId>` — the card's «⬆️ ✏️» / «⬇️ ✏️»:
    /// the quantity question at once, its direction the row's (the owner's
    /// pick 2026-11-01: no «Куди?»). The prompt is a message of its own, as the
    /// «✏️ N» flow's always was, and the typed number lands in the same
    /// `handleWarehouseTransferNText`, which redraws the card.
    static func handleWarehouseTypedEntry(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let isPut = data.hasPrefix("estate:wh:typeput:")
        let itemId = String(data.dropFirst((isPut ? "estate:wh:typeput:" : "estate:wh:typetake:").count))
        guard ItemCatalog.find(itemId) != nil else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }
        let cancelLabel = "❌ " + context.lingo.localize("estate.warehouse.withdraw_n.cancel_button", locale: locale)
        // The silent ack comes last, so a throw on the way is answered here.
        do {
            let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
                chatId: .chat(message.chat.id),
                text: widenedForButtons(try await warehousePrompt(isPut: isPut, context: context), .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[
                    TGInlineKeyboardButton(text: cancelLabel, callbackData: "estate:wh:cancelN")
                ]]))),
                parseMode: .html,
                replyMarkup: .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[
                    TGInlineKeyboardButton(text: cancelLabel, callbackData: "estate:wh:cancelN")
                ]]))
            ))
            await closeOpenQuestions(context: context)
            await EphemeralChatState.shared.setPendingWarehouseTransfer(
                telegramId: context.session.telegramId,
                itemId: itemId,
                promptMessageId: sent.messageId,
                warehouseMessageId: message.messageId,
                warehouseIsPhoto: message.getMessage()?.photo != nil,
                direction: isPut ? .put : .take
            )
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        return true
    }

    /// The warehouse's quantity question, phrased once for both ways in — the
    /// card's «⬇️ ✏️» / «⬆️ ✏️» and the older «✏️ N» → «Куди?». Taking says how
    /// much room the bag has, «(вільно 30)» (2026-11-04, the players' ask), read
    /// by the same `InventoryEntry.freeSlots` as the refusal «Не вміститься, у
    /// сумці місця на N»; putting away is unchanged (the owner: «Не чіпати»).
    private static func warehousePrompt(isPut: Bool, context: Context) async throws -> String {
        let locale = context.session.locale
        guard !isPut else {
            return context.lingo.localize("estate.warehouse.deposit_n.prompt", locale: locale)
        }
        let free = try await InventoryEntry.freeSlots(for: context.session, on: context.db)
        return context.lingo.localize("estate.warehouse.withdraw_n.prompt", locale: locale, interpolations: [
            "free": context.lingo.localize("inventory.free", locale: locale, interpolations: ["free": "\(free)"])
        ])
    }

    /// `estate:wh:wear:<rowId>` — «🛡 Одягнути» on a gear card in the
    /// warehouse. A copy in the bag goes on as it does from the bag (what it
    /// replaces goes into the bag); a copy in the warehouse TRADES PLACES with
    /// what it replaces (`WarehouseService.wear`, the owner's pick: the piece
    /// taken off lies down on the warehouse in its stead). Either way the
    /// gear list is the answer — the piece now worn leaves it, the one taken
    /// off appears in it.
    static func handleWarehouseWear(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        let locale = context.session.locale
        guard let rowId = UUID(uuidString: String(data.dropFirst("estate:wh:wear:".count))),
              let userId = context.session.id else { return true }
        var worn: (itemId: String, tier: Int)?
        if let row = try await InventoryEntry.query(on: context.db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$id, .equal, rowId)
            .first() {
            if row.equippedSlot == nil, ItemCatalog.find(row.itemId)?.slot != nil {
                try await EquipmentService.equip(row, for: context.session, on: context.db)
                worn = (row.itemId, row.tier)
            }
        } else if let row = try await WarehouseEntry.query(on: context.db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$id, .equal, rowId)
            .first() {
            let tier = row.tier
            let itemId = row.itemId
            if case .worn = try await WarehouseService.wear(warehouseRowId: rowId, for: context.session, on: context.db) {
                worn = (itemId, tier)
            }
        }
        try await redrawWarehouseGear(message: message, context: context)
        if let worn, let item = ItemCatalog.find(worn.itemId) {
            let name = context.lingo.localize(ItemDisplay.nameKey(for: item, tier: worn.tier), locale: locale)
            await Controllers.estateController.postStatusBanner(
                "✅ " + context.lingo.localize("equip.success", locale: locale, interpolations: ["item": name]),
                context: context)
        }
        return true
    }

    /// Redraws the warehouse's gear list in place — the answer to a gear button
    /// whose row is gone, the screen that knows where every piece is now.
    fileprivate static func redrawWarehouseGear(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        let invEntries = try await InventoryEntry.list(for: context.session, on: context.db)
        let whEntries = try await WarehouseEntry.list(for: context.session, on: context.db)
        let body = ctrl.renderWarehouseCategory(type: .gear, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        let inline = ctrl.warehouseCategoryKeyboard(type: .gear, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        await editScreen(message, text: body, replyMarkup: inline, bot: context.bot)
    }

    /// Perform one deposit/withdraw and refresh the current category drill-down
    /// in place. Callback data is `estate:wh:deposit:<target>` or
    /// `estate:wh:withdraw:<target>`, where the target is a gear ROW's id
    /// (2026-09-27) or, for stackables and buttons left in chat from before,
    /// an item id.
    static func handleWarehouseTransfer(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let isDeposit = data.hasPrefix("estate:wh:deposit:")
        let prefix = isDeposit ? "estate:wh:deposit:" : "estate:wh:withdraw:"
        let target = String(data.dropFirst(prefix.count))

        // A row id names its item through the row. A row that is gone — moved
        // or taken apart since this screen was drawn — redraws the gear list,
        // the screen that knows where every piece is now.
        let rowId = UUID(uuidString: target)
        var itemId = target
        if let rowId {
            guard let userId = context.session.id else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                return true
            }
            let resolved: String?
            if isDeposit {
                resolved = try await InventoryEntry.query(on: context.db)
                    .filter(\.$user.$id, .equal, userId)
                    .filter(\.$id, .equal, rowId)
                    .first()?.itemId
            } else {
                resolved = try await WarehouseEntry.query(on: context.db)
                    .filter(\.$user.$id, .equal, userId)
                    .filter(\.$id, .equal, rowId)
                    .first()?.itemId
            }
            guard let resolved else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await redrawWarehouseGear(message: message, context: context)
                return true
            }
            itemId = resolved
        }

        guard let item = ItemCatalog.find(itemId) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }

        let itemName = context.lingo.localize(item.nameKey, locale: locale)
        // Classify the outcome: successes get an inline status line in the
        // refreshed view; failures (nothing to move, backpack full) get a
        // modal alert via showAlert: true so the player can't miss the
        // reason their tap did nothing.
        let toastKey: String
        let isSuccess: Bool
        if isDeposit {
            let result = try await WarehouseService.deposit(itemId: itemId, entryId: rowId, for: context.session, on: context.db)
            switch result {
            case .success:           toastKey = "estate.warehouse.deposited";          isSuccess = true
            case .nothingToDeposit:  toastKey = "estate.warehouse.nothing_to_deposit";  isSuccess = false
            case .notTransferable:   toastKey = "estate.warehouse.not_transferable";    isSuccess = false
            case .warehouseFull:     toastKey = "estate.warehouse.full";                isSuccess = false
            }
        } else {
            let result = try await WarehouseService.withdraw(itemId: itemId, entryId: rowId, for: context.session, on: context.db)
            switch result {
            case .success:           toastKey = "estate.warehouse.withdrawn";           isSuccess = true
            case .nothingToWithdraw: toastKey = "estate.warehouse.nothing_to_withdraw"; isSuccess = false
            case .inventoryFull:     toastKey = "inventory.full";                       isSuccess = false
            }
        }
        let toast = context.lingo.localize(toastKey, locale: locale, interpolations: ["item": itemName])

        if isSuccess {
            // Silent ack — the inline status line carries the message instead.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        } else {
            // Modal alert for warnings — player taps OK to dismiss.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
        }

        // Refresh the currently-open category in place; on success the status
        // line is published as a separate banner below the inline keyboard.
        // Failure path leaves the body unchanged — the modal alert already
        // explains why, and the body content didn't move.
        let ctrl = Controllers.estateController
        let invEntries = try await InventoryEntry.list(for: context.session, on: context.db)
        let whEntries = try await WarehouseEntry.list(for: context.session, on: context.db)
        let body = ctrl.renderWarehouseCategory(type: item.type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        let text = body
        let inline = ctrl.warehouseCategoryKeyboard(type: item.type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)

        await editScreen(message, text: text, replyMarkup: inline, bot: context.bot)
        if isSuccess {
            await ctrl.postStatusBanner("✅ \(toast)", context: context)
        }
        return true
    }

    /// `estate:wh:depositall:<type>` — bulk-deposit every unequipped row of the
    /// given category from the bag to the warehouse. On success refreshes the
    /// category view with an inline banner showing how many units moved; if
    /// nothing was movable (empty bag for that type, or only equipped gear),
    /// surfaces a modal alert and leaves the screen unchanged.
    static func handleWarehouseDepositAll(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let typeRaw = String(data.dropFirst("estate:wh:depositall:".count))
        guard let type = ItemType(rawValue: typeRaw) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }

        let result = try await WarehouseService.depositAll(category: type, for: context.session, on: context.db)
        // Numbers for whichever line runs — the counts are the whole point of
        // the full-warehouse ones, and unused keys ignore them.
        let counts = ["count": "\(result.moved)", "used": "\(result.used)", "cap": "\(result.cap)"]

        if result.moved == 0 {
            // Nothing moved says nothing about WHY on its own. A full warehouse
            // and an empty bag both land here, and telling a player holding a
            // full bag that it is empty is how a working cap reads as a bug.
            // Cap first when several are true: the room is the one thing the
            // player can act on, unlike a sword that was never going in.
            let key: String
            if result.cappedOut {
                key = "estate.warehouse.deposit_all.full"
            } else if result.skippedUntransferable {
                key = "estate.warehouse.not_transferable"
            } else {
                key = "estate.warehouse.deposit_all.nothing"
            }
            let body = context.lingo.localize(key, locale: locale, interpolations: counts)
            // 📦 prepended in Swift — Lingo drops every `%{}` that follows a
            // multi-UTF-16 character in the template, and this one has two.
            let toast = result.cappedOut ? "📦 \(body)" : body
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }

        // Silent ack — the inline status line carries the success message.
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))

        // A partial move is its own outcome: some went in, the rest is still in
        // the bag, and only the banner can say which.
        let banner = result.cappedOut
            ? "📦 " + context.lingo.localize("estate.warehouse.deposit_all.partial", count: result.moved, locale: locale,
                                            interpolations: counts)
            : "✅ " + context.lingo.localize("estate.warehouse.deposit_all.success", count: result.moved, locale: locale,
                                            interpolations: counts)

        let ctrl = Controllers.estateController
        let invEntries = try await InventoryEntry.list(for: context.session, on: context.db)
        let whEntries = try await WarehouseEntry.list(for: context.session, on: context.db)
        let body = ctrl.renderWarehouseCategory(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        let inline = ctrl.warehouseCategoryKeyboard(type: type, invEntries: invEntries, whEntries: whEntries, lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
        await ctrl.postStatusBanner(banner, context: context)
        return true
    }

    /// `estate:wh:transferN:<itemId>` — entry point for the custom-quantity
    /// transfer flow. Sends a NEW message below the warehouse with a
    /// direction picker (`[⬆️ To warehouse] [⬇️ To bag] [❌ Cancel]`) and
    /// records the pending state with `direction == nil`. The direction
    /// callbacks (`transferPut:` / `transferTake:`) bump the direction and
    /// edit the prompt into a quantity question; the player's next text
    /// message is then consumed by `unmatched` → `handleWarehouseTransferNText`.
    /// Warehouse screen is left untouched so the player can still see the
    /// counters while choosing.
    static func handleWarehouseTransferNEntry(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let itemId = String(data.dropFirst("estate:wh:transferN:".count))
        guard ItemCatalog.find(itemId) != nil else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }

        let prompt = context.lingo.localize("estate.warehouse.transfer_n.where_prompt", locale: locale)
        let inline = transferDirectionKeyboard(itemId: itemId, lingo: context.lingo, locale: locale)

        let sent = try await context.bot.sendMessage(params: TGSendMessageParams(
            chatId: .chat(message.chat.id),
            text: widenedForButtons(prompt, .inlineKeyboardMarkup(inline)),
            parseMode: .html,
            replyMarkup: .inlineKeyboardMarkup(inline)
        ))

        await closeOpenQuestions(context: context)
        await EphemeralChatState.shared.setPendingWarehouseTransfer(
            telegramId: context.session.telegramId,
            itemId: itemId,
            promptMessageId: sent.messageId,
            warehouseMessageId: message.messageId,
            warehouseIsPhoto: message.getMessage()?.photo != nil,
            direction: nil
        )

        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        return true
    }

    /// The direction picker's buttons: `[⬆️ To warehouse] [⬇️ To bag]` over
    /// `[❌ Cancel]`. One builder because the picker is drawn twice — when
    /// [✏️ N] opens it, and when typed text makes it repeat itself.
    private static func transferDirectionKeyboard(itemId: String, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        let dirPutLabel = lingo.localize("estate.warehouse.transfer_n.dir_put", locale: locale)
        let dirTakeLabel = lingo.localize("estate.warehouse.transfer_n.dir_take", locale: locale)
        let cancelLabel = "❌ " + lingo.localize("estate.warehouse.withdraw_n.cancel_button", locale: locale)
        return TGInlineKeyboardMarkup(inlineKeyboard: [
            [
                TGInlineKeyboardButton(text: dirPutLabel, callbackData: "estate:wh:transferPut:\(itemId)"),
                TGInlineKeyboardButton(text: dirTakeLabel, callbackData: "estate:wh:transferTake:\(itemId)")
            ],
            [TGInlineKeyboardButton(text: cancelLabel, callbackData: "estate:wh:cancelN")]
        ])
    }

    /// Text typed while the direction picker is still open. No question the
    /// text could answer has been asked yet, so the picker repeats itself in
    /// place with a hint under it; the pending entry, its buttons and the
    /// warehouse screen all stay as they were. The same shape as a bad number
    /// on the quantity step, which edits that prompt the same way.
    static func remindWarehouseTransferDirection(
        pending: EphemeralChatState.PendingWarehouseTransfer,
        context: Context
    ) async {
        let lingo = context.lingo
        let locale = context.session.locale
        let prompt = lingo.localize("estate.warehouse.transfer_n.where_prompt", locale: locale)
        let hint = lingo.localize("estate.warehouse.transfer_n.pick_direction", locale: locale)
        await editScreen(
            chatId: .chat(context.session.telegramId),
            messageId: pending.promptMessageId,
            isPhoto: false,
            text: "\(prompt)\n\n❌ \(hint)",
            replyMarkup: transferDirectionKeyboard(itemId: pending.itemId, lingo: lingo, locale: locale),
            bot: context.bot
        )
    }

    /// `estate:wh:transferPut:<itemId>` / `estate:wh:transferTake:<itemId>` —
    /// player picked a direction on the open prompt. Updates the pending
    /// entry's direction, then edits the prompt into the matching quantity
    /// question with just `[❌ Cancel]` left on the keyboard — unless the side
    /// the units come from holds exactly one, which moves at once. A stale tap
    /// (no pending entry) silently acks.
    static func handleWarehouseTransferDirection(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let telegramId = context.session.telegramId

        let direction: EphemeralChatState.PendingWarehouseTransfer.Direction =
            data.hasPrefix("estate:wh:transferPut:") ? .put : .take

        // Guard against a stale tap on a cancelled prompt — the pending entry
        // may already be gone if the player double-cancelled or the state
        // was cleared by some other flow.
        guard let pending = await EphemeralChatState.shared.peekPendingWarehouseTransfer(telegramId: telegramId) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }

        await EphemeralChatState.shared.setPendingWarehouseTransferDirection(
            telegramId: telegramId,
            direction: direction
        )

        // ONE unit on the side it would come from: the only answer the quantity
        // question could get is 1, so that unit moves at once (2026-10-11 — a
        // players' proposal, the owner's variant A).
        let userId = context.session.id ?? UUID()
        let source = direction == .put
            ? try await InventoryEntry.totalQuantity(of: pending.itemId, for: userId, on: context.db)
            : try await WarehouseEntry.totalQuantity(of: pending.itemId, for: userId, on: context.db)
        if source == 1, let item = ItemCatalog.find(pending.itemId) {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await finishWarehouseTransferN(pending: pending, direction: direction, item: item, quantity: 1, context: context)
            return true
        }

        let promptText: String
        do {
            promptText = try await warehousePrompt(isPut: direction == .put, context: context)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        let cancelLabel = "❌ " + context.lingo.localize("estate.warehouse.withdraw_n.cancel_button", locale: locale)
        let inline = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: cancelLabel, callbackData: "estate:wh:cancelN")
        ]])

        await editScreen(
            chatId: .chat(message.chat.id),
            messageId: pending.promptMessageId,
            isPhoto: false,
            text: promptText,
            replyMarkup: inline,
            bot: context.bot
        )
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        return true
    }

    /// `estate:wh:cancelN` — works in either stage (direction picker or
    /// quantity input). Takes the tapped question away (`cancelQuestion`) and
    /// acks with a "Cancelled" toast. Warehouse view stays as-is since it
    /// was never touched by this flow.
    static func handleWarehouseTransferNCancel(
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        await cancelQuestion(messageId: message.messageId, context: context)

        let toast = context.lingo.localize("estate.warehouse.withdraw_n.cancelled", locale: context.session.locale)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
            callbackQueryId: query.id, text: toast
        ))
        return true
    }

    /// Consume the player's text reply to a pending transfer prompt. Caller
    /// (the `unmatched` override) guarantees `pending.direction != nil` —
    /// the direction-picker stage ignores typed text. Three branches:
    ///
    ///   • not a positive integer — edit the prompt in place with an error,
    ///     keep pending so the next message tries again.
    ///   • bag/warehouse rejects the number — delete the prompt, refresh the
    ///     warehouse screen, post a standalone `❌ …` banner explaining the
    ///     limit, clear pending so a fresh tap is needed.
    ///   • success — delete the prompt, refresh the warehouse screen, post a
    ///     standalone `✅ …` banner showing what moved, clear pending.
    static func handleWarehouseTransferNText(
        pending: EphemeralChatState.PendingWarehouseTransfer,
        context: Context
    ) async throws {
        guard let message = context.update.message,
              let rawText = message.text,
              let direction = pending.direction else { return }
        let locale = context.session.locale
        let telegramId = context.session.telegramId
        let chatId = TGChatId.chat(telegramId)

        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = Int(trimmed), parsed > 0 else {
            // Bad input — edit the prompt to nudge the player. Pending stays
            // so the next message they send is interpreted the same way.
            let errorText = context.lingo.localize("estate.warehouse.withdraw_n.invalid", locale: locale)
            let cancelLabel = "❌ " + context.lingo.localize("estate.warehouse.withdraw_n.cancel_button", locale: locale)
            let inline = TGInlineKeyboardMarkup(inlineKeyboard: [[
                TGInlineKeyboardButton(text: cancelLabel, callbackData: "estate:wh:cancelN")
            ]])
            await editScreen(
                chatId: chatId,
                messageId: pending.promptMessageId,
                isPhoto: false,
                text: errorText,
                replyMarkup: inline,
                bot: context.bot
            )
            return
        }

        guard let item = ItemCatalog.find(pending.itemId) else {
            // Stale itemId (catalog change between prompt and reply). Clean up.
            _ = await EphemeralChatState.shared.takePendingWarehouseTransfer(telegramId: telegramId)
            let deleteParams = TGDeleteMessageParams(chatId: chatId, messageId: pending.promptMessageId)
            _ = try? await context.bot.deleteMessage(params: deleteParams)
            return
        }

        try await finishWarehouseTransferN(pending: pending, direction: direction, item: item, quantity: parsed, context: context)
    }

    /// Move `quantity` units in `direction`, then close the custom-quantity flow:
    /// clear the pending entry, drop the prompt, refresh the warehouse screen
    /// and post the outcome — the typed number's path and the lone unit's alike.
    private static func finishWarehouseTransferN(
        pending: EphemeralChatState.PendingWarehouseTransfer,
        direction: EphemeralChatState.PendingWarehouseTransfer.Direction,
        item: Item,
        quantity parsed: Int,
        context: Context
    ) async throws {
        let locale = context.session.locale
        let telegramId = context.session.telegramId
        let chatId = TGChatId.chat(telegramId)
        let itemName = context.lingo.localize(item.nameKey, locale: locale)
        if direction == .load || direction == .unload {
            try await finishWagonTransferN(pending: pending, loading: direction == .load, item: item,
                                           quantity: parsed, context: context)
            return
        }
        let banner: String
        switch direction {
        case .load, .unload:
            return
        case .take:
            let result = try await WarehouseService.withdrawN(
                itemId: pending.itemId,
                quantity: parsed,
                for: context.session,
                on: context.db
            )
            switch result {
            case .success:
                banner = "✅ " + context.lingo.localize("estate.warehouse.withdraw_n.success", locale: locale, interpolations: [
                    "item": itemName,
                    "n": "\(parsed)"
                ]) + " ⬇️"
            case .notEnoughInWarehouse(let available):
                banner = "❌ " + context.lingo.localize("estate.warehouse.withdraw_n.not_enough", locale: locale, interpolations: [
                    "have": "\(available)"
                ])
            case .inventoryFull(let free):
                banner = "❌ " + context.lingo.localize("estate.warehouse.withdraw_n.bag_full", locale: locale, interpolations: [
                    "free": "\(free)"
                ])
            }
        case .put:
            let result = try await WarehouseService.depositN(
                itemId: pending.itemId,
                quantity: parsed,
                for: context.session,
                on: context.db
            )
            switch result {
            case .success:
                banner = "✅ " + context.lingo.localize("estate.warehouse.deposit_n.success", locale: locale, interpolations: [
                    "item": itemName,
                    "n": "\(parsed)"
                ]) + " ⬆️"
            case .notEnoughInBag(let available):
                banner = "❌ " + context.lingo.localize("estate.warehouse.deposit_n.not_enough", locale: locale, interpolations: [
                    "have": "\(available)"
                ])
            case .warehouseFull(let free):
                banner = "❌ " + context.lingo.localize("estate.warehouse.deposit_n.warehouse_full", locale: locale, interpolations: [
                    "free": "\(free)"
                ])
            case .notTransferable:
                banner = "❌ " + context.lingo.localize("estate.warehouse.not_transferable", locale: locale)
            }
        }

        // Either outcome (success or insufficiency) clears the pending entry
        // and drops the prompt — the player gets a fresh tap if they want to
        // retry with a different number / direction.
        _ = await EphemeralChatState.shared.takePendingWarehouseTransfer(telegramId: telegramId)
        let deleteParams = TGDeleteMessageParams(chatId: chatId, messageId: pending.promptMessageId)
        _ = try? await context.bot.deleteMessage(params: deleteParams)

        // Refresh the warehouse screen in place — the item's card since
        // 2026-11-01, or its list once neither side holds any (a «✏️ N» from
        // an old list lands on the card too) — and emit the outcome as a
        // standalone banner under the inline keyboard so it can't be missed.
        let ctrl = Controllers.estateController
        let screen: (text: String, markup: TGInlineKeyboardMarkup)
        if let card = try await warehouseCard(for: item, context: context) {
            screen = card
        } else {
            screen = try await warehouseList(type: item.type, context: context)
        }

        // The estate root is artwork, so this refresh was an `editMessageText`
        // against a caption for as long as it has existed: the warehouse list
        // simply did not change after a withdraw-N, and the `try?` said nothing.
        await editScreen(
            chatId: chatId,
            messageId: pending.warehouseMessageId,
            isPhoto: pending.warehouseIsPhoto,
            text: screen.text,
            replyMarkup: screen.markup,
            bot: context.bot
        )
        await ctrl.postStatusBanner(banner, context: context)
    }

    // MARK: - Plot drill-down handlers (Phase 5.1)

    /// `estate:plot:claim:<slot>` — opens the plot-type picker for the given
    /// empty slot. Refuses if the slot is out of allowance or already taken.
    static func handlePlotClaimPicker(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let slot = Int(String(data.dropFirst("estate:plot:claim:".count))) ?? -1
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        let allowance = PlotService.slotsForLevel(context.session.estateLevel)
        guard slot >= 0, slot < allowance else {
            let toast = context.lingo.localize("estate.plot.alert.slot_out_of_range", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        // The hazel's slot (2026-11-01) is never built on — the list plants it
        // whenever it is empty, so only a stale button can ask.
        if try await Plot.find(slot: slot, for: context.session, on: context.db) != nil
            || PlotService.isReserved(slot: slot) {
            let toast = context.lingo.localize("estate.plot.alert.slot_taken", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        let estateLevel = context.session.estateLevel
        let body = ctrl.renderPlotPicker(slot: slot, estateLevel: estateLevel, lingo: context.lingo, locale: locale)
        // Each type's cost for the player's next plot, what its build card prints.
        let plotNumber = try await PlotService.nextPlotNumber(for: context.session, on: context.db)
        let held = try await ReadyChecks.held(for: context.session, on: context.db)
        let ready = Set(PlotCatalog.buildableTypes.filter { type in
            ReadyMark.covers(PlotCatalog.buildCost(for: type, plotNumber: plotNumber).map { ($0.itemId, $0.quantity) }, held: held)
        })
        let inline = ctrl.plotPickerKeyboard(slot: slot, estateLevel: estateLevel, ready: ready, lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
        return true
    }

    /// Parse `<slot>:<typeRaw>` off a plot callback and run the three checks
    /// both halves of the build flow need: the slot is inside the allowance, it
    /// is still empty, and the type is unlocked. Answers the query with the
    /// matching alert and returns nil when one fails, so the caller only writes
    /// the good case.
    ///
    /// Both halves run it. The question could skip it — the picker never draws
    /// a button for a taken slot or a locked type — but a stale callback from
    /// chat history can carry anything, and a guard that only one of two paths
    /// performs is the one that gets forgotten.
    private static func plotChoice(prefix: String, data: String, query: TGCallbackQuery,
                                   context: Context) async throws -> (slot: Int, type: PlotType)? {
        let locale = context.session.locale
        let parts = data.dropFirst(prefix.count).split(separator: ":")
        guard parts.count == 2, let slot = Int(parts[0]), let type = PlotType(rawValue: String(parts[1])) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return nil
        }
        func refuse(_ key: String, _ interpolations: [String: String] = [:], lead: String = "") async {
            let text = lead + context.lingo.localize(key, locale: locale, interpolations: interpolations)
            _ = try? await context.bot.answerCallbackQuery(
                params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: text, showAlert: true))
        }
        // A granted type (the hazel, 2026-11-01) is never built and no screen
        // offers it: only a forged or stale callback asks, and it gets a bare
        // answer rather than a reason.
        guard !PlotCatalog.isGranted(type) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return nil
        }
        guard slot >= 0, slot < PlotService.slotsForLevel(context.session.estateLevel) else {
            await refuse("estate.plot.alert.slot_out_of_range")
            return nil
        }
        // The hazel's slot reads as taken: it is, once the list has drawn.
        if try await Plot.find(slot: slot, for: context.session, on: context.db) != nil
            || PlotService.isReserved(slot: slot) {
            await refuse("estate.plot.alert.slot_taken")
            return nil
        }
        return (slot, type)
    }

    /// `estate:plot:type:<slot>:<typeRaw>` — the player picked a type. This
    /// does NOT build: it draws the card and asks, because a built slot can
    /// never be rebuilt. `estate:plot:build:` is the only thing that writes.
    static func handlePlotTypeChosen(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        guard let (slot, type) = try await plotChoice(prefix: "estate:plot:type:", data: data, query: query, context: context) else {
            return true
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showPlotBuildConfirm(slot: slot, type: type, message: message, context: context)
        return true
    }

    /// Draws the build card with the price of the player's next plot and what
    /// they hold of it, read where `PlotService.claim` reads both.
    private static func showPlotBuildConfirm(slot: Int, type: PlotType, message: TGMaybeInaccessibleMessage,
                                             context: Context) async throws {
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        // The price and the yes's stamp from one reading of N.
        let number = try await PlotService.nextPlotNumber(for: context.session, on: context.db)
        let inputs = PlotCatalog.buildCost(for: type, plotNumber: number)
        let stock = try await CraftingService.stock(for: context.session, on: context.db)
        let body = ctrl.renderPlotBuildConfirm(slot: slot, type: type, inputs: inputs, stock: stock,
                                               lingo: context.lingo, locale: locale)
        let key = try await PlotService.noteKey(for: type, user: context.session, on: context.db)
        let pinned = try await RecipeNoteService.isPinned(key, for: context.session, on: context.db)
        let inline = ctrl.plotBuildConfirmKeyboard(slot: slot, type: type, number: number, pinned: pinned,
                                                   lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
    }

    /// `estate:plot:pin:<slot>:<typeRaw>` — the build card's «📌» (2026-11-01).
    /// The note is the TYPE and how many of it the estate will hold
    /// (`PlotService.noteKey`), never the slot; the slot rides in the callback
    /// only to redraw the same card. A card whose slot is no longer free (a
    /// stale one in chat) is refused with the build's own words and pins
    /// nothing; a full journal answers with its modal and leaves the card as
    /// it is. Every path answers its tap.
    static func handlePlotPin(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                              context: Context) async throws -> Bool {
        guard let (slot, type) = try await plotChoice(prefix: "estate:plot:pin:", data: data, query: query, context: context) else {
            return true
        }
        let key: RecipeNote.Key
        do {
            key = try await PlotService.noteKey(for: type, user: context.session, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        guard try await RecipeNoteDisplay.toggle(key, query: query, context: context) else { return true }
        try await showPlotBuildConfirm(slot: slot, type: type, message: message, context: context)
        return true
    }

    /// `estate:plot:build:<slot>:<typeRaw>` — the second tap, and the only path
    /// that writes a `Plot`. Claims and pays for the slot (or names what is
    /// short, over a redrawn card), then refreshes the plot list with
    /// an inline `✅` status line. Every guard runs again here: the two taps can
    /// be minutes apart, and `claim` cannot be undone.
    ///
    /// `estate:plot:build:<slot>:<typeRaw>:<n>` since 2026-12-06: `<n>` is the
    /// plot number the card priced. Another N now — a card from the game before
    /// a wipe, or one drawn before another plot was built — and the bare form
    /// older cards carry only redraw the card, which asks at today's price.
    static func handlePlotBuildConfirmed(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let tail = data.dropFirst("estate:plot:build:".count).split(separator: ":")
        let seenNumber = tail.count == 3 ? Int(tail[2]) : nil
        let choice = "estate:plot:build:" + tail.prefix(2).joined(separator: ":")
        guard let (slot, type) = try await plotChoice(prefix: "estate:plot:build:", data: choice, query: query, context: context) else {
            return true
        }
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        // The answer depends on the result (a modal or nothing), so a throw
        // ahead of it is answered here before it goes on, or the button spins.
        let result: PlotService.ClaimResult
        do {
            let number = try await PlotService.nextPlotNumber(for: context.session, on: context.db)
            guard seenNumber == number else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await showPlotBuildConfirm(slot: slot, type: type, message: message, context: context)
                return true
            }
            result = try await PlotService.claim(slot: slot, type: type, for: context.session, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        switch result {
        case .slotOutOfRange:
            let toast = context.lingo.localize("estate.plot.alert.slot_out_of_range", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        case .slotTaken, .slotReserved:
            let toast = context.lingo.localize("estate.plot.alert.slot_taken", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        case .typeNotBuildable:
            // `plotChoice` refused it already; this answers a race nobody can run.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        case .missingMaterials(let shortages):
            let toast = RequirementLine.shortageModal(shortages, lingo: context.lingo, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            // The card under the modal may be older than the stock: redraw it,
            // so its ✅ / ❌ agree with what the modal just said.
            try await showPlotBuildConfirm(slot: slot, type: type, message: message, context: context)
            return true
        case .success:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let typeName = context.lingo.localize(PlotCatalog.nameKey(for: type), locale: locale)
            let icon = PlotCatalog.icon(for: type)
            // Agrees with the PLOT's noun, as the ready notification does — «Шахта
            // закладена» but «Курник закладений» (2026-10-31; it said «закладена»
            // for every type, wrong for the coop alone).
            let plotGender = context.lingo.localize(PlotCatalog.genderKey(for: type), locale: locale)
            let statusLine = "✅ " + context.lingo.localize("estate.plot.alert.claimed", agreeingWith: plotGender,
                                                             locale: locale, interpolations: [
                "icon": icon,
                "type": typeName,
                "slot": "\(slot + 1)"
            ])
            let plots = try await PlotService.estatePlots(for: context.session, on: context.db)
            let body = ctrl.renderPlotList(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
            let inline = ctrl.plotListKeyboard(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
            try await editEstateMessage(message: message, text: body, inline: inline, art: "estate:plot", context: context)
            await ctrl.postStatusBanner(statusLine, context: context)
            return true
        }
    }

    /// Comma-joined "+N <icon> <name>" string for the (primary, optional
     /// bonus) pair the player is about to take. Shared between the picker
     /// preview line and the post-harvest banner so both render identically.
    private static func formatYields(_ yields: [PlotService.HarvestYield], lingo: Lingo, locale: String) -> String {
        yields.filter { $0.amount > 0 }.map { y in
            let item = ItemCatalog.find(y.itemId)
            let icon = item?.icon ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? y.itemId
            return "+\(y.amount) \(icon) \(name)"
        }.joined(separator: ", ")
    }

    /// `estate:plot:harvest:<slot>` — opens the destination picker. Yield
    /// stays on the plot until the player picks Bag or Warehouse; tapping
    /// Cancel re-renders the plot list unchanged. Empty plots short-circuit
    /// with the existing "nothing produced yet" modal toast.
    static func handlePlotHarvest(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let slot = Int(String(data.dropFirst("estate:plot:harvest:".count))) ?? -1
        let locale = context.session.locale
        guard let plot = try await Plot.find(slot: slot, for: context.session, on: context.db) else {
            let toast = context.lingo.localize("estate.plot.alert.slot_empty", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        guard PlotCatalog.tuning(forRaw: plot.plotType, tier: plot.tier) != nil else {
            let toast = context.lingo.localize("estate.plot.alert.slot_empty", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }

        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showPlotCard(plot, message: message, context: context)
        return true
    }

    /// The card behind a built plot, over `message` — the slot's tap, the way
    /// back from its step's card and the redraw after an upgrade all draw it
    /// here. The card opens whatever is standing on the plot — an empty one used
    /// to answer with a toast and no screen at all. The destinations ride on the
    /// card, so a harvest is still slot → where, and they are hidden when there
    /// is nothing to send anywhere.
    private static func showPlotCard(_ plot: Plot, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        guard let type = PlotType(rawValue: plot.plotType),
              let tuning = PlotCatalog.tuning(forRaw: plot.plotType, tier: plot.tier) else { return }
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        // One clock for the card and for the buttons under it — two `Date()`
        // calls can land on either side of a tick, and then the text says 0
        // while the keyboard offers to collect it.
        let now = Date()
        let standing = PlotService.streams(for: plot, at: now).reduce(0) { $0 + $1.amount }
            + PlotService.carolBonus(of: plot).reduce(0, +)
        // The step up, while one is left (2026-11-11), with «✅» when its card
        // would read all green.
        let nextLevel = PlotCatalog.stepCost(for: type, toLevel: plot.tier + 1) == nil ? nil : plot.tier + 1
        var ready = false
        if let nextLevel {
            ready = ReadyChecks.plotUpgrade(type, toLevel: nextLevel,
                                            held: try await ReadyChecks.held(for: context.session, on: context.db),
                                            silver: context.session.silver)
        }
        let body = ctrl.renderPlotCard(slot: plot.slotIndex, type: type, tuning: tuning, plot: plot,
                                       at: now, lingo: context.lingo, locale: locale)
        let inline = ctrl.plotCardKeyboard(slot: plot.slotIndex, hasYield: standing > 0, nextLevel: nextLevel,
                                           upgradeReady: ready, lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, art: "plot:\(type.rawValue)", context: context)
    }

    /// `estate:plot:hvbag:<slot>` / `estate:plot:hvwh:<slot>` — actual
    /// harvest with chosen destination. Refreshes the plot list with a
    /// success banner; on bag-full surfaces a modal alert and leaves the
    /// slot card on screen so the player can switch to warehouse.
    static func handlePlotHarvestTo(destination: PlotService.HarvestDestination, data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let prefix = destination == .bag ? "estate:plot:hvbag:" : "estate:plot:hvwh:"
        let slot = Int(String(data.dropFirst(prefix.count))) ?? -1
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        guard let plot = try await Plot.find(slot: slot, for: context.session, on: context.db) else {
            let toast = context.lingo.localize("estate.plot.alert.slot_empty", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        let result = try await PlotService.harvest(plot, to: destination, for: context.session, on: context.db)
        switch result {
        case .empty:
            let toast = "💤 " + context.lingo.localize("estate.plot.alert.harvest_empty", locale: locale, interpolations: ["slot": "\(slot + 1)"])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .warehouseFull(_, let free, let need):
            // Mirrors the bag case: the slot card stays up, so switching the
            // destination is one tap rather than a restart.
            let whToast = context.lingo.localize("estate.plot.alert.warehouse_full", locale: locale, interpolations: [
                "free": "\(free)", "need": "\(need)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: whToast, showAlert: true))
            return true

        case .bagFull(_, let free, let need):
            // The slot card stays on screen — the player can switch to the
            // warehouse with one more tap instead of restarting from the list.
            let toast = context.lingo.localize("estate.plot.alert.bag_full", count: free, locale: locale, interpolations: [
                "free": "\(free)", "need": "\(need)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .success(let yields, let dest):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let yieldsText = formatYields(yields, lingo: context.lingo, locale: locale)
            let bannerKey = (dest == .bag) ? "estate.plot.alert.harvested_to_bag" : "estate.plot.alert.harvested_multi"
            let statusLine = "✅ " + context.lingo.localize(bannerKey, locale: locale, interpolations: [
                "slot":   "\(slot + 1)",
                "yields": yieldsText
            ])
            let plots = try await PlotService.estatePlots(for: context.session, on: context.db)
            let body = ctrl.renderPlotList(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
            let inline = ctrl.plotListKeyboard(plots: plots, session: context.session, lingo: context.lingo, locale: locale)
            try await editEstateMessage(message: message, text: body, inline: inline, art: "estate:plot", context: context)
            await ctrl.postStatusBanner(statusLine, context: context)
            return true
        }
    }

    // MARK: - A plot's step up (2026-11-11, `spec-progression.md` §9.5)
    //
    //   estate:plot:up:<slot>               — the step's card: what the next level yields, what it costs
    //   estate:plot:upok:<slot>:<type>:<level> — the yes; <type> and <level> are what the card SHOWED (the type since 2026-12-06)
    //   estate:plot:uppin:<slot>:<level>    — the card's «📌»; <level> is the level the step reaches
    //
    // list → detail → act, the shape every buildable thing has. The yes names the
    // level, so a double tap finds the plot a level higher and pays nothing.

    /// The step's card body: the plot's name and the level it reaches (and the
    /// name it takes there, when the level renames it), what a full holds before
    /// and after, stream by stream, then the materials and the silver through
    /// `RequirementLine`, counted in bag + warehouse as the upgrade pays.
    fileprivate func renderPlotUpgrade(plot: Plot, type: PlotType, step: PlotLevels.Step,
                                       stock: [String: CraftingService.StockLine], silver: Int,
                                       lingo: Lingo, locale: String) -> String {
        let level = plot.tier + 1
        let icon = PlotCatalog.icon(for: type)
        let name = lingo.localize(PlotCatalog.nameKey(for: type, level: plot.tier), locale: locale)
        let renamed = PlotCatalog.nameKey(for: type, level: level) != PlotCatalog.nameKey(for: type, level: plot.tier)
        var interpolations = ["slot": "\(plot.slotIndex + 1)", "type": name, "level": "\(level)"]
        if renamed {
            interpolations["name"] = lingo.localize(PlotCatalog.nameKey(for: type, level: level), locale: locale)
        }
        let header = lingo.localize(renamed ? "estate.plot.upgrade.header_renamed" : "estate.plot.upgrade.header",
                                    locale: locale, interpolations: interpolations)
        var lines = ["\(icon) \(header)", ""]
        if let now = PlotCatalog.tuning(for: type, tier: plot.tier), let next = PlotCatalog.tuning(for: type, tier: level) {
            lines.append(lingo.localize("estate.plot.upgrade.full_header", locale: locale, interpolations: [
                "time": Countdown.format(Int(next.fillSeconds.rounded()), lingo: lingo, locale: locale)
            ]))
            for stream in next.streams {
                let before = now.streams.first { $0.itemId == stream.itemId }?.capacity ?? 0
                let item = ItemCatalog.find(stream.itemId)
                let itemIcon = item?.icon.map { "\($0) " } ?? ""
                let itemName = item.map { lingo.localize($0.nameKey, locale: locale) } ?? stream.itemId
                lines.append("\(itemIcon)\(itemName) \(before) → <b>\(stream.capacity)</b>")
            }
            lines.append("")
        }
        lines.append("<b>" + lingo.localize("estate.upgrade.recipe_header", locale: locale) + "</b>")
        for input in step.inputs {
            lines.append(RequirementLine.item(input.itemId, have: stock[input.itemId]?.total ?? 0,
                                              need: input.quantity, lingo: lingo, locale: locale))
        }
        lines.append(RequirementLine.silver(have: silver, need: step.silver, lingo: lingo, locale: locale))
        return lines.joined(separator: "\n")
    }

    /// «✅ Покращити», the journal's «📌», «🔙 Назад» — each on a row of its own,
    /// the build card's layout. Back goes to the plot's own card.
    /// The yes names the TYPE as well as the level (2026-12-06): a slot is a
    /// place, and after a wipe another type can stand on it.
    fileprivate func plotUpgradeKeyboard(slot: Int, type: PlotType, level: Int, pinned: Bool,
                                         lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: lingo.localize("estate.plot.upgrade.confirm", locale: locale),
                                    callbackData: "estate:plot:upok:\(slot):\(type.rawValue):\(level)")],
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "estate:plot:uppin:\(slot):\(level + 1)",
                                     lingo: lingo, locale: locale),
            [TGInlineKeyboardButton(text: lingo.localize("estate.plot.build.button.back", locale: locale),
                                    callbackData: "estate:plot:harvest:\(slot)")]
        ])
    }

    /// The step's card over `message`, or the plot's own card when no step is
    /// left — a card left in chat after the top was reached lands somewhere
    /// true instead of on a price nothing charges.
    private static func showPlotUpgrade(_ plot: Plot, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        guard let type = PlotType(rawValue: plot.plotType),
              let step = PlotCatalog.stepCost(for: type, toLevel: plot.tier + 1) else {
            try await showPlotCard(plot, message: message, context: context)
            return
        }
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        let stock = try await CraftingService.stock(for: context.session, on: context.db)
        let key = try await PlotService.levelNoteKey(for: type, toLevel: plot.tier + 1, user: context.session, on: context.db)
        let pinned = try await RecipeNoteService.isPinned(key, for: context.session, on: context.db)
        let body = ctrl.renderPlotUpgrade(plot: plot, type: type, step: step, stock: stock,
                                          silver: context.session.silver, lingo: context.lingo, locale: locale)
        let inline = ctrl.plotUpgradeKeyboard(slot: plot.slotIndex, type: type, level: plot.tier, pinned: pinned,
                                              lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, art: "plot:\(type.rawValue)", context: context)
    }

    /// The player's plot in `slot`, or nil with the tap answered: a slot that
    /// stands empty (a stale button) gets the list's own toast.
    private static func plotForStep(slot: Int, query: TGCallbackQuery, context: Context) async throws -> Plot? {
        guard let plot = try await Plot.find(slot: slot, for: context.session, on: context.db) else {
            let toast = context.lingo.localize("estate.plot.alert.slot_empty", locale: context.session.locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return nil
        }
        return plot
    }

    /// `estate:plot:up:<slot>` — the step's card.
    static func handlePlotUpgradeCard(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let slot = Int(String(data.dropFirst("estate:plot:up:".count))) ?? -1
        guard let plot = try await plotForStep(slot: slot, query: query, context: context) else { return true }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showPlotUpgrade(plot, message: message, context: context)
        return true
    }

    /// `estate:plot:upok:<slot>:<typeRaw>:<level>` — the yes. A refusal is a
    /// modal, so the tap is answered late — and in the `catch` too, or a throw
    /// ahead of the answer spins the button.
    ///
    /// The type rides along since 2026-12-06: a card from the game before a wipe
    /// named a slot another type may stand on now. Another type there, and the
    /// bare `<slot>:<level>` older cards carry, redraw the step's card of the
    /// plot that stands there — the question at its own price.
    static func handlePlotUpgradeConfirm(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let parts = data.dropFirst("estate:plot:upok:".count).split(separator: ":")
        let locale = context.session.locale
        let lingo = context.lingo
        guard parts.count == 2 || parts.count == 3, let slot = Int(parts[0]),
              let seen = Int(parts[parts.count - 1]) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }
        let seenType = parts.count == 3 ? String(parts[1]) : nil
        do {
            guard let plot = try await plotForStep(slot: slot, query: query, context: context) else { return true }
            guard seenType == plot.plotType else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await showPlotUpgrade(plot, message: message, context: context)
                return true
            }
            let result = try await PlotService.upgrade(plot, seenLevel: seen, for: context.session, on: context.db)
            switch result {
            case .stale:
                // The plot rose since its card was drawn — most often the second
                // of two quick taps (2026-11-12, the audit). Its own card shows the
                // level it reached; the next step's «✅» is not put under a finger
                // that is still tapping.
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await showPlotCard(plot, message: message, context: context)
            case .topLevel:
                let toast = lingo.localize("estate.plot.alert.upgrade_top", locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                try await showPlotCard(plot, message: message, context: context)
            case .missingMaterials(let shortages):
                let toast = RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                // The card under the modal may be older than the stock: redraw
                // it, so its ✅ / ❌ agree with what the modal just said.
                try await showPlotUpgrade(plot, message: message, context: context)
            case .notEnoughSilver(let have, let need):
                // 🪙 prepended in Swift — Lingo's emoji-leading-template bug.
                let toast = "🪙 " + lingo.localize("estate.plot.alert.upgrade_silver", locale: locale, interpolations: [
                    "required": "\(need)", "current": "\(have)"
                ])
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                // The card may be older than the purse, as for materials above.
                try await showPlotUpgrade(plot, message: message, context: context)
            case .success(let newLevel):
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                guard let type = PlotType(rawValue: plot.plotType) else { return true }
                let name = lingo.localize(PlotCatalog.nameKey(for: type, level: newLevel), locale: locale)
                let yields = (PlotCatalog.tuning(for: type, tier: newLevel)?.streams ?? []).map { stream in
                    "\(stream.capacity) \(ItemCatalog.find(stream.itemId)?.icon ?? "")"
                }.joined(separator: " + ")
                let banner = "✅ " + lingo.localize("estate.plot.alert.upgraded", locale: locale, interpolations: [
                    "slot": "\(slot + 1)",
                    "name": "\(PlotCatalog.icon(for: type)) \(name)",
                    "level": "\(newLevel)",
                    "yields": yields
                ])
                try await showPlotCard(plot, message: message, context: context)
                await Controllers.estateController.postStatusBanner(banner, context: context)
            }
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        return true
    }

    /// `estate:plot:uppin:<slot>:<level>` — the step's «📌». The note is the plot
    /// TYPE and the level, never the slot (`PlotService.levelNoteKey`). A card
    /// whose step is gone (the plot rose since) only redraws.
    static func handlePlotUpgradePin(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let parts = data.dropFirst("estate:plot:uppin:".count).split(separator: ":")
        guard parts.count == 2, let slot = Int(parts[0]), let level = Int(parts[1]) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }
        guard let plot = try await plotForStep(slot: slot, query: query, context: context) else { return true }
        guard let type = PlotType(rawValue: plot.plotType), plot.tier + 1 == level,
              PlotCatalog.stepCost(for: type, toLevel: level) != nil else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showPlotUpgrade(plot, message: message, context: context)
            return true
        }
        let key: RecipeNote.Key
        do {
            key = try await PlotService.levelNoteKey(for: type, toLevel: level, user: context.session, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        if try await RecipeNoteDisplay.toggle(key, query: query, context: context) {
            try await showPlotUpgrade(plot, message: message, context: context)
        }
        return true
    }

    fileprivate static let trainingConfirmPrefix = "estate:training:confirm:"

    /// Every Training Ground callback. Unbuilt, the building's screen IS the
    /// build card; built, it lists the techniques with the next level's
    /// button, and the card behind that button is the question the confirm
    /// answers — the list → detail → act shape every buildable thing has.
    static func handleTraining(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(alert: String? = nil) async {
            let params = alert.map {
                TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: $0, showAlert: true)
            } ?? TGAnswerCallbackQueryParams(callbackQueryId: query.id)
            _ = try? await context.bot.answerCallbackQuery(params: params)
        }

        // The room's own gate, as for the workshop.
        guard context.session.estateLevel >= EstateTierGates.trainingGround else {
            await answer(alert: "🔒 " + lingo.localize("estate.locked.room", locale: locale, interpolations: [
                "tier": "\(EstateTierGates.trainingGround)"
            ]))
            return true
        }

        switch data {
        case "estate:training:spar" where context.session.trainingGroundLevel >= 1:
            return try await handleTrainingSpar(query: query, message: message, context: context)

        case "estate:training:upgrade":
            await answer()
            try await showTrainingUpgrade(message: message, context: context)

        case "estate:training:pin":
            // The card's «📌»: the level the card shows now. At the top of the
            // ladder there is no card left, and the building's screen answers.
            guard let next = TrainingGroundCatalog.level(context.session.trainingGroundLevel + 1) else {
                await answer()
                try await showTrainingGround(message: message, context: context)
                return true
            }
            if try await RecipeNoteDisplay.toggle(.training(toLevel: next.level), query: query, context: context) {
                try await showTrainingUpgrade(message: message, context: context)
            }

        // `estate:training:confirm:<level>`: the level the card showed, so a
        // second tap pays nothing. The bare form is a card from before
        // 2026-11-09 and takes `default` below, which only redraws.
        case let confirm where confirm.hasPrefix(Self.trainingConfirmPrefix):
            guard let seenLevel = Int(confirm.dropFirst(Self.trainingConfirmPrefix.count)) else {
                await answer()
                try await showTrainingGround(message: message, context: context)
                return true
            }
            let upgraded: TrainingGroundService.UpgradeResult
            do {
                upgraded = try await TrainingGroundService.upgrade(for: context.session, seenLevel: seenLevel, on: context.db)
            } catch {
                await answer()
                throw error
            }
            switch upgraded {
            case .stale:
                await answer()
                try await showTrainingGround(message: message, context: context)
            case .success(let level, let taught, let built, let caughtUp):
                await answer()
                try await showTrainingGround(message: message, context: context)
                var banner = "✅ " + lingo.localize(built ? "estate.training.banner.built" : "estate.training.banner.upgraded",
                                                   locale: locale, interpolations: ["level": "\(level)"])
                if let taught, let kind = CombatService.TechniqueKind(rawValue: taught) {
                    let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
                    banner += " " + lingo.localize("estate.training.banner.learned", locale: locale, interpolations: [
                        "name": lingo.localize(Self.techniqueNameKey(kind: kind, class: cls), locale: locale)
                    ])
                }
                if caughtUp {
                    banner += " " + lingo.localize("estate.training.banner.caught_up", locale: locale)
                }
                await Controllers.estateController.postStatusBanner(banner, context: context)
            case .maxLevel:
                await answer(alert: lingo.localize("estate.training.max_level", locale: locale))
                try await showTrainingGround(message: message, context: context)
            case .estateTooLow(let required):
                await answer(alert: "🔒 " + lingo.localize("estate.locked.room", locale: locale, interpolations: [
                    "tier": "\(required)"
                ]))
            case .playerLevelTooLow(let required, let current):
                await answer(alert: lingo.localize("estate.training.level_too_low", locale: locale, interpolations: [
                    "required": "\(required)", "current": "\(current)"
                ]))
            case .insufficientSilver(let required, let current):
                await answer(alert: lingo.localize("estate.upgrade.silver_too_low", locale: locale, interpolations: [
                    "required": "\(required)", "current": "\(current)"
                ]))
            case .missingMaterials(let shortages):
                await answer(alert: RequirementLine.shortageModal(shortages, lingo: lingo, locale: locale))
            }

        default:
            // `estate:home:training`, a spar before the building exists, and
            // every button left from the plot-based ground: the screen that
            // owns the answer.
            await answer()
            try await showTrainingGround(message: message, context: context)
        }
        return true
    }

    /// The building's screen, or its build card while it is not built.
    private static func showTrainingGround(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        guard context.session.trainingGroundLevel >= 1 else {
            try await showTrainingUpgrade(message: message, context: context)
            return
        }
        let learned = try await LearnedTechnique.allIds(for: context.session, on: context.db)
        let ctrl = Controllers.estateController
        let body = ctrl.renderTrainingGround(session: context.session, learned: learned, lingo: context.lingo, locale: context.session.locale)
        let upgradeReady = ReadyChecks.training(context.session, held: try await ReadyChecks.held(for: context.session, on: context.db))
        let inline = ctrl.trainingGroundKeyboard(session: context.session, upgradeReady: upgradeReady, lingo: context.lingo, locale: context.session.locale)
        try await editEstateMessage(message: message, text: body, inline: inline, art: "estate:home:training", context: context)
    }

    /// The card for the next level — the build card at level 0. Requirements
    /// through `RequirementLine`, so the card and the refusal of the same tap
    /// phrase every number the same way.
    private static func showTrainingUpgrade(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let session = context.session
        guard let next = TrainingGroundCatalog.level(session.trainingGroundLevel + 1) else {
            try await showTrainingGround(message: message, context: context)
            return
        }
        let cls = CharacterClass(rawValue: session.characterClass ?? "") ?? .warrior
        let techniqueName = CombatService.TechniqueKind(rawValue: next.technique)
            .map { lingo.localize(Self.techniqueNameKey(kind: $0, class: cls), locale: locale) } ?? next.technique
        let building = session.trainingGroundLevel == 0

        var lines: [String]
        if building {
            lines = ["<b>\(lingo.localize("estate.training.title", locale: locale))</b>", "",
                     lingo.localize("estate.training.description", locale: locale)]
        } else {
            lines = ["<b>\(lingo.localize("estate.training.upgrade.title", locale: locale))</b>", "",
                     lingo.localize("estate.training.upgrade.current", locale: locale, interpolations: [
                        "level": "\(session.trainingGroundLevel)"
                     ])]
        }
        let arrow = lingo.localize("weapon.upgrade.delta_arrow", locale: locale)
        lines.append("")
        lines.append("\(arrow) " + lingo.localize(building ? "estate.training.upgrade.next_with_spar" : "estate.training.upgrade.next",
                                                  locale: locale, interpolations: ["level": "\(next.level)", "name": techniqueName]))
        // What the player already knows counts: say where the level will land.
        let known = try await LearnedTechnique.allIds(for: session, on: context.db)
        let landing = TrainingGroundLevelDTO.levelAfterCatchUp(paid: next.level, in: TrainingGroundCatalog.levels,
                                                               known: known.union([next.technique]))
        if landing > next.level {
            lines.append("📖 " + lingo.localize("estate.training.upgrade.catch_up", locale: locale, interpolations: [
                "level": "\(landing)"
            ]))
        }

        lines.append("")
        lines.append(RequirementLine.render(
            label: lingo.localize("estate.upgrade.level_label", locale: locale),
            have: session.level, need: TrainingGroundCatalog.playerLevel(for: next), indent: ""))
        let stock = try await CraftingService.stock(for: session, on: context.db)
        lines.append("")
        lines.append("<b>" + lingo.localize("estate.upgrade.recipe_header", locale: locale) + "</b>")
        for input in next.inputs {
            lines.append(RequirementLine.item(input.itemId, have: stock[input.itemId]?.total ?? 0, need: input.quantity,
                                              lingo: lingo, locale: locale))
        }
        if next.silverCost > 0 {
            lines.append("")
            lines.append(RequirementLine.silver(have: session.silver, need: next.silverCost,
                                                lingo: lingo, locale: locale, indent: ""))
        }

        let act = lingo.localize(building ? "estate.training.button.build" : "estate.training.button.confirm", locale: locale)
        let back = lingo.localize("estate.training.button.back", locale: locale)
        // The journal's «📌» under the action and Back, which share a row here.
        let pinned = try await RecipeNoteService.isPinned(.training(toLevel: next.level), for: session, on: context.db)
        let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [
            [TGInlineKeyboardButton(text: act, callbackData: "\(Self.trainingConfirmPrefix)\(session.trainingGroundLevel)"),
             TGInlineKeyboardButton(text: back, callbackData: building ? "estate:home" : "estate:home:training")],
            RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "estate:training:pin", lingo: lingo, locale: locale)
        ])
        try await editEstateMessage(message: message, text: lines.joined(separator: "\n"), inline: keyboard,
                                    art: "estate:home:training", context: context)
    }

    /// `estate:training:spar` — spawn the dummy fight, identical to the
    /// pre-5.3e behaviour. CombatController's training-mode UX takes over.
    static func handleTrainingSpar(query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        guard let dummy = EnemyCatalog.find(CombatService.trainingDummyEnemyId),
              let userId = context.session.id else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true
        }
        // Spin up a fresh ExplorationState row holding the training fight.
        // Estate is locked during real expeditions (`showEstate` guard), so
        // there's no concurrent state to clash with. Combat now owns a reply
        // keyboard, so we flip `routerName` to "combat" (just like a real
        // fight) — the combat keyboard replaces the main one for the spar and
        // is restored to the estate keyboard by `onTrainingExit`.
        let state = ExplorationState(userID: userId, stepsDeep: 0)
        let uses = CombatService.initialUsesForUser(context.session)
        state.beginCombat(enemyId: dummy.id, hp: dummy.hp, specialAtkUses: uses.atk, specialDefUses: uses.def, superUses: uses.sup,
                          playerHP: context.session.hp)
        try await state.save(on: context.db)

        context.session.routerName = Controllers.combatController.routerName
        try await context.session.saveAndCache(in: context.db)

        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await Controllers.combatController.showCombat(context: context, state: state, enemy: dummy, intro: true)
        return true
    }

    /// Localization key for the player's class-specific technique name —
    /// reused in the combat submenu, the Training Ground screen and the
    /// journal's note for the ground (`RecipeNoteDisplay`), so the displayed
    /// names stay consistent.
    static func techniqueNameKey(kind: CombatService.TechniqueKind, class cls: CharacterClass) -> String {
        switch kind {
        case .specialAtk: return "combat.button.special_atk.\(cls.rawValue)"
        case .specialDef: return "combat.button.special_def.\(cls.rawValue)"
        case .super:      return "combat.button.super.\(cls.rawValue)"
        }
    }

    /// Body of the built Training Ground: its level, then one line per level
    /// of the ladder — ✅ learned, or 🔒 with the building level that teaches
    /// it and that technique's own player-level floor.
    func renderTrainingGround(session: User, learned: Set<String>, lingo: Lingo, locale: String) -> String {
        let cls = CharacterClass(rawValue: session.characterClass ?? "") ?? .warrior
        let title = lingo.localize("estate.training.title", locale: locale)
        let level = lingo.localize("estate.training.level", locale: locale, interpolations: [
            "level": "\(session.trainingGroundLevel)", "max": "\(TrainingGroundCatalog.maxLevel)"
        ])
        var lines: [String] = ["<b>\(title)</b> · \(level)", "",
                               lingo.localize("estate.training.description", locale: locale), ""]
        for step in TrainingGroundCatalog.levels {
            guard let kind = CombatService.TechniqueKind(rawValue: step.technique) else { continue }
            let name = lingo.localize(Self.techniqueNameKey(kind: kind, class: cls), locale: locale)
            if learned.contains(step.technique) {
                lines.append(lingo.localize("estate.training.kind.learned", locale: locale, interpolations: ["name": name]))
            } else {
                // 🔒 prepended in Swift — Lingo's `%{var}` parser breaks on a
                // leading supplementary-plane emoji in the template.
                lines.append("🔒 " + lingo.localize("estate.training.kind.locked", locale: locale, interpolations: [
                    "name": name,
                    "rung": "\(step.level)",
                    "level": "\(TrainingGroundCatalog.playerLevel(for: step))"
                ]))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// `[⬆️ Raise to level N]` while there is a next level, then the practice
    /// fight and the way back to the house.
    func trainingGroundKeyboard(session: User, upgradeReady: Bool, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if TrainingGroundCatalog.level(session.trainingGroundLevel + 1) != nil {
            // ⬆️ carries VS16 — prepended in Swift, never in the template.
            let label = "⬆️ " + lingo.localize("estate.training.button.upgrade", locale: locale, interpolations: [
                "level": "\(session.trainingGroundLevel + 1)"
            ])
            rows.append([TGInlineKeyboardButton(text: ReadyMark.label(label, ready: upgradeReady), callbackData: "estate:training:upgrade")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("estate.training.button.spar", locale: locale),
                                            callbackData: "estate:training:spar")])
        rows.append([TGInlineKeyboardButton(text: lingo.localize("estate.training.button.back", locale: locale),
                                            callbackData: "estate:home")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Workshop crafting (Phase 5.2)

    /// `craft:detail:<recipe.id>` — opens the recipe detail screen (description,
    /// recipe ingredients, stats / effects, action + Back buttons). A dish and the
    /// smelt are gated by `LearnedRecipe`: an unlearned dish (a stale button) or
    /// the smelt before the Master's lesson answers with a modal and stays put.
    static func handleCraftDetail(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let recipeId = String(data.dropFirst("craft:detail:".count))
        let locale = context.session.locale

        guard let recipe = RecipeCatalog.find(recipeId) else {
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        // A stale armour button left in chat: the pattern still exists for
        // salvage, the craft does not (2026-09-28). `CraftingService.craft`
        // refuses it too, so the [Craft] behind this screen could not work.
        guard recipe.category.isCraftable else {
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        if await refusedByRoom(tier: recipe.category.roomTier, query: query, context: context) { return true }

        if recipe.category.requiresLearning, !RecipeCatalog.starterRecipeIds.contains(recipeId) {
            let known = try await LearnedRecipe.has(recipeId, for: context.session, on: context.db)
            if !known {
                let toast = context.lingo.localize(recipe.category.notLearnedAlertKey, locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                return true
            }
        }

        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showRecipeDetail(recipe, message: message, context: context)
        return true
    }

    /// The recipe card over `message`. Every path that draws it comes here —
    /// the detail tap, the redraw after a craft and the journal's «📌» — so the
    /// pin's state is read in one place. The stock is read here too, never
    /// passed in: the redraw after a craft has to show the pantry it left.
    private static func showRecipeDetail(_ recipe: Recipe, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let ctrl = Controllers.estateController
        let locale = context.session.locale
        let stock = try await CraftingService.stock(for: context.session, on: context.db)
        let pinned = try await RecipeNoteService.isPinned(.recipe(recipe.id), for: context.session, on: context.db)
        // The kitchen cooks several at once (2026-11-04, the owner's pick) and so
        // does the furnace (2026-11-11); the count is read off the same stock
        // the ingredient lines quote.
        let offer = recipe.category.batches
            ? try await CraftingService.batchOffer(recipe, stock: stock, for: context.session, on: context.db)
            : .none
        // Every recipe card names the taken jobs its ingredients feed: the smelt
        // eats the ore «Ковальська руда» waits for, every dish the boards, meat,
        // nuts or berries of the trader's, the Master's and the innkeeper's jobs,
        // the ingot the trader's iron (2026-11-22, the owner's picks: the smelt's
        // card, then the kitchen's, then the ingot's — so every recipe card; the
        // plot, upgrade and Training Ground cards were not asked about).
        let warnings = await QuestWarning.lines(itemIds: recipe.inputs.map(\.itemId), for: context.session,
                                                on: context.db, lingo: context.lingo, locale: locale)
        let body = ctrl.renderRecipeDetail(recipe: recipe, stock: stock, warnings: warnings,
                                           lingo: context.lingo, locale: locale)
        let inline = ctrl.recipeDetailKeyboard(recipe: recipe, pinned: pinned, offer: offer,
                                               seen: CraftingService.stamp(recipe, stock: stock),
                                               lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
    }

    /// `craft:pin:<recipe.id>` — the recipe card's «📌». Refused exactly as the
    /// card itself would be (an unknown id, an armour pattern, a dish not yet
    /// learned), then pinned or unpinned and the card redrawn.
    static func handleCraftPin(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let recipeId = String(data.dropFirst("craft:pin:".count))
        let locale = context.session.locale
        guard let recipe = RecipeCatalog.find(recipeId), recipe.category.isCraftable else {
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        if await refusedByRoom(tier: recipe.category.roomTier, query: query, context: context) { return true }
        if recipe.category.requiresLearning, !RecipeCatalog.starterRecipeIds.contains(recipeId) {
            let known: Bool
            do {
                known = try await LearnedRecipe.has(recipeId, for: context.session, on: context.db)
            } catch {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                throw error
            }
            if !known {
                let toast = context.lingo.localize(recipe.category.notLearnedAlertKey, locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                return true
            }
        }
        if try await RecipeNoteDisplay.toggle(.recipe(recipe.id), query: query, context: context) {
            try await showRecipeDetail(recipe, message: message, context: context)
        }
        return true
    }

    /// The room's own door for a card or a tap behind it (2026-12-06): when the
    /// estate is below `tier`, the tap is answered with the alert the door
    /// gives («🔒 … рівня маєтку N») and `true` comes back — the caller draws
    /// and makes nothing. The rooms' doors were gated and the cards behind them
    /// were not, so a card left in chat by the game before a wipe smelted ore,
    /// cooked and reforged at T1. `nil` (a category no room makes) passes.
    private static func refusedByRoom(tier: Int?, query: TGCallbackQuery, context: Context) async -> Bool {
        guard let tier, context.session.estateLevel < tier else { return false }
        // 🔒 prepended in Swift — a leading emoji breaks Lingo's `%{var}` parser.
        let alert = "🔒 " + context.lingo.localize("estate.locked.room", locale: context.session.locale,
                                                  interpolations: ["tier": "\(tier)"])
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
            callbackQueryId: query.id, text: alert, showAlert: true))
        return true
    }

    /// Whether `recipe` is one the player has not learned yet — a dish, or the
    /// smelt before the Master's lesson — refused before anything is drawn.
    private static func isUnlearned(_ recipe: Recipe, context: Context) async throws -> Bool {
        try await !LearnedRecipe.knows(recipe, for: context.session, on: context.db)
    }

    /// `craft:<recipe.id>` — performs the craft and refreshes the detail screen
    /// with a status banner at the BOTTOM of the body (so the player sees the
    /// "✅ Crafted ..." line without scrolling past the recipe + stats).
    /// Failures (missing materials / nowhere to put the output) raise a modal
    /// alert and leave the screen unchanged. A full BAG is not a failure — the
    /// craft goes to the warehouse and the banner says so.
    ///
    /// `craft:<recipe.id>:<seen>`: a stock that moved since the card was drawn
    /// — the second of a double tap — redraws the card and makes nothing, and so
    /// does a bare `craft:<recipe.id>` from before 2026-12-05.
    static func handleCraft(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let parts = data.dropFirst("craft:".count).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let recipeId = parts[0]
        let seen = parts.count == 2 ? Int(parts[1]) : nil
        let locale = context.session.locale

        guard let recipe = RecipeCatalog.find(recipeId) else {
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }

        if await refusedByRoom(tier: recipe.category.roomTier, query: query, context: context) { return true }

        // A refusal here is a modal, so the tap is answered late — and answered
        // in the `catch` too, or a throw ahead of the answer spins the button.
        do {
            // The learning gate, a dish's and the smelt's: refuse if the recipe
            // hasn't been learned and isn't an always-available starter. Defense
            // against stale callbacks left in chat after a wipe.
            if try await isUnlearned(recipe, context: context) {
                let toast = context.lingo.localize(recipe.category.notLearnedAlertKey, locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                return true
            }
            guard let seen else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await showRecipeDetail(recipe, message: message, context: context)
                return true
            }
            let result = try await CraftingService.craft(recipe, seen: seen, for: context.session, on: context.db)
            try await finishCraft(result, recipe: recipe, query: query, message: message, context: context)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        return true
    }

    /// `craft:n:<recipe.id>:<count>:<seen>` («🍳 ×5») and `craft:all:<recipe.id>:<count>`
    /// («🍳 Усі (N)») — the kitchen's batches (2026-11-04, the owner's pick; the
    /// workshop makes one at a time). The tap asks the card's own question again
    /// (`CraftingService.batchOffer`), as the bag's «Зʼїсти всі (N)» does: the
    /// button cooks only while the card drawn now would carry it with the same
    /// count. Anything else — the pantry changed since the card was drawn —
    /// redraws the card and cooks nothing. «×5» also carries what the card
    /// counted (2026-12-05): while more than five remain its offer stays five,
    /// so the count alone let a double tap cook ten.
    static func handleCraftBatch(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let all = data.hasPrefix("craft:all:")
        let parts = data.dropFirst(all ? "craft:all:".count : "craft:n:".count).split(separator: ":")
        let locale = context.session.locale

        guard parts.count >= 2, let expected = Int(parts[1]),
              let recipe = RecipeCatalog.find(String(parts[0])), recipe.category.batches else {
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true
        }
        if await refusedByRoom(tier: recipe.category.roomTier, query: query, context: context) { return true }

        do {
            if try await isUnlearned(recipe, context: context) {
                let toast = context.lingo.localize(recipe.category.notLearnedAlertKey, locale: locale)
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
                return true
            }
            let stock = try await CraftingService.stock(for: context.session, on: context.db)
            let offer = try await CraftingService.batchOffer(recipe, stock: stock, for: context.session, on: context.db)
            // «×5» names what the card counted; one from before 2026-12-05 names
            // nothing and only redraws.
            let seen: Int? = parts.count == 3 ? Int(parts[2]) : nil
            guard (all ? offer.all : offer.preset) == expected, all || seen != nil else {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                try await showRecipeDetail(recipe, message: message, context: context)
                return true
            }
            let result = try await CraftingService.craft(recipe, times: expected, seen: all ? nil : seen,
                                                         for: context.session, on: context.db)
            try await finishCraft(result, recipe: recipe, query: query, message: message, context: context)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }
        return true
    }

    /// The answer to a craft, one dish or a batch: the refusal's modal, or the
    /// card redrawn with the pantry it left and the banner under it naming
    /// where the output went.
    private static func finishCraft(_ result: CraftingService.CraftResult, recipe: Recipe, query: TGCallbackQuery,
                                    message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let locale = context.session.locale
        switch result {
        case .stale:
            // The second of a double tap: the first already made it, and its
            // banner stands. The card shows the pantry as it is now.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showRecipeDetail(recipe, message: message, context: context)

        case .unknownRecipe, .unknownItem:
            let toast = context.lingo.localize("workshop.alert.unknown_recipe", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))

        case .roomLocked(let tier):
            // The handlers ask the room first; this answers the funnel's own
            // refusal the same way, should anything reach it without them.
            _ = await refusedByRoom(tier: tier, query: query, context: context)

        case .missingMaterials(let shortages):
            let toast = RequirementLine.shortageModal(shortages, lingo: context.lingo, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))

        case .noRoom:
            let toast = context.lingo.localize("workshop.alert.no_room", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))

        case .success(let outputItemId, let qty, let toBag, let toWarehouse):
            let item = ItemCatalog.find(outputItemId)
            let icon = item?.icon ?? ""
            let name = item.map { context.lingo.localize($0.nameKey, locale: locale) } ?? outputItemId
            var interpolations = ["qty": "\(qty)", "icon": icon, "name": name]
            // A bag with no room sends the craft to the warehouse instead of
            // refusing it; the banner is the whole notice, because it already
            // named a destination on every craft the player has ever made. Only
            // a batch can split between the two, and only the kitchen batches.
            let alertKey: String
            if toWarehouse == 0 {
                alertKey = recipe.category.craftedAlertKey
            } else if toBag == 0 {
                alertKey = recipe.category.craftedToWarehouseAlertKey
            } else {
                alertKey = recipe.category.craftedSplitAlertKey
                // The icons ride in as values: written into the template ahead
                // of `%{warehouse}`, a two-unit emoji breaks the interpolation.
                interpolations["bag"] = "\(toBag)"
                interpolations["bag_icon"] = "🎒"
                interpolations["warehouse"] = "\(toWarehouse)"
                interpolations["warehouse_icon"] = "📦"
            }
            let statusLine = "✅ " + context.lingo.localize(alertKey, locale: locale, interpolations: interpolations)
            // Silent ack — the inline banner carries the message.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))

            // Stay on the detail screen; banner published as a standalone
            // message under the inline keyboard so it can't be missed.
            // `showRecipeDetail` re-reads the stock AFTER the craft: this redraw
            // is the one that has to show the ingredients going down — and the
            // batch buttons the pantry still pays for. It also turns the «📌»
            // back, since the craft cleared the recipe's note.
            try await showRecipeDetail(recipe, message: message, context: context)
            await Controllers.estateController.postStatusBanner(statusLine, context: context)
        }
    }

    // MARK: - Salvage callback handlers (2026-09-27)
    //
    //   estate:salvage:list              — the pieces the workshop can take apart
    //   estate:salvage:ask:<b|w>:<uuid>  — one piece's card: what it gives, what is lost
    //   estate:salvage:do:<b|w>:<uuid>   — take it apart; the only one that writes
    //
    // The question and the write are two callbacks, as for every irreversible
    // action here: a card left in chat history must land on the question. Every
    // callback names a ROW (`b` bag / `w` warehouse + its id), because two
    // copies of one item are two different pieces and this destroys one.

    private static func salvageCode(_ source: CraftingService.SalvageSource) -> String {
        switch source {
        case .bag(let id):       return "b:\(id.uuidString)"
        case .warehouse(let id): return "w:\(id.uuidString)"
        }
    }

    private static func salvageSource(_ code: Substring) -> CraftingService.SalvageSource? {
        let parts = code.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let id = UUID(uuidString: String(parts[1])) else { return nil }
        switch parts[0] {
        case "b": return .bag(id)
        case "w": return .warehouse(id)
        default:  return nil
        }
    }

    /// The row's own name (tier-aware), enchant and wear — so two copies of
    /// one item read as the two different pieces they are.
    private static func salvagePieceLabel(_ candidate: CraftingService.SalvageCandidate, lingo: Lingo, locale: String) -> String {
        guard let item = ItemCatalog.find(candidate.itemId) else { return candidate.itemId }
        let icon = ItemDisplay.rarityPrefix(for: item) + (item.icon.map { "\($0) " } ?? "")
        let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: candidate.state.tier), locale: locale)
        let enchant = candidate.state.enchantLevel > 0 ? " +\(candidate.state.enchantLevel)" : ""
        return "\(icon)\(name)\(enchant) \(candidate.state.durability)/\(candidate.state.maxDurability)"
    }

    /// `🟫 Шкура ×3` per line.
    private static func salvageYieldLines(_ yield: [SalvageMath.Line], lingo: Lingo, locale: String) -> [String] {
        yield.map { line in
            let item = ItemCatalog.find(line.itemId)
            let icon = item?.icon.map { "\($0) " } ?? ""
            let name = item.map { lingo.localize($0.nameKey, locale: locale) } ?? line.itemId
            return "\(icon)\(name) ×\(line.quantity)"
        }
    }

    private static func showSalvageList(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let lingo = context.lingo
        let locale = context.session.locale
        let candidates = try await CraftingService.salvageCandidates(for: context.session, on: context.db)

        var text = "<b>\(lingo.localize("workshop.salvage.title", locale: locale))</b>\n"
            + lingo.localize("workshop.salvage.intro", locale: locale)
        if candidates.isEmpty {
            text += "\n\n" + lingo.localize("workshop.salvage.empty", locale: locale)
        }

        var rows: [[TGInlineKeyboardButton]] = candidates.map { candidate in
            let place: String
            switch candidate.source {
            case .bag:       place = "🎒"
            case .warehouse: place = "📦"
            }
            return [TGInlineKeyboardButton(text: "\(salvagePieceLabel(candidate, lingo: lingo, locale: locale)) \(place)",
                                           callbackData: "estate:salvage:ask:\(salvageCode(candidate.source))")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("workshop.detail.button.back", locale: locale),
                                            callbackData: "estate:home:workshop")])
        try await editEstateMessage(message: message, text: text,
                                    inline: TGInlineKeyboardMarkup(inlineKeyboard: rows), context: context)
    }

    static func handleSalvage(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let lingo = context.lingo
        let locale = context.session.locale
        func answer(alert: String? = nil) async {
            let params = alert.map {
                TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: $0, showAlert: true)
            } ?? TGAnswerCallbackQueryParams(callbackQueryId: query.id)
            _ = try? await context.bot.answerCallbackQuery(params: params)
        }

        // The same gate as the workshop that holds the button.
        guard context.session.estateLevel >= EstateTierGates.workshop else {
            await answer(alert: "🔒 " + lingo.localize("estate.locked.room", locale: locale, interpolations: [
                "tier": "\(EstateTierGates.workshop)"
            ]))
            return true
        }

        if data == "estate:salvage:list" {
            await answer()
            try await showSalvageList(message: message, context: context)
            return true
        }

        let gone = lingo.localize("workshop.salvage.gone", locale: locale)

        if data.hasPrefix("estate:salvage:ask:") {
            guard let source = salvageSource(data.dropFirst("estate:salvage:ask:".count)),
                  let candidate = try await CraftingService.salvageCandidate(source, for: context.session, on: context.db) else {
                // A stale card: the list is the screen that owns the answer.
                await answer(alert: gone)
                try await showSalvageList(message: message, context: context)
                return true
            }
            await answer()

            let item = ItemCatalog.find(candidate.itemId)
            let icon = item.map { ItemDisplay.rarityPrefix(for: $0) + ($0.icon.map { "\($0) " } ?? "") } ?? ""
            let name = item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: candidate.state.tier), locale: locale) }
                ?? candidate.itemId
            var header = "\(icon)<b>\(name)</b> · \(candidate.state.durability)/\(candidate.state.maxDurability)"
            if candidate.state.enchantLevel > 0 { header += " · ✨+\(candidate.state.enchantLevel)" }
            var lines = [header, "", "🔨 <b>\(lingo.localize("workshop.salvage.confirm", locale: locale))</b>"]
            if candidate.yield.isEmpty {
                lines.append(lingo.localize("workshop.salvage.yield_none", locale: locale))
            } else {
                lines.append(lingo.localize("workshop.salvage.yield_header", locale: locale))
                lines += salvageYieldLines(candidate.yield, lingo: lingo, locale: locale).map { "   \($0)" }
            }
            if candidate.state.enchantLevel > 0 {
                lines.append("✨ " + lingo.localize("workshop.salvage.enchant_lost", locale: locale, interpolations: [
                    "level": "\(candidate.state.enchantLevel)"
                ]))
            }
            let code = salvageCode(candidate.source)
            let keyboard = TGInlineKeyboardMarkup(inlineKeyboard: [[
                TGInlineKeyboardButton(text: lingo.localize("workshop.salvage.do", locale: locale),
                                       callbackData: "estate:salvage:do:\(code)"),
                TGInlineKeyboardButton(text: lingo.localize("workshop.detail.button.back", locale: locale),
                                       callbackData: "estate:salvage:list")
            ]])
            try await editEstateMessage(message: message, text: lines.joined(separator: "\n"),
                                        inline: keyboard, context: context)
            return true
        }

        if data.hasPrefix("estate:salvage:do:") {
            guard let source = salvageSource(data.dropFirst("estate:salvage:do:".count)) else {
                await answer(alert: gone)
                try await showSalvageList(message: message, context: context)
                return true
            }
            switch try await CraftingService.salvage(source, for: context.session, on: context.db) {
            case .gone:
                await answer(alert: gone)
                try await showSalvageList(message: message, context: context)
            case .noRoom(let units):
                // Nothing moved, so the card stays; the modal says why.
                await answer(alert: lingo.localize("workshop.salvage.no_room", locale: locale, interpolations: [
                    "units": "\(units)"
                ]))
            case .success(let itemId, let tier, let yield, let destination):
                await answer()
                let item = ItemCatalog.find(itemId)
                let name = (item?.icon.map { "\($0) " } ?? "")
                    + (item.map { lingo.localize(ItemDisplay.nameKey(for: $0, tier: tier), locale: locale) } ?? itemId)
                let key: String
                switch destination {
                case .bag?:       key = "workshop.salvage.done_bag"
                case .warehouse?: key = "workshop.salvage.done_warehouse"
                case nil:         key = "workshop.salvage.done_nothing"
                }
                let banner = "✅ " + lingo.localize(key, locale: locale, interpolations: [
                    "item": name,
                    "yield": salvageYieldLines(yield, lingo: lingo, locale: locale).joined(separator: ", ")
                ])
                try await showSalvageList(message: message, context: context)
                await Controllers.estateController.postStatusBanner(banner, context: context)
            }
            return true
        }

        await answer()
        return true
    }

    // MARK: - Weapon upgrade callback handlers (Phase 5.2.2)

    /// `weapon:upgrade:detail` — open / refresh the weapon upgrade screen.
    static func handleWeaponUpgradeDetail(
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        // The workshop's card: its door's gate (2026-12-06).
        if await refusedByRoom(tier: EstateTierGates.workshop, query: query, context: context) { return true }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showWeaponUpgrade(message: message, context: context)
        return true
    }

    /// The weapon card over `message`. Resolves the player's equipped
    /// main-hand row, takes a snapshot of inventory + warehouse availability
    /// for the next-tier inputs (so the "have/need" suffix is accurate), and
    /// renders. Every path that draws the card comes here — the detail tap, the
    /// redraw after a reforge and the journal's «📌» — so the pin's state is read
    /// in one place.
    private static func showWeaponUpgrade(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        let snapshot = try await weaponUpgradeSnapshot(context: context)
        let body = ctrl.renderWeaponUpgrade(
            weaponEntry: snapshot.weaponEntry,
            weaponItem: snapshot.weaponItem,
            userId: context.session.id,
            playerLevel: context.session.level,
            invSnapshot: snapshot.invHaves,
            whSnapshot: snapshot.whHaves,
            lingo: context.lingo, locale: locale
        )
        let pinned = try await notePinned(weaponNoteKey(snapshot), context: context)
        let inline = ctrl.weaponUpgradeKeyboard(canUpgrade: snapshot.canUpgrade, tier: snapshot.weaponEntry?.tier ?? 0,
                                                pinned: pinned, lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
    }

    /// The note the weapon card can pin: the next rung, while the card prices
    /// one — never at tier 1 (the Master's lesson, pinned at the Master) or at
    /// the top of the ladder.
    private static func weaponNoteKey(_ snapshot: WeaponUpgradeSnapshot) -> RecipeNote.Key? {
        guard snapshot.canUpgrade, let weapon = snapshot.weaponEntry else { return nil }
        return .weapon(weapon.itemId, toTier: weapon.tier + 1)
    }

    /// Whether the card's note is pinned — nil when the card has nothing to
    /// pin, and then it shows no «📌» at all.
    private static func notePinned(_ key: RecipeNote.Key?, context: Context) async throws -> Bool? {
        guard let key else { return nil }
        return try await RecipeNoteService.isPinned(key, for: context.session, on: context.db)
    }

    /// `weapon:upgrade:pin`, `estate:upgrade:pin`, `bag:upgrade:pin` — the
    /// upgrade cards' «📌». The key is the card's step as it stands NOW, so a
    /// card left in chat from before an upgrade pins the step it would show
    /// today; a card with no step left is answered and redrawn.
    static func handleUpgradePin(data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage, context: Context) async throws -> Bool {
        let session = context.session
        // The weapon's card is the workshop's: its door's gate (2026-12-06).
        if data == "weapon:upgrade:pin",
           await refusedByRoom(tier: EstateTierGates.workshop, query: query, context: context) { return true }
        let key: RecipeNote.Key?
        switch data {
        case "weapon:upgrade:pin":
            do {
                key = weaponNoteKey(try await weaponUpgradeSnapshot(context: context))
            } catch {
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
                throw error
            }
        case "estate:upgrade:pin":
            key = EstateUpgradeCatalog.nextStep(from: session.estateLevel).map { .estate(toTier: $0.toTier) }
        default:
            key = BagCatalog.nextStep(from: session.bagTier).map { .bag(toTier: $0.toTier) }
        }
        if let key {
            // A full journal changes nothing on the card, so it is not redrawn.
            guard try await RecipeNoteDisplay.toggle(key, query: query, context: context) else { return true }
        } else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        }
        switch data {
        case "weapon:upgrade:pin": try await showWeaponUpgrade(message: message, context: context)
        case "estate:upgrade:pin": try await showEstateUpgrade(message: message, context: context)
        default:                   try await showBagUpgrade(message: message, context: context)
        }
        return true
    }

    /// `weapon:upgrade:confirm:<tier>` — perform one upgrade step. Failure modes
    /// (missing materials / level too low / not learned / max tier / no weapon)
    /// surface as modal alerts and leave the screen unchanged. On success
    /// the screen refreshes with a `✅ Upgraded ...` banner appended below
    /// the body, mirroring the `craft:` handler's banner placement. A weapon
    /// no longer at `<tier>` — the second of a double tap — and a bare button
    /// from before 2026-12-05 only redraw the card.
    static func handleWeaponUpgradeConfirm(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let ctrl = Controllers.estateController

        // The workshop's yes: its door's gate (2026-12-06) — a stale tier only
        // redraws the card, and the redraw would put a fresh stamp under it.
        if await refusedByRoom(tier: EstateTierGates.workshop, query: query, context: context) { return true }

        guard data.hasPrefix(weaponUpgradeConfirmPrefix),
              let seenTier = Int(data.dropFirst(weaponUpgradeConfirmPrefix.count)) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showWeaponUpgrade(message: message, context: context)
            return true
        }

        // Every outcome below answers the tap itself (a refusal is an alert),
        // so a throw before them would leave it spinning — answered on the
        // way out, as the Master's lesson does since `fd6e6e1`.
        let result: WeaponUpgradeService.UpgradeResult
        do {
            result = try await WeaponUpgradeService.upgrade(for: context.session, seenTier: seenTier, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }

        switch result {
        case .stale:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showWeaponUpgrade(message: message, context: context)
            return true

        case .noWeaponEquipped:
            let toast = context.lingo.localize("weapon.upgrade.no_weapon", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .maxTierReached:
            let toast = context.lingo.localize("weapon.upgrade.max_tier", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .levelTooLow(let required, let current):
            let toast = "🔒 " + context.lingo.localize("weapon.upgrade.level_too_low", locale: locale, interpolations: [
                "required": "\(required)",
                "current":  "\(current)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .notLearned:
            // A stale [🔨] from before the screen learned to hide it at tier 1.
            let toast = context.lingo.localize("weapon.upgrade.not_learned", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .alreadyLearned, .notEnoughSilver:
            // Both belong to the Master's door; the workshop charges no fee and
            // sells from tier 2 up. Acknowledge so the button never spins.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            return true

        case .missingMaterials(let shortages):
            let toast = RequirementLine.shortageModal(shortages, lingo: context.lingo, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .success(let newTier, let outputItemId):
            // Silent ack — the inline banner carries the message.
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))

            let item = ItemCatalog.find(outputItemId)
            let icon = item?.icon ?? ""
            let newName = item.map { context.lingo.localize(ItemDisplay.nameKey(for: $0, tier: newTier), locale: locale) } ?? outputItemId
            let banner = "✅ " + context.lingo.localize("weapon.upgrade.banner.success", locale: locale, interpolations: [
                "icon": icon,
                "name": newName,
                "tier": "\(newTier)"
            ])

            // A fresh snapshot, so the body shows the new "current" tier.
            try await showWeaponUpgrade(message: message, context: context)
            await ctrl.postStatusBanner(banner, context: context)
            return true
        }
    }

    // MARK: - Estate upgrade callback handlers (Phase 5.3c)

    /// `estate:upgrade:detail` — open / refresh the estate upgrade screen.
    static func handleEstateUpgradeDetail(
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showEstateUpgrade(message: message, context: context)
        return true
    }

    /// The estate card over `message`. Snapshots inventory + warehouse
    /// availability for the next-tier inputs so the "have/need" lines are
    /// accurate. The detail tap, the redraw after an upgrade and the journal's
    /// «📌» all draw it here.
    private static func showEstateUpgrade(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        let (inv, wh) = try await estateUpgradeSnapshot(context: context)
        let body = ctrl.renderEstateUpgrade(
            session: context.session,
            invSnapshot: inv,
            whSnapshot: wh,
            lingo: context.lingo, locale: locale
        )
        let canUpgrade = EstateUpgradeCatalog.canUpgrade(from: context.session.estateLevel)
        let key = EstateUpgradeCatalog.nextStep(from: context.session.estateLevel).map { RecipeNote.Key.estate(toTier: $0.toTier) }
        let pinned = try await notePinned(key, context: context)
        let inline = ctrl.estateUpgradeKeyboard(canUpgrade: canUpgrade, tier: context.session.estateLevel, pinned: pinned,
                                                lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
    }

    /// `estate:upgrade:confirm:<tier>` — perform one tier upgrade. Failure modes
    /// (max tier / player level too low / missing materials) surface as
    /// modal alerts and leave the screen unchanged. Success refreshes the
    /// screen with the new "current" tier and sends the tier-up bubble. A
    /// button that names no tier is from before 2026-11-09 and only redraws.
    static func handleEstateUpgradeConfirm(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale

        // Read before the upgrade — the banner reports the step it took, and
        // the service has already moved `estateLevel` by the time it returns.
        let previousTier = context.session.estateLevel
        guard data.hasPrefix(estateUpgradeConfirmPrefix),
              let seenTier = Int(data.dropFirst(estateUpgradeConfirmPrefix.count)) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showEstateUpgrade(message: message, context: context)
            return true
        }
        let result: EstateUpgradeService.UpgradeResult
        do {
            result = try await EstateUpgradeService.upgrade(for: context.session, seenTier: seenTier, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }

        switch result {
        case .stale:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showEstateUpgrade(message: message, context: context)
            return true

        case .maxTierReached:
            let toast = context.lingo.localize("estate.upgrade.max_tier", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .playerLevelTooLow(let required, let current):
            // 🚧 prepended in Swift — leading supplementary-plane emoji
            // breaks Lingo's `%{var}` parser (see .memory/localization.md).
            let toast = "🚧 " + context.lingo.localize("estate.upgrade.level_too_low", locale: locale, interpolations: [
                "required": "\(required)",
                "current":  "\(current)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .insufficientSilver(let required, let current):
            // 🪙 prepended in Swift — same Lingo emoji-leading-template bug.
            let toast = "🪙 " + context.lingo.localize("estate.upgrade.silver_too_low", locale: locale, interpolations: [
                "required": "\(required)",
                "current":  "\(current)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .missingMaterials(let shortages):
            let toast = RequirementLine.shortageModal(shortages, lingo: context.lingo, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .success(let newTier):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let banner = EstateUpBanner.text(newTier: newTier, previousTier: previousTier,
                                             lingo: context.lingo, locale: locale)

            try await showEstateUpgrade(message: message, context: context)
            // A plain message, not a status banner: the tier-up is the most
            // expensive thing a player buys, and `postStatusBanner` would have
            // deleted it on the next toast.
            try await context.bot.sendMessage(session: context.session, text: banner, parseMode: .html)
            // The King's carter speaks for himself, so his is a message of its
            // own. Best-effort: the upgrade is done and its receipt is above.
            if let farewell = RationDisplay.ended(previousTier: previousTier, newTier: newTier,
                                                  lingo: context.lingo, locale: locale) {
                _ = try? await context.bot.sendMessage(session: context.session, text: farewell, parseMode: .html)
            }
            return true
        }
    }

    /// Per-input availability snapshot from the combined inventory + warehouse
    /// pool. Returns two dictionaries keyed by item id. Empty maps when the
    /// estate is at max tier (no inputs to look up).
    private static func estateUpgradeSnapshot(context: Context) async throws -> (inv: [String: Int], wh: [String: Int]) {
        guard let userId = context.session.id,
              let nextStep = EstateUpgradeCatalog.nextStep(from: context.session.estateLevel) else {
            return ([:], [:])
        }
        var invHaves: [String: Int] = [:]
        var whHaves: [String: Int] = [:]
        for input in nextStep.inputs {
            invHaves[input.itemId] = try await InventoryEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
            whHaves[input.itemId]  = try await WarehouseEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
        }
        return (invHaves, whHaves)
    }

    // MARK: - Bag upgrade callback handlers (Phase 5.3d)

    /// `bag:upgrade:detail` — open / refresh the bag upgrade screen.
    static func handleBagUpgradeDetail(
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        try await showBagUpgrade(message: message, context: context)
        return true
    }

    /// The bag card over `message` — for the detail tap, the redraw after an
    /// upgrade and the journal's «📌» alike.
    private static func showBagUpgrade(message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let locale = context.session.locale
        let ctrl = Controllers.estateController
        let (inv, wh) = try await bagUpgradeSnapshot(context: context)
        let body = ctrl.renderBagUpgrade(
            session: context.session,
            invSnapshot: inv,
            whSnapshot: wh,
            lingo: context.lingo, locale: locale
        )
        let canUpgrade = BagCatalog.canUpgrade(from: context.session.bagTier)
        let key = BagCatalog.nextStep(from: context.session.bagTier).map { RecipeNote.Key.bag(toTier: $0.toTier) }
        let pinned = try await notePinned(key, context: context)
        let inline = ctrl.bagUpgradeKeyboard(canUpgrade: canUpgrade, tier: context.session.bagTier, pinned: pinned,
                                             lingo: context.lingo, locale: locale)
        try await editEstateMessage(message: message, text: body, inline: inline, context: context)
    }

    /// `bag:upgrade:confirm:<tier>` — perform one tier upgrade. Failure modes
    /// (maxTier / estateLevelTooLow / missingMaterials) surface as modal
    /// alerts; success refreshes the screen + appends a `✅` banner. A bag no
    /// longer at `<tier>` — the second of a double tap — and a bare button from
    /// before 2026-12-05 only redraw the card.
    static func handleBagUpgradeConfirm(
        data: String,
        query: TGCallbackQuery,
        message: TGMaybeInaccessibleMessage,
        context: Context
    ) async throws -> Bool {
        let locale = context.session.locale
        let ctrl = Controllers.estateController

        guard data.hasPrefix(bagUpgradeConfirmPrefix),
              let seenTier = Int(data.dropFirst(bagUpgradeConfirmPrefix.count)) else {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showBagUpgrade(message: message, context: context)
            return true
        }
        // Every outcome answers the tap itself (a refusal is a modal), so a
        // throw ahead of them would spin the button: answered on the way out.
        let result: BagUpgradeService.UpgradeResult
        do {
            result = try await BagUpgradeService.upgrade(for: context.session, seenTier: seenTier, on: context.db)
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            throw error
        }

        switch result {
        case .stale:
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await showBagUpgrade(message: message, context: context)
            return true

        case .maxTierReached:
            let toast = context.lingo.localize("bag.upgrade.max_tier", locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .estateLevelTooLow(let required, let current):
            let toast = "🚧 " + context.lingo.localize("bag.upgrade.estate_too_low", locale: locale, interpolations: [
                "required": "\(required)",
                "current":  "\(current)"
            ])
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .missingMaterials(let shortages):
            let toast = RequirementLine.shortageModal(shortages, lingo: context.lingo, locale: locale)
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id, text: toast, showAlert: true))
            return true

        case .success(let newTier, let newCapacity):
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            let newName = context.lingo.localize("bag.tier.\(newTier).name", locale: locale)
            let banner = "✅ " + context.lingo.localize("bag.upgrade.banner.success", locale: locale, interpolations: [
                "tier":     "\(newTier)",
                "name":     newName,
                "capacity": "\(newCapacity)"
            ])
            try await showBagUpgrade(message: message, context: context)
            await ctrl.postStatusBanner(banner, context: context)
            return true
        }
    }

    /// Per-input availability snapshot from the combined inventory + warehouse
    /// pool for the bag upgrade. Empty maps when at max tier.
    private static func bagUpgradeSnapshot(context: Context) async throws -> (inv: [String: Int], wh: [String: Int]) {
        guard let userId = context.session.id,
              let nextStep = BagCatalog.nextStep(from: context.session.bagTier) else {
            return ([:], [:])
        }
        var invHaves: [String: Int] = [:]
        var whHaves: [String: Int] = [:]
        for input in nextStep.inputs {
            invHaves[input.itemId] = try await InventoryEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
            whHaves[input.itemId]  = try await WarehouseEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
        }
        return (invHaves, whHaves)
    }

    /// Bundle of derived state used by both upgrade callbacks. Keeps the
    /// detail render and confirm handler in sync without re-running queries.
    private struct WeaponUpgradeSnapshot {
        let weaponEntry: InventoryEntry?
        let weaponItem: Item?
        let invHaves: [String: Int]
        let whHaves: [String: Int]
        /// True when the player has a weapon past tier 1 (the first reforge is
        /// the Master's lesson), it's below max tier, and the catalog has a
        /// defined next step. The level gate and material shortfalls are
        /// validated by the service on confirm — the button stays visible so
        /// the player can read the modal alert telling them exactly what's
        /// missing.
        let canUpgrade: Bool
    }

    private static func weaponUpgradeSnapshot(context: Context) async throws -> WeaponUpgradeSnapshot {
        guard let userId = context.session.id else {
            return WeaponUpgradeSnapshot(weaponEntry: nil, weaponItem: nil, invHaves: [:], whHaves: [:], canUpgrade: false)
        }

        let equippedRows = try await InventoryEntry.query(on: context.db)
            .filter(\.$user.$id, .equal, userId)
            .filter(\.$equippedSlot, .equal, EquipmentSlot.mainHand.rawValue)
            .all()
        let weapon = equippedRows.first
        let weaponItem = weapon.flatMap { ItemCatalog.find($0.itemId) }

        var invHaves: [String: Int] = [:]
        var whHaves:  [String: Int] = [:]
        var canUpgrade = false

        if let weapon = weapon, let item = weaponItem,
           let maxTier = WeaponUpgradeCatalog.maxTier(for: item.id) {
            // Tier 1 is the Master's lesson, so the workshop offers no button
            // for it — the screen says where to go instead.
            if weapon.tier >= 2, weapon.tier < maxTier,
               let nextStep = WeaponUpgradeCatalog.step(for: item.id, tier: weapon.tier + 1) {
                canUpgrade = true
                for input in nextStep.inputs {
                    invHaves[input.itemId] = try await InventoryEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
                    whHaves[input.itemId]  = try await WarehouseEntry.totalQuantity(of: input.itemId, for: userId, on: context.db)
                }
            }
        }

        return WeaponUpgradeSnapshot(
            weaponEntry: weapon, weaponItem: weaponItem,
            invHaves: invHaves, whHaves: whHaves,
            canUpgrade: canUpgrade
        )
    }

    // MARK: - Weapon upgrade (Phase 5.2.2)

    /// Detail screen body for the weapon upgrade flow. Shows the player's
    /// current weapon (icon + tier-N name + current stats), the next tier
    /// (icon + tier-(N+1) name + stats with deltas), required materials,
    /// and the player-level requirement (with availability indicator). At
    /// max tier, falls back to a "fully upgraded" page.
    fileprivate func renderWeaponUpgrade(
        weaponEntry: InventoryEntry?,
        weaponItem: Item?,
        userId: UUID?,
        playerLevel: Int,
        invSnapshot: [String: Int],
        whSnapshot: [String: Int],
        lingo: Lingo,
        locale: String
    ) -> String {
        let title = lingo.localize("weapon.upgrade.title", locale: locale)

        guard let entry = weaponEntry, let item = weaponItem else {
            let none = lingo.localize("weapon.upgrade.no_weapon", locale: locale)
            return "<b>\(title)</b>\n\n\(none)"
        }
        guard let maxTier = WeaponUpgradeCatalog.maxTier(for: item.id),
              let currentStep = WeaponUpgradeCatalog.step(for: item.id, tier: entry.tier) else {
            // Equipped weapon isn't in the catalog at all — render a clean
            // "no upgrade path" page instead of crashing.
            let none = lingo.localize("weapon.upgrade.no_weapon", locale: locale)
            return "<b>\(title)</b>\n\n\(none)"
        }

        let icon = item.icon ?? ""
        let currentName = lingo.localize(ItemDisplay.nameKey(for: item, tier: entry.tier), locale: locale)
        let currentHeader = "\(icon) <b>\(currentName)</b>"

        var lines: [String] = ["<b>\(title)</b>", "", currentHeader]

        // Current-tier stats block.
        let currentStatLines = GearStatLines.lines(stats: currentStep.stats, lingo: lingo, locale: locale, prefix: "   ")
        if !currentStatLines.isEmpty {
            lines.append(contentsOf: currentStatLines)
        }

        // Already at max tier — show "fully upgraded" message and stop here.
        if entry.tier >= maxTier {
            lines.append("")
            lines.append(lingo.localize("weapon.upgrade.max_tier", locale: locale))
            return lines.joined(separator: "\n")
        }

        // Tier 1: the first reforge is the Master's lesson, never the
        // workshop's (`spec-items.md` §9.4). The screen says where to go rather
        // than pricing a rung it will not sell.
        if entry.tier == 1 {
            lines.append("")
            lines.append(lingo.localize("weapon.upgrade.not_learned", locale: locale))
            return lines.joined(separator: "\n")
        }

        // Next-tier preview.
        let nextTier = entry.tier + 1
        guard let nextStep = WeaponUpgradeCatalog.step(for: item.id, tier: nextTier) else {
            lines.append("")
            lines.append(lingo.localize("weapon.upgrade.max_tier", locale: locale))
            return lines.joined(separator: "\n")
        }
        let nextName = lingo.localize(ItemDisplay.nameKey(for: item, tier: nextTier), locale: locale)
        let arrow = lingo.localize("weapon.upgrade.delta_arrow", locale: locale)
        lines.append("")
        lines.append("\(arrow) \(icon) <b>\(nextName)</b>")
        let deltaLines = GearStatLines.deltas(from: currentStep.stats, to: nextStep.stats, lingo: lingo, locale: locale, prefix: "   ")
        lines.append(contentsOf: deltaLines)

        // Materials.
        lines.append("")
        lines.append("<b>" + lingo.localize("weapon.upgrade.recipe_header", locale: locale) + "</b>")
        for input in nextStep.inputs {
            let have = (invSnapshot[input.itemId, default: 0]) + (whSnapshot[input.itemId, default: 0])
            lines.append(RequirementLine.item(input.itemId, have: have, need: input.quantity,
                                              lingo: lingo, locale: locale))
        }

        // Player-level gate since 2026-10-04 (`spec-items.md` §9) — the label
        // the estate upgrade uses for the same gate, so the two screens cannot
        // drift into two words for it.
        lines.append("")
        lines.append(RequirementLine.render(
            label: lingo.localize("estate.upgrade.level_label", locale: locale),
            have: playerLevel, need: nextStep.requiredPlayerLevel, indent: ""))

        _ = userId  // currently unused but kept for symmetry with future per-user gates
        return lines.joined(separator: "\n")
    }

    /// Detail-screen keyboard. At max tier, only Back. Otherwise [🔨 Upgrade],
    /// the journal's «📌» and Back. The Upgrade button is always shown — the
    /// handler validates the level gate and materials and surfaces a modal
    /// alert on failure (so the player can read exactly what's missing instead
    /// of guessing why the button is greyed out). `pinned` is nil when the card
    /// prices no rung.
    fileprivate func weaponUpgradeKeyboard(canUpgrade: Bool, tier: Int, pinned: Bool?, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if canUpgrade {
            let upgrade = lingo.localize("weapon.upgrade.button.confirm", locale: locale)
            rows.append([TGInlineKeyboardButton(text: upgrade, callbackData: EstateController.weaponUpgradeConfirmPrefix + "\(tier)")])
        }
        if let pinned {
            rows.append(RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "weapon:upgrade:pin", lingo: lingo, locale: locale))
        }
        let back = lingo.localize("workshop.detail.button.back", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:home:workshop")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    // MARK: - Bag upgrade views (Phase 5.3d)

    /// Detail body for the `[🎒 Upgrade bag]` button. Shows the current bag
    /// tier name + capacity, then the next-tier preview block: tier name,
    /// capacity delta, estate-tier requirement, and a `📜 Materials` list
    /// pulled from the combined inventory + warehouse pool.
    fileprivate func renderBagUpgrade(
        session: User,
        invSnapshot: [String: Int],
        whSnapshot: [String: Int],
        lingo: Lingo,
        locale: String
    ) -> String {
        let title = lingo.localize("bag.upgrade.title", locale: locale)
        let currentTier = session.bagTier
        let currentName = lingo.localize("bag.tier.\(currentTier).name", locale: locale)
        let currentCapacity = BagCatalog.capForTier(currentTier)

        var lines: [String] = ["<b>\(title)</b>", "", lingo.localize("bag.upgrade.current_header", locale: locale, interpolations: [
            "tier": "\(currentTier)",
            "name": currentName,
            "capacity": "\(currentCapacity)"
        ])]

        guard let nextStep = BagCatalog.nextStep(from: currentTier) else {
            lines.append("")
            lines.append(lingo.localize("bag.upgrade.max_tier", locale: locale))
            return lines.joined(separator: "\n")
        }

        // Next-tier preview.
        let nextName = lingo.localize("bag.tier.\(nextStep.toTier).name", locale: locale)
        let arrow = lingo.localize("weapon.upgrade.delta_arrow", locale: locale)
        let delta = nextStep.capacity - currentCapacity
        lines.append("")
        lines.append("\(arrow) " + lingo.localize("bag.upgrade.next_header", locale: locale, interpolations: [
            "tier": "\(nextStep.toTier)",
            "name": nextName,
            "capacity": "\(nextStep.capacity)",
            "delta": "\(delta)"
        ]))

        // Estate-level gate. The weapon screen moved to the player level on
        // 2026-10-04, so this label is the bag's alone now.
        lines.append("")
        lines.append(RequirementLine.render(
            label: lingo.localize("upgrade.estate_level_label", locale: locale),
            have: session.estateLevel, need: nextStep.requiredEstateLevel, indent: ""))

        // Materials list.
        lines.append("")
        lines.append("<b>" + lingo.localize("bag.upgrade.recipe_header", locale: locale) + "</b>")
        for input in nextStep.inputs {
            let have = (invSnapshot[input.itemId, default: 0]) + (whSnapshot[input.itemId, default: 0])
            lines.append(RequirementLine.item(input.itemId, have: have, need: input.quantity,
                                              lingo: lingo, locale: locale))
        }

        return lines.joined(separator: "\n")
    }

    /// Detail-screen keyboard. At max tier, only Back. Otherwise [🧵 Sew], the
    /// journal's «📌» and Back. Same pattern as the weapon/estate upgrade screens.
    fileprivate func bagUpgradeKeyboard(canUpgrade: Bool, tier: Int, pinned: Bool?, lingo: Lingo, locale: String) -> TGInlineKeyboardMarkup {
        var rows: [[TGInlineKeyboardButton]] = []
        if canUpgrade {
            let upgrade = lingo.localize("bag.upgrade.button.confirm", locale: locale)
            rows.append([TGInlineKeyboardButton(text: upgrade, callbackData: EstateController.bagUpgradeConfirmPrefix + "\(tier)")])
        }
        if let pinned {
            rows.append(RecipeNoteDisplay.pinRow(pinned: pinned, callbackData: "bag:upgrade:pin", lingo: lingo, locale: locale))
        }
        let back = lingo.localize("workshop.detail.button.back", locale: locale)
        rows.append([TGInlineKeyboardButton(text: back, callbackData: "estate:home:workshop")])
        return TGInlineKeyboardMarkup(inlineKeyboard: rows)
    }

    /// Edit the source message in place — text or caption depending on
    /// whether the message is a photo (estate root may be artwork).
    /// `art` names the room whose picture the screen wears (`screenArt`).
    fileprivate static func editEstateMessage(message: TGMaybeInaccessibleMessage, text: String, inline: TGInlineKeyboardMarkup,
                                              art room: String? = nil, context: Context) async throws {
        if let room, let art = screenArt(for: room, estateLevel: context.session.estateLevel) {
            await editScreen(message, art: art, text: text, replyMarkup: inline, bot: context.bot)
        } else {
            await editScreen(message, text: text, replyMarkup: inline, bot: context.bot)
        }
    }
}
