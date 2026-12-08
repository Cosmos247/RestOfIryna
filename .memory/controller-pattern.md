# Controller Pattern

## Creating a New Controller

### 1. Define the Controller Class

```swift
final class MyController: TGControllerBase, @unchecked Sendable {
    typealias T = MyController
    
    override public func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            // Slash commands
            router[Commands.start.command()] = onStart
            
            // Localized button text (register all locale variants)
            let cancelLocales = Commands.cancel.buttonsForAllLocales(lingo: lingo)
            for button in cancelLocales { router[button.text] = onCancel }
            
            // Custom text commands
            router["mycommand"] = onMyCommand
            
            // Callback queries
            router[.callback_query(data: nil)] = MyController.onCallbackQuery
            
            // Catch-all for unmatched input
            router.unmatched = unmatched
        }
        await processRouterForEachName(router)
    }
}
```

### 2. Register in AllControllers.swift

```swift
static let myController = MyController(routerName: "mycontroller")
static let all: [TGControllerBase] = [
    registration, mainController, settingsController, myController
]
```

### 3. Transition Between Controllers

```swift
// From any handler:
let targetController = Controllers.myController
context.session.routerName = targetController.routerName
try await context.session.saveAndCache(in: context.db)
// Optionally show the target controller's UI:
try await targetController.showSomething(context: context)
```

## Key Conventions

### Handler Signature
```swift
func handlerName(context: Context) async throws -> Bool
```
- Return `true` = update was handled
- Return `false` = not handled, try next path

### Keyboard Generation
Override `generateControllerKB(session:lingo:)` to define persistent reply keyboard.
Used by `/menu` to restore keyboards (`TGControllerBase.restoreKeyboard`, inside the per-user chain since 2026-12-08; overridden by the fight, the arena in a live duel, the walk and the registration, whose keyboard depends on more than the session), and by the bot-restart notice in `configure.swift` to redraw whichever keyboard the player had before downtime.

A controller can return `nil` if it owns no reply keyboard. `CombatController` used to do this (combat was inline-button driven) but since the 2026-05-27 reply-keyboard switch it returns the combat keyboard itself: `generateControllerKB` hands back the default (non-training) `[Attack][Defend]/[🪄 Techniques][Flee]` layout — used by refusals and the restart greeting — while the live round messages build the state-aware version (training swaps Flee for `[🚪 Exit]`) via `combatReplyKeyboard`. The combat keyboard replaces the player's previous one for the fight and is restored to the parent controller's keyboard on victory / flee / death.

**State-dependent keyboards are told, not asked.** `generateControllerKB` is
synchronous and has no database, so anything that depends on a row has to arrive as
a parameter — the pattern `CombatController` set (`combatReplyKeyboard(session:state:lingo:)`
swaps Flee for Exit in training) and `MainController` follows since 2026-09-10:
`mainKeyboard(session:lingo:traveling:)` lends the Explore slot to `↩️ Розвернутись`
while a trip is in flight, Explore being a dead key on the road anyway. Callers
holding the row pass true; the three async paths that can land mid-trip
(`showMainMenu`, `/menu`, the restart broadcast in `configure.swift`) query; the
`generateControllerKB` override keeps the resting layout. That last gap self-heals —
one tap on Estate or Capital re-sends the countdown banner, which knows.

**A refusal carries a keyboard.** `TGControllerBase.currentKeyboard(for:lingo:)`
returns the keyboard of the router the player is actually on, and every "you cannot
do that from here" notice sends it. A notice with no markup leaves whatever the last
message set, so a player whose keyboard has drifted keeps tapping buttons for a place
they are not in, with `/menu` the only way back. Better still, a guard re-renders the
screen that owns the state rather than only refusing: `guardInCombat` re-draws the
fight, so the mis-tap is also the tap that repairs the screen.

### Callback Queries
- Must be `static` methods (limitation of how they're registered)
- Always delete the inline keyboard message after processing
- Parse callback data with prefix matching: `data.starts(with: "prefix:")`
- Callback data budget: 64 bytes max (Telegram limit)
- **When a one-tap action becomes a two-step question, the QUESTION keeps the old callback
  and the WRITE gets the new one** (2026-09-17, `estate:plot:type:` → `estate:plot:build:`).
  Messages already sitting in chat history keep firing the old string forever, so whichever
  prefix they carry must be the harmless half. Both halves re-run the same guard function:
  a check only one of two paths performs is the one that gets forgotten.

### Unmatched Handler
Override `unmatched(context:)`. Call `super.unmatched(context:)` first — it returns `false` for global commands (/help, /terms, /paysupport) so they get handled by GlobalCommandsController instead, and answers `/menu` (and its older name `/buttons`) itself. It also answers `/settings` itself (`openSettings`, 2026-12-06: the menu and the router together, inside the per-user chain); a screen that must not be left by a command overrides it — the fight, a live duel, the registration. `/menu` is NOT in that list, so the screen handles it too (raised 2026-10-21, `TODO.md` → "Open").

The order inside it is fixed (2026-09-27): **open prompts first** (each `peekPending…` in
`EphemeralChatState` owns the next text), **then `answerStrayNumber(context:)`**, **then the
root re-render**. A bare number that reaches the second step was typed one tap early, before
[🪙 Купити] or [✏️ N]: the helper posts a `🔢` banner carrying `currentKeyboard` and the
screen stays where it was. Everything else still falls to the re-render, which is what
repairs a stale reply keyboard — except on a screen that renders inline only (the estate, the
bag), whose redraw carries no reply keyboard: there the third step is
`MainController.showMainMenu` (2026-10-21). Estate, Capital and Guild are the three controllers with
numeric prompts and the three that call it. A prompt that is still waiting for a BUTTON,
the warehouse direction picker, repeats itself in place with a hint
(`EstateController.remindWarehouseTransferDirection`) rather than falling through.

### Context Properties
- `context.session` — current User (via `properties["session"]`)
- `context.bot` — TGBot instance
- `context.db` — Database handle
- `context.lingo` — Lingo localizer
- `context.update` — raw TGUpdate
- `context.message` — shortcut to TGMessage
- `context.args` — Arguments parser
- `context.privateChat` — Bool
- `context.chatId` / `context.fromId` — Int64?

### Sending Messages
```swift
// Via context (uses chatId from update)
try await context.respond("text")

// Via bot (uses session's telegramId — preferred for controller logic)
try await context.bot.sendMessage(session: context.session, text: "text", parseMode: .html, replyMarkup: markup)
```

## Sending player-visible art

Every player-visible image goes through `sendCachedPhoto(...)` (`Swift/Helpers/PhotoCache.swift`) — the rule is in
`CLAUDE.md` → "Player-visible photos". The call (moved from `CLAUDE.md` 2026-12-05):

```swift
_ = try await sendCachedPhoto(
    assetPath: "\(projectPath)/Assets/capital/<id>.jpg",
    caption: text,
    replyMarkup: .inlineKeyboardMarkup(keyboard),
    toUser: context.session,
    bot: context.bot
)
```
