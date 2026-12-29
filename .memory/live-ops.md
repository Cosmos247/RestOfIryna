# Live operations — the public test (since 2026-10-07)

The game went public on 2026-10-07 18:34: the owner posts `https://t.me/ROfIr_bot` and relays
players' questions into the session. This file is what a session needs to answer them and to
read the live game. Rules live in `CLAUDE.md`; the stories in `sessions.md`.

**Figures as of 2026-10-08 21:59:** 13 accounts in through the open door, 2 of them stopped in
registration; 2,469 forest fights since the door opened; 13 deaths among the newcomers; the best
newcomer at level 6; 6 newcomers at estate T2+; 3 accounts at 0 Vigor.

## The door

- `ROI_OPEN_ACCESS=1` is line 20 of the Pi's `.env`; boot logs
  `[ACCESS] OPEN DOOR — every account that writes is added to allowed_users`. Each newcomer logs
  `[ACCESS] admitted <id> (@user) through the open door` and sends the owner (`mitya`) one silent
  line. To close: remove the line and `pm2 restart ROI` — everyone already in keeps their
  `allowed_users` row (source `open`). `/link` works either way.
- Count: `SELECT count(*) FROM allowed_users WHERE source = 'open'`.
- Snapshots read off the Pi (moved from `Prompt.md` 2026-12-05): `allowed_users` at 2026-10-11 02:57 —
  open 14 · invite 6 · seed 4 · manual 1 (one new open-door account since 10-09 01:47); `fight_log` read 2026-10-22 —
  15,605 forest fights since the door opened, 72% of them at km 1–10.

## Crediting zlatnyks (the owner, by hand — live since the 2026-10-11 13:21 restart)

**Since the move (2026-12-15) the database is on the Hetzner server, 127.0.0.1 only** — DBeaver needs an SSH tunnel to it (not set
up yet). What Claude ran instead, on the owner's word each time: one SQL statement through `ssh artania@95.217.16.79`, the password
read from the server's `.env` inside the ssh command (`set -a; . ./.env; set +a; PGPASSWORD="$DB_PASSWORD" psql -h 127.0.0.1 -U
"$DB_USER" -d ArtaniaDB -f -`, the SQL on stdin), never printed. **A credit with a reason** (the old game's balance, a tester's
reward) raises `zlatnyks` AND `zlatnyks_announced` by the same amount in one transaction, guarded by the balance read just before
(`… WHERE telegram_id = … AND zlatnyks = <read> AND zlatnyks_announced = <read>`), so the watchman's generic notice does not go;
then the bot itself sends the owner's text — `curl …/bot$TELEGRAM_BOT_TOKEN/sendMessage --data-urlencode chat_id=… --data-urlencode
text=…` from the server, the token never printed. A player who never opened the bot cannot be written to first: his amount goes into
`zlatnyk_carryover` and arrives at the end of his registration with the generic notice. What was paid that way:
auto-memory `project-tester-rewards-2026-12`.

The owner works in **DBeaver** (not Postico). After a migration DBeaver's grid can call the new columns «read-only:
No corresponding table column» (10-11, after the 13:21 restart) — most likely its navigator still
holds the table as an earlier session read it. A refresh and a reconnect did not clear it that day;
quit DBeaver (Cmd+Q) and reopen, or use the SQL editor below, which does not need the grid.
1. Open the `users` table and its Data tab, and filter to the player: `nickname = 'Володимир'`.
   Nicknames are not unique, so confirm `telegram_id`.
2. Double-click the `zlatnyks` cell and type the NEW TOTAL, not the amount added. Then Save
   (Ctrl+S), and Commit too if the connection is in manual-commit mode.
3. The profile shows «🟡 N златників» on its next draw. Within a sweep (60 s) the bot writes the
   player «🟡 Вам нараховано 100 златників. Тепер у вас 110.».

What the database and the bot do with an edit:
- A typed minus is refused by the column's CHECK.
- Lowering the number is silent: the marker resyncs, nothing is announced.
- An account still in registration is told once it is through.
- **Never edit `zlatnyks_announced`.** It is the bot's marker of what the player has been told:
  raising it swallows a notice, lowering it repeats one.
- Now that the Chancellery spends them (live 10-11 13:21), ADD rather than overwrite, in the SQL editor:
  `UPDATE users SET zlatnyks = zlatnyks + 100 WHERE telegram_id = …;`. A total typed into the grid
  would undo a spend made while the grid was open.
- **Purchases** are in `zlatnyk_purchases`: who (`telegram_id`, `nickname` as it was), what (`item_id`), the
  price, what it did (`detail`, e.g. `archer → warrior`), the balance left and when. It answers «я
  заплатив, а нічого не отримав». A class change cannot be undone by hand. Credit the zlatnyks back and
  the player changes back in the Chancellery («🟡 Канцелярія»).

## One player: change the gender, or wipe the character (verified 2026-10-12)

The game has no button for either. **Gender** is `users.gender`, `m` or `f` in lowercase Latin;
anything else, NULL included, reads as male. Edit the cell in DBeaver's grid (filter by nickname,
confirm `telegram_id`, Save, Commit in manual mode).
- It shows once the player's cached session expires: `SessionCache` keeps a `User` for 300 s after
  the last `saveAndCache`. A restart shows it at once.
- Taps in between cannot undo it. Fluent writes only the fields a tap changed, and only
  registration and the dev reset set `gender`.
- It changes the uk feminitives and nothing else; the class+gender art is shown once, at registration.

**A wipe deletes the `users` row.** All 17 foreign keys to `users` are `ON DELETE CASCADE` (read
off the Pi on 10-12, no triggers), so everything else goes with the row:
- the bag, warehouse, plots, expedition and travel rows;
- job and decree progress, recipes, techniques, notes;
- market lots, the arena profile, `fight_log`, `zlatnyk_purchases` and guild invites.

Two tables stay. `allowed_users` keeps the player's way in, and `tavern_game_messages` holds a raw
`telegram_id` the 24 h sweeper still uses. The player's next message creates a fresh row at
registration step 0 (`User._session`), and the nickname is free again.
- **A guild leader takes the guild with them.** `guilds.leader_id` cascades, so the guild, its
  vault and its invites go, and the members are left with a `guild_role` and a NULL `guild_id`. The
  statement below deletes nothing (0 rows) for a leader whose guild has anyone else in it. The game
  has no leadership transfer (`GuildService.leave` → `leaderMustDisband`). On 10-12 the one guild
  had members.
- The zlatnyk balance and the purchase log go with the row. Note the balance first and credit the
  new character (above).
- **Run it with the bot stopped** (`pm2 stop ROI` → the SQL → `pm2 start ROI`). The session cache
  keeps an active player's `User` alive: its saves update 0 rows and its inserts fail the keys.
  `EphemeralChatState` also keeps any open quantity question, and the NEW character's first typed
  number would answer it, a trader's buy included.

```sql
SELECT nickname, telegram_id, level, silver, zlatnyks, guild_role,
       (SELECT count(*) FROM users m WHERE m.guild_id = u.guild_id AND m.id <> u.id) AS guild_mates
FROM users u WHERE nickname = 'Нік';            -- an apostrophe in a nick is doubled: 'Сем''юель'

DELETE FROM users u
WHERE u.telegram_id = 123456789
  AND NOT EXISTS (SELECT 1 FROM guilds g WHERE g.leader_id = u.id
                  AND EXISTS (SELECT 1 FROM users m WHERE m.guild_id = g.id AND m.id <> u.id))
RETURNING u.nickname, u.level;
```

Rehearsed on a scratch Postgres with the migrated schema, whose foreign keys match the Pi's (the
seeding script was not kept). One player sat in each case:
- a member: deleted, along with its 16 keyed rows;
- a solo leader: deleted, its guild and vault with it;
- a leader with a guild-mate: refused;
- an unknown id: nothing deleted.

A bystander kept all 16 of its rows.

## Telling every player something — `/news` (built 2026-11-04, live since the 2026-11-05 13:28 restart)

No restart, any moment. In the bot, from a developer account (`developerUsers`):
1. `/news` → «📣 Надішліть повідомлення для гравців — текст або фото з підписом. Його отримають N гравців.»
2. Send the message itself — formatting, links, emoji, or a photo with a caption. The bot shows a copy of it exactly as
   players will get it and asks «Вище — так його побачать гравці. Надіслати N гравцям?» [✅ Надіслати] [❌ Скасувати].
3. ✅ → «📣 Надсилаю…», then «📣 Надіслано 33 з 44. Не доставлено 11: ці гравці заблокували бота або видалили чат.»

Who gets it: every account past registration that the gate still lets in, the sender excepted. It arrives as the bot's
own message (a copy, not «forwarded»), and nothing about the player's screen or keyboard changes. A command typed
while the draft waits is not taken as the news; a `/news` left half an hour without its message lapses, while a
question already shown waits for ✅ or ❌ until a restart; ✅ sends once (a second tap answers «Ця чернетка вже
неактуальна»). **One message is one news**: of an album only the first photo is taken — send one photo with a caption.
Do not delete your message before ✅: the copies are made from it (nobody reached → «Не доставлено жодному…»).
The log line is `[NEWS] <developer> sent message <id>: S of N delivered, F not`.
Try it on the test bot first (`roi_test` has its own players).

## Zlatnyks for Telegram Stars — refunds and missed payments (built 2026-12-04, `80b257e`, LIVE since the 2026-12-15 move)

From a developer account, no restart (`content/spec/spec-stars.md`):
- **Every purchase** reaches the developers as a silent «⭐ Покупка: <нік> (<telegram id>) — 🟡 100 за ⭐ 500 · `<номер>`». The
  number is what `/refund` takes; the player sees his own list under `/paysupport`.
- **`/refund <номер>`** returns the stars and takes the zlatnyks back, in one transaction — only while the purchase's zlatnyks are
  all still on the balance (or in the carry-over after a wipe). «Не повернуто: на балансі 🟡 40, а покупка дала 🟡 100» means they
  are spent. **«Telegram не підтвердив повернення…»** means nothing changed in the game; if the stars did reach the player (a lost
  answer), run `/refund` again — Telegram answers `CHARGE_ALREADY_REFUNDED` and the bot then takes the zlatnyks.
- **«⚠️ Telegram повідомив про повернення, якого немає в журналі…»** is a refund the ledger lacks (a chargeback, or a refund whose
  commit failed): nothing was taken; `/refund` with that number settles it if the zlatnyks are still there.
- **«⚠️ Оплату отримано, але златники НЕ нараховано…»**, or a player who paid and got nothing: run **`/reconcile`** (it also runs by
  itself a minute after every boot). It credits every invoice payment Telegram holds that the ledger lacks. **Never credit a missed
  payment by hand in DBeaver** — it would stand outside the ledger: no `/refund`, no `/paysupport`, and a second credit if Telegram
  ever redelivered the update.
- The log prefix is `[STARS]`. The ledger is `star_payments` (keyed by `telegram_id`, never wiped); the carry-over is
  `zlatnyk_carryover`.

## The invite-a-friend programme — opening it (built 2026-12-05, `4d8dc47`, LIVE since the 2026-12-15 move)

- It opens at `content/data/referrals.json` → `opensAt` (ISO 8601 with its offset). **Set it to the wipe's exact moment** and
  `/reload`: an account that first writes to the bot before `opensAt` is never counted, and one invited before the wipe would lose
  its invitation with the wiped game. **Set 2026-12-06 to 14.12 20:00** (the move; `4485a5a`). The move came 15.12 19:58 on a FRESH database
  that kept no `allowed_users`, so every old player counted as new there (accepted by the owner). Day one: 11 referrals, Teren five of them.
- The link shows only while invitations can count — `opensAt` passed AND `ROI_OPEN_ACCESS` on; with the door shut a friend's link is
  refused at the gate like any stranger.
- The log prefix is `[REFERRAL]`; the tables are `referral_codes` (never wiped), `referrals`, `referral_rewards` (one row per side
  per milestone; `claimed_at` set by «🎁 Забрати»).

## The move to `@artania_gamebot` and the wipe — done 2026-12-15 19:58, on a Hetzner server

**What happened** (the plan below was for the Pi on 14.12; the owner moved the date and the host — auto-memory
`project-hetzner-server`): production went to a Hetzner Cloud server on a **FRESH** `ArtaniaDB` — no dump of the Pi was restored
(the owner's pick at the last hour). The first boot ran all 104 migrations; `WipeForTheMove` found nothing to wipe. The Pi's bot
stopped 20:00:49 (`pm2 stop ROI && pm2 save`, its other pm2 apps already saved as stopped), its `ArtaniaDB` untouched — **the old
game, dumped 2026-12-16 20:03** to `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (2026-12-16 20:03, `pg_dump -Fc`, 2.1 MB, 26 tables with data, sha256 `d77d16c9…`; the same file on the Pi) — and never boot a build of `main` against it
(`WipeForTheMove` would wipe it). The same token (no Revoke). Consequences: every old player starts as new (the referral rule
included); the three hand-credited balances (Inokentiy 100, Надійка 60, Володимир 40) were carried by hand on 12-16.

**Day one (2026-12-16 16:35, read-only):** 56 accounts, 42 registered; levels 1–6; 2,698 forest fights (2,173 wins, 501 flees, 24
deaths); 11 referrals. Where they stall, and the SQL that showed it (a per-player card: `users` joined to `king_progress`,
`fight_log` counts and last outcome, quests, plots, bag and warehouse units, `exploration_state`/`travel_state`, and the latest
`updated_at`/`created_at` of them all as «last active» — `users` has no `updated_at`):
- **decree #8 «Ліс годує»** (15 🪵 + 15 🪨 + 5 🟫 on the WAREHOUSE) holds 9 players of level 4–6, most short of pebbles, with 2–17
  silver to buy them — the materials went into the estate's T2;
- **decrees #1–2 done but never reported** at the palace — 7 players (reach-km is a state read of `deepest_km`);
- **0 Vigor** for 14 of 42, 12 of them playing on; four friends (Soloway, Vega, Ursa, Mavka) fled ~370 fights, most in one round from
  the viper at km 1–5 — walking for the finds, skipping fights;
- **registration**: 3 stood at the estate-name step for hours (Gimmi since 08:13);
- deaths mostly to the 🦅 eagle at km 3–6; two level-1 newcomers walked to km 14 and died to the moose on their first walk.
The options offered (none built): `TODO.md` → Open → "After the move".

**The old plan's traps, still true for the next wipe:**
One deploy carries everything past `af37fd4` plus the wipe; the steps and their reasons are `TODO.md` → Open → the triage's
"Before and on 14.12" block, and `Prompt.md` → Next action W. What goes wrong if a step is skipped:
- **No backup before the restart** loses the old game for good: `WipeForTheMove.revert` is a no-op. With the bot stopped
  (`pm2 stop ROI`): `mkdir -p ~/RestOfIryna-backups && sudo -u postgres pg_dump -p 5433 -Fc ArtaniaDB >
  ~/RestOfIryna-backups/ArtaniaDB-2026-12-14-pre-wipe.dump`, then `pg_restore -l` on it (it must list `users`, `inventory`,
  `fight_log`), then `scp` it to the Mac's `~/RestOfIryna-backups/`. The owner's step — Claude's `pg_dump` of the Pi was refused
  as a production read.
- **The token left as it is**: the one in use was typed into a chat on 10-31 (the Mac's prompt history), and whoever holds it can write to the
  players and refund their stars. Revoke in @BotFather on the day, the new one pasted by the owner into the Pi's `.env`, never into a chat; the bot,
  its chats and its star history stay (2026-12-08). Not before the big walk — the Mac's test bot uses the same token until the swap.
- **The bot's name left as it is**: set up on 10-31 as «Артанія (тест)» — its name, picture and description are @BotFather's, not the code's.
- **A test payment not refunded** before the swap is CREDITED to production: the bot's star history goes with its token, and
  the Pi's reconcile (a minute after boot) credits every unrefunded payment missing from `star_payments`.
- **The wipe branch not brought up to `main`** ships a build without the latest commits (`wipe-2026-12-14` is cut from
  `a296f21`).
- **`roi_test` not wiped before the OLD token first boots on the Mac**: its `tavern_game_messages` and road-card ids are the
  other bot's, and the sweeper deletes same-numbered messages in the old chats. Then `ROI_MOVED_TO=artania_gamebot` in the
  Mac's `.env` (it keeps the door shut even with `ROI_OPEN_ACCESS`).
- **`opensAt`** is 14.12 20:00 — the restart at that moment or later; an account that writes earlier is never counted.
- The Pi's tables were read 12-06: none outside the wipe's two lists, so the wipe will not refuse on a stray table (read again
  only if a table is added by hand). After the boot: the log's `WipeForTheMove: removed …; carried N zlatnyk(s) of M player(s)`,
  then the TABLES — `users` empty, `zlatnyk_carryover` holding those sums, `users_nickname_key_unique` present.

## Day four of the new game — the leaders' pace (2026-12-19 ~12:30, read-only, on the owner's word)

The owner: «гравець 11 рівня на 4 день гри — дуже швидко». The top five (Teren L11 archer, RensomUA L10, Nerif / DIABLO /
💅Sh1bob1💅 L9; Teren and RensomUA are the old game's testers) — level distribution of 89 registered: one each at 11 and 10,
3 at 9, 4 at 8, 6 at 7, 12 at 6, 9 at 5, 11 at 4, 5 at 3, 7 at 2, 30 at 1.
- **89–97% of their XP is forest kills** (fight_log wins × `xpReward`); quests, decrees, passive runs and the tarot the rest.
- **They farm shallow**: 27–65 XP a kill on average (viper, eagle, boar, fox); km 12+ gave Teren 35% of his XP, the others 0–13%.
- **The pace is hours played**: 805–1,200 wins in four days, 300–500 a game day, a fight every ~5 s inside a walk; every one
  has 6–11 h gaps (sleep) — no sign of a script. Teren's forest XP a day: 3.3k, 17.5k, 19.4k, 28.5k.
- **Vigor does not bind them**: a round costs 1–2 Vigor; **39% of all 16,662 fights on the server were fought at 0 Vigor**
  (DIABLO 40–68% a day). Rest at the estate is `regenPerMinute` 0.1 = a full bar in 10 min, so hunger's 5% HP a step is
  only time — the loop recorded on 10-08 ("Day two"), still not acted on. Teren's loop: 18 wins km 2 → 21 → 1 in 3.5 min,
  HP 188 → 60, ≈1,800 XP, then 7–10 min at home.
- **They do not buy food** — the warehouses hold foraged berries, nuts, raw meat.
- **Cards and tinctures (read the same day).** Nothing logs a draw or a drink: the state holds only the current card
  (`active_fortune_card_id`, `fortune_stage`), the last Міцна's end (`vigor_thrift_until`) and stocks. The history is read off
  `fight_log`: a win whose `vigor_spent / rounds` is 1 ran at half cost (the Chariot, the Hanged Man — indistinguishable — or
  Міцна; a window of ~1 h is Міцна, 3–6 h a card), 2 is full, 0 starving, 3 the Devil (none seen). Half-cost wins: Teren 60%
  (only 16% full; ~6–8 Міцна, two 5-h card windows), Nerif 52%, RensomUA 37% (one 6-h card window; his one Міцна drunk inside
  it, wasted), DIABLO 9% (two Міцна; 58% starving), 💅Sh1bob1💅 0% (never drew a card, no tincture, never starved). A
  mid-walk HP jump of ~50% of max (≥ km 4, ≤ 90 s) is a «heal_medium»: Teren ~12, RensomUA 4, Nerif 3 — a floor. On 12-19
  Teren, Nerif and RensomUA drew at noon, dispelled and drew the second card (Sun, Hierophant, Chariot). XP cards are
  bounded by the XP left after forest kills, master jobs and decree #7: ≤1.3k for Teren (<2%), ≤2.5k Nerif, ≤4.6k RensomUA
  (passive runs inside the same remainder).
**Read again 2026-12-22 and decided** — the levels past 15 cost more (`.memory/rebalance.md` → "The late levels' markup").
Options laid out the same day (none built then): the XP curve ×N from level 12/13 (needs a second segment in
`xpCurve`, code + restart), a slower estate rest (`regenPerMinute`, `/reload`, visible as «відновиться за N хв»), creature XP
(visible; they farm shallow, so cutting the deep beasts does nothing yet). Food prices ruled out by the data.

## The baseline before the 12-22 changes — compare a week after their restart (read 2026-12-22 evening, read-only)

The late levels' markup, the 15-min rest, the King's ration, the techniques at 3 / 2 / 3, the chance to spare Vigor, worn ground and the hunger
hint go out in one restart. They can still be told apart, because each reaches its own group:

| change | who feels it | read it by |
|---|---|---|
| the ration | estate tiers 1–2 | `fight_log.estate_level` ≤ 2 against 3 |
| the rest | everyone at home | the break between two walks (median ~10 min) |
| the techniques | level 10 and up | `special_atk_uses` a fight (0.28 at L10–12, 0.47 at L13–15) |
| the chance | whoever has a card or Міцна | 18 of 61 players had half-price fights in 72 h |
| the hint | at 0 Vigor with food | players at 0 holding a pool of food: 25 of 29 |
| the markup | level 16 and up | days a level, from 16 → 17 on |

**Fights at 0 Vigor (72 h):** tier 1 37%, tier 2 23%, tier 3 22%, tier 4 6%. By level, all time: 37 / 39 / 47 / 43 / 36 / 32 / 34 / 16% at L2 … L9.
**XP an active hour** (a walk and its break, breaks up to 30 min): L1–3 250, L4–6 592, L7–9 1,220, L10–12 4,311, L13–15 7,550. Walks begun hungry:
42 / 52 / 47 / 10 / 2%.
**Days from registration to the first fight at a level, median (players):** L4 0.65 (64), L5 1.24 (60), L7 2.89 (37), L10 3.78 (11), L13 5.72 (5),
L15 6.98 (1). **Wins to pass:** L1–3 30, L4–6 221, L7–9 643.
**Players:** 127 registered; of 106 older than two days 47 had been idle for 48 h, 33 of them at level 1. The top level 15.

How to repeat it: `fight_log` of 72 h by player and time; a walk ends where the next fight is ≥ 60 s later with the depth back or the HP up by
10%; XP from `enemies.json` × wins; the medians from the first `fight_log` row at each `player_level` less `users.created_at`. **After the restart
`vigor_spent` = 0 is no clean sign of hunger** on a card or Міцна: read it off fights of 3 rounds and more.

## Is the bot alive?

**Since the move: the Hetzner server** (`ssh artania@95.217.16.79`; pm2 `ROI`, logs `~/.pm2/logs/ROI-out.log` / `ROI-error.log`). The
same checks hold — `getWebhookInfo`'s `pending_update_count` (curl from the server with the token read inside the command) and
`ss -tnp | grep RestOfIryna` for its `:443` sockets. At every boot the restart notice draws one `400 chat not found` per roster
account that never opened the bot and one `403 bot was blocked by the user` per player who blocked it (19 at the 2026-12-16 19:25
restart) — not faults. No `[WATCHDOG]` line on the server so far. The Pi notes below are the old host's.

**Where newcomers stop (since the registration-funnel build, 2026-12-16, once deployed):** `grep "\[REG\]" ~/.pm2/logs/ROI-out.log` —
`[REG] <id> step a → b` on every move, `[REG] <id> name refused (<key>): «…»` / `estate refused (…)` on every refusal, `[REG] <id>
reminded at step N` once per account. The table: `users.registration_step`, `registration_step_at` (when the step began),
`registration_nudged_at`. The 12-16 read without them: auto-memory `project-registration-funnel`.

- **The freeze signature:** `getWebhookInfo` → `pending_update_count` rising AND
  `ss -tnp | grep RestOfIryna` showing no `:443` socket, while pm2 says `online`. That is a stuck
  poll loop, not the network. Read the token from the Pi's `.env` inside the ssh command; never
  print it.
- `PollWatchdog` ends such a process after 120 s; each time leaves
  `[WATCHDOG] no getUpdates has completed for Ns` in `~/.pm2/logs/ROI-out.log`. One freeze so far
  (2026-10-08 11:47:53, before the SDK limiter was turned off). **A new one is a freeze the
  limiter fix did not cover — read the minutes before it.** First rule out a boot: 11-17, 11-18
  and 11-21 left three more («11975s», «13392s», «5360s»), each seconds after `Starting Hummingbird`
  — the Pi had booted on `fake-hwclock`'s stale time and NTP stepped `Date()` hours forward.
  `last -x reboot` shows the boots (all at «:17»). Measured on `ContinuousClock` since the 11-22
  commit, so once that is live a line is a freeze again.
- `gdb` thread stacks are useless for this (a suspended Swift task holds no thread); the
  2026-10-08 dump showed only idle NIO and dispatch threads.
- `StreamClosed` errors (125 by 2026-10-08) are HTTP/2-era redraw failures; harmless. The one
  stack trace in `ROI-error.log` is an old boot-time DNS failure (`api.telegram.org` did not
  resolve), which is fatal at top level; pm2 brings the bot back.
- Restarts on 2026-10-08: 10:33:56 and 10:36:18 (asked), 11:44:04 (a freeze, the same build — the
  owner had approved freeze restarts with the watchdog), 11:45:37 (`ee7437e`), 11:47:58 (the
  watchdog), 11:55:36 (`94620a4`). pm2's count reads 8.
- Restart on 2026-10-09: 01:30:47 (`de0e062`, the deploy of the 10-08/09 changes, asked). pm2's
  count reads 9. Three minutes later: no `[WATCHDOG]`, `Code: 400` at 913, three sockets to Telegram.
- Restart on 2026-10-11: 13:21:10 (`98580ce`, the deploy of the 10-10/11 changes, asked; four
  migrations). pm2's count reads 10. At 13:24: no new `[WATCHDOG]`, `Code: 400` at 913.
- Restart on 2026-10-13: 18:54:16 (`dda286f`, the deploy of the 10-11/12 changes, asked; no
  migration). pm2's count reads 11. At 18:57: no new `[WATCHDOG]`, `Code: 400` at 913; the boot's
  first sweep drew three `403 bot was blocked by the user` (players who blocked the bot — 13 in the
  whole log), not a fault.
- 2026-10-15 01:42:26: the Pi rebooted (the host up at 01:43) and pm2 resurrected the same build —
  not a deploy; pm2's count reads 0 since. At 10-17 15:45: still the one `[WATCHDOG]`, but `Code: 400`
  at **922** — nine new, all `can't parse entities: Unsupported start tag "🌷rilenx🌷"` (10-13 20:31,
  when a no-username account came through the open door, and 10-15 13:30): a message carrying a
  Telegram name in angle brackets, not HTML-escaped: the registration welcome, whose throw also
  skipped the language picker (the player is on step 0). Fixed 10-17, deployed 10-17 17:40 — the
  counter should stop at 922.
- Restart on 2026-10-17: 17:40:14 (`83176b8`, the deploy of the 10-13/17 changes, asked; no
  migration). pm2's count reads 1 (reset by the 10-15 reboot). The restart notice drew seven `403 bot
  was blocked by the user`. Checked past the watchdog's window: see the deploy entry.
- Restart on 2026-10-23: 22:46:07 (`7ac11f0`, the deploy of the twelve 10-20/23 changes, asked; one
  migration, `AddExplorationHaul`, verified on the table). pm2's count reads 2. The restart notice drew
  eight `403 bot was blocked by the user`. At 22:48:45, past the watchdog's window: still one
  `[WATCHDOG]`, `Code: 400` at 922.
- The restarts of 10-24 (a host reboot), 10-31, 11-01 09:56 and 11-01 17:21 are in `.memory/sessions.md`'s
  `## Deploy —` entries and the 10-26 Pi read.
- 2026-11-04 ~17:57: the Pi rebooted itself (not a deploy; found 11-05). DNS was not up at boot, the first
  start died on `getMe` with a core dump (`~/RestOfIryna/core`), pm2 brought the same build up; polling
  from 17:57:41. Last line before it 12:00:56 — when the bot went quiet is not known.
- Restart on 2026-11-05: 13:28:03 (`46437bf`, the deploy of everything since 11-01 — the hazel, schema v30,
  `PlantHazel` verified on the table; asked). pm2's count reads 2. The restart notice drew twelve `403 bot
  was blocked by the user`.

## What are the players doing — the activity snapshot

How to run it **since the move**: the SQL in a scratchpad file, fed on stdin to `psql` through `ssh artania@95.217.16.79` with the
password read from the server's `.env` inside the command ("Crediting zlatnyks" above). **The old game on the Pi**: `scp` it to `/tmp`
on the Pi, then `sudo -n -u postgres psql -p 5433 -d ArtaniaDB -f - < /tmp/file.sql` (the postgres user cannot read
`/home/rpi5`, so feed it on stdin; a read of the Pi needs the owner's explicit word — the classifier refuses it otherwise). Read-only; the bot log itself records almost nothing a
player does — only `[ACCESS]`, `[ROUTE]`, `[SCREEN]` and errors.

The questions that paid off on the first evening:
- newcomers: `users WHERE created_at >= timestamptz '2026-10-07 18:34+03'` with nickname, class,
  `registration_step`, `router_name`, `location`, level, HP, Vigor, silver, `estate_level`,
  `deepest_km`, `king_progress.decree_index`, and per-user `fight_log` counts and deaths;
- who is out now: `exploration_state` (mode, `steps_deep`, `combat_enemy_id`, `updated_at`) and
  `travel_state`;
- deaths: `fight_log WHERE outcome = 'death'` with depth, enemy and `hp_start`;
- the starving: `users WHERE hunger = 0`, with their food in `inventory` AND `warehouse`.

**Reading traps, each of which cost a wrong first answer:**
- The session time zone is Europe/Kyiv: `date_trunc('day', now())` is Kyiv midnight. Use
  `timestamptz '2026-10-08 18:00+03'` literals.
- `users.max_hp` is the BASE maximum: the screen's maximum is `max_hp + gear_hp_bonus`, so
  "305/216" is not a bug.
- `users.hunger` is the Vigor column.
- `users.last_hp_tick_at` is NOT "last seen": the watchman writes it every minute for a damaged
  player at the estate. Use `fight_log.created_at` or the `[ROUTE]` lines for activity.
- `fight_log.vigor_spent = 0` means the fight was fought starving — until savings became a chance (`spec-vigor-chance.md`, 2026-12-23 11:34): a
  short fight on a card or Міцна can be spared whole, so read hunger off fights of 3 rounds and more. Once the 12-23 changes are live a Міцна is 25% for 30
  minutes, so its window no longer shows as half-price fights lasting an hour ("Day four" read them that way). Passive autobattles, training
  and the registration dog write no row; `fight_log` exists since 2026-09-28.
- `vigor_spent / rounds` = 1 is a card or Міцна only from estate tier 3 up: on tiers 1–2 it is the King's ration
  (`spec-ration.md`, since 2026-12-23 11:34) — filter on `fight_log.estate_level`.
- `registration_step` 5 is the rabid dog, 6 the estate-name prompt (a plain message must answer
  it), 7 is done.
- `exploration_state.returning` is an SQL reserved word — quote it.
- `quest_progress` columns: `npc`, `quest_id`, `day_stamp`, `progress`, `claimed`, `accepted`,
  `ready_notified`.

## Checking a change of XP on live walks (2026-12-25)

Ten minutes after a restart, read-only: `exploration_state` rows created after it (`haul` is JSON — `xp` is what the walk was really paid, `taken` what went into the bag) against the wins in `fight_log` of the same
user since `created_at`: Σ `xpReward` × the rule, rounded per kill, must equal `haul.xp` to the unit. Traps:
- `active_fortune_card_id` outlives the card: read `active_fortune_expires_at` before multiplying by a card's XP (an expired one looked like a missing 35%).
- `home_hauls` is empty for whoever tapped «📦 Викласти на склад»: the tap deletes the row. Look at `warehouse.updated_at` after the last fight instead.
- An empty bag and an empty warehouse may be a death by hunger, which `fight_log` never shows: `death_stashes.created_at` does.
- Carols come in bursts after 12:00; a quiet hour is ordinary (77 minutes on 25.12).
- Drops need hundreds of kills before a chance can be read: 60% against 80% shows from about a hundred moose.

## The first evening, what it showed (2026-10-07 18:34 → 10-08 00:13)

- **Vigor runs out on day one.** 6 of 10 newcomers sat at 0 Vigor by midnight — the measured
  `opening.shallow_is_bankrupt`, live. Four of them held 30–170 Vigor of food in the WAREHOUSE;
  food is eaten only from the bag, and 0 Vigor also refuses the road to the capital where food is
  sold. A starving step costs 5% of max HP, so two died walking out on 3–5 HP.
- **Level 1–3 players walk to km 3–10 and die there** — 5 of 10 newcomers had died at least once
  by 21:19, 7 of 10 by midnight. The eagle (km 3–7) and the fox (km 9–10) kill players who came
  in healthy; the deaths at km 1–2 were players walking out starving on 3–5 HP. The ready advice:
  stay within 2–3 km until level 3, rest at the estate below half HP, never walk out at 0 Vigor.
- One newcomer stopped at the estate-name prompt (step 6) and never returned.
- Two defects surfaced from questions: the hunger tick on the paying step and the silent full-HP
  notice — both fixed on 2026-10-08 (below).

**Wear and repair (2026-10-10).** Three read-only queries answered «ремонт занадто дорогий».
Wear points per player per day (a win 1, a flee 2, a death 3 — the per-fight budget until 2026-10-24; at ½ / 1 / 2
the expected points are `0.5 * wins + flees + 2 * deaths`):

```sql
SELECT f.nickname, (f.created_at AT TIME ZONE 'Europe/Kyiv')::date AS day,
       count(*) FILTER (WHERE f.outcome = 'win')   AS wins,
       count(*) FILTER (WHERE f.outcome = 'flee')  AS flees,
       count(*) FILTER (WHERE f.outcome = 'death') AS deaths,
       count(*) FILTER (WHERE f.outcome = 'win') + 2 * count(*) FILTER (WHERE f.outcome = 'flee')
         + 3 * count(*) FILTER (WHERE f.outcome = 'death') AS wear_points
FROM fight_log f WHERE f.created_at >= now() - interval '4 days'
GROUP BY 1, 2 ORDER BY wear_points DESC LIMIT 20;
```

The worn kit of those players — `max_durability` below the item's start is the shave:

```sql
SELECT u.nickname, u.level, u.silver, i.item_id, i.tier,
       i.durability || '/' || i.max_durability AS dur, i.enchant_level
FROM inventory i JOIN users u ON u.id = i.user_id
WHERE i.equipped_slot IS NOT NULL
  AND (i.item_id LIKE 'gear.forester%' OR i.item_id IN ('gear.rusty_sword','gear.simple_bow','gear.wooden_staff'))
  AND u.id IN (SELECT DISTINCT user_id FROM fight_log WHERE created_at >= now() - interval '4 days')
ORDER BY u.nickname, i.item_id;
```

The share of wins that took no damage — what "wear armour only when hit" would save:

```sql
SELECT nickname, count(*) FILTER (WHERE outcome = 'win') AS wins,
       round(100.0 * count(*) FILTER (WHERE outcome = 'win' AND hp_end >= hp_start)
             / NULLIF(count(*) FILTER (WHERE outcome = 'win'), 0), 0) AS pct_untouched
FROM fight_log WHERE created_at >= now() - interval '4 days'
GROUP BY 1 HAVING count(*) >= 50 ORDER BY 2 DESC;
```

Traps: passive runs wear the kit too and write no `fight_log` row, so these numbers are a FLOOR;
`users.level` is the player's level (there is no `player_level` column on `users`).

## Day two, 22:20 — starving is how the newcomers play

- 5 accounts at 0 Vigor, four of them newcomers who had fought within the last half hour — and
  most of their fights STARVING (`fight_log.vigor_spent = 0`): DIABLO 125 of 184, Легіон 92 of
  130, Inokentiy 112 of 320, Samolan Вишневий 28 of 59.
- Food was at hand: DIABLO carried 15 berries and 3 nuts (75 Vigor) in the BAG, Samolan 5 baked
  potatoes and a berry (54); four of the five held edible food in the warehouse (32–136 Vigor).
  No screen said what «😵 Голодні» costs or where «🍴 Зʼїсти» is.
- The loop they found: walk out starving, fight at −25%, walk home, rest 10 minutes for free.
  Free rest makes Vigor optional for them — a balance question recorded, not acted on.
- Registration: Iren at step 6 (the estate name) since 10-07 18:35, an unnamed account at step 2
  (the nickname) since 10-08 00:27.
- What the owner decided the same evening (live since 2026-10-09 01:30): the hunger
  tick only on a step that BEGINS at 0 Vigor; «Ви повністю відпочили» for every rest that tops
  out, a tap's included; the road no longer refuses 0 Vigor; the forest edge explains hunger (the
  food lines built with it were removed on 10-09, the owner's word). Chosen on 10-08 with the form unanswered, then DROPPED on 10-11 (the owner: «можеш
  взагалі забути»): eating straight from the warehouse, and a hint under the estate-name prompt. At
  22:08 on 10-11 six players still sat at the estate at 0 Vigor with food only in the warehouse.

## Day four, 15:00 — the repair complaint (2026-10-10)

- Fights are far denser than the model's ≈25 a day: the busiest day of each active newcomer ran
  105–350 fights (Inokentiy 239 wins, 110 flees, 1 death on 10-09); the tester Дарина 1,181 wins on
  10-08. 4,772 forest fights since the door opened (16 deaths), 4,462 wins and 505 flees in the
  last four days.
- At the old price that was 110–840 silver of repair a day against ~78–103 from the jobs.
  Нястюшка (L8, 386 silver) had every piece at 0 with a 436 full repair. The shave showed on worn
  rows: Володимир's breeches 7/29, Дарина's set 28–34/50, Nerif's +5 jerkin 14/36.
- Decided the same evening (`7995d2a`, deployed 10-11 13:21): the armour repair halved; the shave, the cut
  maxima and the Master's screens kept. The analysis: `.memory/rebalance.md` → "The repair,
  measured on live play".
- Still unread there: `estate_level` (do players hold the estate back?) and how many wins are one
  tap.

## Player FAQ — verified answers (2026-10-07/08)

Every answer was read off the code and data, not recalled. Re-check the source after any change.

| Question | Answer | Source |
|---|---|---|
| HP regen at the estate | 0 → full in 15 min, about 7% of the effective max HP a real minute (since the 2026-12-23 11:34 restart; 10 min and 10% before); ONLY at the estate (forest, road, capital: none, and the clock is cleared there); computed on the next tap or the watchman's sweep; partial minutes are kept | `tuning/vigor.json` → `healing.regenPerMinute`, `HealingService.tick` |
| The full-HP notice did not come | Until 2026-10-09 01:30 it fired only when the watchman's sweep made the fill, so a tap of the player's own filled silently. Since then every rest that tops out is announced within a minute while the player is still at the estate (a fill by food is not) | `RestNotificationService.notifyFullHp`, `RestedToFull` |
| Vigor for the road | None — only 2 real minutes; 0 HP refuses setting out, and until 2026-10-09 01:30 so did 0 Vigor (no longer); turning back costs the part walked | `TravelService.start`, `tuning/time.json` → `travelMinutes` |
| «💨 Ухилитися» (was «💨 Швидкий маневр» until the 2026-10-23 22:46 restart) *(stronger since the 2026-10-31 02:01 restart — built 2026-10-27)* | The archer's Defend: dodge ×1.5 for that round (DEF unchanged) and a knife for 15% of a clean hit (`defendChipFraction` 0.3 × `archerChipMultiplier` 0.5); 1 Vigor against an attack's 2. Warrior «🛡 Парирувати»: DEF ×2 + 30%; mage «🌀 Магічний бар'єр»: landed damage ×0.4 and, since 2026-10-17 17:40, a spark of 15% (`mageChipMultiplier` 0.5; no chip before). **Since the 2026-10-31 02:01 restart (the owner's numbers, schema v28):** the parry DEF ×2 + 40%, the dodge ×2 + a 45% knife, the barrier ×0.7 (30% off) + a 30% spark (`defendChipFraction` 0.4 × 1 / 1.125 / 0.75); «🌑 Тінь лісу»'s knife stays 15% (its own `specialDefense.shadowVeilChipFraction`), «🏰 Залізна стіна» 50%. Every Defend still costs HP against an Attack, before the restart and after it (measured, `.memory/rebalance.md`); its one good use is finishing a beast, since the chip never misses. Ready reply (since 10-31 02:01): «Кнопки захисту посилено. «🛡 Парирувати» б'є у відповідь на 40% звичайного удару (було 30%) і, як і раніше, подвоює ЗАХ. «💨 Ухилитися» подвоює ухилення (було ×1,5), а ніж б'є на 45% (було 15%). «🌀 Магічний бар'єр» зрізає 30% удару (було 60%), зате іскра б'є на 30% (було 15%). Атака все одно сильніша, але захистом зручно добивати звіра: удар у відповідь ніколи не промахується.» | `CombatController` defend branch, `tuning/combat.json` → `defend` and `defendChipFraction` |
| «The beasts got stronger?» *(live since the 2026-10-31 02:01 restart)* | From the moose (№5) on, every forest creature is a level higher: the moose L5 → 6 … the rabid bear L14 → 15, HP and ATK about 5–10% up (the moose 94 → 102 HP, 11 → 12 ATK at T1), DEF, crit and dodge on the new level's curves. Unchanged: the viper, the eagle, the boar and the fox; the XP a kill pays; the km bands; Велесова ніч's bats and rats; the level shift (6% a level). The estate still scales HP and ATK +10% a tier on top. A 30- or 60-minute 🏕 run (km 5 / 10) meets none of them; the 90-minute one turns at km 15, in the moose's ground. Ready reply: «Звірі глибшого лісу, від Дикого лося і далі, стали на рівень сильнішими — приблизно на 5–10% більше ОЗ і АТК. Гадюка, беркут, кабан і лисиця лишилися як були, а досвід за кожного звіра той самий. Експедиція на 1 год 30 хв заходить до 15 км, туди, де живе лось.» | `enemies.json`, `spec-bestiary.md` §14, `PassiveRoute` |
| A broken weapon | Keeps 50% of its stats, each rounded to the nearest point with a half rounded up (7 → 4, 5 → 3; a Swift literal, not tuning — this row said «floored» until 2026-10-11, wrongly); broken armour gives 0 and, since 2026-10-13 18:54, no longer counts toward its set either. Wear per fight since the 2026-10-31 02:01 restart: win ½ (one point in half the fights), flee −1, death −2 (−1 / −2 / −3 before) | `EquipmentService.contributedStats`, `tuning/economy.json` → `gear.wearBudget` |
| «(−0) six times in a row — a bug?» *(asked 2026-12-23)* | No: each action rolls alone, and nothing caps a run. Read on production that evening for one player on Міцна alone (50% then): an hour of fights cost 276 Vigor where the full price was ~558 — **49.5%**; the walk itself 36 of ~76. At 50% a run of six or more comes in about every second walk of 90 actions; with a card as well (75% then) in nearly every one. The mark cannot stick: `RouterStore` clears it before every tap. A «(−0)» with no card and no tincture WOULD be a defect. Since 2026-12-24 15:02 Міцна is 25% for 30 min, so runs from her alone are rare. Steps are not logged; `fight_log` has only the fights |
| «How do I light a window?» *(the carols, from 24.12 17:00)* | «🏰 Маєток» → «🕯 Засвітити вікно»: 3 🌰 + 3 🫐, the bag first, then the warehouse. Three carols a day under one window; after the third not before 12:00 (the row below). A caroler: 👑 Палац → «🌟 Колядувати», three a day, one manor once a day |
| «How many times a day can I light it?» *(asked 2026-12-24)* | Once a game day since the 2026-12-25 21:46 restart: after the third carol the button gives way to «Сьогодні у вас уже колядували тричі…» until 12:00. Until that restart a second bowl can be lit at once; it is not lost, it shines at 12:00 |
| «Where is my kutia?» *(asked 2026-12-24)* | On the caroler's WAREHOUSE, else in the bag, else lost (the 🌟 always lands); the carol's message does not say where. 20 🍖 + 10 ОЗ. The host gets no kutia |
| «When do I get what a carol grew?» *(asked 2026-12-24)* | It stands on the plot at once, above its own capacity, and comes with the next harvest, whenever that is — even of an empty plot; carols add up, nothing expires, no room for the whole harvest leaves it all standing. Look for 🎶 on the plot's card |
| «No tracks before the deer / none today» *(asked 2026-12-24)* | Tracks show only on a walk the deer is out on (never the day's first, then 1 in 4, 1 in 2 after a «Піти»), only while it is ahead, only on a step without a fight: 25% of those, 42% once the change of 12-24 is live. A bow ends the deer's day, tracks and all, until 12:00 — `event_deer.outcome` / `updated_at` says when; the row keeps today alone |
| «Two fires in one walk?» *(asked 2026-12-24)* | One fire a walk roasts; a fire met with nothing to roast in the bag is only a talk, does not count, and he may come again (`spec-winter-forest.md` §2.15) — the report counts both as «🔥 вогнище × 2». The roast is at most 2 🥩 a fire; 3 portions of 🥩 and 🥔 together once the change of 12-24 is live (§2.19) |
| «What is the chance to meet a beast?» *(asked 2026-12-24; `tuning/exploration.json` → `weightTiers`)* | On «🏃 Розвідка» 40% on a new km, 52% on the second pass (the way home), none from the third; after two trips in a row 42% / 55%, because the step rolls without the trip. The depth does not move it. About 9 fights to km 10 and back, 22 to km 25. On «🏕 Експедиція» 40% on the first step, 20% after |
| Repair prices | **Halved 2026-12-23, the weapon's too — LIVE since the 2026-12-24 15:02 restart** (`repairCostFraction` 0.25, `weaponRepairPerPoint` 0.5): hood 0.5 🪙 a point, boots 0.8, breeches 1.25, jerkin 1.5, weapon 0.5; from zero 25 / 40 / 63 / 75, the set 203, the weapon 15 … 90 by tier. The shave stays; a shaved piece pays the same a point. Ready reply: «Ремонт у Майстра тепер удвічі дешевший — і броні, і зброї: повний ремонт усього комплекту — 203 срібники замість 405, зброя — пів срібника за очко міцності. Порада: кожен ремонт броні зрізає 1 з її максимуму, скільки б він не лагодив, тож лагодьте, коли річ уже добре зношена.» Until then: **Back at × 0.5 since the 2026-10-31 02:01 restart** (built 2026-10-24 with the softer wear, the owner's call; × 0.25 from the 2026-10-11 13:21 restart until then): armour price × the fraction × missing ÷ 50, min 1 — the ÷ 50 is the item's STARTING durability and never shrinks, so a piece at 0/49 pays for 49 points at the same price a point (a jerkin 147 🪙). At × 0.5: hood 1/pt (50 full), boots 1.6 (80), breeches 2.5 (125), jerkin 3 (150), set 405. At × 0.25, live 10-11 → 10-31: hood 0.5/pt (25), boots 0.8 (40), breeches 1.25 (63), jerkin 1.5 (75), set 203. Each armour repair still shaves the max by 1; the enchant does not change the price. Weapon: 1 🪙 a point, no shave (30 … 180 by tier). A fight's wear is ONE budget for the whole kit, not per piece — win 1, flee 2, death 3 points (½ / 1 / 2 since the 10-31 02:01 restart), each on a random worn piece. Ready reply before 10-31 02:01 (no longer true): «Ремонт броні тепер удвічі дешевший: жилет — 1,5 срібника за очко замість 3, повний ремонт комплекту — 203 замість 405. Порада: кожен ремонт броні зрізає 1 з максимуму, скільки б він не лагодив, тож лагодьте, коли річ уже добре зношена, а не після кожного походу.» Since 10-31 02:01: «Ціна ремонту за очко повернулася до тієї, що була до 11 жовтня (жилет — 3 срібники за очко, повний ремонт комплекту — 405), але знос тепер удвічі менший, тож за день гри ремонт коштує навіть трохи менше, ніж раніше. Порада: кожен ремонт броні зрізає 1 з максимуму, скільки б він не лагодив, тож лагодьте, коли річ уже добре зношена, а не після кожного походу.» | `MasterCatalog.repairCost`, `weaponRepairCost`, `master.json` → `repairCostFraction`, `GearConditionService.drainEquippedGear` |
| How durability is lost *(asked 2026-10-22; softened 2026-10-24, live since the 2026-10-31 02:01 restart)* | Only a forest fight's END wears, and only what is WORN — the four armour slots and the main hand. A per-fight budget: a win 1, a successful flee 2, a death 3 (`tuning/economy.json` → `wearBudget`); a passive run charges 1 per won fight and 3 per lost one, once, at its end. **Since the 2026-10-31 02:01 restart: a win ½ — one point in half the fights, rolled per fight (`WearMath`) — a flee 1, a death 2; a passive run rolls each of its fights the same way.** On the week to 10-24 that halves a player's wear (Лайкмен 390 → ≈196 a day, Нястюшка 83 → ≈42). Ready reply: «Знос спорядження зменшено: перемога тепер знімає 1 очко міцності лише приблизно в половині боїв, вдала втеча — 1 очко замість 2, смерть — 2 замість 3. Водночас ціна ремонту за очко повернулася до тієї, що була до 11 жовтня, тож за день гри ремонт коштує приблизно стільки ж, скільки й раніше, навіть трохи менше.» Since the same restart the profile's «🛡 Спорядження» explains it under the list («🔧 Як зношується»), so a question can also be answered «Профіль → 🛡 Спорядження, внизу — як зношуються речі». Each point goes to a random worn piece with durability left, so fewer pieces wear faster. No wear: the dummy, the registration dog, the Arena, a failed flee attempt itself. Armour at 0: no stats, no set progress; the weapon at 0: half. Each Master repair shaves 1 off an ARMOUR piece's max (the weapon's never). Maxima: the Forester set 50 each; the class weapon 30/40/50/70/100/120/140/160/180 by tier. The code comments that said a flee wears hardest were corrected 2026-10-24 — a death does | `GearConditionService`, `CombatController` (607/1166/1262), `PassiveExpeditionService` ~831, `MasterService` ~113 |
| What a plot costs *(live since the 2026-10-31 02:01 restart)* | Each type its own recipe: farm 10 🪵 2 🟫 1 🔩 3 🥔 · sawmill 8 🪵 10 🪨 2 🔩 1 🧱 · mine 12 🪵 3 🟫 2 🔩 1 🧱 · coop 8 🪵 5 🪨 1 🧱 3 🥚. The player's Nth plot costs N of it (their plots + 1, not the slot number — after the hazel's restart, the plots they BUILT + 1: the hazel never counts), and the FIRST plot leaves out clay and iron — so a first mine is 12 🪵 + 3 🟫, a sixth 72 🪵 18 🟫 12 🔩 6 🧱. Bag first, then the warehouse. Plots built before the 10-31 02:01 restart stay free but count toward N. Only the first plot leaves out clay and iron, so the order matters: a mine then a coop costs 28 🪵 3 🟫 10 🪨 2 🧱 6 🥚, a coop then a mine 32 🪵 6 🟫 5 🪨 4 🔩 2 🧱 3 🥚. Ready reply: «Тепер будівництво ділянки коштує матеріали — їх видно на картці ділянки під «📜 Матеріали». Перша ділянка — без глини й заліза; друга коштує подвійний набір, третя — потрійний, і так далі. Матеріали беруться спершу із сумки, решта — зі складу. Уже збудовані ділянки лишаються як були.» | `plots.json` → `buildCost` / `build`, `PlotBuildCost`, `PlotService.claim`, `spec-progression.md` §7 |
| The hazel in slot 1 / «my farm moved to slot 2» *(live since the 2026-11-05 13:28 restart)* | Every estate has «🌳 Ліщина» in slot 1: granted, never chosen or built, nothing to pay; it grows a forest nut an hour and holds 5 (a nut restores 5 Vigor), and the push comes when it is full. The restart planted it ripe, with no push, in every existing estate and moved every built plot one slot down — the plots and what stood on them unchanged, only the number moved; every tier gained a slot, so the slots a player builds on are as many as before. The first plot a player builds still costs the light first price (no 🧱 / 🔩), and «Перша ділянка» still asks for one built. Ready reply: «Тепер у кожному маєтку є ліщина — вона стоїть на першій ділянці й дає лісові горіхи (1 на годину, до 5 за раз). Її не треба будувати, і вона нічого не забрала: на кожному рівні маєтку додалася ще одна ділянка, тож місць під власні ділянки стільки ж, як було. Ваші ділянки просто зсунулися на один номер — ферма з ділянки 1 тепер на ділянці 2, і все, що на ній росло, на місці.» | `plots.json` → `hazel` (`"granted" : true`), `PlotService.plantGranted`, `PlantHazel`, `spec-progression.md` §8 |
| When the kitchen opens | Estate T2, which needs player level 4 + 20 Сосновий брус, 10 Річкова галька, 3 Шкура, no silver. Known at once: roasted meat (+14), baked potato (+10), forager's omelette (+10); six more from the innkeeper's jobs, gated on the estate tier | `EstateTierGates.kitchen`, `estate_upgrades.json`, `recipes.json` → `unlocks` |
| When the Training Ground opens *(asked 2026-10-22)* | In 🏠 Дім from estate T4: T3 → T4 needs player level 10 + 60 🪵 Сосновий брус, 40 🪨 Річкова галька, 15 🔩, 3 🔳 Залізний злиток, 10 🧱 Дика глина, 50 🪙 (so 45 🔩 in all, an ingot being 10). Then the ground's own build: 30 🪵, 20 🪨, 5 🟫 Шкура, 150 🪙, at level 10 (the special attack's floor) — it teaches the special attack, the Arena's entry ticket; level 2 the special defence from L11, level 3 the super from L14. Clay: the forest at every km since the 2026-10-23 22:46 restart, as the rarest find (≈0.75% of a new km at km 1–10, `spec-bestiary.md` §13; from km 11 only before it) — or the trader at 24 🪙 (buys at 12; 4 / 2 before that restart) | `EstateTierGates.trainingGround`, `estate_upgrades.json`, `training_ground.json`, `tuning/combat.json` → `techniques` |
| Raw food | Berries +4, nuts +5, duck egg +3, from the bag only; raw meat and potato are not edible raw | `items.json` effects |
| Where iron drops *(the forage changed at the 2026-10-23 22:46 restart)* | Every material is foraged at every km: iron ≈1.5% of a new km at km 1–10, rising every 10 km to ≈7.6% past km 40, and clay half as often (`spec-bestiary.md` §13). Before that restart iron came from km 11 only (Старий ліс: 2 of 72 find weight, ≈1.3% of a fresh step), more from km 26 (2 of 32, ≈3%). No creature drops it; the Mine plot (from T2) yields 2 an hour up to 10; the trader sells at 20 🪙, buys at 10. **After the plot-levels deploy (schema v34; not live at 2026-11-13):** nothing finds iron — the forest finds ore 🟤 in iron's place (the same chances, 2–4 a find), the mine yields ore from its level 2, and ore becomes iron only in the workshop (estate T3): 4 🟤 + 2 🪵 → 1 🔩; before T3 iron is only bought: the trader's at 20 🪙, or another player's at the Базар. Ready reply then: «Залізо тепер виплавляють з руди. Руду 🟤 знаходять у лісі (по 2–4 за раз) і видобуває шахта з 2-го рівня. Переплавити її можна в майстерні маєтку (3-й рівень): 4 🟤 + 2 🪵 → 1 🔩. Поки майстерні немає, залізо можна купити в крамаря по 20 🪙 або в інших гравців на Базарі.» **After the restart that ships `spec-master-smelts.md`:** add «Або Майстер у столиці переплавить вашу руду: 4 🟤 і 10 🪙 за шматок.» | `zones.json`, `plots.json`, `trader.json`, `tuning/exploration.json` → `weightTiers` |
| «Why can I not smelt in my Workshop?» *(built 2026-12-23, LIVE since the 2026-12-24 15:02 restart)* | The Master teaches it: from estate level 3 his menu has «🔥 Урок: плавити руду» — 4 🟤 + 2 🪵 + 30 🪙 from the bag (and the wagon in town), and the piece smelted is the player's. Whoever had the Workshop at the restart knows it already. Ready reply: «Плавити руду навчає Майстер: столиця → 🏘 Поділ → 🛠 Майстер → «🔥 Урок: плавити руду». Візьміть у сумку 4 грудки руди, 2 бруси й 30 срібників; виплавлений шматок лишиться вам. Після цього Майстерня в маєтку плавитиме без плати.» | `MasterSmeltService.lesson`, `learned_recipes`, `spec-master-smelts.md` §8 |
| «Can I smelt ore without the Workshop?» *(built 2026-12-23, LIVE since the 2026-12-24 15:02 restart)* | Yes, at the Master in the capital: 4 🟤 + 10 🪙 → 1 🔩, no board, no level asked, from the bag and the wagon in town. Neither the job «Виплавка» nor the decree «Руки майстра» counts it. Ready reply: «Так: столиця → 🏘 Поділ → 🛠 Майстер → «🔥 Виплавити залізо». Чотири грудки руди й 10 срібників — один шматок заліза, брус не потрібен. Але замовлення «Виплавка» й указ «Руки майстра» рахують лише плавку у вашій власній Майстерні.» | `master.json` → `smelt`, `spec-master-smelts.md` |
| A 40-unit lot and a 20-slot bag | Not buyable: a lot is bought whole, into the bag only (no warehouse in the capital); starter bag 25, workshop upgrades to 35/45/60/75/90; pulling a lot back needs the room too. Advice: list in lots of 10–20 | `MarketService.buyListing` |
| «I tap Столиця but ride to the estate» *(the hint live since 2026-10-23 22:46)* | On the road both place buttons only show the countdown, and the button of the place the trip comes FROM adds «Щоб повернути до … — ↩️ Розвернутись.»; «↩️ Розвернутись» (the Explore slot) turns the trip, free — the way back takes as long as was already ridden. The owner chose the hint over making the button turn. Ready reply: «Поки ви в дорозі, кнопки «Маєток» і «Столиця» лише показують, скільки ще їхати. Щоб повернути назад, натисніть «↩️ Розвернутись» — це безкоштовно, дорога назад займе стільки, скільки ви вже проїхали. Картка дороги теж це підказує.» | `CapitalController.renderTravelInProgress`, `TravelService.turnBack` |
| «One slot free, found two, picked up nothing» *(fixed, live since 2026-10-23 22:46)* | Before that restart a forest find or a kill drop was taken whole or not at all, so a find of two with one slot free stayed on the ground entirely (foraging finds 1–2; 🥩 from Дикий лось, Олень-рогач, Зубр, Вепр-сікач, Дикий ведмідь and Тур, 🟫 from Скажений ведмідь drop ×2 — not Дикий кабан, which drops ×1). Now the bag takes what fits and the step says «Сумка повна — ще 1 лишається на землі.» Ready reply: «Дякуємо, це була помилка: коли в сумці лишалось менше місця, ніж знайдено, гра не брала нічого. Тепер ви забираєте стільки, скільки влазить, а решта лишається на землі.» | `ExplorationService.pickUp`, `InventoryEntry.unitsThatFit` |
| «My armour vanished after I died» *(the edge's warning live since 2026-10-23 22:46)* | A death — the player's on the walk or the governor's on a 🏕 run — takes everything in the bag that is not WORN, except the class weapon; worn armour always stays. The Master puts bought armour IN THE BAG (the banner says only «куплено»), so a piece never put on is the usual loss. The wipe records nothing, so the base cannot show what a death took. The forest edge lists such armour and puts it on with «🛡 Одягнути». Ready reply: «Смерть у лісі забирає все із сумки, а одягнене лишається з вами. Броня від Майстра лягає в сумку — одягніть її: 🎒 Сумка → Спорядження → 🛡 Одягнути. Узлісся тепер саме нагадує про неодягнену броню, а кнопка «🛡 Одягнути» одягає її одним натиском.» | `InventoryEntry.wipeOnDeath` / `isTakenByDeath`, `DeathWipe`, `MasterService.buy`, `ExplorationController.armorBlock` |
| The developer's bag | Unlimited for `developerUsers` (Космос, 398698463) on every path into the bag; the warehouse is not exempt. So "bag full" cannot be reproduced on that account | `InventoryEntry.canAccept` / `add` |
| Guilds *(the house: LIVE since the 2026-12-29 21:19 restart)* | Founded from level 10 for 3,000 🪙, joining from level 10 too (**7 once the change of 12-29 night is on the server**); «🏰 Дім» grows to level 5 (12 / 14 / 16 / 18 / 20 players), everybody adds to one heap and nothing comes back out; the leader or an officer raises it by a button when everything is there; from level 2 the common table (ten portions, anyone ladles them into the bag), from 3 the board of tasks (50 🪙 a finished task to each who did half of a share; one player counts for two). The ratings' [ВВК] is the guild's tag; the emblem is one emoji the founder sends, unique and for good. The ranks: Ватажок (all of it), Хорунжий / Хорунжа (two at every level of the house: invites, expels a Ратник, takes from the vault and the treasury, cancels a pot), Ратник / Ратниця (adds, eats, does the week's tasks). Ready reply: «Заснувати гільдію можна з 10 рівня за 3000 срібників, вступити на запрошення — теж із 10-го. У столиці, в «🏰 Гільдії» → «🏰 Дім», усі разом складають матеріали й срібло на наступний рівень дому. З 2-го рівня там спільний казан, із 3-го — тижневі справи з нагородою.» | `guild.json`, `spec-guild-house.md` |
| When the expedition report comes *(asked 2026-10-23)* | 🏕 A passive run: by itself, the moment the governor steps through the manor door — at the end of the chosen 30/60/90 min, sooner if he turned back (HP under half, or Vigor only for the road and nothing to eat; the waiting screen counts down to the new time), at once if he died. One message: «🏰 Ви повернулися з експедиції. Знов у маєтку.» + «🏕 Звіт експедиції» («Принесено:», or on a death what the forest took), then a level-up and broken-gear bubbles. If the send failed, «🗺 Дослідити» shows it; after a bot restart mid-run the missed strides are walked at once and the report follows. 🏃 Reconnaissance: since the 2026-10-23 22:46 restart the door adds «Принесено:» under «🏰 Ви повертаєтеся додому…» (finds less what was eaten, then 🪙 silver; a walk begun before that restart came home without it); the loss is on the death screen. Both loss lists are the WHOLE bag, not the trip's finds. Ready reply: «Звіт приходить сам, щойно намісник повертається в маєток: після обраних 30/60/90 хв, раніше — якщо він повернув назад через рани чи голод, і одразу — якщо загинув. Якщо звіт не прийшов, натисніть «🗺 Дослідити» — він покажеться там.» | `PassiveExpeditionService.runLive` / `finalizeAndPush` / `pushReportNotification`, `ExplorationController.showExploration` / `handleHomeReached` |
| «Sell all» at the trader *(a player's ask, 2026-11-23)* | LIVE since the 2026-11-29 17:10 restart: the trader's «Скільки … продати?» gets «💰 Продати всі (N) · 🪙 M» above «❌ Скасувати» — the bag plus the wagon in town («(🎒 4 · 🫏 100)» when the wagon holds some); typing a number still works; one unit still sells on one tap. Ready reply: «Дякуємо за ідею! У наступному оновленні в Крамаря, коли обираєте товар на продаж, з'явиться кнопка «Продати всі» — з кількістю і сумою, яку ви отримаєте.» | `CapitalController.traderPromptKeyboard` / `handleTraderSellAll` |
| How long until full HP *(asked 2026-11-22)* | HP comes back only at the estate, from nothing to full in 15 minutes (10 until the 2026-12-23 11:34 restart); not in the forest, on the road or in the capital. The profile's HP line reads «· відновиться за N хв» at the estate while short, and a busy player no longer heals slower than one who waits (the rest kept losing its fraction on every tap). Ready reply: «Здоров'я відновлюється лише в маєтку, з нуля до повного за 15 хвилин. У профілі біля здоров'я видно, за скільки хвилин воно відновиться повністю.» | `HealingMath`, `HealingService.secondsToFull`, `tuning/vigor.json` → `healing` |
| A card drawn but no message *(2026-11-22)* | Telegram refused the card's picture with `400 IMAGE_PROCESS_FAILED` (09:02, 12:15, 12:36 that day; never before in the log since 09-09; the files on the Pi match the Mac). The draw had already been written, so the card ran — the profile showed it — and the reveal was lost; a second tap said «Карти ще не готові». LIVE since the 11-29 deploy: the reveal falls back to text (`[FORTUNE] … sent as text` in the log) and the cooldown tap redraws the fortune screen with the running card. Since 12-05 (NOT live until the next deploy) the fallback lives in `sendCachedPhoto` for every picture (`[PHOTO] … sent as text`) and the cards are 1280-px JPEGs (0.4–0.6 MB, were 3 MB PNGs). Ready reply: «Карту ви витягнули, і вона діє — її видно в профілі. Повідомлення з картою не дійшло, бо Telegram не прийняв картинку. Тепер у такому разі карта приходить текстом.» | `renderFortuneReveal`, `handleFortuneDraw`, `sendCachedPhoto` |
| Paid twice for one tap — two dishes, two tinctures, two rounds of dice, two ingots *(2026-12-05)* | A double tap: the game ran both taps. Until the next deploy the Master's armour, a tavern dish, a tincture, a dice / darts roll, a craft or smelt (single and «×5»), the weapon's and the bag's upgrades can each run twice — every one delivers what it charged for. From the deploy after 12-05 the second tap only redraws the screen. Ready reply: «Схоже, кнопку натиснули двічі, і гра виконала обидва натискання — ви отримали дві речі за дві оплати. Наступне оновлення гри це виправить: друге швидке натискання нічого не спише.» | `CraftMath.covered`, `runRound`, `TODO.md` walk 12-05 night |
| When the next tarot card comes | At the later of the drawn card's 6 hours and the next 12:00 Kyiv: drawn at 22:00 → 12:00; at 11:00 → 17:00, then the following noon. So once a game day, never two cards at once. Since 2026-10-09 01:30; a flat 24 h before | `User.fortuneAvailableAt` |
| Cancelling a tarot card *(live since 2026-10-11 13:21 — built 2026-10-10)* | «🕯 Відчарувати» on the fortune screen ends a running DURATION card for 30 🪙, after a question; the free card still comes at its own time. Only then «🔮 Друга карта» for 20 🪙, once, and it cannot be dispelled. A one-shot (Закохані, Колесо, Вежа, Суд, Світ) cannot be dispelled and opens no second card; nor does a card that ran out by itself. Ready reply: «У ворожки тепер можна відчарувати карту за 30 срібників — дія закінчиться одразу. Після цього можна витягнути другу карту за 20, але її вже не можна буде відчарувати. Разові карти відчарувати не можна.» | `FortuneStage`, `FortuneService.dispel` / `drawSecond`, `fortune.json` |
| «Why does the Chariot come so seldom now?», «I never get the Devil» *(LIVE since the 2026-12-29 21:19 restart)* | Before it every card was 1 in 22 for everybody. Now: no Devil and no Death below level 10; the Chariot and the Hanged Man 9.1% together up to 10, 5.7% at 15, 2% from 20; the rest alike. **The owner keeps this off the screens and out of the guide: ask what to answer**, and never write that all cards are equally likely | `fortune.json` → `minLevel` / `fade`, `FortuneDeck`, `spec-vigor-chance.md` §7 |
| «Why is there a viper at km 20?» *(LIVE since the 2026-12-29 21:19 restart)* | A beast is met on every km past its own ground too, 5 meetings in 100 for each one left behind; it is the same beast — its level, strength, XP and drops. Nobody comes earlier than before. Ready reply: «Так і задумано: звірі, чиї місця ви вже пройшли, тепер зрідка трапляються й глибше. Сила, досвід і здобич у них ті самі.» | `ForestMix`, `tuning/exploration.json` → `roaming`, `spec-bestiary.md` §18 |
| «Is there a help / a guide?» *(built 2026-12-06, live since the 2026-12-15 move)* | `/help`, or ⚙️ Налаштування → «📖 Довідник»: sections and topics with the game's own numbers. Before the deploy `/help` prints the template's text. For a question a page answers, name the page. Ready reply after the deploy: «У грі є довідник: надішліть /help або відкрийте ⚙️ Налаштування → 📖 Довідник.» | `HelpScreen`, `HelpPages`, `content/spec/spec-help.md` |
| The buttons under the input field vanished *(the fix live since 2026-10-23 22:46, built 2026-10-21)* | `/menu` (or `/buttons`) re-sends them; `/start` too (in the forest and in a fight it redraws that screen, with its buttons). Before that restart a training exit or the «🔢 Спершу оберіть дію…» hint could take them with the next banner, and a word typed at the estate or in the bag redrew the screen without them; now a word there gives them back. Ask whether the ⊞ icon sits in the input field: present = hidden (tap it), absent = removed. Ready reply: «Якщо зникли кнопки внизу — надішліть /menu, вони повернуться. Дві причини, через які вони пропадали, ми вже виправили.» | `GlobalCommandsController.handleButtons`, `postStatusBanner`, `EstateController.unmatched`, `InventoryController.unmatched` |
| Hunger | 5% of max HP per step that begins at 0 Vigor, ATK and DEF −25%. Until 2026-10-09 01:30 the step that spent the last Vigor was charged too (the defect, fixed). The forest edge now says so | `ExplorationService.rollStep`, `ExplorationController.modePrompt` |
| What an action costs, the ration, a card with Міцна *(live since the 2026-12-23 11:34 restart)* | Until then: a step 2, an attack 2, a Defend 1, a flee 3 (the mage 5), techniques 4 / 3 / 4 (the mage 5 / 4 / 5); a −50% card or Міцна halves a price, never below 1, so the second saver added nothing. Since then: techniques 3 / 2 / 3 for everyone; on estate tiers 1–2 «🍞 Королівський пайок» — a step 1, an attack 1, a flee 2 (the mage 3), a technique 2 / 1 / 2; the Chariot, the Hanged Man and Міцна are each a 50% chance to spend nothing, both together 75%; the Devil a 50% chance to spend twice. «(−0)» by the vigor is luck, not a fault. Ready reply: «Карта й настоянка дають шанс 50%, що дія не забере снаги. Якщо діють обидві, у середньому йде лише чверть. Буває, що кілька дій поспіль не щастить, це випадковість. Коли пощастило, біля снаги видно (−0).» **After the restart that ships the 12-23 changes** Міцна is 25% for 30 minutes (a card stays 50%; both together 62.5%). Ready reply then: «Міцна настоянка чебрецю тепер дає 25% шанс не витратити снагу і діє 30 хвилин; +30% снаги, склад і ціна ті самі. Карти, як і раніше, дають 50%.» | `VigorService.drain`, `VigorMath`, `tuning/vigor.json`, `tuning/combat.json`, `fortune.json`, `items.json` |
| How the 🏕 Expedition walks *(live since 2026-10-13 18:54 — built 2026-10-12)* | There and back in the chosen time: half the 3-minute strides out, half home, the last one the manor door, so 30 min / 1 h / 1 h 30 turn at 5 / 10 / 15 km (the button says so). It used to walk only deeper (5/11/17 km) and be home at once. He turns early below half his HP, or when his Vigor only covers the road home (2 a km) and nothing is left to eat; then he is home sooner, and the minutes of the day are NOT given back. The 🌲 depth record counts only the km he walked back from. Ready reply: «Тепер намісник іде в експедицію туди й назад: половину часу вглиб, половину додому. На кнопці видно, як глибоко він зайде: 30 хв — 5 км, 1 год — 10 км, 1 год 30 хв — 15 км. Поранений нижче половини ОЗ або без Снаги на дорогу він повертає раніше.» | `PassiveRoute`, `PassiveExpeditionService.runLive`, `tuning/time.json` → `unitsPerStep`, `tuning/exploration.json` → `passive.retreatBelowHpPercent` |
| «He ate my berries» / «I can't eat or change gear» *(live since 2026-10-13 18:54 — built 2026-10-12)* | While the governor is out the bag is his: the player can look but not eat, equip, unequip or learn a scroll (a modal says when he is back). He eats from the bag himself, only when he must — before a step that would leave him at 0 Vigor, and on the way out when his Vigor only covers the road home — one portion at a time, the smallest first (🥚 3, 🫐 4, 🌰 5, then dishes); food a TAKEN delivery job waits for goes last. The report lists «🍴 Дорогою з'їдено». Ready reply: «Поки намісник у поході, сумка з ним: дивитися можна, а їсти й перевдягатися — ні. Він їсть сам, лише коли без цього не дійде: спершу найменше (яйця, ягоди, горіхи), а те, що чекає взяте замовлення, — останнім. Що він з'їв, видно у звіті.» | `InventoryController.passiveRun(holding:)`, `PassiveRoute.nextRation`, `QuestService.acceptedDeliveryItemIds` |
| How much silver do I have, at the Master *(live since 2026-10-13 18:54 — built 2026-10-11)* | The menu and the three lists always showed «🪙 Ваші срібники: N»; the confirm that replaces them did not. Now every question that spends silver — the Master's repair and buy, a market lot, «Відчарувати» — ends with «✅ 🪙 Срібло (є/треба)», ❌ when short. Ready reply: «Тепер під кожним питанням про оплату видно, скільки у вас срібла і чи вистачає: «✅ 🪙 Срібло (40/32)».» | `RequirementLine.silver` |
| Typing «1» for a single item *(live since 2026-10-13 18:54 — built 2026-10-11)* | Not needed: when the side the units come from holds exactly one, the tap acts on it — the trader sells it, the market asks only the price, the trade offers it, the guild vault and the warehouse's ✏️ N move it. A taken job that needs the item keeps the trader's and the market's question with its ⚠️. Buying always asks. Ready reply: «Тепер одну штуку не треба вписувати: тап одразу продає, переносить чи додає її. Якщо цей предмет чекає взяте замовлення, гра перепитає.» | `loneUnitWithoutJob`, `sellOrAsk`, `vaultMoveOrAsk`, `finishWarehouseTransferN` |
| An apostrophe in a name *(live since 2026-10-13 18:54 — built 2026-10-11)* | The nickname and the estate name accept an apostrophe between two letters, whichever the keyboard sends (' ʼ ’), and store it as '. At an edge, beside a space or a digit, or doubled it is still refused with «Лише літери, цифри та одиничні пробіли…». Only registration sets a name, so an account already named keeps its name. Ready reply: «Тепер в імені й назві маєтку можна писати апостроф усередині слова: «Дар'я», «Солов'їний гай».» | `PlayerNameRules` |
| The 🪙 Багатство board *(live since 2026-10-17 17:40)* | The silver in the purse right now — not the guild's treasury, items, market lots or zlatnyks; an empty purse is not listed. Other players show a place and a name only, on purpose (the owner's call, so a purse is not read at the market); your own row shows your sum, and spending drops you at once. Equal purses share a place, ordered by level | `LeaderboardService` (`.wealth`, `showsOthersValues`) |
| «Руки майстра» — «🔨 Виготовити річ», how? *(asked 2026-10-22; the line reads «🔨 Викувати щось у Майстерні» since the 2026-10-23 22:46 restart, the owner's pick)* | Only a WORKSHOP craft counts (estate T3, which the decree before it demands): a kitchen dish is the other decree's event, and the weapon or bag upgrade and salvage are not crafts. Today the one craftable workshop recipe is 🔳 Залізний злиток from 10 🔩 — 🏰 Маєток → 🏠 Дім → 🛠 Майстерня → 🔳 Залізний злиток → 🔨 Створити, iron drawn from bag + warehouse. Counts only from when the decree opens; 100 🪙. The ingot is the weapon ladder's from tier 3. Iron: the row «Where iron drops» | `KingService.record(.crafted)` from `CraftingService.craft`; `recipes.json`; `king.json` |
| Велесова ніч's prizes — when and how? *(announced Sunday 10:00, decided 2026-11-01)* | By the board's place at the 18:00 close, ties sharing: 🟡 100 / 60 / 40 for 1–3, 🪙 1,000 / 800 / 600 / 500 / 400 / 300 / 250 / 200 / 150 / 100 for 1–10 — each place its own sum, nothing is split — and 5 × «Бенкет Намісника» for everyone with at least 1 🩸 (a flask alone is not enough). Handed out in person at the palace after the close, with no expiry: at 18:00 the participants get «👑 Король кличе до палацу», and under the palace card the King names the place and the prize with «🎁 Отримати нагороду»; the feasts need 5 free places in the bag (the capital has no warehouse) — a full bag is told so and the prize waits. Reply: «Після 18:00 зайдіть до палацу — Король сам вручить нагороду, кнопка «🎁 Отримати нагороду» під його словами. Бенкетам потрібно 5 вільних місць у сумці; якщо місця нема — звільніть його, нагорода чекатиме без строку. Кожне місце отримує свою суму, ділити нічого не треба.» | `content/spec/event-veles-night.md` §4.8 |
| «Why does the same beast give less XP than yesterday?» *(live since 2026-12-25 21:46)* | A beast more than 5 levels below the player pays 5% less for every level past that, never below 70% of its full XP (the number in «📖 Довідник» → «🐾 Звірі»); after a new level the gap grows by one. Ready reply: «Звірі, набагато слабші за вас, тепер дають менше досвіду: різниця до 5 рівнів його не зменшує, кожен рівень понад це забирає 5%, але менше ніж 70% не буде. Сильніші звірі вглибині платять повністю.» | `spec-bestiary.md` §17, `ProgressionMath.xpMultiplier` |
| «Why is there less meat and hide?» *(live since 2026-12-25 21:46)* | From the moose on: raw meat 1–2 pieces at 60% (two at 80–85% before), hide at 40% (70–90%). The boar (meat 70%, hide 80%) and the fox (hide 70%) as before. Ready reply: «Лось і глибші звірі тепер дають 1–2 шматки м'яса з шансом 60%, а шкуру з шансом 40%. Кабан і лисиця дають стільки ж, як раніше.» | `content/data/enemies.json` → `loot` |
| «What are the fangs / the horns / the venom for?» *(the kill trophies, live since 2026-11-07 21:16 — built 2026-11-05)* | Five trophies; every forest creature drops one now and then beside its meat and hide: 💧 Отрута (the viper), 🪶 Перо (the eagle), 🦷 Ікло (the boars, the fox, the wolves), 📯 Ріг (the moose, the stag, the bison, the aurochs), 🐾 Кіготь (the lynx, both bears) — 5% from the four nearest creatures, 15% deeper, the rabid bear two at a time. The fortune teller brews with four of them (2026-11-07), the claw has no use yet, and the trader buys none: keep them (the warehouse takes them, she counts the bag) or «🗑 Викинути» from the item's card; a death takes them with the bag. Ready reply: «Це трофеї: звірі зрідка лишають їх поруч зі шкурою та м'ясом. З них ворожка варить настоянки: «🔮 Ворожка» → «🧪 Настоянки», лише кігтю застосування ще немає. Крамар їх не купує. Перед походом до неї перекладіть їх зі складу в сумку.» **After the restart that ships `spec-teller-buys.md` (built 2026-12-23):** she buys them too — 💧 8 · 🦷 8 · 🪶 10 · 📯 12 · 🐾 14 🪙; add «Зайві вона купує: «🔮 Ворожка» → «💸 Продати».» | `enemies.json`, `items.json`, `spec-bestiary.md` §15, `spec-tinctures.md` |
| «What are these plants for?» *(the plants, live since 2026-11-07 21:16 — built 2026-11-05)* | Four plants found on a step — 3 steps in 100, anywhere in the forest, as often near the manor as deep: 🌿 Чебрець 40% of the finds, 🌼 Звіробій 30%, 🌱 Полин 20%, 🌸 Сон-трава 10%, one at a time. They are for the fortune teller's tinctures («🔮 Ворожка» → «🧪 Настоянки», `spec-tinctures.md`, built 2026-11-07): wort and venom heal, thyme and a fang restore Vigor, three thyme, wormwood and a feather also halve Vigor costs for an hour, pasque flower and a horn save the bag from one death. She counts the bag alone, so bring them from the warehouse. The trader buys none; the warehouse takes them, «🗑 Викинути» throws one away. Ready reply: «Це трави для настоянок: їх зрідка знаходите на кроці в будь-якій частині лісу. Варить їх ворожка: «🔮 Ворожка» → «🧪 Настоянки». Крамар їх не купує, а перед походом до ворожки перекладіть їх зі складу в сумку.» **After the restart that ships `spec-teller-buys.md` (built 2026-12-23):** she buys them too — 🌿 5 · 🌼 7 · 🌱 10 · 🌸 20 🪙; add «Зайві вона купує: «🔮 Ворожка» → «💸 Продати».» | `tuning/exploration.json` → `herb`, `zones.json` → `herbs`, `spec-bestiary.md` §16, `spec-tinctures.md` |
| «I threw it away by accident, can I get it back?» *(the ask behind the 2026-11-07 question, live since 21:16 that day)* | No: a discard cannot be undone, nothing keeps what left the bag. Every discard asks first, in both bags. Ready reply: «Викинуте, на жаль, не повернути. Тепер гра питає перед кожним викиданням, навіть однієї речі.» | `Swift/Helpers/BagCard.swift` → `dropOneQuestion`, `TODO.md` → the block of 2026-11-07 |
| «What is the Rysak?» *(the stable's faster horse, live since 2026-11-10 23:05)* | Hired at «🐎 Стайня» on Поділ for 1 год / 3 год / 1 день / 7 днів at 50 / 100 / 340 / 1080 🪙 (`stable.json` → `horse`); a hire bought while one runs adds to its end. Every trip set out while it runs takes 1хв 30сек instead of 2хв, both ways. With the wagon alongside the road stays 3хв; riding out «🐎 Верхи» with the wagon left at home takes 1хв 30сек. It never goes into the forest. Ready reply: «Рисака наймають у Стайні на Подолі — на годину, 3 години, день або тиждень. Поки оренда триває, дорога між маєтком і столицею займає 1 хв 30 сек замість 2 хв. Якщо ви їдете з возом, дорога лишається 3 хв: віз Рисак не пришвидшує. У ліс Рисак не ходить.» | `HorseService`, `stable.json`, `content/spec/spec-horse.md` |
| «What is the wagon and how do I use it?» *(the stable's wagon, live since 2026-11-10 23:05)* | Hired at «🐎 Стайня» on Поділ for 1 год / 3 год / 1 день / 7 днів at 100 / 190 / 670 / 2160 🪙 (`stable.json`); a hire bought while one runs adds to its end. 200 places for anything the warehouse takes — not the class weapon; gear a copy at a time, keeping its wear and enchant. While a hire runs, leaving the estate asks: on horseback (2 min, the wagon stays at home and town reads the bag alone) or with the wagon (3 min); the answer holds both ways. It waits in the yard during a walk, so a death never touches it. At home it is loaded and unloaded only at the warehouse (📦 Склад → «🫏 Віз»); the estate's crafts never read it. In town every place that takes from the bag takes from the wagon too, the bag first — the trader (sale and purchase), the Master's lesson and enchant, the fortune teller's tinctures, the jobs, the Базар, the guild vault, a trade; gear on it is read by no place in town. When a hire ends the cargo goes to the warehouse up to its cap and the rest waits on the wagon. Ready reply: «Віз наймають у Стайні на Подолі — на годину, 3 години, день або тиждень. У нього 200 місць під будь-які речі, крім класової зброї. Вантажте його вдома на складі (📦 Склад → 🫏 Віз). У столиці Крамар, Майстер, Ворожка, замовлення, Базар і гільдія беруть речі спершу із сумки, а решту з воза. Виїжджаючи з маєтку, ви обираєте: верхи за 2 хвилини, тоді віз чекає вдома і його вантаж у столиці недоступний, або з возом за 3 хвилини. У ліс віз не їде. Коли оренда закінчується, візник відвозить вантаж на склад маєтку.» | `WagonService`, `stable.json`, `content/spec/spec-wagon.md` |
| «How many roots / ice can come in a row?» *(asked 2026-12-19; capped at two by `1a764b2`, live since 2026-12-20 11:47)* | Each step rolls on its own: 5 in 100 on a fresh km and on the way back, 0 on a km walked twice, 10 in 100 on every 🏕 stride but the first; winter changes only the words. Since the cap: never three in a row — after two the step rolls without it. Ready reply (before the restart): «Крига (влітку — корінь) трапляється випадково: на кожному кроці свіжого лісу шанс 5 зі 100, а в поході без вашої участі — 10 зі 100. Кроки не залежать один від одного, тож дві чи три поспіль — рідкісний, але чесний збіг. На вже двічі пройдених кілометрах ожеледі не буває.» Trips are logged nowhere, so a player's run cannot be checked | `tuning/exploration.json` → `weightTiers`, `passive.weights`, `tripMaxInARow`; `TripStreak` |

The game emblem candidates proposed on 2026-10-08 are in `content/lore.md` §14.

## Велесова ніч (Sat 31.10 18:00 → Sun 01.11 18:00, 2026) — reading the holiday

The design: `content/spec/event-veles-night.md`. Live since the 2026-10-31 02:01 restart. **What shows when:** the
09:00 / 14:00 / 16:00 decrees are pushed, nothing else changes before noon; from 12:00 the capital wears the holiday
(its pictures, the palace's empty throne, the square's welcome — `artFrom`); from 18:00 the summons, the manor at km 5,
the scribe's story and the flask, the innkeeper's and the fortune teller's lines; Sunday 10:00 the prize announcement
(`prizes`, added 2026-11-01 — it needs the restart that ships it); Sunday 18:00 the finale and the close. The prizes
themselves (spec §4.8) are handed out at the palace once that is built — not by hand.
**The owner's 17:30 copy edits** (the story and the scribe rewritten, the entrance question in three lines, «За цей
спуск» → «За цей похід», a pumpkin with no room's line over it) are text + one Swift change: they reach players only
with the Pi build and `pm2 restart ROI` that follows them — before that the 02:01 copy is what shows.
Run these the way the snapshot SQL runs (scp the file to
`/tmp`, `sudo -n -u postgres psql -p 5433 -d ArtaniaDB -f - < /tmp/file.sql`). All read-only.

The board as the finale reads it — competition rank, so ties share a place (the prizes of spec §4.8 are paid
by place on this ranking, ties sharing — at the palace, not by hand):

```sql
SELECT u.nickname, u.telegram_id, b.total,
       rank() OVER (ORDER BY b.total DESC) AS place
FROM event_blood b JOIN users u ON u.id = b.user_id
WHERE b.event_id = 'veles_night_2026' AND b.total > 0
ORDER BY b.total DESC, b.id
LIMIT 10;
```

Who has collected the prize (2026-11-01, `event_blood.rewarded_at`; NULL = still owed):

```sql
SELECT u.nickname, b.total, rank() OVER (ORDER BY b.total DESC) AS place, b.rewarded_at
FROM event_blood b JOIN users u ON u.id = b.user_id
WHERE b.event_id = 'veles_night_2026' AND b.total > 0
ORDER BY b.total DESC;
```

**A reading trap (2026-11-01):** `ORDER BY created_at` after `SELECT created_at::time(0)` sorts by the OUTPUT column of
that name — the time of day — so a `LIMIT` cut off the newest row and a sent notice read as unsent. Order by the
table's column (`ORDER BY event_notices.created_at`) or do not cast a column you order by.

Who has been sent what (a marker is written before the push, so a blocked chat counts as sent):

```sql
SELECT notice_id, count(*) FROM event_notices
WHERE event_id = 'veles_night_2026' GROUP BY 1 ORDER BY min(created_at);
```

Who has collected the flask at the palace (2026-10-30: «🩸 Взяти флягу» makes an EMPTY row, so a row is a flask
and `total > 0` is a player who brought blood — the board and the finale read only the latter):

```sql
SELECT count(*) AS flasks, count(*) FILTER (WHERE total > 0) AS with_blood
FROM event_blood WHERE event_id = 'veles_night_2026';
```

Who is inside right now, how deep, and what this descent has poured:

```sql
SELECT u.nickname, e.manor_depth, e.manor_run_blood, e.combat_enemy_id, e.updated_at
FROM exploration_state e JOIN users u ON u.id = e.user_id
WHERE e.manor_event_id IS NOT NULL;
```

The manor's fights in `fight_log` — their `enemy_id` is `event:veles_night_2026:<bat|rat>:<level>`, their
`depth_km` the entrance km (5):

```sql
SELECT split_part(enemy_id, ':', 3) AS creature, outcome, count(*), round(avg(rounds), 1) AS rounds
FROM fight_log WHERE enemy_id LIKE 'event:veles_night_2026:%'
GROUP BY 1, 2 ORDER BY 1, 2;
```

**Reading traps:** a fight that outlasts the 18:00 close pays no blood (the gate shut at the hour the finale
names), so the board at 18:00 is the final one. A player still inside at the close is walked out at their
next tap, not by the watchman.


## Testing a holiday on the test bot (2026-12-20, «Зимові знамення»)

What moves with `events.json` + `/reload` (the test bot's checkout only, never production's): every window — `opensAt` /
`preludeAt`, `carols.startsAt` / `deer.startsAt`, `endsAt`, each notice's `at` / `until` — within the validator's order (parts inside
`opensAt ..< endsAt`, a cub window of ≥ 18 game days for `stageStarts` [2, 5, 17], a notice's `at < until`). Testing knobs:
`cub.findChance` must stay < 1 (0.99), `deer.walkChance` ≤ 1, `deer.trackChance` 0…1.
- **A cub stage is derived** (`EventCatalog.cubStage`): from `event_cubs.found_day` and TODAY's game day, both counted from the
  window's first game day. To see day N: `opensAt` = today − N at 12:00, `endsAt` = +19 days, and `found_day` = the window's first
  stamp (one `UPDATE event_cubs … WHERE event_id = 'christmas_2026' AND user_id = …`). Care again the same day: `fed_day` /
  `stroked_day` to NULL.
- **A notice goes once a player**: its marker in `event_notices` (`event_id`, `notice_id` — `snow` / `star` / `farewell`) is written
  before the push; delete it to see it again. The farewell settles the carols (`CarolService.closeHoliday`) and prints the 🌟 total.
- **The real clock only:** the 12:00 lines (the cub's, its stage's), care once a game day, carols 3 a game day, the deer never on the
  day's first active walk (`event_deer.first_walk_id`).
- After the test: `git checkout -- content/data/events.json` and `/reload` — a test file left in place sends its farewell on its date.
- **2026-12-20 03:53 the Pi rebooted** and the test bot came back STOPPED (never `pm2 save`d). Before its next `git pull`, set aside the
  local `events.json` (`git stash`): `fdbb21b` changed the file, and `--ff-only` refuses over a local edit of it.

## «Зимові знамення» on production — the opening read (2026-12-20)

Opened at 12:00 by the 11:47 restart (`2496b2a`); the deer from the 17:02 restart (`fdbb21b` — its build began 17:00:16, so it missed
17:00 on the clock and was open at once with the new dates). Read-only, through the server's `psql` (the zlatnyk recipe above):

    SELECT notice_id, count(*) FROM event_notices WHERE event_id = 'christmas_2026' GROUP BY notice_id;
    SELECT (SELECT count(*) FROM event_cubs) AS cubs, (SELECT count(*) FROM event_deer) AS deer_rows;

- **12:01:32** — `snow` marked for 100; the log 52 × 403 «bot was blocked» (most likely two messages to each blocked chat at 12:00 — the
  notice and the new-day line; not traced per chat), nothing else. **17:03:45** — `snow` 103, `deer` 103; 40 cubs found; 11 deer rows drawn (a row is drawn at the
  first read of a game day, so it counts players who walked or read since 17:02, not meetings).
- A marker is written BEFORE the push, so a marker is "sent", not "read": a blocked chat still gets its marker.

## The carols' first evening (24.12, read-only)

    SELECT status, count(*), count(DISTINCT caroler_id), count(DISTINCT host_id) FROM event_carols GROUP BY status;
    SELECT count(*), count(*) FILTER (WHERE portions > 0) FROM event_windows;
    SELECT slot_index, plot_type, tier, carol_bonus, carol_bonus_second FROM plots WHERE user_id = '…' ORDER BY slot_index;

- **19:03, two hours in:** the star's notice marked for 137; 38 windows lit at least once, 25 shining; **92 carols sung by 37 carolers under 36 hosts**, 10 dropped (a turn-back, or
  a window gone on the way). At 17:42 it was 26 windows and 56 carols. No error of the carols' own in the log; three cut connections to Telegram at 17:27–17:28.
- **«Мені заколядували, а приросту немає» (RensomUA, 17:42)** — the bonus was there, 8 🪨 + 4 🟤 on two mines and 9 🪵 on a sawmill; the LIST of plots did not print it, only the
  plot's card. `c1ee777` prints it in both, live since 2026-12-25 21:46. The third query above answers such a question in one read.

## The players' post of the 12-19/20 changes — for `/news` (written 2026-12-20, NOT sent yet)

Built from production's own texts (`git show 2141adb:Localizations/uk.json` against the tree, every key) and every commit's code since
`2141adb`, in the 12-17 post's format; ≈ 3,000 UTF-16 units — one message. Send it after the owner's phone look at the widened screens
(drop the «📱» section if a label is still cut). The holiday and the developer's commands are left out on purpose.

    **📦 Викласти на склад одразу після походу**

    Коли ви повертаєтеся додому з 🏃 Розвідки чи 🏕 Експедиції, під списком «Принесено:» тепер є кнопка «📦 Викласти на склад». Вона кладе на склад саме те, що ви принесли, а решта сумки лишається, як була. Якщо щось із принесеного ви вже з'їли чи продали, на склад піде лише те, що лишилося. Кнопка з'являється й після смерті під Сонною настоянкою: тоді сумка теж повертається додому. Працює вона, коли ви в маєтку.

    **🍴 Удома їжа береться й зі складу**

    У маєтку на картці їжі в сумці кнопки «🍴 До повної снаги (N)» і «🍴 Зʼїсти всі (N)» тепер рахують і склад: спершу їжа береться з сумки, потім зі складу. На картці видно, скільки цієї їжі лежить на складі. Одна порція через «🍴 Зʼїсти», як і раніше, береться з сумки. Про це сказано й у Довіднику, в розділі про склад.

    **📱 Кнопки більше не обрізаються**

    Telegram робить кнопки під повідомленням не ширшими за сам текст, тож під коротким текстом довгі назви кнопок обрізалися: замість «🌰 Лісові горіхи × 12» видно було «🌰 Лісові го…». Тепер повідомлення з кнопками стають такими широкими, як потрібно їхнім кнопкам, і назви видно повністю — у сумці, на базарі, у сховищі гільдії та в інших місцях.

    **📌 Рецепти лишаються в нотатнику**

    Закріплений рецепт — страва, річ із майстерні чи настоянка Ворожки — більше не зникає з нотатника, щойно ви його приготували. Він лишається, доки ви самі його не приберете: «❌» у нотатнику або «📌 Прибрати з нотатника» на картці рецепта. Закріпити можна, як і раніше, до трьох.

    👤 Профіль → 📓 Нотатник → 📌 Рецепти

    **💼 Нове замовлення в Крамаря**

    🥔 «Мішок картоплі»: принесіть Крамареві 3 картоплини — і отримаєте срібло. Це замовлення може трапитися вже з 1-го рівня. А «Оптовий день» відтепер дають лише з 13-го рівня. Хто вже взяв його раніше, може здати як завжди.

    **🦵 Без трьох спотикань поспіль**

    У лісі ви більше не перечіпаєтеся тричі поспіль: після двох спотикань (взимку — двох падінь на кризі) наступний крок обходиться без них. Так само і в 🏕 Експедиції.

    **🏆 Клас у рейтингах**

    У всіх рейтингах і в «Найкращих бійцях» Ристалища перед іменем гравця тепер видно його клас: «🥇 🏹 Нік — 11».

    👤 Профіль → 📓 Нотатник → 🏆 Рейтинги

    **👥 Усі ваші друзі**

    У «Запросити друзів» тепер видно всіх запрошених друзів, а не лише перших: нові згори, по двадцять на сторінку, зі стрілками під списком.

    ⚙️ Налаштування → 👥 Запросити друзів

    **📖 Довідник по сторінках**

    Довгі розділи Довідника розбито на сторінки зі стрілками: «🐾 Звірі» — за смугами лісу по 10 км, «🏡 Рівні маєтку» — по п'ять рівнів. Між записами тепер порожній рядок, тож читати легше.

    ⚙️ Налаштування → 📖 Довідник (або /help)

    **🔧 Дрібниці**

    У 👤 Профілі під златниками видно, скільки у вас 🧭 Компасів, якщо вони є.

    Якщо в Канцелярії не вистачає златників, гра підкаже, де їх узяти: ⚙️ Налаштування → 💛 Донат.

    «📦 Викласти все» на складі тепер пише правильно: «Викладено 1 одиницю» замість «1 одиниць».

    Посилання на чат гри під столицею тепер має значок: «💬 Чат гри».

## The players' post of the guild's house (written 2026-12-29; the release is live since 21:19 that day; a `/news` went out at 21:22, 114 of 165 delivered; the owner sent it, so its exact text was not read back)

Everything since `ec357d6`, the commit read off the server that day: production's own texts against the tree, and each commit (`e01bdce` · `bc02303` · `d56584b` · `8357e92` ·
`71ad448` · `e771ac0` · `ec83716` · `db02234`). ≈ 2,600 UTF-16 units, one message. **The tarot's odds are left out**: the owner wants nothing of the pass over luck told in the guide, and the post
says it no more than the guide does; he was told so. The thanks by a tag needs `ArtaniaChat` restarted as well as the game.

    **🏰 Дім гільдії**

    Заснувати гільдію або вступити в неї на запрошення можна з 10-го рівня. Раніше засновували лише з 30-го. Заснування коштує 3000 🪙.

    У кожної гільдії є дім у столиці, і будують його всі разом. Матеріали й срібло складають в одну купу, із сумки чи воза. Забрати покладене назад не можна. Коли все зібрано, новий рівень зводить Ватажок або Хорунжий.

    1 рівень — 12 гравців, сховище на 1000
    2 рівень — 14 гравців, сховище на 1200, 🍲 Трапезна
    3 рівень — 16 гравців, сховище на 1400, 📜 Дошка справ
    4 рівень — 18 гравців, сховище на 1600
    5 рівень — 20 гравців, сховище на 1800

    **🍲 Трапезна.** Хто підійшов до порожнього казана, обирає страву, яку вміє готувати сам. Продукти складають усі, і виходить 10 порцій. Кожен насипає собі в сумку порцію за порцією, скільки хоче: таку їжу можна взяти в похід або додому. Тож сильніші гравці можуть нагодувати менш досвідчених.

    **📜 Дошка справ.** Щотижня гільдія має три спільні справи: перемоги над звірами, кілометри в лісі та щоденні замовлення. За кожну виконану справу 50 🪙 отримує кожен, хто зробив хоча б половину своєї частки. Новий тиждень починається в понеділок о 12:00.

    **🐺 Герб і скорочення.** Їх засновник обирає один раз. Герб — будь-яке одне емодзі, скорочення — три літери. Двох однакових не буває. Скорочення видно в рейтингах перед ніком кожного учасника: «🥇 🏹 [ВВК] Нік — 11».

    **👑 Звання.** Гільдію веде Ватажок. Він може призначити двох Хорунжих: вони запрошують гравців і беруть речі зі сховища. Решта учасників — Ратники й Ратниці. За потреби Ватажок може передати гільдію іншому.

    🏛 Столиця → 👑 Замкова → 🏰 Гільдії

    **🐾 Звірі по всьому лісі**

    Звірі більше не зникають, щойно ви пройшли їхні кілометри: кожен може трапитися й далі вглиб. Наприклад, на 20-му кілометрі, крім зубра, можна зустріти гадюку, беркута, кабана, лисицю, лося чи оленя-рогача. Але трапляються вони рідше, ніж ті, хто там удома.

    Це ті самі звірі: їхня сила, досвід і здобич не змінилися. Раніше за свій перший кілометр ніхто не з'явиться, а на перших 4 кілометрах усе лишилося, як було. Те саме діє і в 🏕 Експедиції.

    **🏆 Рейтинги**

    З'явилася нова дошка — 🏰 Гільдії. А в кожному рейтингу тепер видно перші 50 місць. Якщо ви нижче, своє місце ви, як і раніше, побачите під списком.

    👤 Профіль → 📓 Нотатник → 🏆 Рейтинги

    **🤝 Подяка в чаті гравців**

    Щоб подякувати гравцеві, тепер досить його тегнути: «@нік дякую за залізо!» — і він отримає +1 подяку. Відповідь «дякую» на повідомлення працює, як і раніше. Скільки у вас подяк, видно на картці: напишіть у чаті «картка».

    **🔧 Дрібниці**

    Довідник оновлено: розділи про гільдії та звірів.

    ⚙️ Налаштування → 📖 Довідник (або /help)

## The guild's vault and treasury, a text of its own for the players (written 2026-12-29, not sent when written)

The owner asked for it apart from the post. Read off the code: stackables alone, anyone puts in, the leader and the officers take out, no cap on the silver, nothing goes from the vault into
the building by itself.

    **🏦 Сховище гільдії**

    Це спільний склад гільдії. Туди можна покласти матеріали, їжу, настоянки й трофеї. Зброю та броню сховище не приймає.

    **Покласти може кожен.** Речі беруться із сумки, а якщо ви приїхали з возом, то й з воза.

    **Взяти можуть лише Ватажок і Хорунжі.** Якщо вам щось потрібно, попросіть їх.

    **Місце росте разом із домом:** 1000 на 1-му рівні, далі 1200, 1400, 1600 і 1800 на 5-му.

    Сюди ж повертаються продукти, якщо Ватажок або Хорунжий скасує казан у Трапезній.

    **🪙 Скарбниця гільдії**

    Це спільне срібло, і його кількість не обмежена. Скільки там зараз, видно на головному екрані гільдії.

    **Покласти може кожен,** скільки захоче.

    **Взяти можуть лише Ватажок і Хорунжі.** Вони ж можуть одразу докласти срібло зі скарбниці в будову дому: 🏰 Дім → 🪙 Зі скарбниці.

    **❗ Варто знати**

    Матеріали зі сховища самі в будову не йдуть. Щоб вкласти їх у дім, Ватажок або Хорунжий має спершу взяти їх, а потім покласти в будову.

    Якщо ви вийдете з гільдії, усе, що ви поклали, лишиться їй. А якщо гільдію розпустять, сховище і скарбниця зникнуть назавжди.

    Тож обирайте Хорунжих, яким довіряєте.

    🏛 Столиця → 👑 Замкова → 🏰 Гільдії → 🏦 Сховище або 🪙 Скарбниця

## The players' post of the 12-25 release (written 2026-12-25; a `/news` went out at 21:48, 110 of 154 delivered; the owner sent it, so its exact text was not read back)

Everything since `0400b2a`, read off production's own texts and each commit (`c1ee777` · `7c6e228` · `d0a7d67` · `a0e835e` · `572dbf8` · `662ff1e`). The two cuts name what was before,
as the 12-24 post did for the tincture. The holiday's section goes out only while the holiday runs (to 8.01 12:00).

    **📖 Досвід за слабших звірів**

    Звір, набагато слабший за вас, тепер дає менше досвіду. Різниця до 5 рівнів його не зменшує, а кожен рівень понад це забирає 5%. Менше ніж 70% від повного не буде.

    Наприклад, олень-рогач дає повні 210 досвіду до вашого 12-го рівня включно, 179 на 15-му і 158 на 17-му. Звірі, близькі до вас за рівнем або сильніші, як і раніше, платять повністю, тож ходити глибше тепер вигідніше.

    Гравців 1–6 рівнів це не стосується. Те саме правило діє і в 🏕 Експедиції.

    **🥩 Здобич із великих звірів**

    **М'ясо:** лось, олень-рогач, зубр, вепр-сікач, дикий ведмідь і тур дають 1 або 2 шматки з шансом 60%. Раніше було 2 шматки з шансом 80–85%.

    **Шкура:** з лося й усіх глибших звірів випадає з шансом 40%. Раніше було 70–90%.

    Кабан і лисиця дають стільки ж, як раніше. Трофеї теж без змін.

    **🔥 Вогнище мисливця**

    Старий мисливець у зимовому лісі тепер не лише смажить м'ясо, а й пече картоплю. Жару вистачає на 3 порції разом: можна засмажити лише м'ясо, спекти лише картоплю або взяти і те, і те. Раніше було 2 порції і тільки м'ясо.

    Вогнище трапляється в 🏃 Розвідці. Воно чекає, доки ви не зробите наступний крок.

    **🎄 Зимові знамення**

    **🎶 Коляда на ділянках:** скільки додали колядники, тепер видно одразу в списку ділянок, наприклад «🎶 +8». Відкривати кожну ділянку вже не треба.

    **🕯 Вікно:** коли за день у вас заколядували тричі, засвітити його знову можна після 12:00.

    **🦌 Чудесний олень:** його сліди на снігу тепер трапляються частіше, тож легше зрозуміти, що він десь поруч. Сам олень виходить так само часто, як раніше.

    **🔧 Дрібниці**

    Довідник оновлено: правило досвіду є в розділі 👤 Персонаж → ✨ Рівні, а біля кожного звіра вказано його повний досвід.

    ⚙️ Налаштування → 📖 Довідник (або /help)

## The players' post of the 12-24 release (written 2026-12-24; a `/news` went out at 15:04, 90 of 130 delivered; the owner sent it, so its exact text was not read back)

The nine changes of 12-23 in the standing format, ≈ 2,500 UTF-16 units. The carols are left out on purpose: the star's notice tells them at 17:00. It names
the weaker tincture plainly, because the 12-23 post promised the hour.

    **🔥 Майстер плавить руду**

    Тепер залізо можна здобути й без власної Майстерні: Майстер переплавить вашу руду. За один 🔩 Шматок заліза він бере 4 🟤 руди і 10 🪙, брус не потрібен. Можна виплавити один шматок або одразу все, на що вистачить руди й срібла.

    Руду він бере із сумки, а якщо ви приїхали з возом, то й з воза. Замовлення «Виплавка» й указ «Руки майстра», як і раніше, рахують лише плавку у вашій Майстерні.

    🏛 Столиця → 🏘 Поділ → 🛠 Майстер → 🔥 Виплавити залізо

    **🎓 Урок плавлення**

    Коли маєток доросте до 3-го рівня й відкриється Майстерня, плавити руду в ній навчить Майстер. Урок коштує 4 🟤, 2 🪵 і 30 🪙, а виплавлений шматок лишається вам.

    Якщо Майстерня у вас уже є, урок не потрібен: ви вже вмієте.

    **🛠 Ремонт удвічі дешевший**

    Полагодити броню й зброю в Майстра тепер коштує вдвічі менше. Наприклад, 30 очок міцності на жилеті лісника — 45 🪙 замість 90, а на зброї — 15 🪙 замість 30.

    **💸 Ворожка купує трави й трофеї**

    Зайве більше не доведеться викидати. Ось скільки вона платить за штуку:

    🌿 Чебрець — 5 🪙 · 🌼 Звіробій — 7 · 🌱 Полин — 10 · 🌸 Сон-трава — 20
    💧 Отрута — 8 🪙 · 🦷 Ікло — 8 · 🪶 Перо — 10 · 📯 Ріг — 12 · 🐾 Кіготь — 14

    Назад вона нічого не продає, тому перепитає, навіть якщо річ одна.

    🏛 Столиця → 🏘 Поділ → 🔮 Ворожка → 💸 Продати

    **🧪 Міцна настоянка чебрецю стала слабшою**

    Тепер вона дає 25% шанс не витратити снагу і діє 30 хвилин. Раніше було 50% на годину. +30% снаги одразу, рецепт і ціна лишилися такими самими, і з картою вона, як і раніше, діє разом. Якщо ви випили її до оновлення, вона додіє по-старому.

    **🏃 Звіт розвідки**

    Після походу в 🏃 Розвідку ви тепер отримуєте такий самий звіт, як після 🏕 Експедиції: найбільша глибина, здоров'я і снага до й після, досвід, срібло, усі події, що ви з'їли та що принесли. Звіт приходить і після смерті.

    **⚔️ П'ять ліг на Ристалищі**

    Новак → Боєць (від 900 Честі) → Вартовий (від 1100) → Гвардієць (від 1300) → Воєвода (від 1500).

    Ваша Честь лишилася такою, як була. Новий боєць починає з 1000, тож перша поразка вже не скине його до Новака.

    **🐺 Вовченя нагадає про себе**

    У 🏠 Домі біля його імені видно, що ще треба зробити сьогодні: 🥩 — нагодувати, 🤍 — погладити. А повідомлення о 12:00 скаже, що воно голодне й скучило.

    🏰 Маєток → 🏠 Дім → 🐺 Вовченя

    **🔧 Дрібниці**

    Посилання на 💬 Чат гри тепер є і на Замковій та Подолі, у Шинку, на Базарі й у повідомленні про перезапуск.

    Довідник оновлено: плавка, ціни ремонту, Ворожка й ліги.

    ⚙️ Налаштування → 📖 Довідник (або /help)

## The players' post of the 12-23 release (written 2026-12-23; a `/news` went out at 11:35, 90 of 127 delivered)

In the standing format: rendered markdown between two rules, never a code block — a bold emoji heading a change, short «ви» paragraphs, bold
leads for the items inside one, the path under it, «🔧 Дрібниці» last. The owner sent the news himself, so its exact text was not read back.

    **🍞 Королівський пайок**

    Доки ваш маєток 1 або 2 рівня, Корона ділиться з вами хлібом, і снаги йде менше: крок у лісі й атака коштують 1 замість 2, втеча — 2 замість 3, а для Мага — 3 замість 5. Захист, як і раніше, коштує 1.

    Робити нічого не треба: якщо у вас такий маєток, пайок уже діє. З 3-м рівнем маєтку він закінчується, далі земля годує вас сама.

    **🍀 Шанс не витратити снагу**

    Карти й настоянка, що бережуть снагу, тепер працюють інакше.

    🔮 **Колісниця і Повішений: 50% шанс, що дія не забере снаги.** Це стосується кроку, атаки, захисту, прийому та втечі.

    🧪 **Міцна настоянка чебрецю: такий самий шанс на годину.** Тепер вона діє разом із картою: з обома в середньому йде лише чверть снаги. Раніше друга економія майже нічого не додавала.

    😈 **Диявол — навпаки: 50% шанс, що дія забере вдвічі більше.** Настоянка рятує й від нього.

    Коли пощастило, біля снаги видно (−0): «🍖 53/110 (−0)». А коли Диявол узяв своє — (−4).

    **🪄 Дешевші прийоми**

    Прийоми тепер коштують однаково для всіх класів: атакувальний — 3 снаги, захисний — 2, супер — 3. Раніше було від 3 до 5, а найдорожче платив Маг.

    **🐺 Вовченя росте швидше**

    Вовченя, знайдене 20 грудня, стане підлітком уже 25 грудня о 12:00, а не 29-го. Знайдені пізніше теж подорослішають раніше. Підліток їсть 2 🥩 на день замість 3.

    Підліток раз за похід у 🏃 Розвідці може прогнати звіра: у бою з'явиться кнопка «🐺 Прожени!». Відтепер за це ви отримуєте чверть досвіду, який дав би цей звір. Наприклад, за лося — 40.

    🏰 Маєток → 🏠 Дім → 🐺 Вовченя

    **🦌 Олень із золотими рогами**

    Зустріти його вперше за день тепер легше. Перший похід дня, як і раніше, минає без нього.

    **❤️ Відпочинок у маєтку**

    Здоров'я в маєтку тепер відновлюється з нуля до повного за 15 хвилин замість 10. У 👤 Профілі видно, скільки лишилося чекати.

    **🔧 Дрібниці**

    Якщо снага на нулі, а готова їжа у вас є, маєток підкаже, де її взяти: у сумці чи на складі.

    На кілометрах, які ви за один похід уже пройшли двічі, знахідок тепер менше. Звичайного походу туди й назад це не змінює.

    Довідник оновлено: ціни снаги, пайок і шанс описано в розділі «🍖 Снага».

    ⚙️ Налаштування → 📖 Довідник (або /help)
