//
//  BagCard.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 01.11.2026.
//
//  An item's card, and the six things its buttons do — ONE implementation for
//  both bags (2026-11-01, the owner's design): the bag at home, in town and on
//  the road (`InventoryController`, callbacks `inv:`), and the trail bag on a
//  walk (`ExplorationController`, callbacks `explore:`).
//
//  The card, drawn over the list it was opened from: the description, what a
//  dish restores — or that a raw one is an ingredient — then «🎒 У сумці: N»,
//  at the manor a food's «📦 На складі: N» (2026-12-19: the many-portion meal
//  counts the warehouse there, the bag first), and a taken job's ⚠️, BEFORE
//  any tap, because the many-portion meal acts without a question. Then the
//  buttons:
//    `eat:<id>`              «🍴 Зʼїсти» — one portion;
//    `eatn:<id>:<n>`         «До повної снаги (N)» / «Зʼїсти всі (N)» — `MealMath`,
//                            N asked again on the tap (a moved stack redraws);
//    `drop:<id>`             «🗑 Викинути 1» — the question first (2026-11-07, the
//                            players' ask; it acted at once until then, and the
//                            QUESTION inherited the name, so a card left in chat
//                            lands on the safe path);
//    `drop1ok:<id>:<held>`   its «🗑 Так, викинути» — one unit, and only while the
//                            bag holds what the question saw;
//    `dropall:<id>:<n>`      «🗑 Викинути всі (N)» — the question first;
//    `dropok:<id>:<n>`       its «🗑 Так, викинути» — only the count it named.
//  Gear never comes here: the workshop's «Розібрати» is the one place a piece is
//  destroyed, and the bag draws gear's own card.
//
//  Every unit a tap takes out of the bag is told to the walk in progress, if
//  there is one (`recordDeparture`): «Принесено» at the manor door nets out what
//  was eaten AND what was thrown away. Both bags report, so neither screen can
//  make the door overcount.
//

import Fluent
import Foundation
import Lingo
import SwiftTelegramBot

enum BagCard {

    /// Which bag a card belongs to: its callbacks' namespace, and where
    /// «🔙 До списку» goes back to.
    enum Route: Sendable {
        /// 🎒 Сумка at home, in town and on the road.
        case bag
        /// 🎒 Сумка on a walk.
        case trail

        var prefix: String {
            switch self {
            case .bag:   return "inv:"
            case .trail: return "explore:"
            }
        }

        func backData(for item: Item) -> String {
            switch self {
            case .bag:   return "inv:cat:\(item.type.rawValue)"
            case .trail: return "explore:items"
            }
        }

        /// Whose banner. The banner itself is the player's one status line,
        /// whichever controller posts it; the route's own keeps it readable.
        var controller: TGControllerBase {
            switch self {
            case .bag:   return Controllers.inventoryController
            case .trail: return Controllers.explorationController
            }
        }
    }

    typealias Screen = (text: String, markup: TGInlineKeyboardMarkup)

    // MARK: - The card

    /// The item's card, or nil when the bag holds none of it any more.
    static func render(_ item: Item, route: Route, context: Context) async throws -> Screen? {
        guard let userId = context.session.id else { return nil }
        let held = try await InventoryEntry.totalQuantity(of: item.id, for: userId, on: context.db)
        guard held > 0 else { return nil }
        let lingo = context.lingo, locale = context.session.locale
        let user = context.session
        let prefix = route.prefix

        let icon = item.icon.map { "\($0) " } ?? ""
        var lines = ["\(icon)<b>\(lingo.localize(item.nameKey, locale: locale))</b>"]
        if let descKey = item.descriptionKey {
            lines.append("")
            lines.append("<i>\(lingo.localize(descKey, locale: locale))</i>")
        }
        lines.append("")

        // A consumable says what it restores; one with no effect is a cooking
        // ingredient, and says so instead of carrying an «Зʼїсти» that could
        // only refuse (2026-11-01, the owner's pick).
        let consumable = VigorService.isConsumable(item)
        let edible = consumable && !item.effects.isEmpty
        // At the manor the meal button counts the warehouse too (2026-12-19),
        // and the card says how much lies there, so its N adds up.
        let stored = edible ? try await storedAtHome(item, route: route, context: context) : 0
        if edible {
            lines.append(effectLine(item, lingo: lingo, locale: locale))
            // The thrift on top of the King's ration (2026-12-22).
            if item.vigorThrift != nil, let noStack = RationDisplay.noStack(for: user, lingo: lingo) {
                lines.append(noStack)
            }
        } else if consumable {
            lines.append("🔥 " + lingo.localize("inventory.card.ingredient", locale: locale))
        }
        lines.append("🎒 " + lingo.localize("inventory.card.in_bag", locale: locale,
                                            interpolations: ["count": "\(held)"]))
        if stored > 0 {
            lines.append("📦 " + lingo.localize("inventory.card.in_storage", locale: locale,
                                                interpolations: ["count": "\(stored)"]))
        }
        lines.append(contentsOf: await QuestWarning.lines(itemId: item.id, for: user, on: context.db,
                                                          lingo: lingo, locale: locale))

        var rows: [[TGInlineKeyboardButton]] = []
        if edible, let actionKey = item.type.actionKey {
            var row = [TGInlineKeyboardButton(text: lingo.localize(actionKey, locale: locale),
                                              callbackData: "\(prefix)eat:\(item.id)")]
            if let bulk = bulk(for: item, held: held + stored, user: user) {
                row.append(TGInlineKeyboardButton(text: bulkLabel(bulk, lingo: lingo, locale: locale),
                                                  callbackData: "\(prefix)eatn:\(item.id):\(bulk.count)"))
            }
            rows.append(row)
        }
        // A recipe scroll — none ship since 2026-09-18, but the field and the
        // learn flow remain, and they are the bag's.
        if route == .bag, item.teachesRecipe != nil {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("inventory.action.learn", locale: locale),
                                                callbackData: "inv:use:\(item.id)")])
        }
        // Every discard asks first; a lone unit gets one «Викинути», the same
        // question as «Викинути 1».
        if held >= 2 {
            rows.append([
                TGInlineKeyboardButton(text: lingo.localize("inventory.action.drop_one", locale: locale),
                                       callbackData: "\(prefix)drop:\(item.id)"),
                TGInlineKeyboardButton(text: "🗑 " + lingo.localize("inventory.action.drop_all", locale: locale,
                                                                    interpolations: ["count": "\(held)"]),
                                       callbackData: "\(prefix)dropall:\(item.id):\(held)")
            ])
        } else {
            rows.append([TGInlineKeyboardButton(text: lingo.localize("inventory.action.drop", locale: locale),
                                                callbackData: "\(prefix)drop:\(item.id)")])
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("inventory.card.back", locale: locale),
                                            callbackData: route.backData(for: item))])
        return (lines.joined(separator: "\n"), TGInlineKeyboardMarkup(inlineKeyboard: rows))
    }

    /// «🍖 +72 Снаги · ❤️ +18 ОЗ» — read from the item's own `effects`, never
    /// typed, so a re-priced dish changes its card by itself.
    static func effectLine(_ item: Item, lingo: Lingo, locale: String) -> String {
        item.effects.map { effect -> String in
            switch effect {
            case .restoreVigor(let amount):
                return "🍖 " + lingo.localize("inventory.card.vigor", locale: locale, interpolations: ["amount": "\(amount)"])
            case .restoreHP(let amount):
                return "❤️ " + lingo.localize("inventory.card.hp", locale: locale, interpolations: ["amount": "\(amount)"])
            // A tincture's share, in the dish's own sentence: «🍖 +30% Снаги».
            case .restoreVigorPercent(let percent):
                return "🍖 " + lingo.localize("inventory.card.vigor", locale: locale, interpolations: ["amount": "\(percent)%"])
            case .restoreHPPercent(let percent):
                return "❤️ " + lingo.localize("inventory.card.hp", locale: locale, interpolations: ["amount": "\(percent)%"])
            case .sleepWard:
                return "🌸 " + lingo.localize("inventory.card.sleep_ward", locale: locale)
            case .vigorThrift(let percent, let seconds):
                return thriftLine(percent: percent, seconds: seconds, lingo: lingo, locale: locale)
            }
        }.joined(separator: " · ")
    }

    /// «🍖 Витрата снаги: −50% · 1год» — the one phrasing of Міцна настоянка
    /// чебрецю on a card, the card's own label for a drain.
    static func thriftLine(percent: Int, seconds: Int, lingo: Lingo, locale: String) -> String {
        "🍖 " + lingo.localize("fortune.effect.vigor_drain", locale: locale)
            + ": −\(percent)% · " + Countdown.format(seconds, lingo: lingo, locale: locale)
    }

    /// The many-portion button for this player and this stack, or nil.
    static func bulk(for item: Item, held: Int, user: User) -> MealMath.Bulk? {
        MealMath.bulk(vigor: user.vigor, maxVigor: user.maxVigor,
                      vigorPerPortion: VigorService.vigorPerPortion(of: item), held: held)
    }

    /// The warehouse's units of a food the home bag's card can also eat
    /// (2026-12-19, a player's ask; the owner's picks): at the manor only —
    /// not on a walk, on the road or in town (`HomeHaulScreen.atManor`, the
    /// haul button's own test), where the warehouse is out of reach — and 0 for
    /// anything but food. The many-portion button counts them after the bag
    /// (`MealMath.draw`); the single «Зʼїсти» never does.
    static func storedAtHome(_ item: Item, route: Route, context: Context) async throws -> Int {
        guard route == .bag, item.type == .food, let userId = context.session.id,
              try await HomeHaulScreen.atManor(context.session, on: context.db) else { return 0 }
        return try await WarehouseEntry.totalQuantity(of: item.id, for: userId, on: context.db)
    }

    /// Thrown inside a meal's payment to roll the bag's part back when the
    /// warehouse's cannot be paid.
    private struct MealShort: Error {}

    /// «🍴 До повної снаги (N)» or «🍴 Зʼїсти всі (N)» — the 🍴 in Swift,
    /// because Lingo drops a `%{}` that follows an emoji in its template.
    static func bulkLabel(_ bulk: MealMath.Bulk, lingo: Lingo, locale: String) -> String {
        switch bulk {
        case .toFull(let count):
            return "🍴 " + lingo.localize("inventory.action.eat_to_full", locale: locale, interpolations: ["count": "\(count)"])
        case .all(let count):
            return "🍴 " + lingo.localize("inventory.action.eat_all", locale: locale, interpolations: ["count": "\(count)"])
        }
    }

    /// «🥔 Картопля — викинути всі 6? Повернути не вийде.», a taken job's ⚠️
    /// under it, and «🗑 Так, викинути» carrying the count it names — the
    /// bag's as it stands now. Nil under two: there is no «all» to ask about.
    static func dropAllQuestion(_ item: Item, route: Route, context: Context) async throws -> Screen? {
        guard let userId = context.session.id else { return nil }
        let held = try await InventoryEntry.totalQuantity(of: item.id, for: userId, on: context.db)
        guard held >= 2 else { return nil }
        return await dropQuestion(item, key: "inventory.drop_all.question", held: held,
                                  yes: "dropok:\(item.id):\(held)", route: route, context: context)
    }

    /// «🥔 Картопля — викинути 1? Повернути не вийде.», the same screen for one
    /// unit, its yes carrying what the bag holds now. Nil when it holds none.
    static func dropOneQuestion(_ item: Item, route: Route, context: Context) async throws -> Screen? {
        guard let userId = context.session.id else { return nil }
        let held = try await InventoryEntry.totalQuantity(of: item.id, for: userId, on: context.db)
        guard held >= 1 else { return nil }
        return await dropQuestion(item, key: "inventory.drop_one.question", held: held,
                                  yes: "drop1ok:\(item.id):\(held)", route: route, context: context)
    }

    private static func dropQuestion(_ item: Item, key: String, held: Int, yes: String,
                                     route: Route, context: Context) async -> Screen {
        let lingo = context.lingo, locale = context.session.locale
        let name = (item.icon.map { "\($0) " } ?? "") + lingo.localize(item.nameKey, locale: locale)
        var lines = [lingo.localize(key, locale: locale, interpolations: ["item": name, "count": "\(held)"])]
        lines.append(contentsOf: await QuestWarning.lines(itemId: item.id, for: context.session, on: context.db,
                                                          lingo: lingo, locale: locale))
        let markup = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: lingo.localize("inventory.drop_all.confirm", locale: locale),
                                   callbackData: route.prefix + yes),
            TGInlineKeyboardButton(text: lingo.localize("inventory.drop_all.cancel", locale: locale),
                                   callbackData: "\(route.prefix)info:\(item.id)")
        ]])
        return (lines.joined(separator: "\n"), markup)
    }

    // MARK: - Gear's card

    /// The text of one gear copy's card — in the bag and in the warehouse alike
    /// (2026-11-01; it was the bag's `gearDetailCard`). Name (+tier for weapons),
    /// lore, the stats it grants at full condition (tier-aware; armour at its
    /// enchant level), and a condition block (durability, broken /
    /// dulled warning, enchant level). Mirrors the workshop recipe-detail layout.
    static func gearText(item: Item, state row: GearState, lingo: Lingo, locale: String) -> String {
        let name = lingo.localize(ItemDisplay.nameKey(for: item, tier: row.tier), locale: locale)
        let icon = ItemDisplay.rarityPrefix(for: item) + (item.icon.map { "\($0) " } ?? "")
        var header = "\(icon)<b>\(name)</b>"
        // «рівень 2», never a Latin «T2» (2026-11-01, the owner): the weapon's
        // rung is «рівень» on every Ukrainian screen.
        if WeaponUpgradeCatalog.isUpgradable(item.id) {
            header += " <i>(" + lingo.localize("inventory.detail.weapon_tier", locale: locale,
                                               interpolations: ["tier": "\(row.tier)"]) + ")</i>"
        }
        var lines: [String] = [header]

        if let descKey = ItemDisplay.descriptionKey(for: item, tier: row.tier) {
            lines.append("")
            lines.append("<i>\(lingo.localize(descKey, locale: locale))</i>")
        }

        // Stats at full condition (so the player sees the piece's real value).
        let s = EquipmentService.stats(ofItem: item.id, tier: row.tier, enchantLevel: row.enchantLevel)
        var statLines: [String] = []
        // Same six stats, in the same order, as `ItemCard` and `GearStats`
        // itself. HP was missing here until 2026-09-11, which hid the whole
        // Forester set's HP everywhere except the shop card the player saw
        // once before buying. `profile.health` rather than a new
        // `workshop.stats.hp`: a sixth duplicated pair is what produced the
        // Влучність / Точність split. Crit carries NO `%` — it is a rating
        // converted through a curve, so "+5%" is 4.2% at level 1 and 1.35% at
        // the cap.
        if s.attack   != 0 { statLines.append("   +\(s.attack) ⚔️ \(lingo.localize("workshop.stats.attack", locale: locale))") }
        if s.defense  != 0 { statLines.append("   +\(s.defense) 🛡 \(lingo.localize("workshop.stats.defense", locale: locale))") }
        if s.hp       != 0 { statLines.append("   +\(s.hp) ❤️ \(lingo.localize("profile.health", locale: locale))") }
        if s.crit     != 0 { statLines.append("   +\(s.crit) 💥 \(lingo.localize("workshop.stats.crit", locale: locale))") }
        if s.dodge    != 0 { statLines.append("   +\(s.dodge) 💨 \(lingo.localize("workshop.stats.dodge", locale: locale))") }
        if s.accuracy != 0 { statLines.append("   +\(s.accuracy) 🎯 \(lingo.localize("workshop.stats.accuracy", locale: locale))") }
        if !statLines.isEmpty {
            lines.append("")
            lines.append("<b>\(lingo.localize("workshop.detail.stats", locale: locale))</b>")
            lines.append(contentsOf: statLines)
        }

        // Condition — only durable gear (armor / weapon).
        let isArmor  = item.slot.map { GearConditionService.armorSlots.contains($0.rawValue) } == true
        let isWeapon = item.slot.map { GearConditionService.weaponSlots.contains($0.rawValue) } == true
        if isArmor || isWeapon {
            lines.append("")
            lines.append("<b>\(lingo.localize("inventory.detail.condition", locale: locale))</b>")
            lines.append("   ⚙️ \(lingo.localize("inventory.detail.durability", locale: locale)): \(row.durability)/\(row.maxDurability)")
            if row.durability <= 0 {
                lines.append("   \(lingo.localize(isWeapon ? "inventory.detail.weapon_dulled" : "inventory.detail.broken", locale: locale))")
            }
            if isArmor && row.enchantLevel > 0 {
                lines.append("   ✨ \(lingo.localize("inventory.detail.enchant", locale: locale)): +\(row.enchantLevel)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Banners

    /// «✅ Бенкет Намісника × 2 — +105 снаги (125/125), +36 ОЗ (96/98), 🍖 снага повна»:
    /// what the meal restored and where each pool stands now, «× N» only for
    /// more than one portion. Topping out is named, because Vigor has no
    /// passive regeneration: every point past full was paid for and lost.
    static func mealBanner(item: Item, eaten: Int, result: ConsumeResult, context: Context) -> String {
        let lingo = context.lingo, locale = context.session.locale, user = context.session
        var parts: [String] = []
        if result.vigorRestored > 0 {
            parts.append(lingo.localize("vigor.restored", locale: locale, interpolations: [
                "amount":  "\(result.vigorRestored)",
                "current": "\(user.vigor)",
                "max":     "\(user.maxVigor)"
            ]))
        }
        if result.hpRestored > 0 {
            parts.append(lingo.localize("hp.restored", locale: locale, interpolations: [
                "amount":  "\(result.hpRestored)",
                "current": "\(user.hp)",
                "max":     "\(user.effectiveMaxHp)"
            ]))
        }
        if result.thriftPercent > 0 {
            parts.append(lingo.localize("tincture.thrift.raised", locale: locale, interpolations: [
                "amount": "−\(result.thriftPercent)%",
                "time": Countdown.format(result.thriftSeconds, lingo: lingo, locale: locale)
            ]))
        }
        if result.wardRaised {
            // Сонна настоянка restores nothing, so whether the pools are full
            // has nothing to do with it.
            parts.append(lingo.localize("tincture.sleep.raised", locale: locale))
        } else {
            if user.vigor >= user.maxVigor {
                parts.append("🍖 " + lingo.localize("vigor.full", locale: locale))
            }
            if user.hp >= user.effectiveMaxHp {
                parts.append("❤️ " + lingo.localize("hp.full", locale: locale))
            }
        }
        let count = eaten > 1 ? " × \(eaten)" : ""
        return "✅ \(lingo.localize(item.nameKey, locale: locale))\(count) — " + parts.joined(separator: ", ")
    }

    /// «🗑 Викинуто: 🥔 Картопля × 6» — the 🗑 in Swift, ahead of the template.
    static func droppedBanner(item: Item, count: Int, context: Context) -> String {
        let locale = context.session.locale
        let name = (item.icon.map { "\($0) " } ?? "") + context.lingo.localize(item.nameKey, locale: locale)
        return "🗑 " + context.lingo.localize("inventory.dropped", locale: locale,
                                             interpolations: ["item": name, "count": "\(count)"])
    }

    // MARK: - The actions

    private static let verbs = ["eat:", "eatn:", "drop:", "drop1ok:", "dropall:", "dropok:"]

    /// True when `data` is one of the card's six verbs under `route`.
    static func isAction(_ data: String, route: Route) -> Bool {
        verbs.contains { data.hasPrefix(route.prefix + $0) }
    }

    /// The card after a tap — or, nothing of the item left, `list`: the list
    /// it was opened from. `statusLine` goes out as the banner under it.
    static func redraw(_ item: Item, route: Route, message: TGMaybeInaccessibleMessage, context: Context,
                       statusLine: String? = nil,
                       list: (Item) async throws -> Screen) async throws {
        let screen: Screen
        if let card = try await render(item, route: route, context: context) {
            screen = card
        } else {
            screen = try await list(item)
        }
        await editScreen(message, text: screen.text, replyMarkup: screen.markup, bot: context.bot)
        if let statusLine {
            await route.controller.postStatusBanner(statusLine, context: context)
        }
    }

    /// A tap on one of the card's six verbs (`isAction`). Refused while the
    /// governor holds the bag — the same modal as every other bag button.
    static func handle(_ data: String, query: TGCallbackQuery, message: TGMaybeInaccessibleMessage,
                       context: Context, route: Route,
                       list: (Item) async throws -> Screen) async throws -> Bool {
        let ack = TGAnswerCallbackQueryParams(callbackQueryId: query.id)
        if let run = try await InventoryController.passiveRun(holding: context.session, on: context.db) {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: InventoryController.passiveLockAlert(run, context: context),
                showAlert: true))
            return true
        }
        let prefix = route.prefix

        if data.hasPrefix(prefix + "eat:") {
            let itemId = String(data.dropFirst((prefix + "eat:").count))
            return try await eat(itemId: itemId, expected: nil, query: query, message: message,
                                 context: context, route: route, list: list)
        }
        if data.hasPrefix(prefix + "eatn:") {
            guard case let (itemId, count)? = idAndCount(data, prefix: prefix + "eatn:") else {
                _ = try? await context.bot.answerCallbackQuery(params: ack)
                return true
            }
            return try await eat(itemId: itemId, expected: count, query: query, message: message,
                                 context: context, route: route, list: list)
        }

        // The discards answer first: none of them refuses with a modal.
        _ = try? await context.bot.answerCallbackQuery(params: ack)

        if data.hasPrefix(prefix + "dropall:") {
            guard case let (itemId, _)? = idAndCount(data, prefix: prefix + "dropall:"),
                  let item = ItemCatalog.find(itemId), item.type != .gear else { return true }
            try await ask(dropAllQuestion(item, route: route, context: context),
                          item, route: route, message: message, context: context, list: list)
            return true
        }
        if data.hasPrefix(prefix + "dropok:") {
            guard case let (itemId, count)? = idAndCount(data, prefix: prefix + "dropok:"),
                  let item = ItemCatalog.find(itemId), item.type != .gear,
                  let userId = context.session.id else { return true }
            // Only the count the question named. A bag that holds a different
            // number by now gets the question again, with that number.
            let held = try await InventoryEntry.totalQuantity(of: itemId, for: userId, on: context.db)
            guard held == count else {
                try await ask(dropAllQuestion(item, route: route, context: context),
                              item, route: route, message: message, context: context, list: list)
                return true
            }
            try await drop(item, count: count, route: route, message: message, context: context, list: list)
            return true
        }
        if data.hasPrefix(prefix + "drop1ok:") {
            guard case let (itemId, seen)? = idAndCount(data, prefix: prefix + "drop1ok:"),
                  let item = ItemCatalog.find(itemId), item.type != .gear,
                  let userId = context.session.id else { return true }
            // One unit, out of the stack the question saw. A second quick tap on
            // «Так» finds the bag moved and takes nothing more, and so does a
            // question left in chat: the card, not the question, because a double
            // tap has already had what it asked for.
            let held = try await InventoryEntry.totalQuantity(of: itemId, for: userId, on: context.db)
            guard held == seen else {
                try await redraw(item, route: route, message: message, context: context, list: list)
                return true
            }
            try await drop(item, count: 1, route: route, message: message, context: context, list: list)
            return true
        }
        if data.hasPrefix(prefix + "drop:") {
            let itemId = String(data.dropFirst((prefix + "drop:").count))
            guard let item = ItemCatalog.find(itemId), item.type != .gear else { return true }
            try await ask(dropOneQuestion(item, route: route, context: context),
                          item, route: route, message: message, context: context, list: list)
            return true
        }
        return true
    }

    /// `<prefix><itemId>:<count>` → the pair. Item ids carry dots, never a
    /// colon, so the count is whatever follows the last one.
    static func idAndCount(_ data: String, prefix: String) -> (String, Int)? {
        let rest = data.dropFirst(prefix.count)
        guard let colon = rest.lastIndex(of: ":"),
              let count = Int(rest[rest.index(after: colon)...]), count > 0 else { return nil }
        let itemId = String(rest[..<colon])
        return itemId.isEmpty ? nil : (itemId, count)
    }

    /// One portion (`expected` nil), or the many-portion button's N. The N is
    /// asked again here: a stack or a pool that moved since the card was drawn
    /// (a meal in another window) redraws the card with the fresh number and
    /// eats nothing. Every portion goes through `VigorService.consume`, the
    /// single tap's own arithmetic. Answers late — a refusal is a modal — so a
    /// throw answers on its way out rather than spinning the button.
    private static func eat(itemId: String, expected: Int?, query: TGCallbackQuery,
                            message: TGMaybeInaccessibleMessage, context: Context, route: Route,
                            list: (Item) async throws -> Screen) async throws -> Bool {
        let ack = TGAnswerCallbackQueryParams(callbackQueryId: query.id)
        do {
            let user = context.session
            guard let item = ItemCatalog.find(itemId), VigorService.isConsumable(item), !item.effects.isEmpty,
                  let userId = user.id else {
                _ = try? await context.bot.answerCallbackQuery(params: ack)
                return true
            }
            let held = try await InventoryEntry.totalQuantity(of: itemId, for: userId, on: context.db)
            // The many-portion button counted the warehouse at the manor; the
            // single portion is the bag's.
            let stored = expected == nil ? 0 : try await storedAtHome(item, route: route, context: context)
            let portions: Int
            if let expected {
                guard let bulk = bulk(for: item, held: held + stored, user: user), bulk.count == expected else {
                    _ = try? await context.bot.answerCallbackQuery(params: ack)
                    try await redraw(item, route: route, message: message, context: context, list: list)
                    return true
                }
                portions = expected
            } else {
                guard held > 0 else {
                    _ = try? await context.bot.answerCallbackQuery(params: ack)
                    try await redraw(item, route: route, message: message, context: context, list: list)
                    return true
                }
                portions = 1
            }

            let before = (vigor: user.vigor, hp: user.hp, ward: user.sleepWard,
                          thriftPercent: user.vigorThriftPercent, thriftUntil: user.vigorThriftUntil)
            guard let meal = VigorService.consume(item, portions: portions, user: user) else {
                // A ward already up is the one refusal that is not about full
                // pools: «усе вже відновлено» would not be what happened.
                let wardUp = item.raisesSleepWard && user.sleepWard
                var text = context.lingo.localize(wardUp ? "tincture.sleep.already" : "consume.no_effect", locale: user.locale)
                if item.vigorThrift != nil, let left = user.vigorThriftSecondsRemaining() {
                    text = context.lingo.localize("tincture.thrift.already", locale: user.locale, interpolations: [
                        "name": context.lingo.localize(item.nameKey, locale: user.locale),
                        "time": Countdown.format(left, lingo: context.lingo, locale: user.locale)
                    ])
                }
                _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                    callbackQueryId: query.id, text: text, showAlert: true))
                return true
            }
            // The bag first, then the warehouse (`MealMath.draw`), in one
            // transaction: a warehouse that cannot pay its part rolls the bag's
            // back. The session is the cached `User`: a meal the stores cannot
            // pay for must not stay in it to be saved by the next tap.
            let draw = MealMath.draw(portions: meal.eaten, bag: held, stored: stored)
            var paid = draw.fromBag + draw.fromStored == meal.eaten
            if paid {
                do {
                    try await context.db.transaction { tx in
                        guard try await InventoryEntry.remove(itemId, quantity: draw.fromBag, from: user, on: tx),
                              try await WarehouseEntry.remove(itemId, quantity: draw.fromStored, from: user, on: tx)
                        else { throw MealShort() }
                    }
                } catch is MealShort {
                    paid = false
                }
            }
            guard paid else {
                user.vigor = before.vigor
                user.hp = before.hp
                user.sleepWard = before.ward
                user.vigorThriftPercent = before.thriftPercent
                user.vigorThriftUntil = before.thriftUntil
                _ = try? await context.bot.answerCallbackQuery(params: ack)
                try await redraw(item, route: route, message: message, context: context, list: list)
                return true
            }
            try await user.saveAndCache(in: context.db)
            await recordDeparture(itemId: itemId, eaten: draw.fromBag, dropped: 0, context: context)
            _ = try? await context.bot.answerCallbackQuery(params: ack)
            try await redraw(item, route: route, message: message, context: context,
                             statusLine: mealBanner(item: item, eaten: meal.eaten, result: meal.result, context: context),
                             list: list)
            return true
        } catch {
            _ = try? await context.bot.answerCallbackQuery(params: ack)
            throw error
        }
    }

    /// Takes `count` units out of the bag — all or none, `InventoryEntry.remove`
    /// — names them in the banner and redraws.
    private static func drop(_ item: Item, count: Int, route: Route, message: TGMaybeInaccessibleMessage,
                             context: Context, list: (Item) async throws -> Screen) async throws {
        var banner: String?
        if try await InventoryEntry.remove(item.id, quantity: count, from: context.session, on: context.db) {
            await recordDeparture(itemId: item.id, eaten: 0, dropped: count, context: context)
            banner = droppedBanner(item: item, count: count, context: context)
        }
        try await redraw(item, route: route, message: message, context: context, statusLine: banner, list: list)
    }

    /// Draws a discard question over the card; nil, nothing to ask about, the
    /// card or the list as they stand.
    private static func ask(_ question: Screen?, _ item: Item, route: Route, message: TGMaybeInaccessibleMessage,
                            context: Context, list: (Item) async throws -> Screen) async throws {
        if let question {
            await editScreen(message, text: question.text, replyMarkup: question.markup, bot: context.bot)
        } else {
            try await redraw(item, route: route, message: message, context: context, list: list)
        }
    }

    /// Tells the walk in progress what left the bag, so the manor door's
    /// «Принесено» nets it out. Best-effort, as a meal on the trail always
    /// was: the units are gone already, and a throw here would leave the tap
    /// unanswered. A row with no haul (a passive run, a walk begun before the
    /// haul existed) is left alone by `recordHaul`.
    private static func recordDeparture(itemId: String, eaten: Int, dropped: Int, context: Context) async {
        guard let state = try? await ExplorationState.current(for: context.session, on: context.db),
              state.haul != nil else { return }
        state.recordHaul { haul in
            haul.eat(itemId, quantity: eaten)
            haul.drop(itemId, quantity: dropped)
        }
        try? await state.save(on: context.db)
    }
}
