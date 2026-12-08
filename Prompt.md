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

**In flight now: the WIPE and the MOVE to `@artania_gamebot` on Mon 14.12 at 20:00 Kyiv** — one deploy, done by the owner
on the day; the old bot then becomes the owner's test bot (`ROI_MOVED_TO` points its old players on). It carries the Christmas
event «Зимові знамення» (`28603e4`; part 1 opens Fri 18.12 12:00), **zlatnyks for Telegram Stars** (`80b257e`; they ship WITH the
move, on the new bot; terms v2) and **the invite-a-friend programme** (`4d8dc47`; `opensAt` = 14.12 20:00). **Everything for it
is built** — `WipeForTheMove` on the branch `wipe-2026-12-14`, the rest on `main` and committed. **Left: the ONE big test-bot walk, the branch brought up to `main`, and the day itself** (W). The newest LIVE work is still winter on the walk and the
winter art (the 2026-12-02 00:26 restart); what each restart carried is its `## Deploy —` entry in `.memory/sessions.md`.

Standing context: the zlatnyk («златник» 🟡) is credited by hand in DBeaver and spent in the
palace's Chancellery («🟡 Канцелярія», code `treasury`); class sets are parked
(`.memory/class-sets-concept.md`); the armour's enchant ladder shipped WITHOUT the bestiary re-solve,
which holds only at its price — a cheaper enchant or anything stronger still needs the re-solve
(auto-memory `project-post-rebalance-package`).

### Where things stand right now (git as read 2026-12-08; the Pi as last read 2026-12-06 — tables only)

| | |
|---|---|
| HEAD | `main`, committed and **NOT pushed** on top of `af37fd4`, the newest first: **the eight known defects `6e5ad93`** (12-08) and its records; before them the Christmas event `28603e4`, the stars `80b257e`, the referral programme `4d8dc47`, the docs trim `b1588ae`, the double-tap stamps and the photo fallback `4e700dd`, «Перше враження» `5d2fae3`, «Баланс» `49cb899`, the test-walk changes `a8ac404`, the name rules `714cb02`, the old chat buttons `a0dc205`, the nickname index `38fdea0`, the move's parts `4485a5a` and `4e5312e`, each with its records commit; the docs sync `263e7a4`; the event's pictures `e25e785` and the player's guide `79fe411`, each with its records commit, the last. **Branch `wipe-2026-12-14`**: `b709cd6` (`WipeForTheMove`) on top of `a296f21` — behind `main`, NEVER merged before the deploy. Read HEAD off the machine; every hash is the **Commit index** in `.memory/sessions.md` |
| pushed | `origin/main` is **`af37fd4`** (pushed by the owner 2026-12-02). Push is the owner's |
| running on the Pi | **`af37fd4`**, a debug build on the Pi, online since the **2026-12-02 00:26:05** restart. Content schema **v34**, content hash **`0f30ca2b`**, COMBINED `f4fc76d631332848`; 95 migrations. Its 26 tables read 12-06: none outside the wipe's two lists. **Read it off the machine before acting on this line** (auto-memory `feedback-ask-the-machine-not-the-record`) |
| the tree | content schema **v35**; **778 tests**, `validate --strict` clean; the Pi runs v34 and the handshake refuses a mismatch, so content and binary ship together, a build on the Pi included |
| access | **The door is OPEN** on the Pi — `ROI_OPEN_ACCESS=1` in its `.env`. On the Mac it is shut (no such line) |
| the test bot | `@artania_gamebot` on the Mac with `roi_test`, **STOPPED** (the owner, 12-06); `AddDeerFirstWalk` and `AddNicknameKey` already ran on `roi_test`. After 14.12 the tokens swap (`CLAUDE.md` → Running the bot) |
| waiting for the 14.12 deploy | Everything on `main` past `af37fd4` plus the wipe branch. **Never `git pull` + a bare `pm2 restart ROI`**: v35 content stops the v34 binary at boot. The deploy is the branch brought up to `main`, a Pi build, the digest, the NEW token in the Pi's `.env`, the restart — **eight migrations** (`CreateEventCubs`, `AddCubToExplorationState`, `CreateEventHolidayTables`, `CreateStarPayments`, `AddStarsTermsVersion`, `CreateReferrals`, `AddDeerFirstWalk`, `AddNicknameKey`) **and the wipe**, all rehearsed 12-06 on a scratch Postgres. **Never walked in Telegram:** winter on the walk and the winter art — read the log for `error`, `[SCREEN]`, `[PHOTO]` after the first evening |

### Where the last sessions stopped

**12-08, evening — what the owner had put off, and the eight known defects** (`6e5ad93` + records; `.memory/sessions.md` → the 12-08 entry): three months of
prompts re-read, seven put-off things the list had missed recorded (`TODO.md` → Open → "Re-read 2026-12-08"); then, on «Давай почнемо з
розділу 3», the defects built after a quiz — the arena's callback loop, a burn's kill leaves the mage on 1 HP, two newcomers' jobs from level 3,
«❌ Скасувати» and one open question, `/menu` in the per-user chain, the trade invite closed on every ending, the enchant list's wear. Reviewed
by an independent reader, its four findings fixed. No migration. Never walked in Telegram. **Waiting on the owner:** section 4 of
that day's list (decrees #1–2 as one, the guild's founding level, the duel decree, zlatnyks to the testers, a daily backup, a weekly task) — proposed, not answered.

**12-06, night, later — the player's guide and `/settings`** (`79fe411` + records; `content/spec/spec-help.md`): `/help` and «📖 Довідник» in
Settings, twelve sections and 42 topics in one message, every number from the live content; telegra.ph dropped by the owner. `/settings`
works on every screen; three lines on «ти» fixed. Waiting on the owner: the chat's link, the line on obscene names, a look at the
copy. Never walked in Telegram (its block is on top of `TODO.md` → Walk list).


Everything earlier: the Commit index and the dated entries in `.memory/sessions.md`.

### Next action

**W — The wipe and the MOVE to `@artania_gamebot`, Mon 14.12 at 20:00 Kyiv** (decided 12-06; each step on the owner's word):
1. **Built and rehearsed (NOT live):** everything — the triage's required tier is `TODO.md` → Open → "Triage for the wipe"
   (its "what is LEFT" list). «Новачки» answered (all left as is); the guide (`/help`) is built, its chat link and the name prompts' warning line are the owner's, later;
   the event's English copy (136 lines) is optional, the owner's.
2. **The ONE big test-bot walk once the owner says so** (12-06): every unticked block of `TODO.md` → Walk list — the stars
   with a 1 🟡 · 5 ⭐ pack in a working copy (a real payment, `/refund`, `/reconcile`), the event with its times moved to "now" in a
   working copy, the referrals with two accounts, the old buttons, the names and the nickname index; **every walk payment refunded
   before the swap**. ASK before starting the bot; rebuild first (it ran an older build).
3. **Before 14.12: bring `wipe-2026-12-14` up to `main`** (rebase or merge; re-run build and tests on it).
4. **14.12, 20:00 — the deploy, done BY THE OWNER** ("Deploying to the Pi" below; the traps: `.memory/live-ops.md` → "The move
   to `@artania_gamebot`"), in this order: `/news` on the old bot; on the Pi the branch pulled, a detached build and the digest
   while the old bot still runs; at 20:00 `pm2 stop ROI`; **a FULL `pg_dump -Fc` of `ArtaniaDB`**, checked with `pg_restore -l` and
   copied to the Mac's `~/RestOfIryna-backups/` (the wipe has no undo); a FRESH token for `@artania_gamebot` (Revoke in @BotFather — the one in use was typed into a chat) pasted by the owner into the Pi's `.env`; `pm2 start ROI` (eight
   migrations + the wipe). Then on the Mac: wipe `roi_test`, the old token, `ROI_MOVED_TO=artania_gamebot`. **Never a
   hand truncate in DBeaver.**
5. **After the deploy:** verify the TABLES (`users` empty, the carry-over sums the log named, `users_nickname_key_unique`,
   `CreateReferrals`); a week later, read who stands on decree #15.
6. **The Christmas event** — 00 below; part 1 opens 18.12 12:00; the finale's thresholds before 6.01.

**00 — The Christmas event** (`28603e4`, NOT pushed; ships with the 14.12 deploy, which covers part 1 (18.12 12:00) and part 2
(24.12 17:00)):
1. **Walked as part of the ONE big walk** — the event's times moved to "now" in a working copy of `events.json` only, never
   committed; two accounts for the carols. `TODO.md` → Walk list, the 2026-12-03 and 12-06 blocks.
2. **The owner's eight pictures are ALL IN (12-06)** — the cub's four stages and four scenes (`cub_find`, `deer`, `deer_bow`,
   `farewell_deer`, the last only when the deer takes the wolf): `content/spec/event-christmas-2026.md` §10; never walked in Telegram. The cub's first stage is LITTLE, not blind (the owner, 12-06 — six cub lines re-worded).
3. **Before 6.01:** the finale's 🌟 thresholds and a prize mechanism (the owner's numbers — never propose them); the English copy if
   the owner wants it reviewed. Done 12-06: the name «Зимові знамення», the owner's look at the changed uk copy (kept), the migrations' rehearsal.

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
`f4fc76d631332848`). **The tree's since 2026-12-08 (two jobs from level 3, schema v35):** `records 09977a9c3611a7f2`, `quests e56ef3bd822d7027`,
`tuning d236733cefee79e3`, `spawns` and `king` as on the Pi, content hash `6999ecde`, COMBINED `e3fece30ec8a379c`;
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
swift test                                   # 778 tests, ~11s
```


## Rules

`CLAUDE.md` is the full set and is loaded every session. The three that cost the most when
forgotten: **never push** (user-side only), **never start / restart / stop the bot without
asking** (the Mac's test bot included — `@artania_gamebot` with `roi_test` until 14.12, the old bot's token after the swap), and
**ask before committing**. Content edits must pass `roi-content validate --strict`; balance-table edits
must also re-run `roi-content simulate --strict`.
