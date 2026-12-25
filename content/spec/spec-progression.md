# Content spec — Progression

**Status: approved 2026-08-31.** Phase 9 of the pre-release rebalance. The three
decisions this document was written to force are in §5; the rest is the skeleton
the other four specs hang from.

This is the skeleton the other four specs hang from — how long a life is, what a
level costs, what each one unlocks, and where in the world a player of that level
belongs. The bestiary fills the bands, the item spec fills the slots, the economy
spec prices both.

**Every number below is PRINTED by the code that owns it**, not typed here:

```
swift run roi-content spec progression     # the XP ladder and the stat line
swift run roi-content spec gates           # techniques, estate, bag
```

Re-run either after touching `tuning/progression.json`, `tuning/combat.json`,
`estate_upgrades.json` or `bags.json`, and paste the result back. A spec that
quotes numbers by hand is a fourth copy of the same curves and starts rotting the
moment a coefficient moves.

---

## 1. What is already decided

These came out of Phases 5–8 and are **not** open here. They are restated because
the rest of the document leans on them.

| | |
|---|---|
| Level cap | **40** |
| XP curve | `xpToNext(L) = max(round(11.4 · L^3.30), 120 · L)` |
| Mob XP | `mobXP(L) = 26 · L^1.55 × archetype.xpMultiplier`, scaled by the level gap |
| Stat growth | proportional every level: HP ×(1+0.056·(L−1)), ATK ×(1+0.100·(L−1)), ratings ×(1+0.085·(L−1)) |
| Vigor pool | `100 + 5L`, and it does **not** regenerate (Phase 8E) — food is the only income |
| Death | the whole unequipped backpack, unchanged |
| Pace | 78–87 days of perfect play on a tended estate |

> *Amended 2026-10-02.* Mob XP is no longer scaled by the level gap: `xpLevelDiff.perLevel`
> is 0, so a kill pays its full reward at any player level, and the archetype multiplier
> is 1.0 for every archetype, so XP depends on the creature's number alone
> (`spec-bestiary.md` §10.2, §10.4). The table above is the state this spec was approved
> in. *Amended 2026-12-25:* the level gap scales it again — 5 levels free, then −5% each, never
> below 70% (`spec-bestiary.md` §17).

> *Amended 2026-12-22 (the owner).* The late levels cost more. Leaving level L costs
> `max(round(11.4 · L^3.30 · late), 120 · L)`, where `late = min(2, 1 + 0.15 · (L − 15))` above
> level 15 and 1 up to it (`tuning/progression.json` → `xpCurve.late`): ×1.15 at 16, ×1.30 at 17,
> … ×1.90 at 21, ×2 from 22. Levels 1–15 did not move, because the top player stood at 15 that
> day and the profile prints the cost of the level being climbed. A ramp and not a flat ×2: the
> step 15 → 16 goes from +24% to +42%, where ×2 at once would have been +147%. The key is
> optional; without it the curve is the bare power law. Why, and the leaders' numbers:
> `.memory/rebalance.md` → "The late levels' markup".

---

## 2. The ladder

<!-- generated: roi-content spec progression -->
| L | XP to next | cumulative | % of the climb | max Vigor | warrior HP/ATK/DEF | archer HP/ATK/DEF | mage HP/ATK/DEF |
|---|---|---|---|---|---|---|---|
| 1 | 120 | 0 | 0.0% | 105 | 120/12/12 | 90/14/8 | 80/15/6 |
| 2 | 240 | 120 | 0.0% | 110 | 127/13/13 | 95/15/9 | 84/17/7 |
| 3 | 428 | 360 | 0.0% | 115 | 133/14/14 | 100/17/9 | 89/18/7 |
| 4 | 1,106 | 788 | 0.0% | 120 | 140/16/15 | 105/18/10 | 93/20/8 |
| 5 | 2,309 | 1,894 | 0.0% | 125 | 147/17/16 | 110/20/11 | 98/21/8 |
| 6 | 4,215 | 4,203 | 0.0% | 130 | 154/18/17 | 115/21/11 | 102/23/9 |
| 7 | 7,010 | 8,418 | 0.0% | 135 | 160/19/18 | 120/22/12 | 107/24/9 |
| 8 | 10,892 | 15,428 | 0.0% | 140 | 167/20/19 | 125/24/13 | 111/26/10 |
| 9 | 16,066 | 26,320 | 0.1% | 145 | 174/22/20 | 130/25/13 | 116/27/10 |
| 10 | 22,746 | 42,386 | 0.1% | 150 | 180/23/21 | 135/27/14 | 120/29/11 |
| 11 | 31,153 | 65,132 | 0.2% | 155 | 187/24/22 | 140/28/15 | 125/30/11 |
| 12 | 41,515 | 96,285 | 0.3% | 160 | 194/25/23 | 145/29/15 | 129/32/12 |
| 13 | 54,065 | 137,800 | 0.4% | 165 | 201/26/24 | 150/31/16 | 134/33/12 |
| 14 | 69,044 | 191,865 | 0.5% | 170 | 207/28/25 | 156/32/17 | 138/35/13 |
| 15 | 86,697 | 260,909 | 0.7% | 175 | 214/29/26 | 161/34/18 | 143/36/13 |
| 20 | 392,050 | 1,173,390 | 3.1% | 200 | 248/35/31 | 186/41/21 | 165/44/16 |
| 25 | 935,701 | 4,207,507 | 11.0% | 225 | 281/41/36 | 211/48/24 | 188/51/18 |
| 30 | 1,707,792 | 10,301,532 | 27.0% | 250 | 315/47/42 | 236/55/28 | 210/59/21 |
| 35 | 2,840,268 | 20,945,591 | 55.0% | 275 | 348/53/47 | 261/62/31 | 232/66/23 |
| 40 | — | 38,099,846 | 100.0% | 300 | 382/59/52 | 287/69/35 | 255/74/26 |

Total to the cap: **38,099,846 XP**.
<!-- /generated -->

**The shape of that table is the first thing to look at.** Levels 1–15 — the band
the plan says to author in full — are **0.7% of the whole climb** (1.3% before 2026-12-22). Levels 30–40
are 73.0% of it. The authored content therefore covers the part every player
sees and almost none of the time they spend; the generated draft above 15 carries
the rest. That is not an argument against authoring 1–15 first. It is an argument
for being honest that "levels 16–40 generated as a draft" means *most of the
game*, and for revisiting them before anyone reaches them rather than after.

---

## 3. What each level unlocks

<!-- generated: roi-content spec gates -->
**Techniques** (`tuning/combat.json` → `techniques`)

| technique | unlocks at | second use at |
|---|---|---|
| `special_atk` | 10 | 17 |
| `special_def` | 15 | 20 |
| `super` | 20 | 21 |

**Training Ground** (`training_ground.json`) — a room of the house, one technique per level

| level | teaches | player level | silver | materials |
|---|---|---|---|---|
| 1 | `special_atk` | 10 | 150 | 30× `mat.pine_lumber` 20× `mat.river_pebble` 5× `mat.hide` |
| 2 | `special_def` | 15 | 400 | 40× `mat.pine_lumber` 30× `mat.river_pebble` 10× `mat.iron` 8× `mat.hide` |
| 3 | `super` | 20 | 800 | 60× `mat.pine_lumber` 40× `mat.river_pebble` 15× `mat.iron` 3× `mat.iron_ingot` 10× `mat.hide` |

**Estate** (`estate_upgrades.json`) — the plot slots are the daily Vigor budget;
the creatures column is the forest's HP and ATK at that tier (`tuning/combat.json`
→ `estateScaling`, `spec-bestiary.md` §11)

| tier | player level | plot slots | warehouse cap | creatures |
|---|---|---|---|---|
| T1 | start | 1 | 200 | ×1 |
| T2 | 4 | 2 | 400 | ×1.1 |
| T3 | 7 | 3 | 600 | ×1.2 |
| T4 | 10 | 4 | 800 | ×1.3 |
| T5 | 13 | 5 | 1200 | ×1.4 |
| T6 | 16 | 6 | 1600 | ×1.5 |
| T7 | 19 | 7 | 2000 | ×1.6 |

Slot 1 is granted at every tier: `hazel` yields 5 `food.forest_nuts` a full (5 hours) at level 1 — never built, never counted as a plot the player built, planted ripe when the estate is named

**Bag** (`bags.json`) — gated on the ESTATE, not the player level

| tier | estate level | slots |
|---|---|---|
| T1 | start | 25 |
| T2 | T3 | 35 |
| T3 | T4 | 45 |
| T4 | T5 | 60 |
| T5 | T6 | 75 |
| T6 | T7 | 90 |

**Weapon** (`weapon_upgrades.json`) — gated on the PLAYER level (`spec-items.md` §9);
the first reforge is the Master's lesson, the rest the workshop's

| tier | player level | where | `gear.rusty_sword` ⚔️/💥/🎯 | `gear.simple_bow` ⚔️/💥/🎯 | `gear.wooden_staff` ⚔️/💥/🎯 | durability |
|---|---|---|---|---|---|---|
| t1 | 1 | starter | 7 / 3 / 3 | 6 / 3 / 3 | 7 / 5 / 1 | 30 |
| t2 | 5 | the Master's lesson | 11 / 5 / 5 | 10 / 5 / 5 | 11 / 8 / 2 | 40 |
| t3 | 10 | workshop | 16 / 8 / 6 | 14 / 8 / 8 | 16 / 13 / 3 | 50 |
| t4 | 15 | workshop | 21 / 10 / 8 | 20 / 11 / 11 | 21 / 17 / 3 | 70 |
| t5 | 20 | workshop | 27 / 12 / 10 | 24 / 13 / 13 | 26 / 21 / 4 | 100 |
| t6 | 25 | workshop | 32 / 14 / 12 | 29 / 16 / 16 | 31 / 25 / 5 | 120 |
| t7 | 30 | workshop | 36 / 17 / 14 | 33 / 18 / 18 | 36 / 29 / 6 | 140 |
| t8 | 35 | workshop | 42 / 20 / 16 | 38 / 21 / 21 | 41 / 34 / 7 | 160 |
| t9 | 40 | workshop | 47 / 22 / 17 | 43 / 23 / 23 | 45 / 37 / 8 | 180 |
<!-- /generated -->

Three things are worth noticing in that table before approving it.

**Levels 1–3 have no estate at all** — tier 1 clears no land, and the first plot
opens at tier 2, player level 4. Decided in Phase 8E and kept deliberately: with
no Vigor regeneration the first days are lived off the trail, which is what gives
the estate a reason to exist.

> **Amended 2026-09-01 by `spec-economy.md` §2.** This paragraph used to end
> *"XP there is tiny (about eleven kills to reach level 4), so it is hours, not
> days."* **Eleven kills reaches level 2.** Level 4 is 788 XP — 120 + 240 + 428
> off the table above — which at the shipped boar's 10 XP is **79 kills**, and at
> ~16.8 Vigor a kill against 8.4 returned as meat is **664 Vigor of deficit
> against a 105 pool**. The opening is not short; it is short by six pools.
>
> **Why it works anyway, which is the part that was never written down:** the
> boar is `trash` (XP ×0.4) and it is the only creature at km 1–3, but the next
> creature along pays for the walk many times over — the shipped moose is level 6
> from km 6 and worth **418 XP, forty-two boars** (223 XP and twenty-one boars
> once `spec-bestiary.md` §3's re-spread lands). The intended opening is **to walk
> deeper than is comfortable**, immediately. Depth is the difficulty dial from the first hour,
> not from the first plot. `spec-economy.md` §7 asks for a simulate band that
> measures this stretch before anyone retunes it.
>
> **Amended again 2026-09-02, by the band §7 asked for.** Two things above are
> now stale. (a) *"the shipped moose is level 6 from km 6 worth 418 XP"* — the
> re-spread landed in Phase 10, so the moose **is** level 4 from km 4 at 223 XP,
> and the parenthetical is the shipped truth rather than the pending one.
> (b) The **664 Vigor of deficit is 374**, and the 79 kills are **92.2**: that
> ledger credited the boar with cooked meat across a stretch where the kitchen is
> locked (it is an estate room, opening at the level this stretch ENDS at) and
> counted no foraging, while 79 is the flat 788 ÷ 10 before the level-gap scaler.
> The conclusion this paragraph draws is **strengthened, not weakened** — km 1
> nets −335 and km 4 nets +44, so walking deeper is not merely faster, it is what
> makes the opening solvent at all. Measured table in `spec-economy.md` §2,
> printed by `roi-content spec opening`.
>
> **Amended 2026-11-01 — §8.** Tier 1 has one slot now: the hazel's. Every estate starts
> with a plot of nuts in slot 1 that the player never chooses, so levels 1–3 have a small
> income at home — and still no plot of their own choosing. The slots column above counts
> the hazel's slot at every tier, and the line under the table names it.

**The bag is gated on the ESTATE, not on the player.** Bag T2 needs estate T3,
which needs player level 7 — so a player carries 25 slots for the first seven
levels. That chain is intentional (the estate is the spine of progression) but it
is stated here because nothing else says it out loud.

**The second-use gates cluster at the top.** Special attack unlocks at 8 and
doubles at 17; defence at 11 and doubles at 20; the Super at 14 and doubles at
21. Levels 17–21 hand out three upgrades in five levels and then nothing for
nineteen. See the open questions below. *(Amended 2026-12-15, the owner: the techniques open at 10 / 15 / 20 —
`special_def` from 11 to 15, the Super from 14 to 20; the second uses stay 17 / 20 / 21, so the Super's comes one level
after it opens. `simulate --levels 15,19`: the kit's elite-fight saving there fell from 16–20% of the rounds to 9–11%;
from level 20 it is unchanged, and the pace to 40 did not move.)*

---

## 4. Where a level belongs in the world

The wilderness is measured in kilometres of depth, and the shipped roster already
implies a rule that has never been written down:

> **An enemy of level N spawns from km N to km N+9.**

> *Superseded 2026-10-02 by `spec-bestiary.md` §10.* A creature's number is its rung on
> the depth ladder, not a player level, and its band is km 3N−3…3N+1. The last
> creature's band is stretched to the horizon at km 49. Everything below in this section
> is the rule as approved and as it shipped until then.

Every shipped band obeys it — as of Phase 10, boar L1 at km 1–10, moose L4 at km
4–13, bison L7 at km 7–16, lynx L10 at km 10–19, wolf L13 at km 13–22, bear L16
at km 16–25 — with the one elite (L22, km 22–**40**) stretched wider because
nothing else lives out there. That stretch is not decoration: applying the plain
rule to it opens a nine-kilometre hole at km 32–40 where exploration rolls no
encounter, and the validator refuses the bundle (`enemy.depth_gap`). It closes
when something is authored to live past km 31, and not before.

Read from the player's side it says: **at km K you meet levels K−9 through K**.
So a player is level-matched at the shallow edge of a band and progressively
out-levelled the deeper they walk, which is exactly the risk curve the design
wants — depth is the difficulty dial, and it is the player's hand on it.

Two consequences worth approving explicitly:

- **The elite floor of level 14 becomes a place**: elites cannot appear before km
  14. That is the spatial meaning of the rule Phase 8D put in the validator.
- **The wilderness has a content horizon at km 49**, and it is `maxLevel + 9` by
  the rule above: a level-40 enemy spawns to km 49, so nothing can live deeper
  until the cap moves. **Decided:** the deep foraging band was extended from km
  40 to 49 to match, so the trail keeps feeding a player out to the horizon
  instead of going silent at km 40 while enemies still spawn. Content for km
  26–49 arrives after the rebalance; the band is already there to hold it.
  The change is provably inert for everything shipped today — the digest's
  forage replay walks km 1–40 and did not move.

The lore's three zones (`content/lore.md` §7: shallow 1–10, medium 10–20, deep
20–35) and the foraging bands shipped in `zones.json` (1–2, 3–5, 6–40) **do not
agree with each other or with the enemy bands.** The foraging split is the oldest
of the three. Reconciling them is the bestiary spec's job; this document only
fixes the level↔km rule they must all obey.

---

## 5. Decisions (approved 2026-08-31)

**The authored band is levels 1–25**, not the plan's 1–15. That is 12.8% of the
climb rather than 1.3%, and it covers the whole period in which a player is still
learning the game: every technique gate (10 / 11 / 14, since 2026-12-15 10 / 15 / 20 — bought as levels of the
Training Ground since 2026-09-27, the first one moved from 8 with the room's T4
gate — second uses at 17 / 20 / 21) and every estate tier (to T7 at level 19) lands inside it. Levels 26–40 stay
a generated draft from the same curves. `spec-bestiary.md`, `spec-items.md` and
`spec-sets.md` all author to 25.

**Nothing new unlocks between 21 and 40, and that is deliberate for now.** The
hole is real — 78% of the XP with only stat growth and gear in it — but the game
is going into testing before it goes into anyone's hands, and what fills that
band is better decided after the rebalance has been played than guessed at now.
Recorded here so it is a decision with a reason rather than an oversight nobody
noticed: **the second-use gates stay at 17 / 20 / 21 and the ladders stay where
they are.**

**Past km 40 the deep zone continues** rather than ending in a wall. Applied
above: `zones.json` → `zone.deepwood` now covers km 6–49, the horizon the
level↔km rule implies. Later content goes there.

## 6. What this spec does NOT cover

- Which creatures live in which band — `spec-bestiary.md`.
- What drops, and what it is worth — `spec-items.md`, `spec-economy.md`.
- Set bonuses and their sources — `spec-sets.md`.
- Levels 26–40 as authored content. They are a generated draft by decision, and
  the band above is where that decision was taken.

---

## 7. What a plot costs (2026-10-24)

### 7.1 What was asked

Players asked for a plot to cost resources. Until then building one was free: pick a type,
read the card, «✅ Будувати». A plot can never be rebuilt or changed (the card says so), so
the price is paid once for the life of the account.

### 7.2 Decided 2026-10-24 (the owner)

1. **The first proposal was sent back.** It gave every type the same frame of 10 🪵 + 10 🪨
   plus one item of its own (3 🥔 · 3 🥚 · 1 🔩 · 1 🔩); the owner asked for something more
   varied, with clay and iron in it.
2. **Every type has a recipe of its own, four materials each** — of two diversified sets, the
   fuller (the leaner had three each). The farm is the only one without clay, the coop the only
   one without iron, and pebbles and hides — the materials warehouses hold most of — are asked
   for too:
   - farm — a fence 🪵, a harness 🟫, a ploughshare 🔩, seed potatoes 🥔;
   - coop — a frame 🪵, a floor 🪨, clay-daubed walls 🧱, eggs to hatch 🥚;
   - sawmill (`forest`) — the saw frame and its wheel 🪵, a foundation 🪨, the saws 🔩, a dam 🧱;
   - mine — pit props 🪵, bellows 🟫, picks 🔩, a forge 🧱.
3. **The player's Nth plot costs N recipes, and the first leaves out clay and iron** — over
   ×N with clay and iron from the first plot, and over one price for all six. Without the
   exception the first mine would have cost more than the estate step that opens its slot.

### 7.3 The rule

- **N counts the plot being built**: the player's plots plus one, never the slot index — a
  slot can be claimed out of order, and the price is about how much land the estate already
  works.
- The Nth plot pays its type's `buildCost` × `build.multiplierByPlotNumber[N − 1]`; past the
  table the last multiplier holds. The first plot leaves out `build.firstPlotLeavesOut`.
- It is drawn from the bag first and the warehouse for the rest, the estate's policy, and paid
  in one transaction with the plot row: a plot that cannot be rebuilt is paid in full or not
  built at all.
- **The plots built before the rule stay as they are.** Nobody is charged for them.

<!-- generated: roi-content spec gates -->
**Plots** (`plots.json`) — the player's Nth plot costs its type's recipe × N's multiplier;
the first plot leaves out `mat.clay` `mat.iron`; `hazel` is granted, never built, and N never counts it

| plot | × | `farm` | `forest` | `mine` | `coop` |
|---|---|---|---|---|---|
| 1 | 1 | 10🪵 2🟫 3🥔 | 8🪵 10🪨 | 12🪵 3🟫 | 8🪵 5🪨 3🥚 |
| 2 | 2 | 20🪵 4🟫 2🔩 6🥔 | 16🪵 20🪨 4🔩 2🧱 | 24🪵 6🟫 4🔩 2🧱 | 16🪵 10🪨 2🧱 6🥚 |
| 3 | 3 | 30🪵 6🟫 3🔩 9🥔 | 24🪵 30🪨 6🔩 3🧱 | 36🪵 9🟫 6🔩 3🧱 | 24🪵 15🪨 3🧱 9🥚 |
| 4 | 4 | 40🪵 8🟫 4🔩 12🥔 | 32🪵 40🪨 8🔩 4🧱 | 48🪵 12🟫 8🔩 4🧱 | 32🪵 20🪨 4🧱 12🥚 |
| 5 | 5 | 50🪵 10🟫 5🔩 15🥔 | 40🪵 50🪨 10🔩 5🧱 | 60🪵 15🟫 10🔩 5🧱 | 40🪵 25🪨 5🧱 15🥚 |
| 6 | 6 | 60🪵 12🟫 6🔩 18🥔 | 48🪵 60🪨 12🔩 6🧱 | 72🪵 18🟫 12🔩 6🧱 | 48🪵 30🪨 6🧱 18🥚 |

🪵 `mat.pine_lumber` · 🟫 `mat.hide` · 🔩 `mat.iron` · 🥔 `food.potato` · 🪨 `mat.river_pebble` · 🧱 `mat.clay` · 🥚 `food.duck_egg`
<!-- /generated -->

### 7.4 What it costs

At the trader's buy prices a player's first plot costs 52–70 (sawmill, coop, mine, farm)
against the 118 of the estate step that opens its slot; the sixth costs 504 (coop) to 780
(mine). Six plots of one type are the `plots, 6 × …` rows of `spec-economy.md` §4, and a full
estate of them is what moved its `one player` row. Clay is the material to watch: a passive
day forages under one, the trader sells it at 24, and a full estate of plots asks for up to
twenty — none for a farm — on top of the seventy the estate's own steps from T4 to T7 take.

### 7.5 What checks it

- **The validator**, every rule an error but one: `plot.build_cost_missing`,
  `plot.build_rule_missing`, `reference.item.unknown`, `plot.build_cost_unobtainable`,
  `ladder.quantity`, `plot.build_cost_duplicate`, `plot.build_multiplier_short`,
  `plot.build_multiplier_non_positive`, `plot.build_multiplier_drops`,
  `plot.build_first_plot_free`, and the warning `plot.build_leaves_out_nothing`.
- **The tests**: `PlotBuildCostTests` pins the rule and the owner's pick on the shipped bundle
  (mutation-tested: a farm given clay, a first plot that leaves out nothing and a resolver
  that leaves clay and iron out of every plot each fail it); `EstateAndNPCCatalogTests` makes every rule fire.
- **The digest**: `records` replays `PlotCatalog.buildCost` for every type at plot numbers
  −1…8.
- **Content schema v26**: both fields decode as optional, so only the handshake keeps the
  bundle off a binary that would hand out free plots.

### 7.6 Where it lives

`PlotBuildCost` (`Modules/ROIContent`) is the one reading of the rule, for the build card,
`PlotService.claim`, the validator and `roi-content spec`. The card asks
`PlotService.buildCost(of:for:on:)` and `CraftingService.stock` — the two readings the claim
pays from — and lists the materials under «📜 Матеріали» through `RequirementLine`; a refused
«✅ Будувати» answers with the shortage modal and redraws the card under it. Not built: a
«📌 У нотатник» on the build card, and a line on the card saying why the price grew — the
approved sample had neither.

> *Amended 2026-11-01.* The owner asked for the «📌 У нотатник»: it is built. The card's three
> buttons stand each on a row of their own — «✅ Будувати», «📌 У нотатник», «🔙 Назад». The note
> is the plot type and how many of it the estate will hold (`PlotService.noteKey`); the journal
> prices it as the player's NEXT plot, so building another type first keeps it and raises its
> price, and building the type ends it (auto-memory `project-recipe-notebook`). The line saying
> why the price grew is still not built. The plot screens now read «ємність» for «єм».

---

## 8. The hazel — the plot every estate starts with (2026-11-01)

**Status: APPROVED 2026-11-01** (the owner's «так» on the section as written) **and BUILT the
same day, live since the 2026-11-05 13:28:03 restart.** The owner's idea and picks, written down before any of it reached
JSON. It needs code, content schema v30 and a migration, so it ships with a restart, never a
`/reload`. What the build measured is §8.8.

### 8.1 What was asked

The owner, 2026-11-01: a plot that opens together with the estate and that the player cannot
choose. It takes the first slot by itself, holds hazel bushes and yields forest nuts. It has two
jobs: to help the first explorations, and to show the plot loop before the player builds a plot
of their own.

Both jobs have a measured reason. Levels 1–3 have no estate at all (§3): tier 1 clears no land,
so the trail is the only income, and the `spec opening` block in `spec-economy.md` ends the
shallow opening short of Vigor (`opening.shallow_is_bankrupt`). The first plot a player can build
opens at estate tier 2, player level 4; until then nothing in the game shows what a plot does.

### 8.2 Decided 2026-11-01 (the owner)

One quiz, after a played sample of the screens a newcomer would see. The recommended option won
all three questions:

1. **The hazel is slot 1, and every other plot moves down one.** The alternative was a row of its
   own, unnumbered, above the slots: nothing would have been renumbered, but the hazel would have
   needed its own button, its own push and a new line at tier 1 in place of «Слотів зайнято: 0 / 0».
2. **It grows one nut an hour and holds five** — the five-hour fill every plot already has. The
   alternatives were holding three (a coop's day of Vigor), holding ten (a morning and an evening
   visit), and two an hour holding ten.
3. **It is ripe from the first minute, and the welcome says where it is.** The alternatives were
   growing from zero, so that the first «заповнена» push would teach it, and the chosen option
   plus a King's decree to harvest it. An insert into the chain moves every player's position
   (`king.md`), so that would have needed a migration of its own.

Settled in the same exchange, stated to the owner and not objected to:

4. **Every estate has one, including the estates that already exist,** and those find it ripe.
   An estate without it would have a free slot that a newer estate does not.
5. **No slot is taken from anyone.** Every tier gains one, so the number of slots a player builds
   on stays as it is. Giving one of today's slots to the hazel was not an option: those slots
   are built on, and nothing in the game removes a plot.
6. **It never counts as a plot the player built.** The price's N (§7.3) does not count it, and
   neither does `claim_plot` («Перша ділянка», level 4). For `harvest_plot` («Урожай») a harvest
   of nuts is a harvest like any other.

### 8.3 The rule

- **`hazel` is a plot type the estate grants.** `plots.json` marks it `"granted" : true`. It has
  no `buildCost`, the picker never offers it, and the claim refuses it, including a stale or
  forged `estate:plot:type:` / `estate:plot:build:` callback. Nothing removes or retypes it:
  `PlotService` gains a grant and still has no verb that deletes or changes a plot.
- **Slot index 0 is the hazel's.** `estate_upgrades.json` → `plotSlotsByTier` becomes 1 / 2 / 3
  / 4 / 5 / 6 / 7: the hazel's slot plus the 0 / 1 / 2 / 3 / 4 / 5 / 6 a player builds on, as
  today. The claim refuses slot 0 whatever stands there.
- **It is planted when the estate is named** (`completeRegistration`), and planted ripe:
  `lastHarvestedAt` is one full fill back (capacity ÷ rate intervals, read from the content, never
  typed), with `notifiedFull` set so the gift sends no push. The plot list plants it whenever slot
  0 is empty, idempotently, so a player never meets a «➕ Ділянка 1» (it read «➕ Слот 1» until 2026-11-04) that the claim refuses.
- **From its first harvest it lives like every plot.** It grows, fills, sends «🌳 Ліщина (ділянка 1)
  заповнена», and is harvested into the bag or the warehouse under the same caps. Like every plot
  it reads the tier-1 row, so it does not grow with the estate.
- **It yields `food.forest_nuts`**, one stream with no bonus. The nut (5 Vigor raw), its price at
  the trader and every recipe that uses it are untouched.
- **N counts the plots the player built** (§7.3, amended by this section). The hazel never makes a
  plot dearer, and `build.multiplierByPlotNumber` still prices the six a player can build.
- **`claim_plot` without a `plotType` counts built plots.** A decree that names a type counts that
  type. `harvest_plot` counts every harvest, nuts included.
- **The estates that exist get it from one migration, in one transaction:**
  - Every plot's `slot_index` moves up by one. That takes two statements — up by a large offset,
    then back down to +1 — because `unique(user_id, slot_index)` is checked row by row as a row
    moves.
  - Every account past registration then gets a ripe hazel in slot 0. An account still
    registering is planted when it finishes.
  - Before the migration is written, read the plot counts off the Pi. Before the restart,
    rehearse it on a scratch Postgres (auto-memory `reference-deploy-rehearsal`).
  - A stale «Слот 1» button left in a chat will then open the hazel. That is harmless: it can
    only show or harvest the player's own plot.

### 8.4 The copy

Drafts in «ви»; the owner may still change any of them.

| key | uk | en |
|---|---|---|
| `plot.type.hazel.name` | Ліщина | Hazel |
| `plot.type.hazel.desc` | Кущі ліщини, що росли тут задовго до вас. Садити їх не треба — лише не забувайте збирати горіхи. | Hazel bushes that grew here long before you. There is nothing to plant — just remember to gather the nuts. |
| `plot.type.hazel.gender` | f | — |
| `registration.hazel` | Біля хати ростуть кущі ліщини, і горіхи вже стиглі. Зберіть їх: %{estate} → %{plot}. | Hazel bushes grow by the hut, and the nuts are already ripe. Gather them: %{estate} → %{plot}. |

- `registration.hazel` closes the welcome message (`registration.complete`), on a line of its
  own behind a 🌳 added in Swift (the house rule for a leading emoji).
- `%{estate}` and `%{plot}` are the buttons' own labels (`commands.estate`, `estate.plot`),
  interpolated, so the line cannot drift from the buttons it names.
- The plot's icon is 🌳 (`plots.json`); the nut keeps its 🌰.
- Everything else the hazel shows is the plots' shared copy — the list row, the card, the
  harvest banner and the ready push — agreeing with «Ліщина» as feminine: «заповнена».

### 8.5 What it gives

At the decided numbers:

- **A harvest** is five nuts, 25 Vigor.
- **A day** at the three harvests `simulate` assumes is fifteen nuts, 75 Vigor.
- **The ceiling** is one nut an hour: 24 nuts and 120 Vigor a day, for a player who comes back
  every five hours.

Against `simulate`'s estate table as read on 2026-11-01, before the change (Vigor a day, three
harvests):

- **Tier 1** goes from nothing to the hazel's 75.
- **Tier 2** feeds 45 from its one built plot (a coop, the model's best), so the hazel more than
  doubles its day, to 120.
- **From tier 3 on** the hazel is a small share: 300 → 375 at tier 3, 1200 → 1275 at tier 7.

Three things it touches:

- **The innkeeper's job** «Закуска до пива» (`tavern.nuts`, 6 nuts, from level 1) can be paid
  from the hazel.
- **At tier 2 the free hazel feeds more Vigor than the coop a player paid for.** A harvest is
  worth a third of the coop's at the trader (5 nuts against 5 eggs), and its nuts cook into
  nothing the plots alone can make: every nut recipe also needs meat or berries.
- **Selling the nuts is a small new faucet**: one silver a nut.

### 8.6 What moves when it is authored

- **`simulate`.**
  - `FoodBudget` takes the hazel as one fixed plot on top of the built ones. It must never
    enumerate it as a choice: an estate of seven hazels is not one anybody can have.
  - Tier 1's row is fed, so `pace.levels_without_an_estate` stops firing for all three classes.
    Levels 1–3 enter the pace, and every later tier gains the hazel's day.
  - The days to level 40 shorten. Re-measure with `simulate --strict` and record them.
  - Watch `pace.food_taps_dominate`: the hazel adds fifteen raw portions a day.
- **The opening** (`OpeningLedger`, the `spec opening` block in `spec-economy.md`).
  - It prices levels 1–3 per kill and cannot price an income that arrives by the hour, so it
    stays the trail-only floor.
  - Its text stops saying the stretch has no estate and names the hazel as an exclusion beside
    silver.
  - `opening.shallow_is_bankrupt` keeps firing: it is about how deep a newcomer walks, not about
    food at home.
- **`spec gates`.**
  - The estate table's slots read 1…7: refresh this spec's §3 block and the excerpt in
    `spec-bestiary.md` §11.2.
  - The plots table leaves the hazel out of the build prices.
  - A new line names the granted plot with what it produces, so the decided rate and capacity
    are printed rather than typed here.
- **The validator** gains these errors:
  - more than one granted type;
  - a granted type that produces nothing or has a `buildCost` (`plot.build_cost_missing`
    exempts it);
  - tier 1 with fewer slots than there are granted types.

  `plot.build_multiplier_short` measures the largest slot count less the granted.
- **The digest.** `records` hashes the granted flag beside the plot rows it already replays, and
  the content hash moves (auto-memory `feedback-digest-names-constants`).
- **Content schema v30.**
  - The binary and `content/data` ship together.
  - A rollback after the migration is not safe. An older binary cannot read the hazel's rows, so
    its list would draw slot 1 as free and its claim would refuse it — and with its own slot table
    (0…6) it would not draw the highest built plot at all. Roll forward; a rollback needs
    `PlantHazel.revert`'s two steps (delete the hazels, move every plot back up) done by hand
    first, since nothing wires the revert to a command.
- **The tests:**
  - the price's N ignores the hazel;
  - the picker and the claim refuse it;
  - `FoodBudget` adds it exactly once;
  - each new validator rule fires on a broken bundle.
- **The records.**
  - `CLAUDE.md` gets the rule: granted, never chosen, never counted as built, slot 0 reserved,
    planted at registration.
  - `king.md` gets a line on `claim_plot`.
  - `spec-economy.md` gets a dated note on the opening and the faucet.
  - README, `.memory/` and a walk block in `TODO.md` follow, as for every change.

### 8.7 Left as it is

- The hazel does not grow with the estate. It has no upgrade, no second stream and no decree of
  its own.
- The nut's price, `tavern.nuts` and every recipe with nuts are untouched.

### 8.8 What moved (measured 2026-11-01, the build)

- **`simulate --strict`**: 0 broken bands, **15 warnings** (was 18) — the three
  `pace.levels_without_an_estate` are gone and nothing new fires; `pace.food_taps_dominate`
  stays quiet. The estate's day (three harvests): T1 75 · T2 120 · T3 375 · T4 675 · T5 975 ·
  T6 1065 · T7 1275, the hazel in every mix and never twice. **The pace to level 40 is 136–151
  days** (warrior 151.1 / archer 144.3 / mage 136.4; was 167.0 / 159.6 / 150.9), the spread
  still 10%, taps a day ~801 (was ~711). Inside the 72–200 band.
- **The spec blocks**: §3's and §7.3's `spec gates` blocks here, the estate excerpt in
  `spec-bestiary.md` §11.2, and in `spec-economy.md` the opening's heading in both the
  `spec economy` and `spec opening` blocks. The `plots, 6 × …` rows and every other table held.
- **The digest**: only `records` (207c959cf4807072 → 4f4dcf860af8605f) and the content hash
  (1ac5a7bc → 95421568) moved; `tuning`, `spawns`, `quests` and `king` held.
- **The tests**: nine new; each was mutation-checked by breaking the rule it guards — N counting
  the hazel, `FoodBudget` choosing it, the price exemption, the tier-1 slot, the decree rule, the
  three granted-plot rules, the ripe clock's rounding and the shipped pick (the last three in the
  pre-commit audit).
- **The migration, rehearsed** on a scratch Postgres 15 with synthetic estates (neighbouring
  slots, a gap, a full T7, an account mid-registration): every plot one slot down, a ripe hazel
  for each registered account and none mid-registration, a second boot changing nothing, and the
  real services checked on the result (the price's N, the reserved slot, the refused type,
  `claim_plot`). It caught one defect before it shipped: the first version decoded whole accounts
  and would have stopped the boot on a row missing a column the model requires; it reads the
  ids alone now.

---

## 9. Plot levels — a plot is upgraded, the mine smelts ore (2026-11-11)

**Status: APPROVED 2026-11-11** (the owner's «Так, починай код» on the draft with its amendments)
**and BUILT the same night — committed, not deployed.** The owner's decisions from two sessions of
quizzes are §9.2; §9.3–§9.7 are what the sign-off approved; §9.10 lists what the draft proposed on its
own and §9.12 what the build decided. It needs code, content schema v34, a new material and a new
recipe, so it ships with a restart, never a `/reload`. Every number below is printed by
`roi-content spec plots` (§9.3) — the draft's typed tables are gone. *Amended the same day, before the
build:* the trader does not deal in ore, and the furnace is a screen of the workshop (§9.2.12–13).
*Amended 2026-11-12, after a review of the build:* the ore keeps a clock of its own (§9.2.15, §9.4), one
migration (`AddPlotSecondClock`). *Amended later that day (§9.2.16–19):* the ingot is 10 🔩 + 2 🪵, the
furnace has no screen of its own (the smelt is on the workshop's list), and the trader buys ingots at
120 🪙 and sells none. *Amended 2026-11-13 (§9.2.21–22):* the forest yields ore in iron's place, 2–4 a
find (`spec-bestiary.md` §13.6), so before the workshop iron is only bought — from the trader or at the Базар *(or smelted by the Master since 2026-12-23, `spec-master-smelts.md`)*.

### 9.1 What was asked

The owner, 2026-11-10: «Хочу розпочати переробку ділянок», then «Запропонуй як підрівняти всі
ділянки на рівні 40–50 срібників доходу за повну», then the real goal: «систему прокачки ділянок.
Зроби для кожної ділянки 5-6 рівнів, з прокачкою підвищується видобуток, "прокачка" вартує матеріалів
та срібла. Для кожного рівня, або хоча б через 1 можна додати нові назви. У шахти на початку прибрати
залізо і назвати її каменярнею, залізо додасться з більшим рівнем.»

2026-11-11, after a first draft that did not please: «Перш за все хочу їх підрівняти по здобичі за
цикл (в еквіваленті срібла). А також додати можливість піднімати рівень ділянки… Можливо навіть через
додання нових, ще не існуючих матеріалів, а можливо і без них.»

**Why.** Per full plot (5 h), at the price the trader pays, today: hazel 5 🪙, coop 15, farm
30, lumberyard 60, mine 140 — 71% of it iron at 10 🪙. On 11-08, 24 of the 58 built plots were
mines, and 17 of the 20 players who had built anything had one.

**The constraint that shaped every variant.** Equal silver, iron at 10 🪙 and today's iron (10 🔩 a
full mine) cannot all hold: a mine worth 60 🪙 at the top level has room for 3 🔩 beside its pebble.
The owner's answer is a new material — ore, which nobody buys and which becomes iron only in a
furnace.

### 9.2 Decided (the owner, 2026-11-10/11)

In the order they were made, each with what it was picked over:

1. **The silver for the five steps is 50 / 200 / 450 / 800 / 1,250** — the armour enchant's 50 × n²,
   over half and double (11-10).
2. **The mine starts as «Каменярня» without iron, a stream never shrinks with a level, and the
   trader keeps paying 10 🪙 for iron** (11-10).
3. **The mine's iron comes from ore smelted in a furnace** — variant Б of four. Not taken:
   - А, numbers only — a top mine of 30 🪨 + 3 🔩, 9 🔩 a day;
   - В, the mine keeps its iron and out-earns the rest, 130 against 60 🪙;
   - Г, a new material for every plot (a sketch).
4. **Level 6 of the lumberyard and the mine is twice the 11-10 base** (60 🪙 a full), «Удвічі»,
   over ×1.5 and ×2.5.
5. **The farm and the coop yield less silver than the material plots, because they are also Vigor**
   («¾»): 15 a full at level 6, 45 🪙 against 60. Not taken: 20 (equal) and 10 (½).
6. **Level 1 is half the 11-10 base and every step is bigger, for every plot but the lumberyard.** The
   lumberyard keeps 15 🪵 at level 1, because its boards feed every dish, the furnace and the
   upgrades. Not taken: the lumberyard at 10, at 7, or level 1 left as it was.
7. **The furnace burns 4 🟤 + 2 🪵 for 1 🔩** (the owner's numbers), on the ore ladder as it was:
   30 🪨 + 30 🟤 at level 6, so 7.5 🔩 a full. Not taken: keeping today's iron with 20 🪨 + 40 🟤,
   and 3 🟤 + 2 🪵.
8. **A step costs the plot's build recipe × 2(L − 1)** — 2 / 4 / 6 / 8 / 10 recipes, the first
   without 🧱 and 🔩 — on «дорожчий рецепт». Not taken: ×2 plus ingots, ×3, and (L − 1)².
9. **Every plot starts at level 1, the plots already built included.** Not taken: «nobody loses»
   (the 24 mines and 11 lumberyards seated at level 6), and everyone at level 3.
10. **A harvest of a plot that is not full keeps the part-grown unit.**
11. **Not now:** the monochrome icons. ⛏ 🗡 🍽 🕯 in the data and 50+ symbols in the copy are
    written without U+FE0F.
12. **The trader neither buys nor sells ore** (the draft had proposed 1 / 2 🪙).
13. **The furnace is a screen of its own in the workshop** (the draft had put it on the mine's card).
    The iron ingot joins it in the next session.
14. **Everything still open (§9.11) waits for the next session.**
15. **The second stream keeps its own clock** (2026-11-12, «Окремий годинник»). The draft's shared clock
    (§9.10) broke decision 10 for the mine: the slower stream lost the rest of its part-grown unit at every
    harvest. Not taken: keeping the shared clock with a countdown to the next ore on the card, or as it was.
16. **The iron ingot is 10 🔩 + 2 🪵** (2026-11-12, the owner's numbers; it was 10 🔩), still a workshop
    craft.
17. **The furnace has no screen of its own** (2026-11-12, replacing decision 13): the smelt (4 🟤 + 2 🪵 →
    1 🔩) is on the workshop's list, before the ingot.
18. **The trader no longer sells the ingot; he only buys it** (2026-11-12).
19. **He pays 120 🪙 an ingot** (2026-11-12, «120 🪙»). Its parts are worth 104 at the prices he pays,
    and they cost 208 to buy from him, which is the ceiling. Not taken: 130 (the furnace's +25%), 150
    and 180.
20. **What stands on the plots at the restart is the players' to harvest** (2026-11-12, «Розіслати /news»).
    A `/news` some hours before the restart asks everyone to harvest. Whatever still stands is cut to level
    1's numbers: up to 25 🪨 + 10 🔩 a full mine, 15 🪵 a lumberyard and 5 🥔 a farm. Not taken: a migration
    banking it into the warehouse at the old numbers, both together, and nothing.
21. **The forest yields ore, never iron** (2026-11-13, «Ваги заліза х1, але по 2-4 руди за знахідку»).
    The ore takes iron's row in every band at iron's weights and hands over 2–4 a find; the rest stay
    1–2 (`spec-bestiary.md` §13.6). A walk to km 10 brings 0.76 🟤 (0.19 🔩) where it brought 0.38 🔩.
    Not taken: iron's weights at 1–2 a find, twice or four times the weights, and 4–8 a find.
22. **Before the workshop (estate T3), iron is only bought** (2026-11-13, «Так, купувати»): from the trader at
    20 🪙, or from another player at the Базар. The
    10 🔩 for «Камінь і залізо» (level 5) cost 200 🪙, against the 120 🪙 the decree pays back; the step
    to T3 then takes 8 of them. Not taken: some iron kept in the forest beside the ore.
    *Replaced 2026-12-23 (`spec-master-smelts.md`): the Master in the capital smelts 4 🟤 into 1 🔩 for 10 🪙, no board, for everyone.*

### 9.3 The ladder

Per full (5 hours at every level, as today), every step's price and the furnace:

<!-- generated: roi-content spec plots -->
**Plot levels** (`plots.json`) — what a full holds; a full takes 5 h at every level.
In brackets, the silver a full fetches at the trader; a stream he does not deal in counts nothing.

| level | `hazel` | `farm` | `forest` | `mine` | `coop` |
|---|---|---|---|---|---|
| 1 | 5🌰 (5) | 5🥔 (15) | 15🪵 (30) | 15🪨 (15) | 5🥚 (15) |
| 2 | 6🌰 (6) | 7🥔 (21) | 18🪵 (36) | 18🪨 + 6🟤 (18) *bloomery* | 7🥚 (21) |
| 3 | 7🌰 (7) *hazel_grove* | 9🥔 (27) *homestead* | 21🪵 (42) *sawmill* | 21🪨 + 12🟤 (21) *bloomery* | 9🥚 (27) *poultry_house* |
| 4 | 8🌰 (8) *hazel_grove* | 11🥔 (33) *homestead* | 24🪵 (48) *sawmill* | 24🪨 + 18🟤 (24) *shaft* | 11🥚 (33) *poultry_house* |
| 5 | 9🌰 (9) *nut_orchard* | 13🥔 (39) *manor_farm* | 27🪵 (54) *carpentry* | 27🪨 + 24🟤 (27) *shaft* | 13🥚 (39) *poultry_yard* |
| 6 | 10🌰 (10) *nut_orchard* | 15🥔 (45) *manor_farm* | 30🪵 (60) *carpentry* | 30🪨 + 30🟤 (30) *shaft* | 15🥚 (45) *poultry_yard* |

**A step up** — the type's recipe × the step's count, the first step leaving out `mat.clay` `mat.iron`, plus the step's silver

| step | `hazel` | `farm` | `forest` | `mine` | `coop` |
|---|---|---|---|---|---|
| 1 → 2 | 10🪵 10🪨 + 10🪙 | 20🪵 4🟫 6🥔 + 50🪙 | 16🪵 20🪨 + 50🪙 | 24🪵 6🟫 + 50🪙 | 16🪵 10🪨 6🥚 + 50🪙 |
| 2 → 3 | 20🪵 20🪨 + 40🪙 | 40🪵 8🟫 4🔩 12🥔 + 200🪙 | 32🪵 40🪨 8🔩 4🧱 + 200🪙 | 48🪵 12🟫 8🔩 4🧱 + 200🪙 | 32🪵 20🪨 4🧱 12🥚 + 200🪙 |
| 3 → 4 | 30🪵 30🪨 + 90🪙 | 60🪵 12🟫 6🔩 18🥔 + 450🪙 | 48🪵 60🪨 12🔩 6🧱 + 450🪙 | 72🪵 18🟫 12🔩 6🧱 + 450🪙 | 48🪵 30🪨 6🧱 18🥚 + 450🪙 |
| 4 → 5 | 40🪵 40🪨 + 160🪙 | 80🪵 16🟫 8🔩 24🥔 + 800🪙 | 64🪵 80🪨 16🔩 8🧱 + 800🪙 | 96🪵 24🟫 16🔩 8🧱 + 800🪙 | 64🪵 40🪨 8🧱 24🥚 + 800🪙 |
| 5 → 6 | 50🪵 50🪨 + 250🪙 | 100🪵 20🟫 10🔩 30🥔 + 1250🪙 | 80🪵 100🪨 20🔩 10🧱 + 1250🪙 | 120🪵 30🟫 20🔩 10🧱 + 1250🪙 | 80🪵 50🪨 10🧱 30🥚 + 1250🪙 |
| total | 150🪵 150🪨 + 550🪙 | 300🪵 60🟫 28🔩 90🥔 + 2750🪙 | 240🪵 300🪨 56🔩 28🧱 + 2750🪙 | 360🪵 90🟫 56🔩 28🧱 + 2750🪙 | 240🪵 150🪨 28🧱 90🥚 + 2750🪙 |

Recipes a step: 2 · 4 · 6 · 8 · 10; silver a step: 50 · 200 · 450 · 800 · 1250 (`hazel`: 10 · 40 · 90 · 160 · 250)

**The furnace** (`recipe.smelt_iron`): 4🟤 + 2🪵 → 1🔩

🌰 `food.forest_nuts` · 🥔 `food.potato` · 🪵 `mat.pine_lumber` · 🪨 `mat.river_pebble` · 🥚 `food.duck_egg` · 🟤 `mat.iron_ore` · 🟫 `mat.hide` · 🔩 `mat.iron` · 🧱 `mat.clay`
<!-- /generated -->

- **Today:** hazel 5 🌰, farm 10 🥔, coop 5 🥚, lumberyard 30 🪵, mine 40 🪨 + 10 🔩.
- **The silver in brackets** counts what the trader deals in, so the mine's ore counts nothing there
  (§9.2.12). Counted at its share of iron's 10 🪙 (§9.6), 1 🪙 an ore, the mine is worth 15 / 24 / 33 /
  42 / 51 / 60 a full, as the owner's ladder was drawn.
- **The mine's iron** is the furnace's 4 🟤 → 1 🔩: 0 / 1.5 / 3 / 4.5 / 6 / 7.5 a full; a half is ore
  that waits for the next smelt. After the furnace a level-6 mine is worth 75 🪙: 30 🪨 + 7.5 🔩 less the
  15 🪵 it burned.
- **The hazel** stays outside the comparison: granted, free, and the only food of levels 1–3.

### 9.4 How a plot grows

- **Steadily, not by the hour.** A plot that yields N a full grows one unit every 300 ÷ N minutes:
  N × elapsed ÷ 5 h, rounded down, capped at N. 7 a full reads 1 after an hour, 2 after two, 4 after
  three, 5 after four and 7 after five. A level row therefore carries the full's quantities and the
  rate is derived from the fill time; `ratePerInterval` (whole units an hour) cannot express a level.
  The card reads «Повна за 5 год.» where it read «2/год».
- **A partial harvest keeps the part-grown unit** (§9.2.10). The harvest moves the plot's clock
  forward by the time of the units it took, not to «now».
  - A one-stream plot loses nothing.
  - **Every stream keeps its own part-grown unit (2026-11-12, §9.2.15).** The main stream grows on the
    plot's clock (`last_harvested_at`) and the second — the mine's ore — on its own
    (`second_harvested_at`, `AddPlotSecondClock`; empty follows the main clock). The build first gave the
    two streams one clock that kept the SHORTER leftover. It lost less than one unit at each harvest, but
    it lost it at EVERY harvest, so frequent harvests starved the slower stream. Ore that arrived at the
    Рудня on that clock, against a clock of its own (measured 2026-11-12 with `grown` and `leftover`
    copied word for word from `PlotLevels`; intervals drawn uniformly from ½ to 1½ of the one named,
    120 days × 5 seeds):

    | harvested about every | level 2 | 3 | 4 | 5 | 6 |
    |---|---|---|---|---|---|
    | 20 min | 0% | 62% | 76% | 89% | 100% |
    | 30 min | 23% | 75% | 87% | 90% | 100% |
    | 40 min | 58% | 84% | 91% | 92% | 100% |
    | 1 h | 69% | 88% | 94% | 95% | 100% |
    | on the ready push | 100% | 100% | 100% | 100% | 100% |

    The pebble lost up to 14% at levels 3–5 as well. The old mine had the same flaw: its iron was lost
    when it was harvested more often than every 30 minutes. A plot has two clocks, so the validator
    refuses a third stream (`plot.level_streams_over_two`).
  - A full stream has nothing growing, so its clock restarts as today. **The push and the list's ready
    mark follow the main stream**, so after a harvest of a plot that was not full the ore can fill a
    little before or after the pebble. A full stream waits, as a full plot always has.
- **An upgrade keeps the clock.** The new level applies to the time already grown: a full farm
  going from level 2 to 3 shows 9 at once. The gift is at most one step's difference, once a level.

### 9.5 What a step costs

The table is the second half of §9.3's block. At the trader's buy prices one plot's ladder takes
2,472–3,772 🪙 of materials beside its 2,750 🪙 of silver; the hazel's 900 beside 550.

- **The rule.** The step to level L pays the type's `buildCost` × 2(L − 1); the step to level 2 leaves
  out `build.firstPlotLeavesOut` (clay and iron), as the first plot does. The hazel has no build
  recipe, so it gets an upgrade recipe of its own — 5 🪵 + 5 🪨 — and a fifth of the silver.
- **Paid in one transaction with the level**, from the bag first and the warehouse for the rest —
  the claim's way (§7.3).
- **No player level and no estate tier is asked.** The price is the gate.
- **The yes names the level it showed** (`estate:plot:upok:<slot>:<level>`). A mismatch, a double tap
  among them, redraws the card and pays nothing — the 11-09 rule for every ladder.
- **«📌 У нотатник» on the step's card.** The note is a THING, never a row: the plot type, the level,
  and how many plots of that type will stand at that level or above. It is done when the estate holds
  that many, whichever slots they are on — the build note's shape (§7.6, amended).
- **«✅» after the button's name** when every line of the step's card is green (`ReadyChecks`).

For scale: six built plots to level 6 cost 16,500 🪙 and the hazel 550. A full set of armour
to +5 costs 11,000.

### 9.6 The furnace and the ore

- **A new material:** 🟤 «Залізна руда» (`mat.iron_ore`), feminine, tier 1, stackable. **The trader
  neither buys nor sells it** (§9.2.12). ~~Nothing in the forest yields it: the mine is its only source
  and the furnace its only use.~~ Since 2026-11-13 the forest yields it too, 2–4 a find in iron's old
  row (§9.2.21); the furnace is still its only use.
- **One recipe:** 4 🟤 + 2 🪵 → 1 🔩, in a category of its own (`furnace`), made through the craft funnel
  the kitchen uses, with its batches (§9.12). **Since 2026-11-12 it is on the workshop's list** (§9.2.17),
  before the ingot; until then the list left it out and only the furnace's screen made it.
- ~~**The furnace is a screen of its own in the workshop** (§9.2.13): a «🔥 Піч» button on the workshop's
  screen. The iron ingot (10 🔩 → 1 🔳, today in the workshop's list) joins it in the next session.~~
  Replaced 2026-11-12: there is no furnace screen; the smelt and the ingot share the workshop's list.
- **The ingot** (§9.2.16–19) is 10 🔩 + 2 🪵 → 1 🔳 in the workshop. The trader buys it at 120 🪙 and
  sells none:
  - a trader row without a buy side is one he only buys (`trader.buy_packet_half` refuses half of one);
  - its parts are worth 104 to him (10 × 10 + 2 × 2) and cost 208 from him (10 × 20 + 2 × 4);
  - the validator refuses any price above what a recipe's parts cost from him (`trader.recipe_arbitrage`).

  Every ingot a ladder asks for comes after the workshop opens at estate T3, so nobody is stranded
  without the trader's ingots. The asks are the estate's step to T4, the bag's step to T3 (which needs
  estate T4), the weapon's t4 and the Training Ground's level 2.
- **The workshop opens at estate tier 3, so until then the mine's ore waits in the warehouse.** The
  step to tier 3 asks for 8 🔩, and the decree «Камінь і залізо» (player level 5) for 10 🔩 in the
  warehouse. Before tier 3 a player's iron therefore comes ~~from the forest and~~ from the trader
  (20 🪙 a piece), not from the mine — and since 2026-11-13 not from the forest either, whose ore
  waits in the warehouse like the mine's (§9.2.22).
- **It draws ore and boards from the bag first and the warehouse for the rest**, and puts the iron
  into the bag while it fits and into the warehouse after that — `CraftMath`, like the kitchen:
  «🔥 Виплавити», «🔥 ×5», «🔥 Усі (N)».
- **Counted in silver**, 4 ore carry 4 🪙 of iron's 10 🪙, the boards 4 🪙, and the furnace adds 2 🪙.
  The kitchen turns 5 🪙 of potato and board into a 10-Vigor dish.

### 9.7 Names and copy (drafts in «ви»; the owner may change any of them)

| | levels 1–2 | levels 3–4 | levels 5–6 |
|---|---|---|---|
| 🌳 | Ліщина (f) · Hazel | Ліщиновий гай (m) · Hazel Grove | Горіховий сад (m) · Nut Orchard |
| 🌾 | Ферма (f) · Farm | Хутір (m) · Homestead | Фільварок (m) · Manor Farm |
| 🐔 | Курник (m) · Coop | Пташник (m) · Poultry House | Пташиний двір (m) · Poultry Yard |
| 🪚 | Лісопилка (f) · Lumberyard | Тартак (m) · Sawmill | Теслярня (f) · Carpentry |
| ⛏ | Каменярня (f) · Quarry — level 1 | Рудня (f) · Bloomery — 2–3 | Шахта (f) · Mine — 4–6 |

- **The mine's names follow its iron.** «Каменярня» is level 1 alone, because the ore comes at 2.
- **The icon never changes**, and the card names the level, so the player reads one plot growing.
  The weapon ladder's shared word (`locale.ladder_name_drift`) is not asked of plots: the owner
  wanted new names.
- **Everything that names a plot reads its level's name**: the list rows, the buttons
  («🌾 Хутір (1)» — `PlotOrdinal` still numbers within the type), the card, the harvest banner and
  the ready push. The push's «заповнена / заповнений» agrees with the level's name: «Рудня
  заповнена», «Хутір заповнений».
- **The picker and the build card show level 1:** «⛏ Каменярня».
- **«рівень», never «тир».** The database column stays `tier`, and the code reads it as the level.

| where | uk | en |
|---|---|---|
| the list row | «⛏ <b>Ділянка 3</b> · Рудня, рівень 2 — <b>18/18</b> 🪨 · <b>6/6</b> 🟤» | "⛏ <b>Slot 3</b> · Bloomery, level 2 — <b>18/18</b> 🪨 · <b>6/6</b> 🟤" |
| the card | «⛏ <b>Ділянка 3 · Рудня · рівень 2</b>» · the description · one line a stream · «Повна за 5 год.» | "⛏ <b>Slot 3 · Bloomery · level 2</b>" · … · "Full in 5 h." |
| the card's buttons | [🎒 До сумки] [📦 На склад] · [⬆️ Покращити до рівня 3] · [🔙 До ділянок] | [⬆️ Upgrade to level 3] |
| at level 6 | «Найвищий рівень.» in place of the button | "Top level." |
| the step's card | «🌾 <b>Ділянка 2 · Ферма → рівень 3: Хутір</b>» · «За повну (5 год): 🥔 Картопля 7 → 9» · «📜 Матеріали» and a `RequirementLine` a row, ending with `RequirementLine.silver` · [✅ Покращити] [📌 У нотатник] [🔙 Назад] | "🌾 <b>Slot 2 · Farm → level 3: Homestead</b>" · "A full (5 h): 🥔 Potato 7 → 9" |
| the banner | «✅ Ділянка 2 — тепер 🌾 Хутір, рівень 3: 9 🥔 за повну.» | "✅ Slot 2 is now a 🌾 Homestead, level 3: 9 🥔 a full." |
| the workshop | ~~a button «🔥 Піч» beside its lists~~ — since 2026-11-12 «🔩 Шматок заліза» and «🔳 Залізний злиток» on its list, no furnace button | |
| the smelt's card | «🔩 <b>Шматок заліза</b>» (it read «🔥 <b>Піч</b>» until 2026-11-12) · «4× 🟤 Залізна руда + 2× 🪵 Сосновий брус → 1× 🔩 Шматок заліза» · `RequirementLine` rows · [🔥 Виплавити] [🔥 ×5] [🔥 Усі (N)] [🔙 Назад] | "🔩 <b>Iron Lump</b>" |
| the furnace's banner | «✅ Виплавлено 6 🔩 Шматок заліза (−24 🟤, −12 🪵)» and where it landed, as the kitchen's banner says it | "✅ Smelted 6 🔩 Iron Lump (−24 🟤, −12 🪵)" |
| the ore | «Залізна руда» · since 2026-11-13, with the forest's ore: «Бура, наче вкрита давньою іржею, і важча, ніж здається на око. Це ще не залізо, а лише його обіцянка, що терпляче чекає свого вогню.» (the owner's pick, `spec-bestiary.md` §13.6). It read «Бура руда з нижнього шару кар'єру. Крамар її не бере — залізо з неї виплавляють у майстерні.»; «у печі» was dropped with the screen on 2026-11-12 | "Iron Ore" · "Brown, as if crusted with old rust, and heavier than it looks. Not iron yet — only its promise, patiently waiting for its fire." |
| the iron (2026-11-12) | «… Переплавте десять разом із двома брусами в майстерні, щоб викувати один Залізний злиток.» (it read «Переплавте десять у майстерні, …»). 2026-11-13, with the forest's ore: «Шматок сирого заліза, щойно виплавлений з руди. …» (it read «Маленький шматок сирого заліза — самородок завбільшки з ніготь, щойно вибитий з породи. …») | "A lump of raw iron, fresh from the smelt. Smelt ten with two boards in the workshop to forge a single Iron Ingot." |
| the mine's description | «Кар'єр на березі: галька для фундаменту і стін, а глибше — бура залізна руда.» | "A quarry on the riverbank: pebble for foundations and walls, and deeper down, brown iron ore." |
| the lumberyard's description | «Лісопилка на узліссі — переробляє сосну на стабільний потік брусу.» (today's reads «Тартак на узліссі», and «Тартак» becomes level 3's name) | unchanged |

The other descriptions stay one per type; a description per name can come later.

### 9.8 What it does to the game (measured 2026-11-11)

- **The pace to level 40**, the simulator's model with this ladder:
  - 99–110 days with plots upgraded in step with the estate (a plot's level is the estate's tier
    − 1);
  - 88–97 days with every plot at level 6 from the first day;
  - 128–142 days at level 4 by estate tier 7;
  - 238–264 days for a player who never upgrades.

  Today it is 136–151; the band is 72–200, with 90 as the target.
- **A stricter model** keeps one slot for a mine, builds in a fixed order (mine, lumberyard, farm, farm,
  coop, lumberyard), and charges every ladder's boards, the upgrades and the furnace for all iron. It
  gives 161–178 days, against 236–262 for today's plots in the same model.
- **Iron.** A level-6 mine yields 22.5 🔩 a day. The ladders' ≈900 🔩 to level 20 take one such mine
  40 days, against 30 today; to level 40 they need ≈1,170–1,270.
- **Boards become the busiest material.** Over the game, boards spent on anything but dishes go from
  ≈790 to ≈5,660:
  - ≈1,830 go to the upgrades;
  - ≈3,040 go to the furnace, if every iron is smelted.

  The whole tax costs about 4 days to level 40 (161–178, against 157–174 if the upgrades and the
  furnace burned nothing). The squeeze is in the middle, though. At estate
  tiers 5–6 with ONE lumberyard, the estate feeds 558 and 673 🍖 a day, against 675 and 765 today. A
  second lumberyard by tier 5 lifts tier 6 to 915.
- **Day one for the plots already built** (counts of 11-08): 13 farms go from 10 to 5 🥔; 10 coops
  stay at 5 🥚; 11 lumberyards go from 30 to 15 🪵; 24 mines go from 40 🪨 + 10 🔩 to 15 🪨 until
  they are raised to the Рудня.
- **Silver at level 6:** lumberyard and mine 60 🪙 a full, farm and coop 45, hazel 10, the mine after
  the furnace 75.
- **How it was measured.** A scratch copy of `ROIContent` + `ROISim` printed the Vigor a player
  spends at each estate tier (warrior, tiers 1–7: 337 / 737 / 1,790 / 3,253 / 5,313 / 7,759 /
  150,612), so days = Σ Vigor ÷ the estate's Vigor a day. A port of `FoodBudget` matched the
  simulator to the unit: 75 / 120 / 375 / 675 / 975 / 1,065 / 1,275 🍖 and 151.1 / 144.3 / 136.4 days.

### 9.9 What moves when it is authored

- **Content:**
  - `plots.json`: a level list per type (the full's quantity of every stream), the fill time, the
    step rule and the hazel's upgrade recipe;
  - `items.json`: the ore, with no `trader.json` row;
  - `recipes.json`: the furnace's recipe;
  - the manifest: schema v34;
  - both locales: the names with a gender, the card's lines, the step's card, the furnace, the ore,
    and the two descriptions.
- **`ROIContent`:**
  - `PlotDTO` takes the levels and the step rule; `bonusOutput` becomes a list of streams;
  - one reading of a level's yield and of a step's price, for the card, the upgrade, the validator,
    the simulator and `spec plots` — the `PlotBuildCost` pattern;
  - the validator's rules.
- **The game:**
  - `PlotCatalog.tuning(for:tier:)` reads the level, which it ignores today;
  - `PlotService`: the growth by fill time, the harvest's leftover, `upgrade`;
  - `PlotProductionService`: the push names the level's name with its gender;
  - `EstateController`: the card, the step's card, and the furnace's screen in the workshop;
  - `RecipeCategory.furnace`, made through `CraftingService.craft` (§9.12);
  - a plot-level kind of `RecipeNote`, and `ReadyChecks`.
- **The simulator:** `FoodBudget` takes levels, the pace prints the three schedules of §9.8 and gates
  on «in step», and `spec plots` prints §9.3 and §9.5.
- **The validator, as errors:**
  - every producing type has six levels — *built as a pin in `PlotLevelTests`, not a validator rule: the
    code reads a ladder of any length (2026-11-12, the audit)*;
  - a stream never shrinks with a level;
  - every level resolves a name in both locales and a gender in `uk.json`;
  - the step rule has five silver amounts and positive multipliers — *built as: an empty table refused,
    a short one warned (`plot.upgrade_steps_short`); a type's own table and recipe get the same guards and
    the build recipe's (2026-11-12)*;
  - the furnace's ore is yielded by some plot level, and its output is `mat.iron` — *built as: every
    furnace input obtainable (`furnace.input_unobtainable`); the output is pinned in `PlotLevelTests`*;
  - no trader row lists the ore (§9.2.12) — *built as "only a plot yields it"; re-anchored on
    2026-11-13 on what takes it, no recipe but the furnace's (`trader.lists_furnace_only_input`),
    because the forest's ore (§9.2.21) would have switched the first reading off*;
  - no level yields more than two streams — a plot has two clocks (2026-11-12, §9.4).
- **The digest:** `records` hashes the levels, the step rule and the furnace.
- **No migration for the levels.** Every plot row already has `tier = 1`, which is the owner's seat
  (§9.2.9). **One for the second clock (2026-11-12):** `AddPlotSecondClock` adds the nullable
  `plots.second_harvested_at`, which leaves every row alone. An empty value follows the main clock, so
  every plot reads as it did. Verify the table after the deploy: the column exists and is empty everywhere.
- **The spec blocks:**
  - here: §3 and §7.3 (`spec gates`), and the new `spec plots` blocks;
  - `spec-economy.md` §4: a sink row for plot levels.
- **The tests:**
  - the owner's ladder and prices, pinned;
  - growth at a non-whole rate: 7 a full reads 4 after three hours;
  - a harvest's leftover, for one stream and for two;
  - the upgrade's transaction and its stale yes;
  - the furnace's batches and both stores;
  - every validator rule, failing on a broken copy of the content.
- **The records:** a rule in `CLAUDE.md`, the auto-memory, a walk block in `TODO.md`, and the README.

### 9.10 Proposed by the draft (the sign-off approves these too)

- The furnace's batches «🔥 ×5» and «🔥 Усі (N)»; bag first, warehouse for the rest.
- No level gate on a step.
- The yes names the level.
- An upgrade keeps the plot's clock.
- ~~With two streams, the clock keeps the shorter leftover.~~ Replaced on 2026-11-12: every stream keeps
  its own (§9.2.15, §9.4).
- The names and the two descriptions of §9.7.
- The note's meaning (§9.5).
- «⬆️ Покращити до рівня N» on the card. The 11-11 sample read «⬆️ Покращити»; the level is added so the
  button says what it buys, as the Training Ground's «Покращити до рівня N» does.

### 9.11 Left for the next session (the owner, 11-11)

- ~~**The iron ingot on the furnace's screen** (§9.2.13).~~ Settled on 2026-11-12, but not that way: there
  is no furnace screen; the ingot is 10 🔩 + 2 🪵 on the workshop's list, and the trader buys it at 120
  only (§9.2.16–19).
- ~~**What stands on the plots at the restart.**~~ Decided 2026-11-12 (§9.2.20): a `/news` before the
  restart asks everyone to harvest, and no migration banks what is left.
- ~~**«Оптовий день»** (sell 300 🪙 in a day; finished 49 times in the week to 11-08). Today it takes
  two full mines. After the change it takes five full level-6 mines or lumberyards, or twenty level-1
  mines. Keep it, or lower the target.~~ Decided 2026-11-14 (`king.md` §6.2.4): 150 🪙 for 15 🪙 authored.
- ~~**The Master's daily job «Ковальська руда»** asks for 8 🔩. It could ask for ore — which the forest
  yields too since 2026-11-13 (§9.2.21).~~ Decided 2026-11-14 (`king.md` §6.2.3): 8 🟤 from player level
  5, for 23 🪙 + 20 XP authored. «Виплавка» and the King's decrees that read iron changed with it (§6).
- **The monochrome icons:** not now (§9.2.11).
- **A description per name**, beyond the mine's and the lumberyard's.

### 9.12 What the build decided on its own (for the owner's review)

- **The furnace is the craft funnel's**, not a service of its own: `RecipeCategory.furnace` is
  craftable, batched like the kitchen (`CraftMath`, «🔥 ×5» · «🔥 Усі (N)») and left out of the
  workshop's list. «🔥 Піч» on the workshop opens the one recipe's card; its «🔙 Назад» goes back to the
  workshop. When the ingot joins (§9.11) the button opens a list instead. **Changed 2026-11-12
  (§9.2.17):**
  - the button and its screen are gone, and the smelt is on the workshop's list;
  - `recipes.json` now lists the smelt before the ingot, so the list reads ore → iron → ingot;
  - the category keeps its words («🔥 Виплавити», «Виплавлено») and its batches;
  - its card's header names the iron, «🔩 Шматок заліза», not the furnace. The card still skips the
    iron's lore, which talks of ingots.
- **The furnace's banner reads like the workshop's**: «Виплавлено 6× 🔩 Шматок заліза — у сумку 🎒» (or
  «— сумка повна, тож на склад 📦», or split), without the draft's «(−24 🟤, −12 🪵)».
- **The step's card has no «за добу» line** — it would quote the simulator's three harvests as the
  player's. Its header names the level and, when the level renames the plot, the new name: «Ділянка 2 ·
  Ферма → рівень 3: Хутір».
- **The plot card names its level** («Ділянка 3 · Рудня · рівень 2»), lists every stream against its
  ceiling, says «Повна за 5год.» (`Countdown`), and at the top «Найвищий рівень.» in place of the button.
  The list's rows read «Рудня, рівень 2», and the build card and the picker quote level 1 by its
  ceiling («ємність 5») — the rate an hour is gone from every screen with its two keys.
- **The journal's plot-level note** reads «🌾 Хутір, рівень 3 · Ділянка, маєток», then the step's
  materials and silver.
- **The economy table gained a sink row**, «raise one plot to its top level» (`spec-economy.md` §4).
- **The mine's type name is level 1's**: `plot.type.mine.name` reads «Каменярня» / "Quarry", so the
  picker, the build card and the build note say what a new player builds.

**Measured by the build (2026-11-11):**
- `validate --strict`: 0 issues. `simulate --strict`: 0 broken bands, the same 15 warnings. The pace is
  gated on plots raised in step: 99.3 / 105.1 / 109.9 days (mage / archer / warrior), every plot at
  level 1 238.0–263.6, every plot at level 6 87.6–97.1; taps a day ~1,100 (~801 before).
- The digest: only `records` moved (44ac628c24ed47be → 84900fd092488190); the content hash
  0b82dc59 → 6bb11762, COMBINED 40f970baec4a21ce → 89ed00df91dfb17c. Schema v34.
- 648 tests: the 27 of `PlotLevelTests` (the shipped ladder, steps, names and furnace; the growth at a
  non-whole rate; a partial harvest's leftover for one stream and for two; each new validator rule on a
  broken copy), the two `FoodBudgetTests` of the plot level, and the plot fixtures moved to levels.
  Mutation-checked: a leftover that keeps nothing and a first step that leaves nothing out each fail them.

**Measured after the second clock (2026-11-12):**
- 653 tests, 32 of them in `PlotLevelTests`. The new ones: the 30-minute Рудня giving 3 ore in three
  hours; a property test (on every two-stream level of the shipped mine, 400 harvests at random intervals,
  what was taken plus what stands equals what grew, for both streams); an untouched second clock staying
  where it was; a one-stream level having none; a third stream refused. Mutation-checked: every stream on
  the main clock, a second clock that copies the main one, and the rule switched off each fail them. The
  digest did not move: no content changed.
- **Rehearsed on a scratch Postgres**, the first time any of §9 ran against a database. Players and plots
  were made before the column existed, then the real binary migrated them: the column was added, empty
  and nullable, with every row untouched. The scenarios then called the real services. The Рудня
  harvested through the database every 30 minutes gave 10 🪨 and 3 🟤 in three hours. The push followed
  the pebble. A farm kept its 20 minutes and no second clock. The farm's steps 1 → 2 → 3 paid once, bag
  first, with silver taken once; a second tap was `stale`, a shortage and missing silver moved nothing,
  and level 6 had no step. The Каменярня → Рудня step showed the ore grown on the main clock. The
  furnace's «×5» / «Усі (6)» smelted 6 🔩 from 24 🟤 (bag first) and 12 🪵. A hazel was planted after
  the migration. 53 of 53 passed, and the same run with the old shared clock failed 10.

**What the build decided on its own for the ingot (2026-11-12, later):**
- **Buying from the trader.** He sells no row without a buy side. An old «Купити» or the card of an ingot
  left in chat redraws his buy list, and the purchase answers `unknownListing`.
- **The validator.** The loop rule judges any forge, furnace or kitchen recipe whose output the trader
  buys. It prices each input at what it costs to come by through him, and it skips a recipe with an input
  he does not sell, such as the ore.
- **`spec economy`.** It prices an ingot at its parts bought from the trader (208), not at 0, so the
  ladders' totals stand: 8 🪙 dearer an ingot than his old 200.
- **History.** The clamp migration ran on 2026-10-04 at that day's prices, the ingot at 200. Read today it
  would refund 0 for an ingot, but no database meets it again: the Pi and `roi_test` ran it, and a fresh
  one has nothing to clamp. Its test keeps the 200 of that day.

**Measured after the ingot (2026-11-12, later):**
- 658 tests. New: the ingot's recipe, the list order, the row he only buys and its 120; the price edge,
  where 208 passes and 209 is refused; half a buy side refused, in the unit tests and on the shipped file.
  Mutation-checked: the loop rule switched off fails the price edge, and half a buy side allowed fails
  both of its tests.
- The digest moved `records` alone (`84900fd092488190` → `fda5230610ebb6be`). The content hash went
  `6bb11762` → `bbbe69b7`, COMBINED `89ed00df91dfb17c` → `709475cebdf790ce`.
- Rehearsed on the scratch Postgres with the plots' 53 checks: 63 of 63.
  - An ingot was forged from 10 🔩 + 2 🪵.
  - Buying one from the trader was refused and charged nothing; selling him one paid 120.
  - Iron is still sold at 20.
  - With the old shelf put back into the copy, 3 checks failed.
