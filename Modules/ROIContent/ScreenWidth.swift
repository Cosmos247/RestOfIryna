//
//  ScreenWidth.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 19.12.2026.
//
//  A Telegram inline keyboard is exactly as wide as the message it hangs under,
//  so a text screen whose lines are all short cuts its buttons: «🍖 Їжа» over
//  «🌰 Лісові горіхи × 3» showed «🌰 Лісові горіхи × …» (a player's screenshots,
//  2026-12-19; the bag's categories, the Market, the trade, the guild's vault).
//  The owner picked the one rule for every screen over a second line of copy
//  on each: a text narrower than its widest row of buttons is widened
//  invisibly — a run of U+2800 at the end of its first line.
//
//  U+2800 (BRAILLE PATTERN BLANK) draws nothing and is not whitespace, so
//  Telegram keeps it where it would trim a space. Widths here are estimates in
//  «units» — a letter is 1, an emoji 2 — because no font is at hand on the
//  server: `fillersPerUnit` and `buttonPadding` are the two knobs a look at a
//  phone tunes. A photo's caption is never widened: its width is the picture's.
//
//  Foundation only, so `ScreenWidthTests` holds it without Telegram.
//

import Foundation

public enum ScreenWidth {

    /// The invisible character the run is made of.
    public static let filler: Character = "\u{2800}"

    /// A button's frame beyond its label, in units, each side together.
    static let buttonPadding = 3

    /// The widest a line is widened to. A phone's bubble holds about this much
    /// before it wraps, and a run carried past it would fall onto a line of its
    /// own — a blank line under the title. A row wider than this is cut on a
    /// phone whatever the text says.
    static let maxUnits = 38

    /// Fillers per unit of missing width: 1 until a phone says otherwise.
    static let fillersPerUnit = 1.0

    /// Telegram's cap on a message's text.
    static let messageLimit = 4096

    // MARK: - Measuring

    /// How wide a piece of plain text reads: 1 a character, 2 an emoji (a
    /// picture-default scalar, or one asking for picture presentation with
    /// U+FE0F, or a joined sequence — each is one `Character`).
    public static func units<S: StringProtocol>(_ text: S) -> Int {
        text.reduce(0) { sum, character in
            let scalars = character.unicodeScalars
            let emoji = scalars.count > 1 && scalars.contains { $0.value == 0xFE0F || $0.value == 0x200D }
                || scalars.contains { $0.properties.isEmojiPresentation }
            return sum + (emoji ? 2 : 1)
        }
    }

    /// The lines a player sees: the HTML's tags gone, its four entities read.
    public static func visibleLines(_ html: String) -> [String] {
        let bare = html.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
        return bare.components(separatedBy: "\n")
    }

    /// The width the widest row of buttons asks for: a row shares the bubble
    /// equally, so it needs as many times its longest label as it has buttons.
    public static func needed(rows: [[String]]) -> Int {
        rows.map { row in
            row.count * ((row.map { units($0) }.max() ?? 0) + buttonPadding)
        }.max() ?? 0
    }

    // MARK: - Widening

    /// `html` with its first line carried out to its buttons' width, or `html`
    /// as it was when it is wide enough already, has no buttons, or would pass
    /// Telegram's cap. A widened text measures wide enough, so widening twice
    /// adds nothing.
    public static func widened(_ html: String, rows: [[String]]) -> String {
        let need = Swift.min(needed(rows: rows), maxUnits)
        let lines = visibleLines(html)
        guard need > (lines.map { units($0) }.max() ?? 0) else { return html }
        let missing = need - units(lines.first ?? "")
        let count = Int((Double(missing) * fillersPerUnit).rounded(.up))
        guard count > 0, html.utf16.count + count <= messageLimit else { return html }
        let run = String(repeating: filler, count: count)
        guard let firstBreak = html.firstIndex(of: "\n") else { return html + run }
        var text = html
        text.insert(contentsOf: run, at: firstBreak)
        return text
    }
}
