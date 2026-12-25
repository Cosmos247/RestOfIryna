# Winter in the forest — the ice, the silver in the ice, the hunter's fire, the trader's sled (2026-12-01)

**Status: SIGNED OFF («Так на специфікацію», 2026-12-01) and BUILT the same night (`af37fd4`), LIVE
since the 2026-12-02 00:26:05 restart.** §2 holds the owner's decisions from the session's rounds (a list of ten, a quiz, then answers in
chat). §3 is how it plays and is what the sign-off approved. §5 is what the build had to respect; §7 is
what it decided on its own. The tables are printed by `roi-content spec winter` (§2a); the numbers in the
prose of §3 were typed from the same data and checked against it. Content schema stays v34: `winter` is an
optional field, which an older binary ignores. One migration (`AddWinterMeetingsToExplorationState`, four
nullable columns, no row rewritten).

## 1. What was asked

The owner, 2026-12-01: «Згенеруй мені 10 варіантів зимових подій які можна додати в гру при
дослідженнях. Це може бути як комунікація, так і раптові події типу "спіймав ротом сніжинку"». Ten were
offered in chat; the owner asked for three of them in detail: 2 (ice), 3 (silver), 9 (the hunter's
fire), then for 7 (the trader's sled), which joined them. The other six were not picked: winter moments,
frost, blizzard, the frozen find, the refugee, «Морозе, ходи кутю їсти». They are recorded in auto-memory
`project-winter-step-events` and must not be built unasked.

## 2. Decided (the owner, 2026-12-01)

1. **Winter is a window in the data: from 1 December to 1 March, Kyiv time, every year.** Shown and
   not taken: to 15 March, and from the deploy's restart.
2. **The trip keeps its numbers.** In winter only its words change. Chance and damage stay the
   root's.
3. **In winter the trip is ONLY the winter one.** The root comes back in spring. Shown and not taken:
   mixing the root in.
4. **The trip's winter lines are two:** the ice on the stream (kept from the first three) and a plain
   slip (line 1 of three offered). «Під снігом — лід… сідаєте в замет» and «Замет виявився ямою…» were
   removed by the owner; the slips «…змахнули руками…» and «…обледенілому корені…» were not picked.
5. **The silver find keeps its numbers; its winter lines are two:** the frozen puddle and the pouch
   from the fir. The snowman line was removed by the owner, so the working name «Снігова баба» is
   gone: «Срібники в кризі».
6. **The hunter's fire is variant Б:** he talks, and he roasts up to 2 raw meat. Shown and not taken:
   А (talk only) and В (all the meat).
7. **The fire takes 2 of 100 from the find bucket.** Shown and not taken: 1 of 100.
8. **The fire comes from km 1**, though a talk is all it is where no beast drops meat (km 1–5). Shown and
   not taken: from km 6, the boar's band.
9. **«🪙 срібняки» → «🪙 срібники»** in the 🏕 report's tag, all year: done in `uk.json` on 2026-12-01, apart
   from this spec; it ships with the next restart.
10. **The trader's sled («🛷 Обоз у заметі») joins the spec** (variant 7): winter, the active walk, 2 of 100
    from the finds, paid **15 🪙 at level 1**, scaled like a job's silver. Shown and not taken: 10 and 25.
    The help first cost 🍖 4; the owner made it **🍖 2** (§2.13).
11. **The fire and the sled come at most once a walk each** (the owner, for both).
12. **The carter sometimes does not pay** (the owner asked to consider it): **variant А, «Порожня калита»** —
    now and then his purse is empty, nothing shows it beforehand, and the help's Vigor is gone. Shown and not
    taken: Б (a drunk carter, visible on the card, pays half the time) and В (pays in goods from the sled).
13. **The help costs 🍖 2** (one step), not the 4 first drafted.
14. **The purse is empty in one help of three** (33%): the average pay at L10 is 11.3 🪙 for 🍖 2. Shown and
    not taken: 25% (12.8) and 50% (8.5).
15. **A fire with no meat in the bag does not spend the walk's one fire** (the owner, after the build): the hunter
    then only talks and may come again; «once a walk» counts the fire that could roast. Raised by a review of the
    build — the meat comes from this walk's own boars and moose, mostly after an early fire would have rolled.
    Shown and not taken: every fire counts.
16. **The man with the sled is «незнайомець» in the copy, never «візник»** (the owner, 2026-12-02): the stable on
    Поділ already has its «Візник», and the two must not read as one man. His empty pocket no longer blames the trader:
    «Ох… кишеня порожня — сам їду борги збирати» (the owner's pick of four, «кишеня» for «калита»). The code keeps `sled`, and this spec's English
    prose keeps "the carter".
17. **Speech is set in «…», never „…“** (the owner, 2026-12-03: the low-high quotes «дуже погано виглядають на
    екрані»): the hunter's and the stranger's lines now read like the Master's, the stable's and the King's. Shown
    and not taken: a dash on a new line, straight "…". Ships with the next restart (Lingo is not reloaded).
18. **The fire and the sled take 1 of 100 each, not 2** (the owner, 2026-12-06: «трохи зменши вирогідність випадіння
    зимових подій»): each comes in ~40% of 50-step walks instead of 64%. Shown and not taken: at most one meeting a walk;
    one of the two alone at 1. The numbers in the prose of §2 and §3 keep the 2 of their day; §2a prints today's.
19. **The hunter roasts potatoes too, and three portions a fire of everything together** (the owner, 2026-12-24: «додати можливість смажити не тільки
    мʼясо і збільшити максимальну кількість до 3»; «Так, роби» on the sample). Meat ×2 and potatoes ×5 in the bag: «🍗 Засмажити 🥩 ×2» and «🍠 Спекти
    🥔 ×3»; after the meat «Жару вистачить ще на 1.» with «🍠 Спекти 🥔 ×1». The fire closes when the embers or the raw things run out, or with the next step —
    which now keeps the receipts. A talk is a fire with neither in the bag (§2.15), so there are fewer: a player had read «🔥 вогнище × 2» in one walk's
    report, the first a talk. Shown and not taken: three of each; the egg (it is eaten raw, +7 🍖 only). **LIVE since the 2026-12-25 21:46 restart** (schema v37).

## 2a. The numbers

<!-- generated: roi-content spec winter -->
**The window**: 12-01 → 03-01, Europe/Kyiv, every year (the end is the first day after winter).

| visits at the km | finds, other seasons | finds, winter | 🔥 fire | 🛷 sled |
|---|---|---|---|---|
| 0 | 48 | 46 | 1 | 1 |
| 1 | 33 | 31 | 1 | 1 |
| 2 | 10 | 8 | 1 | 1 |

Out of 100; once a meeting has come its share goes back to the finds. In a walk of 50 steps the fire comes in 39.5% of walks, the sled in 39.5%. The 🏕 run's rows keep their finds.

**The fire** roasts up to 3 units of everything together: `food.raw_meat` → `food.roasted_meat` (+14 🍖), `food.potato` → `food.baked_potato` (+10 🍖). Up to +42 🍖.

**The sled**: a help costs 🍖 2; the purse is empty in one help of 3.

| level | pay | on average a help |
|---|---|---|
| 1 | 15 | 10.0 |
| 10 | 17 | 11.3 |
| 20 | 19 | 12.7 |
| 40 | 24 | 16.0 |
<!-- /generated -->

## 3. How it plays

### 3.1 The window

- **Winter is 1 Dec 00:00 → 1 Mar 00:00, Kyiv time**, read at the moment a step is rolled or a line
  is printed. It is stored as month and day, so it recurs without an edit. The window wraps the year
  end.
- **Times are data, text is Lingo**: the window moves by `/reload`, and the winter lines need one
  restart (the house rule).
- **Nothing announces the season.** No notice, no banner: the forest's own lines change.

### 3.2 The winter trip («🧊 ожеледь»)

The numbers are the root's, unchanged:

| | fresh km | km walked once (the way back) | km walked twice or more | 🏕 run, first stride | 🏕 run, every other stride |
|---|---|---|---|---|---|
| chance in 100 | 5 | 5 | 0 | 5 | 10 |

*Corrected 2026-12-19:* the table read «🏕 run, out 5 · home 10»; the run rolls the fresh row on its first stride
only (`passive.freshStepCount`), and `passive.weights` (trip 10) on every stride after it, out as well as home.

- **Never three in a row** (2026-12-19, the owner: «Треба заборонити 3 поспіль. 2 можливо, але 3 вже забагато»):
  `tuning/exploration.json` → `tripMaxInARow` = 2. After two trips straight — on a walk or a 🏕 run — the next step
  rolls without the trip, its share going to the other buckets in proportion. Any other step ends the count. The root
  and the ice are one event, so the rule is the same in every season.

- **Damage**: 5% of the maximum HP (`effectiveMaxHp`), rounded, at least 1. So 95 HP → −5, 150 → −8,
  209 → −10. A trip can still kill, as the root can.
- **The step card** prints one of the two lines at random, with 🧊 in place of 🦵:
  - «🧊 Крига на струмку тріщить під ногою — і ви по коліна в крижаній воді **❤️ −5 ОЗ**»
  - «🧊 Ви посковзнулися на прихованій під снігом кризі й важко впали на бік **❤️ −5 ОЗ**»
- **The 🏕 report's tag** reads «🧊 ожеледь × N» in place of «🦵 спотикання × N».
- **Wherever the root's line is printed today, the winter line is printed instead.** No new screen.

### 3.3 Silver in the ice

The numbers are the find's, unchanged: **2 of 100 on every km**, fresh or trodden, and in the 🏕 run.
The amount: 2 🪙 (59%), 5 (24%), 10 (12%), 20 (6%), about 4.7 🪙 on average.

- **The step card** prints one of the two lines at random:
  - «❄️ У замерзлій калюжі тьмяно блищать монети — хтось загубив гаманець ще до перших морозів. Ви
    вибиваєте їх із криги: 🪙 **2 срібники**.»
  - «🌲 З ялинової лапи зсипається сніг — і з ним дзенькає об наст стара калитка. Усередині 🪙 **10
    срібників**.»
- Both are written to fit any amount from 2 to 20, with the noun declined by count.
- **The 🏕 report** is unchanged: «Знайдено N срібників», and the events tag «🪙 срібники» (§2.9).

### 3.4 The hunter's fire («🔥 Вогнище мисливця»)

**Where it happens.** In an active walk only, in winter only, on any km (fresh or trodden), never in a
holiday's manor, **at most once a walk**. Its chance is **2 of 100, taken from the finds** in every row of
the walk's table; with the sled's 2 (§3.5) the finds go 48 → 44 on a fresh km, 33 → 29 on the way back,
23 → 19 on a trodden km (10 → 6 since 2026-12-22, `spec-vigor-chance.md`). Once the fire has come, its 2 go back to the finds for the rest of the walk. Out of
winter the table is as today. In a walk of 50 steps (to km 25 and back) the fire comes in about 64% of
walks (1 − 0.98⁵⁰).

**A played sample.** A level-6 player at km 11, 🥩 ×3 in the bag from the boars of km 6–10:

> 🔥 На галявині тліє вогнище. Старий мисливець підкидає хмиз і киває вам: «Сідайте, погрійтесь — мороз
> нині лютий.»
> «Глибше, за кілька верст, бачив сліди — 🫎 Дикий лось. Пильнуйте там.»
>
> *(the walk's status card and the reply keyboard, as on every step)*

and under it a second message, because the step card carries the reply keyboard:

> «Сире м'ясо при собі? Давайте підсмажу — жар у мене добрий.»
> [ 🍗 Засмажити 🥩 ×2 ]

After the tap, in place of that second message:

> 🍗 Мисливець перевертає м'ясо на жару, і за мить віддає вам засмажене м'ясо.
> 🥩 Сире м'ясо ×2 → 🍗 Смажене мʼясо ×2

**The rules** *(AMENDED 2026-12-24, §2.19: potatoes too, three portions in all)***:**
- **What it gives.** 🍗 Смажене мʼясо restores **14 🍖** (7 steps at 2 🍖 a step), the dish the kitchen
  makes from 🥩 + 🪵. At the fire no 🪵 is asked. **At most 2 a fire**, so at most +28 🍖.
- **When the button shows.** Only while the bag holds 🥩. It offers ×min(2, held). With none in the
  bag, the hunter only talks: the second message is not sent, and the fire does not count as the walk's
  one (§2.15) — he may come again.
- **Where the meat comes from** (`enemies.json`): the boar (70%, ×1), the moose and every deeper wild
  beast (80–85%, ×2). Vipers, eagles and every rabid beast drop none. So on km 1–5 there is usually no
  meat, and the fire is a talk.
- **The beast he names** is the next creature whose band starts deeper than the player's km, read from
  the data with its icon and name. Past the last band he says «Глибше я вже не ходжу. І вам не
  раджу.». He never names its strength: no screen does (the estate-scaling rule).
- **It heals nothing.** HP regenerates at the estate alone (the rule), and he does not offer to.
- **A stale tap roasts nothing.** The button acts only while the player still stands at that fire:
  after the next step (or a step back, a fight, the walk's end) a tap answers «Вогнище лишилося
  позаду.» and removes the button. A tap after the roast, or a second tap, roasts nothing. The button
  carries what it showed (the km and the count). If the bag now holds fewer, the offer is redrawn with
  the new count, or removed at none (a yes names what its question showed).
- **A taken job that wants raw meat warns.** The tavern's «Припаси» (`tavern.supplies`, 6 🥩) is the one
  today. The offer carries the same «⚠️ … потрібне для роботи» lines as the trader's card
  (`QuestWarning`). The roast helps the tavern's other job, which takes 🍗 or the stew (×3).
- **The bag never overflows.** 🥩 → 🍗 is one unit for one, so the room in the bag does not change.
- **«Принесено:» at the door** shows the roast: the 🥩 that went into the fire leaves the haul and the
  🍗 joins it (`recordHaul`).

### 3.5 The trader's sled («🛷 Обоз у заметі»)

**Where it happens.** Like the fire: the active walk, winter, any km, never in a manor, **2 of 100 from the
finds, at most once a walk** (its 2 go back to the finds after it). In about 64% of 50-step walks.

**A played sample.** A level-10 player at km 14, 🍖 62/150:

> 🛷 Сани з крамом застрягли в кучугурі по самі полозки. Незнайомець упирається плечем у задок, кінь пирхає й
> буксує. Побачивши вас, незнайомець гукає: «Підсобіть, будь ласка, — не скривджу!»
>
> *(the walk's status card and the reply keyboard)*

and under it a second message: **[ 💪 Підсобити · 🍖 2 ]**. After the tap, in its place:

> 💪 Ви впираєтеся плечем у сани. Раз, другий — і полозки зі скрипом вилазять із кучугури. Незнайомець витирає
> лоба й тицяє вам у руку монети: «Дякую, виручили!»
> 🪙 **+17 срібників** · 🍖 **−2**

or, when his purse is empty (§2.12):

> 💪 Ви впираєтеся плечем у сани. Раз, другий — і полозки зі скрипом вилазять із кучугури. Незнайомець нишпорить
> по кишенях і зітхає: «Ох… кишеня порожня — сам їду борги збирати. Вибачайте, нема чим віддячити.»
> 🍖 **−2**

Passing by is simply the walk's next step; the second message then reads «Незнайомець лишився позаду — ще довго
чути, як він лається на коня.»

**The rules:**
- **The cost is 2 🍖** (one step), spent like every Vigor cost: the tarot card's multiplier and Міцна
  настоянка's thrift apply, so it can read 🍖 1 (a cost never rounds to nothing). The button prints the
  cost the tap will take.
- **Short of Vigor**, a tap takes nothing and answers with the modal «❌ 🍖 Снага (1/2)» (the house's
  requirement format).
- **The pay is 15 🪙 at level 1**, scaled like a job's silver, × (1 + 0.015·(L − 1)): 15 at L1, 17 at L10,
  19 at L20, 24 at L40. For scale: 2 🍖 cost about 2 🪙 at the trader's prices (a baked potato's 10 🍖
  from 🥔 6 + 🪵 4), and a silver find gives 4.7 🪙 on average.
- **Sometimes his purse is empty** (§2.12): rolled at the tap, after the Vigor is spent, invisible before
  it, **in one help of three**. The help then pays nothing and the receipt reads 🍖 −2 alone. The pay
  on average: 10 🪙 at L1, 11.3 at L10, 16 at L40.
- **A stale tap pays nothing**: the button carries the km and the cost it showed. After the walk moves
  on, it answers «Сани лишилися позаду.»; a cost that changed (a card ran out) redraws the button and
  spends nothing; a second tap pays nothing.
- **It counts for nothing else**: no decree, no job, no notebook, no XP. The carter promises nothing the
  game does not do (the trader in town never hears of it).
- **It is not monster silver**: a man pays for work, and coins on the ground already exist.

### 3.6 The 🏕 run

- **No fire and no sled in the run.** They ask a question, and nobody answers one in the run. The run's
  rows keep their finds in winter too. A fresh step in the run reads the walk's first row today, so their
  share must not reach it there (§5).
- **The run's trips and silver** take the winter lines and the «🧊 ожеледь» tag (§3.2–3.3).

### 3.7 What does not change

Every chance but the finds' (−4, winter only, the active walk only, back to −2 and 0 as the fire
and the sled come), every damage, every amount, the
art (swapped by hand, a separate matter), the passive run's numbers, the fights.

## 4. Copy

uk is the copy; en is a working translation. The leading emoji is prepended in Swift. Lingo drops a
`%{}` that follows a supplementary-plane emoji in a template (`.memory/localization.md`), so no line
starts with one.

| key (working) | uk | en |
|---|---|---|
| trip, winter 1 | Крига на струмку тріщить під ногою — і ви по коліна в крижаній воді <b>%{hp} ОЗ</b> | The ice on the stream cracks under your foot — and you are knee-deep in freezing water <b>%{hp} HP</b> |
| trip, winter 2 | Ви посковзнулися на прихованій під снігом кризі й важко впали на бік <b>%{hp} ОЗ</b> | You slip on ice hidden under the snow and land hard on your side <b>%{hp} HP</b> |
| 🏕 tag, winter trip | 🧊 ожеледь | 🧊 ice |
| silver, winter 1 | У замерзлій калюжі тьмяно блищать монети — хтось загубив гаманець ще до перших морозів. Ви вибиваєте їх із криги: %{icon} <b>%{coins}</b>. | Coins glint dully in a frozen puddle — someone lost a purse before the first frosts. You chip them out of the ice: %{icon} <b>%{coins}</b>. |
| silver, winter 2 | З ялинової лапи зсипається сніг — і з ним дзенькає об наст стара калитка. Усередині %{icon} <b>%{coins}</b>. | Snow slides off a fir branch — and an old pouch clinks onto the crust with it. Inside: %{icon} <b>%{coins}</b>. |
| fire | На галявині тліє вогнище. Старий мисливець підкидає хмиз і киває вам: «Сідайте, погрійтесь — мороз нині лютий.» | A fire smoulders in a clearing. An old hunter throws on brushwood and nods to you: "Sit, warm yourself — the frost is fierce today." |
| fire, the beast | «Глибше, за кілька верст, бачив сліди — %{enemy}. Пильнуйте там.» | "Deeper, a few miles on, I saw tracks — %{enemy}. Mind yourself there." |
| fire, no beast | «Глибше я вже не ходжу. І вам не раджу.» | "I don't go any deeper. Nor should you." |
| fire, the offer *(2026-12-24)* | «Маєте при собі щось сире? Давайте на вогонь — жару вистачить на 3 порції.» *(by count)* | "Got anything raw on you? Onto the fire with it — the embers will do for 3." |
| fire, buttons | 🍗 Засмажити 🥩 ×N · 🍠 Спекти 🥔 ×N *(assembled in Swift)* | 🍗 Roast 🥩 ×N · 🍠 Bake 🥔 ×N |
| fire, the meat | Мисливець перевертає м'ясо на жару й віддає вам засмаженим. | The hunter turns the meat over the embers and hands it back roasted. |
| fire, the potato | Мисливець вигрібає картоплю з жару й обтрушує попіл. | The hunter rakes the potatoes out of the embers and shakes off the ash. |
| fire, the embers left | Жару вистачить ще на %{n}. | The embers will do for %{n} more. |
| fire, stale | Вогнище лишилося позаду. | The fire is behind you now. |
| sled | Сани з крамом застрягли в кучугурі по самі полозки. Незнайомець упирається плечем у задок, кінь пирхає й буксує. Побачивши вас, незнайомець гукає: «Підсобіть, будь ласка, — не скривджу!» | A loaded sled is stuck in a snowdrift up to its runners. A stranger shoulders it from behind while the horse snorts and slips. Seeing you, the stranger calls out: "Lend a hand, please — I'll make it worth your while!" |
| sled, button | 💪 Підсобити · 🍖 N *(assembled in Swift)* | 💪 Help · 🍖 N |
| sled, helped | Ви впираєтеся плечем у сани. Раз, другий — і полозки зі скрипом вилазять із кучугури. Незнайомець витирає лоба й тицяє вам у руку монети: «Дякую, виручили!» | You set your shoulder to the sled. Once, twice — and the runners creak free of the drift. The stranger wipes his brow and presses coins into your hand: "Thank you, you saved us!" |
| sled, receipt | 🪙 +N срібників · 🍖 −N *(assembled in Swift, the noun by count)* | 🪙 +N silver · 🍖 −N |
| sled, empty purse | Ви впираєтеся плечем у сани. Раз, другий — і полозки зі скрипом вилазять із кучугури. Незнайомець нишпорить по кишенях і зітхає: «Ох… кишеня порожня — сам їду борги збирати. Вибачайте, нема чим віддячити.» | You set your shoulder to the sled. Once, twice — and the runners creak free of the drift. The stranger rummages through his pockets and sighs: "Oh… my pocket is empty — I'm off to collect my own debts. Forgive me, I've nothing to thank you with." |
| sled, passed | Незнайомець лишився позаду — ще довго чути, як він лається на коня. | The stranger is behind you now — you can hear him cursing his horse for a long while. |
| sled, stale | Сани лишилися позаду. | The sled is behind you now. |

`%{enemy}` stands after a dash, in the nominative: the house rule for a creature's name.

## 5. For the build (the spec's own decisions, to confirm with the sign-off)

1. **One reading of the season**, a function of the instant (Kyiv), asked by the step roll, the step
   card and the 🏕 report. The window, the fire's and the sled's weights and the sled's cost and pay live in `tuning/exploration.json` and
   are hashed by the digest's `tuning` line: a knob nothing hashes is invisible.
2. **The fire is its own step outcome**, not a `.loot`. It has its own line, takes no Vigor beyond the
   step, and adds no damage to `StepResult`. In the 🏕 run (`mode == .passive`) its weight goes back to
   the finds on every row, the fresh one included.
3. **The roast is its own small funnel in one transaction**: −N 🥩, +N 🍗, the haul. It is not a
   craft. It does not tick the King's «Вогонь у печі» (`cook_dish`), a job's counter or the recipe
   notebook: the hunter cooks, not the player.
4. **The offer is a separate message whose id is kept** on the walk's row, closed on every path that
   ends it (the roast or the help, the next step, a step back, a fight, the walk's end), by the house
   rule. The walk's row also remembers that the fire and the sled have come (once a walk). Where those
   markers live (columns → one migration) is the build's call.
4a. **The sled is its own step outcome too, and its help one transaction**: the Vigor through
   `VigorService.drain` (never a bare amount), the silver on the session's `User`. Its Vigor cost is not
   damage and goes nowhere near `StepResult`'s HP.
5. **The validator** requires every winter key in both locales and names the screen that renders it
   (the step card, the 🏕 report, the fire's and the sled's messages). It refuses a window date that is
   not a real month and day, and a fire + sled weight above the smallest find weight of any row (19
   would be left of 23).
6. **Measured before the commit**: the alerts («Вогнище лишилося позаду.», «Сани лишилися позаду.», the
   Vigor modal) are under 200 UTF-16 units. The step cards are plain text, so no caption cap applies.

## 6. Open, not decided

Nothing. Every question of the draft is answered (§2); it waits for the owner's sign-off.

## 7. What the build decided on its own (2026-12-01)

1. **The sled's step line is split in two keys.** The step card reads «🛷 Сани з крамом застрягли… кінь
   пирхає й буксує.» and the meeting's message under it carries the carter's call: Побачивши вас, незнайомець
   гукає: «Підсобіть, будь ласка, — не скривджу!» — with the button — as the fire's card talks and its offer
   asks. A message needs text, and the call is what the button answers.
2. **The carter's pay goes on the walk's haul as silver**, so the manor door's «Принесено:» counts it with
   the silver found on the steps (`ExpeditionHaul.findSilver`). The roast feeds the haul through a new
   bucket, `spent` (the raw meat used up), beside `eaten` and `dropped`; a haul written before decodes.
3. **A stale tap takes only the button away**, never the text: the message may already be the receipt of
   the tap before it. The message's own text changes only when the walk moves on («🔥 Вогнище лишилося
   позаду.», «🛷 Незнайомець лишився позаду — …»), or at the tap that resolves it.
4. **A tap that finds a different count or cost redraws the offer and spends nothing** — the fire's
   button at the bag's new count (none: the button goes, the hunter's question stays), the sled's at the
   cost the card or Міцна now gives.
5. **The meeting's message is closed before the step's roll** (forward, back and the door), and before
   the manor's step, so no fire stays open behind a gate. The offer is checked against the kind, the km,
   the walk's depth and the message's id; a walk in a fight, in a manor or in the 🏕 run refuses it.
6. **`VigorService.cost(base:multiplier:for:)`** is the spend's arithmetic, lifted out of `drain` so the
   sled's button prints what the tap will take (one implementation; `drain` calls it).
7. **The digest's `tuning` line hashes the window and both meetings** (a bundle without them hashes
   «winter none»); mutation-checked (the sled's 15 → 16 moves `tuning`).
8. **The validator's rules**: `tuning.exploration.winter_date` (a window that is not MM-dd, or empty),
   `.winter_weight` (negative, or the fire + the sled above the smallest find weight), `.winter_roast`
   (roastMax < 1, an unknown item), `.winter_sled` (a free help, no pay, a purse always empty), and the
   keys of `WinterKeys.required(for:)` in both locales while a winter is present (each roast's two among them). Each provoked in
   `ForestWinterTests`.
9. **The beast he names** is `EnemyCatalog.nextAhead(ofKm:)` over `ForestWinter.nextBand`: the spawning
   band starting nearest beyond the km, the heavier spawn weight on a tie.
10. **The roast and the help each write their effect and the offer's close in ONE transaction** (the
    independent review of 12-01): with two writes, a failure between them left the offer open and a second
    tap could roast or pay again. The player enters the session cache after the commit.
11. **A roast refused by a bag already over its cap** (a 1:1 swap cannot overfill one that fits) writes
    nothing and answers «🎒 Сумка повна…»; the offer stays.
12. **Known and left:** two taps queued before the first edit lands — the second spends nothing and
    reads «Вогнище лишилося позаду.» / «Сани лишилися позаду.» though the player still stands there.
11. **The fire's list (2026-12-24, §2.19).** `winter.campfire.roasts` is a list of input → output, in the order of the buttons; content schema **v37**,
    because neither side reads the other's fire. What a fire has roasted rides in `exploration_state.winter_offer` itself (`campfire:food.raw_meat=2`), so
    there is no new column, and a binary from before reads such an offer as none. `CampfireMath` is the one arithmetic for the buttons, the tap and the
    close; a button carries the km, the count, the thing and how much had been roasted before it, so a double tap redraws and takes nothing (`CampfireMath.tap`). The
    item ids in that column are out of `/reload`'s live check on purpose: a thing no longer roasted simply loses its button and its receipt. Each roast has
    its own verb and its own line (`WinterKeys.campfireButton` / `campfireDone`), required in both locales; the validator refuses an empty list and one
    input roasted two ways.
