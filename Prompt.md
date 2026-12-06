# ROI Session Primer

Read this first, then `.memory/INDEX.md`. `CLAUDE.md` (loaded every session) holds the rules; this
file holds only the live state, the open threads and the next action — **the last two sessions at
most, never a history**. Everything else has one home: the changelog is the **Commit index** at the
top of `.memory/sessions.md` (a dated entry per session, a `## Deploy —` entry per restart);
decisions and measurements, `.memory/rebalance.md`; open items and the walk list, `TODO.md`; what
the shipped game does, `README.md` → Roadmap and `.memory/status.md`; the pipeline,
`.memory/content-pipeline.md`.

## ⏳ ACTIVE WORK — the public test: player support, live-play polish, small features

**Since 2026-10-07 18:34 the game is public** (`ROI_OPEN_ACCESS=1`) and the owner relays players'
questions into the session. Answer from the code and data with a ready Ukrainian reply;
snapshots, reading traps and a verified FAQ: `.memory/live-ops.md`. The pre-release rebalance is
done and deployed (Phases 3–11); every defect so far came from someone PLAYING, none from a test.

**In flight now: the WIPE before the Christmas event**, and what ships around it — the Christmas
event «Зимові знамення» (the name picked 12-06; `28603e4`, never run, schema v35; must be live before Fri
18.12 12:00), **zlatnyks for Telegram Stars** (`80b257e` — a deploy of its own BEFORE the wipe) and
**the invite-a-friend programme** (`4d8dc47` — opens at the wipe's moment). The wipe's own migration
is not written yet, and the owner has a proposed triage of every deferred item to pick from (Next
action W). The newest LIVE work is winter on the walk and the winter art (the 2026-12-02 00:26
restart); what each restart carried is its `## Deploy —` entry in `.memory/sessions.md`.

Standing context: the zlatnyk («златник» 🟡) is credited by hand in DBeaver and spent in the
palace's Chancellery («🟡 Канцелярія», code `treasury`); class sets are parked
(`.memory/class-sets-concept.md`); the armour's enchant ladder shipped WITHOUT the bestiary re-solve,
which holds only at its price — a cheaper enchant or anything stronger still needs the re-solve
(auto-memory `project-post-rebalance-package`).

### Where things stand right now (git as read 2026-12-05; the Pi as last read 2026-12-02 00:26)

| | |
|---|---|
| HEAD | committed and **NOT pushed** on top of `af37fd4`: the Christmas event `28603e4`, the stars `80b257e`, the referral programme `4d8dc47`, each with its records commit; the docs trim `b1588ae`; the double-tap stamps and the photo fallback `4e700dd`, «Перше враження» `5d2fae3`, «Баланс» `49cb899`, the test-walk changes `a8ac404`, the name rules `714cb02`, the old chat buttons `a0dc205`, the nickname index `38fdea0`, the move's decided parts `4485a5a`, each
with its records commit. Read HEAD off the machine; every hash and what it did is the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is **`af37fd4`** (pushed by the owner 2026-12-02). Push is the owner's |
| running on the Pi | **`af37fd4`**, a debug build on the Pi, online since the **2026-12-02 00:26:05** restart. Content schema **v34**, content hash **`0f30ca2b`**, COMBINED `f4fc76d631332848`; 95 migrations. Every boot logs ~14–26 `403 blocked` lines. **Read it off the machine before acting on this line** (auto-memory `feedback-ask-the-machine-not-the-record`) |
| the tree | content schema **v35** (the event, `treasury.json` → `stars`, `referrals.json`); the Pi runs v34 and the handshake refuses a mismatch, so content and binary ship together, a build on the Pi included; **762 tests**, `validate --strict` clean |
| access | **The door is OPEN** — `ROI_OPEN_ACCESS=1` in the Pi's `.env`. Close it by removing the line and restarting; nobody already in is locked out. Snapshots: `.memory/live-ops.md` |
| waiting for a restart | Everything on `main` past `af37fd4`. **Never `git pull` + a bare `pm2 restart ROI`**: the v35 content stops the v34 binary at boot (`ContentLoader` → `schemaMismatch`, thrown out of `configure`). The next deploy is pull, a Pi build, the digest, the migrations, the restart — and carries the event (closed by its dates), the stars and the referral programme (closed until `opensAt`), `8346e28`'s quotes, the double-tap stamps and the photo fallback with the tarot's JPEGs (`4e700dd`; a button from before the restart redraws and pays nothing), and **eight migrations**: `CreateEventCubs`, `AddCubToExplorationState`, `CreateEventHolidayTables`, `CreateStarPayments`, `AddStarsTermsVersion`, `CreateReferrals`, `AddDeerFirstWalk`, `AddNicknameKey` (the UNIQUE nickname key, filled oldest first). All eight rehearsed 12-06 on a scratch Postgres (`TODO.md`). **Never walked in Telegram before going live:** winter on the walk and the winter art — read the log for `error`, `[SCREEN]` and `[PHOTO]` after the first evening |

### Where the last sessions stopped

**12-06, afternoon, later — the "required" block** (three quiz rounds): the game MOVES to `@artania_gamebot` with the wipe on
**Mon 14.12 20:00**; built — the stars' terms v2, `opensAt`, `ROI_MOVED_TO`, the event named «Зимові знамення»; the eight migrations
rehearsed; `WipeForTheMove` written and rehearsed (it caught `sum()`'s NUMERIC) for a commit of its own; the walks as one big pass at
the end; the test bot stopped. Committed `4485a5a`, `4e5312e` + records on `main`; the wipe on the branch `wipe-2026-12-14` (`b709cd6`, cut from `a296f21` — bring it
up to `main` before the 14.12 deploy). The Pi's tables checked: no stray one. `.memory/sessions.md` → the 12-06 afternoon-later entry.

**12-06, afternoon — unique nicknames held by the database BUILT (NOT live, `38fdea0` + records; NOT rehearsed)**: `users.nickname_key`
under a UNIQUE index (`AddNicknameKey`, filled oldest first), so two registrations in the same instant cannot take one name; the
owner's answers on the list: the deletion tool not needed for now (dropped), a step-2 nickname stays taken (left as is). Running
the downloaded Postgres binaries for the rehearsal was refused by the session's safety check — the rehearsal is the owner's to
allow, with the deploy's other migrations. `.memory/sessions.md` → the 12-06 afternoon entry.

Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**W — The wipe and the MOVE to `@artania_gamebot`, Mon 14.12 at 20:00 Kyiv** (decided 12-06; each step on the owner's word):
1. **Built and rehearsed 12-06 (NOT live):** the stars' terms v2, `opensAt` = 14.12 20:00, `ROI_MOVED_TO`, the nickname index, the
   eight migrations rehearsed, **`WipeForTheMove`** written and rehearsed — on a commit of its own (branch `wipe-2026-12-14`), never
   on `main` before the deploy (the owner's guard). «Новачки» answered 12-06: all three LEFT AS IS (the 90-minute 🏕 run, the Vigor prices, decree #15 — read who stands
   on #15 a week after 14.12). Left: the event's English copy (the uk lines he looked at were kept); `/help` and the name prompts' warning line are his, later.
2. **The ONE big test-bot walk once everything is built** (the owner's word, 12-06): every unticked block of `TODO.md` → Walk list —
   the stars with a 1 🟡 · 5 ⭐ pack in a working copy (a real payment, `/refund`, `/reconcile`), the event with its times moved to
   "now" in a working copy, the referrals with two accounts, the old buttons, the names. ASK before starting the bot.
3. **14.12, 20:00 — the deploy, done BY THE OWNER himself on the day** (his word, 12-06; "Deploying to the Pi" below): `main` + the wipe branch, a Pi build, the digest, and in the Pi's
   `.env` the NEW token (`@artania_gamebot`); the migrations (eight + the wipe) run at that boot. Before it: `/news` on the old bot
   with the link. After it: the old bot's token goes to the Mac as the owner's test bot, with `ROI_MOVED_TO=artania_gamebot` in its
   `.env`. **Never a hand truncate in DBeaver** (auto-memory `project-wipe-before-christmas`).
4. After the deploy: verify the tables (`users_nickname_key_unique`, the carry-over sums the log named, `CreateReferrals`).
5. **The Christmas event** — 00 below; part 1 opens 18.12 12:00; the finale's thresholds before 6.01.

**00 — The Christmas event: walk, rehearse, deploy before Fri 18.12 12:00** (`28603e4`, NOT pushed). In order, each on the owner's word:
1. **The test-bot walk** — ASK before starting `@artania_gamebot`; the event's times moved to "now" in a working copy of `events.json`
   only, never committed; two accounts for the carols. `TODO.md` → Walk list, the 2026-12-03 block.
2. **Rehearse the migrations** — the event's three with the stars' two and the referral programme's one (W2), on a scratch Postgres
   seeded as v34.
3. **The owner's four cub pictures** (`Assets/events/christmas_2026/cub_blind|cub_pup|cub_teen|cub_wolf.jpg`); the card keeps the house's
   picture without them; measure its caption once they are in.
4. **The deploy** — the stars' deploy (W2) carries the event too. Part 1 live before 18.12 12:00, part 2 before 24.12 17:00 — one
   deploy before 18.12 covers both.
5. Before 6.01: the finale's thresholds and a prize mechanism (the owner's numbers — never propose them), the display name, the English
   copy, the owner's look at the copy the build changed (`TODO.md` → Open, the 12-03 block).

**1 — Walk what is live and was never walked** — `TODO.md` → "Walk list", every unticked block. No human has seen the whole King's
chain, and `/reload` has never run against a real database. The testers' page still needs updating and dating (`TODO.md`, the
King's Phase 3 block).

**2 — Answer the players.** Read the answer off the code and data, end with a ready Ukrainian
reply. Snapshot SQL and its reading traps: `.memory/live-ops.md`. Lost buttons: its FAQ row (ask
whether the ⊞ icon is in the input field; `/menu` re-sends them).

**3 — Watch the poll loop.** A new `[WATCHDOG]` line in `~/.pm2/logs/ROI-out.log` is a freeze the limiter fix did not cover —
check `last -x reboot` first (`.memory/live-ops.md` → "Is the bot alive?"; auto-memory `project-poll-loop-freeze`).

**4 — The known open defects** (the owner, 2026-11-29: after the deploy, not before; the 12-05 triage proposes several of them
before the wipe) — `TODO.md` → "Open, decided but not done" → its first block.

**5 — Questions waiting on the owner** — `TODO.md` → "Open, decided but not done", every block. Build none of them without the
owner's answer (auto-memory `feedback-unanswered-means-nothing`). Eating straight from the warehouse and the estate-name hint are
DROPPED (10-11, the owner) — never raise them again.

**6 — Read the rest of the `fight_log`.** Still unread: `estate_level` (do players hold the estate back? T6 gains nothing per day)
and how many wins are one tap — what the technique rework was for (`.memory/live-ops.md` → "Day four").

**Deploying to the Pi:** `git push` is the owner's, never yours. On the Pi: `git pull --ff-only`, a
detached debug build, then the free pre-flight
`ROI_PROJECT_PATH=/home/rpi5/RestOfIryna ./.build/debug/RestOfIryna --content-digest`, which must
match the Mac BEFORE the restart is ordered — then **ASK before `pm2 restart ROI`**. A content or
schema change ships `content/data` and the binary TOGETHER (the handshake — **v34** on the Pi, **v35** in the tree —
refuses a mismatch, a `/reload` included). After a migration, verify the TABLE, not the log line. Recipe and
traps: auto-memory `linux-build-gap`, `project-pi-deploy-swiftenv`, `reference-deploy-rehearsal`. A change with
no Swift needs no build there. Restart with plain `pm2 restart ROI` (no `--update-env`).

### The baseline and the simulator

**On the Pi since 2026-12-02 00:26:05 (`af37fd4`, schema v34):** `records 28cec7acf497402b` · `tuning a32cd943d2618bf1` ·
`spawns 4f775c420e668ab1` · `quests dbc5fbf1c8f887f3` · `king 274b31695b6c84f1`, content hash `0f30ca2b` (COMBINED
`f4fc76d631332848`). **The tree's since 2026-12-06, afternoon (the stars' terms v2 and `opensAt` 14.12 20:00, schema v35):** `records 39872e59b4341056`,
`tuning d236733cefee79e3`, the other three as on the Pi, content hash `29e2ca2e`, COMBINED `23c71ede789707c6` — `records` moved for
`termsVersion` and `opensAt` (before them, at `a8ac404`: `records 18dfbbc7278f28de`, content `bb556f68`, COMBINED `624da75873e4949e`);
the Pi's pre-flight must read these before the next restart. **This is the one place the current baseline is kept**; the superseded ones are in
`.memory/sessions.md` → "Digest baselines — superseded", and the tree's steps in the Commit index.
A knob is invisible to the digest until it is hashed (auto-memory `feedback-digest-names-constants`).

`simulate --strict`, on the Pi's content and the tree alike: 18 of 18 invariance rows, 0 broken bands, 15 warnings, all deliberate
(`TODO.md` → the standing deferrals). Pace to L40 with plots raised in step with the estate: **99–110 days** (109.9 / 105.1 / 99.3;
taps/day ~1,100), every plot at level 1 238–264, every plot at the top 88–97. It sees no tincture. The pace cannot see depth: the
expedition model puts real play at ~600–640 days (auto-memory `project-expedition-model`, `.memory/rebalance.md`).

### Commands

```
/content   /reload                           # dev-only, in Telegram: inspect and hot-swap
swift run roi-content validate --strict      # content integrity; exit 1 on any error
swift run -c release roi-content simulate    # balance sweep; --runs/--seed/--levels, --strict gates
swift run roi-content spec <table>           # progression · gates · bestiary · items · sets · economy · opening · king · tinctures · wagon · horse · stars · referrals · winter · events [--event <id>] · plots
swift run RestOfIryna --content-digest       # confirm ONLY the intended change moved
swift test                                   # 762 tests, ~9s
```


## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (the Mac's test bot `@artania_gamebot` included — its own token and `roi_test`), and **ask before
committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
