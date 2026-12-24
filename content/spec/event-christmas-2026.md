# Content spec — «Зимові знамення» (the 2026 Christmas event; «Три знаки зими» until 2026-12-06), part 1: the wolf cub and the holiday's frame

**OPEN on production since 2026-12-20 12:00** (the 11:47 restart, `2496b2a`: the ❄️ notice to 103 by 17:03, 40 cubs found by then).

**LIVE since the move of 2026-12-15 19:58** (`@artania_gamebot` on a Hetzner server, a fresh database); part 1 was to open Fri 18.12 12:00 — never walked in Telegram before it.

**DATES SET 2026-12-20 on the owner's word** (the start moved to «20.12 на 12:00», then «всі дати здвинути на 2 дні, включно з
закінченням», with «Святвечір» kept on its evening — a quiz of three): opens **Sun 20.12 12:00**, part 2 **Thu 24.12 17:00** as designed,
closes **Fri 8.01 12:00**. The holiday keeps its **19 game days** (20.12 … 7.01), so `cub.stageStarts` [2, 9, 17] stood (the teen on day 5 since 2026-12-22) and every cub day
below is **two later** than the prose that follows was written with (a cub found on the first day: puppy 22.12, teen 29.12, young wolf
6.01); part 2 runs **15 game days** (24.12 … 7.01), not 13. No copy names 6.01; «Святвечір» stays true. `/reload`, no restart.
Not shown: the whole shift (part 2 on 26.12 under «Святвечір») and a 17-day holiday to 6.01 with the cub squeezed to [2, 8, 15].

**THE CUB GROWS SOONER, 2026-12-22 on the owner's word:** a cub found on the first day is a teen on **25.12 12:00** (29.12 before) —
`cub.stageStarts` **[2, 5, 17]** — and eats **1 / 2 / 2 / 3** 🥩 by stage (1 / 2 / 3 / 3), 38 for the whole holiday (46). The stage is
derived, so cubs already found move with it. LIVE since the 2026-12-23 11:34 restart, before the first teens' 12:00 line. The chase-off comes with the teen, so it runs 14 days for a first-day cub (10 before). What one chase is worth, on the live walks of
72 h, spent on the walk's costliest beast: 11–17% of a bar and a fifth to two fifths of the HP a walk loses, for 12–34% of its XP; a player
who walks on with that HP gains about 11–17% XP, one who goes home loses it. **It pays 25% of the kill's XP** (`cub.chaseXpShare`, the owner: so its use is plain —
«📖 +40 досвіду» under «Бій скінчено.»; Swift, a restart), 3–9% on top of a walk. Shown and not taken: 50%, which gives a newcomer 80–105 XP
for walking deep; the whole, which beats fighting; words alone.

**POSTPONED 2026-12-17 23:5x on the owner's word** («Відміняємо старт івенту на завтра, дату та час я напишу пізніше»): every date of the event moved one year on as a PLACEHOLDER (opens 2027-12-18 12:00, part 2 2027-12-24 17:00, closes 2028-01-06 12:00) so nothing starts; the owner names the real dates later, and every date is set anew then — part 2's «Святвечір» copy and the 6.01 farewell are tied to the calendar.

**Status: SIGNED OFF («Так на специфікацію», 2026-12-03), §7's own decisions and the young wolf's new lines (В15–В17)
included. BUILT the same day with part 2, audited and committed 2026-12-04 (the fixes: part 2 §4.11–16): schema v35, 729 tests, `validate --strict` clean, the
digest's `records` moved alone. The pictures are all in since 2026-12-06 (§10); nothing is deployed.** Every rule below was decided by
the owner in quizzes on 2026-11-29 → 12-03; the record of each round is the auto-memory
`project-christmas-event-2026`, and the session transcript `36eaa169-5317-4684-ae7f-73315a44f0a6` holds the
played samples. §2 lists the decisions, §4 is how it plays, §6 the agreed Ukrainian copy (the English is a
working translation, not approved), §7 what the build must respect, §9 what the build decided on its own. The tables in
§5 are printed by `roi-content spec events --event christmas_2026`.

**Scope.** The holiday has three parts. This spec is **part 1: the frame and the wolf cub (E)**, which must ship
before **Fri 18.12, 12:00**. **Part 2 — the carolers (C) and the wondrous deer (B)** — is decided too (the same
auto-memory, copy К1–К19 and О1–О18) and gets its own spec; it must ship before **Thu 24.12, 17:00**, and it
brings the finale (§4.8), which needs the deer.

---

## 1. What was asked

The owner, 2026-11-29: a Christmas / New Year event of two to four weeks with «нові механіки, а не ті, які були
використані у геловінському івенті», «близьким до лору гри». Eleven variants were offered; the owner picked three —
**B «Чудесний олень»**, **C «Колядники»**, **E «Вовченя»** — and the combination «Три знаки зими» (a working
name): the fortune teller foretells three signs of the winter — healthy blood in the snow (the cub), light in every
house (the carols), the deer in the Пуща — and if all three come true, the fever will retreat.

**The cub's lore** (`content/lore.md`): the wolf is both the Crown's old totem and the Blight's symbol. A healthy cub
born out of season (wolves whelp in spring) beside a she-wolf frozen in the first heavy snow is the sign that the
Сказ is not forever. Nothing is cured — the cub is born healthy — so GDD §10's «cure a rabid animal» is not used and
the lore's «patients past saving» stands.

## 2. Decided (the owner, 2026-11-29 → 12-03)

1. **Every player gets a cub.** It is found in the forest, never handed out. Shown and not taken: a rare find on a
   step (not everyone would find one; the pumpkin's shape), the fortune teller handing it out.
2. **Where (reworked 12-03): on any step of an active walk that lands on km 1–5, going out OR coming back**, with a
   **13%** chance a step, and **guaranteed** on the walk's step that lands on km 1 heading home if it has not come
   yet. Passed by, it may come again on a later step of the same walk. Shown and not taken: a chance without the
   guarantee, one random km and direction per walk. (Before 12-03: the first step of the first walk.)
3. **No name and no sex choice (12-03): the cub is always male.** The game calls it «Вовченя», and «Вовк» from the
   young-wolf stage. Shown and not taken: a typed name, a name from a list. (The sex choice was dropped on 12-03.)
4. **It lives at the manor**, a button in «🏠 Дім» opening its own card with a picture per stage.
5. **Four stages: blind → puppy → teen → young wolf. Growth is NOT tied to care** («вовченя виросте все одно»).
   **2026-12-06, the owner: the first stage is NOT blind — just little** («На першій стадії вовченя не повинно бути сліпим, просто
   маленьким»): В3, В4, В10 and В12's first line re-worded by quiz (marked *(12-06)* in §6); В10's teen and wolf lines followed the same night, to fit the owner's pictures (both playing); the code keeps the key `blind` (and the
   file `cub_blind.jpg`), which no player reads.
6. **Each cub keeps its own schedule (12-03), the same rule for everyone:** the days from its find to the finale are
   split **proportionally** to the full holiday. A cub found on 18.12 is a puppy on 20.12, a teen on 27.12 and a young
   wolf on 4.01. Shown and not taken: equal quarters; the shortened schedule for newly registered players only; the
   calendar for everyone (the 12-03 morning decision this replaces).
7. **A cub found with fewer than four days left skips its first stages** (3.01: puppy, teen, wolf; 4.01: teen, wolf;
   5.01: wolf). Shown and not taken: stages by the hour; no cub from 3.01.
8. **Care is for the light, not the growth.** Once a game day the player may **feed** it (1 / 2 / 3 / 3 🥩, since 2026-12-22 1 / 2 / 2 / 3, raw meat
   by stage: blind / puppy / teen / young wolf) and **stroke** it. Each adds 1 to «🤍 Турбота». Shown and not
   taken: two feedings a day, portions 1/1/2; stroking as a gate on the day's growth.
9. **The reminder is a line in the 12:00 new-day message** — no message of its own. Shown and not taken: a separate
   evening reminder, none. **Amended 2026-12-23, the owner:** the line says the cub is hungry and misses the player (В2a), and the cub's
   button in «🏠 Дім» wears what today's care still waits for (В9, §4.2) — on that button alone. Shown and not taken: the same mark on
   the «🏠 Дім» button too; an evening push at 20:00 to those who have not fed it (a marker column, a migration).
10. **In the forest it never fights.** From the puppy stage it walks with the player (lines only). **From the teen
    stage it chases a beast out of a fight once a walk.** Shown and not taken: bringing a find (dropped by the
    owner), the chase-off from the young-wolf stage (moved to the teen's).
11. **The 🏕 run: the cub stays home.** It is not met there and does nothing there.
12. **A death never touches it** — it is not an item in the bag.
13. **The finale (6.01, 12:00): the wolf ALWAYS leaves** with the deer into the Пуща — no «keep» choice, so no
    permanent pet comes of this event. «🤍 Турбота» turns into **🌟 світло, one for one**. A player who shot the
    deer sees the wolf leave alone, and the light still lands. Shown and not taken: a keep / release choice.
14. **One 🌟 total for the whole holiday** — the cub's, the carols' and the deer's — against the finale's
    thresholds, which **the owner sets later** (do not propose numbers).
15. **Copy:** В1–В18 agreed on 12-03, with the cuts of that day (§6). Speech is set in «…», never „…“.

## 3. The schedule (Kyiv time)

| when | what |
|---|---|
| Sun 20.12, 12:00 *(18.12 as designed)* | The holiday opens. В1 goes to every player. Cubs can be found from now on |
| every day, 12:00 | The new-day message carries the cub's line (В2), and a stage line (В3) on that cub's stage days |
| Sun 20.12, 17:00 | *(part 2, since 2026-12-20 — the owner)* the deer begins, with a notice of its own («🦌 Мисливці з Пущі кажуть…») |
| Thu 24.12, 17:00 | *(part 2)* the star in the palace; the carols begin (the deer with them until 2026-12-20) |
| Fri 8.01, 12:00 *(6.01 as designed)* | *(part 2)* the finale: the deer takes the wolves; 🤍 → 🌟; the holiday closes |

A cub can be found while the holiday is open: 20.12 12:00 → 8.01 12:00 (18.12 → 6.01 as designed). The times live in `events.json`, so
`/reload` can move them; the text is Lingo and needs a restart (the house rule).

## 4. How it plays

### 4.1 The find

- **Where.** A step of an **active** walk that lands on km 1, 2, 3, 4 or 5 — going deeper or coming back — while the
  holiday is open and the player has no cub. Each such step rolls **13%**.
- **The guarantee.** The step that lands on km 1 heading home (the next is the door) brings the cub if nothing has
  yet. A walk that turns back at km 1 has no such step and may end without it; the next walk tries again.
- **What it replaces.** The cub IS the step's event, rolled before everything else (like the holiday pumpkin): no
  fight, no find on that step. The step card reads В4 (or В5, §4.3), and «🐾 Забрати додому» comes as a message of
  its own under it, as the winter meetings do.
- **Passed by.** The next step closes the button with В6, and the cub can come again on a later km-1–5 step of the
  same walk (the guarantee still stands). A death first: nothing found, the next walk tries again.
- **Taken.** One write makes the player's cub, stamped with the game day of the find (`GameDay.stamp`); the message
  answers В8. There is no further question (no sex, no name).
- **Never** in the 🏕 run, and never once the holiday is closed.

### 4.2 At the manor

- **«🐺 Вовченя»** (from the young wolf «🐺 Вовк») is a button in «🏠 Дім», beside the kitchen and the warehouse.
  Since 2026-12-23 it wears today's care after the name: **🥩** until the cub is fed (whatever meat is at hand — the card says how
  much), then **🤍** until it is stroked, nothing once both are done; back at 12:00 (`CubMath.careMark`). Never a ✅: that mark means
  «everything for it is in hand» (`ReadyMark`).
- **The card** swaps the estate message's picture in place for the cub's stage picture (the room-art rule) and reads
  the stage's heading and line (В10), «🤍 Турбота: N», today's care (В11) and the buttons. «🔙 Назад» returns to «🏠 Дім»
  and its picture.

### 4.3 The stages — each cub's own schedule

- The holiday's days are the game days 20.12 … 7.01 (18.12 … 5.01 as designed): **19 days**. In the full holiday the stages start on days
  0 / 2 / 5 / 17 (blind 20.12, puppy 22.12, teen 25.12, young wolf 6.01; the teen on day 9, 29.12, until 2026-12-22).
- A cub found on day **F** has **R = 19 − F** days, the find's day included. Its puppy, teen and young-wolf stages start
  **round(R × 2/19)**, **round(R × 5/19)** and **round(R × 17/19)** days after the find — each stage at least one day,
  each start after the last, the young wolf no later than the last day. A stage changes at 12:00.
- **With R ≥ 4 the cub is found blind** (text В4). **With R < 4** it skips stages from the start: R = 3 — puppy, teen,
  wolf; R = 2 — teen, wolf; R = 1 — wolf; it is found already grown (text В5).
- The stage is DERIVED from the find day and today — never stored — by one function, asked by the card, the 12:00
  line, the forest and the spec generator.

### 4.4 Care and «🤍 Турбота»

- **Feed** — once a game day: the stage's portion of 🥩 Сире м'ясо (1 / 2 / 2 / 3), taken from the bag first, then
  the warehouse (an estate service draws on both). +1 🤍. The card shows the portion as a `RequirementLine`
  («✅ 2× 🥩 Сире м'ясо (5/2)»); short of meat, the tap answers the shortage modal and nothing changes.
- **Stroke** — once a game day, free. +1 🤍.
- **The day** is the game day (12:00 Kyiv). A missed day only misses its 🤍; growth does not care.
- **The most:** 2 🤍 a day. A cub found on the first day (20.12) and cared for daily gives **38 🤍** for **38 🥩**.
- **A double tap pays once:** each button carries the game day it was drawn for, and a tap that finds the day
  already done, or another day, redraws the card and takes nothing (the house rule).

### 4.5 The 12:00 line

While the holiday is open, the new-day message (the one every player already gets at 12:00) carries one cub line:
В2a for a player with a cub, В2b for one still without. On the day a cub's stage changes, its stage line (В3) is
added. No other message is sent. Since 2026-12-23 В2a says the cub is hungry, so it is left out for a cub already fed that game day:
the sweep runs once a minute, and a player can be quicker than it at 12:00.

### 4.6 In the forest

- **From the puppy stage** the cub walks with the player on **active** walks: a line at the forest edge (В14) and,
  on about **one step in five**, a line under the step (В15). Lines only; nothing changes.
- **From the teen stage: the chase-off.** In a forest fight, while it has not been used on this walk, the fight's
  keyboard carries «🐺 Прожени!». The tap is free and **ends the fight**: the beast runs (В16). **A quarter of the
  kill's XP since 2026-12-22** (`cub.chaseXpShare` 0.25; none before), no loot, no wear. The HP and Vigor already spent stay spent. It is not a kill: no job, decree or board
  counter ticks. It works on any round, once a walk. In the deer's fight (part 2) it saves the deer.
- **Not** in the registration fight, the training dummy, the arena, or a holiday manor.

### 4.7 Death and the 🏕 run

- A death takes the bag by the usual rule and never the cub. From the puppy stage the death screen carries В17.
- The 🏕 run: the cub stays home; no find, no lines, no chase-off.

### 4.8 The finale — ships with part 2

At 6.01 12:00 every cub's «🤍 Турбота» becomes 🌟 світло one for one, added to the player's holiday total, and the
player reads В18 (the deer takes the wolf), О18 (the player shot the deer: the wolf leaves alone) or О17 (no cub).
With 🤍 0 the farewell ends «…не озирнувшись.» and there is no 🌟 line. The light's ledger, the thresholds and the
prizes come with part 2; part 1 must keep everything they need (the find day and the 🤍 count).

### 4.9 What does not change

Combat numbers, Vigor costs, the estate's regeneration, the death wipe, the 🏕 run, the forest's tables for every
step that is not the cub's (§4.1 takes the cub's 13% before the step's own roll, on km 1–5 only, and only until the
cub is found).

## 5. The numbers

Printed by `roi-content spec events --event christmas_2026` from the shipped data and `CubMath`, the bot's own
schedule. Days are game days (12:00 Kyiv); a stage starts at 12:00 of its day.

<!-- generated: swift run roi-content spec events --event christmas_2026 -->
**christmas_2026** — opens 2026-12-20T12:00:00+02:00 · closes 2027-01-08T12:00:00+02:00 · no manor

**The cub** — found on km 1–5 of an active walk, 13% a step, guaranteed on the step that lands on km 1 heading home. A walk to km 5 or deeper meets it going out in 50% of walks. A line under a step: 20%. The holiday's game days: 19, from 2026-12-20.

| found | days left | stage on finding | puppy | teen | young wolf |
|---|---|---|---|---|---|
| 20.12 | 19 | blind | 22.12 | 25.12 | 6.01 |
| 21.12 | 18 | blind | 23.12 | 26.12 | 6.01 |
| 22.12 | 17 | blind | 24.12 | 26.12 | 6.01 |
| 23.12 | 16 | blind | 25.12 | 27.12 | 6.01 |
| 24.12 | 15 | blind | 26.12 | 28.12 | 6.01 |
| 25.12 | 14 | blind | 26.12 | 29.12 | 7.01 |
| 26.12 | 13 | blind | 27.12 | 29.12 | 7.01 |
| 27.12 | 12 | blind | 28.12 | 30.12 | 7.01 |
| 28.12 | 11 | blind | 29.12 | 31.12 | 7.01 |
| 29.12 | 10 | blind | 30.12 | 1.01 | 7.01 |
| 30.12 | 9 | blind | 31.12 | 1.01 | 7.01 |
| 31.12 | 8 | blind | 1.01 | 2.01 | 7.01 |
| 1.01 | 7 | blind | 2.01 | 3.01 | 7.01 |
| 2.01 | 6 | blind | 3.01 | 4.01 | 7.01 |
| 3.01 | 5 | blind | 4.01 | 5.01 | 7.01 |
| 4.01 | 4 | blind | 5.01 | 6.01 | 7.01 |
| 5.01 | 3 | pup | found | 6.01 | 7.01 |
| 6.01 | 2 | teen | — | found | 7.01 |
| 7.01 | 1 | wolf | — | — | found |

**Care** — a feeding takes `food.raw_meat`: blind 1 · pup 2 · teen 2 · wolf 3; a feeding and a stroke a game day, 1 🤍 each. Found on day 0 and cared for daily: 38 🤍 for 38 of `food.raw_meat`.

**The chase-off** — from the teen stage, once a walk: the beast runs and pays 25% of its kill's XP, nothing else.

**The carols** — from 2026-12-24T17:00:00+02:00. A window: 3× `food.forest_nuts` + 3× `food.forest_berries` → 3 × `food.kutia`; it takes 3 carols a game day, a caroler makes 3. The road takes 30 s each way, on any mount. A carol lifts a plot 2 h of its production above capacity and pays 1 🌟 to the host at once, 1 🌟 + 1 kutia to the caroler at the carol too.

**The deer** — from 2026-12-20T17:00:00+02:00. Met without a fight, never on the game day's first active walk, then on 25% of walks (50% once left standing that day). A day's km: 2 … max(5, the deepest km banked), at most 20; one left standing stays out on its km until 12:00. Tracks, on the walks it is out on, under 42% of the steps without a fight while it is ahead: far beyond 5 km, near 2–5, close at 1. A bow: 5 🌟. A shot: `mat.golden_antler`, which the stranger of the winter sled buys for 100 🪙.
<!-- /generated -->

**The find, coming back** — with the guarantee on km 1 heading home, a walk to km 5 or deeper meets the cub on the way
back in the other half of walks; a walk that turns at km 3 meets it going out in 34% and coming back in 66%.
Raw meat today: the wild boar (km 6–10, 70%, one), the wild beasts from the moose on (km 12+, 80–85%, two), the
trader at 10 🪙. Vipers, eagles and every rabid beast drop none.

**The light** — the cub's ≤ 38 of a player's ≤ 223 🌟 for the holiday (the carols' 15 game days: ≤ 45 made + ≤ 45 under one's
window; the deer's 19 since 2026-12-20 — from the first evening — ≤ 95; before it ≤ 203, with 13 days as designed ≤ 181). The carols are capped by the windows lit; the thresholds are the owner's.

## 6. Copy

uk is the agreed copy (2026-12-03); en is a working translation. The leading emoji is prepended in Swift — Lingo drops
a `%{}` after a supplementary-plane emoji. `%{enemy}` stands after a dash, in the nominative. From the young-wolf
stage the noun is «Вовк» and a past tense is masculine; those lines are listed beside the cub's.

| # | when | uk | en |
|---|---|---|---|
| В1 | 18.12 12:00, a notice | ❄️ Уночі впав великий сніг — такого Артанія не бачила багато зим. *(«перший» cut 2026-12-20, the owner)*<br>Ворожка з Подолу шепче: «Шукайте в лісі знак — здорову кров у снігу. Неподалік від маєтку скажена вовчиця лишила по собі живе маля, без піни на писку. Маля, яке зігріли й нагодували, не забуває теплої руки». *(the second half added 2026-12-20, the owner: details of the find, the word «вовченя» left out; its last sentence made less direct the same morning — the first of five, not taken: «Старі кажуть: нагодоване маля добра не забуває.», «Хто дасть йому місце біля печі, тому цієї зими не буде самотньо.», «Голодне й змерзле, воно шукає, біля чиєї печі заснути.», «Цієї зими ліс щедрий не лише на сніг.»)* | ❄️ Heavy snow fell overnight — Artania has not seen the like in many winters.<br>The fortune teller of Podil whispers: "Look in the forest for a sign — healthy blood in the snow. Not far from the manor a rabid she-wolf has left behind a living little one, with no foam on its muzzle. A little one that was warmed and fed never forgets a warm hand." |
| В2a | 12:00 line, with a cub | 🐺 Вовченя чекає вас біля печі: голодне й скучило. · *young wolf:* 🐺 Вовк чекає вас біля печі: голодний і скучив. *(what follows the colon 2026-12-23)* | 🐺 The wolf cub is waiting for you by the stove: hungry, and it has missed you. · 🐺 The wolf is waiting for you by the stove: hungry, and he has missed you. |
| В2b | 12:00 line, no cub yet | 🐾 Знак у снігу досі чекає вас у лісі — десь неподалік від маєтку. | 🐾 The sign in the snow is still waiting for you in the forest — somewhere not far from the manor. |
| В3 | 12:00, puppy day | 🐺 Вовченя підросло й упевнено стоїть на лапах. Тепер воно ходитиме з вами до лісу. *(12-06)* | 🐺 The cub has grown and stands firmly on its paws. From now on it will come to the forest with you. |
| В3 | 12:00, teen day | 🐺 Вовченя витяглося: довгі лапи, перший хриплий гавкіт. Тепер воно може прогнати звіра — раз за прогулянку. | 🐺 The cub has shot up: long legs, a first hoarse bark. Now it can chase a beast away — once a walk. |
| В3 | 12:00, young-wolf day | 🐺 Біля печі тепер лежить не вовченя — молодий вовк. Дедалі частіше дивиться в бік Пущі. | 🐺 It is no cub lying by the stove now — it is a young wolf. More and more often he looks towards the Pushcha. |
| В4 | the find, found blind | 🐾 Під ялиною в заметі лежить скажена вовчиця — давно замерзла. А під її боком щось ворушиться: живе вовченя, маленьке й тепле *(12-06)*, без жодної піни на писку. | 🐾 Under a fir in a snowdrift lies a rabid she-wolf, long frozen. And something stirs against her side: a living cub, small and warm, without a fleck of foam on its muzzle. |
| В5 | the find, found grown (R < 4) | 🐾 Під ялиною в заметі лежить скажена вовчиця — давно замерзла. Поруч сидить вовченя: худе, змерзле, але здорове. Воно не тікає — дивиться на вас і чекає. | 🐾 Under a fir in a snowdrift lies a rabid she-wolf, long frozen. Beside her sits a cub: thin, frozen, but healthy. It does not run — it looks at you and waits. |
| В6 | the button; passed by | [🐾 Забрати додому] · 🐾 Вовченя лишилося в заметі. Ви ще натрапите на нього — цього походу чи наступного. | [🐾 Take it home] · 🐾 The cub stayed in the snowdrift. You will come across it again — on this walk or the next. |
| В8 | taken | 🐾 Вовченя гріється у вас за пазухою й тихо сопе. Удома для нього знайдеться місце біля печі: 🏰 Маєток → 🏠 Дім → 🐺 Вовченя. *(the path added 2026-12-20, the owner: «чи є десь інструкція, як знайти вовченя вдома?» — the first of three; not taken: the path without arrows, the path on the 12:00 line too)* | 🐾 The cub warms itself inside your coat and snuffles softly. There will be a place for it by the stove at home: 🏰 Estate → 🏠 House → 🐺 Wolf cub. |
| В9 | «🏠 Дім» button | 🐺 Вовченя 🥩 → 🐺 Вовченя 🤍 → 🐺 Вовченя · *young wolf:* 🐺 Вовк, the same marks *(the marks 2026-12-23)* | 🐺 Wolf cub · 🐺 Wolf, the same marks |
| В10 | the card, blind | <b>🐺 Вовченя — маленьке</b> *(12-06)*<br>Спить біля печі, згорнувшись клубком, і уві сні смокче власну лапу. | <b>🐺 Wolf cub — little</b><br>Sleeps by the stove, curled into a ball, sucking its own paw in its sleep. |
| В10 | the card, puppy | <b>🐺 Вовченя — цуценя</b><br>Гасає по світлиці й ловить власний хвіст. | <b>🐺 Wolf cub — a pup</b><br>Tears round the room chasing its own tail. |
| В10 | the card, teen | <b>🐺 Вовченя — підліток</b><br>Довгі лапи, хриплий гавкіт. Припадає до підлоги й кличе вас гратися. *(12-06)* | <b>🐺 Wolf cub — half-grown</b><br>Long legs, a hoarse bark. Drops to the floor and calls you to play. |
| В10 | the card, young wolf | <b>🐺 Молодий вовк</b><br>Досі грається, як цуценя. Та надвечір кидає м'яча й довго дивиться в бік Пущі. *(12-06)* | <b>🐺 Young wolf</b><br>Still plays like a puppy. But towards evening he leaves the ball and gazes long towards the Pushcha. |
| В11 | the card's lower part | 🤍 Турбота: %{n}<br>Сьогодні:<br>✅ 2× 🥩 Сире м'ясо (5/2) *(RequirementLine)* · fed: 🥩 М'ясо з'їдене · both done: На сьогодні все. Завтра з 12:00 — знову.<br>[🥩 Нагодувати] [🤍 Погладити] [🔙 Назад] | 🤍 Care: %{n}<br>Today:<br>✅ 2× 🥩 Raw meat (5/2) · 🥩 Meat eaten · That's all for today. Again from 12:00 tomorrow.<br>[🥩 Feed] [🤍 Stroke] [🔙 Back] |
| В12 | fed: blind · puppy · teen · wolf (+ «🤍 Турбота: N») | 🥩 Вовченя ледве дотягнулося до м'яса й чавкає так, що чути в сінях. *(12-06)* · 🥩 Вовченя проковтнуло м'ясо, не жуючи, і дивиться, чи нема ще. · 🥩 Вовченя хапає м'ясо на льоту й несе під лаву — ділитися тут не заведено. · 🥩 Вовк їсть повільно, раз у раз підводячи голову до вікна. | 🥩 The cub barely reaches the meat and chomps loud enough to hear in the hall. · 🥩 The cub swallows the meat without chewing and looks to see if there's more. · 🥩 The cub snatches the meat mid-air and carries it under the bench — sharing is not done here. · 🥩 The wolf eats slowly, lifting his head to the window now and then. |
| В13 | stroked: blind · puppy · teen · wolf | 🤍 Вовченя вчепилося беззубим писком у ваш рукав і не відпускає. · 🤍 Вовченя перекидається на спину й підставляє пузо. · 🤍 Вовченя вдає, що йому байдуже, але хвіст його видає. · 🤍 Вовк кладе важку голову вам на коліна й заплющує очі. | 🤍 The cub clamps its toothless muzzle on your sleeve and won't let go. · 🤍 The cub rolls on its back and offers its belly. · 🤍 The cub pretends not to care, but its tail gives it away. · 🤍 The wolf lays his heavy head on your knees and closes his eyes. |
| В14 | the forest edge: puppy · teen · wolf | 🐺 Вовченя біжить поруч, провалюючись у сніг по вуха. · 🐺 Вовченя біжить попереду й раз у раз озирається, чи ви не відстали. · 🐺 Вовк іде поруч — тихо, як тінь. | 🐺 The cub runs beside you, sinking to its ears in the snow. · 🐺 The cub runs ahead, looking back now and then to see you haven't fallen behind. · 🐺 The wolf walks beside you — silent as a shadow. |
| В15 | under a step, ~1 in 5 (puppy, teen) | 🐺 Вовченя чхнуло в сніг і обтрусилося. · 🐺 Вовченя завмерло, нашорошивши вуха, — і знову побігло. · 🐺 Вовченя принесло вам палицю й чекає. · 🐺 Вовченя нюхає чийсь слід і тихо гарчить. | 🐺 The cub sneezes into the snow and shakes itself. · 🐺 The cub freezes, ears pricked — then runs on. · 🐺 The cub brings you a stick and waits. · 🐺 The cub sniffs at some track and growls quietly. |
| В15 | the same, young wolf | 🐺 Вовк чхнув у сніг і обтрусився. · 🐺 Вовк завмер, нашорошивши вуха, — і знову побіг. · 🐺 Вовк приніс вам палицю й чекає. · 🐺 Вовк нюхає чийсь слід і тихо гарчить. | 🐺 The wolf sneezes into the snow and shakes himself. · 🐺 The wolf freezes, ears pricked — then runs on. · 🐺 The wolf brings you a stick and waits. · 🐺 The wolf sniffs at some track and growls quietly. |
| В16 | a fight, once a walk, from the teen | 🐺 Вовченя стає поперед вас, шерсть дибки, і глухо гарчить. · [🐺 Прожени!] · 🐺 Вовченя кидається вперед — %{enemy} тікає між ялинами.<br>Бій скінчено. · *young wolf:* «Вовк стає… / Вовк кидається…» | 🐺 The cub steps in front of you, hackles up, growling low. · [🐺 Chase it off!] · 🐺 The cub lunges — %{enemy} flees between the firs.<br>The fight is over. |
| В17 | the death screen, from the puppy | 🐺 Вовченя вже вдома — чекає вас біля печі. · *young wolf:* 🐺 Вовк уже вдома — чекає вас біля печі. | 🐺 The cub is home already — waiting for you by the stove. · 🐺 The wolf is home already — waiting for you by the stove. |
| В18 | *(part 2)* the finale, the deer not shot | 🦌 На подвір'я виходить чудесний олень. Вовк підводиться, тицяє вам носом у долоню — і йде за оленем до Пущі. Там, де він стояв, на снігу лишилося світло.<br>🌟 Світло: +%{n} · 🤍 0: «…і йде за оленем до Пущі, не озирнувшись.», no 🌟 line | 🦌 The wondrous deer steps into the yard. The wolf rises, nudges your palm with his nose — and follows the deer into the Pushcha. Where he stood, light remains on the snow.<br>🌟 Light: +%{n} |
| О18 | *(part 2)* the finale, the deer shot | 🐺 Вовк довго дивиться в бік Пущі. Олень за ним не прийшов — і вовк іде сам. Там, де він стояв, на снігу лишилося світло.<br>🌟 Світло: +%{n} · 🤍 0: «…і вовк іде сам, не озирнувшись.» | 🐺 The wolf looks towards the Pushcha for a long time. The deer did not come for him — and the wolf goes alone. Where he stood, light remains on the snow.<br>🌟 Light: +%{n} |
| О17 | *(part 2)* the finale, no cub | 🦌 Над Пущею здіймається золоте світло: чудесний олень повертається до лісу. | 🦌 A golden light rises over the Pushcha: the wondrous deer returns to the forest. |

В7 («Хто це?», the sex choice) is gone (12-03).

## 7. For the build (the spec's own decisions, to confirm with the sign-off)

1. **The frame holds a holiday without a manor.** `events.json` today assumes one (`entranceKm`,
   `creatureLevelOffset`, `creatures`, `rooms` are required). They move into an optional manor part, and every reader of
   `EventCatalog.open()` that means the manor — the flask (`CapitalController+Flask`), `ManorService`, the 🩸 blood board
   (`LeaderboardService`), the capital's two holiday lines in `CapitalController` — asks for an open event WITH a manor.
   A new optional `cub` block carries the cub's numbers. **Content schema v35**: the content and the binary ship together.
2. **The cub's numbers are data** in the event's `cub` block: the km range (1–5), the chance (0.13), the stage starts in
   the full window's days (2, 5, 17 of 19), the portions (1, 2, 2, 3), what a chased beast pays and the meat's item id. The digest names them (a
   knob nothing hashes is invisible).
3. **One reading of the stage**: a pure function of the find day, today and the window (§4.3), in ROIContent/ROISim, the
   one implementation for the card, the 12:00 line, the forest, the validator and `spec events`.
4. **The cub's row**, one per player and event: the event id, the find's game day, the 🤍 count, the game days of the
   last feeding and the last stroke. The event id joins `LiveReferenceQuery.collect`, so a `/reload` cannot drop the
   event under live rows. A migration makes the table.
5. **The walk's row** keeps the find message's id (closed on every path that ends it — the take, the next step, a step
   back, a fight, the walk's end) and whether the chase-off was used. A migration adds the columns.
6. **The find is its own step outcome**, rolled first on a km-1–5 step of an active walk while the holiday is open and the
   player has no cub; it adds nothing to `StepResult`'s damage. The 🏕 run never rolls it.
7. **Feed and stroke are each one transaction**: the meat bag-first then warehouse (feed), +1 🤍, the day's stamp. The
   button carries the game day; a mismatch or a day already done redraws and takes nothing.
8. **The 12:00 line rides on the new-day message** (`RestNotificationService.questRolloverLine`'s message), never a push of
   its own.
9. **The chase-off ends the fight through the funnel a flee uses** — with no flee roll and no failed-flee blow — and
   writes no loot, wear or kill counter (a quarter of the XP since 2026-12-22). `fight_log` records it with an outcome of its own (`chased`), so the log
   does not miss it.
10. **The art**: four pictures, `Assets/events/<event>/cub_blind|cub_pup|cub_teen|cub_wolf.jpg`, the owner's; the
    card is a caption, so it is measured under 1,024 UTF-16 units in Ukrainian.
11. **The validator** requires every key in both locales and names the screen that renders it (the step card, the find
    message, the card, the 12:00 message, the fight, the death screen). It refuses a chance outside (0, 1), a km range
    outside the forest, stage starts that are not increasing inside the window, a portion below 1, and a window shorter
    than four days.
12. **Measured before the commit**: the shortage modal under 200 UTF-16 units; the card's caption.

## 8. Open

- **The four stage pictures** — the owner's; the card needs them before the 18.12 deploy.
- **The holiday's name** — **«Зимові знамення»** (the owner's pick of five, 2026-12-06; «Три знаки зими» was the working name). It
  appears in no game string: it is the announcements' and the ads' name. The event's id (`christmas_2026`, in every locale key) is
  fixed at the build, the name shown is not.
- **The finale's thresholds and prizes** — the owner's, with part 2.
- **The English copy** — a working translation, not approved.

## 9. What the build decided on its own (2026-12-03)

1. **The find's text is split in two**, word for word: the step card reads its first sentence, the frozen she-wolf
   («Під ялиною в заметі лежить скажена вовчиця — давно замерзла.», shared by В4 and В5), and the find's own message
   carries the rest with «🐾 Забрати додому» — a message needs text, and the button answers the cub. A stale «Забрати»
   (the walk moved on) answers with В6's words as an alert, and its button goes.
2. **A flee that lands on km 1 counts as the step home** and brings the cub if it has not come: otherwise the next tap is
   the door and the guarantee would be skipped (found by the code map: a flee moves the walk back a km with no roll).
3. **The chase-off keeps the player on the km** — it is the beast that runs; a flee is what walks the player back. The
   fight's keyboard is built with no database, so whether the cub can chase is stamped on the walk's row when the fight
   begins (`exploration_state.cub_chased`: nil / false / true); the cub's stand line (В16, first line) is sent before the
   fight's screen, and «🐺 Прожени!» is a row of its own under the fight's buttons. A stage reached mid-fight waits for the
   next fight.
4. **The card's taps are refused while a walk stands** (`estate.blocked_by_expedition`): the meat would come out of the
   walker's bag, and the cub is out walking from the puppy on. The card itself still opens.
5. **A feeding's or a stroke's answer is a message of its own** under the card (В12 / В13 and «🤍 Турбота: N»), and the
   card redraws in place without the used button.
6. **Every manor reader asks for a holiday WITH a manor** (`EventCatalog.openManor`, `showingManor`): the entrance, the
   flask, the 🩸 board, the capital's tavern and fortune-teller lines — and also the square's welcome tail and the palace's
   line, which §7.1 did not list. The pictures keep `showingArt`: a holiday with no file for a slot leaves the usual art.
7. **The digest**: the event's cub block is hashed in `records`; the tuning half's replay of manor creatures skips a
   holiday without a manor, so this one moves `records` alone (mutation-checked: `findChance` 0.13 → 0.14 moves it).
8. **`spec events --event <id>`** prints one holiday, so each spec quotes its own; `event-veles-night.md`'s marker now
   names `--event veles_night_2026` (its block is byte for byte what it was).
9. **The stage is read live** (Kyiv game day): a walk across 12:00 meets the new stage on its next step.
10. **The 12:00 lines ride on the new-day message**, which a brand-new account does not get on its first day — so a
    player registered on 18.12 sees В2b from 19.12.
11. **The pictures** are `Assets/events/christmas_2026/cub_blind|cub_pup|cub_teen|cub_wolf.jpg`; until a file is there,
    the card keeps the house's picture.

## 10. The pictures (2026-12-06, the owner: «додати трохи картинок до івенту»)

The owner picked the cub's four stages and three scenes (the deer's bow joined them the same evening); **all eight are in since 12-06**, the owner's own. Every one is optional:
with no file the screen is what it is today. A file dropped into `Assets/events/christmas_2026/` shows at the next send with no
restart (a new path is never cached, `PhotoCache`); a file REPLACED under the same name needs a restart. They ship in the repo
(`Assets/` is tracked), so they go with a deploy or are copied to the Pi under the same names.

| file | where it shows | what it shows | code |
|---|---|---|---|
| `cub_blind.jpg` | «🏠 Дім» → the cub's card, stage 1 | a LITTLE cub curled up in a basket by the fire, eyes open — not blind (the owner, 12-06) | slot since 12-03; **the owner's, IN since 12-06** (1280 × 720) |
| `cub_pup.jpg` | the same card, stage 2 | the puppy sitting among its toys | slot since 12-03; **the owner's, IN since 12-06** (1280 × 720) |
| `cub_teen.jpg` | stage 3 | the teen, playing | slot since 12-03; **the owner's, IN since 12-06**, replaced by his new one 2026-12-23 (1280 × 720, 247 KB; a restart drops the old `file_id`) |
| `cub_wolf.jpg` | stage 4 | the young wolf, playing | slot since 12-03; **the owner's, IN since 12-06** (1280 × 720) |
| `cub_find.jpg` | the forest, km 1–5: the find with «🐾 Забрати додому» | the frozen she-wolf under a fir and the live cub beside her | **slot built 12-06; the owner's picture IN since 12-06** (1280 × 853, 234 KB) |
| `deer.jpg` | a walk's step: the deer's choice (bow / shoot / leave) | the golden-antlered deer in a snowy clearing | **slot built 12-06; the owner's picture IN since 12-06** (1280 × 720, 284 KB) |
| `deer_bow.jpg` | the same message after «🙇 Вклонитися»: the photo swaps in place (`editScreen(_:art:…)`) with the bow's text and its 🌟 | the deer bending its head to an outstretched hand, the snow glowing | **slot built 12-06; the owner's picture IN since 12-06** (1280 × 720, 297 KB). Needs `deer.jpg`: a choice sent as text cannot take a photo |
| `farewell_deer.jpg` | 6.01 12:00, the farewell of a player whose wolf the deer takes (warm or cold) — NOT one who shot the deer, nor one with no cub: theirs stays text | the golden deer leading the young wolf into the Пуща | **slot built 12-06**; **the owner's, IN since 12-06** (1280 × 720) |

**The format** — the game's own art: a landscape JPEG 1280 px wide, 200–400 KB (the house's picture the cub's four replace is 1280 × 853; the owner's
are 1280 × 720 and 1280 × 853). **The captions are measured** (uk, UTF-16): the longest text these pictures carry is the farewell's
~220 units with its two 🌟 lines, every later edit of the find and the deer's choice under 400, the cub's card with every line at once ~270 — far below Telegram's 1,024.
**How the three scenes behave with a picture:** the same text rides as the caption, the buttons stay under it, and every later edit
(the walk moving on, a tap's answer) is a caption edit through `editScreen`; a picture Telegram refuses falls back to the text
inside `sendCachedPhoto`.

