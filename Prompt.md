# ROI Session Primer

Read this first, then `.memory/INDEX.md`. `CLAUDE.md` (loaded every session) holds the rules; this
file holds only the live state, the open threads and the next action. Everything else has one
home: the changelog is the **Commit index** at the top of `.memory/sessions.md` (a dated entry per
session, a `## Deploy —` entry per restart); decisions and measurements, `.memory/rebalance.md`;
open items and the walk list, `TODO.md`; what the shipped game does, `README.md` → Roadmap and
`.memory/status.md`; the pipeline, `.memory/content-pipeline.md`.

## ⏳ ACTIVE WORK — the public test: player support, live-play polish, small features

**Since 2026-10-07 18:34 the game is public** (`ROI_OPEN_ACCESS=1`) and the owner relays players'
questions into the session. Answer from the code and data with a ready Ukrainian reply;
snapshots, reading traps and a verified FAQ: `.memory/live-ops.md`.

The pre-release rebalance is done and deployed (Phases 3–11). What is in flight is **fixing what
playing the deployed build reveals**, plus the small features the play asks for — every defect so
far came from someone PLAYING, none from a test. The newest work, NOT live, is **plot levels, the mine's ore and the workshop's furnace**
(2026-11-11, `spec-progression.md` §9, schema v34 — see "Where the last sessions stopped"), with **the forest's ore in place of
iron** (2026-11-13, `spec-bestiary.md` §13.6), which ships with it — and with them everything committed through 11-23: the iron
package, the arena's parry, the 11-22 review's fixes, the tarot reveal's fallback, the rest's timer and «Продати всі» (Next action 00).
Before it, live since the 2026-11-10 23:05 restart, **«✅» after a button's name** (2026-11-09) on **a double tap paying once on the enchant, the estate and the Training Ground** (2026-11-09) and **the stable's Rysak «🐴 Рисак»** (2026-11-09, `content/spec/spec-horse.md`) and **the stable's wagon «🫏 Віз»** (2026-11-08,
`content/spec/spec-wagon.md`), shipping together; before them, live since 2026-11-07 21:16, **every discard asked**, on the **fortune teller's
tinctures**, on the kill trophies and the plants (`content/spec/spec-tinctures.md`). The premium currency is
the zlatnyk («златник» 🟡), credited by the owner by hand in DBeaver and spent in the palace's
Chancellery («🟡 Канцелярія», code `treasury`) on a class change. Gear work so far: durability as
each item's own (`bf15669`) and the armour's ladder through the Master's enchant (`bad142b`,
`spec-items.md` §11); class sets are parked (`.memory/class-sets-concept.md`). The armour's ladder
shipped WITHOUT the bestiary re-solve, which holds only at its price — a cheaper enchant or
anything stronger still needs the re-solve (auto-memory `project-post-rebalance-package`).

### Where things stand right now (git as read 2026-11-23; the Pi as read 2026-11-23)

| | |
|---|---|
| HEAD | **this commit** (the records synced after 11-22/23, a dead pair of locals removed — and `f319909`'s hash fill), unpushed. Under it, unpushed: **`f319909`** («💰 Продати всі (N) · 🪙 M» on the trader's quantity question), **`ba3dd9a`** (the rest's timer «· відновиться за N хв» on the profile's HP line, the rest's fraction carried by `HealingMath`), **`24b812c`** (the tarot reveal sent as text when Telegram refuses its picture, the cooldown tap redrawing the fortune screen), **`6570c79`** (the pre-deploy review's fixes picked by quiz on 11-22 — the plot-level decrees name built plots, «Руки майстра» asks for the smelt, «Ковальська руда»'s notice reset in `KeepSmeltJobsDone`, the full-bag find without «+», the job warning on the tincture card and every recipe card, `PollWatchdog` on a monotonic clock), **`fc3b7e7`** (the arena's Defend parries an attack whole and answers a whole blow, the duel's rules on the arena's home, the ▰▱ bar off the job boards), **`5ea1c2b`** (the iron package: the King's chain to 43 decrees with a shift migration, the iron jobs, the fortune teller's board, the jobs' XP curve), **`c3c7786`** (the records synced, the dead `OpeningLedger.itemsPerForageEvent` removed, and `f511fdf`'s hash fill), **`f511fdf`** («км» on the walk's status card, and `844a536`'s hash fill), **`844a536`** (the forest yields ore 2–4 a find, never iron; the standing yields' `/news` recorded; and `742bbc9`'s hash fill), **`742bbc9`** (the ingot 10 🔩 + 2 🪵 bought by the trader at 120 and never sold, the smelt on the workshop's list), **`dc2ec61`** (the ore's own clock, `AddPlotSecondClock`) and **`bb1d339`** (plot levels, the mine's ore — schema v34 — and `2541f1a`'s hash fill). Under them everything is pushed: `origin/main` is **`2541f1a`** (the seven manor pictures replaced, the 11-10 23:05 deploy record; pushed 2026-11-10 23:25 — the 11-11 records called it unpushed), and the Pi runs **`487b6b0`** (the estate's rooms and plots wear their own pictures). A commit cannot carry its own hash, so read HEAD off the machine; every hash and what it did is the **Commit index** at the top of `.memory/sessions.md` |
| pushed | `origin/main` is at **`2541f1a`** (pushed 2026-11-10 23:25:22, after the 23:05 restart — the local reflog, read 2026-11-12); the Pi runs **`487b6b0`**. Push is the owner's |
| running on the Pi | **`487b6b0`**'s binary on the **`2541f1a`** checkout, online since **2026-11-22 18:52** (re-read 2026-11-23: no boot since) — not a deploy: the Pi itself booted seven times from 11-17 to 11-22 (likely power cuts) and pm2 brought the same build back each time (`TODO.md` → Open, the 11-22 block). Deployed by the 2026-11-10 23:27:38 restart, a second one after the 23:05:22 deploy (the binary built on the Pi in 149 s). Content schema **v33**, content hash **`0b82dc59`**, COMBINED `40f970baec4a21ce` — the digest matched the Mac in all 72 lines before the restart; `CreateWagons`, `AddTravelCrossing`, `AddWagonCargoGear`, `AddWagonLeftHome` and `CreateHorses` verified on the tables (91 migrations, 52 users). FOUR `[WATCHDOG]` lines, but only 10-08 11:47:53 was a freeze: 11-17, 11-18 and 11-21 were the boot's NTP clock step read on `Date()` (fixed in `6570c79`, not live). Three `IMAGE_PROCESS_FAILED` lines, all on 11-22 (the tarot reveal; fixed in `24b812c`, not live). The SDK's rate limiter is OFF, `PollWatchdog` runs. The untracked `core` and `pgweb/` in the Pi's checkout are old and known. **Read it off the machine before acting on this line** (auto-memory `feedback-ask-the-machine-not-the-record`) |
| access | **The door is OPEN** since 2026-10-07 18:34 — `ROI_OPEN_ACCESS=1` in the Pi's `.env`. `allowed_users` at 10-11 02:57: open 14 · invite 6 · seed 4 · manual 1 (one new open-door account since 10-09 01:47); 15,605 forest fights in `fight_log` since the door opened (read 10-22: 72% at km 1–10). Close it by removing the line and restarting; nobody already in is locked out |
| waiting for a restart | **Plot levels** (2026-11-11 → 11-13, `bb1d339` · `dc2ec61` · `742bbc9` · `844a536` (the forest's ore) · `f511fdf` («км») · `c3c7786` (records and a dead constant), with the iron package (`5ea1c2b`), the arena's parry with the bar's removal (`fc3b7e7`), the review's fixes (`6570c79`), the tarot reveal's fallback (`24b812c`), the rest's timer (`ba3dd9a`), «Продати всі» (`f319909`) and the records sync (this commit) riding with them, schema v34, THREE migrations — `AddPlotSecondClock` (a nullable column), `ShiftDecreesPastInserts` and `KeepSmeltJobsDone` (rows rewritten, one transaction each, rehearsed 11-14; its 11-22 `master.ore` reset parsed by Postgres's own parser, not yet run on a database)): content and binary together, a build on the Pi, the column verified on the table after the restart — and some hours BEFORE the restart a `/news` asking every player to harvest their plots (the owner's pick of 2026-11-12, `spec-progression.md` §9.2.20; no migration). **The seven new manor pictures** (`2541f1a`) went live at the second restart, 2026-11-10 23:27:38 (read off the Pi 11-15). Everything from `f5f90b6` to `487b6b0` went live at the 2026-11-10 23:05:22 restart — the wagon, the door's question, the Rysak, the double-tap fix on three ladders, «✅» after a button's name and the estate's pictures (`.memory/sessions.md` → the deploy entry). **The estate's pictures went live unwalked**: their `editMessageMedia` upload had never run against Telegram; watch the log for `[SCREEN] … refused its picture`. Their walk blocks in `TODO.md` stay open until someone plays them |

### Where the last sessions stopped (2026-10-24 → 11-23)

**11-22 → 23 — the pre-deploy risks fixed by quiz; the Pi's reboots; a tarot bug; the rest's timer; «Продати всі»; the
records synced.** Every change was decided by quiz, built, audited by an independent reviewer and committed; nothing is live.
- **The 11-16 review, recalled** (that session wrote no record): three readers of the eight unpushed commits found nothing
  blocking and thirteen things to decide, and a testers' page was published
  (https://claude.ai/artifact/4dTazVuaSZQx4wet3Bhwqj, «Наступне оновлення»). Fixed by quiz as `6570c79` (`king.md` §6.10): the
  plot-level decrees name built plots, «Руки майстра» asks for the smelt, «Ковальська руда»'s notice reset in `KeepSmeltJobsDone`,
  the full-bag find, the job warning on the tincture card and every recipe card. The rest was proposed to leave as it is, not
  quizzed (`TODO.md` → Open, the 11-16 block).
- **The Pi** booted seven times 11-17 → 11-22 (likely power cuts, not confirmed): three of its four `[WATCHDOG]` lines were the
  boot's clock step, so `PollWatchdog` measures on `ContinuousClock` (`6570c79`).
- **A tarot bug** from the players: Telegram refused the card's photo after the draw was written — the reveal falls back to text
  (`24b812c`); the same defect at three more photos and the 3.3 MB card PNGs are open questions.
- **The rest's timer** (the players): «· відновиться за N хв» on the profile's HP line, and the rest no longer loses its fraction
  on every tap — tapping had healed up to 1.94× slower (`ba3dd9a`, `HealingMath`, `rebalance.md`).
- **«Продати всі»** (a player): «💰 Продати всі (N) · 🪙 M» on the trader's quantity question, the wagon's load named on the label
  (`f319909`; the wagon was asked after the build).
- **The records synced** (this commit): every doc and both memory banks up to `f319909`; one dead pair of locals removed.
- **Not run anywhere:** the `master.ore` reset's statements on a real database (the scratch Postgres was refused by the
  permission classifier; Postgres's own parser passed them). Nothing since `bb1d339` has been played in Telegram.

**11-15 — the arena's parry and its rules; the bar off the boards; what is live.** Read off the Pi (no database): it runs
`2541f1a` since a 23:27:38 restart on 11-10, so the wagon, the Rysak, the double-tap fixes, «✅» and the manor pictures are live
and everything from `bb1d339` on is not. The owner had the ▰▱ progress bar taken off the job boards, asked for the duel's rules
on the arena's home, and — «атака найпрофітніша» — for a Defend that parries and strikes back: measured in a scratch copy of
the combat modules (an always-Attack player won 80–89% against a random chooser), picked by quiz (a whole parry, a whole
riposte, a missed timer's Defend parrying without answering: 44–47%), built, then the rules cut to ten lines on «коротшим»
with the free technique kept. `.memory/sessions.md` → 2026-11-15; `.memory/rebalance.md` → "The arena's parry, measured".

**11-14 — the iron package for the King's chain and the jobs, DECIDED, not built.** The owner asked what the recent changes do
and for fixes, above all new events for the King's decrees and the iron jobs. Eight things read wrong once plot levels and the
forest's ore go live (iron before T3 only bought, ore of no use before the workshop, «Виплавка» counting ingots beside «🔥
Виплавити», «Ковальська руда» asking iron, «Оптовий день» sized on the old mine); three rounds of quizzes decided all of it —
`content/spec/king.md` §6, `TODO.md` → the King's Phase 3. Then, at the owner's request, the copy by quiz (§6.6) and **a job
board for the fortune teller** — herbs, venom, feather and a brew, paid in 🪙 + 🍖 (`spec-tinctures.md` §7). Next: the build after
the owner's yes; it ships with plot levels. Then, with the owner's permission, a read-only snapshot of the Pi (`king.md`
§6.5): nobody on «Камінь і залізо», one player on «Руки майстра» (kept at 5 🔩), 15 rows to shift, every plot at tier 1, and
two «Виплавка» rows already done under the old ask — the deploy's migration keeps them done (set to 2/2); the two open
«Ковальська руда» rows are left alone (since 11-22 the migration clears their `ready_notified`). The changed jobs paid 3,394 🪙 that week and would pay 1,016; her board, used like the
others, would add ≈2,200. **Then BUILT on the owner's «Так, роби код»** (uncommitted when this was written): three condition kinds,
the fortune teller as `QuestNPC.fortune`, `ShiftDecreesPastInserts` + `KeepSmeltJobsDone`, `EstateTierGates` moved into
`ROIContent`, schema kept at v34; 676 tests, `validate --strict` clean, `simulate --strict` unchanged, the digest moved `king` /
`quests` / `records` alone; what the build decided on its own is `king.md` §6.8. Rehearsed on a scratch Postgres with the Pi's
state seeded: both migrations right (10 of 13 rows moved, 2 «Виплавка» rows kept done), the scenarios 93 of 93, a second pass 47 of 47.
Then the owner found the Master's XP climbing too steeply and picked `L^1.25` for a job's XP (it rode the kills' 1.55):
`economy.questRewards.xpExponent`, built and tested (678), only `tuning` moved in the digest — `king.md` §6.9.

**11-13 — the forest yields ore, never iron (NOT live, ships with plot levels).** The owner: after plot levels a lump of iron found
in the forest reads wrong, ore would fit. Shown first: iron's weights and a walk's iron (0.38 🔩 to km 10, 5.47 to km 49), ore a
quarter of iron after the smelt; offered ×1 / ×2 / ×4 the weights or 4–8 a find. The owner picked «Ваги заліза х1, але по 2-4 руди
за знахідку» (0.76 🟤 = 0.19 🔩 a walk to km 10; food unmoved) and, asked on its own, «Так, купувати»: before the workshop (T3) iron is
only bought — from the trader or at the Базар (`spec-bestiary.md` §13.6, `spec-progression.md` §9.2.21–22). Built: a find's `quantity` on its `zones.json` row
(absent = 1–2), the trader's ore rule re-anchored on what takes the ore; 665 tests; `spawns` moved alone. The copy, reworked with the
owner: the find «✨ Під корінням вивернутого буревієм дуба ви знайшли кілька важких грудок бурої руди.», the description «Бура, наче
вкрита давньою іржею… обіцянка, що терпляче чекає свого вогню.» **Separately** (its own commit): the walk's status card reads «Глибина:
7 км» where it printed a Swift «km» (`exploration.depth_line`; the fight's hand-back draws the same card). Not run in Telegram.
Audited (iron before T3 is also sold at the Базар; the copy picked by the owner in prose after two rejected quizzes) and committed as
`844a536` (the ore) and `f511fdf` («км»); then a records sync removed the dead `itemsPerForageEvent` and put the research into
`rebalance.md`. Next: the deploy of plot levels and the ore (00 below), or what the owner brings.

**11-12 — the review after the 11-11 compaction; the ore's own clock (NOT live).** The owner asked whether the code still matched the
decisions after the auto-compact: it did, every one (transcript, data, code, §9, all re-run). The review's open items wait on the owner
(§9.9's two promised validator rules, «Руки майстра» ticked by the furnace, `file-map.md` line 353 — `.memory/sessions.md` → the 11-12
entry). A forwarded side note showed one shared clock starving the Рудня's ore (harvested every 30 min: 23% of it); the owner picked
«Окремий годинник» and it was built — `plots.second_harvested_at` (`AddPlotSecondClock`), `PlotLevels.kept`, 653 tests — then rehearsed
on a scratch Postgres with the harvest, the step and the furnace (53 of 53, the first time §9 met a database). **Later the same night:**
the ingot 10 🔩 + 2 🪵, no furnace screen (the smelt on the workshop's list), the trader buying ingots at 120 🪙 and selling none
(the owner's pick of 120 over 130 / 150 / 180; `trader.recipe_arbitrage` holds any such price under the parts' 208), and the
live game's iron sources shown in the chat (the mine 20–30 a day, the forest ≈0.4–5.5 a walk, the passive run 1.2–1.6 a day,
the trader 20 🪙). 658 tests, 63 of 63 on the scratch Postgres. Committed in three: `bb1d339` (plot levels), `dc2ec61` (the ore's
clock) and `742bbc9` (the ingot); before them an audit (an independent code review, the screens rendered, ten fixes folded into their commits).

**11-11 — plot levels, the mine's ore, the workshop's furnace (NOT live, NEVER RUN against Telegram, schema v34).** The owner re-asked the
11-10 plot rework; an analysis (four variants, the iron trilemma, the boards) and four quizzes decided it: six levels a plot, level 1 half the
11-10 base but the lumberyard's (15 → 30 🪵), the farm and the coop 5 → 15, the mine «Каменярня» 15 🪨 → «Шахта» 30 🪨 + 30 🟤, the hazel
5 → 10; a step the build recipe × 2(L − 1) + 50…1,250 🪙; every plot from level 1; the furnace 4 🟤 + 2 🪵 → 1 🔩 on a screen of the workshop;
the trader deals in no ore. Spec §9 signed off and built the same night; 648 tests, pace 99–110 days in step. Next session (the owner):
the ingot on the furnace's screen and everything in §9.11 — above all what stands on the plots at the restart. `TODO.md`'s top block.

**11-10, night — pictures for the estate's rooms and plots (NOT live, NEVER RUN against Telegram).** The owner's nine pictures: the warehouse, the kitchen, the workshop, the Training Ground and the five plot cards swap the photo of the estate's one message in place (`editScreen(_:art:…)`), the manor back on the way out. Built only — walk it on the test bot BEFORE the deploy; open: should a build card wear the picture (the Training Ground's does, a plot's does not). `TODO.md`'s top block.

**11-09, night — «✅» after a button's name (NOT live).** A player's idea, for everything on the owner's word: after the name, when every line on the card is green, on recipes, the armour's enchant, the plot picker and the single upgrades; the tincture list without 🧪. `TODO.md`'s top block; rehearsed, no screen drawn in Telegram.

**11-09, later — a double tap on the paid buttons (NOT live).** A read-only audit found seven live buttons that can pay twice; the owner took the three worst, so the enchant, the estate upgrade and the Training Ground now pay once. Tavern dish, tavern roll, tincture and the Master's armour are still open (`TODO.md` → Open). Rehearsed, not walked in Telegram.

**11-09 — the stable's Rysak «🐴 Рисак» (NOT live, ships with the wagon).** Built from the wagon's decisions after a quiz: 1 min 30 s a crossing, 50 / 100 / 340 / 1,080 🪙 for the wagon's four lengths, a wagon
alongside keeps its 3 min, alone it asks nothing at the door. `spec-horse.md`; `TODO.md`'s top block. Rehearsed on a scratch Postgres, not walked in Telegram. The owner's later plan, not designed: a separate zlatnyk wagon that rides faster (`TODO.md` → Open).

**11-08, later — the estate's door asks (NOT live).** The owner's answer to «a wagon slows every trip, even empty»: while a hire runs, «Столиця» at
the estate asks «🐎 Верхи · 2хв» or «🫏 З возом · 3хв». On horseback the wagon waits at home and its cargo is out of reach in town; the answer holds
both ways, so the capital asks nothing (the owner's picks). `AddWagonLeftHome`, `spec-wagon.md` §2.11, `TODO.md`'s top block. Not walked yet.

**11-08 — the stable's wagon «🫏 Віз» (NOT live, schema v33).** The owner asked for a faster horse and a wagon to rent in the capital;
after the first proposal the horse was parked («Поки зупинимось тільки на обозі»). Decided by quiz, a round at a time: the name «Віз» and
the icon 🫏; 200 places, sized on a read-only live read the owner allowed; 1 год / 3 год / 1 день / 7 днів at 100 / 190 / 670 / 2160 🪙 (the
owner named the start, 100; the longest the cheapest per minute, a validator rule); out of the forest; an ended hire's cargo to the warehouse
by itself; every capital place that takes from the bag takes from the wagon (bag first); the stable on Поділ; at home unload first. The
spec was signed off («Так») and built; on the test bot the same evening the owner added a 3-minute crossing with the wagon and «завантажувати
у віз можна все» (gear a copy at a time with its state, never the class weapon). `content/spec/spec-wagon.md` (§3.7: what the build
decided — above all, the bag's wagon list is read-only at home too); `TODO.md` → its walk block; `.memory/sessions.md` → the entry. The test
bot ran it (`roi_test` holds all three migrations; `jj` 2004 🪙 with a hire to 17:44, «Ребекка» 1000 🪙) and is STOPPED.

**11-07, late — the tinctures' button and the word (LIVE 11-07 21:16).** «🧪 Випити» / «🧪 Drink» on the bag's card; «відвар» was shown and the owner
kept «настоянка» and «варить» («Нічого не міняти», auto-memory `feedback-potion-is-nastoyanka`). The testers' list is written.

**11-07, after the sync — every discard is asked (LIVE 11-07 21:16).** The players' ask, the owner's pick of three: every item in both bags. «🗑 Викинути 1»
and a lone «🗑 Викинути» draw «🥔 Картопля — викинути 1? Повернути не вийде.» (`drop:`), its yes `drop1ok:<id>:<held>` takes one unit only
while the bag holds what the question saw, so a double tap costs nothing. `TODO.md` → its walk block; `.memory/sessions.md` → the entry.

**11-07 — the fortune teller's tinctures; «зілля» retired (LIVE 11-07 21:16, schema v32).** The owner's ask: a separate screen at the
fortune teller, then the recipes. «🧪 Настоянки» on her screen: Мала 1× 🌼 + 1× 💧, ❤️ +25%, 10 🪙; Середня 2× 🌼 + 1× 💧, ❤️ +50%, 30 🪙;
Чебрецю 2× 🌿 + 1× 🦷, 🍖 +30%, 15 🪙; Міцна 3× 🌿 + 1× 🌱 + 1× 🪶, 🍖 +30% and Vigor costs halved for an hour, 30 🪙; Сонна 1× 🌸 + 1× 📯, a
death leaves the bag, to the door or the first death, 40 🪙. She counts the
bag alone, a card pins to the notebook. The game's word is «настоянка», the code keeps `potion`. `spec-tinctures.md`. The owner walked
it on the test bot the same evening: a warded death printed no haul (fixed), each tincture got its plant's icon, and Міцна's stamp reached
the table (50 until 20:04:00). Not read yet: what a step costs under it. `TODO.md` → the walk block. Split into four commits after the
audit; each stage built and matched its recorded hash.

**11-05, late evening — plants in the grass (LIVE 11-07 21:16, schema v31).** The owner's ask: a plant to find, for tinctures
with the trophies later. A sixth step event, 3 steps of 100 taken from «тиша»; one pool — 🌿 Чебрець, 🌼 Звіробій,
🌱 Полин, 🌸 Сон-трава at 4 : 3 : 2 : 1; «🍃 Знахідка в траві — …»; the cards describe the tinctures' effects before
they exist, the owner's pick (`spec-bestiary.md` §16). Ships with the trophies in one build and restart.

**11-05, evening — the kill trophies (LIVE 11-07 21:16).** The owner's ask: a drop beside meat and hide. Five shared kinds — 💧 Отрута,
🪶 Перо, 🦷 Ікло, 📯 Ріг, 🐾 Кіготь — one per spawnable creature as its last loot row, 5% from №1–4 and 15% deeper, the
rabid bear two; the trader buys none until they have a use; the fortune teller brews with four of them since 11-07, the claw
still waits (`spec-bestiary.md` §15). Four extras were offered and left for later (Blight foam, the bear's fat, sinew, rare
second trophies): on 11-07 the owner kept them as ideas for future events (`TODO.md` → Open).

**11-05 — the test bot up on `c4682da` (`PlantHazel` rehearsed on `roi_test`: 2 hazels); the warehouse's move buttons
as 📦 / 🎒 (`46437bf`). All of it LIVE since the 11-05 13:28:03 restart.**

**11-04, night — `/news` (`c4682da`, LIVE 11-05 13:28).** A developer's message to every registered player, copied as
sent, at any time without a restart (the owner's picks); also the testers' list (a page) and the hazel's no-notice
decision («Нічого в грі»).

**11-04, evening — «слот» retired from the Ukrainian copy (`35e1e97`, LIVE 11-05 13:28).** «Ділянка N» for a place on
the estate, «місць» for the bag, the bag-full refusals by number (the owner's picks); closes the 09-16 «one place, two
words» item; **never «слот»** is in the glossary.

**11-04, later — the bag's free room (`661a083`, LIVE 11-05 13:28).** The players' ask: «(вільно N)» on the bag screen,
the trail bag and the warehouse's «взяти в сумку», «(у 🎒 вільно N)» at the trader (the owner's picks; «покласти на
склад» left alone); `InventoryEntry.freeSlots` is the one reading.

**11-04 — the kitchen cooks several at once (`2f78915`, LIVE 11-05 13:28).** «🍳 ×5» and «🍳 Усі (N)» in a column on a dish's
card (the owner's pick: no ×10, «Лише кухня»); `CraftMath` is the one arithmetic for the buttons, the tap's re-check and the
write, which is one transaction now. **11-03 → 11-04: cheaper Vigor computed and PUT OFF** by the owner — at a step
of 1 pacing over cleared km refills the pool; `TODO.md` → Open, auto-memory `project-vigor-cost-variants`.

**11-02, evening — the autumn capital map (`f49a6f1`, LIVE 11-05 13:28).** The owner's picture on the square and both streets
(one file in three slots), the castle labelled «Палац»; not called seasonal. `.memory/sessions.md` → the 11-02 entry.

**11-02 — the 🩸 blood board only while a holiday is open (`3384600`, LIVE 11-05 13:28).** The owner's 11-01 TODO item
(«прибрати… рейтинг крові») asked its one question: the tab shows while a holiday is open, never after its close —
the owner does not plan Велесова ніч again, so nothing is tied to its days. `.memory/sessions.md` → the entry.

**11-01, late night — the plot's «📌 У нотатник» (`f62175e`, LIVE 11-05 13:28).** The owner asked for the build card to pin its
materials; the note is the plot type + how many of it the estate will hold, read like a recipe, done when that type
is built (the owner's picks); the card's three buttons each on a row (the owner's layout); «єм» → «ємність»,
"cap" → "capacity". `.memory/sessions.md` → the entry.

**11-01, night — the hazel every estate starts with (`29f38c5`, LIVE 11-05 13:28).** The owner's idea: a plot that opens with
the estate, never chosen, in slot 1, hazel bushes yielding forest nuts — to help the first explorations and to show the
plot loop from day one. Shown as a played sample and three questions; the owner took every recommended option (slot 1 with
the rest shifting, 1 nut an hour holding 5, ripe at once + a line in the welcome), approved the spec («так», §8) and it was
built the same night. `simulate --strict`: 15 warnings (was 18 — `pace.levels_without_an_estate` gone), the pace to L40
136–151 days (was 151–167). `.memory/sessions.md` → the entry.

**10-31, after the deploy — the records synced, the digest names `artFrom` (`006ad51`).** The owner's long-form
audit: every doc and both memory banks brought to "live since 02:01"; stale lines fixed (README's art window, the
holiday spec's «before Sat 08:30», `status.md`'s test count and the v25 clause, a 09-19 walk block still «NOT LIVE»);
`CLAUDE.md`'s holiday rule gained the `artFrom` window and «copy read across a window names days»; `INDEX.md` gained
`spec-bestiary.md` §14; the FAQ gained the repair's fixed ÷ 50 and a plot's build order. **Found:** the holiday's
`artFrom` moved only the content hash — the digest's `records` now names it (mutation-checked: 13:00 moves
`records`), so the tree's digest reads differently from the Pi's until the next deploy (the table above).

**10-31 02:01 — the deploy.** On the owner's word («Запушив, задеплой на Пай і перезапусти бота»): a pull to `20f5681`
(22 commits), a 145 s debug build, the digest on the Pi matched the Mac in every line (v29, `231acc72`, COMBINED
`ea15c16c660f81f2`), `pm2 restart ROI` at 02:01:39 with nobody on the road, in a fight or in a walk but two stale rows
(KQ since 10-17, xeuzo's unclaimed run since 10-12); the three migrations verified on the tables; online and polling
at 02:04. `.memory/sessions.md` → the deploy entry.

**10-31, past midnight — the holiday's last polish, the autumn road, the coop (`2db2435` · `97a2be9` · `9701f27` ·
`084f23b` · `2c2d895`, live since 02:01).** Five changes on the owner's word, each its own commit: Saturday's noon line
no longer claims the fortune teller deals no cards (she does, and a card ready at noon comes in the same message);
the capital wears the holiday from 12:00 — pictures, the palace's empty throne, the square's welcome — with only the
09:00 decree before it (`events.json` → `artFrom`); the scribe's «третю ніч» became days of the week; the road card is
an autumn forest «поки осінь» (the summer one at `2ed296e`); «Курник закладений». Also in that session, in the chat
and not in a file: the testers' list of every undeployed change (the owner publishes it) and the whole event written
out twice (the second time with the fortune teller's and the innkeeper's screens); the pumpkin's receipt, the repair's
÷ 50, the plot build card and the build order answered from the code (FAQ rows). `.memory/sessions.md` → the entry.

**10-30, night — stronger beasts: №5–14 a level up (`ff3e64e`, live since 10-31 02:01).** Step 2 of the Defend work,
measured on 10-27 and parked, finished before the holiday's restart. Re-read off the Pi (the week to 10-30 22:54:
3,972 fights, 81.5% with №1–4) and replayed with the fresh kits: A +18% HP a fight, B +21%, C +34%, the shift at 5%
+23%. The level shift also moves a holiday's manor (its creatures start seven levels below the player); a re-level
never reaches it. The owner: A, the shift kept at 6%. The documented re-solve (§10.8, the 10-02 wardrobe) proved weak
and lumpy a level up, so the owner picked the lines as measured — each keeps its share of the contract. XP, bands,
№1–4 and the manor unchanged. The audit found the 90-minute 🏕 run turns at km 15 and so meets the moose, and a model
of that run that kills L1–5 players in 40–60% of runs already today — unverified, in Open. `spec-bestiary.md` §14,
`.memory/rebalance.md` → "Stronger beasts — step 2".

**10-27 → 10-30 — Велесова ніч, designed, built and reworked (`3e11ef6`, live since 10-31 02:01).** The owner's idea:
the King falls ill, strange decrees, the cure is a creature's blood from a place left only by dying, blood kept
outside the bag, the most blood wins. Decrees Sat 31.10 09:00 / 14:00 / 16:00, themed noon notices, at 18:00 a summons
to the palace where the scribe tells the story and hands over the flask («🩸 Взяти флягу»), Veles's abandoned manor at
km 5 from Sat 18:00 to Sun 18:00 (bats and rats by the player's level, blood into the flask, «Велесовий гарбуз» one
step in ten), the «🩸 Кров для Короля» board and the per-reader finale; the owner's three pictures. Rehearsed on a
scratch Postgres before the deploy. Everything: `content/spec/event-veles-night.md`.

**10-26/27 — the forest's Defend set by numbers (`83002a6`, live since 10-31 02:01).** On the owner's numbers, made
equal by value per tap: the parry 40% + DEF ×2, the dodge ×2 + a 45% knife, the barrier 30% off + a 30% spark; Shadow
Veil held at 15% by its own key. The telegraph («звір готує удар») was declined: «Давай не придумувати нового, а просто
змінювати показники». `.memory/rebalance.md` → "The forest's Defend, set by numbers".

**10-24 — a plot costs materials, a fight wears less, the gear sheet says so, the repair back at ×0.5 (`bac1a70`,
`6620d39`, `cf6e3ea`, `a0386b1`, live since 10-31 02:01).** Each plot type its own four-material recipe, the Nth plot
×N, the first without clay and iron (`spec-progression.md` §7); a win wears ½ (a point in half the fights), a flee 1, a
death 2; «🔧 Як зношується» under the profile's «🛡 Спорядження»; the repair priced at ×0.5 again once a fight wore half
as much. `.memory/sessions.md` → the 10-24 entries, `.memory/rebalance.md`.

**Live since the 10-23 22:46 restart (`7ac11f0`):** the forest past km 49 (`1b99a3f`), the hub's «👇 Оберіть, куди
далі» (`266ad57`), the reply keyboard kept (`6ac0351`), the warehouse's ℹ️ on a weapon (`40b52df`), a find that half
fits, the road's hint and «Руки майстра» (`c011f9f`), the forest edge's armour warning (`4ebc80b`), every material at
every km (`8308be6`), the door's «Принесено» (`ea52cf6`), the archer's «💨 Ухилитися» (`e9bdb78`), clay at 24 / 12 with
«Мʼясо в глині» re-cut (`34fe88c`). Each has its session entry and auto-memory; their side findings are in Open.

**Live since the 10-17 17:40 restart:** the leaderboard pages and the «🪙 Багатство» board, the registration welcome
escaping a Telegram name (`TelegramHTML`), and the mage's barrier spark (10-13, `defend.mageChipMultiplier`).

**Live since the 10-13 18:54 restart:** the expedition there and back
(`project-passive-expedition-rework`), the silver line, the apostrophe (`project-name-apostrophe`),
the lone unit (`project-lone-unit-no-prompt`), the broken set piece and the delivery jobs' rewards.

**Live since the 10-11 13:21 restart, each with its auto-memory:** the Chancellery's class change for 100 🟡,
worded as a charter («📜 Грамота про зміну класу», never «указ»; `1c39595`,
`project-premium-currency-zlatnyk`); a level-up keeps the armour's HP (`021e9ac`); the zlatnyks,
credited in DBeaver and announced by the watchman, and the profile's declining silver (`1f4b442`);
the armour repair halved (`7995d2a`, `project-repair-cost-complaint`); the fortune teller's dispel and
second card (`7860aaa`, `project-fortune-dispel-and-second-card`); the recipe notebook (`d77d600`,
`project-recipe-notebook`). Everything earlier: `.memory/sessions.md`.

**Dead-looking code kept on purpose** (the 10-12 sync pass, `beed258`): the passive report's
unread `stepsTaken` (the Pi's binary decodes it as required, so a rollback would strand a report) and
the dead `walkRoomDoubleSpeed` knob (deleting it moves the digest a restart is checked against).

### Next action

**00 — Deploy the thirteen unpushed commits** (`bb1d339` · `dc2ec61` · `742bbc9` · `844a536` · `f511fdf` · `c3c7786` · `5ea1c2b` ·
`fc3b7e7` · `6570c79` · `24b812c` · `ba3dd9a` · `f319909` · this commit): plot levels and the forest's ore, the iron package, the arena's
parry, the review's fixes, the tarot fallback, the rest's timer, «Продати всі». Schema v34 with the binary, THREE migrations
(`AddPlotSecondClock`, `ShiftDecreesPastInserts`, `KeepSmeltJobsDone`). The order, each step the owner's to allow
(`TODO.md` → the King's Phase 3 block holds the details):
1. **Run `KeepSmeltJobsDone`'s `master.ore` reset on a scratch Postgres** — the owner runs it, or allows starting the server
   (auto-memory `reference-deploy-rehearsal`: the binaries, `pg8000`, six seeded rows, a second pass that changes nothing).
2. **Update the testers' page** with `6570c79` … `f319909` (a `TODO.md` item) before it is published.
3. **Walk `TODO.md`'s top blocks on the test bot** (ask before starting it; `roi_test`; the tunnel on 5433 may need reopening).
4. **A `/news` some hours before the restart** — the draft is in `TODO.md` (harvest every plot; taken jobs pay the new prices; a
   duel at the restart ends without loss); the owner approves the words.
5. **Push** (the owner's), then on the Pi: `git pull --ff-only`, a debug build, and the pre-flight digest, which must read
   `records 28cec7acf497402b` · `tuning 3c0cde1786885b5b` · `spawns 4f775c420e668ab1` · `quests dbc5fbf1c8f887f3` · `king
   274b31695b6c84f1`, content hash `a06463ff`, COMBINED `2531818c4db9b5e7`.
6. **Right before the restart:** the arena's lobby empty; `pg_dump -t king_progress -t quest_progress` on the Pi (the owner's OK);
   if the reboots are power cuts, right after the power comes back; `SELECT tier, count(*) FROM plots GROUP BY tier` (all 1).
7. **`pm2 restart ROI`** — the owner's word. **After:** `plots.second_harvested_at` on the table; the `decree_index` histogram
   (0–16 as before, 17–20 +1, 21–28 +2, 29–37 +3, 39 → 43); open `master.ore` rows with `ready_notified` false; `grep '\[FORTUNE\]'`
   in the log; a new `[WATCHDOG]` line is a real freeze again (check `last -x reboot` first). Then date the testers' page and
   record the deploy in `.memory/sessions.md`.

**0 — (done 11-10 23:05, kept for its walk) Walk the check marks, the double-tap fix, the Rysak and the wagon on the test bot, then deploy them together.** `TODO.md`'s top blocks, on the test bot (STOPPED by the owner on 11-09 after 22:12; ask before starting it, the tunnel on 5433 may need reopening; `roi_test` holds all five migrations). «Ребекка» shows the purchase
spilling onto the wagon — `jj`'s developer bag has no ceiling. The end of a hire: offer to move `wagons.ends_at` on `roi_test` to now.
Then the deploy (below): v33 content and the binary together, the five migrations verified on the tables.

**0b — Walk what went live on 11-07 21:16.** `TODO.md`'s four blocks under the wagon's, on the live game or the test bot (`jj` holds all five
tinctures on `roi_test`).
Міцна above all: nobody has read what a step costs under it. The testers' list is written (a private page with a copy button:
https://claude.ai/artifact/RdfvcU1YykuRHtfNwiipQb); the owner publishes it.

**1 — Walk the blocks live since 10-31 02:01** — `TODO.md` → "Walk list", the top blocks: a first plot on a fresh
account (no 🧱 / 🔩 asked) and a second with one material short (the modal, the card redrawn), a coop's banner
«закладений»; a few fights — the kit loses a point in about half the wins, a flee one, a death two; «🔧 Як зношується»
on «🛡 Спорядження»; at the Master a hood missing 10 points costs 10 🪙; in a forest fight «🛡 Парирувати» strikes ~40%
of a clean hit, «💨 Ухилитися» ~45%, «🌀 Магічний бар'єр» lets 70% of a blow through and sparks ~30%; the moose on a T1
estate shows ❤️ 102; the road card is the autumn forest; `/content` on the Pi reads schema v33 and hash `0b82dc59` (since the 2026-11-10 23:05 restart). Under them the
twelve blocks live since 10-23 22:46, the four since 10-17 17:40, the five since 10-13 18:54, the six since 10-11 13:21
and the 10-09 ones. For the Chancellery, credit a test account in DBeaver first (`.memory/live-ops.md` → "Crediting
zlatnyks"). No human has seen the whole King's chain, and `/reload` has never run against a real database. The
testers' list for the 10-31 deploy was written in that session's chat; the owner publishes it.

**2 — Answer the players.** Read the answer off the code and data, end with a ready Ukrainian
reply. Snapshot SQL and its reading traps: `.memory/live-ops.md`. Lost buttons: its FAQ row (ask
whether the ⊞ icon is in the input field; `/menu` re-sends them).

**3 — Watch the poll loop.** Four `[WATCHDOG]` lines as read 11-23: one freeze (10-08 11:47:53) and three boot clock steps
(11-17 / 11-18 / 11-21) that the deploy's `ContinuousClock` ends. After the deploy a new line in `~/.pm2/logs/ROI-out.log` is a
freeze the limiter fix did not cover — check `last -x reboot` first (`.memory/live-ops.md` → "Is the bot alive?").

**4 — No bug queued.** What is left in "Open" are questions for the owner (5). **After the autumn**, put the green
summer road back or the owner's winter one (`TODO.md` → "Added 2026-10-31 — the autumn road"), then restart.

**5 — Questions waiting on the owner** — `TODO.md` → "Open, decided but not done":
- **the 11-22 blocks:** the 22 tarot PNGs (3.0–3.5 MB) as 1280-px JPEGs; the text fallback inside `sendCachedPhoto` for the road
  card, the arrival's welcome and the manor's entrance; redrawing the fortune screen after a successful draw; «❌ Скасувати» on an
  older trader question deleting the newer one; the five 11-16 items proposed to leave as they are (the riposte's level gap, the
  smelt's double tap, old chat buttons, a duel at the restart, «Камінь і залізо» before «Добра земля» — read how many stand on it a
  week after the deploy);
- **the 11-11 plot-levels block** (`spec-progression.md` §9.11): a description per level name; the monochrome icons are «не
  зараз» («Оптовий день» and «Ковальська руда» decided 11-14, `king.md` §6). The 11-13 block adds only an older compiler warning in
  `BudgetTests.swift:169`;
- **the 10-30 night block:** is the 90-minute 🏕 run a trap for L1–5 (a model says 40–60% deaths a run today; read
  real reports first) — raised in the stronger-beasts audit, not asked;
- **the 10-30 block, AFTER THE HOLIDAY:** «Принесено:» undercounted Ліліт's walk (🌰 × 1 for 🫐 ×1 + 🌰 ×2), cause NOT
  found, every fact recorded; count from the bag + a log line, or a log line only — offered, not picked;
- **the 10-27 block:** step 2 of the Defend work, stronger beasts — DECIDED and built 10-30 (A, the shift kept at
  6%; `spec-bestiary.md` §14). The shift (5 / 4%) is the one knob that reaches the 81.5% of fights with №1–4, and it
  also moves a holiday's manor, so any change waits until no manor is open. Shadow Veil's knife (held at 15%) comes
  back with the techniques' rework; the three Defend lines' copy left as it was («черкаєте ножем» for a 45% knife);
- **the 10-23 night block:** the staff's t3 keeps 3 🧱 — at 24 it costs 102 🪙 against the sword's 50 and the
  bow's 38 («1 🧱 instead of 3» offered, not answered); the archer's special defence named twice («🌑 Тінь
  лісу» on the button, «Серпанок тіні» on the fight card); five uk lines with an undeclined plural
  («раунд(ів)», «удар(ів)», «крок(ів)»);
- **the 10-23 archer block:** the forest pie at 12 HP (the pie alone, or every taught dish at ⅜ of its price —
  `TODO.md` → Open; the owner asked to clarify, nothing built);
- **the 10-21 block:** `is_persistent` on the keyboards; `/menu` as a global command (with the guild
  «/menu» hole and the training fight's flee key); a character rule for guild names;
- **the 10-20, later block:** the capital square re-sending itself; `/help`'s template copy;
- **the 10-20 block:** the dead `explore:passive:close` handler (pre-April chats only);
- **the 10-13 Defend block:** Defend's lines that say nothing (the archer's done 10-23); a validator ceiling for
  the barrier's spark (its line moves with the cut, so it would read both halves). «Звір замахується» is CLOSED —
  declined again on 10-27, never re-raise it;
- **the 10-11 evening block:** the trader prompt's «Скільки Лісові горіхи продати?» (its case); the
  refusal copy that does not mention the apostrophe; two questions open in town at once, where the
  older one takes a typed number (found 10-12); the guild invite's `ILIKE` wildcards; the lone
  unit's one-tap sale (chosen knowingly — the «1» / «Усі (N)» buttons if it bites; the trader gained «Продати всі» on 11-23);
- **the 10-11 block:** rename the code's `treasury` to `chancellery`? The unfeminized class name in
  the class-change banner; Telegram's Stars-only rule if zlatnyks are paid for outside the bot;
- **the 10-10 block:** repairing at the estate for hides; a stale fortune button that deletes the
  photo off the capital.

Eating straight from the warehouse and the estate-name hint are DROPPED (10-11, the owner) — never
raise them again.

Build none of them without the owner's answer (auto-memory `feedback-unanswered-means-nothing`).

**6 — Read the rest of the `fight_log`.** Read on 10-10 for the repair (`.memory/live-ops.md` → "Day
four"): newcomers' busiest days ran 105–350 fights against the model's ≈25 a day, and 26% of wins end
untouched. Still unread: `estate_level` (do players hold the estate back? T6 gains nothing per day)
and how many wins are one tap — what the technique rework was for.

**7 — Older decisions waiting on the owner:** `TODO.md` → "Open, decided but not done". Not there
and still open:
- the t6–t9 weapon descriptions, written after the names were approved and never approved on their
  own;
- the emblem candidates (`content/lore.md` §14, none chosen);
- two ideas raised but not yet asked:
  - a «Відновити» service at the Master (reset the max for silver, keep the enchant: a silver sink);
  - the Master refusing to mend a piece worn to 1/1.

**Deploying to the Pi:** `git push` is the owner's, never yours. On the Pi: `git pull --ff-only`, a
detached debug build, then the free pre-flight
`ROI_PROJECT_PATH=/home/rpi5/RestOfIryna ./.build/debug/RestOfIryna --content-digest`, which must
match the Mac BEFORE the restart is ordered — then **ASK before `pm2 restart ROI`**. A content or
schema change ships `content/data` and the binary TOGETHER (the handshake — **v33** on the Pi, **v34** in the tree since plot levels —
refuses a mismatch, a `/reload` included). After a migration, verify the TABLE, not the log line. Recipe and
traps: auto-memory `linux-build-gap`, `project-pi-deploy-swiftenv`, `reference-deploy-rehearsal`. The Pi's
binary is `487b6b0`'s (built on the Pi 2026-11-10), and a change with no Swift needs no build there. Restart with
plain `pm2 restart ROI` (no `--update-env`).

### The baseline and the simulator

**The current baseline — on the Pi since 2026-11-10 23:05 (`487b6b0`, schema v33):** `records 44ac628c24ed47be` ·
`tuning 3f1b3b14b94825c9` · `spawns fcd0d9e62756e83c` · `quests 30de20902006e3b9` · `king e3a492be1b017e81`, content
hash `0b82dc59` (COMBINED `40f970baec4a21ce`). **The tree since plot levels, the ingot, the forest's ore and the iron package (2026-11-11 → 11-14, schema v34, not deployed):**
`records 28cec7acf497402b` · `tuning 3c0cde1786885b5b` · `spawns 4f775c420e668ab1` · `quests dbc5fbf1c8f887f3` · `king
274b31695b6c84f1`, content hash `a06463ff` (COMBINED `2531818c4db9b5e7`; unchanged through this commit) — what the Pi's pre-flight must print after the pull (before
the arena's parry of 11-15: `records 6771a3174556dff3`, `58430cf4`, `fa25bd84d5d463ff`; the iron package before the jobs' XP curve: `tuning 3f1b3b14b94825c9`, `4380e205`, `ade0ede196fb4257`; before the iron package:
`records fda5230610ebb6be`, `quests 30de20902006e3b9`, `king e3a492be1b017e81`, `f27d770f`, `560130389fd644c5`; before the forest's ore: `spawns fcd0d9e62756e83c`, `bbbe69b7`, `709475cebdf790ce`;
plot levels alone read `84900fd092488190` / `6bb11762` / `89ed00df91dfb17c`). **This is the one
place the current baseline is kept**; the superseded ones are in `.memory/sessions.md` → "Digest baselines — superseded", and the
tree's steps in the Commit index.
A knob is invisible to the digest until it is hashed (auto-memory `feedback-digest-names-constants`).

`simulate --strict`, on the Pi's content and the tree alike: 18 of 18 invariance rows, 0 broken bands, 15 warnings, all deliberate
(`TODO.md` → the standing deferrals; 18 until the hazel took `pace.levels_without_an_estate`). Pace to L40 on the Pi's content: **136–151 days** (151.1 /
144.3 / 136.4; band 72–200; taps/day ~801; it read 151–167 until the hazel). **The tree's (plot levels, 2026-11-11) gates on plots raised in
step with the estate: 99–110 days** (109.9 / 105.1 / 99.3; taps/day ~1,100), every plot at level 1 238–264, every plot at the top 88–97. It sees no tincture. The pace cannot see depth: the expedition model puts real
play at ~600–640 days (auto-memory `project-expedition-model`, `.memory/rebalance.md`).

### Commands

```
/content   /reload                           # dev-only, in Telegram: inspect and hot-swap
swift run roi-content validate --strict      # content integrity; exit 1 on any error
swift run -c release roi-content simulate    # balance sweep; --runs/--seed/--levels, --strict gates
swift run roi-content spec <table>           # progression · gates · bestiary · items · sets · economy · opening · king · tinctures · wagon · horse · events · plots
swift run RestOfIryna --content-digest       # confirm ONLY the intended change moved
swift test                                   # 688 tests, ~6s
```


## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (the Mac's test bot `@artania_gamebot` included — its own token and `roi_test`), and **ask before
committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
