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

### Where things stand right now (read 2026-12-23 ~11:35 — read it off the machine before acting on it)

| | |
|---|---|
| HEAD | `main` at `fcec48b` + its records (production stands at `5f6db9c`). Every hash: the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is `5f6db9c` (the owner, 2026-12-23); the deploy records, the cub's reminder, the fortune teller's purchases, the Master's smelt, the walk's report, the chat's links, the arena's leagues, the halved repair, the weaker tincture, the smelting lesson, the carols' three commits and their records wait. Push is the owner's |
| production | **Hetzner** `artania@95.217.16.79` (x86_64, Ubuntu 24.04, PG16 127.0.0.1:5432), pm2 `ROI` (the game) and `ArtaniaChat` (the players' chat bot), checkout and the game's binary at **`5f6db9c`** (restarted 2026-12-23 11:34:02 on the owner's word). `ArtaniaDB` fresh since 2026-12-15 19:58: **113 migrations**, content schema **v35**, hash **`470821af`**. Auto-memory `project-hetzner-server` |
| players | **128 registered at 2026-12-23 11:33** (108 at 12-20 11:47), the top level 15 (two players), 94 on estate tiers 1–2, 78 cubs; the holiday's notices reached 103 by 17:03 and 40 cubs were found in its first five hours; no star payment by 12-19; 700 🟡 given (200 carried from the old game, 460 the testers' reward — 100 of it still in `zlatnyk_carryover` for five who have not come — and 40 to two players on 12-16) |
| the Pi | `rpi5@192.168.0.203`: the TEST bot since 2026-12-19 (below); its `ArtaniaDB` (PG15, 5433) holds the old game, **dumped 2026-12-16** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (`pg_dump -Fc`, 2.1 MB, sha256 `d77d16c9…`; the same file on the Pi). Never boot a build of `main` against it — `WipeForTheMove` would wipe it |
| the test bot | **`@ROfIr_bot` on the Pi, STOPPED since the Pi's 2026-12-20 03:53 reboot** (never `pm2 save`d): the OLD bot's token, `roi_test`, `ROI_MOVED_TO=artania_gamebot`, seed mitya + irina; checkout `da04499` with the owner's test dates in `content/data/events.json` as a local edit — `git stash` it before a pull (`fdbb21b` changed the file). Starting it again was asked, not answered. **The Mac's `.env` holds PRODUCTION's token — never start a bot on the Mac** |
| the tree | **924 tests**, `validate --strict` clean. **NOT live: the carols' lines, list and notice** (`934c00e` · `a54b15d` · `fcec48b`) **and the cub's reminder** (`c648ec5` · `f53ce7e`) **and the fortune teller's purchases** (`18014b1` · `1ca0fe3`) **and the Master's smelt** (`630382f` · `b8f4130`) **and «🏃 Звіт розвідки» with «💬 Чат гри» in five more places** (`fac7161` · `1e37ba6`) **and the arena's five leagues** (`1ad7530`) **and the repair halved** (`e98a1bd`) **and Міцна настоянка at 25% for 30 min** (`3674663`) **and the Master's smelting lesson** (`88ecf22`) — content schema **v36**, hash `8925e616`; 12-23 evening, one restart, **ONE migration (`TeachSmeltToWorkshopOwners`)**; everything before it is LIVE (the 2026-12-23 11:34 restart), most of it unwalked — `TODO.md` → Walk list, the 12-19, 12-20 and 12-23 blocks. The digest's `records` is ahead of production's (below) |

### Where the last sessions stopped

**12-24 night — the carols read before their first evening** (`934c00e` · `a54b15d` · `fcec48b`; `.memory/sessions.md` → the 12-24 entry): three lines that read untrue, the
list of windows by nick at ten a page with no search, the star's notice «Б». Swift + Lingo, no migration, the digest unmoved. **It has to be live before 24.12 17:00.**

**12-23 evening and night — nine changes for the players, all committed, none pushed or live** (`8ba4e1d`..HEAD; `.memory/sessions.md` → the eight 12-23 entries). One
restart, one migration (the lesson's), content schema v35 → **v36**:
- **the cub's reminder** (`c648ec5` · `f53ce7e`): 🥩 / 🤍 after the name on its button (never on «🏠 Дім»), the 12:00 line «…біля печі: голодне й скучило.»;
- **the fortune teller buys** (`18014b1` · `1ca0fe3`, `spec-teller-buys.md`): four herbs, five trophies, 5–20 🪙; one unit asked by a yes or no;
- **the Master smelts ore** (`630382f` · `b8f4130`, `spec-master-smelts.md`): 4 🟤 → 1 🔩 for 10 🪙, everyone; «Руки майстра» and «Виплавка» do not count it;
- **«🏃 Звіт розвідки»** (`fac7161`): the active walk's report in the 🏕 one's shape, at the door and under a death;
- **«💬 Чат гри»** (`1e37ba6`) on both streets, the tavern, the market, the restart notice;
- **the arena's five leagues** (`1ad7530`): Новак 0 · Боєць 900 · Вартовий 1100 · Гвардієць 1300 · Воєвода 1500, the start and everyone's Honor as they were;
- **the repair halved** (`e98a1bd`): the set from zero 203 🪙, a weapon ½ 🪙 a point; the shave as it was;
- **Міцна настоянка weakened** (`3674663`): 25% to spend no Vigor for 30 minutes (50% for an hour) — the morning's post promised the hour, so the next post names it;
- **the Master teaches smelting** (`88ecf22`, `spec-master-smelts.md` §8): from estate level 3 a lesson for 4 🟤 + 2 🪵 + 30 🪙, and only then the workshop smelts; whoever has a workshop counts as taught.

They ship together with the carols (the owner, 12-24: no branch of their own).

**12-22 evening → 12-23 noon — the leaders slowed, the start eased, Vigor by chance, the holiday's numbers** (`e46a0ce` … `5f6db9c`, deployed 12-23 11:34): the dearer
levels from 16, the 15-min rest, «Королівський пайок», techniques 3 / 2 / 3, the cards and Міцна as a 50% chance, the deer on one walk in four, the cub a teen on 25.12.

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**000 — Ship the ten changes: the nine of 12-23 and the carols, by 24.12 17:00 at the latest.** The owner pushes; then on the server pull, build, compare the digest (COMBINED `799ae64730fc7966`), **ask**, `pm2 restart ROI` **and `pm2 restart ArtaniaChat`** (it reads the leagues and the copy at its boot). Before
**24.12 12:00** and the cub's new line goes out that noon. The schema moved, so between the pull and the restart a `/reload` is refused. Before it, if the owner says
yes: the sale, the smelt, the lesson and its migration on a scratch Postgres (`TODO.md` → Walk list, the note on top; auto-memory `reference-deploy-rehearsal`) — asked, not answered. After it: read
the log, walk the 12-24 and the 12-23 evening blocks, offer the players' `/news` post (the 12-23 one in `.memory/live-ops.md` is the format), and verify the migration's TABLE (`TODO.md` → Walk list, the lesson's block), mark the ten LIVE in the records.

**00 — Watch the holiday** (open since 20.12 12:00; played, never walked by us): the log (`error`, `[PHOTO]`, `[SCREEN]`) and
`event_notices` / `event_cubs` / `event_deer` (`.memory/live-ops.md` → "«Зимові знамення» on production"). **24.12 17:00 the first carols ever live** — the star's notice «Б», the list by nick, the caroler paid at the carol: read the
log right after. **Before the finale (8.01 12:00)** the 🌟 thresholds and a prize mechanism — the owner's numbers, never propose them.

**0 — The post of the 12-19/20 changes** — no record that it was sent (`.memory/live-ops.md`; the 12-23 one is beside it, with the format). The widened
screens still want the owner's look on a phone (`TODO.md` → Walk list, the 2026-12-19 block; `ScreenWidth`'s knobs if a label is cut).

**0a — Watch the 12-23 release** (live since 11:34; played, never walked by us): the late levels' markup from 16, the 15-min rest, «Королівський пайок»
(`spec-ration.md`), the techniques at 3 / 2 / 3, Vigor spared by chance (`spec-vigor-chance.md`), the hint at 0 Vigor, the holiday's deer / cub. **Nobody
stood at 16 at the restart; before raising `xpCurve.late` again read `max(level)`.** ~12-29: compare with `.memory/live-ops.md` → "The baseline
before the 12-22 changes". **25.12 12:00** the first teens (their 12:00 line, «🐺 Прожени!» with XP). Offered, not picked: the first ten minutes,
where most of the leavers stop; the ration to tier 3; Bloodlust's ×1.5.

**0a′ — Waiting on the owner's pick; build nothing before it** (auto-memory `feedback-unanswered-means-nothing`): the cub's
care twice a day (the forks; its portions are 1 / 2 / 2 / 3 now) — auto-memory `project-cub-second-feeding-options`; starting the Pi's test bot again
(with `pm2 save`; `git stash` its `events.json` before the pull).

**0b — The registration funnel** (live since 12-16 23:24): watch `[REG]` in the log — where newcomers stop now.

**0c — The pictures for the Market and the Stable** — the owner's (`Assets/capital/market.jpg`, `stable.jpg`); until then both go out as text.

**1 — The owner's open questions** — `TODO.md` → Open → "After the move": decree #8 «Ліс годує», decrees #1–2, the estate-name step,
the two defects, newcomers at km 14, the Super's second use, Revoke + the bot's name, the five testers in the
carry-over, the KIBER UA ads, the rest of the donation menu's options (12-16 items 4–7, the six of 12-17), the U+2800 run off a
first line with a link (offered 12-19, not answered). Build none unasked (auto-memory `feedback-unanswered-means-nothing`).

**2 — Answer the players.** The per-player SQL card and how to run it on the server: `.memory/live-ops.md` → "The move", "What are
the players doing" and "Day four of the new game". Reads of production on the owner's word; a read of the Pi needs the owner's explicit permission.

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

**Production since 2026-12-23 11:34 (`5f6db9c`, schema v35):** `records dd5968289f14a110` · `tuning ebbb2db1e30ea291` ·
`spawns 4f775c420e668ab1` · `quests 6d21077acd388ca1` · `king 274b31695b6c84f1`, content hash `470821af`, COMBINED
`04ac3f72f0940421` — the tree's `records` is
`67c4a443570f74cb`, content hash `8925e616`, COMBINED `799ae64730fc7966` since the smelting lesson (schema v36, not live).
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
swift test                                   # 924 tests, ~15s
```

A `<!-- generated: … -->` block often quotes PART of its command's output — refresh the rows that moved, never paste the whole
output over it (12-15: a script did, and was reverted).

## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (production on the server, the Pi's stopped bot, any test bot — and no bot on the Mac while its `.env` holds production's
token), and **ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
