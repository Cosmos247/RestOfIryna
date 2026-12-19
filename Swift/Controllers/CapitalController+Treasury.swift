//
//  CapitalController+Treasury.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 11.10.2026.
//
//  The palace's Treasury (2026-10-11): what zlatnyks buy, behind «🟡 Канцелярія»
//  (the player's name since the owner's rename the same night; the code keeps
//  `treasury`, as it keeps `tier` for «рівень» — and it is not the guild's
//  «🪙 Скарбниця», `guild.treasury.*`)
//  under the decree card. It opens in the palace's own bubble — every screen is
//  a caption edit of the palace photo, far under Telegram's 1,024 — and leads
//  back to it. The first version sold one thing, the class change
//  (`ClassChangeService`), on the owner's pick; the rename charters joined it
//  on 2026-12-16 (`CapitalController+Renames.swift`). The list and the prices
//  are `treasury.json`.
//
//  The screens, each from the owner's approved sample:
//  - the Treasury: the balance, where zlatnyks come from, one button per entry;
//  - the class change: the class now, the price as a `RequirementLine`, the
//    two other classes;
//  - the preview: every stat now → after, the weapon reforged, the techniques
//    renamed, and the price — computed by the purchase's own transformation;
//  - the purchase: a banner, and the Treasury redrawn with what is left.
//
//  Emoji stay out of the templates' text ahead of a placeholder (Lingo finds a
//  placeholder in UTF-16 and counts its offset in Characters); 🟡 travels in
//  the values or is prepended here.
//

import Fluent
import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

extension CapitalController {

    // MARK: - Dispatch

    /// Every `treasury:` callback, answered exactly once: a refusal is the
    /// modal, everything else an empty answer ahead of the redraw. A shape this
    /// build does not know — a button from a later or an earlier build — opens
    /// the Treasury, the screen every one of them belongs to.
    static func onTreasuryCallback(_ data: String, query: TGCallbackQuery, messageId: Int, isPhoto: Bool,
                                   context: Context) async throws {
        let ctrl = Controllers.capitalController
        let parts = data.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let verb = parts.count > 1 ? parts[1] : ""
        // `treasury:class_ok:<item>:<from>:<to>:<price>` since 2026-12-06 — the
        // class the preview started from and the price it quoted, so a preview
        // left in chat by the game before a wipe cannot spend the carried-over
        // zlatnyks on another character. The bare `<item>:<to>` of older
        // previews, and any mismatch, opens the class choice again.
        if verb == "class_ok", parts.count == 6, let price = Int(parts[5]) {
            try await ctrl.handleClassChange(itemId: parts[2], from: parts[3], to: parts[4], price: price, query: query,
                                             messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        // The rename charters' seal (2026-12-16) answers its own tap, as the
        // class change's does: a refusal is the modal.
        if verb == "rename_ok" {
            try await ctrl.handleRenameSeal(data, query: query, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        // The Brychka's hire (2026-12-17) answers its own tap, as the stable's does.
        if verb == "brychka_ok" {
            try await ctrl.handleBrychkaHire(data, query: query, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        // The Skakun's hire (2026-12-17, `spec-skakun.md`), the same way.
        if verb == "skakun_ok" {
            try await ctrl.handleSkakunHire(data, query: query, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        // The Compass's purchase (2026-12-17, `spec-compass.md`), the same way.
        if verb == "compass_ok" {
            try await ctrl.handleCompassBuy(data, query: query, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        if verb == "class_ok", parts.count >= 3 {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await ctrl.editToTreasuryItem(itemId: parts[2], messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        switch verb {
        case "back":
            try await ctrl.editToPalace(messageId: messageId, isPhoto: isPhoto, context: context)
        case "item" where parts.count == 3:
            try await ctrl.editToTreasuryItem(itemId: parts[2], messageId: messageId, isPhoto: isPhoto, context: context)
        case "class" where parts.count == 4:
            try await ctrl.editToClassPreview(itemId: parts[2], to: parts[3], messageId: messageId,
                                              isPhoto: isPhoto, context: context)
        // The rename charters (2026-12-16, `spec-chancellery.md`): the card's
        // «✏️ Вписати …» asks; the preview's «✏️ Інше …» draws the card back
        // first, so no seal is left under a question; «❌ Скасувати» under the
        // question takes that bubble, and the card stays as it is.
        case "rename_ask" where parts.count == 3:
            try await ctrl.openRenameQuestion(itemId: parts[2], redrawCard: false, screenMessageId: messageId,
                                              isPhoto: isPhoto, context: context)
        case "rename_again" where parts.count == 3:
            try await ctrl.openRenameQuestion(itemId: parts[2], redrawCard: true, screenMessageId: messageId,
                                              isPhoto: isPhoto, context: context)
        case "rename_cancel":
            await cancelQuestion(messageId: messageId, context: context)
        // The Brychka's lengths (2026-12-17, `spec-brychka.md`): each asks first.
        case "brychka_len" where parts.count == 3:
            if let index = Int(parts[2]) {
                try await ctrl.editToBrychkaQuestion(index: index, messageId: messageId, isPhoto: isPhoto, context: context)
            } else {
                try await ctrl.editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
            }
        // The Compass's question (2026-12-17, `spec-compass.md` §3.2).
        case "compass_buy":
            try await ctrl.editToCompassQuestion(messageId: messageId, isPhoto: isPhoto, context: context)
        // The Skakun's lengths (2026-12-17, `spec-skakun.md`): each asks first.
        case "skakun_len" where parts.count == 3:
            if let index = Int(parts[2]) {
                try await ctrl.editToSkakunQuestion(index: index, messageId: messageId, isPhoto: isPhoto, context: context)
            } else {
                try await ctrl.editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
            }
        default:
            try await ctrl.editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: - The Treasury

    /// «Як отримати златники — ⚙️ Налаштування → 💛 Донат.» The way there names
    /// the buttons by their own keys (2026-12-15): typed into the line, it would
    /// have kept «💛 Допомога грі» after the rename. The Chancellery's body and
    /// every shortage modal print this one line.
    static func howToGetZlatnyks(lingo: Lingo, locale: String) -> String {
        lingo.localize("treasury.how_to_get", locale: locale, interpolations: [
            "settings": lingo.localize("commands.settings", locale: locale),
            "support": lingo.localize("commands.support", locale: locale)])
    }

    /// The modal of every Chancellery purchase the balance cannot cover — the
    /// class change, the charters, the Brychka, the Skakun, the Compass: the
    /// count, then where zlatnyks are bought (2026-12-19, the owner: «треба
    /// додати на цей екран інформацію про те, де можна придбати златники»).
    /// About 80 UTF-16 units in Ukrainian, far under the alert's 200.
    static func zlatnykShortage(have: Int, need: Int, lingo: Lingo, locale: String) -> String {
        lingo.localize("treasury.err.not_enough", locale: locale,
                       interpolations: ["have": "\(have)", "need": "\(need)"])
            + "\n\n" + howToGetZlatnyks(lingo: lingo, locale: locale)
    }

    func editToTreasury(messageId: Int, isPhoto: Bool, context: Context) async throws {
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let screen = treasuryScreen(balance: balance, lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    /// The Treasury's text and buttons for a balance — no database, so a
    /// rehearsal can read the screen exactly as a player will.
    func treasuryScreen(balance: Int, lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let text = "<b>\(lingo.localize("treasury.title", locale: locale))</b>\n\n"
            + lingo.localize("treasury.body", locale: locale) + "\n\n"
            + "🟡 " + lingo.localize("treasury.balance", locale: locale, interpolations: ["balance": "\(balance)"]) + "\n"
            + Self.howToGetZlatnyks(lingo: lingo, locale: locale)
        // A hire is listed from its cheapest length — «🫏 Бричка · від 🟡 10»,
        // «🏇 Скакун · від 🟡 5» — and not at all while nothing prices it (2026-12-17).
        var rows: [[TGInlineKeyboardButton]] = TreasuryCatalog.items.compactMap { item in
            let price: String
            if let kind = TreasuryKind(rawValue: item.kind), kind.isHire {
                let offered = kind == .skakun ? SkakunCatalog.offered : BrychkaCatalog.offered
                guard offered, let cheapest = kind == .skakun ? SkakunCatalog.cheapest : BrychkaCatalog.cheapest else {
                    return nil
                }
                price = lingo.localize("treasury.price_from", locale: locale, interpolations: ["price": "🟡 \(cheapest)"])
            } else {
                price = "🟡 \(item.price)"
            }
            return [TGInlineKeyboardButton(text: lingo.localize(TreasuryCatalog.nameKey(item), locale: locale) + " · " + price,
                                           callbackData: "treasury:item:\(item.id)")]
        }
        rows.append([TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_palace", locale: locale),
                                            callbackData: "treasury:back")])
        return (text, rows)
    }

    /// An entry's card. A kind this build does not handle — content ahead of
    /// the binary, which the validator refuses — goes back to the list.
    func editToTreasuryItem(itemId: String, messageId: Int, isPhoto: Bool, context: Context) async throws {
        guard let item = TreasuryCatalog.find(itemId), let kind = TreasuryKind(rawValue: item.kind) else {
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        switch kind {
        case .classChange:
            try await editToClassChoice(item: item, messageId: messageId, isPhoto: isPhoto, context: context)
        case .nameChange, .estateNameChange:
            try await editToRenameCard(item: item, messageId: messageId, isPhoto: isPhoto, context: context)
        case .brychka:
            try await editToBrychkaCard(messageId: messageId, isPhoto: isPhoto, context: context)
        case .skakun:
            try await editToSkakunCard(messageId: messageId, isPhoto: isPhoto, context: context)
        case .compass:
            try await editToCompassCard(messageId: messageId, isPhoto: isPhoto, context: context)
        }
    }

    // MARK: - The class change

    func classLabel(_ cls: CharacterClass, lingo: Lingo, locale: String) -> String {
        "\(cls.icon()) " + lingo.localize("registration.class.\(cls.rawValue)", locale: locale)
    }

    private func editToClassChoice(item: TreasuryItemDTO, messageId: Int, isPhoto: Bool, context: Context) async throws {
        let current = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        let balance = (try? await ZlatnykService.balance(of: context.session.requireID(), on: context.db)) ?? 0
        let screen = classChoiceScreen(item: item, current: current, balance: balance,
                                       lingo: context.lingo, locale: context.session.locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    func classChoiceScreen(item: TreasuryItemDTO, current: CharacterClass, balance: Int, lingo: Lingo,
                           locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let text = "<b>\(lingo.localize(TreasuryCatalog.nameKey(item), locale: locale))</b>\n\n"
            + lingo.localize("treasury.class.body", locale: locale) + "\n\n"
            + lingo.localize("treasury.class.current", locale: locale,
                             interpolations: ["class": classLabel(current, lingo: lingo, locale: locale)]) + "\n"
            + lingo.localize("treasury.price_label", locale: locale) + "\n"
            + RequirementLine.render(label: "🟡 " + lingo.localize("treasury.zlatnyks_label", locale: locale),
                                     have: balance, need: item.price) + "\n\n"
            + lingo.localize("treasury.class.choose", locale: locale)
        let choices = CharacterClass.allCases.filter { $0 != current }.map { cls in
            TGInlineKeyboardButton(text: classLabel(cls, lingo: lingo, locale: locale),
                                   callbackData: "treasury:class:\(item.id):\(cls.rawValue)")
        }
        let rows = [choices, [TGInlineKeyboardButton(text: lingo.localize("treasury.button.back_to_treasury", locale: locale),
                                                     callbackData: "treasury:open")]]
        return (text, rows)
    }

    /// «Now → after» for one class, from `ClassChangeService.preview` — the
    /// purchase's own transformation run on a stand-in, so the screen cannot
    /// quote a number the purchase then disagrees with. Shown whatever the
    /// balance: looking is free, and the confirm refuses with the shortage.
    private func editToClassPreview(itemId: String, to raw: String, messageId: Int, isPhoto: Bool,
                                    context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        guard let item = TreasuryCatalog.find(itemId), TreasuryKind(rawValue: item.kind) == .classChange,
              let target = CharacterClass(rawValue: raw),
              target.rawValue != context.session.characterClass else {
            try await editToTreasuryItem(itemId: itemId, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        let preview = try await ClassChangeService.preview(context.session, to: target, on: context.db)
        let screen = classPreviewScreen(item: item, preview: preview, lingo: lingo, locale: locale)
        await editTreasuryScreen(screen.text, rows: screen.rows, messageId: messageId, isPhoto: isPhoto, context: context)
    }

    func classPreviewScreen(item: TreasuryItemDTO, preview: ClassChangeService.Preview, lingo: Lingo,
                            locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let from = classLabel(preview.from, lingo: lingo, locale: locale)
        let to = classLabel(preview.to, lingo: lingo, locale: locale)
        func stat(_ icon: String, _ key: String, _ before: Int, _ after: Int) -> String {
            "\(icon) " + lingo.localize(key, locale: locale) + ": \(before) → \(after)"
        }
        var lines = [
            "<b>📜 \(from) → \(to)</b>",
            "",
            stat("❤️", "profile.health", preview.before.maxHp, preview.after.maxHp),
            stat("⚔️", "profile.attack", preview.before.attack, preview.after.attack),
            stat("🛡", "profile.defense", preview.before.defense, preview.after.defense),
            stat("🎯", "profile.accuracy", preview.before.accuracy, preview.after.accuracy),
            stat("💨", "profile.dodge", preview.before.dodge, preview.after.dodge),
            stat("💥", "profile.crit", preview.before.crit, preview.after.crit),
            ""
        ]
        if let weapon = preview.weapon {
            func named(_ itemId: String) -> String {
                guard let it = ItemCatalog.find(itemId) else { return itemId }
                let icon = it.icon.map { "\($0) " } ?? ""
                return icon + lingo.localize(ItemDisplay.nameKey(for: it, tier: weapon.tier), locale: locale)
                    + " \(weapon.durability)/\(weapon.maxDurability)"
            }
            lines.append(named(weapon.itemId) + " → " + named(preview.to.starterWeaponId))
        }
        for kind in preview.techniques {
            lines.append(lingo.localize(EstateController.techniqueNameKey(kind: kind, class: preview.from), locale: locale)
                         + " → "
                         + lingo.localize(EstateController.techniqueNameKey(kind: kind, class: preview.to), locale: locale))
        }
        lines.append("")
        lines.append(lingo.localize("treasury.class.confirm", locale: locale, interpolations: ["price": "🟡 \(item.price)"])
                     + " " + lingo.localize("treasury.class.undo.\(preview.from.rawValue)", locale: locale))
        let rows = [
            [TGInlineKeyboardButton(text: lingo.localize("treasury.button.change_class", locale: locale),
                                    callbackData: "treasury:class_ok:\(item.id):\(preview.from.rawValue):\(preview.to.rawValue):\(item.price)")],
            [TGInlineKeyboardButton(text: lingo.localize("treasury.button.pick_other", locale: locale),
                                    callbackData: "treasury:item:\(item.id)")]
        ]
        return (lines.joined(separator: "\n"), rows)
    }

    /// The «✅ Скріпити печаткою» tap. It names the entry, the class it was shown,
    /// the class the preview started from and the price it quoted, so a stale
    /// confirm cannot buy something else. A refusal is the tap's only answer, as
    /// a modal; an unexpected throw is answered before it is rethrown, so the
    /// button never spins.
    private func handleClassChange(itemId: String, from seenFrom: String, to raw: String, price: Int,
                                   query: TGCallbackQuery, messageId: Int,
                                   isPhoto: Bool, context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        func ack() async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
        }
        func alert(_ text: String) async {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(
                callbackQueryId: query.id, text: text, showAlert: true))
        }
        guard let item = TreasuryCatalog.find(itemId), TreasuryKind(rawValue: item.kind) == .classChange,
              let target = CharacterClass(rawValue: raw) else {
            await ack()
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        // Not the preview this character saw: another class to start from, or
        // another price. The same reading `perform` makes of the class.
        let current = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        guard seenFrom == current.rawValue, price == item.price else {
            await ack()
            // The second of a double tap finds the class already changed: the
            // first one's banner and screen stand, as `.sameClass` left them.
            guard current != target else { return }
            try await editToTreasuryItem(itemId: item.id, messageId: messageId, isPhoto: isPhoto, context: context)
            return
        }
        do {
            let outcome = try await ClassChangeService.perform(context.session, to: target, item: item, on: context.db)
            await ack()
            await postStatusBanner("✅ " + lingo.localize("treasury.class.done", locale: locale, interpolations: [
                "class": classLabel(outcome.to, lingo: lingo, locale: locale),
                "paid": "🟡 −\(item.price)",
                "balance": "\(outcome.balanceAfter)"
            ]), context: context)
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
        } catch ClassChangeService.Refusal.notEnough(let have, let need) {
            await alert(CapitalController.zlatnykShortage(have: have, need: need, lingo: lingo, locale: locale))
        } catch ClassChangeService.Refusal.inDuel {
            await alert(lingo.localize("treasury.err.in_duel", locale: locale))
        } catch ClassChangeService.Refusal.sameClass {
            // A second tap after the first committed: the banner has said it.
            await ack()
            try await editToTreasury(messageId: messageId, isPhoto: isPhoto, context: context)
        } catch {
            await ack()
            throw error
        }
    }

    // MARK: - Drawing

    func editTreasuryScreen(_ text: String, rows: [[TGInlineKeyboardButton]], messageId: Int, isPhoto: Bool,
                                    context: Context) async {
        await editScreen(chatId: .chat(context.session.telegramId), messageId: messageId, isPhoto: isPhoto,
                         text: text, replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: rows), bot: context.bot)
    }
}
