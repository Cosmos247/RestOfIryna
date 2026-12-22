//
//  RegistrationController.swift
//  RestOfIryna
//
//  Created by Maxim Lanskoy on 13.06.2025.
//  Maintained by Dmytro Ihnatyuhin from 17.04.2026.
//
//  Registration is a lore-driven flow (steps 0–7):
//    0 — language selection
//    1 — gender selection (inline buttons; drives feminitive text + estate art)
//    2 — Artanian welcome + name prompt (text input)
//    3 — class selection (inline buttons: a class opens its card in place,
//        «✅ Обрати» there is the choice and grants the starter weapon)
//    4 — King's Oath narrative (inline button "Set out for the estate")
//    5 — rabid-dog encounter on the road (tutorial combat — teaches the fight UI)
//    6 — estate naming (text input)
//    7 — done (user is on the main controller) — see `User.registrationDoneStep`
//

import Foundation
@preconcurrency import Lingo
import SwiftTelegramBot

// MARK: - Registration Controller Logic
final class Registration: TGControllerBase, @unchecked Sendable {
    typealias T = Registration

    // What a nickname or an estate name may contain is `PlayerNameRules`
    // (letters, digits, single spaces and an apostrophe inside a word);
    // anything else — emoji, punctuation, a button label — is refused, so
    // nobody submits a weird or button-sourced name.

    // MARK: - Controller Lifecycle
    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router[Commands.start.command()]     = onStart
            router.unmatched                     = unmatched
            router[.callback_query(data: nil)]   = Registration.onCallbackQuery
        }
        await processRouterForEachName(router)
    }

    /// `/start` mid-registration shows the step the player stands on — it no
    /// longer sends them back to the language (2026-12-16, the owner's pick).
    /// The reset cost a stuck newcomer everything walked so far, and a second
    /// pass through step 3 granted a second class weapon (or two classes'
    /// weapons); Telegram's own «Start» sends the command at any moment. The
    /// tutorial fight keeps its own `/start` (`CombatController.onStart`): the
    /// dog again at full HP, still step 5.
    public func onStart(context: Context) async throws -> Bool {
        try await showCurrentStep(context: context)
    }

    /// Settings wait for a character: `/settings` shows the current step again.
    override func openSettings(context: Context) async throws -> Bool {
        try await showCurrentStep(context: context)
    }

    /// There is no keyboard to give back before a character stands: `/menu`
    /// shows the current step again too.
    override func restoreKeyboard(context: Context) async throws {
        _ = try await showCurrentStep(context: context)
    }

    override func unmatched(context: Context) async throws -> Bool {
        guard let text = context.update.message?.text, !text.isEmpty else {
            return try await showCurrentStep(context: context)
        }
        // A global command is answered by its own handler: without this, `/help`
        // typed at a name step was also refused as a name (2026-12-06). The other
        // steps show their prompt again under the answer, as they always did.
        if [2, 6].contains(context.session.registrationStep),
           try await super.unmatched(context: context) == false { return false }

        switch context.session.registrationStep {
        case 2:
            return try await handleNicknameInput(context: context, text: text)
        case 6:
            return try await handleEstateNameInput(context: context, text: text)
        default:
            return try await showCurrentStep(context: context)
        }
    }

    /// Re-show the current registration step prompt — for stray text, and for a
    /// button of another step or of the old game (`onCallbackQuery`).
    fileprivate func showCurrentStep(context: Context) async throws -> Bool {
        switch context.session.registrationStep {
        case 1:
            try await promptGenderSelection(context: context)
        case 2:
            try await promptNickname(context: context)
        case 3:
            try await promptClassSelection(context: context)
        case 4:
            try await promptKingOath(context: context)
        case 5:
            try await promptJourneyDog(context: context)
        case 6:
            try await promptEstateName(context: context)
        default:
            try await showLanguageSelection(context: context)
        }
        return true
    }

    override public func generateControllerKB(session: User, lingo: Lingo) -> TGReplyMarkup? {
        return TGReplyMarkup.replyKeyboardRemove(TGReplyKeyboardRemove(removeKeyboard: true))
    }

    // MARK: - Step 0: Language Selection

    private func showLanguageSelection(context: Context) async throws {
        // The Telegram name is whatever the player typed into Telegram, so it
        // is escaped: «<🌷RILENX🌷>» printed raw made Telegram refuse this
        // message, and the throw skipped the language picker below — nine
        // `/start`s on step 0 (2026-10-13 → 10-15).
        let tgName = TelegramHTML.escaped(context.session.firstName ?? context.session.name)
        // Strip any leftover reply keyboard so button labels can't be typed as
        // nicknames or estate names later in the flow.
        let removeKB = TGReplyMarkup.replyKeyboardRemove(TGReplyKeyboardRemove(removeKeyboard: true))
        try await context.bot.sendMessage(session: context.session, text: "👋 Welcome, \(tgName)!", parseMode: .html, replyMarkup: removeKB)

        var prompt = ""
        var inlineKeyboard: [[TGInlineKeyboardButton]] = []
        for locale in SupportedLocale.allCases {
            if !prompt.isEmpty { prompt.append("\n") }
            prompt.append("- \(context.lingo.localize("registration", locale: locale))")
            let langName = context.lingo.localize("lang.name", locale: locale)
            let button = TGInlineKeyboardButton(text: "\(locale.flag()) \(langName)", callbackData: "set_lang:\(locale.rawValue)")
            inlineKeyboard.append([button])
        }
        let markup = TGReplyMarkup.inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: inlineKeyboard))
        try await context.bot.sendMessage(session: context.session, text: prompt, parseMode: .html, replyMarkup: markup)
    }

    // MARK: - Step 1: Gender Selection

    /// Asked right after language and ahead of the name prompt so every later
    /// string (welcome included) can render the correct feminitive, and the
    /// estate reveal art can pick the matching gender. Mirrors the class-pick
    /// inline-button pattern.
    func promptGenderSelection(context: Context) async throws {
        let locale = context.session.locale
        let prompt = context.lingo.localize("registration.gender.prompt", locale: locale)

        var inlineKeyboard: [[TGInlineKeyboardButton]] = []
        for gender in CharacterGender.allCases {
            let name = context.lingo.localize("registration.gender.\(gender.rawValue)", locale: locale)
            let button = TGInlineKeyboardButton(text: "\(gender.icon()) \(name)", callbackData: "set_gender:\(gender.rawValue)")
            inlineKeyboard.append([button])
        }
        let markup = TGReplyMarkup.inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: inlineKeyboard))
        try await context.bot.sendMessage(session: context.session, text: prompt, parseMode: .html, replyMarkup: markup)
    }

    // MARK: - Step 2: Nickname (Artanian welcome)

    /// The welcome, then a plain «type it» line (2026-12-16, the owner's pick:
    /// 11 of the day's 30 unfinished accounts stood here, the first step that
    /// asks for typing after steps of buttons only). Under it a button with the
    /// Telegram profile's first name, when that passes the rule and nobody holds
    /// it; when somebody does, the line says so and what to add.
    func promptNickname(context: Context) async throws {
        let lingo = context.lingo, locale = context.session.locale
        let length = PlayerNameRules.nicknameLength
        var prompt = lingo.localize("registration.welcome", gender: context.session.gender, locale: locale)
            + "\n\n✏️ " + lingo.localize("registration.nickname.type_hint", locale: locale, interpolations: [
                "min": "\(length.lowerBound)", "max": "\(length.upperBound)"])
        var markup: TGReplyMarkup? = nil
        if let offer = PlayerNameRules.profileOffer(Self.profileFirstName(context)) {
            if try await NameService.isTaken(offer, except: context.session.id, on: context.db) {
                prompt += " " + lingo.localize("registration.nickname.tg_taken", locale: locale,
                                               interpolations: ["name": TelegramHTML.escaped(offer)])
            } else {
                markup = .inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: [[
                    TGInlineKeyboardButton(text: "✅ " + offer, callbackData: Self.profileNameCallback)
                ]]))
            }
        }
        try await context.bot.sendMessage(session: context.session, text: prompt, parseMode: .html, replyMarkup: markup)
    }

    /// «✅ <the profile's first name>» on the welcome (2026-12-16). The name is
    /// read again from the tap itself, never carried: it may not fit 64 bytes,
    /// and the tap is answered exactly as the same name typed would be.
    static let profileNameCallback = "reg:tg_name"

    /// The first name Telegram sends with this update — fresher than the one
    /// stored at the account's first contact — or the stored one.
    static func profileFirstName(_ context: Context) -> String? {
        context.update.callbackQuery?.from.firstName ?? context.update.message?.from?.firstName ?? context.session.firstName
    }

    /// «❌ Ім'я «Вовк» уже зайняте. Додайте до нього слово чи цифру, наприклад
    /// «Вовк 7».» (2026-12-16, the owner's words). A word or a digit, never an
    /// emoji or a joiner: the unique key reads past both (`spec-names.md` §4).
    /// The example builds on the name without its end emoji, which the rule
    /// would refuse after a digit. The one phrasing, for every place that
    /// refuses a nickname as taken.
    static func takenLine(_ name: String, lingo: Lingo, locale: String) -> String {
        lingo.localize("registration.nickname.taken", locale: locale, interpolations: [
            "name": TelegramHTML.escaped(name),
            "example": TelegramHTML.escaped(PlayerNameRules.coreName(name) + " 7")
        ])
    }

    private func handleNicknameInput(context: Context, text: String) async throws -> Bool {
        let name = PlayerNameRules.normalized(text)
        if let err = PlayerNameRules.violation(of: name, length: PlayerNameRules.nicknameLength) {
            let key: String
            switch err {
            case .edgeSpace:          key = "registration.nickname.edge_space"
            case .consecutiveSpaces:  key = "registration.nickname.consecutive_spaces"
            case .tooShort:           key = "registration.nickname.too_short"
            case .tooLong:            key = "registration.nickname.too_long"
            case .invalidCharacters:  key = "registration.nickname.invalid_chars"
            }
            Self.logRefusal("name", reason: key, text: name, context: context)
            let message = context.lingo.localize(key, locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: message)
            return true
        }
        // Nicknames are unique (2026-12-06, `spec-names.md` §4): one that reads
        // as another player's is refused.
        if try await NameService.isTaken(name, except: context.session.id, on: context.db) {
            Self.logRefusal("name", reason: "taken", text: name, context: context)
            let message = Self.takenLine(name, lingo: context.lingo, locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: message)
            return true
        }

        // The index is the judge (2026-12-06, `AddNicknameKey`): two registrations
        // in the same instant both pass the check above, and the second save is
        // refused. It is answered as the check would have. On ANY failed save the
        // session is put back as it was — it is the cached object itself, and the
        // next tap's save would otherwise write the refused name again.
        let before = (nickname: context.session.nickname, key: context.session.nicknameKey,
                      step: context.session.registrationStep, stepAt: context.session.registrationStepAt)
        context.session.setNickname(name)
        context.session.setRegistrationStep(3)
        do {
            try await context.session.saveAndCache(in: context.db)
        } catch {
            context.session.nickname = before.nickname
            context.session.nicknameKey = before.key
            context.session.registrationStep = before.step
            context.session.registrationStepAt = before.stepAt
            guard NameService.isTakenByIndex(error) else { throw error }
            Self.logRefusal("name", reason: "taken (index)", text: name, context: context)
            let message = Self.takenLine(name, lingo: context.lingo, locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: message)
            return true
        }
        try await promptClassSelection(context: context)
        return true
    }

    /// `[REG] <id> name refused (registration.nickname.invalid_chars): «…»`
    /// (2026-12-16): the 12-16 read could see where newcomers stopped, never
    /// why. The typed text is the name the player meant to show everyone, cut
    /// at 40 characters.
    static func logRefusal(_ what: String, reason: String, text: String, context: Context) {
        appState?.logger.info("[REG] \(context.session.telegramId) \(what) refused (\(reason)): «\(text.prefix(40))»")
    }

    // MARK: - Step 3: Class Selection

    private func promptClassSelection(context: Context) async throws {
        let screen = classListScreen(session: context.session, lingo: context.lingo)
        let markup = TGReplyMarkup.inlineKeyboardMarkup(TGInlineKeyboardMarkup(inlineKeyboard: screen.rows))
        try await context.bot.sendMessage(session: context.session, text: screen.text, parseMode: .html, replyMarkup: markup)
    }

    /// A class's button opens its card in the list's own message, and the
    /// card's «🔙 Назад» brings the list back there (2026-12-14, the owner:
    /// look at a class before choosing it). Only the card's «✅ Обрати» is the
    /// choice — the same `set_class:` the list's buttons were before.
    static let classCardPrefix = "reg:class_info:"
    static let classListCallback = "reg:class_list"

    /// The step's list: the welcome, each class with its description, the
    /// question and the hint. No database, so a rehearsal reads it as a player will.
    func classListScreen(session: User, lingo: Lingo) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let locale = session.locale
        let nickname = session.nickname ?? "?"

        let intro = lingo.localize("registration.name_accepted", gender: session.gender, locale: locale, interpolations: ["name": nickname])
        let prompt = lingo.localize("registration.class.prompt", locale: locale)

        var text = intro + "\n"
        var rows: [[TGInlineKeyboardButton]] = []

        for cls in CharacterClass.allCases {
            let name = lingo.localize("registration.class.\(cls.rawValue)", locale: locale)
            let desc = lingo.localize("registration.class.\(cls.rawValue).desc", locale: locale)
            text += "\n\(cls.icon()) <b>\(name)</b> — \(desc)"
            rows.append([TGInlineKeyboardButton(text: "\(cls.icon()) \(name)", callbackData: Self.classCardPrefix + cls.rawValue)])
        }

        text += "\n\n\(prompt)\n" + lingo.localize("registration.class.tap_hint", locale: locale)
        return (text, rows)
    }

    /// One class up close: its description, the class line it starts with
    /// (`tuning/progression.json` → `classes`), the starter weapon's own stats
    /// and the chance to escape a fight — every number read from the data,
    /// none typed. The techniques are left out on the owner's word (12-14).
    func classCardScreen(_ cls: CharacterClass, lingo: Lingo, locale: String) -> (text: String, rows: [[TGInlineKeyboardButton]]) {
        let name = lingo.localize("registration.class.\(cls.rawValue)", locale: locale)
        let desc = lingo.localize("registration.class.\(cls.rawValue).desc", locale: locale)
        let s = cls.startingStats
        func stat(_ icon: String, _ key: String, _ value: Int) -> String {
            "\(icon) " + lingo.localize(key, locale: locale) + ": \(value)"
        }
        var lines = [
            "\(cls.icon()) <b>\(name)</b>",
            desc.prefix(1).uppercased() + desc.dropFirst(),
            "",
            lingo.localize("registration.class.card.stats", locale: locale),
            stat("❤️", "profile.health", s.hp),
            stat("⚔️", "profile.attack", s.attack),
            stat("🛡", "profile.defense", s.defense),
            stat("🎯", "profile.accuracy", s.accuracy),
            stat("💨", "profile.dodge", s.dodge),
            stat("💥", "profile.crit", s.crit),
            ""
        ]
        // The weapon by its own icon and name, then what it adds — only the
        // stats it has, in the class line's order.
        if let weapon = ItemCatalog.find(cls.starterWeaponId) {
            let g = weapon.gearStats ?? GearStats()
            let pairs: [(icon: String, value: Int)] = [
                ("❤️", g.hp), ("⚔️", g.attack), ("🛡", g.defense),
                ("🎯", g.accuracy), ("💨", g.dodge), ("💥", g.crit)
            ]
            let adds = pairs.filter { $0.value != 0 }.map { "\($0.icon) +\($0.value)" }.joined(separator: " · ")
            let label = (weapon.icon.map { "\($0) " } ?? "") + lingo.localize(ItemDisplay.nameKey(for: weapon, tier: 1), locale: locale)
            lines.append(adds.isEmpty ? label : "\(label): \(adds)")
        }
        // 🏃 prepended in Swift: Lingo drops a `%{var}` after a multi-UTF-16 character.
        lines.append("🏃 " + lingo.localize("registration.class.card.flee", locale: locale, interpolations: [
            "chance": "\(CombatService.fleeChance(forClass: cls))"
        ]))
        let rows = [
            [TGInlineKeyboardButton(text: lingo.localize("registration.class.card.choose", locale: locale),
                                    callbackData: "set_class:\(cls.rawValue)")],
            [TGInlineKeyboardButton(text: lingo.localize("registration.class.card.back", locale: locale),
                                    callbackData: Self.classListCallback)]
        ]
        return (lines.joined(separator: "\n"), rows)
    }

    /// The card or the list, drawn over the message that was tapped. A message
    /// that will not take the edit (deleted, too old) gets the list sent
    /// afresh, so the step is never left without its buttons.
    fileprivate func redrawClassStep(_ data: String, message: TGMaybeInaccessibleMessage, context: Context) async throws {
        let screen: (text: String, rows: [[TGInlineKeyboardButton]])
        if data.hasPrefix(Self.classCardPrefix),
           let cls = CharacterClass(rawValue: String(data.dropFirst(Self.classCardPrefix.count))) {
            screen = classCardScreen(cls, lingo: context.lingo, locale: context.session.locale)
        } else {
            screen = classListScreen(session: context.session, lingo: context.lingo)
        }
        let drawn = await editScreen(message, text: screen.text,
                                     replyMarkup: TGInlineKeyboardMarkup(inlineKeyboard: screen.rows), bot: context.bot)
        if !drawn { try await promptClassSelection(context: context) }
    }

    // MARK: - Step 4: King's Oath

    func promptKingOath(context: Context) async throws {
        let locale = context.session.locale
        let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        let weapon = context.lingo.localize("registration.weapon.\(cls.rawValue)", locale: locale)
        let text = context.lingo.localize("registration.king_oath", gender: context.session.gender, locale: locale, interpolations: ["weapon": weapon])

        let buttonLabel = context.lingo.localize("registration.to_estate", locale: locale)
        let inline = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: buttonLabel, callbackData: "reg:to_estate")
        ]])
        let markup = TGReplyMarkup.inlineKeyboardMarkup(inline)

        // file_id cache via `sendCachedPhoto`; kept in chat (lore beat).
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/registration/kings_charter.jpg",
            caption: text,
            replyMarkup: markup,
            toUser: context.session,
            bot: context.bot
        )
    }

    // MARK: - Step 5: Journey & Rabid Dog

    func promptJourneyDog(context: Context) async throws {
        let locale = context.session.locale
        let text = context.lingo.localize("registration.journey_dog", locale: locale)
        let buttonLabel = context.lingo.localize("registration.fight_dog", locale: locale)
        let inline = TGInlineKeyboardMarkup(inlineKeyboard: [[
            TGInlineKeyboardButton(text: buttonLabel, callbackData: "reg:fight_dog")
        ]])
        let markup = TGReplyMarkup.inlineKeyboardMarkup(inline)

        let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        let gender = CharacterGender(rawValue: context.session.gender ?? "") ?? .male

        // Per-class + per-gender journey art (the player's first look at the
        // estate). file_id cache via `sendCachedPhoto`, kept in chat as a lore beat.
        _ = try await sendCachedPhoto(
            assetPath: "\(projectPath)/Assets/registration/\(cls.journeyImageName(gender: gender))",
            caption: text,
            replyMarkup: markup,
            toUser: context.session,
            bot: context.bot
        )
    }

    // MARK: - Step 6: Estate Name

    func promptEstateName(context: Context) async throws {
        let nickname = context.session.nickname ?? "?"
        let prompt = context.lingo.localize("registration.estate.prompt", locale: context.session.locale, interpolations: ["name": nickname])
        // Strip any leftover reply keyboard (combat buttons after the rabid-dog
        // fight) so the player can't tap a button label as their estate name.
        let removeKB = TGReplyMarkup.replyKeyboardRemove(TGReplyKeyboardRemove(removeKeyboard: true))
        // A plain «type it» line (2026-12-16, the owner's pick; no ready names).
        let length = PlayerNameRules.estateNameLength
        let hint = "\n\n✏️ " + context.lingo.localize("registration.estate.type_hint", locale: context.session.locale,
                                                        interpolations: ["min": "\(length.lowerBound)",
                                                                         "max": "\(length.upperBound)"])
        try await context.bot.sendMessage(session: context.session, text: prompt + hint, parseMode: .html, replyMarkup: removeKB)
    }

    private func handleEstateNameInput(context: Context, text: String) async throws -> Bool {
        let name = PlayerNameRules.normalized(text)
        if let err = PlayerNameRules.violation(of: name, length: PlayerNameRules.estateNameLength) {
            let key: String
            switch err {
            case .edgeSpace:          key = "registration.estate.edge_space"
            case .consecutiveSpaces:  key = "registration.estate.consecutive_spaces"
            case .tooShort:           key = "registration.estate.too_short"
            case .tooLong:            key = "registration.estate.too_long"
            case .invalidCharacters:  key = "registration.estate.invalid_chars"
            }
            Self.logRefusal("estate", reason: key, text: name, context: context)
            let message = context.lingo.localize(key, locale: context.session.locale)
            try await context.bot.sendMessage(session: context.session, text: message)
            return true
        }

        context.session.estateName = name
        try await completeRegistration(context: context)
        return true
    }

    // MARK: - Complete Registration

    private func completeRegistration(context: Context) async throws {
        let locale = context.session.locale
        let nickname = context.session.nickname ?? "?"
        let cls = CharacterClass(rawValue: context.session.characterClass ?? "") ?? .warrior
        let clsName = context.lingo.localize("registration.class.\(cls.rawValue)", locale: locale)
        let estate = context.session.estateName ?? "?"

        let complete = context.lingo.localize("registration.complete", locale: locale, interpolations: [
            "nickname": nickname,
            "class": "\(cls.icon()) \(clsName)",
            "estate": estate
        ])

        let mainController = Controllers.mainController
        context.session.routerName = mainController.routerName
        context.session.setRegistrationStep(User.registrationDoneStep)
        try await context.session.saveAndCache(in: context.db)

        // Phase 5.3c: no starter farm grant — the wooden hut has cleared no
        // land yet, and the first slot a player builds on opens at estate T2
        // (player L4), where they choose what to plant for themselves.
        //
        // What does stand is the hazel (2026-11-01, `spec-progression.md` §8):
        // the plot every estate starts with, in slot 1, planted the moment the
        // estate is named — and ripe, so the first visit has nuts to gather.
        // Best-effort: the plot list plants it whenever its slot is empty, so a
        // failure here costs only the moment and must not undo a registration
        // that is already saved.
        _ = try? await PlotService.plantGranted(for: context.session, on: context.db)

        // The zlatnyks a wipe carried over (2026-12-04, `spec-stars.md` §4.8):
        // onto the new row, and the watchman announces them. Best-effort: a
        // failure leaves the carry-over where it is, and the watchman's sweep
        // claims it a minute later (`StarShopService.claimAllCarryovers`).
        do {
            try await StarShopService.claimCarryover(for: context.session, on: context.db)
        } catch {
            appState?.logger.error("[STARS] carry-over claim failed for \(context.session.telegramId): \(error)")
        }

        // The welcome says where it stands, in the buttons' own words, so the
        // line cannot drift from the buttons it names. 🌳 is the plot's icon,
        // prepended in Swift — the house rule for a leading emoji.
        var welcome = complete
        if PlotCatalog.isGranted(.hazel) {
            let line = context.lingo.localize("registration.hazel", locale: locale, interpolations: [
                "estate": context.lingo.localize("commands.estate", locale: locale),
                "plot":   context.lingo.localize("estate.plot", locale: locale)
            ])
            welcome += "\n\n\(PlotCatalog.icon(for: .hazel)) \(line)"
        }
        // The Crown feeds the young estate (2026-12-22, `spec-ration.md`).
        if let ration = RationDisplay.welcome(for: context.session, lingo: context.lingo) {
            welcome += "\n\n" + ration
        }

        // Phase 5.2.1: starter Kitchen recipes (Baked Potato + Roasted Meat)
        // are always-available — gated through `RecipeCatalog.starterRecipeIds`
        // rather than via a `LearnedRecipe` row, so no per-player setup needed.

        try await mainController.showMainMenu(context: context, text: welcome)
        await sendRoyalCharter(context: context)
    }

    /// The King's first decree, as the scroll he has just handed over.
    ///
    /// There is no herald: step 4 of this very registration puts the player in
    /// front of the King, who gives them the charter and the weapon and ends
    /// with «Очистіть землю, збудуйте стіни». The chain is the rest of that
    /// sentence, so the first decree arrives as the scroll already in hand
    /// rather than as a stranger riding up to a gate the player just left.
    ///
    /// Best-effort: a failure here must not break a registration that has
    /// already been saved. The decree is waiting in the journal either way.
    private func sendRoyalCharter(context: Context) async {
        let locale = context.session.locale
        // `try?` on a function that also returns an Optional gives a double
        // Optional; flattened here so the guard reads as one question.
        let found = try? await KingService.standing(for: context.session, on: context.db)
        guard let standing = found ?? nil else { return }
        let text = "📜 <b>" + context.lingo.localize("king.charter.title", locale: locale) + "</b>\n\n"
            + context.lingo.localize("king.charter.body", locale: locale) + "\n\n"
            + KingCard.block(standing, for: context.session, lingo: context.lingo, locale: locale)
        _ = try? await context.bot.sendMessage(session: context.session, text: text, parseMode: .html)
    }
}

// MARK: - Callback Queries Processing
extension Registration {
    static func onCallbackQuery(context: Context) async throws -> Bool {
        guard let query = context.update.callbackQuery else { return false }
        guard let message = query.message else { return false }
        guard let data = query.data else { return false }

        // An old «💛 Донат» from before a wipe, tapped while registering
        // again (2026-12-04): answered by the shop, whose pre-checkout then
        // asks the player to finish registration first — never a spinning
        // button. Ahead of the strip below, which would leave the shop bare.
        // The guide goes the same way (2026-12-06): `/help` answers a newcomer too.
        // A developer's gift question (2026-12-19) too: a test account mid-registration.
        if data.hasPrefix(StarShopScreen.callbackPrefix) || data.hasPrefix(ReferralScreen.callbackPrefix)
            || data.hasPrefix(HelpScreen.callbackPrefix) || data.hasPrefix(GiftScreen.callbackPrefix) {
            return try await MainController.onCallbackQuery(context: context)
        }

        // A class's card, or «🔙 Назад» to the list (2026-12-14): drawn over the
        // tapped message, its buttons replaced rather than stripped. At its own
        // step only — anywhere else it falls through to the strip and the
        // current step below, as every other button of another step does.
        if data.hasPrefix(Registration.classCardPrefix) || data == Registration.classListCallback,
           context.session.registrationStep == 3 {
            _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))
            try await Controllers.registration.redrawClassStep(data, message: message, context: context)
            return true
        }

        // Strip the inline keyboard from the source message so its buttons can't be
        // re-clicked, but keep the message (text + artwork) in chat history — the
        // whole Artanian narrative should read as a scroll.
        let chatId = TGChatId.chat(message.chat.id)
        let emptyMarkup = TGInlineKeyboardMarkup(inlineKeyboard: [])
        let editParams = TGEditMessageReplyMarkupParams(
            chatId: chatId,
            messageId: message.messageId,
            replyMarkup: emptyMarkup
        )
        _ = try? await context.bot.editMessageReplyMarkup(params: editParams)
        _ = try? await context.bot.answerCallbackQuery(params: TGAnswerCallbackQueryParams(callbackQueryId: query.id))

        // Each button acts only at its own step (2026-12-06, the old-buttons
        // read). A prompt sent again — any text typed on a button step re-sends
        // it — leaves the earlier one's buttons live, and so does every chat
        // after a wipe: an old «бій із собакою» at step 0 used to register a
        // character with no name, class or weapon, an old class button past
        // step 3 granted a second class weapon, and the language picker of
        // ⚙️ Налаштування (`set_lang:` too) sent any step back to 1. A button
        // of another step, and any button of the old game, shows the step the
        // player is on instead — the first tap after a wipe is often one.
        let ownStep: Int?
        switch true {
        case data.starts(with: "set_lang:"):   ownStep = 0
        case data.starts(with: "set_gender:"): ownStep = 1
        case data.starts(with: "set_class:"):  ownStep = 3
        case data == "reg:to_estate":          ownStep = 4
        case data == "reg:fight_dog":          ownStep = 5
        case data == Registration.profileNameCallback: ownStep = 2
        default:                               ownStep = nil
        }
        guard let ownStep, ownStep == context.session.registrationStep else {
            return try await Controllers.registration.showCurrentStep(context: context)
        }

        // Language selection (step 0 → 1: gender)
        if data.starts(with: "set_lang:") {
            let locale = data.replacingOccurrences(of: "set_lang:", with: "")
            context.session.locale = locale
            context.session.setRegistrationStep(1)
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.registration.promptGenderSelection(context: context)
            return true
        }

        // Gender selection (step 1 → 2: name). Set before the welcome so every
        // later string renders the correct feminitive.
        if data.starts(with: "set_gender:") {
            let gender = data.replacingOccurrences(of: "set_gender:", with: "")
            context.session.gender = CharacterGender(rawValue: gender)?.rawValue ?? CharacterGender.male.rawValue
            context.session.setRegistrationStep(2)
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.registration.promptNickname(context: context)
            return true
        }

        // Class selection (step 3 → 4): applies stats + grants the class's starter weapon
        if data.starts(with: "set_class:") {
            let cls = data.replacingOccurrences(of: "set_class:", with: "")
            context.session.characterClass = cls
            if let charClass = CharacterClass(rawValue: cls) {
                context.session.applyStartingStats(for: charClass)
            }
            context.session.setRegistrationStep(4)
            try await context.session.saveAndCache(in: context.db)

            if let charClass = CharacterClass(rawValue: cls), let userId = context.session.id {
                try await InventoryEntry.add(charClass.starterWeaponId, quantity: 1, to: context.session, on: context.db)
                // Auto-equip the starter weapon so the King's Oath isn't a lie.
                if let weaponEntry = try await InventoryEntry.query(on: context.db)
                    .filter(\.$user.$id, .equal, userId)
                    .filter(\.$itemId, .equal, charClass.starterWeaponId)
                    .first() {
                    try await EquipmentService.equip(weaponEntry, for: context.session, on: context.db)
                }
            }

            try await Controllers.registration.promptKingOath(context: context)
            return true
        }

        // King's Oath → Set out for the estate (step 4 → 5)
        if data == "reg:to_estate" {
            context.session.setRegistrationStep(5)
            try await context.session.saveAndCache(in: context.db)
            try await Controllers.registration.promptJourneyDog(context: context)
            return true
        }

        // Rabid-dog encounter → Fight! Hand off to CombatController against
        // the tutorial rabid dog. Player stays at registrationStep = 5 until
        // victory; soft-retry on defeat / successful flee. Step → 6 happens
        // inside `Registration.handleCombatEnd(won: true)` after the fight.
        if data == "reg:fight_dog" {
            try await Controllers.registration.startDogFight(context: context)
            return true
        }

        // «✅ <the profile's first name>» (2026-12-16): the name Telegram sends
        // with this tap, answered exactly as the same name typed.
        if data == Registration.profileNameCallback {
            let typed = (query.from.firstName).trimmingCharacters(in: .whitespacesAndNewlines)
            return try await Controllers.registration.handleNicknameInput(context: context, text: typed)
        }

        return false
    }
}

// MARK: - Rabid Dog Fight Bridge

extension Registration {
    /// Begin the registration-step-5 combat against the tutorial rabid dog.
    /// The fight rides on the same `ExplorationState` row we use for normal
    /// expeditions (with `stepsDeep = 0`, combat fields populated) —
    /// `CombatController` detects the registration context via
    /// `session.registrationStep < User.registrationDoneStep` and routes back
    /// here on every end condition instead of falling into the exploration handoff.
    func startDogFight(context: Context) async throws {
        guard let dog = EnemyCatalog.find("enemy.rabid_dog") else { return }

        // Defensive: clear any leftover state row before stamping a fresh one.
        try await ExplorationState.end(for: context.session, on: context.db)

        let state = try await ExplorationState.begin(for: context.session, on: context.db)
        let uses = CombatService.initialUsesForUser(context.session)
        state.beginCombat(enemyId: dog.id, hp: dog.hp, specialAtkUses: uses.atk, specialDefUses: uses.def, superUses: uses.sup,
                          playerHP: context.session.hp)
        try await state.save(on: context.db)

        let combatCtrl = Controllers.combatController
        context.session.routerName = combatCtrl.routerName
        try await context.session.saveAndCache(in: context.db)

        try await combatCtrl.showCombat(context: context, state: state, enemy: dog, intro: true)
    }

    /// Called by `CombatController` once the registration-step-5 fight
    /// resolves. Victory advances to estate naming; defeat / flee soft-retries
    /// the rabid-dog prompt with full HP. The state row is deleted by the
    /// CombatController before this is invoked.
    static func handleCombatEnd(context: Context, won: Bool) async throws {
        let registration = Controllers.registration
        if won {
            context.session.setRegistrationStep(6)
            context.session.routerName = registration.routerName
            try await context.session.saveAndCache(in: context.db)
            try await registration.promptEstateName(context: context)
        } else {
            // Soft retry — full heal, re-show the rabid-dog prompt at step 5.
            context.session.hp = context.session.effectiveMaxHp
            context.session.setRegistrationStep(5)
            context.session.routerName = registration.routerName
            try await context.session.saveAndCache(in: context.db)
            let retryText = context.lingo.localize("registration.dog_retry", locale: context.session.locale)
            // Clear the combat reply keyboard before the rabid-dog photo
            // (the photo carries an inline button, so it can't also carry
            // ReplyKeyboardRemove on the same message).
            let removeKB = TGReplyMarkup.replyKeyboardRemove(TGReplyKeyboardRemove(removeKeyboard: true))
            try await context.bot.sendMessage(session: context.session, text: retryText, parseMode: .html, replyMarkup: removeKB)
            try await registration.promptJourneyDog(context: context)
        }
    }
}
