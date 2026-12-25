# The Compass — the last death's bag, found again on its km (2026-12-17)

**Status: DECIDED by two quizzes 2026-12-17, signed off the same day (the owner: «Так, підписую» — the list of §2.6 and the guide's
paragraph of §6 with it) and BUILT, committed (the commit after `aa63b39`), LIVE since 2026-12-17 23:44.** §2 holds the owner's decisions; §3 is how it plays, approved by the
sign-off; §6 the copy the sign-off took; §7 the price, the owner's and later; §9 what the build decided. The code says
`compass`; the player reads «🧭 Компас».

## 1. What was asked

The owner, 2026-12-17, continuing the donation menu: «Це "Компас". Суть в тому, що коли ти з Компасом вирушаєш у похід, він дає
можливість знайти свій втрачений лут з останньої смерті, на тому ж кілометрі де гравець його втратив минулого разу.»

**Against what was decided before.** The shelf of 2026-10-11 and the list of 2026-12-16 kept «buying back a bag after a death» off
sale: it buys the forest's risk. The Compass differs by the walk — the things must be reached again, on the km where they fell — and
GDD §14's «nothing sold for zlatnyks is unobtainable through gameplay» holds, because Сонна настоянка keeps a bag through a death for
silver. Shown to the owner before the first quiz; he picked the variant closest to a buy-back (§2.1) knowing it.

## 2. Decided (the owner, 2026-12-17, two quizzes)

1. **Every death leaves its bag on its km; the Compass is what finds it** — the owner's own description, picked over an insurance (a
   stash only for a death under a Compass) and over both. A Compass can therefore be bought AFTER the death it recovers from.
2. **One-time**: one Compass, one stash — picked over a hire of 1 / 7 / 30 days and over a Compass for good.
3. **The stash holds everything the death took**, gear with its own wear, enchant and tier — picked over a half and over gear alone.
4. **It is found on a step, with a button** («🧭 Компас тремтить: тут ваші речі»), the winter meetings' shape — picked over a fight
   with the beast that killed the player and over everything going into the bag by itself. **The owner's condition: a bag too full to
   take everything must be thought through from the start** — the player does not walk out with an empty bag.
5. **The Compass is spent when the player LEAVES the stash's km** (the owner's own answer): «він може знаходитись на ньому довго, кілька
   разів навіть відкривати список. Але як тільки він йде, все, схованка зникає, як і компас». What was not taken is gone.
   **Amended 2026-12-18** (the owner, asked «чи може гравець з компасом пройти повз?»): **only a stash the player OPENED** — walked past
   unopened, the Compass and the stash both stay, the stash for a later walk (picked over spending on the first thing taken, over a
   «🚶 Пройти повз» button and over leaving it as it was). `exploration_state.stash_opened` (`AddStashOpened`), set by «🎒 Відкрити
   схованку» or any take; `DeathStashPlan.spendsOnLeaving`, `DeathStashService.leave`.
6. **A full bag: the stash opens as a LIST** — read from §2.5's «відкривати список» (the quiz's own question went unanswered) and
   confirmed by the sign-off; picked over «take what fits» behind one button and over all or nothing.
7. **A death on a 🏕 passive run leaves a stash too, and a passive run never picks one up** — picked over picking up and over no stash.
8. **The death screen says nothing of the stash** — picked over naming the km and the Compass, and over naming the km alone.

## 3. How it plays (proposed — the sign-off approves this)

### 3.1 The stash

- **A death puts the bag on its km instead of destroying it**: the rows `DeathWipe.takes` (everything but what is worn and the class
  weapon) move into the player's stash, each with its `GearState`; the km is where the player fell — the walk's `stepsDeep` at the
  death, the passive report's `deathDepth`.
- **ONE stash a player: the last death's.** A new death that takes something replaces it, and the older one is gone. A death that takes
  nothing (an empty bag) leaves the stash as it was.
- **Сонна настоянка** keeps the bag through a death, as today: nothing moves, the stash stays as it was.
- **A death in a holiday's manor leaves no stash**: the manor has no km of the forest. The bag is lost there as today.
- **It does not age.** It waits until the next death that takes something, or until a Compass finds it (§3.4).
- **It lives in the funnel**: `InventoryEntry.wipeOnDeath` writes it — both deaths call it (`CLAUDE.md`: «put the next wipe in that
  function too») — told the km, or nil for the manor.

### 3.2 The Compass

- **Sold in the Chancellery**, as the Brychka and the Skakun are: «🧭 Компас · 🟡 N», a card, a question ending with the zlatnyks'
  `RequirementLine`, «✅ Купити», a banner. ONE transaction: the zlatnyks, the Compass, the purchase log; the yes carries the price and
  how many the player holds, so a double tap buys one.
- **A player may hold several**; one is spent per stash. The count is not a field of the cached `User`: it is raised by the purchase and
  lowered by the stash's end, each in one statement.
- **Not a bag item**: a death would take it. It is never in the bag, the warehouse, a trade or the market.
- **It walks with the player by itself**: a walk set out while the player holds one and a stash exists carries it. Nothing is asked at
  the edge, and nothing is spent unless the stash is found.

### 3.3 The forest edge

- **With a Compass and a stash**, one line: «🧭 Стрілка компаса тягне до 14-го км: там ваші речі.»
- **Without a Compass, nothing** — the death screen says nothing either (§2.8). The Chancellery's card and the guide tell of it (§5).

### 3.4 The find

- **The first step onto the stash's km** — deeper or homeward — while the player holds a Compass is the find: that step rolls no
  event of its own (no fight, no find), only the stash; the step's Vigor and the hunger tick are paid as on any step.
- **It is a message of its own** with [🎒 Відкрити схованку], its id on the walk's row (the winter meetings' shape): opening it edits that
  message into the list; the walk's keyboard stays as it is.
- **The list** (§2.6): one line a row — «🥩 Смажене м'ясо ×12 [Взяти]», a piece of gear with its wear «🛡 Куртка лісника 18/30
  [Взяти]» — and «📥 Взяти все, що влізе», with «вільно N» (`InventoryEntry.freeSlots`). [Взяти] takes as many units of the line as
  fit, no quantity asked; «Взяти все» takes the lines in the list's order, gear first, as many as fit. A line that will not fit at all
  answers with a modal naming the room.
- **The player may stay**: open the bag, eat, discard («🗑 Викинути», as on any walk), open the list again. Every button of the list
  asks that the walk still stands on the km and the stash is still the one it showed.
- **The fit check is the bag's own writer's** (`InventoryEntry.add`: units, the developer's bypass matching), and what is taken feeds
  `state.recordHaul` — the door's «Принесено:» names it.

### 3.5 Leaving the km

- **The next step, either way, ends it** (§2.5): the stash is deleted with whatever is left in it, the Compass is spent, the list's
  message loses its buttons and reads «🧭 Компас розсипався. Решту ліс лишив собі.» (only if something was left; «🧭 Компас розсипався.»
  if not). Then the step plays as usual. **Since 2026-12-18 only for a stash the player opened**: walked past unopened, the find's message
  reads «🧭 Ви пройшли повз схованку: компас лишився з вами, а речі чекають на тому ж місці.», and stepping back onto the km on the same
  walk finds it again. The find's own warning says both: «⚠️ Відкриєте схованку — компас послужить: щойно потім підете звідси, він
  розсиплеться. Не відкриєте — він лишиться з вами, а речі чекатимуть далі.»; the card ends «Служить він один раз: відкриєте схованку — і
  щойно підете з того місця, він розсиплеться.»
- **A restart between the find and the step** keeps it: the find's km and message id live on the walk's row.
- **A Compass is never spent without the find**: a walk that dies, turns home short of the km or never reaches it keeps it.

### 3.6 The passive run (§2.7)

A 🏕 run walks past a stash as if it were not there: it does not open it and does not spend a Compass. A death on it leaves a stash at
the report's `deathDepth`, which an active walk with a Compass finds.

## 4. What the build touches

- `treasury.json` → `{"id": "compass", "kind": "compass", "price": N}` (a priced entry, not a hire); `TreasuryKind.compass`.
- Tables: the stash (one a player: km, when) and its rows (item id, tier, quantity, `GearState`) — a player table in
  `WipeForRebalance.playerTables`; **its item ids join `LiveReferenceQuery.collect`** (a column that stores a content id, `CLAUDE.md`
  § `/reload`); the Compass count. Migrations that create tables only, no row rewritten.
- `InventoryEntry.wipeOnDeath` (the stash, §3.1), its two callers (the km; nil for the manor); `ExplorationService` (the step onto the
  km is the find, §3.4); `ExplorationState` (the find's km and message id); `ExplorationController` (the edge's line, the find, the
  list, the leaving); the Chancellery's card (`CapitalController+Compass.swift`).
- **The guide** (`spec-help.md`, «a change to a mechanic changes its page»): the death page says the bag stays on its km until the
  next death and that a Compass finds it — proposed below (§6), the owner's to strike — and the zlatnyks' and the palace's pages name
  the Compass. `help.start.body`'s «Смерть забирає все, що лежить у сумці» stays true.
- `spec-economy.md` §7b's block; `CLAUDE.md`'s death rule names the stash.
- Tests: a death's stash (both paths, the manor without one, the ward keeping it, a death with an empty bag keeping the old one), the
  fit check failing on purpose, the leaving, a restart in between, the double tap at the purchase.

## 5. Where the player learns of it

The Chancellery's card (§6) and the guide's death and zlatnyk pages. Not the death screen (§2.8), not the forest edge without a
Compass (§3.3).

**The count on the profile** (2026-12-19, the owner's quiz — «треба додати інформацію про те, скільки гравець має Компасів»): a
line under the zlatnyks, «🧭 2 компаси», the number then the noun as the silver and the zlatnyks read (`unit.compass`
.one/.few/.many), and only while the player holds one — the zlatnyks' own rule. Picked over the forest edge, the bag (with «not in
the bag, a death does not take them») and the Chancellery's list button, and over «🧭 Компасів: 2» and «🧭 Компас ×2»; shown with 0
was declined. Read from `users.compasses` through `CompassService.count`, as the zlatnyks are read; a failed read shows no line.

## 6. The copy — a DRAFT

- The list: «🧭 Компас · 🟡 N».
- The card: «Писар дістає зі скрині старий компас. Його стрілка показує не на північ, а туди, де ви востаннє впали в лісі: візьміть
  його в похід, і на тому кілометрі знайдете все, що там лишилося. Служить він один раз — щойно ви підете з того місця, розсиплеться.»
  · «🧭 Компасів у вас: N» · [🧭 Купити · 🟡 N] [⬅️ До канцелярії].
- The question: «Купити компас за N златників?» + `RequirementLine`; the banner «✅ Компас ваш · 🟡 −N, залишилось M.»
- The edge: «🧭 Стрілка компаса тягне до 14-го км: там ваші речі.»
- The find: «🧭 Компас тремтить: тут ваші речі.» [🎒 Відкрити схованку].
- The list's head: «🎒 Схованка · вільно в сумці 13» and its warning «Щойно ви підете звідси, компас розсиплеться, а решта лишиться
  лісу.»
- The leaving: «🧭 Компас розсипався. Решту ліс лишив собі.» / «🧭 Компас розсипався.»
- The guide's death page, a paragraph after the first: «Те, що забрала смерть, лежить на тому кілометрі, де ви впали, до наступної
  смерті. Знайти його можна з 🧭 Компасом із Канцелярії.»

## 7. The price — the owner's

**Decided 2026-12-17 (the owner's quiz): 20 🟡** (≈ 90 UAH to a player — exactly the smallest pack), the placeholder kept. For
scale: Сонна настоянка, the silver way to keep a bag, is 40 🪙 with a сон-трава and a horn.

## 8. Not in this spec

- A Compass hired by time or owned for good (§2.2); a stash guarded by the beast that killed the player (§2.4); a stash named on the
  death screen (§2.8); a stash a passive run picks up (§2.7).
- More than one stash, or stashes that age by time (§3.1, proposed).

## 9. As built (2026-12-17)

- **The data.** `treasury.json` → `{"id": "compass", "kind": "compass", "price": 20}` — the owner's price since 2026-12-17; `TreasuryKind.compass`
  (priced by the entry, not a hire). The schema stays v35.
- **The tables** (`CreateDeathStashes`, one transaction, no row rewritten): `death_stashes` (one a player: `km`), `death_stash_items`
  (item id, count, tier, durability, max, enchant — the `GearState`), `users.compasses` (`>= 0`, not a `User` field),
  `exploration_state.stash_offer_km` / `stash_offer_message_id`. Both stash tables are in `WipeForRebalance.playerTables`;
  `death_stash_items.item_id` is in `LiveReferenceQuery`.
- **The death.** `InventoryEntry.wipeOnDeath(for:km:on:)` — `km` has no default: `handleDeath` passes the walk's `stepsDeep` (nil in a
  manor), the 🏕 run's `applyDeath` its `km`. The stash is laid (`DeathStashService.lay`, replacing the older) and the rows deleted in
  ONE transaction; a warded death and an empty bag leave the older stash.
- **The find.** `ExplorationController+Compass.swift`: `compassKm` (the edge's line), `stashDue` (after `moveTo`, both step handlers —
  the stash first, the deer and the cub skipped on its step), `rollStep(stash:)` → `.stashFound` (first of all, active only),
  `offerStash` (its own message, `explore:stash:open:<km>`), `offerStashAfterFlee` (a flee landing on the km, the cub's shape),
  `closeStashOffer` (every step, a step back, the door: `DeathStashService.end` — the stash and one Compass in ONE transaction).
- **The list.** `DeathStashPlan` (ROIContent, pure): the order (gear, larger piles, id), «Взяти все» against the room, the buttons'
  data `explore:stash:t:<km>:<row>` (56 bytes at km 120). `DeathStashService.take` / `takeAll` move units with the row's state through
  `InventoryEntry.unitsThatFit` and `add(carrying:)`, each in ONE transaction; what moves feeds `state.recordHaul`. Up to 40 rows drawn.
- **The Chancellery.** `CapitalController+Compass.swift`: card («🧭 Компасів у вас: N»), question, `treasury:compass_ok:<price>:<held>`;
  `CompassService.buy` raises the count only from the held the question saw, then spends, then logs — ONE transaction; refused off
  the capital or on the road («Компас продають у Канцелярії, у столиці.»).
- **The guide.** The death page's paragraph (§6), the zlatnyks' page («І 🧭 Компас (🟡 {compassPrice}): …»), the palace's.
- **Decided in the build, not asked:** the step's own line «🧭 Стрілка компаса завмерла.» above the find's message, and the find's
  message carrying the list's warning «⚠️ Щойно ви підете звідси, компас розсиплеться, а решта лишиться лісу.» — a player who walks on
  without opening it loses the stash all the same, so the first message says so; a line of the list
  is a button named as the bag names the row (a piece with its wear and enchant, a pile with ×N), with the hint «Натисніть на річ, щоб
  покласти її в сумку.»; a take answers with a toast («Узято: 🥩 Смажене м'ясо ×12»), a full bag with a modal; the English «Compass».
  The edge's newcomer line (levels 1–3) wears 🧭 too — two lines with one icon there, until the owner says otherwise.
- **The review of 2026-12-17** (an independent read of the diff): a step tapped BEFORE the find appeared — several quick «Крок» —
  ended a stash the player never saw; such a step (its message id below the find's: a private chat shares one counter) now gets the
  find's lines again and moves nothing (`stashStepIsStale`). A second «Взяти все» on an emptied stash redraws instead of «немає місця».
  The stash's step skipping the cub's and the deer's find for that step stays as built (a delay, not a loss) — not asked.
- **Measured** (uk, UTF-16): the card 314 of 1,024, the list's text 153, the question 61, the edge's line 52, the modals 30 and 23.
- **Rehearsed** on a scratch Postgres 16 (2026-12-17, embedded binaries, a copy of the bot with no token): every migration on an empty database (108, 61 checks); the three unshipped ones (`AddWagonFastUntil`, `AddHorseFastUntil`, `CreateDeathStashes`) undone, five players seeded with horses, wagons, bags and zlatnyks, and applied again (68 checks: the rows untouched, the marks null, 0 Compasses); the scenarios through the real services — the stash on death, the ward, the manor, the replacing, the purchase and its double tap and rollback, the take against a full bag, «Взяти все», the end, the live check, the Skakun's hire, crossing and end notice; two mutants (an unspent Compass, a lost enchant) each caught twice.
- **The digest**: `records` `4c88a1938a958dbc` → `d58865724552e16d`, the content hash `410447a4` → `85e4988a`; tuning, spawns, quests and
  king unmoved. 818 tests (`DeathStashPlanTests` +6), `validate --strict` clean.
