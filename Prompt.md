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
event «Зимові знамення» (**POSTPONED 2026-12-17**, its dates a year on as a placeholder — **never walked in Telegram**), zlatnyks for
Telegram Stars on «⚙️ → 💛 Донат», the invite-a-friend programme on «⚙️ → 👥 Запросити друзів», the name rules, the guide with
«⚖️ Правила гри», «Чат гри» under the capital. The techniques open at 10 / 15 / 20 since the 2026-12-16 19:25 restart. The owner
relays players' questions into the session: answer from the code and data with a ready Ukrainian reply (`.memory/live-ops.md`).

Standing context: the zlatnyk («златник» 🟡) is credited by hand — one SQL statement on the server now, a reasoned credit with
its own message (`CLAUDE.md` → the zlatnyk rule; auto-memory `project-tester-rewards-2026-12` lists what was paid) — and spent in
the palace's Chancellery (the class change, 50 🟡 since the owner's prices of 12-17 — 100 before); class sets are parked (`.memory/class-sets-concept.md`); the armour's enchant
ladder shipped WITHOUT the bestiary re-solve, which holds only at its price (auto-memory `project-post-rebalance-package`).

### Where things stand right now (read 2026-12-19 ~17:30 — read it off the machine before acting on it)

| | |
|---|---|
| HEAD | `main` at the **2026-12-20 morning records commit** over `31be54a` — twenty-four commits since `2141adb` (`a01fb3d` … `7bda056`, `2c182fb`, `ed97518` · `0423885` · `be4c2ed`, `2d7784d`, `6ccdeaa` · `b4a10e1` · `28d4661`, `d2d561b`, `9460f73`, `da04499`, `a5b8782`, `9d238fc`, `b412249` · `31be54a` + records). Every hash: the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is **`2141adb`** (pushed by the owner 2026-12-18); **the twenty-four commits of 12-19/20 wait for the owner's push**. Push is the owner's. The branch `wipe-2026-12-14` is merged — it may go from GitHub |
| production | **Hetzner** `artania@95.217.16.79` (x86_64, Ubuntu 24.04, PG16 127.0.0.1:5432), pm2 `ROI`, checkout and binary on `main` at **`2141adb`** (restarted 2026-12-18 09:38 on the owner's word; the Christmas event postponed). `ArtaniaDB` fresh since 2026-12-15 19:58: **109 migrations**, content schema **v35**, hash **`f35d77e2`**. Auto-memory `project-hetzner-server` |
| players | **94 registered by 2026-12-19 23:22** (147 accounts, 53 of them still in registration; 15 new accounts and 7 registrations in 24 h; 51 fought in 24 h, 18 in the last hour, 19 in the forest at the read; the leaders L12 / L11 / L10, five at L9; 31 at L1); 89 registered by 2026-12-19 ~12:30 (the leaders L11 / L10 / three at L9; 30 at L1), 119 accounts by 12-18 09:38; 46 registered by 2026-12-16 17:19 (63 accounts); 11 referrals on day one; no star payment yet; 700 🟡 given (200 carried from the old game, 460 the testers' reward — 100 of it still in `zlatnyk_carryover` for five who have not come — and 40 to RensomUA and Teren on the evening of 12-16) |
| the Pi | `rpi5@192.168.0.203`: its bot stopped and saved stopped (2026-12-15 20:00:49); its `ArtaniaDB` (PG15, 5433) holds the old game, **dumped 2026-12-16** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (2026-12-16 20:03, `pg_dump -Fc`, 2.1 MB, 26 tables with data, sha256 `d77d16c9…`; the same file on the Pi). Never boot a build of `main` against it — `WipeForTheMove` would wipe it |
| the test bot | **none.** The Mac's `.env` holds PRODUCTION's token — never start a bot on the Mac. The plan: the old bot's token on the Mac with `roi_test` and `ROI_MOVED_TO` (not set up); `artania_test` on the server is unused (one bot per host: port 8080 is hard-coded) |
| the tree | **871 tests**, `validate --strict` clean. **Committed, NOT live** (one RESTART, not `/reload` — new Lingo keys and the migrations `AddTripStreak`, `CreateHomeHauls`): no third trip in a row, the profile's «🧭 N компаси», every Chancellery shortage naming «💛 Донат», the guide's «🐾 Звірі» / «🏡 Рівні маєтку» on pages, the class icon on the boards, inline buttons as wide as their text (calibrate on a phone), the trader's «Мішок картоплі» and «Оптовий день» from L13; and from the night: a recipe's note stays in the journal after the craft, «📦 Викласти на склад» under a return's list, the meal button counting the warehouse at home; and late: «💬 Чат гри» under the capital, the developer's `/silver`, `/give`, `/items`; and every friend on «👥 Запросити друзів», twenty a page (`a5b8782`); and the holiday's: its copy (the opening notice telling the find, «куті» on the bowl, no count on the window button, the cub's path home — `b412249`) and the carol host's «🎁 Обдарувати» / «🙏 Подякувати» gone, the caroler paid at the carol (`31be54a`). Everything before is LIVE since the 2026-12-18 09:38 restart. The digest is AHEAD of production (below) |

### Where the last sessions stopped

**12-20, morning — the holiday's copy; the carol host's buttons gone; the not-live post** (`b412249` · `31be54a` + records): the removal the
laptop's shutdown cut off finished (tests, the spec's generated line, part 2 §6); the opening notice and the cub's taken line on the owner's
picks; a feeding reminder asked about — three options, NOT picked; the players' post of every not-live change, checked against
production's own texts.

**12-20, night — every friend on «👥 Запросити друзів»** (`a5b8782` + records): twenty a page with arrows, a player's ask.

**12-20, past midnight — the Christmas dates set; two instructions** (`9460f73` + records): opens 20.12 12:00, «Святвечір» 24.12 17:00,
closes 8.01 12:00; production waits for the owner's test on the Pi; the holiday's test scenarios (`.memory/live-ops.md`) and the
not-live checklist given in the chat.

**12-19, late night — «💬 Чат гри»; the developer's gifts; 94 players** (`6ccdeaa` · `b4a10e1` · `28d4661` + records):
`/silver`, `/give` (onto the warehouse), `/items` on the owner's picks, the audit's three findings fixed; the player count read off
production; the peer session's `foundingUsers` change found in the tree and committed apart.

**12-19, night — three players' asks built on the owner's picks; the audit; four commits** (`ed97518` · `0423885` · `be4c2ed` + the
records commit; `.memory/sessions.md` → the 12-19 night entry): a recipe's note stays after the craft; «📦 Викласти на склад» under every
return's «Принесено:» (a ward death too; `CreateHomeHauls`); at the manor the meal button counts the warehouse, the bag first. An
independent review found no blocking bug; the owner picked fixing five small findings (the ward death's save order, the offer settled
only after its send, one `atManor`, a comment, two docs). Each commit built and tested on its own. **Not run against Postgres yet.**

**12-19 — the leaders' pace read; seven players' asks built; the audit; nine commits** (`a01fb3d` … `7bda056` + the records commit;
`.memory/sessions.md` → the 12-19 entry): the leaders' pace read off production (hours played and the 10-minute rest, not the curve; the
options laid out, **nothing picked**); then, each on the owner's pick: never three trips in a row, the Compasses on the profile, «💛 Донат»
in the shortage modal, the guide's long lists on pages, the class on the boards, buttons as wide as their text, the trader's potato job.
An independent review found one latent crash (`parts[-1]` in a beastless forest — fixed); the split into commits was redone after
`git apply --unidiff-zero` misplaced insertions; every commit built and tested in its own worktree.

**12-18 — the Compass: walking past; deployed 09:38** (`2141adb`): the Compass is spent only for an opened stash (`AddStashOpened`
verified on the table, 109 migrations); 300 🟡 to Ірина Чемерис.

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**00 — Deploy the 12-19 batch, when the owner has pushed and asks.** First rehearse `AddTripStreak` and `CreateHomeHauls` (a walk home, a tap of «📦 Викласти на
склад», a failed send keeping the older offer, a two-store meal — through the real services) on a scratch Postgres (ask before
running its binaries; auto-memory `reference-deploy-rehearsal`): a fresh database and the production shape (109 recorded, walks under
way) upgraded by them alone. Then on the server `git pull --ff-only`, a debug build, the pre-flight digest equal to the Mac's (below), and
**ASK before `pm2 restart ROI`** — a RESTART, never `/reload` (new Lingo keys: the potato job's title and description, `unit.compass`, the
guide's row templates, `haul.*`, `inventory.card.in_storage`). After it: verify the TABLE (`exploration_state.trip_streak` integer nullable, `home_hauls`, 111 migrations), then the owner's
look on a phone at the widened screens (`TODO.md` → Walk list, the 2026-12-19 block; tune `ScreenWidth`'s knobs if a label is still cut).

**0 — The leaders' pace: the owner returns to it** (auto-memory `project-leaders-pace-options`, `TODO.md` → Open → "After the move"):
the rest 10 → 25 min (`regenPerMinute` 0.04), an inert XP-curve knob, or ×1.25 from 13 — the owner's pick; build nothing before it.

**0a — The Christmas event: DATES SET 2026-12-20, NOT YET ON THE SERVER** (the owner: opens **20.12 12:00**, «Святвечір» **24.12 17:00**
as designed, closes **8.01 12:00** — 19 game days kept, the cub's [2, 9, 17] untouched; both specs and `EventCubTests` moved with it,
`9460f73`). **Production waits (the owner, 2026-12-20): he tests it first on the test bot on the Pi** — do not copy `events.json` to the
server until he says. When he does: the file alone (the server's equals `2141adb`'s, so the deployed binary takes it), `/reload`; and if it
was copied rather than pulled, **but** the holiday's copy and the carols' payment of 12-20 (`b412249`, `31be54a`) are Lingo and Swift: a
`/reload` on the deployed binary opens it with the OLD texts (the opening notice still «перший», the host's buttons) — open it with the
12-19 batch's restart, or accept that; and if it was copied rather than pulled, `git checkout -- content/data/events.json` before the next `git pull --ff-only` there. Never walked: a test bot first (the old bot's token on the Mac with
`roi_test` and `ROI_MOVED_TO=artania_gamebot`; ASK before starting it), or at least the server's log read right after the opening.
**Before the finale** the 🌟 thresholds and a prize mechanism — the owner's numbers, never propose them.

**0b — The registration funnel** (live since 12-16 23:24): watch `[REG]` in the log — where newcomers stop now.

**0c — The pictures for the Market and the Stable** — the owner's (`Assets/capital/market.jpg`, `stable.jpg`); until then both go out as text.

**1 — The owner's open questions** — `TODO.md` → Open → "After the move": decree #8 «Ліс годує», decrees #1–2, the estate-name step,
iron before T3, the two defects, newcomers at km 14, the Super's second use, Revoke + the bot's name, the five testers in the
carry-over, the KIBER UA ads, the rest of the donation menu's options (12-16 items 4–7, the six of 12-17), the U+2800 run off a
first line with a link (offered 12-19, not answered). Build none unasked (auto-memory `feedback-unanswered-means-nothing`).

**2 — Answer the players.** The per-player SQL card and how to run it on the server: `.memory/live-ops.md` → "The move", "What are
the players doing" and "Day four of the new game". Reads of production on the owner's word; a read of the Pi needs his explicit permission.

**3 — Watch the server.** `~/.pm2/logs/ROI-out.log`: `[WATCHDOG]` (none yet on the server), `error`, `[SCREEN]`, `[PHOTO]`;
`.memory/live-ops.md` → "Is the bot alive?".

**4 — The rest of the list** — `TODO.md` → "Open, decided but not done" and "Walk list" (most of 12-03 → 12-19 shipped or committed
unwalked); the `fight_log` questions (`.memory/live-ops.md` → "Day four").

**Deploying to the server:** `git push` is the owner's, never yours. On the server: `git pull --ff-only`; a Swift change needs a
detached debug build (`setsid -f sh -c "swift build --product RestOfIryna > ~/build.log 2>&1"`, 40–180 s incremental); then the free
pre-flight `ROI_PROJECT_PATH=/home/artania/RestOfIryna ./.build/debug/RestOfIryna --content-digest`, which must match the Mac — then
**ASK before `pm2 restart ROI`**. A change to `content/data` alone needs no build: `/reload` in Telegram (the owner's) or a restart.
After a migration, verify the TABLE, not the log line. Never let `Package.resolved` resolve fresh (SDK 4.6.0). README → "Deployment".

### The baseline and the simulator

**Production since 2026-12-18 09:38 (`2141adb`, schema v35; the content of `bd21ac8`):** `records b0a05777eeb31ea1` ·
`tuning 12178050ae0f1e6a` · `spawns 4f775c420e668ab1` · `quests e56ef3bd822d7027` · `king 274b31695b6c84f1`, content hash `f35d77e2`
(COMBINED `25ba698442f4dc3c`). **The tree is ahead of it:** `records 2b7e7d18d73268ee` (the potato job, then the Christmas dates of 12-20) ·
`tuning 43709637b98cd9b8` (the trip cap, hashed) · `quests 6d21077acd388ca1` (the trader's pool) · `spawns` and `king` unmoved; content hash
`00e2e4e2`, COMBINED `dbd6beae718572ef` — the pre-flight digest of the 12-19 deploy must read these (before the dates: `f50388873ecf8a57`,
`73a368f3`, `0586e0b8a2854802`).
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
swift test                                   # 871 tests, ~15s
```

A `<!-- generated: … -->` block often quotes PART of its command's output — refresh the rows that moved, never paste the whole
output over it (12-15: a script did, and was reverted).

## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (production on the server, the Pi's stopped bot, any test bot — and no bot on the Mac while its `.env` holds production's
token), and **ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
