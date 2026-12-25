//
//  GovernorCard.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 22.12.2026.
//
//  «📜 Картка намісника» — a player's card in the players' group, by the owner's
//  own sample (`spec-chat-bot.md` §3.2). Drawing only: the chat bot reads the
//  row and hands the words in, so a test can draw the card from the real copy.
//

public struct GovernorCard: Sendable {
    /// `(key, values)` → the line in the card's language.
    public typealias Words = (_ key: String, _ values: [String: String]) -> String

    public var nickname: String
    /// "f" for a woman; anything else reads as the game's default, a man.
    public var gender: String?
    public var characterClass: String?
    public var level: Int
    public var estateName: String
    public var estateLevel: Int
    /// Emblem and name, or nil without a guild.
    public var guild: String?
    public var deepestKm: Int
    public var forestFalls: Int
    /// Given to them in the players' group.
    public var thanks: Int
    public var honor: Int
    public var leagueKey: String
    /// The place on the game's level board.
    public var place: Int
    public var darts: TavernTally
    public var dice: TavernTally

    public init(nickname: String, gender: String?, characterClass: String?, level: Int, estateName: String,
                estateLevel: Int, guild: String?, deepestKm: Int, forestFalls: Int, thanks: Int, honor: Int,
                leagueKey: String, place: Int, darts: TavernTally, dice: TavernTally) {
        self.nickname = nickname
        self.gender = gender
        self.characterClass = characterClass
        self.level = level
        self.estateName = estateName
        self.estateLevel = estateLevel
        self.guild = guild
        self.deepestKm = deepestKm
        self.forestFalls = forestFalls
        self.thanks = thanks
        self.honor = honor
        self.leagueKey = leagueKey
        self.place = place
        self.darts = darts
        self.dice = dice
    }

    /// The game's class icons (`CharacterClass.icon`).
    private static let classIcons = ["warrior": "⚔️", "archer": "🏹", "mage": "🔮"]

    /// The card in Ukrainian, HTML: the group speaks it, and all of it reads the
    /// card. Icons are put on here: Lingo drops a `%{…}` after a two-unit emoji.
    public func text(_ words: Words) -> String {
        func line(_ key: String, _ values: [String: String] = [:]) -> String {
            words("chatbot.card.\(key)", values)
        }
        func game(_ key: String, _ tally: TavernTally) -> String {
            line("\(key).\(UkrainianPlural.form(for: tally.wins).rawValue)",
                 ["count": "\(tally.wins)", "streak": "\(tally.bestStreak)"])
        }
        var who = "👤 <b>\(TelegramHTML.escaped(nickname))</b> · "
        if let characterClass, let icon = Self.classIcons[characterClass] {
            who += "\(icon) " + words("registration.class.\(characterClass)", [:]) + ", "
        }
        let member = guild.map { line("guild", ["guild": TelegramHTML.escaped($0)]) } ?? line("guild_none")
        return [
            "📜 <b>" + line(gender == "f" ? "title.f" : "title.m") + "</b>",
            who + line("level", ["level": "\(level)"]),
            "🏰 " + line("estate", ["name": TelegramHTML.escaped(estateName), "level": "\(estateLevel)"]),
            "🛡 " + member,
            "",
            "⚔️ <b>" + line("feats") + "</b>",
            "🌲 " + line("depth", ["km": "\(deepestKm)"]),
            "🦵 " + line("falls", ["count": "\(forestFalls)"]),
            "🤝 " + line("thanks", ["count": "\(thanks)"]),
            "🎖 " + line("honor", ["honor": "\(honor)", "league": words(leagueKey, [:])]),
            "🏆 " + line("place", ["place": "\(place)"]),
            "",
            "🍺 <b>" + line("tavern") + "</b>",
            "🎯 " + game("darts", darts),
            "🎲 " + game("dice", dice),
            "🪙 " + line("silver", ["won": "\(darts.silverWon + dice.silverWon)",
                                    "lost": "\(darts.silverLost + dice.silverLost)"]),
        ].joined(separator: "\n")
    }
}
