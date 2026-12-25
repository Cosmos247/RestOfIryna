# Content spec — The King's decrees

**Status: approved 2026-09-21.** The linear tutorial spine, designed across the
2026-09-20 and 09-21 sessions and signed off decree by decree.

The King already speaks to the player in person: registration step 4
(`RegistrationController.promptKingOath`) hands over the charter, the estate and
the class weapon and ends with *"Очистіть землю, збудуйте стіни та поверніть
Артанії її колишню велич!"* This chain is the rest of that sentence. No herald,
no second messenger — the first decree arrives as the scroll the King already
gave.

**Every number below is PRINTED by the code that owns it**, not typed here:

```
swift run roi-content spec king
```

Re-run it after touching `content/data/king.json` and paste the result back.

---

## 1. What the chain is

A **linear chain of 43 decrees**, levels 1 to 25 (39 until 2026-11-14, when §6
inserted four). The player holds exactly one at a time; turning it in opens the
next. Two kinds, interleaved:

- **Task decrees** (36) — do a thing: walk, kill, build, craft, upgrade.
- **Level decrees** (7) — reach a level. Only the six levels that unlock an
  estate tier (4, 7, 10, 13, 16, 19) carry one, plus the finale at 25. A level
  that unlocks nothing gets no decree, because a step that pays nothing is a
  screen the player taps through for nothing.

**Array order is the order the player walks it.** The `king` digest replays the
chain in order for exactly that reason: reordering two decrees leaves every id
and every reward identical while changing what the player meets first.

**There is no "decree N of 43" counter on any screen** (2026-09-21, the owner's
call): the player does not need to know where they are in a list, only what is
in front of them.

**After the last the King falls silent.** Nothing new unlocks between levels 21
and 40, so there is nothing for a decree to point at; the chain is extended when
that stops being true, not before. It stopped being true once (2026-11-14, §6):
a plot's levels are bought with silver at any player level, so «Взірцеве
господарство» (a built plot at level 6) sits at level 22.

**`claim_plot` counts a plot the player BUILT** (2026-11-01). Every estate starts
with the hazel in slot 1 (`spec-progression.md` §8), so «Перша ділянка»
(`king.first_ground`) would otherwise be done the moment it opened; a decree that
names a type counts that type, and the validator refuses one naming the hazel
(`king.plot_type_granted`). `harvest_plot` («Урожай») counts a harvest of nuts like
any other.

## 2. What it pays, and the two rules the numbers obey

**The currency follows the level.** Vigor and food up to 16, silver and XP after
it — the pool is the binding constraint early and irrelevant late, where a level
costs hundreds of thousands of XP instead.

**No decree pays more Vigor than the pool at its level can hold.** A grant runs
through `min(maxVigor, vigor + reward)`, so anything above the pool is a number
the player is shown and never receives. The 2026-09-20 draft broke this three
times (🔋150 of a 180 pool, 🔋200 of 195, 🔋300 of 225); `ContentValidator`
refuses it now, and warns above 60% of the pool, where a reward only lands in
full on a nearly empty bar.

**Food is named, not counted as "portions".** A dish is worth anywhere from 10
to 72 Vigor, so a portion count cannot be added to anything — the design draft's
"59 portions" was a total nobody could check. The chain pays 🍗 `food.roasted_meat`
(14 Vigor) up to level 7 and 🍲 `food.hunters_stew` (42) after it.

## 3. The chain

<!-- generated: roi-content spec king -->
**The chain** (`king.json`) — 👑 marks a decree that asks for a level

| # | id | L | conditions | 🔋 | % pool | 🍲 | 🪙 | ✨ |
|---|---|---|---|---|---|---|---|---|
| 1 | `king.step_out` | 1 | reach km 3 | 25 | 24% |  |  |  |
| 2 | `king.first_blood` | 1 | 5 beasts | 25 | 24% | 2× `food.roasted_meat` |  |  |
| 3 | `king.present_yourself` | 2 | arrive in the capital |  |  |  | 60 |  |
| 4 | `king.honest_scales` | 2 | sell to the Trader |  |  |  | 40 |  |
| 5 | `king.work_will_be_found` | 2 | turn in an NPC job | 30 | 27% |  |  |  |
| 6 | `king.deeper_in` | 3 | reach km 7 | 30 | 26% |  |  |  |
| 7 | `king.catch_by_weight` | 3 | 10 beasts | 40 | 35% |  |  | 150 |
| 8 | `king.forest_feeds` | 3 | warehouse 15× `mat.pine_lumber` 15× `mat.river_pebble` 5× `mat.hide` | 40 | 35% |  |  |  |
| 9 | 👑 `king.worthy_steward` | 4 | level 4 | 30 | 25% | 2× `food.roasted_meat` | 50 |  |
| 10 | `king.own_home` | 4 | estate T2 | 60 | 50% |  |  |  |
| 11 | `king.fire_in_the_hearth` | 4 | cook a dish |  |  | 3× `food.roasted_meat` |  |  |
| 12 | `king.first_ground` | 4 | claim a plot | 40 | 33% |  |  |  |
| 13 | `king.harvest` | 4 | harvest a plot |  |  |  | 100 |  |
| 14 | `king.while_youre_away` | 5 | send a passive expedition | 50 | 40% |  |  |  |
| 15 | `king.stone_and_iron` | 5 | warehouse 20× `mat.river_pebble` 8× `mat.iron_ore` |  |  | 3× `food.roasted_meat` | 160 |  |
| 16 | `king.sharp_edge` | 5 | weapon T2 | 40 | 32% |  |  |  |
| 17 | `king.full_storeroom` | 6 | warehouse 40× `mat.pine_lumber` 40× `mat.river_pebble` 10× `mat.hide` | 60 | 46% |  |  |  |
| 18 | `king.good_ground` | 6 | a built plot at level 2 | 30 | 23% |  | 50 |  |
| 19 | 👑 `king.strength_of_a_steward` | 7 | level 7 | 45 | 33% | 2× `food.roasted_meat` |  |  |
| 20 | `king.second_step` | 7 | estate T3 | 65 | 48% |  |  |  |
| 21 | `king.more_on_the_shoulders` | 8 | bag T2 | 70 | 50% |  |  |  |
| 22 | `king.hands_of_a_master` | 8 | smelt 5 `mat.iron` |  |  |  | 100 |  |
| 23 | `king.venom_to_cure` | 9 | brew a tincture | 50 | 34% |  |  |  |
| 24 | 👑 `king.maturity` | 10 | level 10 | 45 | 30% | 2× `food.roasted_meat` |  |  |
| 25 | `king.tempered_steel` | 10 | weapon T3 | 70 | 47% |  |  |  |
| 26 | `king.third_step` | 10 | estate T4 | 75 | 50% |  | 150 |  |
| 27 | `king.science_of_battle` | 10 | build the training ground | 60 | 40% |  |  |  |
| 28 | `king.first_technique` | 10 | learn a technique |  |  | 3× `food.hunters_stew` |  |  |
| 29 | `king.travelling_sack` | 11 | bag T3 | 80 | 52% |  |  |  |
| 30 | 👑 `king.tempered_will` | 13 | level 13 | 60 | 36% | 3× `food.hunters_stew` |  |  |
| 31 | `king.fourth_step` | 13 | estate T5 | 80 | 48% |  |  |  |
| 32 | `king.full_granaries` | 14 | a built plot at level 4 | 75 | 44% |  | 150 |  |
| 33 | `king.stewards_train` | 15 | bag T4 | 85 | 49% |  |  |  |
| 34 | `king.the_lists` | 15 | win a duel |  |  |  | 300 | 8670 |
| 35 | `king.forged_facets` | 15 | weapon T4 | 80 | 46% |  |  |  |
| 36 | 👑 `king.seasoned_steward` | 16 | level 16 | 75 | 42% |  |  |  |
| 37 | `king.fifth_step` | 16 | estate T6 |  |  |  | 200 |  |
| 38 | `king.the_wildwood` | 17 | reach km 26 |  |  |  | 400 | 19660 |
| 39 | 👑 `king.right_hand_of_the_crown` | 19 | level 19 | 75 | 38% |  |  |  |
| 40 | `king.sixth_step` | 19 | estate T7 |  |  |  | 300 |  |
| 41 | `king.royal_steel` | 20 | weapon T5 | 85 | 42% |  |  |  |
| 42 | `king.model_holding` | 22 | a built plot at level 6 |  |  |  | 500 | 46020 |
| 43 | 👑 `king.pillar_of_the_crown` | 25 | level 25 + bag T6 |  |  |  | 1000 | 116960 |

**What the chain pays**

| | 🔋 Vigor | food | food as Vigor | Vigor-equivalent | 🪙 silver | ✨ XP |
|---|---|---|---|---|---|---|
| task decrees | 1345 | | | | 2510 | 74500 |
| level decrees | 330 | | | | 1050 | 116960 |
| **total** | **1675** | 6× `food.hunters_stew`, 14× `food.roasted_meat` | 448 | **2123** | **3560** | **191460** |

43 decrees · 7 of them ask for a level · the chain pays 4.6% of the XP from level 1 to 25 (4207507)
<!-- /generated -->

## 4. What is deliberately not here

**Two decrees were cut on 2026-09-21** and are recorded so they are not
reinvented:

- **"Wear something in every slot"** — unreachable. `EquipmentSlot` has eight
  cases and `items.json` has items for five of them: three `main_hand` and one
  each for helmet, chest, legs and boots. There is no off-hand item and no
  accessory item in the game at all. It comes back when the wardrobe covers the
  slots.
- **"Join or found a guild"** — the owner's cut, not a mechanical one. Worth
  knowing: the guild is now the only shipped system the chain never points at.

**Descriptions and names are not authored yet.** `king.<id>.name` / `.desc` land
in both locales with the screens that render them, and the `requireKey` calls
land with them too — a key the validator requires but nothing renders is the
defect this project has already shipped once.

## 5. What still has to be built

This document and `king.json` are the content half. Still open, in order:

1. **The palace** — a location on Castle Street. It does not exist yet: no
   controller, no locale keys, no artwork. The street's body text mentions it
   only as scenery.
2. **Progress storage** — one row per player, a migration, and the counters the
   event-based conditions need.
3. **Four new hooks** — an NPC job turned in, a dish cooked, a passive
   expedition sent, anything crafted. `beast_kills` reuses the counter that
   already exists; everything else is a state read.
4. **The journal** — decrees 1 and 2 land before the capital is reachable, so
   the 📓 Нотатник is where they live until the palace opens.
5. **The charter** — one message after `registration.complete`, carrying the
   first decree.

---

## 6. Iron, ore and plot levels in the chain and the jobs (2026-11-14)

**Status: DECIDED 2026-11-14 by three rounds of quizzes; built and committed as `5ea1c2b`, fixed by the 11-22 review (§6.10, `6570c79`) — LIVE since the 2026-11-29 17:10 restart.** The owner's ask:
«Продивись на що впливають зміни та запропонуй мені вирішення дивних ситуацій. Особливо мене цікавлять
події які можна додати в квести від палацу та зміна квестів повʼязаних із залізом.» It ships with plot
levels and the forest's ore (`spec-progression.md` §9, `spec-bestiary.md` §13.6): the day those go live the
forest stops yielding iron, and every decree and job below starts to read wrong at once. The NPC jobs are
recorded here too, so the package has one home. §3's generated table shows the chain as it ships today
until `king.json` changes; every number typed below is an owner's pick, and the build re-prints the tables.

### 6.1 What reads wrong after the plot-levels deploy

Before estate T3 iron is only bought (`spec-progression.md` §9.2.22), and the forest yields 🟤 ore that
nothing before T3 can smelt and the trader does not take. *(Since 2026-12-23 the Master smelts it for silver, and that smelt counts neither here nor
for «Виплавка»; and since that night the workshop smelts only after his lesson, §8 there, so «Руки майстра» waits for the lesson as
well: `spec-master-smelts.md`.)*

- **«Камінь і залізо»** (`king.stone_and_iron`, L5) asks 10 🔩 on the warehouse shelf: 200 🪙 at the
  trader against 120 🪙 + 3 🍗 paid back. The ore the player finds does not count, and nothing says where
  iron comes from or that the King takes none of it (8 go to T3, 2 to the bag's step).
- **Ore before T3 is good for nothing**: no sale, no smelt, and its description (the owner's pick, imagery
  only) names no workshop. It invites a discard, while T4 alone takes ≈45 🔩 — ≈180 🟤.
- **«Руки майстра»** (`king.hands_of_a_master`, L8) closes on the first smelt while its line reads
  «🔨 Викувати щось у Майстерні».
- **The Master's «Виплавка»** (`master.smelt`, L7) counts ingots under «🔥 Виплавлено злитків» beside the
  workshop's «🔥 Виплавити», which makes iron, and an ingot is 10 🔩 + 2 🪵 — 40 🟤 + 22 🪵 from ore.
- **The Master's «Ковальська руда»** (`master.ore`, L10) is named for ore and asks 8 🔩.
- **The trader's «Оптовий день»** (`trader.bulk_day`, L6) asks 300 🪙 of sales: two full mines before plot
  levels (140 🪙 each), about ten full level-1 lumberyards (30 🪙) after.
- **Left as they are.** «Дефіцит заліза» (`trader.iron`, L8): the trader sells the iron he asks for, but the
  job pays 101 🪙 for 5 🔩, exactly their price — the 2026-10-11 rule. The workshop's description («Тут залізо
  стає злитками…») does not name the smelt; offered with the copy, not decided.

### 6.2 Decided (the owner, 2026-11-14)

In the order they were made, each with what it was picked over:

1. **«Камінь і залізо» asks 20 🪨 + 8 🟤 on the shelf and pays 160 🪙 + 3× `food.roasted_meat`** («Камінь і
   руда»). It still only reads the shelf. The 160 🪙 are the 8 🔩 the step to T3 takes, bought from the
   trader; the 20 🪨 are that step's pebble; at T3 the 8 🟤 smelt into the 2 🔩 the bag's step takes. Not
   taken: 10 🔩 with a description naming the trader and the Базар; 10 🔩 + 8 🟤 at the old reward.
2. **«Виплавка» counts the iron smelted from ore: 2 🔩** (8 🟤 + 4 🪵; the iron stays with the player), **for
   30 🪙 + 15 XP authored** — 33 🪙 + 306 📖 at L7, half of today's 65 🪙 + 612 📖. The owner's words:
   «Рахувати плавку але зменшити кількість потрібного заліза», then «2 і зменши нагороду». Not taken: 1 or
   3 🔩; 25 🪙 + 20 XP (the small jobs' reward) and 40 🪙 + 20 XP; the ingot with new words; as it is.
3. **«Ковальська руда» asks 8 🟤 from player level 5 for 23 🪙 + 20 XP authored** — 24 🪙 + 242 📖 at L5,
   26 🪙 + 710 📖 at L10. An ore is priced at what it is worth inside iron at the trader:
   (20 − 2 × 4) ÷ 4 = 3 🪙. Ore gets a use before the workshop. Not taken: 24 🟤 from L10 (72 🪙); 8 🔩 under
   a new name; as it is.
4. **«Оптовий день» asks 150 🪙 of sales for 15 🪙 authored** (16 🪙 at L6) — 10% of the target, as before.
   Not taken: 300 kept, 100; rewards of 20 and 10.
5. **Three new kinds of condition**, of the four offered:
   - **`smelt_iron`, an event: «Руки майстра» asks 5 🔩 smelted from ore** in place of anything crafted.
     The same decree in the same place, so no migration; its description stays — «Куплене чужими руками
     нічого не варте» reads true after the iron bought for T3.
   - **`plot_level`, a state: three new decrees — a BUILT plot at level 2 (L6), 4 (L14) and 6 (L22).** The
     hazel does not count, as in «Перша ділянка». Not taken: the hazel counting; one decree at L6.
   - **`brew_tincture`, an event: a new decree at L9** — brew any tincture at the fortune teller.

   Not taken: the armour's enchant (a state, L12). Shown in the table and left: forging an ingot, a lot at
   the Базар, a hire at the stable.
6. **A player already past a new decree's place skips it.** They keep the decree they hold; only its
   position moves. Not taken: the new decree first and back afterwards (a new column), and today's
   `ReseatDecreesById`, which would seat them on the new decree and walk them through every one after it
   again — the events redone, the states paid twice.
7. **The new decrees pay** (as offered): L6 — 50 🪙 + 30 🔋 (the step's silver back); L9 — 50 🔋; L14 —
   150 🪙 + 75 🔋 (as `king.third_step`); L22 — 500 🪙 + 46 020 XP (15% of level 22's step, as
   `king.the_wildwood`). Every Vigor reward sits under 60% of its pool. Not taken: Vigor alone until L16;
   the step's silver back at every one.
8. **Next: this spec, the copy as numbered variants, the build after the owner's yes, the deploy with plot
   levels.**

### 6.3 The chain after it

Two decrees change in place, four are inserted, and the chain grows from 39 to 43 (36 task decrees, 7 level
decrees). By today's numbering (§3):

| where | id | L | asks | pays |
|---|---|---|---|---|
| #15, in place | `king.stone_and_iron` | 5 | warehouse 20× `mat.river_pebble` 8× `mat.iron_ore` | 160 🪙 + 3× `food.roasted_meat` |
| after #17 | *new*, `plot_level` 2 | 6 | a built plot at level 2 | 50 🪙 + 30 🔋 |
| #21, in place | `king.hands_of_a_master` | 8 | `smelt_iron` 5 | 100 🪙 (unchanged) |
| after #21 | *new*, `brew_tincture` | 9 | brew a tincture | 50 🔋 |
| after #29 | *new*, `plot_level` 4 | 14 | a built plot at level 4 | 150 🪙 + 75 🔋 |
| after #38 | *new*, `plot_level` 6 | 22 | a built plot at level 6 | 500 🪙 + 46 020 XP |

The jobs (`quests.json`; the reward authored, scaled at payout by `ProgressionMath.questReward`):

| job | from L | asks | pays (authored) |
|---|---|---|---|
| `master.smelt` «Виплавка» | 7 | counter `ironSmelted` 2 | 30 🪙 + 15 XP |
| `master.ore` «Ковальська руда» | 5 | deliver 8× `mat.iron_ore` | 23 🪙 + 20 XP |
| `trader.bulk_day` «Оптовий день» | 6 | counter `traderSilver` 150 | 15 🪙 |

*Amended 2026-12-19* (players: «Оптовий день» too hard on the first levels — 150 🪙 of sales is ~50 hides or ~30 raw meat;
the owner's picks): «Оптовий день» **from L13**, and for the start a new trader job **`trader.potatoes` «Мішок картоплі»**, L1,
deliver 3× `food.potato`, **21 🪙** authored — +3 against buying the three from the trader (18 🪙), the 2026-10-11 rule; 2× their
sell price. «Шинкар скупив усю картоплю, а люди питають ще. Принесіть 3 картоплини.» It stays in the pool at every level (an upper
level bound was offered and not taken). A potato is 6% of finds at km 1–10 (~1 a 33 fresh steps, against a berry's 25%), a level-1
farm yields 5 a full; picked over 5 for 30 🪙, over «Дрібний торг» (sell 30 🪙) and over 5 duck eggs.

The new decrees' ids, names and descriptions, the three condition lines, the jobs' descriptions and the
counter's label come from the copy round.

### 6.4 What the build needs

- **`KingConditionDTO`:** `smelt_iron` and `plot_level` counted, `brew_tincture` a one-shot. `plot_level`
  may name a plot type; without one it reads BUILT plots only — the hazel left out, as `claim_plot` does.
- **`KingService`:** `plot_level` resolves to the highest level among those plots, live. Two events, each
  beside the counter its site already passes: `ironSmelted` from `CraftingService.craft` for the furnace's
  recipes (amount = iron made, in units), `tinctureBrewed` from `TinctureService.brew`.
- **The validator:** a plot level 2…the top level; a granted type refused; a smelt decree filed below the
  workshop's estate gate (T3's player level) refused, the twin of `king.technique_before_its_floor`.
- **`QuestCounter.ironSmelted`:** in the validator's counter list and `quest.counter.ironSmelted` in both
  locales; ticked by the furnace; `master.smelt` reads it. `ironIngotForged` loses its only job — the build
  says what it did with the counter, for the owner's review.
- **The migration of decision 6:** every `king_progress` row re-seated on the index its OWN decree has in the
  new order; a finished row stays finished; `ready_notified_index` follows the same way; the counter is
  kept. A pure function beside `KingChainReseat`, with tests; the body in one transaction; rehearsed on a
  scratch Postgres before the deploy.
- **Content:** `king.json`, `quests.json`, both locales. ~~The manifest at schema v35~~ — the build kept v34
  (§6.8).
- **Generators and digest:** `roi-content spec king` names the new kinds; §3 here and `spec-economy.md`'s
  faucet are re-printed; `king`, `quests` and `records` are expected to move, predicted before the edit.
- **Records:** `CLAUDE.md` (39 → 43, the condition count, the third migration shape), the auto-memory,
  README, and the live-ops FAQ after the deploy.

### 6.5 Before the deploy — read off the Pi on 2026-11-14

A read-only snapshot of `ArtaniaDB`, with the owner's permission (the first attempt that day had been refused by the
session's permissions). **Read it again before the restart** — players move.

- **50 registered players, every one with a `king_progress` row; 17 fought in the 7 days before.**
- **#15 «Камінь і залізо»: nobody stands on it**; 33 stand before it, 22 of them on the first two decrees.
- **#21 «Руки майстра»: one player** (L7, estate T3, counter 0). After the deploy they need 5 🔩 smelted, 20 🟤 +
  10 🪵: about a day with a Рудня, about nine walks to km 20 without one.
- **The shift (decision 6):** 15 rows stand past the L6 insertion, 13 past the L9, 5 past the L14 and 1 (the chain
  finished, L26) past the L22. 35 stand before all four. By old index: 0–16 stay, 17–20 move +1 (2 rows), 21–28 +2
  (8), 29–37 +3 (4), the finished row 39 → 43.
- **Open jobs whose ask changes:**
  - «Виплавка» — two rows already done under the old ask (an ingot forged, 1/1, marked ready, not turned in);
  - «Ковальська руда» — two rows (L26 since 10-31, L19 since 11-13); a delivery, so nothing is stored;
  - «Оптовий день» — two rows at 0.
- **Plots:** all 120 rows at tier 1 (coop 12, farm 15, forest 15, hazel 50, mine 28) — plot levels need no
  migration of their own.
- **Herbs and trophies held** (bag + warehouse): thyme 110, St John's wort 95, wormwood 67, pasque flower 23;
  venom 59, feather 40, fang 71, horn 49, claw 11. The fortune teller's jobs (`spec-tinctures.md` §7) can be done
  from stock by about a dozen players on the first day.
- **The changed jobs' last 7 days** (current levels, `questReward`'s silver):

  | job | turned in | levels | 🪙 then | 🪙 under §6 |
  |---|---|---|---|---|
  | «Ковальська руда» | 12 | 10–19 | 2,015 | 328 |
  | «Виплавка» | 12 | 9–19 | 847 | 425 |
  | «Оптовий день» | 15 | 10–19 | 532 | 263 |

  −2,378 🪙 a week across the server. The three boards were turned in 222 times that week (80 / 71 / 71), so a
  fourth used as much would pay about +2,200 🪙 (≈30 🪙 a job at those levels): about flat in all, moved from the
  mid-level iron jobs to everyone.

**Decided on these numbers (the owner, 2026-11-14):**
1. **The two «Виплавка» rows done under the old ask stay done.** The deploy's migration sets every open
   `master.smelt` row that had reached the old target (progress ≥ 1) to the new target, 2 — one statement, inside
   the migration's transaction; their `ready_notified` is already set, so no second notice goes out. Not taken: a
   line in the pre-restart `/news`; nothing.
2. **The two open «Ковальська руда» rows are left alone**: after the restart they ask 8 🟤 at the new price. Not
   taken: a line in the pre-restart `/news`. Their `ready_notified` is cleared by the deploy's migration since
   2026-11-22 (§6.10), so a row announced under the iron is announced again under the ore.
3. **«Руки майстра» stays at 5 🔩** (offered again beside «Виплавка»'s 2, with the player who stands on it). Not
   taken: 2 or 3.

### 6.6 The copy (2026-11-14, by quiz)

The owner asked for the copy as a quiz; every question showed the card as the player will see it, and the
recommended option was picked every time. Ukrainian below; the English lines are written at the build from these.

| what | uk |
|---|---|
| `king.stone_and_iron` — the description (the name stays) | «Хто викидає руду, той купує залізо. Складіть на склад камінь і руду.» |
| new, L6 — level 2 | «Добра земля» — «Земля віддає стільки, скільки в неї вкладено. Ліщина росла тут і без вас — покращіть до другого рівня ділянку, яку ви збудували самі.» (§6.10; it read «Покращіть одну зі своїх ділянок до другого рівня.») |
| new, L9 — a tincture | «Отрута на ліки» — «Пуща лікує тим самим, чим і ранить. Зваріть у ворожки настоянку.» |
| new, L14 — level 4 | «Повні засіки» — «Засіки повні не тоді, коли щастить, а коли ділянки доглянуті. Покращіть одну зі збудованих до четвертого рівня.» (§6.10) |
| new, L22 — level 6 | «Взірцеве господарство» — «Такі ділянки Корона показує гостям. Доведіть одну зі збудованих до шостого, найвищого рівня.» (§6.10) |
| `king.cond.smelt_iron` | «🔥 Виплавлено заліза» — the same line as the job's counter |
| `king.cond.plot_level` | «⬆️ Рівень збудованої ділянки» (§6.10; it read «⬆️ Рівень ділянки»; with U+FE0F — the quiz's preview dropped it) |
| `king.cond.brew_tincture` | «🧪 Зварити настоянку у ворожки» |
| `master.smelt` — the description (the name stays) | «Доведіть, що знаєте горно, — виплавте з руди два шматки заліза.» |
| `quest.counter.ironSmelted` | «🔥 Виплавлено заліза» |
| `master.ore` — the description (the name stays) | «Майстрові бракує руди для горна. Принесіть 8 грудок залізної руди.» |
| `trader.bulk_day` — the description | «Продайте крамареві товару на 150 срібла.» (only the number moves) |
| `workshop.description` | «Робочий куток маєтку: ковадло біля горна. Тут руда стає залізом, залізо — злитками, зброя — гострішою, сумка — місткішою, а зношене спорядження — знову сировиною.» — a caption under the estate's picture since 2026-11-10, so the build measures the workshop's worst screen against 1,024 |

«Руки майстра» keeps its name; its description's second sentence changed on 2026-11-22 (§6.10). The new decrees' ids
are the build's, named after these names.

### 6.7 Decided with it: the fortune teller's job board

In the same session the owner asked for jobs at the fortune teller, and she became the fourth quest NPC — herbs,
venom, feather and a brew, paid in 🪙 + 🍖. Recorded in her own spec, `spec-tinctures.md` §7. It shares one hook with
§6: `TinctureService.brew` ticks both the King's `tinctureBrewed` and her board's counter.

### 6.8 What the build decided on its own (2026-11-14, for the owner's review)

- **Schema v34, not v35.** No binary that reads v34 has been deployed (the Pi runs v33; plot levels never ran against
  Telegram), so the package joined v34 under the same number, as the Rysak joined v33 (`ContentSchema`).
- **`EstateTierGates` moved into `ROIContent`.** The smelt rule compares a decree's level with the player level that
  buys `EstateTierGates.workshop`; a copy of the number inside the validator is the drift the file exists to stop. The
  game reaches it unchanged.
- **Two more validator rules than §6.4 named:** `king.ask_without_a_recipe` (a smelt or a brew with no recipe of
  that category would wait forever) beside `king.plot_level_out_of_range` and `king.smelt_before_the_workshop`. And
  a field another kind reads is now refused on EVERY kind — a `claim_plot` carrying materials used to pass. Each rule
  has a failing test, and four were mutation-checked (the range, the workshop, the reseat, the old counter).
- **The ingot's counter is gone.** `QuestCounter.ironIngotForged`, its hook in the craft funnel, its name in the
  validator and its label in both locales: no job counted the ingot after «Виплавка» moved to the smelt. A file that
  names it again is refused.
- **The furnace still ticks `crafted` too** — a smelt IS a craft in the workshop; it only matters if a decree asks
  `craft_any` again, and none does.
- **The copy that names the boards names her** («…у Крамаря, Майстра, Шинкаря й Ворожки»): `tutorial.capital_hint`
  and `quest.rollover.notification`, in both locales.
- **The migrations guard their content.** Each refuses to run (and so to be recorded) against content that is not
  this change: `ShiftDecreesPastInserts` a chain that drops or reorders an old decree or adds none,
  `KeepSmeltJobsDone` a «Виплавка» that does not count `ironSmelted`.
- **Measured:** `validate --strict` clean; 676 tests; `simulate --strict` 0 broken bands, the same 15 warnings; the
  digest moved `king`, `quests` and `records` alone, as predicted — `records 6771a3174556dff3`, `quests
  dbc5fbf1c8f887f3`, `king 274b31695b6c84f1`, content hash `4380e205`, COMBINED `ade0ede196fb4257`; two generated
  blocks re-printed (§3 here, the faucet in `spec-economy.md`), 20 of 20 reproduce.
- **Rehearsed on a scratch Postgres:** the Pi's state seeded (13 decree rows at old positions with stale and current markers,
  six job rows), then both migrations over it: 10 of 13 rows moved with the right skips and markers, the counters kept, the two
  done «Виплавка» rows at 2/2, the rest untouched; then the real services — «Камінь і залізо» done at 20 🪨 + 8 🟤 and not at 7
  ore, one smelt of two ticking «Руки майстра» (1 carried + 2) and «Виплавка» (2/2, 34 🪙 at L9), «Добра земля» blind to the hazel
  and done by a mine at 2, one brew closing «Отрута на ліки» and «Варево», her board's herbs line and title — 93 of 93; a fourth
  boot moved nothing (47 of 47). Each migration mutated failed 9 checks.
- **The review before the commit (2026-11-15, an independent read of the code) found three defects, fixed:**
  - both migrations checked the content BEFORE reading a row, so a fresh database — which boots every migration in one
    batch, before anyone plays — would stop booting once a later edit moved the chain or «Виплавка»; each now asks only
    when there are rows to rewrite (a fresh database with a 42-decree chain booted in the rehearsal);
  - two decrees changed their ask IN PLACE, and the shift carried their counter and ready marker: «Руки майстра»
    (craft anything → 5 iron smelted) would have read a craft as a smelt and swallowed the real completion's notice.
    **The owner: done stays done**, as for «Виплавка» — a row that met the old ask is set to 5/5; below it, 0 stays 0.
    «Камінь і залізо» (10 🔩 → 20 🪨 + 8 🟤) is a live read, so nothing can be kept done; its old marker is let go, so
    meeting the new ask is announced;
  - §6.4's "a granted type refused" was missing on `plot_level` (a named hazel would have been counted): now
    `king.plot_type_granted` there too, with a failing test.
  Rehearsed again: 107 of 107, then 55 of 55.

### 6.9 The jobs' XP grows slower (2026-11-14, later — decided and built)

Shown the four boards, the owner: «Мені не подобається великий скачок по досвіду у нагородах майстра. Запропонуй
зменшений варіант». A job's XP rode the kills' curve, `xp × L^1.55`, so «Випробування клинка» (40 authored) paid
40 / 485 / 1,419 / 4,156 📖 at L1 / 5 / 10 / 20 — always about three kills, and in a share of the level falling from
33% to 1.9% (0.6% at L40). Offered: half the authored XP (data only, level 1 halved too), `L^1.25`, `× L`, or as it
was. **Picked: `L^1.25`** — a knob of its own, `economy.questRewards.xpExponent`, so level 1 pays as before and L20
about 59% less: 40 / 299 / 711 / 1,692 📖. The Master alone pays XP, so his board is what moves:

| job (authored XP) | L1 | L5 | L10 | L20 | L40 |
|---|---|---|---|---|---|
| «Випробування клинка» (40) | 40 | 299 | 711 | 1692 | 4024 |
| «Холодне горно», «Точило», «Ковальська руда» (20) | 20 | 150 | 356 | 846 | 2012 |
| «Виплавка» (15) | 15 | 112 | 267 | 634 | 1509 |

So §6.2.2's «Виплавка» pays 33 🪙 + **171** 📖 at L7 (it read 306), and §6.2.3's «Ковальська руда» 24 🪙 + **150** 📖
at L5 and 26 🪙 + **356** 📖 at L10 (they read 242 and 710). The decrees' XP is authored per decree and does not move;
`simulate` does not count a job's XP, so the pace does not move either.

**Built:** `QuestRewardTuningDTO.xpExponent` (required), `ProgressionMath.questReward` reading it instead of
`mobXP.exponent`, the digest hashing it (only `tuning` moved: `3f1b3b14b94825c9` → `3c0cde1786885b5b`; content hash
`58430cf4`, COMBINED `fa25bd84d5d463ff`), and two validator rules — `tuning.economy.quest_xp_exponent_negative`
(an error below 0) and `tuning.economy.quest_xp_outgrows_kills` (a warning above the kills' exponent). 678 tests;
the rule and the formula each mutation-checked.

**Then flat silver and Vigor were weighed and declined** (the same day). The owner asked to drop the level growth of a
job's silver and Vigor, keeping only the Master's XP growth, and for average values. Shown: three flat sets — the
average from a job's level to L20 (small jobs 30 🪙 + 30 🍖, a day's silver 147 / 153 / 153 / 153 at L1 / 8 / 20 / 40
against today's 123 / 143 / 165 / 205), the average to L40, and today's level-1 numbers with the break-even floors.
The owner: «Залишаю все як є, з приростом». Silver keeps `silverPerLevel` 0.015 and Vigor the pool it refills; do not
re-propose flat job rewards unasked.

### 6.10 The pre-deploy review's fixes (2026-11-22, by quiz)

Three independent reviews of the eight unpushed commits (2026-11-16) found nothing that blocks the deploy and thirteen
things worth a decision. The owner asked for the ones to fix before the deploy as a quiz and picked the recommended
option every time:

1. **The hazel and the three plot-level decrees.** `plot_level` counts the plots a player BUILT (§6.2.5), and the copy
   said «одну зі своїх ділянок» — the hazel is «Ділянка 1» and its step the cheapest (10 🪵 10 🪨 + 10 🪙), so the
   first player to raise it would see «(1/2)» stand. The condition line reads «⬆️ Рівень збудованої ділянки» ("⬆️ Built
   plot level"), «Добра земля» «…Ліщина росла тут і без вас — покращіть до другого рівня ділянку, яку ви збудували
   самі.», the other two «…одну зі збудованих…». Not taken: «⬆️ Рівень ділянки (крім ліщини)»; the bare word
   «збудованих» in «Добра земля»; «…— ліщина, що дісталася вам даром, не рахується»; the copy as it was.
2. **«Руки майстра»** asked «Виготовте щось самі.» under a condition of 5 🔩 smelted; it reads «Куплене чужими руками
   нічого не варте. Розпаліть горно й виплавте залізо з власної руди.» ("…Light the forge and smelt iron from your own
   ore."). Not taken: «Виплавте залізо самі.», «Нехай перше залізо вийде з вашого власного горна.», «Виплавте залізо з
   руди своїми руками.».
3. **«Ковальська руда»'s notice.** Nothing ever clears `quest_progress.ready_notified`, so an open row announced ready
   under 8 🔩 would never be announced under 8 🟤. `KeepSmeltJobsDone` clears it on every open `master.ore` row, inside
   its transaction and ahead of its early return (it asks no content). Not taken: reading the Pi first; nothing.

Decided in the same quiz, outside the chain: a find the full bag took none of prints «4 🟤 Залізна руда» without «+»
and bold; the fortune teller's tincture card and the workshop's smelt card print `QuestWarning`'s «⚠️ Взяте
замовлення: …» lines, and — asked next, on a side note — the kitchen's dish card (every dish takes the boards the trader's
and the Master's jobs wait for; the meat, nuts and berries the innkeeper's), then the ingot's (10 🔩 the trader's
«trader.iron» waits for): every recipe card the estate draws; `PollWatchdog` measures on `ContinuousClock`, because the
Pi's clock steps hours forward after a reboot and `Date()` read the step as a frozen poll loop. Proposed to leave as
they are, on the review's advice (the owner was not quizzed on these, so they stay open in `TODO.md`): the arena riposte ignoring the level gap (measured: the stronger still wins ≥ 85% three
levels apart), a double tap on the single smelt and «×5» (with the other open double taps), the old chat buttons,
a duel open at the restart (look at the arena's lobby first), and «Камінь і залізо» asking 8 🟤 before «Добра земля»
(read how many stand on it a week after the deploy).
