# Content spec — Economy

**Status: approved 2026-09-01.** Phase 9, the last of five. The decisions are in
§7; §2 is the one that matters and it corrects an approved document.

Scope: levels 1–25, the authored band. Numbers are printed, never typed:

```
swift run roi-content spec economy
swift run -c release roi-content spec opening # §2's amendment — it rolls fights
swift run -c release roi-content simulate     # for what a kill COSTS
```

---

## 1. Two currencies, and only one of them gates anything

Since Phase 8E removed Vigor regeneration, **Vigor is the constraint on play**:
the pool is a stock, food and the estate are the income, and how deep the
wilderness can be walked and walked out of is decided by how much of it a player
is carrying. **Silver gates nothing.** It buys convenience — materials the player
could have foraged, an enchant, a repair — and the mandatory ladders cost 1,600
silver in total across the entire game (2,950 since 2026-09-27, when the Training Ground's
1,350 joined them: techniques are bought now).

That asymmetry decides this document's shape. §2 and §3 are about Vigor, because
that is where the game is won or lost; §4 is about silver, where the question is
whether it has anything to do at all.

---

## 2. The opening is Vigor-bankrupt, and an approved spec said otherwise

> **AMENDED 2026-09-02, and the title is now half wrong.** The measurement this
> section asked for exists, and it says the opening is not bankrupt — **the
> SHALLOW opening is.** Everything down to "The game does have an answer" is the
> approved text and is kept as written; the measured answer is at the end of the
> section under *Measured*. Two numbers below are superseded there.

`spec-progression.md` §3 justified levels 1–3 having no estate like this:

> *"XP there is tiny (about eleven kills to reach level 4), so it is hours, not days."*

**Eleven kills reaches level 2.** Reaching level 4 — the first plot slot, the
first Vigor income of any kind — takes the printed XP ladder and the shipped
boar, and both are unambiguous:

| step | XP needed | boars at 10 XP |
|---|---|---|
| 1 → 2 | 120 | 12 |
| 2 → 3 | 240 | 24 |
| 3 → 4 | 428 | 43 |
| **to reach 4** | **788** | **79** |

<!-- generated: roi-content spec economy -->
**The opening** — levels 1–3, before the first estate upgrade

| | |
|---|---|
| XP to reach level 4 | 788 |
| `enemy.wild_viper` at level 1 | 13 XP → **61 kills** |
| starting Vigor pool | 105 |
| `enemy.wild_eagle` at level 2, on curve | 38 XP — 3 of those |

The second row is the path that never leaves the shallowest band. The last
is why it is not the intended one: depth is the difficulty dial from the
first hour.
<!-- /generated -->

At the ledger in §3 a boar costs ~16.8 Vigor and returns 8.4 as cooked meat, so
79 of them is **664 Vigor of deficit** against a starting pool of 105 and a
level-up grant of +5 a level. **The opening is short by roughly six pools**, and
the estate — the thing designed to pay for it — does not exist yet.

> *Superseded by the measurement below: **374**, not 664, and **92.2** kills, not
> 79. Both were hand-computed here. The deficit was overstated because the boar
> is credited with 8.4 Vigor of cooked meat across a stretch where the kitchen is
> locked, and because foraging was not counted at all; the kill count was
> understated because a level-3 player earns 8 XP from a level-1 boar, not 10.
> The two errors ran in opposite directions, which is why neither showed.*

### The game does have an answer, and it should be stated rather than discovered

The boar is `trash` (XP ×0.4) and it is the only creature at km 1–3. The next
creature along is the moose, and since Phase 10 applied `spec-bestiary.md` §3 it
is **level 4, spawns from km 4, and is worth 223 XP — twenty-two boars.** (Before
the re-spread it was level 6 from km 6 at 418 XP, or forty-two boars: the
re-spread made the reward smaller and the walk to it shorter, which is the trade
it was chosen for.)

So the intended opening is not "grind the boar", it is **walk deeper than is
comfortable, early**. Depth is the difficulty dial and the player's hand is on it
from the first hour.

That is a good design. It is also completely unstated, it is the exact opposite
of what a new player will do, and the one document that discussed the opening got
its cost wrong by a factor of seven. Three things follow, and they are the
decisions in §7:

- **`spec-progression.md` §3 is amended** — the sentence is corrected and the
  reason levels 1–3 work is rewritten to name depth rather than to under-count.
- **The opening needs a measurement, not a sentence.** `roi-content simulate`
  reports pace from level 1 to 40 as an aggregate; it does not report whether the
  first three levels are survivable, which is the only stretch where the estate
  contributes nothing. That is a gap in the report, not in the game.
- **Nothing is retuned yet.** The cheapest fix is one number — the boar's meat
  chance from 0.70 to ~1.4 takes a kill to break-even — but retuning the opening
  before the report can measure it is guessing, and §6 puts it in order.

### Measured (2026-09-02) — and it is the shallow opening that is bankrupt

`OpeningLedger` prices this stretch at every depth against the trail, because
before the estate exists the trail is the whole income. It rolls the same
`FightSimulator` the balance report rolls, so `roi-content spec opening` and
`simulate`'s own opening section are the same numbers in two formats.

> *Amended 2026-11-01 (`spec-progression.md` §8).* The estate now has a plot from the
> first minute: the hazel, granted in slot 1 of every estate, planted ripe, yielding
> forest nuts. The ledger still prices this stretch per kill against the trail and
> leaves the hazel's day out, as it leaves silver out — an income by the hour does not
> divide into kills — so every row below is still a floor, and the block names the
> exclusion in its own words. `simulate`'s pace table, which reads by the day, counts
> the hazel from level 1. The nuts are also a small new faucet: the trader buys them
> at one silver each.

> *Amended 2026-12-22 (`spec-ration.md`).* The King's ration halves every cost on estate tiers 1–2, and the
> ledger pays it: the block below is no longer bankrupt at any depth (km 1 −286 → +47), and the
> `opening.shallow_is_bankrupt` finding is silent. Every figure in the prose and the notes under
> the block is from before it.

> *Amended 2026-12-29 (`spec-bestiary.md` §18).* A beast is met past its own ground, so from km 5 on a kill is worth a little
> less and costs a little less. «mob levels» lists who is at home; the numbers beside it count those from behind too.

<!-- generated: roi-content spec opening -->
**The opening** — levels 1–3, before the first estate upgrade

788 XP to reach level 4 against a stock of 115 Vigor — the starting pool plus
every level-up grant, with a kill costing 2.5 rooms of walking plus the fight.
`trail` is what the walk feeds you: foraged food, plus anything a kill drops
edible AS FOUND. A kill's raw meat is not that — every recipe for it is a
kitchen recipe, and the kitchen is a room of the estate this stretch ends by
unlocking — `if cooked` is the size of what that gate holds back. Silver is
never spent here either, so every row is a floor and not an estimate.
Nor is the plot every estate starts with (`hazel`): 75 Vigor a day at 3 harvests,
an income by the hour that a table by the kill cannot hold.

| km | mob levels | XP/kill | vigor/kill | win | kills | trail | spent | walk in | **net** | if cooked |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1 | 13.0 | 5.5 | 100% | 60.6 | 265 | 332 | 1 | **+47** | +47 |
| 3 | 1,2 | 20.1 | 5.9 | 100% | 39.1 | 171 | 229 | 3 | **+54** | +54 |
| 5 | 2 | 36.8 | 6.7 | 100% | 21.4 | 94 | 144 | 5 | **+59** | +59 |
| 6 | 2,3 | 55.6 | 7.8 | 100% | 14.2 | 62 | 111 | 6 | **+60** | +213 |
| 8 | 3 | 66.4 | 8.5 | 100% | 11.9 | 52 | 101 | 8 | **+58** | +260 |
| 9 | 3,4 | 80.5 | 8.4 | 100% | 9.8 | 43 | 82 | 9 | **+66** | +166 |
| 11 | 4 | 99.6 | 8.3 | 100% | 7.9 | 31 | 66 | 11 | **+69** | +76 |
| 12 | 4,6 | 125.1 | 9.1 | 100% | 6.3 | 25 | 58 | 12 | **+70** | +154 |
| 14 | 6 | 139.6 | 9.6 | 100% | 5.6 | 22 | 54 | 14 | **+69** | +184 |
| 15 | 6,7 | 159.6 | 10.0 | 99% | 4.9 | 19 | 49 | 15 | **+70** | +170 |
| 17 | 7 | 177.1 | 10.4 | 98% | 4.4 | 17 | 46 | 17 | **+69** | +160 |
| 18 | 7,8 | 190.3 | 11.0 | 88% | 4.1 | 16 | 45 | 18 | **+68** | +152 |
| 20 | 8 | 219.1 | 12.2 | 65% | 3.6 | 14 | 44 | 20 | **+65** | +138 |
| 21 | 8,9 | 244.9 | 10.9 | 73% | 3.2 | 11 | 35 | 21 | **+70** | +102 |
| 23 | 9 | 258.1 | 10.3 | 78% | 3.1 | 10 | 31 | 23 | **+71** | +85 |
| 24 | 9,10 | 281.5 | 11.5 | 74% | 2.8 | 10 | 32 | 24 | **+68** | +81 |
| 26 | 10 | 294.1 | 12.1 | 72% | 2.7 | 9 | 33 | 26 | **+66** | +78 |
| 27 | 10,11 | 306.5 | 11.8 | 61% | 2.6 | 9 | 30 | 27 | **+66** | +89 |
| 29 | 11 | 332.6 | 11.1 | 39% | 2.4 | 8 | 26 | 29 | **+68** | +110 |
| 30 | 11,12 | 351.9 | 10.9 | 39% | 2.2 | 8 | 24 | 30 | **+68** | +108 |
| 32 | 12 | 367.6 | 10.7 | 39% | 2.1 | 6 | 23 | 32 | **+66** | +105 |
| 33 | 12,13 | 387.6 | 10.7 | 39% | 2.0 | 6 | 22 | 33 | **+66** | +103 |
| 35 | 13 | 403.6 | 10.6 | 39% | 2.0 | 6 | 21 | 35 | **+65** | +100 |
| 36 | 13,14 | 425.8 | 10.2 | 39% | 1.9 | 6 | 19 | 36 | **+66** | +86 |
| 38 | 14 | 435.6 | 10.0 | 39% | 1.8 | 5 | 18 | 38 | **+64** | +79 |
| 39 | 14,15 | 441.6 | 9.9 | 39% | 1.8 | 5 | 18 | 39 | **+64** | +78 |
| 41 | 15 | 467.1 | 9.7 | 39% | 1.7 | 4 | 16 | 41 | **+62** | +76 |

Cheapest depth a player can actually HOLD (win ≥ 95%): **km 12**, at +70 Vigor.
<!-- /generated -->

**The answer to "at what depth" is: four kilometres further than a new player
will walk.** Four kilometres of walking is worth more than the entire deficit,
and the flip lands at km 4 — the first depth the moose spawns at. Depth then has
a measured **optimum** rather than an open ceiling: Vigor stops being the binding
constraint at about km 4, and by about km 8 survival takes over (88% win at km 10,
79% at km 11, 46% at km 13, 0% at km 20). What §2 argued from prose is now a
table, and it holds — but the window it leaves open is **km 4 to km 7**, four
kilometres wide, and that is the whole of the intended opening.

> *Re-measured 2026-09-14, after tier 1 was filled (`spec-bestiary.md` §3).* The
> shape above is unchanged and every number under it moved. Km 1 costs **270**
> rather than 335 and takes **53.4** kills rather than 92.2 — the viper and the
> eagle are what a shallow kilometre is made of now. The middle of the band paid
> for it: km 4 fell from +44 to **+3** and km 7 from +66 to **+45**, because a
> level-1 creature spawns across km 1–10 and drags that whole band's average XP
> down. Km 2 is a row at all for the first time, at −94.
> *Superseded the same day by the XP halving.* `mobXP.coefficient` went **26 → 13**
> and every `xpReward` with it, so every figure in this note is now the record of
> an intermediate state that never shipped on its own. Current: km 1 costs
> **106.1** kills and **−665** Vigor, km 2 −299, km 4 **−106**, km 7 **−13**, and
> the cheapest holdable depth pays nothing at all. (The last two Vigor of each
> of those went to the silver find on 2026-09-15, which took its 2% out of the
> `loot` bucket — so the trail feeds fractionally less and pays coins instead.) The causal claims above still
> hold — they are about the dilution a level-1 creature causes, which the XP
> change did not touch.
>
> *And again the same day, after the other five creatures were re-solved.* The
> Vigor column barely moved; the **win** column moved a great deal — km 10 from
> 95% to 88%, km 13 from 66% to 46%, km 17 from 34% to 8%. A level 1–3 player
> could walk much deeper than they should have been able to, because the deep
> roster was carrying a quarter of its archetype's danger. The cheapest depth a
> player can actually HOLD moved **km 10 → km 7**, and the profitable-and-
> survivable window narrowed from km 4–11 to **km 4–7**. That is the design
> asserting itself, not a regression: depth is supposed to be the dial.
>
> *Re-measured 2026-10-02, after tier 2 (`spec-bestiary.md` §10).* The roster was
> re-numbered and re-banded, and the opening moved with it. Km 1–2 hold the viper
> alone at 13 XP, so km 1 takes **60.6** kills and ends **−305** Vigor short instead of
> 106.1 and −665. Km 1–5 drop no meat at all, because the boar now starts at km 6.
> The first row that is both profitable and held at 100% is km 12, at +8, and the
> ledger's cheapest holdable depth is **km 17 at +18**. **That window is the ledger's,
> not a newcomer's.** The ledger fights with the armoured on-curve reference, while a
> real level-3 player in the registration kit loses about 47% of a bar to every
> moose on km 12–16 (measured in the tier-2 sandbox). The third modelling choice below
> no longer moves anything either: the level-gap scaler has been 1.0 since the same
> day.
>
> *Re-measured 2026-10-23, after foraging lost its zones (`spec-bestiary.md` §13).* Every
> band forages all eight materials now, so the trail feeds a little more at every depth:
> the shallow band keeps its berries and nuts and adds the duck egg, and the deep rows
> trail more than they did, because berries and nuts are found there again. The
> cheapest holdable depth is the same kilometre, a few Vigor better; the shallow opening
> is still bankrupt, and the finding still fires.
>
> *Re-measured 2026-10-30, after №5–14 moved a level up (`spec-bestiary.md` §14).* The
> shallows did not move — no creature below the moose changed. The moose-and-stag stretch
> pays less and holds worse: km 12 nets +6 where it netted +13, km 17 +12 where it netted
> +21, and the win rate falls to 83% at km 18 (from 94%) and 50% at km 20 (from 79%). The
> cheapest holdable depth is still km 17, and the finding still fires.

Three modelling choices carry that result, and each of them moves it by more than
the deficit this section was arguing about:

- **A kill's raw meat is not income here.** It restores nothing as found, and
  every recipe that turns it into a portion is a `kitchen` recipe — a room gated
  on estate tier 2, which is the level this stretch ENDS at. It is printed as
  `if cooked` and kept out of the net. Since 2026-09-14 that column is **0 at
  km 1** — neither level-1 creature drops anything — and 65 Vigor at km 4. It
  was 774 at km 1 when the boar was the only thing living there.
- **Only forage that is edible as found counts.** Half the km 1–10 pool is lumber
  and river pebble, and the potato deeper in needs the same locked kitchen.
- **Kills use the level-gap scaler.** The generated table in §2 prints 79 as the
  flat 788 ÷ 10 — the cheapest single creature, ground alone — and labels it
  correctly. The ledger's 53.4 is a different path and not the same one decayed:
  it is the whole km-1 pool by spawn weight, where the eagle's 34 XP outweighs
  the decay applied to the viper's 10.

Excluded and named rather than rounded away — silver (hide sells, quests pay, the
trader stocks both food and the lumber a kitchen would want), the events the
approach walk rolls on the way in, and re-entered rooms, which since 2026-09-10
carry a HIGHER encounter weight than fresh ground rather than a decaying one — so
a kill found on the way home costs less walking than the 2.5 rooms charged here.
All three push the same way, so every row is a **floor** on the opening rather
than an estimate of it.

The band is `opening.shallow_is_bankrupt`, and it is a warning rather than a
broken band for the reason §7 gives: measure before retuning, so nothing here
fails a build on a number the project has agreed to look at first.

> *Changed 2026-09-14, and the report changed it rather than a person.* Halving
> mob XP moved the finding from `opening.shallow_is_bankrupt` to
> **`opening.vigor_bankrupt`**: *"levels 1–3 end 13 Vigor short at their cheapest
> holdable depth (km 7) — 0.1× the entire stock a player has before the estate
> exists."* The qualifier is gone because the exemption is: there is no longer a
> depth that is both survivable and profitable for a level 1–3 character. It is
> 11 Vigor, so it is marginal rather than fatal, and it is the honest cost of the
> XP change — **XP and Vigor are the same currency at one remove**, because XP
> comes from kills and kills cost Vigor. The fix belongs to the opening's own
> knobs (food, loot, the estate's first tier), not to the XP rate, and it is now
> the oldest open item in this document.
>
> *Changed back 2026-10-02, by tier 2.* The finding is `opening.shallow_is_bankrupt`
> again: *"km 1 ends the opening 305 Vigor short where km 17 ends it +18 — the stretch
> is solvable only by walking deeper than a new player will."* A depth that is both
> survivable and profitable exists in the ledger again — but see the note above: it is
> survivable for the reference character, not for a level-3 player without armour. The
> open item stands, and so does where it gets fixed: the opening's own knobs.
>
> *Noticed in the same pass and deliberately left alone:* the fortune deck's
> `20_judgement` grants a **flat 75 XP**. Halving mob XP did not change its
> absolute value — the level curve did not move — but it doubled against a kill,
> from 7.5 level-1 creatures to **15**, while still being 1.5% of one rabid bear.
> Same shape as `balance.portion_rots`. The fix is the one quest rewards already
> use: ride `mobXP.exponent` so the card is worth a fixed NUMBER OF KILLS at every
> level. The other two XP cards are multipliers and do not have the problem.

---

## 3. What a kill returns

<!-- generated: roi-content spec economy -->
**What a kill returns** — cooked meat is 14 Vigor a portion

| enemy | L | archetype | lootMult | meat | as Vigor | hide | as silver | hide ×mult | trophy |
|---|---|---|---|---|---|---|---|---|---|
| `enemy.wild_viper` | 1 | trash | ×0.5 | 0.00 | 0.0 | 0.00 | 0.0 | 0.00 | `mat.trophy_venom` 0.05 |
| `enemy.wild_eagle` | 2 | skirmisher | ×1.2 | 0.00 | 0.0 | 0.00 | 0.0 | 0.00 | `mat.trophy_feather` 0.05 |
| `enemy.wild_boar` | 3 | normal | ×1.0 | 0.70 | 9.8 | 0.80 | 2.4 | 0.80 | `mat.trophy_fang` 0.05 |
| `enemy.rabid_fox` | 4 | skirmisher | ×1.2 | 0.00 | 0.0 | 0.70 | 2.1 | 0.84 | `mat.trophy_fang` 0.05 |
| `enemy.wild_moose` | 6 | normal | ×1.0 | 0.90 | 12.6 | 0.40 | 1.2 | 0.40 | `mat.trophy_horn` 0.15 |
| `enemy.wild_stag` | 7 | normal | ×1.0 | 0.90 | 12.6 | 0.40 | 1.2 | 0.40 | `mat.trophy_horn` 0.15 |
| `enemy.wild_buffalo` | 8 | brute | ×1.7 | 0.90 | 12.6 | 0.40 | 1.2 | 0.68 | `mat.trophy_horn` 0.15 |
| `enemy.rabid_lynx` | 9 | skirmisher | ×1.2 | 0.00 | 0.0 | 0.40 | 1.2 | 0.48 | `mat.trophy_claw` 0.15 |
| `enemy.rabid_wolf` | 10 | normal | ×1.0 | 0.00 | 0.0 | 0.40 | 1.2 | 0.40 | `mat.trophy_fang` 0.15 |
| `enemy.wild_tusker` | 11 | brute | ×1.7 | 0.90 | 12.6 | 0.40 | 1.2 | 0.68 | `mat.trophy_fang` 0.15 |
| `enemy.wild_bear` | 12 | brute | ×1.7 | 0.90 | 12.6 | 0.40 | 1.2 | 0.68 | `mat.trophy_claw` 0.15 |
| `enemy.wild_aurochs` | 13 | brute | ×1.7 | 0.90 | 12.6 | 0.40 | 1.2 | 0.68 | `mat.trophy_horn` 0.15 |
| `enemy.rabid_pack` | 14 | skirmisher | ×1.2 | 0.00 | 0.0 | 0.40 | 1.2 | 0.48 | `mat.trophy_fang` 0.15 |
| `enemy.rabid_bear` | 15 | elite | ×3.0 | 0.00 | 0.0 | 0.80 | 2.4 | 2.40 | `mat.trophy_claw` 0.30 |

`lootMult` does not apply today — no award site reads it, so `hide`
is what the table says regardless of archetype. `hide ×mult` is what
the same row would yield if the multiplier scaled QUANTITY, which is
the only factor that survives: scaling `chance` saturates at 1.0, and
rounding a quantity of 1 collapses ×0.5/×1.0/×1.2/×1.7 into 1 or 2.
`trophy` is every other row (`spec-bestiary.md` §15) with what a kill
returns of it on average.
<!-- /generated -->

Against a cost the simulator prints. **This block is a QUOTE from `roi-content
simulate`, not a `spec` table** — no `<!-- generated -->` marker can reproduce it,
so it carries its own date and has to be re-pasted by hand whenever the pace
moves — it went stale the same day the pace changed, and nothing in the drift
check could have said so. That is the argument for keeping numbers inside markers
wherever a `spec` command can emit them, and for dating them where none can:

```
    (roi-content simulate, 2026-09-10)
    class     vigor/kill  kills to 40  taps to 40   days on the estate alone  taps/day
    warrior     15.7          3925        44413       86.5                   513
    archer      15.1          3925        42784       83.3                   513
    mage        14.2          3925        40240       78.4                   513
    spread 10% — the plan asks for each class within ±7% of the mean
```

So: **clean game roughly pays for itself, Blighted game is a pure loss, and the
shallowest creatures are the worst deal in the table.** The Blight starving the
player as well as fighting them is the design working. The shallow end running at
a loss is not; it is §2.

> *Amended 2026-09-14, with tier 1 (`spec-bestiary.md` §3).* It is no longer the
> boar that a player meets first, and the two creatures that replaced it there —
> the viper and the eagle — return **nothing at all**, by decision. So the worst
> deal in the table is now a kill that pays zero against a fight that costs
> Vigor, and it is the first two kills anyone makes. The boar keeps its 0.70 meat
> and now meets the player at km 2 instead of km 1; its `lootMultiplier` rose
> ×0.5 → ×1.0 with the archetype, which changes nothing until §5 wires that
> multiplier to quantity.

> *Amended 2026-12-25 (`spec-bestiary.md` §17).* From the moose on a kill returns less: 0.90 meat for 1.60–1.70,
> 0.40 hide for 0.70–0.90. The boar (0.70 and 0.80) is now close behind them in meat, and no beast returns more hide. For the most
> active player that is about 1,360 → 1,000 🪙 of hide a day.

> *Amended 2026-11-05, with the trophies (`spec-bestiary.md` §15).* The viper and
> the eagle return something now — a venom and a feather, one kill in twenty — and
> every creature gains the table's `trophy` column. It changes neither currency:
> a trophy restores no Vigor, cooks into nothing, and the trader buys none until it
> has a use, because a sale that is the only thing to do with a drop is silver
> paid for a kill (§4b). So the Vigor and silver columns, and the conclusion
> below, stand as they were. The trophy rows are authored like the hide's — by
> hand, the rabid bear's at ×2 — so §5's re-normalisation takes them in with the
> rest.

**Past km 31 nothing edible spawns at all.** Only the rabid bear reaches that
deep in the approved roster, and foraging nets −0.5 Vigor per fresh room in every
zone, so the deepest third of the map is a pure Vigor sink that has to be entered
carrying everything it will cost. That is a legitimate design for a *deep* zone
and it is worth keeping — but it is currently true of km 31–49, which is where
the draft band lives and where content arrives after the rebalance.

---

## 4. Silver: a faucet with almost nothing to drain it

<!-- generated: roi-content spec economy -->
**Every ladder, priced at those buy prices** — the cost of skipping the grind entirely

| ladder | materials | direct silver |
|---|---|---|
| estate →T2 | 118 | 0 |
| estate →T3 | 390 | 0 |
| estate →T4 | 1484 | 50 |
| estate →T5 | 2924 | 150 |
| estate →T6 | 4126 | 400 |
| estate →T7 | 5744 | 1000 |
| plots, 6 × `farm` | 1870 | 0 |
| plots, 6 × `forest` | 2372 | 0 |
| plots, 6 × `mine` | 2666 | 0 |
| plots, 6 × `coop` | 1740 | 0 |
| bag, every step | 6314 | 0 |
| training ground L1 | 190 | 150 |
| training ground L2 | 468 | 400 |
| training ground L3 | 1304 | 800 |
| `gear.rusty_sword` T1→T9 | 9028 | 0 |
| `gear.simple_bow` T1→T9 | 7874 | 0 |
| `gear.wooden_staff` T1→T9 | 7598 | 0 |
| **every row** | **59160** | |
| **one player** — a single weapon ladder, a full estate of plots | **35342–37710** | |

**The sinks that are not a ladder**

| sink | silver | note |
|---|---|---|
| enchant one armour piece to +5 | 2750 | ×4 armour slots = 11000 |
| the Master's armour | 810 | one-off |
| the Master's smelt | 10 | a piece of iron, the player's ore, no board |
| repair | 25% of value | per repair, ongoing; a weapon 0.5 a point |
| raise one plot to its top level | 2750 | ×6 built plots = 16500; materials 2472–3772 a plot at buy prices; `hazel` 550 + 900 |
| found a guild | 3000 | one-off, level 10 |
| raise the guild's house to level 2 | 2000 | the whole guild; materials 6400 at buy prices |
| raise the guild's house to level 3 | 6000 | the whole guild; materials 19000 at buy prices |
| raise the guild's house to level 4 | 12000 | the whole guild; materials 38000 at buy prices |
| raise the guild's house to level 5 | 24000 | the whole guild; materials 76000 at buy prices |
| market listing | 5 | per lot, up to 5 |
| arena tithe | 10% of the stake | the only PvP drain |
| tavern food | 25–180 | per dish |
| tavern wagers | none | payout is in `CapitalController.runRound` — ×2 on a win, refund on a tie, so a fair die is a 0% edge |
| the fortune teller's tinctures | 10–40 | per tincture, the plants and the trophy on top |
| the fortune teller's card | 10 | at most one a game day; a dispel 30, then one final second card 20 |
| the stable's wagon | 100–2160 | per hire, 4 lengths (`spec wagon`) |
| the stable's Rysak | 50–1080 | per hire, 4 lengths (`spec horse`) |

**The faucet** — one job per NPC per game day, taken at the NPC

| NPC | jobs | offered from | L1 | L8 | L20 | L40 |
|---|---|---|---|---|---|---|
| trader | 6 | 1 / 1 / 1 / 3 / 8 / 13 | 24 | 49 | 51 | 63 |
| master | 5 | 1 / 1 / 1 / 5 / 7 | 25 | 28 | 33 | 41 |
| tavern | 5 | 1 / 1 / 3 / 4 / 5 | 25 | 39 | 45 | 56 |
| fortune | 4 | 1 / 1 / 2 / 3 | 25 | 28 | 32 | 40 |
| **per day** | | | **99** | **144** | **160** | **199** |
<!-- /generated -->

*AMENDED 2026-09-07 — the faucet was retuned by the finding below.* The authored
rewards were halved, a job is now offered only from its own level band and taken
by hand at the NPC, and what it pays grows with the player: silver linearly at
1.5% a level, XP on the `mobXP` exponent so a job stays worth the same number of
kills, Vigor on the pool it refills. *(2026-11-14: XP on an exponent of its own,
`economy.questRewards.xpExponent` = 1.25 — level 1 unchanged, about 59% less at
level 20; `king.md` §6.9.)* Read off the four columns above, the daily
take runs **78 → 153** across the arc where it used to be a flat **220** — never
above the old number at any level, and roughly **10,000 over ~90 days** against
the ~19,800 the old table implied. Six early jobs were authored alongside the
bands (forage deliveries a level-1 player can actually finish), so each NPC now
offers three at level 1 rather than one — the bands would otherwise have handed
a new player the same job every day until level 6.

> *Amended 2026-10-11.* Five delivery jobs paid less silver than their items cost at the trader,
> so a player who bought the items lost by the job. The owner had each raised to break even
> against BUYING at the level the job opens (authored at level 1 and scaled as above):
> `trader.hides` 30 → 60, `trader.iron` 50 → 91, `master.ore` 50 → 141, `tavern.supplies`
> 30 → 60 and `tavern.cook` 30 → 40 (its three roasted meats priced at their ingredients, 42;
> the hunter's stew, 42 each, still loses). The take in the faucet table now runs **98 → 217**
> where the paragraph above reads 78 → 153, still under the old flat 220 at every column; the
> ~10,000-over-90-days figure was not re-derived. Against SELLING, those items now fetch double
> at the job: 10 hides are 30 at the trader and 60 at the board.
>
> *Amended 2026-11-14 (`king.md` §6, `spec-tinctures.md` §7).* The iron jobs were re-cut for plot
> levels and the forest's ore, and the fortune teller became the fourth board: the take now runs
> **123 / 143 / 165 / 205** at L1 / 8 / 20 / 40. Her board adds a job a day (+25 at L1); the
> Master's column falls at L20 and L40 (71 → 33, 88 → 41), because «Ковальська руда» asks 8 ore
> from level 5 at 3 🪙 an ore where it asked 8 iron from level 10 at the trader's 20. Read off
> the Pi the same day: the three changed jobs paid 3,394 🪙 in their last week, 1,016 under the
> new rewards, and a fourth board used as much as the others would pay about 2,200.
>
> *Amended 2026-12-08, before the wipe (the owner's pick by quiz).* `trader.hides` and `tavern.supplies`
> open at level 3, not 1: hides and raw meat drop only from a kill, and the first beast that carries
> either is the boar at km 6–10 (0.8 of a hide and 0.7 of a meat a kill, so ≈13 and ≈9 boars a job) —
> where the King himself sends a player at level 3 («Глибше в гущавину», km 7). The trader and the
> innkeeper offer two jobs each below level 3 where they offered three, and the take at L1 falls
> **123 → 100** (the two dearest jobs of the first board left it); from level 3 on nothing moved.

Against that, **the mandatory spend is 1,600 silver** (2,950 with the Training Ground since 2026-09-27), every other silver cost in
the game is optional, and the largest optional one is enchanting at 1,660 an
item. Hides add roughly 2.4 silver a kill across 3,925 kills.

> *Amended 2026-10-06 (`spec-items.md` §11).* The sinks row above read «enchant
> one item to +5 | 1660 | ×5 filled slots = 8300» until this date. It counted
> the weapon's slot, and the bench has only ever taken armour. More to the
> point, the enchant was a sink nobody had a reason to use — a full set cost
> 6,640 silver and 380 hides for +3 DEF and +4 HP. It is the armour's ladder
> now, and the owner made its price its only gate: 50 × level² silver a piece,
> 11,000 for a set. That is the largest optional sink in this table, sized like
> the ladders above it, and the fastest saver cannot finish it before about
> level 22.

> *Amended 2026-10-10.* The repair row read «50% of value» until this date. The owner halved
> it (`master.json` → `repairCostFraction` 0.5 → 0.25; the weapon keeps its 1 🪙 a point) on
> players' complaints, measured on the public test's `fight_log`: newcomers wore 60–460 points a
> day against the ~78–103 their jobs pay, and an L8 player with 386 🪙 faced a 436 🪙 full repair
> with every piece at 0. The surplus this section describes is a late-game one; the repair was
> landing on the early game. The max shave per repair stays as it was, on the owner's word.

> *Amended 2026-10-24, the wear.* A fight wears less: a win ½ (one point in half the fights), a
> flee 1, a death 2, where it was 1 / 2 / 3 (`tuning/economy.json` → `gear.wearBudget`). On the
> public test's week to 10-24, 84% of the wear came from wins and the busiest player, at L12, averaged
> 390 points a day; the same fights at the new budget wear 3,900 points where they wore 7,769. The
> repair row above kept its 25% of value per repair for it — until the same night (below).

> *Amended 2026-10-24, the repair price.* The repair row reads «50% of value» again (`master.json` →
> `repairCostFraction` 0.25 → 0.5; the weapon keeps its 1 🪙 a point, the shave its 1), on the owner's
> word once the softer wear was built. Priced on each player's own worn kit over the public test's week
> to 10-24 23:20, the forest's fights wore 7,663 🪙 of repair at the old wear and 0.25 (the live rules
> that week), 3,848 at the new wear and 0.25, and 6,854 at the new wear and 0.5 — so the two changes
> together leave a day's repair about a tenth under what it cost before them, and half of what it cost
> before 10-10 (13,652). A player with only the weapon is untouched by the fraction and pays half.

> *Amended 2026-12-23, the repair halved again, the weapon's too.* Players of the new game called it dear, and the owner halved it all: `master.json` →
> `repairCostFraction` 0.5 → 0.25 and `weaponRepairPerPoint` 0.5, a number of the data now, where the code charged 1. Read off production the same evening
> (`.memory/rebalance.md` → "The repair halved for good measure"): 14 of the 27 active players at levels 7–9 could not pay for mending all they wore, 6 at the
> new price; the server's repair falls from about 8,000 🪙 a day to 4,000. The silver has more places to go than in October: the wagon, the Rysak, the tinctures
> and the plots' levels have come since. The shave stays, on the owner's word.

> *Amended 2026-10-24 (`spec-progression.md` §7).* A plot costs materials now: the player's Nth
> plot pays N of its type's recipe, the first without clay and iron. The four `plots, 6 × …`
> rows above price six plots of one type; `one player` adds a full estate of them at the
> cheapest and the dearest type for every plot number — 1,732 and 2,670 — so it reads
> 34,558–36,878 where it read 32,826–34,208. No silver is charged, so the mandatory spend above
> is unchanged; the ~21,900 below was not re-derived.

> *Amended 2026-11-08 (`spec-wagon.md`).* The stable's wagon joins the sinks: 100 / 190 / 670 /
> 2,160 🪙 for 1 hour / 3 hours / 1 day / 7 days, the owner's start and the curve 100 × hours^0.6.
> It changes no price at the trader; it only saves the road and the taps of carrying. At 100 🪙 an
> hour it pays on valuable cargo — 4% of a 235-place run of iron or clay, 43% of one of pebbles
> (§5 of that spec) — so the bulk materials will mostly still travel by bag.
>
> *Amended 2026-11-09 (`spec-horse.md`).* The Rysak joins them: 50 / 100 / 340 / 1,080 🪙 for the same
> four lengths, the wagon's curve from a start of 50. It changes no price and carries nothing; it only
> saves 30 seconds a crossing.

**The trader is the economy's only real drain, and using it is a choice.** Buying
every material rather than gathering it costs ~21,900 — which is almost exactly
the faucet, and that is the sizing working. A player who forages instead ends the
game with roughly twenty thousand silver and nothing to spend it on.

Three specific things fall out of the printed tables:

**The spread is a flat −50% on every line.** Buy at 2×, sell at 1×, for every
item the trader handles. It is honest and legible; it is also completely
uniform, so no material is ever a better or worse thing to trade than any other,
and there is no reason to prefer selling one thing over another.

**The forge adds no silver value in either direction.** Ten iron costs 200 to
buy and one ingot costs 200; ten iron sells for 100 and one ingot sells for 100.
Smelting is therefore pure inventory compression — ten bag slots into one, which
against a 25-slot starting bag is real, but it is a storage mechanic wearing an
economy's clothes.

> *Amended 2026-11-12 (`spec-progression.md` §9.2.16–19).* No longer so. The forge takes 2 🪵 beside the
> 10 🔩, the trader sells no ingot (a row without a buy side), and he pays 120 🪙 for one, the owner's
> pick. That is 20 over ten iron's 100, and 16 over the parts' 104, so making an ingot to sell pays a
> little. The loop through him stays shut: the parts cost 208 from him, and `trader.recipe_arbitrage`
> refuses any price above that. The ladders' table (§4) prices an ingot at that 208, since he sells none.

**The tavern has exactly a 0% house edge.** A win pays `wager × 2`, a tie refunds,
and two fair six-sided dice give 15/36 · 6/36 · 15/36 — so the expected value is
zero to the silver. It is a variance machine, not a sink. Whether that is right
is §7: a gambling table that takes nothing is a strange thing for an innkeeper to
run, but it is also the only place in the game where silver is *at risk*, which
has its own value when silver has so little else to do.

---

> *Amended 2026-12-23 (`spec-teller-buys.md`).* One more faucet: the fortune teller buys herbs and trophies at 5–20 🪙,
> about 8–9 🪙 for a walk to km 10 and back.

## 4b. Coins on the ground (added 2026-09-15)

A fifth step event. Walking a kilometre can turn up **2, 5, 10 or 20 silver**,
credited on the spot.

**It is not monster silver, and the distinction is the whole reason it could be
built.** Phase 8C deleted coin drops from kills and the decision stands — a
corpse full of coin is a faucet with no sink, and `enemies.silverReward` /
`archetypes.silverMultiplier` are gone from the schema. This is a *find on a
step*: it has no relationship to what was killed, needs no per-creature curve,
and cannot be farmed by picking soft enemies. Attaching it to a victory instead
would be the deleted mechanic wearing a new name.

**The denominations are a rule, not four chosen numbers.** Weights are
`10 : 4 : 2 : 1` against `2 : 5 : 10 : 20`, which is `1/amount` scaled to
integers. The chance is therefore inversely proportional to the find, and **every
denomination contributes the same expected silver** — 1.18 each, 4.71 a find. A
fifth denomination is added by writing `1/amount` again rather than by
re-balancing the set.

| find | weight | chance in the event | once every |
|---|---|---|---|
| 2 | 10 | 58.8% | 85 km |
| 5 | 4 | 23.5% | 212 km |
| 10 | 2 | 11.8% | 425 km |
| 20 | 1 | 5.9% | **850 km** |

**Frequency is 2 of 100, taken from `loot`** in every row including the passive
table — a find is a second kind of loot, not a second kind of nothing. So one
step in fifty pays, and ≈94 silver arrives per 1000 km walked. Against quest
income of 96–152 a day that is a **+28%** faucet for a player who walks hard; the
archer measured on 2026-09-14 had covered 1,703 km in six days, which is 34
finds and two twenties.

**Depth does not enter, deliberately.** Every other reward in the forest scales
with how deep it was taken. Making this one scale would turn flavour into a
progression lever that has to be balanced against the estate — for a faucet §4
has already measured as ~20,000 in surplus. A find is a find at km 1 and at km
40, and it fades on its own as the purse grows, which is the intended life of the
mechanic.

**What it costs, and it is not silver.** The 2 weight came out of `loot`, so the
trail feeds 2% less: the opening ledger's km 1 went −647 → **−665** Vigor and km 7
−11 → **−13**. Two Vigor a step of depth, traded for coins. That is the honest
shape of the trade and it is in §2's table, not asserted here.

**This makes the surplus worse, and it was added anyway.** §4 says the fix for
over-supplied silver is more to buy rather than less to earn; this is neither.
It ships as flavour on the user's call, sized at the low end for exactly that
reason — the frequency is the knob if the surplus ever starts to matter, and it
is one number in `tuning/exploration.json`.

---

## 5. The `lootMultiplier`, wired to quantity

Every archetype declares one — trash 0.5 · normal 1.0 · skirmisher 1.2 · brute
1.7 · **elite 3.0** · **boss 8.0**. It is mapped into the domain and fingerprinted
by the content digest, and **no award site reads it**: both loot paths go through
`ExplorationService.rollLootDrops`, which rolls each table row's own chance and
nothing else.

**Decided: it is wired up, and it multiplies QUANTITY.** The archetype table is
already the contract for rounds, share of a bar, absorption, dodge, crit and XP;
loot is the one multiplier in it that silently does not apply, and an elite that
drops what a trash mob drops is the same defect as the `silverReward` that had no
curve. Three things make *quantity* the only workable factor:

- **Scaling `chance` saturates.** It is a probability; ×3.0 on anything above
  0.34 is clamped, and the boar's 0.8 hide would become 2.4, which is not a
  number a probability can be.
- **Scaling quantity is linear and unbounded**, which is what a reward multiplier
  wants to be.
- **But quantity is an `Int` and the multiplier is a `Double`**, and rounding
  destroys the very distinction it is there to make: at a base quantity of 1,
  ×0.5 · ×1.0 · ×1.2 · ×1.7 all round to 1 or 2 and the six archetypes collapse
  into two. **The fractional part becomes a probability, not a rounding** —
  `floor(q × m)` items, plus one more with probability `frac(q × m)`. Expected
  yield is then exactly `chance × quantity × lootMultiplier` at any base
  quantity, including 1, which is the base almost every shipped row uses.

### The consequence, which the table prints rather than hides

The `hide ×mult` column in §3 is what each row would yield once the multiplier
applies. Read the elite: **1.80 becomes 5.40**, because its loot table was
*already* hand-differentiated — somebody answered "an elite should drop more" by
writing 1.8 into the row. Wiring the archetype in on top applies that answer
twice.

So wiring it is not a one-line change at the award site. **The loot tables have
to be re-normalised to a base first**, exactly as the stat lines are being
re-normalised to the archetype contract: the row says what the creature drops,
the archetype says how much its rank multiplies that. Two answers to one question
is what the whole content pipeline exists to remove, and this is the last place
in the bestiary still holding both.

Which puts it, unambiguously, **in the same package as the bestiary
regeneration** — after the rebalance. Changing what a creature rewards before
changing what a creature *is* measures nothing.

## 6. The mine stopped being optional

`spec-bestiary.md` §7 reconciled the zones and moved foraged iron and clay from
km 3 to km 11. The estate T3 upgrade still wants **8 iron at player level 7**,
and the mine plot — which produces iron — opens at estate T2, player level 4.

So the chain is now: reach level 4, clear a plot, put a mine on it, and wait,
because the alternative is walking to km 11 at level 7 or buying iron at 20
silver a unit. That is a real change to how the first week plays, it was weighed
and accepted when the zones were reconciled, and it is recorded here as the
ledger entry it is rather than as a footnote there.

**It compounds with §2.** The opening asks for 92 kills at km 1 before the first
plot exists (§2, *Measured*), and the mine sits behind that same gate — iron is
the first material the estate ladder cannot do without. §2's measured answer
shortens this problem rather than removing it: a player who walks to km 4 needs
nine kills instead of ninety-two, but the mine is still three levels away, and
they are the same first week.

> *Amended 2026-11-13.* Both halves of the chain have moved. Since 2026-10-23 iron was foraged at
> every km (`spec-bestiary.md` §13). Plot levels (`spec-progression.md` §9, built, not live at this
> writing) make the mine yield ore from its level 2, and only the workshop at T3 smelts it. Since
> 2026-11-13 the forest yields ore too, never iron (§13.6). So before T3 iron is only bought: from the
> trader at 20 🪙 a piece, or from another player at the Базар. The decree «Камінь і залізо» (level 5) wants 10 in the warehouse: 200 🪙 against
> the 120 it pays. The step to T3 then takes 8 of them.
>
> *Amended 2026-12-23 (`spec-master-smelts.md`).* No longer only bought: the Master smelts a player's ore for 10 🪙 a piece, from level 1.

---

## 7. Decisions (approved 2026-09-01)

**`spec-progression.md` §3 is amended.** "About eleven kills to reach level 4" is
wrong — eleven reaches level 2, and level 4 takes 79 boars and 664 Vigor of
deficit against a 105 pool. The correction goes in that document, along with the
actual reason the opening works: **the player is meant to walk deeper than is
comfortable**, where the moose pays 223 XP against the boar's 10 — twenty-two
boars for a four-kilometre walk.

**The opening gets a measurement before it gets a retune** — decided. `roi-content
simulate` reports pace as an aggregate over levels 1–40 and says nothing about
the only stretch with no estate behind it. The band to add: **can levels 1–3 be
completed, and at what depth**. Retuning first — the boar's meat chance from 0.70
to ~1.4 is the one-number fix — would be guessing at a number the report cannot
yet check.

> **DISCHARGED 2026-09-02.** The band exists (`OpeningLedger`, printed by both
> `roi-content spec opening` and `simulate`), and the answer is in §2 under
> *Measured*: yes, from km 4, best at km 10. **The one-number retune is no longer
> obviously wanted** — the boar's meat chance does not enter the opening at all,
> because the kitchen that would cook it opens at the level this stretch ends at.
> What the ledger points at instead is that the game never tells the player to
> walk, which is a first-hour teaching problem rather than a tuning one, and it
> belongs to the playtest.

**The `lootMultiplier` is wired up and multiplies QUANTITY, not chance** (§5) —
chance is a probability and saturates. The fractional part of `quantity ×
multiplier` becomes a probability rather than a rounding, because at a base
quantity of 1 rounding collapses four of the six archetypes together. It lands
with the bestiary regeneration, and **the loot tables are re-normalised to a base
in the same pass**: the elite's 1.80 hide is already a hand-written answer to
"elites drop more", and the multiplier would apply it a second time.

**The trader's uniform −50% spread, the value-free forge and the 0%-edge tavern
are recorded and left alone.** None of them is broken; all three are shapes
nobody chose, and each is a lever available when silver is given something to do.

**Silver is over-supplied and that is deferred.** Roughly 20,000 surplus over a
lifetime, against 1,600 of mandatory spend (2,950 with the Training Ground since 2026-09-27). The fix is more to buy, not less to
earn — which is items, which is after the rebalance.

---

## 7b. Zlatnyks: the Chancellery (added 2026-10-11)

A third currency, and it gates nothing in play. The zlatnyk («златник») enters only by the owner's
hand: a credit in the database, which the watchman announces to the player. It is never a drop
and never a reward. Its one sink is the palace's Chancellery («Канцелярія»; `treasury.json`, the
table's «Treasury»). On 2026-10-11 the owner chose to sell
the class change and nothing else. A new name, a new estate name and the upgrades were offered
and not taken. The weapon is reforged at its tier and wear, and there is no limit but the price.
**2026-12-16: the two rename charters joined it** — «📜 Грамота про зміну імені» and «📜 Грамота про зміну
назви маєтку» (`spec-chancellery.md`), at placeholders 50 and 30 until the owner's prices below.
**2026-12-17: two hires joined it**, priced by their lengths in `stable.json` — «🫏 Бричка» (`spec-brychka.md`) and «🏇 Скакун»
(`spec-skakun.md`), at placeholder prices at first. **The same day the Compass** («🧭 Компас», `spec-compass.md`): one-time, it finds
the last death's bag on its km.
**2026-12-17, the owner's prices** (one quiz): the class change **50** (100 before), the nickname 50, the estate's name 50, the
Compass 20, the Brychka 30 / 150 and the Skakun 20 / 100 for a day / a week — the month dropped from both.

<!-- generated: roi-content spec economy -->
**The Treasury** — what zlatnyks buy, in the order it lists them

| entry | kind | zlatnyks |
|---|---|---|
| `class_change` | `class_change` | 50 |
| `name_change` | `name_change` | 50 |
| `estate_name_change` | `estate_name_change` | 50 |
| `brychka` | `brychka` | by length |
| `skakun` | `skakun` | by length |
| `compass` | `compass` | 20 |
<!-- /generated -->

---

## 8. What this spec does NOT cover

- What items exist to buy — `spec-items.md`, and there are no new ones.
- What a set is worth — `spec-sets.md`.
- The XP curve and the level gates themselves — `spec-progression.md`.
- Guild treasuries, market price discovery and Arena stakes as *systems*. They
  move silver between players; this document is about where it enters and leaves.
