# ROI Session Primer

Read this first, then `.memory/INDEX.md`. `CLAUDE.md` (loaded every session) holds the rules; this
file holds only the live state, the open threads and the next action — **the last two sessions at
most, never a history**. Everything else has one home: the changelog is the **Commit index** at the
top of `.memory/sessions.md` (a dated entry per session, a `## Deploy —` entry per restart);
decisions and measurements, `.memory/rebalance.md`; open items and the walk list, `TODO.md`; what
the shipped game does, `README.md` → Roadmap and `.memory/status.md`; the pipeline,
`.memory/content-pipeline.md`.

## ⏳ ACTIVE WORK — the new game after the move: player support, the Christmas event, the owner's open questions

**Since 2026-12-15 19:58 the game is `@artania_gamebot` on a Hetzner server, on a FRESH database** — the move and the wipe in
one: everyone from level 1, the door open (`ROI_OPEN_ACCESS=1`). Everything built since `af37fd4` went live with it — the Christmas
event «Зимові знамення» (part 1 opens **Fri 18.12 12:00**, part 2 Thu 24.12 17:00 — **never walked in Telegram**), zlatnyks for
Telegram Stars on «⚙️ → 💛 Донат», the invite-a-friend programme on «⚙️ → 👥 Запросити друзів», the name rules, the guide with
«⚖️ Правила гри», «Чат гри» under the capital. The techniques open at 10 / 15 / 20 since the 2026-12-16 19:25 restart. The owner
relays players' questions into the session: answer from the code and data with a ready Ukrainian reply (`.memory/live-ops.md`).

Standing context: the zlatnyk («златник» 🟡) is credited by hand — one SQL statement on the server now, a reasoned credit with
its own message (`CLAUDE.md` → the zlatnyk rule; auto-memory `project-tester-rewards-2026-12` lists what was paid) — and spent in
the palace's Chancellery (the class change, 50 🟡 since the owner's prices of 12-17 — 100 before); class sets are parked (`.memory/class-sets-concept.md`); the armour's enchant
ladder shipped WITHOUT the bestiary re-solve, which holds only at its price (auto-memory `project-post-rebalance-package`).

### Where things stand right now (read 2026-12-16 ~19:40 — read it off the machine before acting on it)

| | |
|---|---|
| HEAD | `main` at **`351f6fd`** plus the records of the 2026-12-17 23:44 deploy (uncommitted until the owner's word). Every hash: the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is **`351f6fd`** (pushed by the owner 2026-12-17). Push is the owner's. The branch `wipe-2026-12-14` is merged — it may go from GitHub |
| production | **Hetzner** `artania@95.217.16.79` (x86_64, Ubuntu 24.04, PG16 127.0.0.1:5432), pm2 `ROI`, checkout and binary on `main` at **`351f6fd`** (restarted 2026-12-17 23:44 on the owner's word). `ArtaniaDB` fresh since 2026-12-15 19:58: **108 migrations**, content schema **v35**, hash **`33af8af7`**. Auto-memory `project-hetzner-server` |
| players | 46 registered by 2026-12-16 17:19 (63 accounts); 11 referrals on day one; no star payment yet; 700 🟡 given (200 carried from the old game, 460 the testers' reward — 100 of it still in `zlatnyk_carryover` for five who have not come — and 40 to RensomUA and Teren on the evening of 12-16) |
| the Pi | `rpi5@192.168.0.203`: its bot stopped and saved stopped (2026-12-15 20:00:49); its `ArtaniaDB` (PG15, 5433) holds the old game, **dumped 2026-12-16** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (2026-12-16 20:03, `pg_dump -Fc`, 2.1 MB, 26 tables with data, sha256 `d77d16c9…`; the same file on the Pi). Never boot a build of `main` against it — `WipeForTheMove` would wipe it |
| the test bot | **none.** The Mac's `.env` holds PRODUCTION's token — never start a bot on the Mac. The plan: the old bot's token on the Mac with `roi_test` and `ROI_MOVED_TO` (not set up); `artania_test` on the server is unused (one bot per host: port 8080 is hard-coded) |
| the tree | **823 tests**, `validate --strict` clean; **everything LIVE** since the 2026-12-17 23:44 restart: the restart notice, the rename charters, the Brychka, the newcomer's edge line, the Skakun, the Compass, the owner's prices (the class change 50, the charters 50 / 50, the Compass 20, the Brychka 30 / 150 and the Skakun 20 / 100 for a day / a week), the walk's XP, the level board on XP. The digest = production's |

### Where the last sessions stopped

**12-16 — day one read, the testers paid, the techniques, `main` = the wipe branch** (`dc17dfb`, `820f710` + the records commit;
`.memory/sessions.md` → the 12-16 entry): the three old zlatnyk balances and the testers' reward (the owner's table, 460 🟡) paid with
messages of their own; day one of the new game read — the decree #8 wall, decrees #1–2 done and not reported, 0 Vigor, the
estate-name step, level-1 deaths at km 14; two pre-existing defects found (the Vigor ceiling 100 at registration, a combat button
taken as an estate name); the techniques moved to 10 / 15 / 20 and deployed (19:25). **Every option offered that day is unanswered:**
`TODO.md` → Open → "After the move".

**12-15 — the move** (`d2a5cff`, `a607b0a`, `3a735c4`; the evening entry): «💛 Донат» / «👥 Запросити друзів», «Чат гри», «⚖️ Правила
гри» built and shipped; at 19:58 the server switched to the empty `ArtaniaDB` (no dump, «всі гравці будуть новими»), the Pi's bot
stopped at 20:00:49; the same token.

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**00 — The Christmas event is POSTPONED** (the owner, 2026-12-17 23:5x: «Відміняємо старт івенту на завтра, дату та час я напишу пізніше»):
every date in `events.json` moved a year on as a placeholder (opens 2027-12-18) — the owner names the real dates, then all are set anew
(part 2's «Святвечір» is tied to 24.12, the farewell to 6.01). Nobody has walked it yet. The owner decides how: a test bot first (the old bot's
token on the Mac with `roi_test` and `ROI_MOVED_TO=artania_gamebot` — `WipeForTheMove` wipes `roi_test` at its first boot; ASK before
starting it; the event's times moved to "now" in a working copy of `events.json` only, never committed; `TODO.md` → Walk list, the
2026-12-03 and 12-06 blocks), or at least the server's log read right after 12:00 (`error`, `[SCREEN]`, `[PHOTO]`). Part 2 opens
24.12 17:00; **before 6.01** the finale's 🌟 thresholds and a prize mechanism — the owner's numbers, never propose them.

**0a — The registration funnel** (12-16, auto-memory `project-registration-funnel`): LIVE since the 23:24 restart (`d20d0f4`). Of the 30
stuck accounts 17 had blocked the bot (403); 13 got the reminder. Watch `[REG]` in the log: where newcomers stop now, and why.

**0c — The donation menu's prices are named** (12-17, one quiz): the class change 50 (100 before), the nickname 50, the estate's name 50, the Compass 20, the Brychka 30 / 150 and the Skakun 20 / 100 for a day / a week (the month dropped). Built, NOT
committed (the commit after `c3bc99f`). Everything since `820f710` now waits only for the owner's push and a deploy: the restart notice,
the charters, the Brychka, the Skakun, the Compass — four migrations, all rehearsed on a scratch Postgres (`spec-compass.md` §9). The rest of the donation
menu — the 12-16 list's items 4–7 and the six new options of 12-17 — waits for the owner's pick (`.memory/sessions.md`, the 12-17 evening entry).
**The Compass** (12-17, `spec-compass.md`): signed off, built and committed at a placeholder 20 🟡; `CreateDeathStashes`, the
Skakun's and the Brychka's migrations and the stash's database paths rehearsed on a scratch Postgres 2026-12-17 (§9).

**0b — The rename charters** (12-16, `content/spec/spec-chancellery.md`): committed as `7efd29e`, priced 50 / 50 on 12-17. Then «оновимо
список і вирішимо» — the other options of 12-16 (§7).

**1 — The owner's open questions** — `TODO.md` → Open → "After the move": decree #8 «Ліс годує», decrees #1–2, the estate-name step,
iron before T3, the two defects, newcomers at km 14, the Super's second use, Revoke + the bot's name, the five testers
in the carry-over (a word in the chat), the KIBER UA ads. Build none unasked (auto-memory `feedback-unanswered-means-nothing`).

**2 — Answer the players.** The per-player SQL card and how to run it on the server: `.memory/live-ops.md` → "The move" and "What are
the players doing". Reads of production on the owner's word; a read of the Pi needs his explicit permission (the classifier refuses it).

**3 — Watch the server.** `~/.pm2/logs/ROI-out.log`: `[WATCHDOG]` (none yet on the server), `error`, `[SCREEN]`, `[PHOTO]`;
`.memory/live-ops.md` → "Is the bot alive?".

**4 — The rest of the list** — `TODO.md` → "Open, decided but not done" (every block) and "Walk list" (most of 12-03 → 12-15 shipped
unwalked); the `fight_log` questions (`.memory/live-ops.md` → "Day four").

**Deploying to the server:** `git push` is the owner's, never yours. On the server: `git pull --ff-only`; a Swift change needs a
detached debug build (`setsid -f sh -c "swift build --product RestOfIryna > ~/build.log 2>&1"`, 40–180 s incremental); then the free
pre-flight `ROI_PROJECT_PATH=/home/artania/RestOfIryna ./.build/debug/RestOfIryna --content-digest`, which must match the Mac — then
**ASK before `pm2 restart ROI`**. A change to `content/data` alone needs no build: `/reload` in Telegram (the owner's) or a restart.
After a migration, verify the TABLE, not the log line. Never let `Package.resolved` resolve fresh (SDK 4.6.0). README → "Deployment".

### The baseline and the simulator

**Production since 2026-12-17 23:44 (`351f6fd`, schema v35):** `records 91c2a6b6b2efde19` · `tuning 12178050ae0f1e6a` ·
`spawns 4f775c420e668ab1` · `quests e56ef3bd822d7027` · `king 274b31695b6c84f1`, content hash `33af8af7` (COMBINED `f302dce1a8d267a4`).
The tree differs by the postponed event's dates alone: `records b0a05777eeb31ea1`, COMBINED `25ba698442f4dc3c` — production takes them by
`git pull` + `/reload` (content only, no restart).
**This is the one place the current baseline is kept**; the superseded ones are in `.memory/sessions.md` → "Digest baselines —
superseded", the tree's steps in the Commit index. A knob is invisible to the digest until it is hashed (auto-memory
`feedback-digest-names-constants`).

`simulate --strict`: 0 broken bands, 15 warnings, all deliberate (`TODO.md` → the standing deferrals). Pace to L40 with plots raised
in step with the estate: **99–110 days** (109.9 / 105.1 / 99.3; taps/day ~1,100), every plot at level 1 238–264, every plot at the top
88–97. The technique kit's ~20% off an elite fight holds from level 20 since 12-16 (9–11% at 15–19; `.memory/rebalance.md`). It sees
no tincture, and the pace cannot see depth: the expedition model puts real play at ~600–640 days (auto-memory
`project-expedition-model`).

### Commands

```
/content   /reload   /rename   /news         # dev-only, in Telegram
swift run roi-content validate --strict      # content integrity; exit 1 on any error
swift run -c release roi-content simulate    # balance sweep; --runs/--seed/--levels, --strict gates
swift run roi-content spec <table>           # progression · gates · bestiary · items · sets · economy · opening · king · tinctures · wagon · horse · stars · referrals · winter · events [--event <id>] · plots
swift run RestOfIryna --content-digest       # confirm ONLY the intended change moved
swift test                                   # 780 tests, ~10s
```

A `<!-- generated: … -->` block often quotes PART of its command's output — refresh the rows that moved, never paste the whole
output over it (12-15: a script did, and was reverted).

## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (production on the server, the Pi's stopped bot, any test bot — and no bot on the Mac while its `.env` holds production's
token), and **ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
