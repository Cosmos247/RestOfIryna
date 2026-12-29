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

### Where things stand right now (read 2026-12-26 ~00:15 — read it off the machine before acting on it)

| | |
|---|---|
| HEAD | `main`, ten commits past `ec357d6`, where production stands. Every hash: the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is `ec357d6` (the owner, 2026-12-26). Push is the owner's |
| production | **Hetzner** `artania@95.217.16.79` (x86_64, Ubuntu 24.04, PG16 127.0.0.1:5432), pm2 `ROI` (the game) and `ArtaniaChat` (the players' chat bot), checkout and both binaries at **`ec357d6`** (the game restarted 2026-12-26 00:13:41, quietly, `ArtaniaChat` 00:13:53, both on the owner's word). `ArtaniaDB` fresh since 2026-12-15 19:58: **116 migrations**, content schema **v38**, hash **`de9e56dc`**. Auto-memory `project-hetzner-server` |
| players | **155 registered at 2026-12-25 21:44** (130 at 12-24 15:04), the top level 17, 72 fought within a day (12-25 01:26); the holiday's notices reached 103 by 17:03 and 40 cubs were found in its first five hours; no star payment by 12-19; 700 🟡 given (200 carried from the old game, 460 the testers' reward — 100 of it still in `zlatnyk_carryover` for five who have not come — and 40 to two players on 12-16) |
| the Pi | `rpi5@192.168.0.203`: the TEST bot since 2026-12-19 (below); its `ArtaniaDB` (PG15, 5433) holds the old game, **dumped 2026-12-16** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (`pg_dump -Fc`, 2.1 MB, sha256 `d77d16c9…`; the same file on the Pi). Never boot a build of `main` against it — `WipeForTheMove` would wipe it |
| the test bot | **`@ROfIr_bot` on the Pi, STOPPED since the Pi's 2026-12-20 03:53 reboot** (never `pm2 save`d): the OLD bot's token, `roi_test`, `ROI_MOVED_TO=artania_gamebot`, seed mitya + irina; checkout `da04499` with the owner's test dates in `content/data/events.json` as a local edit — `git stash` it before a pull (`fdbb21b` changed the file). Starting it again was asked, not answered. **The Mac's `.env` holds PRODUCTION's token — never start a bot on the Mac** |
| the tree | **981 tests**, `validate --strict` clean. **NOT live: a beast past its own ground** (12-29, `spec-bestiary.md` §18), **the tarot's odds by level** (12-27, `spec-vigor-chance.md` §7), **the ratings' first fifty** (12-27, Swift alone), **the guild's house** (12-27, `e01bdce`, and its screens after the owner's look, §11; `spec-guild-house.md`; schema **v39**, hash `119a5c0a` with all of these, ONE migration `CreateGuildHouse`) **and a thanks by a tag** (12-26; `ArtaniaChat` alone: build it, `pm2 restart ArtaniaChat`). Everything else is LIVE — the chat bot's evening of 12-25 since the 2026-12-26 00:13 restart, the rest since 12-25 21:46, most of it unwalked — `TODO.md` → Walk list, the 12-19 → 12-25 blocks |

### Where the last sessions stopped

**12-25 late evening — the chat bot's greetings** (`spec-chat-bot.md` §3.6; `.memory/sessions.md`): ten texts the owner picked, chosen by the circumstances. Two questions
asked and not answered, nothing built for them: the game's nickname or the Telegram name, a line with the game's address for a non-player. The «@pysar_artanii_bot»
tail of `/card` is Telegram's own: the command stays, the word «картка» stands beside it (§3.2). Then **the card counts falls** (§3.2, variant 1 of four): `users.forest_falls`, from 0 for everybody. Then **thanks** (§3.8): a «дякую» as an answer counts for the one answered. LIVE since 26.12 00:13. The owner has the players' post (chat or `/news`), not sent when written.

**12-24 night → 12-25 — what an outgrown beast pays and leaves** (`572dbf8` · `662ff1e`; `spec-bestiary.md` §17; `.memory/sessions.md` → the 12-25 entry and the deploy's): the owner wanted the climb
slower. XP: 5 levels of gap free, then −5% each, never below 70%; from the moose on meat 1–2 pieces at 60%, hide at 40%; the guide says it. New estate levels past 7 and
buildings with levels were shown and **put aside by the owner — nothing approved**. LIVE since 25.12 21:46, the post sent.

**12-24 night — the carols read before their first evening** (`934c00e` · `a54b15d` · `fcec48b`; `.memory/sessions.md` → the 12-24 entry): three lines that read untrue, the
list of windows by nick at ten a page with no search, the star's notice «Б». Swift + Lingo, no migration, the digest unmoved. LIVE since 24.12 15:02.

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**000000 — A beast past its own ground** (`spec-bestiary.md` §18, signed off and built 12-29): goes with the next restart, beside the guild's house. A week after it compare with the
read of 12-28 (`.memory/rebalance.md` → "Beasts past their own ground").

**00000 — The guild's house** (`spec-guild-house.md`, built 12-27, `e01bdce`): its SQL rehearsed on the server's `artania_test` on 12-29 (25 checks in a
rolled-back transaction, two gifts at once; 15 more for `db02234`, the button that raises the house and the portions; again if the migration or the services change), so next the owner's push and a restart. The digest COMBINED `a02c1264efec4d9e` (the tarot's odds and the beasts past their ground with it). Walk it with two accounts (`TODO.md` → Walk list, 12-27).

**0000 — After the 12-25 21:46 deploy** (the owner's `/news` went out at 21:48: 110 of 154): about 01-01 compare XP an active hour at levels 14–17 (9,300 before,
about 7,900 expected if they hunt as they did) and the share of their walks past km 25 (17%); walk the 12-24 evening and the 12-25 blocks (`TODO.md` → Walk list).
The XP was checked on live walks and is right to the unit; **the drops' chances are not read yet** (offered for 26.12: a few hundred kills from the moose on; the recipe —
`.memory/live-ops.md` → "Checking a change of XP on live walks"). The owner was asked to open the guide's «👤 Персонаж» → «✨ Рівні» and the list of plots.
**Offered, not answered:** where the 77 accounts still in registration stopped (152 of 229 through on 25.12 01:26); a stronger forest from the moose on, +10 / 20 / 30%.
**Put aside by the owner, nothing approved:** new estate levels and buildings with levels (`.memory/rebalance.md` → "What the estate could grow into").

**000 — After the 12-24 15:02 deploy** (the owner's `/news` went out at 15:04: 90 of 130; the text — `.memory/live-ops.md` → "The players' post of the 12-24 release"): watch
the first sales to the fortune teller, the Master's smelt and his lesson — none was rehearsed on a database; walk the 12-24 and the 12-23 evening blocks (`TODO.md` → Walk list).

**00 — Watch the holiday** (open since 20.12 12:00; played, never walked by us): the log (`error`, `[PHOTO]`, `[SCREEN]`) and
`event_notices` / `event_cubs` / `event_deer` (`.memory/live-ops.md` → "«Зимові знамення» on production"). The carols run since 24.12 17:00 and pay as designed
(`.memory/live-ops.md` → "The carols' first evening"). **Before the finale (8.01 12:00)** the 🌟 thresholds and a prize mechanism — the owner's numbers, never propose them.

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

**Production since 2026-12-25 21:46 (`850363f`, schema v38), and the tree's:** `records e609a6f8882b5c76` · `tuning 2485b3a990a338ea` ·
`spawns 4f775c420e668ab1` · `quests 6d21077acd388ca1` · `king 274b31695b6c84f1`, content hash `de9e56dc`, COMBINED `10646c0526fbdbad`. The tree since the guild's house (v39, not live): `records
294f9aeaa62c72ec` · `tuning e11926a40ff6dd62` · `spawns 4820d922bc475e4d`, content hash `700a208a`, COMBINED `a02c1264efec4d9e` (the tarot's odds of 12-27, the guild's five levels, its joining from 10 and the beasts past their ground of 12-29 in it).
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
swift test                                   # 981 tests, ~15s
```

A `<!-- generated: … -->` block often quotes PART of its command's output — refresh the rows that moved, never paste the whole
output over it (12-15: a script did, and was reverted).

## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (production on the server, the Pi's stopped bot, any test bot — and no bot on the Mac while its `.env` holds production's
token), and **ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
