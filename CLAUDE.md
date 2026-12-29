# CLAUDE.md — ROI Project Reference

## Project Overview

**Rest Of Iryna (ROI)** is a massively-multiplayer medieval text RPG for Telegram, built in Swift. Players explore a wilderness plagued by rabies, build up an estate of production plots, battle beasts, band together in guilds and duel in the capital's arena. (The estate is an abstract slot-indexed plot list: **never propose the 30×30 spatial grid or territorial warfare again** — both are closed; `GDD.md` §11 is SUPERSEDED.)

- **Language:** Swift 6.2 (strict concurrency, `ExistentialAny`)
- **Platform:** developed on macOS 14+, **deployed on Linux/x86_64** — a Hetzner Cloud server (Ubuntu 24.04, pm2 `ROI`) since the
  move of 2026-12-15; the Raspberry Pi 5 ran it before, keeps the old game's database and runs the test bot. Telegram Bot, long polling
- **Database:** PostgreSQL 16 via Fluent ORM (the server's, 127.0.0.1:5432, `ArtaniaDB`); the Pi's PG15 on 5433 holds the old game
- **Target:** 1,000-3,000 concurrent players

## Key Documents

| File | Purpose |
|------|---------|
| `GDD.md` | Full game design — classes, vigor, exploration, combat, estates, economy |
| `README.md` | Stack overview, architecture diagram, setup guide, dev notes |
| `TODO.md` | Phased implementation tracker with progress markers |
| `Prompt.md` | Compact session primer — read this at session start |
| `content/spec/*.md` | The signed-off content specifications, one per feature (the list, with what each holds: `.memory/INDEX.md`) — the rules are below, under "Content and tuning are data" |
| `.memory/INDEX.md` | Project memory system index |
| `.memory/status.md` | What's implemented vs planned |

## Architecture (Router-Controller State Machine)

```
TGUpdate -> TGDispatcher -> Auth check -> SessionCache -> RouterStore.process(routerName)
                                                              |
                              RegistrationController  MainController  SettingsController  ...
```

Each user's `routerName` names the controller that gets the update; a controller transitions by setting `session.routerName` and calling `saveAndCache()`.

**The router is resolved INSIDE `RouterStore`'s per-user chain**, on the routerName as it
stands — never earlier: the SDK runs every update in its own `Task.detached`, so two quick
taps are both read before either has transitioned (`TGDispatcher`'s key is only a fallback;
`[ROUTE]` in the log measures the race).

**A refusal carries the keyboard of the router the player is actually on**
(`TGControllerBase.currentKeyboard(for:lingo:)`) — a notice sent with no markup leaves
whatever was last set. Better still, a guard re-renders the screen that owns the state
instead of only refusing, so the mis-tap is also what repairs it.

Why both, and the symptoms each fixed: `.memory/architecture.md`,
`.memory/controller-pattern.md`.

## Source Layout

Game code lives in `Swift/` (not `Sources/`). The content pipeline lives in `Modules/`
(also not `Sources/` — a `Sources/` directory would contradict the rule above).

```
Modules/
├── ROIContent/          # Foundation-only: content DTOs, loader, validator, live snapshot, EquipmentSlot
├── ROISim/              # The balance math itself + deterministic RNG + the simulator
├── ROITelegram/         # Shared by both bots: the HTTP client, `TelegramAPIError`, `PollWatchdog`, the `.env` reader
└── roi-content/         # CLI: `validate [--strict]` · `simulate [--runs N] [--seed S] [--strict]` · `spec <table>`
Tests/ROIContentTests/   # Fast tests — no Fluent/Postgres/Telegram in this graph
```

**The players' group has a bot of its own** (`spec-chat-bot.md`): `ChatBot/`, the product `ArtaniaChat`, its own token and process. It
reads only the view `chat_cards` and writes one table, `chat_thanks` (who thanked whom; a wipe keeps it). **Never add `@artania_gamebot` to a group** (a command there runs as a move in the
game). A migration that drops or retypes a column the view reads re-creates the view and its GRANT; so does a change to `LevelStanding`.

**The combat, progression and budget math lives in `ROISim`, not in the services.**
`CombatService`, `User`, `ItemBudget` and `VigorService` keep their whole public API and
delegate to `CombatMath` / `ProgressionMath` / `BudgetMath`. The direction matters: a
simulator that reimplements the maths measures the simulator, so the bot and
`roi-content simulate` execute the same lines. Add a new roll or curve THERE and expose
it through the façade — never as a second implementation beside it.

`Swift/configure.swift` carries `@_exported import ROIContent` / `ROISim`, so files under
`Swift/` use those types without their own import line.

```
Swift/
├── entrypoint.swift     # @main, calls configure()
├── configure.swift      # Bootstrap: DB, Lingo, Bot, Hummingbird (projectPath read from `ROI_PROJECT_PATH` env with dev-Mac fallback)
├── routes.swift         # RouterStore actor + per-user dispatch serialization
├── Controllers/         # Game screen controllers
├── Models/              # Fluent models + catalog façades (Item, Enemy, Recipe, … — data lives in content/data/*.json)
├── Migrations/          # DB migrations
├── Services/            # Domain services (pure where possible)
├── Telegram/            # Router engine + TG client
└── Helpers/             # TGControllerBase, SessionCache, ScreenEdit, PhotoCache, PollWatchdog, Countdown, Lingo ext, env, EphemeralChatState
```

Per-file annotations: `.memory/file-map.md` (canonical, updated per session).

`Localizations/` — `en.json`, `uk.json`. `Assets/` — the artwork (registration, estate, capital, travel, and
`events/<event>/` — a holiday's own art, sent from its `artFrom` to its close: `EventArt`).
`content/data/` — the game itself as JSON. `content/lore.md` — the world (families, zones, visual reference); `content/ads.md` —
ad texts for channels and chats (2026-12-05); `content/bestiary.md` and `recipes.md` are pre-rebalance reference docs, the bestiary one marked SUPERSEDED.

## Game and Content Rules

Each rule below states the imperative and the trap, then names the record that holds the
measurement behind it. **Never delete a "never do X" guard from this file** — auto-memory
files are not loaded each session, so a rule moved out of here goes invisible
(`feedback-docs-keep-the-rule`).

### Content and tuning are data

**Game content AND balance numbers are data, not code.** ALL of it — every roster, ladder, shop,
deck and quest pool, the King's decrees, the Training Ground, the rarities, the sets and the
foraging zones (the file list: `.memory/content-pipeline.md`) — lives in `content/data/*.json`;
the `*Catalog` types are façades over a validated snapshot loaded at boot. Adding content is a
JSON edit plus locale keys in both `en.json` and `uk.json` — never a Swift array edit.

The **tuning constants** live beside them in `content/data/tuning/` — seven tables
(`combat` · `vigor` · `exploration` · `progression` · `economy` · `time` · `budget`).
`CombatService.baseHitChance` and friends are computed `var`s over the snapshot, so **never
add a `static let` that reads a catalog or a tuning value** — it runs at type-init and traps
before `ContentBootstrap.load`.

`tuning/time.json` splits `gameTime` from `realTime`. A `gameTime` value is authored at scale 1
and **DIVIDED by `scale`** at the point of use, so a bigger scale means a faster game.
**`scale` is 1.0 since 2026-09-09** — game time is real time. **`realTime` never scales**:
Telegram's 24 h dice-delete window, the trade TTLs and the 12:00 rollover are protocol
constants, not balance knobs.

**Every equippable item is bounded by a stat budget.** `budget(itemLevel, slot, rarity)
= slotWeight · (6.0 + 1.5·itemLevel) · rarityBudget` in `tuning/budget.json`; an item's stats
ARE that budget spent at fixed exchange rates, and the validator refuses an overspend. An item that
respects it cannot move any stat's percentage — which is what makes adding items safe. Three consequences:
- `itemLevel` is NOT `tier`. Tier is a ladder rung (1–9 on the weapon ladder); item level is
  the budget input (1–40).
- **Never give anything a flat bonus — items OR techniques.** An enchant budgets at an ITEM LEVEL, set
  bonuses are capped against their members' budget, a Super stance multiplies the character's own stat:
  no flat number works at both ends, and `roi-content simulate` audits every lift.
- **A fixed percentage of a small thing fails the other way** — 4% of an item-level-1 piece is
  under one point of any stat. **Size a lift in item levels — the unit the rest of the game is
  measured in — never as a share of the piece alone.** Auto-memory
  `project-armour-enchant-ladder`.

**`/reload` hot-swaps content without a restart** (dev-only, `developerUsers`; `/content`
shows what is loaded). The order is the safety: **parse → validate → live-check → build
→ install**, with `install` the only infallible step and last, so a refused reload leaves
the running game untouched. `LiveReferenceCheck` refuses a bundle that would drop an id
live rows still point at — if you add a column that stores a content id, add it to
`LiveReferenceQuery.collect` or the hot swap will happily break it. **Lingo is NOT
reloaded**: new locale strings still need a restart.

**A key the validator REQUIRES is not a key anything renders.** `ContentValidator`'s
`requireKey` proves a string exists in both locales, never that a player can reach it.
**When you add a `requireKey`, name the screen that renders it**, and when a screen describes
a thing it must describe ALL of it: both lines are built from the data (every stream of a
level's `yield`, `descriptionKey`), so the mine's ore gets them free. Auto-memory
`project-plot-streams-and-dead-lore`.

**Content is specified before it is authored.** `content/spec/*.md` holds the signed-off
list, and content work follows it, never goes around it. Every number in a spec is printed by `swift run roi-content spec
<progression|gates|bestiary|items|sets|economy|opening|king|tinctures|wagon|horse|stars|referrals|winter|events|plots>`, never typed, so a specification
cannot drift from the generator it feeds. `opening` ROLLS rather than solves, so give it
`-c release`.

**A spec quotes generated tables inside `<!-- generated: … -->` markers, and the marker
records the COMPLETE command including flags** — a block produced with extra flags under a
bare marker cannot be reproduced. **After any content edit, re-run the command in the marker
and refresh those blocks** — a block is usually an EXCERPT of the output: replace the rows that moved, never paste the whole
output (auto-memory `feedback-generated-blocks-are-excerpts`). It protects tables, not the prose beside them. See auto-memory
`feedback-content-spec-before-authoring`,
`feedback-printed-numbers-protect-tables-not-prose`.

**The late levels cost more** (`progression.json` → `xpCurve.late`, 2026-12-22: +15% a level past 15, ×2 at most). It is a `/reload` knob,
but **raise it only above the highest level a player stands on** — the profile prints the cost of the level being climbed, and that number
must not move under a player halfway through it: read `max(level)` first. Auto-memory `project-leaders-pace-options`.

Full rules, the migration pattern and the verification discipline: `.memory/content-pipeline.md`.
Run `swift run roi-content validate --strict` before committing content, and
`swift run -c release roi-content simulate` after touching `tuning/combat.json`,
`tuning/progression.json`, `tuning/budget.json` or the archetype table; `--strict`
exits 1 on a broken band. **Every band measures the AUTHORED contract** (level invariance: a
level-1 and a level-40 fight must play the same); the estate's strength (under Combat) is
printed and priced into the pace, never banded.

### Access

**Access is invite-only and lives in the database.** The `allowed_users` table
(`AllowedUser` / `AccessControl`); `foundingUsers` in `configure.swift` is only the migration's seed list.
**To let a new tester in use `/link`** (developer-only), never a code edit; **to tell every registered player
something, `/news`** (developer-only, `NewsBroadcast`); **to give a player silver or an item, `/silver` / `/give`** (developer-only,
`GiftScreen`, 2026-12-19: a preview with «✅ Надіслати» first, an item onto the WAREHOUSE within its cap, the player told by the standard
line alone; `/items <word>` finds an id) — never a DBeaver edit of a cached session. The gate lives in `TGDispatcher` **ahead of
routing**, so a refused stranger never gets a `User` row. `allowed_users` is in
`WipeForRebalance.preserved` — a wipe resets the game, not the guest list — and
`developerUsers` stays hardcoded and allowed before the table is read: the brake against
locking yourself out of your own bot. **The door can be opened**:
`ROI_OPEN_ACCESS=1` in the server's `.env` and a restart, and the gate ADDS every unlisted
account to `allowed_users` (source `open`) instead of refusing it. Open or shut is a `.env`
line, never a code edit, and closing it again takes nobody out — the row is what keeps a
player in. Auto-memory `invite-only-access`.

**A name — a nickname, an estate's, a guild's — passes `PlayerNameRules`**, and **a nickname is unique by `uniqueKey`**
(`NameService`: case, end emoji, accents, joiners and Latin look-alikes make no new name); every lookup by nickname compares
that key, **stored in `users.nickname_key` under a UNIQUE index** (`AddNicknameKey`, written only by `User.setNickname`; the index
is the judge, a refused save is a taken name) — **change what the key reads and a migration recomputes the column**.
**There is no word filter, on the owner's word** (`spec-names.md` §3, declined): an obscene name is deleted by hand;
**to correct a name, `/rename`** (developer-only), never a DBeaver edit of a cached session. Auto-memory `project-name-apostrophe`.

**The player's guide says no number of its own** (`spec-help.md`: `/help`, «⚙️ → 📖 Довідник»): `HelpBook` fills `{name}` from the live
content and `{=key}` with a button's own label. **A change to a mechanic changes its page in the same commit**; `HelpTests` pins the claims
made in words («вдвічі дорожче») and fails when the tuning breaks one. Never put into it what the owner keeps off the screens (the estate's
scaling, the count of decrees, which recipe comes when, the odds that follow the level).

### Quests and the daily cycle

**A daily job is taken by hand.** `QuestCatalog.daily` decides WHICH job
each NPC offers — a stable hash of `userId:npc:dayStamp`, rolling at 12:00 Kyiv — but the
offer sits on the board until the player accepts it at the NPC (`QuestProgress.accepted`,
`QuestService.accept`). `record` neither creates nor ticks an unaccepted row, so taking a job
STARTS the count and never backfills the day. Each job carries a `minLevel` and the pool is
filtered before the hash; the validator refuses a pool whose cheapest job starts above level
1. Rewards are authored at level 1 and scaled at payout by `ProgressionMath.questReward`, so
**the board must quote `Status.reward`, never `def.reward`**. **A job's XP grows as
L^`economy.questRewards.xpExponent`**, which the validator holds between 0 and the kills' own exponent. Every reader
that walks `QuestNPC.allCases` takes a new NPC (four boards: the trader, the Master, the tavern, `QuestNPC.fortune`) by
itself, and the copy that names the boards (`tutorial.capital_hint`, `quest.rollover.notification`) must name it too.
Auto-memory `project-iron-quests-package`.

**A taken job does not burn at noon.** It stays open until it is
turned in, and while it is open that NPC offers nothing new: **one open job per NPC**, which
`QuestService.accept` enforces and every other reader relies on — the board, `record`, the Turn
in button (no day in its callback: only one job can be meant) and the trader's "wanted for a
job" warning. Only a carried job can be dropped (`QuestService.abandon`, asked first).
Auto-memory `project-quests-taken-by-hand`.

**A job is phrased once**: the NPC board and the journal both print a taken job through
`CapitalController.questRequirementLine` — the decree's `RequirementLine`, a delivery's items or a
counter's `quest.counter.<c>` label (validator-required). **No screen draws a progress bar** (`▰▱`) —
the line's `(have/need)` is the progress, an untaken offer carries no line, and a bar does not come back unasked. Досвід is 📖 on every screen,
Снага 🍖, and whatever the player GETS — a job's or a decree's reward, the claim button, a tarot
card's loot — 💰. Auto-memory `project-quest-board-scroll`.

**The innkeeper's job also teaches cooking.** `recipes.json` → `unlocks` is a ladder of
`{recipeId, npc, minEstateTier}` rungs; finishing a job pays the lowest rung the player has
earned and does not know, one per job, resolved by `RecipeUnlockDTO.next` — the ONLY resolver,
asked by `QuestService.finish` at the payout and by nothing earlier. **No screen announces the
recipe in advance**: `rewardPhrase`, the board and the journal quote silver and
Vigor only. A recipe is **not** scaled — it is not a number — and the NPC's line is a message
of its own (`recipe.<id>.taught`, then the shared `quest.recipe_learned` under it), because
`postStatusBanner` deletes the previous banner and an NPC speaking is not a status line.
Auto-memory `project-npcs-teach-recipes`, `project-food-is-priced-not-picked`,
`feedback-a-checker-that-cannot-fail`.

**The King's decree chain is ONE linear list, and its array order is the game.**
`content/data/king.json` holds 43 decrees from level 1 to 25;
the player holds exactly one, and turning it in opens the next. The validator enforces: **no decree pays more Vigor than the pool at its level** (`100 + 5·L`;
the grant clamps to it), **every decree pays something**, **food is a named item and a count**,
never "portions", **a `player_level` decree's target must equal its own `level`**, **a Training
Ground or technique decree may not sit below its first technique's floor**
(`king.technique_before_its_floor`), and **a weapon decree may not sit below its rung's gate**
(`king.weapon_tier_before_its_gate`). A decree's kind is DERIVED — it is a level decree when one
of its conditions is `player_level` — because a second discriminator beside the conditions is a
field that can disagree with them. Also a `plot_level`
within its ladder, **a `smelt_iron` decree not below the workshop** (`EstateTierGates`, in
`ROIContent` so the validator reads the number the estate screen gates on) and a smelt or a brew
some recipe actually makes. No screen shows "decree N of 43". The chain is printed by
`roi-content spec king` and hashed by the fifth digest line, `king`. Auto-memory
`project-king-decree-chain`.

**A player's place in the chain is a POSITION** (`KingProgress.decreeIndex`), so reordering or
inserting decrees moves everyone standing in or past the change. Read `king_progress` off the
machine first, and ship a migration with the edit — `RewalkReorderedDecrees` (a window of state reads only),
`ReseatDecreesById` (a REORDER that holds events) or `ShiftDecreesPastInserts` (an INSERTION: **a player past a new
decree skips it**). A decree whose ASK changes in place keeps its position but its counter and ready marker lie. Which
shape when, and why: auto-memory `project-king-decree-chain`. Verify the TABLE afterwards.

**Twelve of the twenty-one condition kinds are live state reads; nine are events that leave
no trace.**
`KingService.record` is the one funnel for those nine, and it ticks
`KingProgress.counter` ONLY when the open decree is the one asking — nothing accumulates
ahead of time, so "defeat five beasts" counts from when the decree opens. Each hook sits
beside the counter that already passes through that site. **A harvest is an event, not a
state**: `Plot.lastHarvestedAt` starts at the moment the plot is claimed and is reset by
every harvest, so it can never answer "has this player ever harvested". The palace is a
`Location` inside `CapitalController`, not a controller — `routerName` stays `"capital"`
all over town. Spec: `content/spec/king.md`; the two decrees cut on 2026-09-21 and why:
auto-memory `project-king-decrees-deferred`.

### Vigor, rest and background work

**Vigor does not regenerate** (Phase 8E). Food, the fortune teller's tinctures, quests and the level-up grant are the only
sources and the estate's plots the intended income, so the pool plus the food in the bag is
what limits how deep the wilderness can be walked and still walked out of. **Never reintroduce
a trickle**: one that runs during an expedition lets a player wait out a full pool at km 25.
Auto-memory `project-vigor-no-passive-regen`.

**0 Vigor must never lock a door that costs no Vigor.** `TravelService.start` refuses 0 HP,
never 0 Vigor: a starving player needs the capital's food, jobs and decrees, and the road
home. Hunger costs what `tuning/vigor.json` → `starvation` says, charged on every step that
BEGINS at 0 Vigor (`ExplorationService.rollStep` reads `isStarving` before the step pays). The
forest edge (`ExplorationController.modePrompt`) is the one place hunger is explained, and it
names no food — both on the owner's word. Why: `.memory/game-core.md` §Vigor and §Rest and the
road; auto-memory `project-starvation-tick-on-the-paying-step`.

**Every Vigor spend goes through `VigorService.drain(_:base:multiplier:)` or its `action:` form**: the price (`cost` — the stance, then the
King's ration, rounded half up) and then ONE roll of luck. `drain(_:amount:)` is only for a number already final (the dev `/drain`) — a spend
routed there escapes both. **Sparing Vigor is a CHANCE, never a lower price** (`spec-vigor-chance.md`, 2026-12-22): the Chariot and the Hanged Man are
each 50% to spend nothing, Міцна настоянка чебрецю 25% (its item's data), asked before the Devil's 50% to spend twice; a card's `vigorDrainMultiplier` is the
average. A new saver is another chance in `VigorService.odds`; one tap is one spend, or it rolls twice. Auto-memory `project-tarot-phrased-once`.

**The King's ration** («🍞 Королівський пайок», `spec-ration.md`, 2026-12-22): on estate tiers 1–2 every Vigor cost is 50% off
(`tuning/vigor.json` → `ration`), a fixed price and not a chance, ended by tier 3. **Never make a step of 1 permanent for everyone, and never
raise the finds of worn ground** (`weightTiers`, the third pass: 10): pacing over cleared km would refill the pool.

**A Vigor reward that will not fit is asked about, never silently clamped.**
`VigorRewardNotice` is the one phrasing of that loss:
- a warning on the card once the decree is done or the job is ready;
- a question on the turn-in tap (`king:report` → `king:report_ok:<decree>:<lost>`, `quest:do:` →
  `quest:do_ok:<npc>:<job row>`);
- a banner line naming what was lost.

The arithmetic is `VigorService.overflow`, the payouts' own clamp asked beforehand. A new Vigor
reward goes through the same three.

**An answer names what it was asked about.** A turn-in answer carries its decree, or its job's
ROW (`QuestService.Status.rowId`: a quest id recurs on later days); a mismatch — and the bare
form older questions carry — redraws the screen and pays nothing (`handleKingReportAnyway`,
`handleQuestFinishAnyway`). **Both banners print the receipt**: the XP `grantXP` landed (card
multiplier included), and the level a decree crosses gets the same `LevelUpBanner` a job's
does. Auto-memory `project-vigor-reward-overflow`.

**HP regenerates at the estate and nowhere else** — a PLACE, not a pause between fights.
`HealingService.canRest` names the three states that suspend it: an `ExplorationState` row, a
`TravelState` row (the road needs its own check, because `location` is not flipped until
arrival) and `location == capital`. Callers query the rows and pass the answer; `tick` does no
lookups of its own, and away from the estate the clock is CLEARED, not merely skipped. Regen is
**computed lazily on interaction**, so both ends of an absence are stamped explicitly:
`suspendResting` when an expedition or trip begins, `beginResting` when the player lands home.
The away-from-home heal is a **cooked dish** or the fortune teller's tincture. **A paying tick moves the rest
clock by what the paid HP cost (`HealingMath`)** — to now only when it fills the pool or passes the cap, never on
every tap (that threw the fraction away); the profile's «відновиться за N хв» reads the same sum. Auto-memory `project-rest-timer`.

**What finishes while nobody is looking needs a watchman.** `RestNotificationService` (one
`Task.detached` on `realTime.restSweepInterval`) announces full HP at the estate (every fill noted in
`RestedToFull` by `HealingService.tick`, whichever call made it), the next tarot card (`User.fortuneAvailableAt`), the
12:00 rollover, a task turned ready and zlatnyks credited by hand (`ZlatnykService.unannounced`); what each says and
when: auto-memory `project-rest-notification-watchman`. It runs the regen through `HealingService.tick` — never a second copy of the arithmetic. **A
task's readiness is its board's own test** (`KingService.standing`, `QuestService.liveDone`,
asked through `readyUnannounced`), so the notice cannot announce what the palace or the NPC
would refuse. It fires once per task, on markers in the progress rows written by a one-column
query, never a row save — the player may be ticking the same row.

**A background writer MUST take the session-cached `User` when one exists**
(`SessionCache.peek`): its own copy writes the fields it touches from values read before the
player's last tap, and `saveAndCache` installs that copy as the session — silently undoing the tap.
(Fluent writes only changed fields, verified 2026-10-11: the danger is the stale VALUES.)

**The zlatnyk balance is deliberately NOT a field of `User`.** The owner credits
`users.zlatnyks` by hand (DBeaver, or one SQL statement on the server), and a cached copy would show a stale number and let a spend
write it back. Read it through `ZlatnykService`; spend it in ONE statement that takes from
`zlatnyks` and `zlatnyks_announced` alike. **A credit with a reason the player should know** (carried from the old game, a tester's
reward) raises both columns together and is told in its own message from the bot — the watchman's generic «Вам нараховано» names no reason. Auto-memory `project-premium-currency-zlatnyk`.

**The Chancellery sells for zlatnyks** (the palace, «🟡 Канцелярія»; the code says `treasury` — not the guild's
«🪙 Скарбниця», `guild.treasury.*`; `treasury.json`, where the entries and prices are data and a
`TreasuryKind` is code). Its first entry is the class change, ONE transaction
in `ClassChangeService.perform`: the class asked first, then the spend, the weapon reforged at its
tier and wear, the pinned notes, the row and the purchase log. The confirm screen runs the same
`apply` on a stand-in. **Never preview by mutating the session's `User`** — the watchman may save it
mid-preview. The rename charters (2026-12-16, `spec-chancellery.md`; every charter is «Грамота про зміну …»): the typed name is read by
`CharterRename.read`, waits for the seal in `heldRename` (the seal stamps both names), and `RenameService.perform` writes it in ONE
transaction — the UNIQUE index still the judge of a nickname.

**Zlatnyks are sold for Telegram Stars on «⚙️ → 💛 Донат»** (`spec-stars.md`; «💛 Допомога грі» until 12-15, when the invitations moved to «👥 Запросити друзів»). `StarShopService`
is the one writer: the pre-checkout is a dispatcher handler of its own (the catch-all drops an update with no message
and no callback, and an unanswered one fails the payment in 10 s), and `successful_payment` is taken ahead of the gate
and of routing. **A wipe never takes real money**: `star_payments` and `zlatnyk_carryover` are keyed by Telegram
account and in `WipeForRebalance.preserved`; a wipe copies the unspent balance into the carry-over before its truncate, in
the same transaction — so a wipe is that MIGRATION (`WipeForTheMove`), never a truncate by hand in DBeaver, **and preceded by a full
`pg_dump` of the database** with the bot stopped, kept on the host and copied off it (the wipe has no undo; `.memory/live-ops.md` →
"The move"). **`WipeForTheMove` is on `main` since 2026-12-16**: recorded in production and in `artania_test`, a no-op on an empty
database — and a WIPE of any populated one that lacks it, so **never point a build of `main` at the Pi's `ArtaniaDB`**, the old game
(dumped to the Mac's `~/RestOfIryna-backups/` on 2026-12-16). (The move itself started production on a FRESH database, so the three old balances were carried by hand.) **The stars' history belongs to the BOT, not the database**: before a token moves to
another database, refund every test payment, or that boot's reconcile credits them there. A credit moves `zlatnyks_announced` with the balance (the receipt is the announcement); `/refund` only while
the purchase's zlatnyks are all on the balance. **The SDK confirms an update before its handler runs**, so a payment a
restart cut off is credited by `StarShopService.reconcile` (a minute after boot, or `/reconcile`) — never credit a missed
payment by hand: it would stand outside the ledger. Auto-memory `project-stars-for-zlatnyks`.

**The invite-a-friend programme** (`spec-referrals.md`): `ReferralService` records an
invitation only at an account's FIRST contact (the open door's `added`) and only from `referrals.json` → `opensAt`; the
watchman detects a milestone with ONE `INSERT … ON CONFLICT DO NOTHING RETURNING` into `referral_rewards`, whose UNIQUE
key is the marker. Both sides collect by «🎁 Забрати» — never written into a bag by itself, refused on any walk, and paid
milestone by milestone while the bag takes the food, never all-or-nothing.
`referral_codes` is never wiped. **`opensAt` must be the wipe's exact moment** (14.12 20:00 for the move): an account that
first writes before it is never counted. The move's FRESH database kept no `allowed_users`, so every old player counted as new
there — the owner's acceptance (2026-12-15). Auto-memory `project-referral-programme`.

Full reasoning: `.memory/game-core.md` §Rest and the road, `.memory/session-auth.md`;
auto-memory `project-rest-notification-watchman`, `project-full-hp-notice-gap`,
`project-task-ready-notice`, `project-fortune-once-per-game-day`,
`feedback-background-writers-session-cache`.

### Exploration and the forest

**Passive expeditions are capped at `passive.dailyBudgetMinutes` per game day**, counted in
the AUTHORED minutes the three choices are written in — never wall-clock seconds, which would
change with `time.scale` — on a counter plus day stamp rolling at 12:00. The picker offers only
what the day can still pay for AND the handler re-checks; the charge lands after
`beginPassive` succeeds. Auto-memory `project-daily-and-storage-ceilings`.

**A passive run walks there and back — never home by teleport.** Half its strides out, half home (`PassiveRoute`),
stamped on the running report so a `/reload` reshapes only later runs; when he turns early and what he eats: auto-memory
`project-passive-expedition-rework`.
**While he is out the bag is his**: the player looks and changes nothing. The lock sits at the
bag's buttons (`InventoryController.passiveRun(holding:)`; a stale trail bag's `explore:eat:` too),
never in `VigorService`, or the governor could not eat either.

**A leaderboard is a `Leaderboard`, never a `Rating`** — `rating` already means crit / dodge /
accuracy; the player reads «Рейтинги». The boards are ALL-TIME, the first period and not the
only one: a seasonal board is a second READING with its own storage — **never a reset of
`deepestKm` / `totalKmWalked`** (`ResetDeepestKm` was the one exception, because that column's
MEANING changed). **One ladder, one implementation:** the Arena's «Найкращі бійці» renders the
same `LeaderboardService.view(.honor,…)` as the journal's board. **The level board ranks on the level, then the XP within it**
(`LevelStanding`, 2026-12-17: «вище той, кому менше досвіду до наступного рівня»); its row prints the level alone, so two equal numbers on
different places are the owner's pick, not a defect. «🪙 Багатство» shows other players' places, never
their sums (`showsOthersValues`). Every board shows its first 50 rows (`LeaderboardPaging.topRows`, 2026-12-27), and a player below them
still reads their own place. Auto-memory `project-leaderboards-will-go-seasonal`.

**A lifetime counter has exactly one writer — and WHEN it writes is half the rule.**
`totalKmWalked` is a tally: `User.recordStep()` from `ExplorationService.rollStep` (all three
kinds of step), plus `handleHomeReached` for the last stride. `deepestKm` is a RETURN:
`User.bankDepth(_:)`, only where the player stands at the manor again, from
`ExplorationState.maxDepthKm` — `stepsDeep` counts back down on the way home. **Every change of
depth goes through `ExplorationState.moveTo(km:)`**: put a new counter where the thing it
counts already funnels. `forestFalls` (2026-12-25, the chat bot's card) is a tally too: `User.recordFall()`, at `rollStep`'s trip alone.
Auto-memory `project-depth-is-banked-on-arrival`.

**The forest is left on foot, or not at all.** `/start` and a stray Cancel re-render the walk
screen or the fight instead of ending the expedition, on BOTH screens: banking depth at the
door makes any free exit the cheapest way to bank a record. The one real escape is a fight
whose enemy id no longer resolves, which ends the expedition rather than trapping the player.
**The edge's buttons outlive the edge**: `EphemeralChatState` forgets the picker on a restart, so
every `explore:mode:` / `explore:dur:` / `explore:wear:` tap asks `edgeIsStale` (road · capital ·
expedition) first — an old edge used to start an expedition from the capital or the road.

**A creature's number is its rung, and an outgrown one pays less** (`spec-bestiary.md` §17, 2026-12-25). Bands run
km 3N−3…3N+1, the last creature stretched to the horizon at km 49. `progression.json` → `xpLevelDiff`: 5 levels of gap free, then
−5% XP each, **never below 70% — the roster ends at level 15, so a low floor walls the climb** (the old 10% did). From the moose on
meat drops 1–2 at 60%, hide at 40%; the boar and the fox, the newcomers' beasts, keep their drops. A loot count may be a range. The damage
shift is `levelDiff`'s own. **A band is a beast's home, not its wall** (§18, 2026-12-29): each beast whose band lies behind has 5% of the
meetings on every later km (`tuning/exploration.json` → `roaming`), and **who is met at a km is asked of `ForestMix` alone**, never of the band. The validator guards the ladder: **a creature whose band starts deeper may never
pay less XP than one whose band starts shallower** (`enemy.xp_falls_with_depth`). `simulate`'s
pace table cannot see any of this — it assumes on-level fights and never walks from the manor;
`content/spec/spec-bestiary.md` §10.5 describes the expedition model that can. Auto-memory
`project-xp-gap-variant-e`, `project-new-beasts-draft`.

**Never three trips in a row** (the owner, 2026-12-19): after `tuning/exploration.json` → `tripMaxInARow` trips straight a step rolls
without the trip (`TripStreak`). `rollStep`'s `tripsInARow` is REQUIRED; the walk keeps its count on `exploration_state.trip_streak`, the
🏕 run in its report — a new way to walk carries a count of its own.

**Winter is a window in the data, and it moves no number but the finds'** (`spec-winter-forest.md`):
`tuning/exploration.json` → `winter`, read only through `ExplorationService.isWinter`. Its meetings are step events taken from
the finds, **once a walk, the active walk only**; a meeting's button sits on its own message, its id on the walk's row, closed by
the next step, and a tap carries the km and what it showed. Every line is `WinterKeys`. Auto-memory `project-winter-step-events`.

**The walk has no edge, so the content must not have one.** Past the horizon (the deepest
spawnable band, km 49) only rows marked `beyondHorizon` are at home, through `ForestHorizon.covers`; with none
marked, 93% of steps there read «Лише тиша». `spec-bestiary.md` §12, auto-memory `project-forest-past-the-horizon`.

**Every material is foraged at every km**: `zones.json` is five 10-km bands,
each holding all eight, the weights shifting with depth; clay is the rarest everywhere, half of the ore. Never
lock a material out of a band again — `ZoneTests` pins it. **The forest yields ore, never iron**
(a find's count is its row's `quantity`), so before the workshop iron is bought, or smelted by the Master
(`spec-master-smelts.md`: 4 🟤 → 1 🔩 for `master.json` → `smelt.silver`, no board). **The workshop's own smelt is LEARNED at his lesson** (from T3, §8: a
`learned_recipes` row, `LearnedRecipe.knows`) — a new furnace recipe needs a teacher. **His smelt never records `ironSmelted`** — neither
«Руки майстра» nor «Виплавка» counts it (the owner), and the card says so. `spec-bestiary.md` §13, auto-memory `project-forage-without-zones`, `project-master-smelts-ore`.

**The active walk comes home with a report in the 🏕 one's shape** (`WalkReport`, 2026-12-23, the owner's samples): the depth, HP and Vigor before and after,
XP, silver, the events, hunger, what was eaten, «Принесено:» last. A death prints it under the loss — no HP, and no «Принесено» unless Сонна настоянка
kept the bag. The lines both reports share are `PassiveExpeditionService`'s. What the bag refused is not listed (the 🏕 report keeps its own). **It is all
read off `ExpeditionHaul`: a new way for a walk to fill the bag, grant XP, end a step or end a fight must feed `state.recordHaul`** (`gainXP` takes what
`grantXP` landed; `meet` a `WalkEvent`), or the report undercounts it. Auto-memory `project-active-walk-brought`.
**Under the list (both returns, and a death under Сонна настоянка — the bag came home) «📦 Викласти на склад» puts EXACTLY that list into the warehouse** (2026-12-19): one settled `home_hauls` row
a player — a newer return, once its message is out, takes the older button away; the door then sends the hub's keyboard on its own line first (`HomeHaulScreen`). Auto-memory `project-home-haul-button`.

### Holidays (`events.json`)

**A holiday's manor is the walk's own row** (`content/spec/event-veles-night.md`):
`exploration_state.manor_event_id` marks a descent, so the walk's keyboard, bag and guards carry over. It is
left by dying or by the close — «🔙» and a typed flee are refused, `/start` redraws it. Its creature fights as
`event:<event>:<creature>:<level>` (`EventCreatureRef`) and is read back ONLY through
`ExplorationState.combatEnemy(for:)`; its strength follows the PLAYER's level (`EventMath`) — the one
exception to the estate-tier rule, on the owner's word — solved once per level at install (`GameEvent`).
**The flask is not the bag**: blood lives in `event_blood`, which a death never touches; the row IS the flask, made
at the palace (`CapitalController+Flask`), and the gate refuses a walk without one (`ManorService.Refusal.noFlask`) —
auto-memory `project-veles-night-event`. A notice goes out
once — its `event_notices` marker is written BEFORE the push. Every line a holiday prints is
`EventKeys.required`, which the validator requires and the bot renders through; times are data
(`/reload`), text is Lingo (restart), and the km written into the copy must move with `entranceKm`. **The capital
wears a holiday from `artFrom`** (a line that describes a picture shares its window); only the decrees go out from `preludeAt`.
**A scene with no usual art wears a holiday's picture only when its file exists** (`event.artPath(slot)` — `cub_find`, `deer`,
`deer_bow`, `farewell_deer`): no file, the text as before; a file, the same text as its caption, every later edit through `editScreen`. **Copy read across a window names
days, never «учора», and never claims a mechanic the game does not run** (the fortune teller still deals).
**A holiday's prizes are collected in person at the palace, never credited by SQL** (`events.json` → `rewards`,
`EventRewardService.claim`): ONE transaction — `event_blood.rewarded_at` set only where still nil, the zlatnyks with their
announced marker, the items into the bag after a fit check, the silver on a fresh row adopted into the session.

**A holiday may have no manor** (the Christmas event): every manor reader — the entrance, the
flask, the 🩸 board, the capital's holiday lines — asks `EventCatalog.openManor` / `showingManor`, never "a holiday is
open". The cub, the carols and the deer each read their own block (`EventCatalog.openCub`, `CarolService.open`,
`ExplorationController.openDeer`). **A carol trip never writes `users.location`** (its leg rides on `travel_state`: `out`
`carols.roadSeconds`, then `window` — the host's manor and «🎶 Заколядувати» until the tap, a turn-back or 12:00 — then `back`; a
new leg is a turn-back and an arrival case first — and the row's destination is the capital on every one, so a line about the road asks
`carolLeg`). **The deer is met without a fight, never on the day's first active walk**
(`event_deer.first_walk_id`, `DeerMath.isOut`), and
what two players change together — a plot's carol bonus, a window, the 🌟 ledger — moves by single SQL statements, never
a save of a stale row. `event_cubs.event_id` is a live reference; the four part-2 tables are history. Auto-memory `project-christmas-event-2026`.

### Combat

**One number, one source. A screen never sums two losses under one label.** A step can cost HP
twice — the event it rolled and the hunger tick — so `ExplorationService.rollStep` returns a
`StepResult` pairing the event with `starvationHpLost`, each printed on its own line. It rides
on the RESULT, never inside an enum case where each branch must remember it. **Add a new
source of damage to `StepResult`**, never to another source's number. Auto-memory
`project-damage-sources-named-separately`.

**An escape is `CombatService.fleeSucceeds`, never a roll against `fleeChance`.** The per-class
chance and `combat.json` → `flee.maxFailures` — the per-fight ceiling that grants the attempt
after that many failures — are one rule behind one function, because a failed escape is an
unmissable hit at half armour with nothing dealt back. The count is per FIGHT
(`ExplorationState.combatFleeFails`, 0 on `beginCombat`, cleared on `endCombat`), never per
expedition. Auto-memory `project-flee-has-a-ceiling`.

**A rating is a rating on every screen, and is never labelled `%`.** `crit` · `dodge` ·
`accuracy` are RATINGS converted through a level-linear curve (`CombatMath.percent`); every
screen prints the bare rating, so the item, the level-up banner and the sheet add up.
`CombatService.critPercent` / `dodgePercent` / `accuracyPercent` say what a rating is WORTH —
BESIDE the rating, never instead of it — and **the level-up banner can never follow**: a
quarter of level-ups would announce a drop. Auto-memory `project-rating-vs-percent-display`.

**Every HP on a fight screen carries a name**: the creature's line is its icon and name, the
player's the class icon and «Ви» (`combat.you`) — «⚔️ Ви — ❤️ 8/95  🍖 25/110».

**A death screen carries the round that caused it.** `finishRound` hands its own lines — the
player's action, the killing blow, a failed flee, a burn tick — and the enemy's HP left to
`handleCombatDeath`, and the shared `ExplorationController.handleDeath` names what the wipe
took (`InventoryEntry.wipeOnDeath` returns `[DeathLoss]`, not a count). Auto-memory
`project-combat-lines-and-death-screen`.

**A burn that finishes the enemy wins even when its blow took the last HP**: the player is left on 1 (the owner, 2026-12-08) —
`CombatMath.hpAfterBurnKill`, asked by `finishRound` and the simulator alike. It is the only round of the forest in which both can fall.

**Techniques are bought with the Training Ground**, a room of the house
(`EstateTierGates.trainingGround`, T4), not a plot: `training_ground.json` sells one technique
per level, and each level's player-level floor is the technique's own `requiredLevel` in
`combat.json` — read, never restated. **Paying never charges for a technique the player already
knows** (`TrainingGroundLevelDTO.levelAfterCatchUp`, the one implementation the card and
`TrainingGroundService` both ask). The `training_ground` plot type is gone
(`MoveTrainingGroundOffPlots`) — do not bring back a plot that produces nothing. Auto-memory
`project-training-ground-building`.

**No technique blow hits harder than an ordinary crit, and every technique tap strikes.** Vital
Shot is a guaranteed crit AT the standard ×1.5, and `tuning.combat.effect_crit_above_standard`
refuses more. The kit is tuned to shorten an elite fight by ~20% for EVERY class; measure with
`simulate --levels 21` and `--levels 40`, never the default sweep. Raising a stance swings
through `strikeRound` and all three special defences deal damage back — do not add a tap that
takes Vigor and strikes nothing. The plain Defend's three lines are the owner's numbers, equal against an on-level beast and still
below an Attack tap (auto-memory `project-forest-defend`). A chip ignores the level gap, so a big spark behind a big block makes "barrier
every round" beat attacking a stronger beast: re-measure barrier-only before raising either half.
The stance lines carry no stat breakdown, on the owner's word. Auto-memory `project-technique-rework`.

**A finished forest fight writes one `fight_log` row** (win / death / flee — not training, the
registration dog or the passive autobattle). Its numbers gather between taps in
`exploration_state.combat_tally`, so **a new source of player damage must feed `state.tally`** —
the blow it rolled (for `max_blow`) and the HP it actually removed (for every sum, so overkill
inflates nothing) — or the log quietly undercounts it, and `FightLog.record` runs with `try?`
BEFORE `endCombat`, which clears the tally. `fight_log.enemy_id` is history and deliberately NOT
in `LiveReferenceQuery`: a retired beast's old fights must never block a reload.

**Creature strength follows the ESTATE tier, never the player** (`spec-bestiary.md` §11). A
spawnable creature fights with HP and ATK × `1 + perTier·(tier − 1)` (`tuning/combat.json` →
`estateScaling`); XP, loot, DEF, the ratings and its level stay as authored. **Never key it, or
anything like it, to the player's level or gear.** The formula and its rounding live in
`CombatMath.scaled(_:forEstateTier:spec:)`; the game reaches them only through
`Enemy.scaled(forEstateTier:)`, and **exactly two funnels call that**:
`ExplorationService.rollEncounter`, where an encounter is born, and
`ExplorationState.combatEnemy(for:)`, where a fight in progress is read back. **A new reader of
a fight goes through the second, never through a bare `EnemyCatalog.find`**, or its screen draws
HP over a maximum the creature never had. The dummy and the dog (`0...0`) never scale. The tier
is read live, which is safe only because nothing can raise the estate while an expedition row
stands — keep it that way. No screen announces the strength, on the owner's word;
`fight_log.estate_level` records it. Auto-memory `project-estate-scaling`.

**The arena duel is played in simultaneous rounds.** Both fighters choose blind; the round is
played on the second choice, or when the clock (`arena.json` → `turnSeconds`) runs out with a
missing choice played as a forced Defend, and both blows are rolled against the state the round
STARTED with — **never resolve one side's blow before the other's**. The round is
`DuelMath.resolveRound` in `ROISim`, reached only through `CombatService.resolveDuelRound`: a
Defend parries the same round's attack, and when both fall the heavier blow wins (equal
blows draw). `sweepInterval` is the clock's precision and must stay far below the round. Every
ending goes through `ArenaController.finish`, and settlement takes the session-cached `User`
(`ArenaService.liveUser`). Auto-memory `project-arena-simultaneous-rounds`.

**The duel's choices are a cycle of three, and must stay one**: Attack beats the class special
attack, the technique breaks a Defend (it cannot miss a defender), a Defend parries an Attack.
With two blind choices one always dominates whatever the numbers, so **never fix Defend by
tuning a two-choice duel**. **The parry is whole**:
the attack deals nothing and a chosen Defend answers a whole blow (`riposteFraction` 1.0), so the
three edges pay alike; what grows is the technique, not the Defend. The technique is free and
unlimited in the arena (a use limit breaks the cycle once spent); a clock-forced Defend parries and
answers nothing; two techniques both fizzle. The numbers are the arena's own (`arena.json` →
`duel`) — **never move `combat.json` → `defendChipFraction` for the arena**: the forest's Defend
and Iron Bulwark share it. `arena.duel_riposte_below_technique` warns when the riposte falls below
the technique's blow. The arena's home prints these rules from the same numbers
(`ArenaController.rulesBlock`). The arena admits only those who have LEARNED the special attack
(`ArenaService.isAdmitted`, at the capital's door and again at the arena's home), and **the
stake picker and the challenge refuse a player off the arena's router**
(`challengeAllowedHere`): a picker stays in the chat and `acceptChallenge` moves only the side
that answers. «Скасувати» strips the picker. Auto-memory `project-arena-technique-cycle`.

**A guild has a house, and what two members do at once runs under the guild's lock** (`spec-guild-house.md`, 2026-12-27: five levels since 12-29, `guild.json` → `levels`).
Everything that changes a guild — a gift, the pot, a portion, a reward, the last place, the vault, the treasury, the leader — goes through
`GuildHouseService.locked` (`FOR UPDATE`) and writes by single statements, never a save of a stale `Guild`; another member's row through `GuildService.live`. **One way in, `GuildService.seat`**, for an invitation and a request alike.
**A heap takes no more than is missing and gives nothing back.** The week's tasks count through `GuildTaskService.record` beside the counter each reads (`QuestService`,
the step); one member counts for two shares. **Never a bonus to attack, health or XP for being in a guild.** The tag `[ВВК]` stands before the name through
`LeaderboardEntry.prefix`, unique by `GuildTag.uniqueKey` under an index; so is the emblem, one emoji of the founder's (`GuildEmblem`). Auto-memory `project-guild-house`.

### Gear, inventory and storage

**A death takes the bag, never the class weapon.** `InventoryEntry.wipeOnDeath` is the ONE
implementation both death paths call — `ExplorationController.handleDeath` and
`PassiveExpeditionService.applyDeath`; worn gear and a bound starter weapon carried in the bag
survive. **Put the next wipe in that function too**: a rule each caller filters for itself is a
rule one caller forgets. Сонна настоянка lives there too (`User.sleepWard`: the first death under it takes nothing;
the door lets it go). **Since 2026-12-17 «takes» means «lays on its km»** (`spec-compass.md`): `wipeOnDeath(for:km:on:)` moves the rows
into the ONE stash (`death_stashes`, the last death's; nil `km` in a manor) in the delete's transaction, and only a walk with a
🧭 Компас (`users.compasses`, never a `User` field) hands them back — leaving the km after OPENING the stash ends it and spends the Compass
(`stash_opened`, 2026-12-18); walked past unopened, both stay. Auto-memory `project-death-spares-the-class-weapon`. **The forest edge names
what it would take**: the wipe and the edge's armour block ask one rule, `DeathWipe.takes`
(via `isTakenByDeath`), and «🛡 Одягнути» fills EMPTY slots only — a spare is listed, never swapped in. Auto-memory `project-armour-warning-at-forest-edge`.

**Every gear screen renders all six `GearStats` fields, HP included.** HP reuses
`profile.health`, never a new `workshop.stats.hp` — two key families kept in step by hand is how `accuracy`
shipped under two Ukrainian words.

**A weapon is shown by its OWN icon, never a slot glyph**: the profile's «Основна рука», the
gear sheet's main hand and the weapon decree print `items.json`'s icon — 🗡 sword, 🏹 bow, 🪄
staff (the decree: the class weapon's, through `ConditionView.icon`). 🗡 stays only for an empty
hand; the CLASS icons are a different thing and stay ⚔️ / 🏹 / 🔮. Auto-memory
`project-weapon-own-icon`.

**The warehouse cap is enforced on every path in, including
`PlotService.harvest(to: .warehouse)` and the wagon's end-of-hire delivery.** Harvest is all-or-nothing like the bag, with the yield
left standing on the plot: a partial haul would leave a half-emptied plot beside a full store. **No account is exempt** — no `isDeveloper` bypass on any of the
four warehouse checks (it remains on the BAG, a different ceiling). Auto-memory
`project-daily-and-storage-ceilings`.

**A fit check must be the SAME arithmetic as the writer it is predicting, in the same
units, for EVERY store the write could land in.** `InventoryEntry.add` counts UNITS and throws
when it will not fit, and a craft drains before it adds inside one transaction, so a wrong prediction throws
the tap away. Copy `TradeService`: `used − outgoing + incoming ≤ cap`, in units, with the dev
bypass matching the writer's. A full bag is not a refusal to craft — the output goes to the
warehouse and the banner names where it landed. **The kitchen cooks several at once**
(the workshop one at a time): `CraftMath` is the
one arithmetic for the card's buttons, the tap's re-check and the write, and one dish is
N = 1 of it. Auto-memory `project-fit-check-matches-the-writer`, `project-kitchen-batch-cook`.

**What a place can draw on is where it stands.** The Master and the fortune teller are in the
capital, which has no warehouse, so his lesson, his enchant and her tinctures count and take
materials from the BAG — and the hired wagon while it is in town; the
workshop, the kitchen, the Training Ground and the estate and bag upgrades stand at the estate
and draw bag + warehouse — and so does the home bag's many-portion meal (2026-12-19). **A card counts in the same place its service draws from.**
Auto-memory `project-master-draws-from-bag`.

**The hired wagon («🫏 Віз», `stable.json`, `spec-wagon.md`) is the bag's second store in town.** Every
capital place that takes from the bag goes through `WagonService` — `townStock`/`townTotal` to count, `take`
and `put` (the bag first, `WagonMath`, all or nothing) to write — and only while `WagonService.inTown`; a new
capital reader of the bag that skips it hides the cargo there. Gear rides with its own `GearState`; at home it trades with the warehouse alone and no estate service reads it; it
never enters the forest; an ended hire sends its cargo to the warehouse up to the cap. **A trip's crossing is stamped on
its row** (`travel_state.crossing_seconds`) — a turn-back reads it, never the global `travelSeconds`. Left at home by
«🐎 Верхи» (`Wagon.leftHome`), nothing in town or on the road reads it. `WagonMath.ridesAlong` is the one test of where it is — never read the hire
alone. Auto-memory `project-wagon-rental`.

**The hired Rysak («🐴 Рисак», `stable.json` → `horse`, `spec-horse.md`) only shortens the road.** `WagonMath.crossing` is the one reading of a crossing — the wagon's pace if it rides along,
else the Rysak's, else the road's — **and the Rysak never speeds the wagon up** (a faster wagon would be a
separate zlatnyk one). Alone it asks nothing at the door. **A hire's yes carries what its question saw**
(`WagonMath.hireStamp`), so a double tap on «Найняти» pays once, the wagon's as well. Auto-memory `project-horse-rental`.
**The Brychka («🫏 Бричка», `spec-brychka.md`) is the same wagon hired for zlatnyks in the Chancellery**: ONE wagon clock (`ends_at`)
with a `fast_until` mark — a Brychka hire grows both (`WagonMath.fastHire`), so its fast part runs first and no paid hour is lost;
while it runs the crossing is its own (first in `WagonMath.crossing`) and the door asks nothing. **The Skakun («🏇 Скакун», `spec-skakun.md`)
is the Rysak's row with the same mark** (`horses.fast_until`): 1:00 alone, never the wagon's pace, and **cheaper than the Brychka at every
length** — a validator rule (`stable.skakun_not_cheaper_than_brychka`), never a price relaxed to pass it.

**The fortune teller brews** (`spec-tinctures.md`; `recipes.json`, category `tincture`, each with a `silverFee`). **A tincture is not a craft**: `isCraftable` is false, so
`CraftingService.craft` refuses it and `TinctureService.brew` is its one funnel (bag alone, `CraftMath`, one transaction). A heal or
a Vigor tincture is a SHARE of the drinker's own pool (`MealMath.share`), never a flat number, and only a `potion` may carry a
share or a ward: the many-portion button and the 🏕 governor read a food's flat restores, and **the governor never drinks one**.
**The list stays in buttons** — it is a caption under her photo, already near 1,024. A tincture's icon is
🧪 + its plant's (`TinctureTests`). Auto-memory `project-tinctures-at-the-teller`.
**She also buys** herbs and trophies (`spec-teller-buys.md`; `fortune.json` → `buys`, a `/reload` knob): the question, «Продати всі» and the
sale are the trader's own with `TownBuyer.teller`, and feed neither his job nor his decree. **A lone unit IS asked there**, by a yes or
no of its own (the owner: she sells nothing back) — do not "fix" it to the lone-unit rule. Auto-memory `project-teller-buys-ingredients`.

**A plot costs materials**: the player's Nth plot — the plots they
BUILT plus one (`PlotBuildCost.nextPlotNumber`), never the slot index — pays N of its type's
`plots.json` → `buildCost`, the first without `build.firstPlotLeavesOut` (clay, iron). `PlotBuildCost`
is the one reading for the card, the claim, the validator and `spec gates`, and `PlotService.claim`
pays bag-first in ONE transaction with the plot row. Plots built before stay free. Auto-memory
`project-plot-build-cost`.

**Every estate starts with the hazel** (`spec-progression.md` §8): `plots.json` →
`"granted" : true`, slot index 0, planted RIPE when the estate is named (`PlotService.plantGranted`;
`estatePlots` re-plants an empty slot 0). The picker never offers it, the claim refuses its slot and its
type, and **nothing that counts "plots the player owns" may count it** — ask `PlotCatalog.isGranted`
(the price's N, `claim_plot`; in the simulator `PlotTypeDTO.granted`, as `FoodBudget` does). `plotSlotsByTier` counts its slot (1…7). `PlantHazel` moved
every built plot down a slot, so a rollback past it is unsafe. Auto-memory `project-hazel-plot`.

**A plot has levels** (`spec-progression.md` §9): `plots.json` → `levels` say what a FULL holds, stream by stream, and a
full takes `fillIntervals` at every level — growth is `PlotLevels.grown`, never a rate an hour; `Plot.tier` is the level. `PlotLevels`
is the one reading for the card, the step, the validator, the simulator and `spec plots`. A step pays the type's recipe ×
`upgrade.recipesByStep` + its silver, and its yes names the type and the level (`estate:plot:upok:<slot>:<type>:<level>`). A stream never shrinks with a
level; a harvest keeps every stream's part-grown unit on its OWN clock (`PlotLevels.kept`; the ore's is `plots.second_harvested_at`)
— **never put two streams on one clock** (the slower one starves), so the validator refuses a third stream. The ore — the mine's and the forest's — becomes iron
only in the workshop (the smelt, category `furnace`, on the workshop's list), and the trader never
deals in it (`trader.lists_furnace_only_input`: no recipe but the furnace's takes it).
**The ingot the trader only BUYS**: a `trader.json` row without a buy side is one he never sells,
and **`trader.recipe_arbitrage` refuses any price above what a recipe's parts cost bought from him** — never relax it to raise a price.
Auto-memory `project-plot-rework`.

**A transfer that RE-CREATES a row resets everything the row knew.** Tier, wear and enchant
are per-instance (`GearState`), carried by both `InventoryEntry` and `WarehouseEntry`; every
create-path takes it as `carrying:`, or reassigns the owner as `TradeService` does. **A new
per-instance column belongs IN `GearState`, not beside it.** The screen half: **the Master
repairs a ROW, not a loadout** — a list must ask the same question of every kind it lists.
Auto-memory `project-gear-state-travels-with-the-unit`.

**A gear list names ROWS, and the workshop is the one place a piece is destroyed.** Copies
differ by wear, so the bag's gear list and the warehouse's gear rows print each copy's wear and
every button carries the ROW's id (`inv:info|equip|unequip:<uuid>`,
`estate:wh:info|deposit|withdraw:<uuid>`); an item-id [Одягнути] left in chat acts only when one copy
qualifies and otherwise redraws the list (the warehouse's old item-id buttons move the OLDEST
copy, on purpose). **«Розібрати»** (`CraftingService.salvage`, workshop → 🔨) returns the piece's
recipe × `gear.salvageFraction` × max / the item's own starting durability, floored per line by
`SalvageMath` — derived, never a picked number — so armour repaired down to 1/1 gives nothing
back but still leaves the bag. It predicts the fit in units for both stores, like `craft`, and
names the row it destroys. Auto-memory `project-salvage-and-gear-rows`.

**Food and materials leave by «🗑 Викинути» on the item's card** (both bags, ONE `BagCard`, which tells the
walk's haul every unit it takes out) — never from the warehouse, never gear. **Every discard is asked**, a lone unit too:
a confirmation, not the quantity prompt the lone-unit rule removes. `drop:` is the question, and its `drop1ok:` carries what the bag held, so a second tap takes nothing. «До повної снаги (N)» / «Зʼїсти всі (N)»
is `MealMath.bulk`, asked again on the tap; every portion goes through `VigorService.consume`. **At the manor it counts the warehouse
too** (food, the home bag's card, 2026-12-19: «📦 На складі: N», the bag first then the warehouse — `MealMath.draw`, both paid in one
transaction, `BagCard.storedAtHome`); the single «Зʼїсти» stays the bag's. The warehouse card's
«🛡 Одягнути» TRADES PLACES with what is worn (`WarehouseService.wear`, one transaction), and every `estate:wh:` button
refuses while an expedition row stands. Auto-memory `project-bag-item-card`.

**Armour is not crafted** — the Master is the only source. The four Forester recipes stay in
`recipes.json` as PATTERNS (`RecipeCategory.isCraftable` is false for the tannery, so no list
shows them and `CraftingService.craft` refuses them) because salvage reads them to know what a
piece gives back. **Deleting them as unused breaks «Розібрати» for every armour piece**, and with
it the only way to be rid of armour worn to 1/1. Auto-memory `project-salvage-and-gear-rows`.

**Durability is the item's own** (`spec-items.md` §10). Every piece a fight wears declares
`maxDurability` in `items.json`, except a laddered weapon, whose `durabilityByTier` owns it.
The validator's `durability.*` rules refuse a missing number and warn on a second source or a
number nothing reads.
- **One reader.** A fresh row is stamped by `GearState.fresh(for:)` through
  `GearConditionService.startingDurability(for:)`; the Master's repair price and the salvage
  share ask the same function.
- **Never bring back one durability for all armour** — the global
  `economy.gear.maxDurabilityStart` stamped the class weapon as well.
- **A set's durability and its price are one decision**: a repaired point costs
  price × `repairCostFraction` ÷ durability.
- **Do not soften the max shave per repair, restore cut maxima or add a «Полагодити все» without asking** —
  each was shown to the owner and declined. Auto-memory `project-repair-cost-complaint`.
- **Changing a shipped piece's durability is a migration, never a content edit alone.** Rows
  keep the maximum they were minted at, while the repair price and the salvage share read the
  item's new number. `RaiseArmorDurability` is the shape — both numbers shift by the
  difference; the next change writes its own `previousStart`.
- **A broken piece counts for nothing, its set included**: armour at 0 grants no stat
  and no set progress; a weapon at 0 is only dulled (half, rounded half up).
  `EquipmentService.isBroken` is the one test, asked by `contributedStats` and by the set pass.
- **A fight's wear is a fraction rolled per FIGHT.** `WearEvent.points(fights:)` → `WearMath` is the one reading, for the forest and the passive
  run alike — never `budget × count` rounded, which turns a lone ½ into nothing or always one. The
  gear sheet's «🔧 Як зношується» prints the same split (`WearMath.shape`); no wear number is typed into copy.
  Auto-memory `project-fight-wear-softened`.

**The cached gear bonuses are re-derived at every boot** (`EquipmentService.backfillGearBonuses`,
after the migrations). `User.gear*Bonus` is written only by `recomputeBonuses`: on an equip, a
fight's wear, a repair, an enchant and a reforge. **A migration or a content edit that changes
what a worn row grants leaves the cache stale** until that player's next fight: a restart is the
consistency point; a `/reload` is not. Auto-memory `project-durability-per-item`.

**Clamp HP to `effectiveMaxHp`, never to `maxHp`.** `maxHp` is the class line alone, and the armour's
HP sits on top of it — clamped to the base, every level-up took the whole gear share.

**A weapon ladder is ONE object.** The three upgradable weapons render through
`ItemDisplay.nameKey(for:tier:)` → `item.<id>.t<tier>`, and the rungs must keep a word in
common — the player is upgrading a thing, not swapping it — which `locale.ladder_name_drift`
warns about. Wherever a label describes an inventory ROW rather than a shop listing, pass the
row's tier (`CapitalController.itemLabel(_:tier:lingo:locale:)`). **An item id alone cannot
name a row**, so a service that reports rows hands back the tier with them:
`GearConditionService` returns `BrokenPiece(itemId:tier:)`, not `[String]`. Auto-memory
`feedback-ladder-names-one-noun`.

**The weapon follows the PLAYER level, and its first rung is the Master's lesson**
(`spec-items.md` §9).
- **The ladder.** Nine rungs, one every five levels (1 … 40). Each carries its own
  `requiredPlayerLevel` and is budgeted at that level (the bestiary model assumes `itemLevel <= level`).
- **Who sells what.** Tier 1 → 2 is sold only by the Master (`WeaponUpgradeService.lesson`):
  the rung's materials from the bag plus `master.json` → `weaponLessonSilver`. The workshop
  refuses a tier-1 weapon as `.notLearned`. **"Has learned" is derived** (tier ≥ 2), so never
  add a column for it.
- **The gate is one rule**, `WeaponLadderRules.highestTier`, shared by the catalog, the clamp
  migration and the tests.
- **The upgrade button lives only in the workshop, which opens at T3**, so
  `king.weapon_tier_before_its_gate` refuses a weapon decree filed below its rung's gate.
- Auto-memory `project-weapon-ladder-rework`.

**The armour climbs by the Master's enchant, and only its PRICE gates it** (`spec-items.md` §11).
- **The ladder.** Level N budgets the piece at `enchantSteps[N].itemLevel` with `master.json` →
  `enchantGrowthShare` of the curve's growth: the weapon ladder's law.
- **One implementation.** `EnchantLadderRules.scale` is the lift, for the game, the validator
  and `spec gates`, derived from `tuning/budget.json`, never typed, and applied multiply first,
  divide last (`LadderScale`) — level 3 puts a stat exactly on a half. `EquipmentService.
  stats(ofItem:tier:enchantLevel:)` is the one reader, for the bonuses and the Master's card.
- **No player level gates it, on the owner's word. Do not bring a level gate back**, on the
  purchase or on what a worn piece grants. An enchant never fails, and no roll is to be added.
- **The price is a balance number, not a fee**, pinned by `EnchantLadderTests`. **Re-measure before lowering it**: it is the only thing between a
  low-level player and item-level-25 armour (§11.6).
- **To the player it is «покращення», never «заточка»**; the code says `enchant`. **A word from the chat is not
  copy** (auto-memory `feedback-chat-words-are-not-copy`).
- **Every level changes a number on every armour piece**, or the validator refuses it
  (`master.enchant_level_changes_nothing`); it also refuses armour authored at or above a
  level's item level, so **a new armour piece above item level 1 is a ladder decision first**
  (`spec-items.md` §11.8).
- Auto-memory `project-armour-enchant-ladder`.

### Screens, buttons and refusals

**Every "time left" the player sees goes through `Countdown.format`** — `2год 5хв` ·
`1хв 22сек` · `5хв` · `42сек`: the two most significant units that carry a value, with an
exact one dropping its tail so a whole-minute window still reads `5хв`. Durations are never
written into copy either — the expedition buttons, the tarot window on the fortune teller's
price line and the invite window are all printed from the values that own them.

**A tarot card is phrased by `FortuneDisplay` on every screen** — the reveal, the fortune
screen and the profile — from its `FortuneEffect`, so no locale key carries a card's number. A
one-shot's gift is printed from the RECEIPT (`oneShotParts`), never the card: the Wheel rolls
and every loss is clamped. Auto-memory `project-tarot-phrased-once`.

**"What it costs / what you have" is ONE sentence, and `RequirementLine` renders it.**
`✅ 1× 🪵 Соснова дошка  (12/1)` — marker, count, label, fraction (a gate line carries no count, so the count
belongs to `RequirementLine.item`, not `render`). Every material list, every gate and the shortage modal go through it. **Every question that spends silver ends with `RequirementLine.silver`**:
the question replaces the caption that held the balance. **⛔ is retired.** **Current-against-maximum is a DIFFERENT sentence** —
durability `0/100`, the bag `18/25`, a plot `40/40` — and must not grow a ✅/❌: a full bag is
not a failed requirement. A screen or refusal that quotes the bag's room left reads
`InventoryEntry.freeSlots` («вільно N»). Auto-memory `project-requirement-line-one-format`,
`project-bag-free-room`.

**And the shortage modal is CAPPED at 200 UTF-16 units, because Telegram refuses a longer
`answerCallbackQuery` outright and every call site swallows that with `try?`** — an overflow
is a tap with no modal at all. `RequirementLine.shortageModal` drops rows until it fits and ends
with a wordless `… +N`. **Measure an alert in UTF-16 and measure it in Ukrainian**: the five that
overflowed were all under in English. Auto-memory `project-requirement-line-one-format`.

**A choice that cannot be undone is asked, not just tapped.** Nothing a player can do deletes
a `Plot` row or changes its type (`PlotService` writes a plot only by `claim` and the hazel's grant,
and has no verb that deletes or retypes one), so
`estate:plot:type:` draws the picked type's card and asks; only `estate:plot:build:` writes.
**Which callback keeps its old name is part of the fix**: the QUESTION inherited it, so a stale
picker message in chat history lands on the safe path. This is the shape every buildable thing
has — list → detail → act, and `ItemCard` before every purchase. Auto-memory
`project-plot-streams-and-dead-lore`.

**The game has no callback dedupe, so a yes that spends must name what its question showed** (two fast taps
both run, the second after the first). A ladder's yes carries the level or tier (`master:enchantok:<row>:<level>`,
`estate:upgrade:confirm:<tier>`, `weapon:` / `bag:upgrade:confirm:<tier>`), a purchase the balance, a craft or a brew what the card
counted (`CraftMath.covered`), a tavern roll the round count; a mismatch — and a bare pre-stamp button — is `.stale`: redraw, pay
nothing. Never let a yes read "the next rung" off the current state. **A wipe makes every old question a stale one**: the new
character has the same decree ids, slots and NPCs, so since 12-06 a plot's build carries its plot number, a plot's step its type, the
class change its starting class and price, a job's drop its row, the decree's «report anyway» the Vigor it said would be lost.
Auto-memory `project-double-tap-audit`.

**A room's door is asked again behind it.** The kitchen (T2) and the workshop (T3) are gated at `estate:home:*`, and every card
and tap inside asks the same tier — `RecipeCategory.roomTier` in `CraftingService.craft`, `refusedByRoom` on the recipe, batch, pin
and weapon cards — or an old card in chat smelts ore at T1. A new room's inner buttons do the same.

**«✅» after a button's name means every line on the card behind it is green**:
recipes, the armour's enchant, the plot picker and the single upgrades; `ReadyMark` writes it, `ReadyChecks` asks what that card prints,
from where it counts. Nothing is shown when something is short, a full bag does not take it away, and the silver-only lists carry none.
The tincture list leaves out the 🧪, because Telegram cuts a long label from its end. A new list of cards gets the same check (auto-memory `project-ready-check-mark`).

**Telegram draws an inline keyboard exactly as wide as its message**, so a short text screen cuts its buttons («🍖 Їжа» over
«🌰 Лісові горіхи × …», 2026-12-19). Every TEXT send under buttons is carried out invisibly (`ScreenWidth`, a run of U+2800 on the
first line): `sendMessage(session:)`, `editScreen` and `sendCachedPhoto`'s text fallback do it themselves, and **a direct
`TGSendMessageParams` under buttons wraps its text in `widenedForButtons`** — `ScreenWidthTests` reads the sources and fails on one that does not.

**A dead inline button is the house symptom, and it has two causes.** A **throw** out of a
callback handler spins it forever — nothing answers `answerCallbackQuery`. A callback **no
handler claims** is just as silent: `Router.process` reaches `unmatched` only when
`update.message != nil`, which a callback query never has. So a controller that renders
another controller's screen must END by forwarding what it does not recognise —
`ExplorationController` and `CapitalController` both hand the rest to `MainController` — and
it must be **a catch-all, never a list of prefixes** — less the prefix Main hands back (`explore:`, `arena:`): an unknown one
ends in its own controller, or the two pass it round for ever (2026-12-08; a modified client sends any datum). A handler that answers LATE — because a
refusal is a modal, which must be the tap's only answer (`finishMasterLesson`,
`finishMasterEnchant`, the workshop's `handleWeaponUpgradeConfirm`) — answers in a `catch` before
rethrowing, or a throw ahead of it spins the button. **Telegram will not let a bot delete a message over 48 h old**, so
`MainController`'s catch-all answers and calls `TGControllerBase.removeStaleButtons` (delete, else strip the markup) — never a bare
`try await deleteMessage`. **A registration step moves only through `User.setRegistrationStep`** (2026-12-16): it stamps when the step began — the watchman's ONE
reminder after `realTime.registrationNudgeAfter` reads it — and logs `[REG]`, as every refused name does (`Registration.logRefusal`).
**`/start` mid-registration shows the current step**, never the language again (the reset cost everything walked and, past step 3, granted
a second class weapon), and **a restart sends no notice to an account in registration** — its `/start` button was that reset.
**Registration's buttons act only at their own step**; any other tap re-shows the step (a re-sent prompt,
or the whole old game after a wipe, leaves live buttons behind). Auto-memory `project-dead-inline-buttons`.

**A number typed before its button gets a hint, never the root screen.** Every quantity is
asked AFTER a button, and the server never knows which inline screen is open, so it cannot
redraw that one. A controller with a numeric prompt calls `answerStrayNumber` **after** its own
pending-prompt checks and **before** its root fallback. WORDS still fall through to the
re-render, because stray text is usually a stale reply-keyboard tap and the redraw is what
repairs it; a number is never a button label. A prompt still waiting for a BUTTON (the
warehouse's «Куди?») repeats itself with a hint instead. Auto-memory `project-stray-number-hint`.

**A player has ONE open question.** Whoever asks for typed text calls `closeOpenQuestions` once its message is sent and before its
own record is set; a new kind of question joins `EphemeralChatState.dropOpenQuestions` and `.dropQuestion`. Every «❌ Скасувати» is
`cancelQuestion` — the bubble TAPPED, never whatever is pending — and Main's catch-all ends in it too, so a question cancelled from
another screen is not still waited on. Auto-memory `project-one-open-question`.

**A reply keyboard lives on the message that brought it, and Telegram drops it when that message
is deleted** — so a message carrying one is never deleted (`postStatusBanner` does not remember
such a banner; the road's keyboard line is sent before its card and deleted only after the arrival's message).
A screen that renders inline only (the
estate, the bag) cannot repair a keyboard by redrawing, so a word there gets `showMainMenu`'s
«👇 Оберіть, куди далі» instead. Auto-memory `project-reply-keyboard-lives-on-its-message`.

**A quantity whose only answer is 1 is not asked**: when the
side the units come from holds exactly one, the tap acts on it. The exception is a taken job that
needs the item (`loneUnitWithoutJob`), which keeps the prompt and its ⚠️;
the fortune teller asks about one as well. Buying always asks. A new quantity prompt follows the same rule. Auto-memory `project-lone-unit-no-prompt`. The trader's sell question
also offers «💰 Продати всі (N)», N carried by the button, so a tap that finds another number sells nothing. Auto-memory
`project-trader-sell-all`.

**A screen that can answer a question should answer it before the player gets it wrong.**
`CraftingService.stock(for:on:)` is now that number for both the screen and the craft itself
(two queries, whatever is asked about), so a screen cannot quote a total the button then
disagrees with.

**A recipe note names a THING, never a row, and "done" is read, not announced.**
`RecipeNote` stores kind · ref · target (the enchant's is the piece + the level: a warehouse trip
re-creates the row; a plot's, the type + how many of it the estate will hold — never the
slot), priced afresh on every draw. `RecipeNoteService.live` deletes every finished
note on each read — the journal's count, its screen and the pin's cap all go through it — so no
upgrade path remembers the journal. **A RECIPE's note (dish, craft, tincture) never finishes** (2026-12-19, the owner): it
stays after the craft until the player's «❌» or «📌 Прибрати» — no craft or brew touches the journal (`RecipeNoteTests`),
the cap stays 3. `recipe_notes.ref` is deliberately NOT in `LiveReferenceQuery`: a note the
content no longer backs is dropped the same way. Auto-memory `project-recipe-notebook`.

## How to Add a New Controller

1. `Swift/Controllers/MyController.swift`: subclass `TGControllerBase`, mark `@unchecked Sendable`,
   and override `attachHandlers(to:lingo:)` (create the Router, register paths — button text for
   ALL locales via `buttonsForAllLocales`), `generateControllerKB(session:lingo:)` (the persistent
   keyboard) and `unmatched(context:)` (call `super.unmatched()` first — it skips the global
   commands and answers `/settings` and `/menu`; a screen no command may leave overrides `openSettings`, one whose keyboard
   depends on more than the session — a fight, a live duel, the walk — overrides `restoreKeyboard`). Callback handlers must be `static`.
2. Register it in `AllControllers.swift` — a `static let` built with its `routerName`, added to `all`.
3. Transition from another controller by setting `context.session.routerName` and calling
   `saveAndCache(in: context.db)`.

The full code samples: `.memory/controller-pattern.md`.

## Key Patterns

### Localization

**The player is addressed as «ви» (uk).** Every Ukrainian string that speaks to the player
uses the formal plural — `ви / вас / вам / ваш`, present `-єте/-ите`, imperative
`-іть/-те` — NPC speech included. That settles past tense and adjectives on its own, so the
only thing left that declines by gender is a **noun naming the player**.

**One exception, and only one**: the innkeeper's recipe lessons — the six
`recipe.<id>.taught` lines — say «ти», by the owner's decision. It covers those lines and
nothing else: the `quest.recipe_learned` line under them, his board and the rest of the tavern
stay «ви». Under «ти» a past tense or adjective about the player declines by gender again, so
such a line goes into `uk.json` as `.m`/`.f` — the render site falls back to the gendered
lookup by itself.

**Ukrainian agrees with the NOUN being named** — «лук зламав**ся**», «чоботи зламали**сь**»,
«Шахта заповнен**а**» but «Курник заповнен**ий**». Items declare `item.<id>.gender` and plots
`plot.type.<type>.gender` (`m` · `f` · `n` · `pl`), **in `uk.json` only**: gender belongs to
the WORD, not the object, and English never asks. The suffix rule itself is
`Lingo.localize(_:agreeingWith:locale:)` — ONE implementation, which
`ItemDisplay.localize(_:agreeingWith:lingo:locale:)` wraps for items; a new kind of noun
looks its gender up and calls the same function rather than copying three lines and
forgetting `pl`. The validator warns on a missing declaration and errors on a bad one, for
both kinds.

**An enemy's name is nominative only, and so is a player's nick.** Content stores one form and
a free-form nick cannot be declined, so a line makes the name its SUBJECT or sets it after a
dash — «… — %{enemy} втрачає N ОЗ» — never after a preposition or as an object («по %{enemy}»,
«від %{nick}»). After any copy edit that touches `%{enemy}` or `%{nick}`, run the sweep in
`.memory/localization.md` (auto-memory `project-combat-lines-and-death-screen`).

**Gendered text (uk feminitives):** a string that names the player with a gendered noun uses
`lingo.localize("key", gender: session.gender, locale: ..., interpolations: ...)`, which
looks up `key.m`/`key.f` for `uk` and the plain `key` for English — so **never duplicate
English**, only `uk.json` gets `.m`/`.f`. Player gender is `User.gender` ("m"/"f", nil=male),
chosen at registration step 1. When new copy names the player, either add `.m`/`.f` + the
overload, or phrase around the noun.

**A string whose point is a NUMBER routes through `lingo.localize(key, count:, locale:)`.**
Ukrainian has three noun forms, so `uk.json` carries `.one`/`.few`/`.many` and English keeps
the plain key. The rule is `UkrainianPlural.form(for:)` in `ROIContent`, and its one trap is that
**11–14 take `many` despite ending in 1–4**: «21 срібник» but «11 срібників».
**A unit is copy too:** «%{km} км» lives in the locale line, never as a Swift literal beside the number
(`exploration.depth_line`).

Key lists, the three-way sweep that catches a missed mid-sentence imperative, and the full
rationale: `.memory/localization.md`; auto-memory `feedback-formal-address-vy`,
`project-item-grammatical-gender`.

### Daily resets (`Swift/Helpers/GameDay.swift`)

**RULE — every "once per day" system keys off `GameDay.stamp(...)`, never off a
raw calendar date.** The in-game day rolls at **12:00 Kyiv, not midnight**. Store the `yyyy-MM-dd` key `stamp(date)` returns beside the counter and compare
keys to detect a rollover (`ArenaProfile.fightsSpentToday`, `QuestProgress.dayStamp`).
`secondsUntilNextRollover(from:)` gives the countdown for screens that show
"new jobs in Xh Ym".

**The fortune teller is once a game day too**: the next card waits for the LATER of the drawn
card's window — the end STAMPED on the card at the draw, so a `/reload` cannot cut a running card
short — and `GameDay.nextRollover(after:)`. `User.fortuneAvailableAt` is the one place it lives:
the fortune screen, `FortuneService.draw` and the watchman all read it. Auto-memory
`project-fortune-once-per-game-day`.

**A card can be dispelled, and only a dispelled card replaced.** «🕯 Відчарувати» ends the FREE card's
duration effect; only then is ONE «🔮 Друга карта» on sale, and it is final. `FortuneStage` answers both questions for the
screen, its buttons and `FortuneService`; the dispel KEEPS the stamped window, so the free card never comes sooner. **No
dispel of a one-shot or of the second card, no second card after a card that ran out** — do not
add one without asking. **The deck's odds follow the player's level** (2026-12-27, `spec-vigor-chance.md` §7): no Devil or Death below 10, the Vigor savers
never above their 1 in 22 and down to 2% together by 20 — `fortune.json` → `minLevel` / `fade`, dealt only through `FortuneCatalog.draw(atLevel:)`, never `randomElement()`. Auto-memory `project-fortune-dispel-and-second-card`.

### Player-visible photos (capital / estate / location backdrops / registration / lore)

**RULE — every player-visible image goes through `sendCachedPhoto(...)`
(`Swift/Helpers/PhotoCache.swift`), no exceptions.** It captures Telegram's `file_id` on
first send and reuses it forever, so newly-added art is cached the first time it is shown —
there is nothing extra to register. Never call `bot.sendPhoto` directly for player art, and
note `TGBot.sendMessage(session:text:…)` has **no `photo:` parameter** on purpose. (After
swapping an asset file on disk, restart the bot so the stale in-memory file_id is dropped. A
NEW file needs no restart: a missing asset is never cached.) The call: `.memory/controller-pattern.md`.

**A screen that gains art turns every in-place redraw into a CAPTION edit, capped at 1,024
characters against a message's 4,096** — and neither `sendCachedPhoto` nor `editScreen` trims:
an overlong caption arrives as text without its picture, and an edit over one never draws. Before a file goes into a slot, measure the
screen's worst case in Ukrainian (in UTF-16, like an alert), every sub-screen edited over the
same message included. Auto-memory `project-screen-art-slots`.

**«💬 Чат гри» is one line, `ChatLink.under`** (the square, both streets, the tavern's and the market's first screens, the restart notice; not the
estate, the registration's welcome, the 12:00 notice or the forest). A screen that may go as TEXT turns the preview off (`linkPreview: false`).

**RULE — every in-place screen redraw goes through `editScreen(...)`
(`Swift/Helpers/ScreenEdit.swift`).** Telegram edits a message's TEXT or its CAPTION, never
either, and which one a screen has depends on whether it was sent with artwork — so
`editMessageText` against a photo fails; `editScreen` falls back to the other field and logs the
recovery. Never call `editMessageText` / `editMessageCaption` directly.

**A room of the estate wears its own picture by a swap in place**:
`editScreen(_:art:…)` changes the photo of the estate's one message, and `EstateController.screenArt`
names which screen wears what — the house and the root put the manor back. A new room's picture is a
file in `Assets/estate/` and a line there, never a second message.

**A message whose buttons you will one day need to take away must have its id kept.**
`_ = try? await bot.sendMessage(...)` throws away the only handle on it, and the buttons then
outlive the state they act on. Store the id beside that state (`PendingChallenge.inviteMessageId`)
and close the bubble on EVERY path that ends it, not just the happy one — `editScreen(...,
replyMarkup: nil)` with the outcome in place of the question. Auto-memory `project-close-the-bubble-you-opened`.

**A picture that does not go falls back to text inside `sendCachedPhoto`** (any error but a blocked player's 403 —
`IMAGE_PROCESS_FAILED`, an overlong caption, a timeout; `[PHOTO]` in the log): the photo is often a write's only RECEIPT, so never add a per-call fallback beside it.
Auto-memory `project-tarot-reveal-fallback`.

Photos are **kept in chat history** — nothing is deleted (auto-memory
`project-tavern-dice-cleanup`). **One exception: the road card.** A trip shows ONE card
(`Assets/travel/road.jpg`): `CapitalController.sendRoadCard` sends the new card for setting out,
a turn-back or "how long is left", then deletes the previous card of the SAME trip. Arrival
forgets the id, so a trip's last card stays in history. **The card carries the inline «⏳ Статус»**
(a popup with the time left, `onTripStatus`, claimed in Main's catch-all), so the road's reply keyboard
rides on a short line sent just above it («👇 Передумали — …»), replaced with the card; arrival strips the
last card's button and deletes the line AFTER its own message has brought the next keyboard.

**Exception — tavern dice (24 h sweep).** Telegram refuses to delete a **dice** message in a
private chat until it is 24 h old, so `TavernCleanupService.record(...)` logs every message id
into `tavern_game_messages` and a background sweeper deletes each once it ages past 24 h.
Auto-memory `project-tavern-dice-cleanup`, `reference-telegram-dice-24h-delete`.

## Environment Variables

Required in `.env` (see `.env.example`):
- `TELEGRAM_BOT_TOKEN` — from BotFather
- `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` — PostgreSQL

Optional:
- `ROI_OPEN_ACCESS` — `1`/`true`/`yes`/`on` opens the door (see Access above); read at boot.
- `ROI_MOVED_TO` — the new bot's username: the closed door answers «Гра переїхала: @…» instead of asking for an invite or
  refusing an old one (the old bot — the owner's test bot on the Pi since 2026-12-19), and it keeps the door SHUT even with
  `ROI_OPEN_ACCESS` set; read at boot.
- `ROI_PROJECT_PATH` — a real environment variable, not `.env` (the `.env` is found through it).

## Instructions for AI Assistant

### Memory Management
- Read `.memory/INDEX.md` at session start for orientation
- After completing significant work, update `.memory/sessions.md` with what was done
- Update `.memory/status.md` when features are implemented or plans change
- Update `.memory/file-map.md` when new files are added
- Keep `.memory/` files concise — facts and references, not prose
- **`MEMORY.md` has a hard cap.** Claude Code loads it only up to 200 lines / 25,000 characters
  (UTF-16 units) and cuts the rest — the newest entries, at the bottom. Keep each index line one
  line under ~200 chars; the detail lives in the memory file. `CLAUDE.md` warns above 40,000
  chars (200k-context model): a rule gets 1–3 lines here, its story goes to memory.

### Documentation Updates
- Update `TODO.md` progress markers when tasks complete
- Add new localization keys to both `en.json` and `uk.json` simultaneously
- Write new uk player-facing copy by the Localization rules above («ви»; `.m`/`.f` only for a gendered noun naming the player)
- Keep `uk.json` free of English game-stat tokens / loot slang — use the UA glossary (`ОЗ`, `Досвід`/`досвіду`, `Снага`, `АТК`, `ЗАХ`, `здобич`, and `рівень` for the estate's, bag's and weapon's tier — **never «тир»**, auto-memory `feedback-tier-is-riven`; the bag's room is «місць» and a place for a plot «Ділянка N» — **never «слот»**, `feedback-slot-is-dilyanka`; a potion is «настоянка» — **never «зілля»**, `feedback-potion-is-nastoyanka`, while the code keeps `potion`); English tokens (HP/XP/ATK/DEF/Vigor) stay only in `en.json`, and code and docs keep saying `tier`. Full table in `.memory/localization.md`.
- If adding new controllers/models, update the file map in README.md's Project Structure section

### Git Workflow
- When a task is finished, ask user explicitly: "Task done. Commit?"
- On confirmation, generate a short compact commit message (no co-author line)
- **Never push.** Push operations are manual, user-side only.
- Stage only relevant files, never `git add -A`
- **A fix to an earlier UNPUSHED commit goes into that commit** when the owner asks: an `amend!`
  commit, then `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash <parent>`. Check the final tree
  against the pre-rebase one and re-record every hash that changed. Never rewrite anything already
  on `origin`. Auto-memory `feedback-fold-fixes-into-their-commit`.

### Running the bot — ASK FIRST

- **Never start, restart or stop the bot without explicit permission.** This covers
  `pm2 start / restart / stop / delete` on the server (and on the Pi) and killing a local run: a restart chosen by the
  assistant lands unseen changes in a game other people may be playing, with nobody watching.
- **Do the work up to the last step, then hand over the command.** Edit, build,
  `roi-content validate --strict`, `swift test`, `simulate`, the digest, copy files
  where that was asked for — then stop and say plainly that the change is **not live**
  until the user runs it:
  - `pm2 restart ROI` (on the server, `ssh artania@95.217.16.79`), or
  - `/reload` in Telegram when only `content/data` changed — tuning tables included,
    since the catalogs are computed `var`s over the snapshot.
- **A restart that tells nobody** (2026-12-25, for the night): `touch .quiet-restart` beside `.env` right before it; that one boot skips
  «Артанія прокидається…» and removes the mark (`QuietRestart`). Otherwise every registered player gets the notice, without a sound.
- **Builds are exempt** — they disturb nobody. But a build is only ever half the job,
  and saying so is part of the handover.
- **Production is `@artania_gamebot` on the Hetzner server since 2026-12-15 19:58** (`ArtaniaDB`, the same token as before — no
  Revoke yet). **The Pi runs the TEST bot since 2026-12-19** (`@ROfIr_bot`: the OLD bot's token, `roi_test`, `ROI_MOVED_TO`), never
  `pm2 save`d — a Pi reboot leaves it stopped. **The Mac's `.env` still holds production's token: never start a bot on the Mac**
  until it holds another one — it would take production's updates. **A NEW token for
  `@artania_gamebot` stays advised** (Revoke in @BotFather; the bot, its chats and its stars stay — the token was typed into a chat):
  the owner pastes it into the server's `.env` himself; never ask for a token in the chat, never print one. **The test bot is under
  the same rule — ask before starting, restarting or stopping it.** Auto-memory `project-test-bot`, `project-hetzner-server`,
  `never-start-the-bot` (the `debugserver` trap).
- **The bot restarts itself when its poll loop dies, and that is the one automatic
  restart.** `PollWatchdog` exits the process when no `getUpdates` has COMPLETED for 120 s,
  and pm2 starts the same build again — it deploys nothing. **It measures on `ContinuousClock`,
  never `Date()`**: the Pi boots hours behind and NTP's step read as a freeze. **The SDK's rate limiter stays OFF**
  (`apiRequestLimitLongPolling: nil` in `configure`): its `LimiterAsync` deadlocks the poll loop
  after a burst. Never turn it back on, or upgrade the SDK, without re-running the burst test.
  A `[WATCHDOG]` line in the log is a freeze that happened; read the minutes before it, don't
  just enjoy the restart. Auto-memory `project-poll-loop-freeze`, `.memory/tech-stack.md`.

### Code Conventions
- Handler return type: `async throws -> Bool` (the rest of a controller's shape: "How to Add a New Controller")
- Use `context.bot.sendMessage(session:text:...)` over `context.respond()` in controllers
- Follow existing file header format (Created by / Maintained by)
- New models need corresponding migrations
- **A migration that rewrites rows runs its body in `database.transaction`.** Fluent records a
  migration only after `prepare` returns and wraps nothing in a transaction, so a throw halfway
  leaves it half-applied AND unrecorded, and the next boot applies it again — and a shift or a
  re-seat is not idempotent. Rehearse a deploy's migrations off the production host before the restart
  (auto-memory `reference-deploy-rehearsal`). **A content check inside a data migration asks only
  when there are rows to rewrite**: a fresh database runs every migration at its first boot, and a
  later content edit must not stop it (the review of 2026-11-15).
- Keep Telegram callback_data under 64 bytes
- Hand-edit `content/data/*.json` in the house style already there (`"key" : value`, keys
  sorted, 2-space indent) — a default python re-emit reformats every line and buries the real
  change. The one proven exception: `json.dumps(obj, indent=2, sort_keys=True, ensure_ascii=False,
  separators=(',', ' : ')) + "\n"` reproduces every file byte for byte; Swift's `JSONEncoder` and
  a DTO round-trip do NOT. Auto-memory `reference-house-json-style`.
- **Never read a `@Field` that neither `init` nor the database gave a value** — Fluent fatal-errors and the bot dies (`@OptionalField`
  returns nil instead). A freshly created `User` is the cached session itself, so `User.init` assigns every field a handler may READ
  before the player sets it (`nickname`, 2026-12-06: registration's step 2 read it and stopped the process).
- Never interpolate an Optional directly into a player-facing string (`"\(item.icon)"` prints `Optional("🪖")`) — unwrap it (`item.icon.map { "\($0) " } ?? ""`). A clean build won't catch this; verify new strings actually render. (Same vigilance as the Lingo emoji-before-`%{}` rule in `.memory/localization.md`.)
- Text nobody curated — a Telegram name, validator prose, anything stored as typed — goes through `TelegramHTML.escaped` before an HTML message. Telegram refuses the whole message, and the throw takes the rest of the handler with it.
- **Dead-looking code kept on purpose — do not delete:** the passive report's unread `stepsTaken` (the Pi's binary decodes it as required, so a rollback would strand a report) and the `walkRoomDoubleSpeed` knob (deleting it moves the digest a restart is checked against).
