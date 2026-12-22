//
//  TelegramAPIError.swift
//  RestOfIryna
//
//  Moved out of `ScreenEdit.swift` on 22.12.2026, when the chat bot became a
//  second program over the same Telegram client.
//

import Foundation

/// A Telegram API refusal with the two fields worth branching on kept apart
/// from the prose.
///
/// Thrown by `HummingbirdTGClient` where a `BotError` used to be: the reason
/// the old one was useless is that it carried the code and the description
/// formatted INTO a multi-line human sentence, so the only way to act on a
/// refusal was to re-parse the log line the client had just printed.
public struct TelegramAPIError: Error, CustomStringConvertible {

    public let code: Int
    public let message: String

    public init(code: Int, message: String) {
        self.code = code
        self.message = message
    }

    public var description: String { "Telegram \(code): \(message)" }

    /// The edit was aimed at the wrong field — `editMessageText` at a message
    /// whose body is a caption, or the mirror case. Recoverable: the other
    /// field is the right one.
    public var isWrongEditField: Bool {
        return message.contains("there is no text in the message to edit")
            || message.contains("there is no caption in the message to edit")
    }

    /// The screen already shows exactly what was asked for. Not a failure —
    /// the player is looking at the intended content.
    public var isNotModified: Bool {
        return message.contains("message is not modified")
    }

    /// The message is already gone: deleted by the player, or by a sweeper
    /// that got there first.
    public var isGone: Bool {
        return message.contains("message to delete not found")
            || message.contains("message to edit not found")
            || message.contains("message can't be deleted")
    }

    /// A callback spinner answered after Telegram stopped caring.
    public var isStaleQuery: Bool {
        return message.contains("query is too old")
    }

    /// Refusals that say nothing a reader could act on: the screen is already
    /// right, or the thing being addressed no longer exists.
    public var isBenign: Bool { isNotModified || isGone || isStaleQuery }
}
