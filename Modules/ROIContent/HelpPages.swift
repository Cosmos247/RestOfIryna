//
//  HelpPages.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 06.12.2026.
//
//  The shape of the player's guide (`content/spec/spec-help.md`): which sections
//  stand on the menu, which topics stand behind a section, and every locale key
//  they print. The bot draws the screens from this list and the validator
//  requires the same list, so a page cannot open onto a raw key.
//
//  The words are in the locale files and the numbers in them are placeholders
//  filled by `HelpBook` (`ROISim`) from the live content — see there for why the
//  placeholder is `{name}` and not Lingo's `%{name}`.
//

import Foundation

public struct HelpSection: Sendable, Equatable {
    /// Names the section in the keys and in the buttons' callback data.
    public let id: String
    /// The topics behind it, in button order. Empty: the section is one screen.
    public let topics: [String]

    public init(_ id: String, _ topics: [String] = []) {
        self.id = id
        self.topics = topics
    }

    public var titleKey: String { "help.\(id).title" }
    public var bodyKey: String { "help.\(id).body" }
    public func titleKey(of topic: String) -> String { "help.\(id).\(topic).title" }
    public func bodyKey(of topic: String) -> String { "help.\(id).\(topic).body" }
}

public enum HelpPages {

    public static let menuTitleKey = "help.menu.title"
    public static let menuBodyKey = "help.menu.body"

    /// The menu, in button order — two to a row, the owner's pick of 2026-12-06.
    public static let sections: [HelpSection] = [
        HelpSection("start"),
        HelpSection("faq"),
        HelpSection("character", ["classes", "stats", "levels", "vigor", "hunger", "health", "name"]),
        HelpSection("forest", ["walk", "expedition", "finds", "death", "beasts"]),
        HelpSection("combat", ["moves", "flee", "techniques"]),
        HelpSection("gear", ["weapon", "armor", "improve", "wear", "bag", "warehouse"]),
        HelpSection("estate", ["levels", "plots", "kitchen", "workshop", "marks"]),
        HelpSection("capital", ["trader", "master", "tavern", "tarot", "tinctures", "stable", "palace"]),
        HelpSection("decrees", ["king", "jobs", "boards", "holidays"]),
        HelpSection("players", ["market", "trade", "arena", "guild", "friends"]),
        HelpSection("zlatnyks"),
        HelpSection("report")
    ]

    public static func section(_ id: String) -> HelpSection? {
        sections.first { $0.id == id }
    }

    /// The one body that names the governor, who is «намісник» or «намісниця» in
    /// `uk.json` (`.m` / `.f`), so it is read through the gender lookup.
    public static let genderedKeys: Set<String> = ["help.forest.expedition.body"]

    /// The templates of the rows built from the content: one creature, one hire
    /// length, one estate level.
    public enum Row: String, CaseIterable, Sendable {
        case price, food, passive, creature, set, enchant, estate, plot, tincture, hire, league, friend
        case kmRange = "km_range"
        case kmFrom = "km_from"
        case estateFirst = "estate_first"
        case plotLater = "plot_later"
        /// The King's ration under the Vigor prices, while there is one.
        case ration
        /// What an outgrown beast pays (`spec-bestiary.md` §17), while the rule
        /// is on: the rule itself under «✨ Рівні», and one line under the
        /// beasts, whose 📖 is the full XP.
        case outgrown
        case outgrownNote = "outgrown_note"
        /// Under the beasts too: the km beside a beast is its home, not its wall
        /// (`spec-bestiary.md` §18), while the rule is on.
        case roamingNote = "roaming_note"
        /// What a page of the estate's levels is called — in its title and on
        /// the arrows that lead to it (2026-12-19): «рівні 1–5», «рівень 6».
        case partLevels = "part_levels"
        case partLevel = "part_level"
        /// One level of the guild's house, and a task of its week (2026-12-27).
        case guildHouse = "guild_house"
        case guildTask = "guild_task"

        public var key: String { "help.row.\(rawValue)" }
    }

    /// Every key of the guide's own, for the validator. The keys its texts
    /// borrow — a button's name, a rule another screen prints — are not here:
    /// each belongs to its own screen, and `HelpTests` renders every page.
    public static var required: [String] {
        [menuTitleKey, menuBodyKey]
            + sections.flatMap { section in
                [section.titleKey, section.bodyKey]
                    + section.topics.flatMap { [section.titleKey(of: $0), section.bodyKey(of: $0)] }
            }
            + Row.allCases.map(\.key)
    }
}
