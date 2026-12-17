# ROI Project Memory Index

Session-persistent knowledge base. Each entry links to a detailed file. **This is an
index — one line per entry.** Narrative belongs in `sessions.md` (what happened when) or
`rebalance.md` (what was decided and why); rules belong in `CLAUDE.md`.

## Architecture & Stack
- [Architecture Overview](architecture.md) — Router-controller state machine, app lifecycle, dispatcher chain, per-user serialization
- [Tech Stack](tech-stack.md) — Swift 6.2, Hummingbird 2, Fluent, swift-telegram-sdk, Lingo
- [File Map](file-map.md) — Source tree with purpose annotations per file (canonical; covers `Modules/` and the test suite)
- [Content Pipeline](content-pipeline.md) — Data-driven catalogs and tuning tables: JSON layout, loader/validator, snapshots, the item stat budget, the archetype table, hot reload, and the verification discipline

## Patterns & Conventions
- [Controller Pattern](controller-pattern.md) — How to build/register controllers, routing, keyboards, refusals, the fixed order inside `unmatched` (prompts → stray number → re-render, or the menu line on an inline-only screen)
- [Session & Auth](session-auth.md) — User model, session cache, the access gate (invite-only, or the open door since 2026-10-07), background writers
- [Localization](localization.md) — Lingo setup, JSON structure, «ви», player gender, item gender, the UA glossary

## Operations
- [Live ops — the public test](live-ops.md) — **since 2026-10-07**: the open door, crediting zlatnyks by hand in DBeaver (2026-10-11), changing one player's gender or wiping one character (2026-10-12), telling a frozen poll loop from a dead network, the player-activity snapshot SQL and its reading traps, what the first evening showed, day two's starving play, day four's repair complaint with its wear SQL (2026-10-10), and a verified player FAQ with sources and ready replies (the expedition there and back added 2026-10-12, the vanishing keyboard 2026-10-21, lost armour 2026-10-22, where iron drops amended and when the expedition report comes 2026-10-23, the stronger beasts 2026-10-30, the repair's fixed ÷ 50 and a plot's build order 2026-10-31, the hazel in slot 1 2026-11-01, the trophies and the plants 2026-11-05, a discard that cannot be undone 2026-11-07, where iron comes from after the plot-levels deploy — the forest's ore, iron before T3 bought from the trader or at the Базар — 2026-11-13; a tarot card drawn with no message, how long until full HP, «sell all» at the trader 2026-11-22/23), how to read Велесова ніч (the board, the notices, the flasks, who is inside, what shows when), and how to tell a boot's false `[WATCHDOG]` line from a freeze (2026-11-22), refunds and missed payments for Telegram Stars (`/refund`, `/reconcile`, never a hand credit — 2026-12-04) and opening the invite-a-friend programme (`opensAt` = the wipe's moment — 2026-12-05), and the move to `@artania_gamebot` — planned for the Pi on 14.12, done 2026-12-15 19:58 on a Hetzner server on a FRESH database, what that cost, the old plan's traps for the next wipe, day one of the new game read (2026-12-16: the decree #8 wall, decrees done and not reported, 0 Vigor, the estate-name step) and its per-player SQL; crediting zlatnyks on the server with a message of their own (2026-12-16)

## Game Design
- [Game Core](game-core.md) — GDD summary: classes, vigor, exploration, combat, estates, rest
- [Implemented vs Planned](status.md) — What exists now vs what the GDD describes, plus the rebalance phase table
- [Rebalance](rebalance.md) — Audit findings, locked decisions, the calibrated math model, the phase tracker and the per-phase lessons
- [Class sets concept](class-sets-concept.md) — **PARKED 2026-10-05, nothing approved**: three class branches L10–40 (5 pieces with the off-hand, 75% growth, ×1.19 on the set's own members), per-piece stats, the fight impact (+65–71% survivability at L20, so it ships only with a bestiary re-solve), Master commissions sized to fit a bag, four unanswered forks, and the formulas to re-derive every number

## Content specifications (in the repo, not here)
- [`content/spec/`](../content/spec/) — **five approved, Phase 9 closed 2026-09-01, plus `king.md` (2026-09-21), `event-veles-night.md`, `spec-tinctures.md` (2026-11-07), `spec-wagon.md` (2026-11-08), `spec-horse.md` (2026-11-09), `spec-winter-forest.md` (2026-12-01), the Christmas event's two (2026-12-03), `spec-stars.md` (2026-12-04), `spec-referrals.md` (2026-12-05) and `spec-names.md` (2026-12-06).** Every number is printed by `roi-content spec` and quoted inside `<!-- generated -->` markers, so drift is mechanically detectable
  - `spec-progression.md` — the XP ladder, unlock gates, the level↔km rule (superseded 2026-10-02 by `spec-bestiary.md` §10); §7 (2026-10-24) what a plot costs; §8 (2026-11-01, live since 2026-11-05) the hazel — a plot every estate starts with, in slot 1, never chosen; §9 (2026-11-11 → 11-12, live since the 2026-11-29 17:10 restart) plot levels — six levels a plot, a step = the build recipe × 2(L − 1) + silver, the mine's ore on its own clock smelted in the workshop, the ingot 10 🔩 + 2 🪵 that the trader buys at 120 and never sells; §9.2.21–22 (2026-11-13) the forest's ore in iron's place, iron before T3 only bought
  - `spec-bestiary.md` — the roster, zones and loot; §10 (2026-10-02) is tier 2: 14 creatures numbered by depth, the XP level-gap penalty off; §11 (2026-10-03) is creature strength by estate tier; §12 (2026-10-20) the forest past its km-49 horizon; §13 (2026-10-23) foraging without zones — every material at every km, clay the rarest; §13.6 (2026-11-13, live since 2026-11-29) the forest yields ore, never iron — iron's weights, 2–4 a find; §14 (2026-10-30) №5–14 a level up, each keeping its share of the contract, and why not the §10.8 method; §15 (2026-11-05) five kill trophies shared across the bestiary — venom, feather, fang, horn, claw — 5% from №1–4 and 15% deeper, the last loot row, the trader buys none until they have a use; §16 (2026-11-05) plants — a sixth step event, 3 steps of 100 taken from «тиша», one pool for the forest (thyme, St John's wort, wormwood, pasque flower at 4:3:2:1), schema v31
  - `spec-items.md` — a FRAME, not a list: the gear ladder and the 40%-of-curve wardrobe gap; §9 (2026-10-04) is the weapon ladder by player level and the Master's lesson; §10 (2026-10-05) is durability as the item's own, the Forester set at 50 with its prices ×5/3; §11 (2026-10-06) is the Master's enchant as the armour's ladder — the gear ladder of §4, built, and gated by its price where the weapon's is gated by level; §10.2 amended 2026-10-10: the repair halved, and 2026-10-24: back at 0.5
  - `spec-sets.md` — a set bonus multiplies its OWN members; set strength is a ladder topped by the 25% ceiling; §5's note (2026-10-05) points at the parked class-sets concept; §2's amendment and second table (2026-10-06): the members climb by the enchant now, so the Forester's flat bonus rots
  - `spec-economy.md` — silver has almost no sink; §2 amended 2026-09-02 by its own measurement; §4 amended 2026-10-10 (the repair halved on live data; the fortune teller joins the sinks table) and 2026-10-24 (the wear softened; the repair back at 50% of value); §7b (2026-10-11) the zlatnyk and the Chancellery, its price printed by `spec economy`; the opening block re-measured 2026-10-23 after the forage change; §3 gains the trophy column (2026-11-05), §4's sinks her tinctures (2026-11-07)
  - `king.md` — the King's decree chain: 43 decrees (39 until §6), levels 1–25, one open at a time; §6 (2026-11-14, `5ea1c2b`, live since 2026-11-29) the iron package — «Камінь і залізо» asks stone and ore, «Руки майстра» a smelt, four new decrees (a built plot at level 2 / 4 / 6, a tincture brewed; a player past a new decree skips it), the three iron jobs, the copy (§6.6), what the build decided (§6.8), the jobs' XP curve (§6.9); §6.10 (2026-11-22) the pre-deploy review's fixes picked by quiz and what was left as it is
  - `spec-tinctures.md` — the fortune teller's cauldron (2026-11-07, live since 21:16 that day): five recipes, her fee, a share of the bar, the Sleep Tincture's ward, what was measured; §7 (2026-11-14, `5ea1c2b`, live since 2026-11-29) her job board — the fourth quest NPC: herbs, venom, feather, a brew, paid in 🪙 + 🍖
  - `spec-wagon.md` — the stable's wagon «🫏 Віз» (2026-11-08, live since the 2026-11-10 23:05 restart): 200 places for anything the warehouse takes (gear a copy at a time), a 3-minute crossing when it comes along (the estate's door asks), four lengths at 100 / 190 / 670 / 2,160 🪙, the bag's second store in town, unloaded at home, out of the forest; the live warehouses it was sized on
  - `spec-horse.md` — the stable's Rysak «🐴 Рисак» (2026-11-09, live with the wagon since 2026-11-10 23:05): a crossing of 1 min 30 s, four lengths at 50 / 100 / 340 / 1,080 🪙; the wagon sets the pace when it rides along
  - `spec-stars.md` — **zlatnyks for Telegram Stars, signed off and built 2026-12-04, LIVE since the 2026-12-15 move**: «⚙️ → 💛 Донат» (named «💛 Допомога грі» until 12-15) sells 20 / 50 / 100 / 200 🟡 at 5 ⭐; the terms once (version 2 since 2026-12-06: 30 days' notice and no refund if the game closes, 18+ only); `/terms`, `/paysupport`, `/refund`; the ledger and the carry-over survive a wipe (§4.8: `WipeForTheMove`); §2.4 SUPERSEDED — the stars shipped with the move to `@artania_gamebot` (15.12; no test payment was ever made) (§2 the owner's quizzes, §6 what the build decided)
  - `spec-referrals.md` — **the invite-a-friend programme, signed off and built 2026-12-05, LIVE since the 2026-12-15 move**: both sides at the newcomer's levels 5 / 10 / 20, 200 / 500 / 1,000 🪙 + food, brand-new accounts only (the move's fresh database made every old player new), «🎁 Забрати» on its own screen «👥 Запросити друзів» since 12-15 (§4.6); `opensAt` = 14.12 20:00 (§7)
  - `spec-names.md` — **the name rules, built 2026-12-06 (`714cb02`), LIVE since the 2026-12-15 move**: what a nickname, an estate's and a guild's name may hold (' - _ . between letters, Latin diacritics, one emoji at each end), unique nicknames by `uniqueKey` — held by the database since `38fdea0` (`users.nickname_key`, UNIQUE) — `/rename`; the word filter drafted and declined (§3), the deletion tool not needed for now (§1.8), §8 what is still the owner's
  - `spec-chancellery.md` — **signed off and built 2026-12-16, committed `7efd29e`, priced 50 / 50, LIVE since 2026-12-17 23:44**: two new charters in the Chancellery, «📜 Грамота про зміну імені» and «📜 Грамота про зміну назви маєтку» (every charter's name begins «Грамота про зміну …», the owner's rule); only the price limits them, the old nick is free at once, nothing free, the guild's later; the prices the owner's, nothing deployed before them
  - `spec-brychka.md` — **signed off and built 2026-12-17, priced 30 / 150 🟡 for a day / a week (the month dropped), LIVE since 2026-12-17 23:44**: «🫏 Бричка», the zlatnyk wagon — the same wagon (200 places) for 🟡 in the Chancellery, 1 / 7 / 30 days, a crossing of 1:00 (faster than the Rysak), one wagon clock with the fast part first (`wagons.fast_until`), the door asks nothing, the stable warns; the prices the owner's
  - `spec-compass.md` — **signed off, built and rehearsed on a scratch Postgres 2026-12-17, LIVE since 23:44 that night**: «🧭 Компас», one-time, from the Chancellery — every death leaves its bag on its km (the last death's only; not the manor's; the ward keeps the old one); a walk with a Compass finds it on that km as a list (take what fits); leaving the km ends the stash and spends the Compass; a 🏕 death leaves one, a 🏕 run never picks it up; the death screen says nothing; the price the owner's
  - `spec-skakun.md` — **signed off and built 2026-12-17, committed `aa63b39`, priced 20 / 100 🟡 (day / week), LIVE since 2026-12-17 23:44**: «🏇 Скакун», the zlatnyk horse — 1:00 like the Brychka, carries nothing (never speeds the wagon), cheaper than the Brychka at every length (a validator rule), 1 / 7 / 30 days in the Chancellery, one horse clock with the fast part first (`horses.fast_until`); the prices the owner's
  - `spec-help.md` — **the player's guide, built 2026-12-06 (`79fe411`), LIVE since the 2026-12-15 move**: `/help` and «⚙️ → 📖 Довідник», section → topic in one message, every number from the live content, the claims in words pinned by `HelpTests`; §2.3–4 (2026-12-15) the chat's link `chat.url` and «⚖️ Правила гри» (`rules.url`), no link preview; what it leaves out
  - `spec-winter-forest.md` — **signed off and built 2026-12-01 (`af37fd4`), LIVE since 2026-12-02 00:26**: winter (1.12 → 1.03, Kyiv) in the forest — the trip's two winter lines, the silver's two, the hunter's fire (2/100 from the finds, roasts up to 2 🥩 → 🍗, active walk only), the trader's sled (🍖 2 → 15 🪙 at L1, the purse empty one help in three); each once a walk; `spec winter` prints §2a
  - `event-veles-night.md` — **Велесова ніч (2026-10-29, live since 2026-10-31 02:01)**, the first holiday: the mythology checked, the story, the schedule (Sat 31.10 → Sun 01.11), every approved uk line, the manor's bats and rats (lines from `roi-content spec events`), what the build decided on its own; the 10-31 changes with dated notes (the capital from 12:00 via `artFrom`, the fortune teller's noon line, the scribe's story naming days)
  - `event-christmas-2026.md` — **«Зимові знамення» (named 12-06; «Три знаки зими» before), part 1, signed off and BUILT 2026-12-03, audited and committed 2026-12-04 (`28603e4`), LIVE since the 2026-12-15 move, opens Fri 18.12 12:00, never walked in Telegram**: the frame (a holiday without a manor, schema v35) and the wolf cub — found on km 1–5 of an active walk (13% a step, sure on the step onto km 1 heading home), four stages on each cub's own schedule (§5 by `spec events --event christmas_2026`), feed / stroke once a game day for «🤍 Турбота», the chase-off from the teen, the farewell at 6.01 12:00; copy В1–В18; §9 what the build decided; §10 (2026-12-06) the eight pictures — the cub's four and four scenes, their files, format and slots
  - `event-christmas-2026-part2.md` — **part 2, written from the owner's quiz decisions and BUILT 2026-12-03 with part 1, committed 2026-12-04 (`28603e4`), LIVE since the 2026-12-15 move, opens Thu 24.12 17:00**: the carolers (a window lit for 3 🌰 + 3 🫐 → a bowl of kutia, a carol +2 h on a plot over its capacity, 🌟 to both sides), the wondrous deer (a km a day per player, tracks, the km's beast, «🙇 Вклонитися» 5 🌟 or the shot's golden antler sold to the sled's stranger for 100 🪙), the finale's 🌟 total (thresholds and prizes still the owner's); §4 what the build decided, §4.11–16 what the 12-04 audit fixed
- [`content/ads.md`](../content/ads.md) — ad texts for Telegram channels and chats (2026-12-05): three detailed channel variants and ten chat posts, one audience each; the lines that date are listed at its top
- [`content/lore.md`](../content/lore.md) — the world: families, the three wilderness zones (names and art only since 2026-10-23, not forage), visual reference. `content/bestiary.md` is pre-rebalance reference, marked SUPERSEDED

## Where the work stands

- **State, next action, open threads: `Prompt.md`** — the only place the current commit, the
  digest baseline and the next action are kept. Open items and the unwalked surfaces: `TODO.md` →
  "Open, decided but not done" and "Walk list".
- **What each commit did: [Session History](sessions.md)** — the **Commit index** at its top is the
  single changelog (hash → what it did, 2026-09-09 onward), then a dated entry per session and a
  `## Deploy —` entry per restart; the superseded digest baselines sit under the index.
- **What was decided and measured: [Rebalance](rebalance.md)** — the per-phase decisions and the
  calibrated model, then the post-rebalance research, each with its rebuild recipe: tier 2's
  expedition model, the estate scaling, the arena duel, the weapon ladder, the tarot's Vigor
  multipliers, the armour enchant, the fortune teller's dispel and second card, the repair
  measured on live play (2026-10-10), the zlatnyk and the Chancellery (2026-10-11: the session
  cache, the shelf, the class change measured), the delivery jobs against buying (2026-10-11), and
  the passive expedition there and back (2026-10-11/12: the teleport, the death rates, the stride
  and the governor's rules, the harness recipe), the forest's Defend (2026-10-13), and foraging
  without zones (2026-10-22/23: the shapes, the clay variants, the price worked and postponed, the recipe;
  then the price decided the same night, 24 / 12 with «Мʼясо в глині» re-cut), the wear and the repair
  (2026-10-24), and the forest's Defend set by numbers (2026-10-27: the telegraph declined, the value per
  tap, the three classes made equal, the barrier's cut-and-spark line, Shadow Veil held, the harness), and the
  stronger beasts, measured and parked (2026-10-27, night: the re-levels, the level shift, the estate step, the
  harness), then re-read and decided (2026-10-30: №5–14 a level up, the shift kept, the lines keeping their share
  of the contract, and why not the 10-02 method), and the tinctures (2026-11-07: why a multiplier on DEF barely
  registers, what a walk costs, the supply, the thrift's rounding, the harness), a pointer to where plot levels' research lives
  (2026-11-11 → 12: `spec-progression.md` §9.8), and the forest's ore in place of iron (2026-11-13: the model, the five options with
  the food they cost, a step's chance of ore by band, iron before T3, the rebuild recipe), the arena's parry (2026-11-15) and
  the parry across a level gap (2026-11-16, kept as built), and the rest's lost fraction (2026-11-22: tapping healed up to 1.94×
  slower, the carry, the timer, the rebuild recipe), the arena riposte's level gap (2026-12-05, left), and the techniques at
  10 / 15 / 20 (2026-12-16: what the kit saves at levels 15–19 before and after, the rebuild recipe).
- **The rules all of it produced: `CLAUDE.md`** — the rule and the trap; the story lives here or in
  the auto-memory bank, and every "never do X" guard stays in the repo doc
  (`feedback-docs-keep-the-rule`).

## The auto-memory bank (outside the repo)

Lives in `~/.claude/projects/-Users-cosmos-RestOfIryna/memory/`, indexed by its own `MEMORY.md`,
which loads every session — so it is **not** listed here. The split in force: the repo doc keeps
the RULE, the auto-memory keeps the REASON. Each `CLAUDE.md` rule names the auto-memory behind it
inline; follow the rule you are about to break. **Do not copy its entries into this file** — the
third-copy pattern `feedback-docs-keep-the-rule` was written about.

## Session Log
- [Session History](sessions.md) — Chronological log of what was done per session
