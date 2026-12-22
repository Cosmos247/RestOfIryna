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
event «Зимові знамення» (postponed 12-17; **OPEN since 2026-12-20 12:00**, the deer since 17:02 — played, never walked by us), zlatnyks for
Telegram Stars on «⚙️ → 💛 Донат», the invite-a-friend programme on «⚙️ → 👥 Запросити друзів», the name rules, the guide with
«⚖️ Правила гри», «Чат гри» under the capital. The techniques open at 10 / 15 / 20 since the 2026-12-16 19:25 restart. The owner
relays players' questions into the session: answer from the code and data with a ready Ukrainian reply (`.memory/live-ops.md`).

Standing context: the zlatnyk («златник» 🟡) is credited by hand — one SQL statement on the server now, a reasoned credit with
its own message (`CLAUDE.md` → the zlatnyk rule; auto-memory `project-tester-rewards-2026-12` lists what was paid) — and spent in
the palace's Chancellery (the class change, 50 🟡 since the owner's prices of 12-17 — 100 before); class sets are parked (`.memory/class-sets-concept.md`); the armour's enchant
ladder shipped WITHOUT the bestiary re-solve, which holds only at its price (auto-memory `project-post-rebalance-package`).

### Where things stand right now (read 2026-12-20 ~17:05 — read it off the machine before acting on it)

| | |
|---|---|
| HEAD | `main` at the **2026-12-20 evening records commit** over `fdbb21b` — twenty-seven commits since `2141adb` (`a01fb3d` … `7bda056`, `2c182fb`, `ed97518` · `0423885` · `be4c2ed`, `2d7784d`, `6ccdeaa` · `b4a10e1` · `28d4661`, `d2d561b`, `9460f73`, `da04499`, `a5b8782`, `9d238fc`, `b412249` · `31be54a`, `033e218`, `2496b2a`, `fdbb21b` + records). Every hash: the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is **`fdbb21b`** (pushed by the owner 2026-12-20, three pushes that day); only the evening records commit waits for his push. Push is the owner's. The branch `wipe-2026-12-14` is merged — it may go from GitHub |
| production | **Hetzner** `artania@95.217.16.79` (x86_64, Ubuntu 24.04, PG16 127.0.0.1:5432), pm2 `ROI`, checkout and binary on `main` at **`fdbb21b`** (restarted 2026-12-20 17:02:06 on the owner's word — the day's second restart: 11:47:57 on `2496b2a` brought the 12-19/20 batch and opened «Зимові знамення» at 12:00; 17:02 the deer from 20.12 17:00). `ArtaniaDB` fresh since 2026-12-15 19:58: **111 migrations**, content schema **v35**, hash **`38153418`**. Auto-memory `project-hetzner-server` |
| players | **108 registered at 2026-12-20 11:47** (the pre-deploy read; 94 at 12-19 23:22, the leaders then L12 / L11 / L10); the holiday's notices reached 103 by 17:03 and 40 cubs were found in its first five hours; no star payment by 12-19; 700 🟡 given (200 carried from the old game, 460 the testers' reward — 100 of it still in `zlatnyk_carryover` for five who have not come — and 40 to RensomUA and Teren on 12-16) |
| the Pi | `rpi5@192.168.0.203`: the TEST bot since 2026-12-19 (below); its `ArtaniaDB` (PG15, 5433) holds the old game, **dumped 2026-12-16** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (`pg_dump -Fc`, 2.1 MB, sha256 `d77d16c9…`; the same file on the Pi). Never boot a build of `main` against it — `WipeForTheMove` would wipe it |
| the test bot | **`@ROfIr_bot` on the Pi, STOPPED since the Pi's 2026-12-20 03:53 reboot** (never `pm2 save`d): the OLD bot's token, `roi_test`, `ROI_MOVED_TO=artania_gamebot`, seed mitya + irina; checkout `da04499` with the owner's test dates in `content/data/events.json` as a local edit — `git stash` it before a pull (`fdbb21b` changed the file). Starting it again was asked, not answered. **The Mac's `.env` holds PRODUCTION's token — never start a bot on the Mac** |
| the tree | **900 tests** (12-22), `validate --strict` clean. **Everything committed is LIVE** (the 2026-12-20 restarts: 11:47 `2496b2a`, 17:02 `fdbb21b`), most of it unwalked — `TODO.md` → Walk list, the 12-19 and 12-20 blocks. The digest equals production's (below) |

### Where the last sessions stopped

**12-20, morning → evening — the holiday opened; two deploys; the deer from the first evening** (`b412249` · `31be54a` · `2496b2a` ·
`fdbb21b` + records; `.memory/sessions.md` → the 12-20 entry and both deploy entries): the removal of the carol host's «Обдарувати» /
«Подякувати» (cut off by the laptop's shutdown) finished — the caroler paid at the carol; the holiday's copy on the owner's picks; the
players' post of every not-live change written and checked against production's texts (kept in `live-ops.md`, not sent); production
deployed at 11:47 — «Зимові знамення» opened at 12:00 (the ❄️ notice to 103) — and at 17:02 for the deer from 20.12 17:00 with a notice
of its own and «Вбити» with the class's attack icon; 40 cubs by 17:03. Asked and not answered: a feeding reminder (three options),
starting the Pi's test bot again.

**12-20, night — every friend on «👥 Запросити друзів»; the Christmas dates set** (`a5b8782`, `9460f73` + records): twenty friends a page
with arrows (a player's ask); the dates 20.12 12:00 → 8.01 12:00 with «Святвечір» kept on 24.12 17:00; the holiday's test scenarios
(`.memory/live-ops.md`).

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**00 — Watch the holiday** (open since 20.12 12:00; played, never walked by us): the log (`error`, `[PHOTO]`, `[SCREEN]`) and
`event_notices` / `event_cubs` / `event_deer` (`.memory/live-ops.md` → "«Зимові знамення» on production"). **22.12 12:00** the first
puppies. **24.12 17:00 the first carols ever live** — the caroler paid at the carol, «Святвечір» without the deer's paragraph: read the
log right after. **Before the finale (8.01 12:00)** the 🌟 thresholds and a prize mechanism — the owner's numbers, never propose them.

**0 — The players' post by `/news`**, after the owner's look on a phone at the widened screens (`TODO.md` → Walk list, the 2026-12-19
block; tune `ScreenWidth`'s knobs if a label is still cut). The text: `.memory/live-ops.md` → "The players' post of the 12-19/20 changes".

**0a — The late levels' markup and the 15-min rest** (12-22, the owner's picks: +15% a level past 15, ×2 at most — `xpCurve.late`;
`regenPerMinute` 0.1 → 0.0667): **the restart must land
before the first player reaches 16** — read `max(level)` just before it; if someone is past 15, move `afterLevel` up first. Then re-read
the leaders in a week (~12-29; `.memory/rebalance.md` → "The late levels' markup").

**0a″ — The King's ration** (12-22, built, NOT live: `spec-ration.md`) — half the Vigor on estate tiers 1–2, a commit of its own after the
curve's; then the techniques at 3 / 2 / 3 and **sparing Vigor as a chance** (`spec-vigor-chance.md`). All committed 12-22
(`e46a0ce` · `b59ba53` · `a35ece2` · `0e463f7`), then the holiday's (`72a9dfc` · `1316e1b` · `7064fed`: the deer, the cub, its picture), NOT pushed, NOT live: one restart, no migration, before
anyone reaches 16 and **before 25.12 12:00**, when the first cubs turn teen. Offered, not picked: the first ten minutes, where most of the leavers stop.

**0a′ — Waiting on the owner's pick; build nothing before it** (auto-memory `feedback-unanswered-means-nothing`): the cub's feeding
reminder (three options) and its care twice a day (the forks) — auto-memory `project-cub-second-feeding-options`; starting the Pi's test bot again
(with `pm2 save`; `git stash` its `events.json` before the pull).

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

**4 — The rest of the list** — `TODO.md` → "Open, decided but not done" and "Walk list" (most of 12-03 → 12-20 shipped
unwalked); the `fight_log` questions (`.memory/live-ops.md` → "Day four").

**Deploying to the server:** `git push` is the owner's, never yours. On the server: `git pull --ff-only`; a Swift change needs a
detached debug build (`setsid -f sh -c "swift build --product RestOfIryna > ~/build.log 2>&1"`, 40–180 s incremental); then the free
pre-flight `ROI_PROJECT_PATH=/home/artania/RestOfIryna ./.build/debug/RestOfIryna --content-digest`, which must match the Mac — then
**ASK before `pm2 restart ROI`**. The ssh that launches the build hangs until the build ends: run it in the background and poll
`pgrep -x swift-build` from a second connection; a texts-only commit needs no rebuild (build the code commit while it waits). A change to `content/data` alone needs no build: `/reload` in Telegram (the owner's) or a restart.
After a migration, verify the TABLE, not the log line. Never let `Package.resolved` resolve fresh (SDK 4.6.0). README → "Deployment".

### The baseline and the simulator

**Production since 2026-12-20 17:02 (`fdbb21b`, schema v35):** `records d75285da61e3bf49` · `tuning 43709637b98cd9b8` ·
`spawns 4f775c420e668ab1` · `quests 6d21077acd388ca1` · `king 274b31695b6c84f1`, content hash `38153418`, COMBINED
`b5e20f8df4ee3904`. The game restarted 2026-12-22 19:27 (built 19:24; its digest not read there — the tree's that day was `records
9d3b452267fbe7b9` · `tuning 43709637b98cd9b8`, spawns / quests / king as above, content hash `d39a6de3`, COMBINED `e9bdef8eea0168d4`).
**The tree since the late markup and the 15-min rest (12-22, NOT live):** `tuning b4b3305db85d0f27`, the rest as that day's, content hash
`b9000d22`, COMBINED `4b7216d385a453cb`; **with the King's ration on top** `tuning 3bcfab8f8d00f9cf`, `9df214c8`, COMBINED `c25157bebfc8192f`;
with the techniques at 3 / 2 / 3 `tuning 45613859dda8d301`, `31007de1`, COMBINED
`8619a69a00ec8e8a`; with the chance to spare Vigor `tuning ebbb2db1e30ea291`, `afbba7bd`,
COMBINED `72e46251af88efb0`; **with the holiday's numbers of 12-22 — the tree now** `records dd5968289f14a110`, `470821af`, COMBINED `04ac3f72f0940421`.
**This is the one place the current baseline is kept**; the superseded ones are in `.memory/sessions.md` → "Digest baselines —
superseded", the tree's steps in the Commit index. A knob is invisible to the digest until it is hashed (auto-memory
`feedback-digest-names-constants`).

`simulate --strict`: 0 broken bands, 14 warnings, all deliberate (`TODO.md` → the standing deferrals). Pace to L40 with plots raised
in step with the estate: **164–182 days** (182.2 / 173.9 / 164.4; taps/day ~1,250; 99–110 before the late markup and the ration), every plot at
level 1 426–472, every plot at the top 155–172. The technique kit's ~20% off an elite fight holds from level 20 since 12-16 (9–11% at 15–19; `.memory/rebalance.md`). It sees
no tincture, and the pace cannot see depth: the expedition model puts real play at ~600–640 days (auto-memory
`project-expedition-model`).

### Commands

```
/content   /reload   /rename   /news         # dev-only, in Telegram
swift run roi-content validate --strict      # content integrity; exit 1 on any error
swift run -c release roi-content simulate    # balance sweep; --runs/--seed/--levels, --strict gates
swift run roi-content spec <table>           # progression · gates · bestiary · items · sets · economy · opening · king · tinctures · wagon · horse · stars · referrals · winter · events [--event <id>] · plots
swift run RestOfIryna --content-digest       # confirm ONLY the intended change moved
swift test                                   # 900 tests, ~15s
```

A `<!-- generated: … -->` block often quotes PART of its command's output — refresh the rows that moved, never paste the whole
output over it (12-15: a script did, and was reverted).

## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (production on the server, the Pi's stopped bot, any test bot — and no bot on the Mac while its `.env` holds production's
token), and **ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
