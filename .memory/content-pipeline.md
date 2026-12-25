# Content Pipeline (data-driven catalogs)

How game content is stored, loaded, validated and extended. Introduced by the
pre-release rebalance (see [rebalance.md](rebalance.md)).

## Why it exists

Every catalog used to be a static Swift array compiled into the binary, so any
balance change meant a rebuild and a redeploy. Content now lives in
`content/data/*.json` and the Swift catalogs are thin façades over a validated
snapshot.

## Targets

```
Modules/ROIContent    library, Foundation ONLY   DTOs · loader · validator · GameData snapshot · LocaleIndex
Modules/ROISim        library → ROIContent       the combat/progression/budget MATHS + the simulator
Modules/roi-content   executable                 CLI: validate · simulate
Tests/ROIContentTests                            315 tests; fast because no Fluent/Postgres/Telegram
Swift/                executable                 the bot; carries @_exported import ROIContent / ROISim
```

`Modules/`, not `Sources/` — `CLAUDE.md` states game code lives in `Swift/`, and
a `Sources/` directory would contradict that.

**A marker must record the FLAGS, not just the sub-command.** Fixed 2026-09-03:
`spec-items.md` and `spec-sets.md` carried `<!-- generated: roi-content spec items -->`
for blocks actually produced with `--levels 1,5,10,15,20,25,30,40` and
`--levels 1,10,20,25,30,40`. Every number in them was correct — only the ROW
SELECTION differed — but a checker cannot tell that from drift, so the blocks read
as permanently broken. The markers now carry the full command and all 31 groups
across the five specs reproduce from their own marker.

**Gotcha when checking a generated block verbatim:** a block may quote several
tables from ONE command that are not adjacent in its output — `spec-economy.md`
quotes "Every ladder" and "The faucet" from `spec economy` with "The sinks that
are not a ladder" printed between them. So compare **each blank-line-separated
group** against the command's output, not the block as one string; a whole-block
containment check reports that block as drifted forever and teaches everyone to
ignore the checker. (`spec opening` is also the one table that needs `-c release`
— it rolls 8000 fights per cell.)

**`roi-content spec <progression|gates|bestiary|items|sets|economy|opening|king|tinctures|wagon|horse|stars|referrals|winter|events|plots>`** prints the
tables a content specification quotes, from the code that owns the maths —
`ProgressionMath`, `EnemyGenerator`, `BudgetMath`, `BudgetCurve`. A spec full of
hand-typed numbers would be a fourth transcription of the same curves; this way
the document and the generator it feeds cannot disagree. Specs quote the output
inside `<!-- generated: … -->` markers, so **after any content edit, re-run the
command and refresh those blocks** — in Phase 10 that check caught two blocks the
enemy re-spread had silently invalidated. It guards tables, not the prose beside
them: see [[feedback-printed-numbers-protect-tables-not-prose]] in the auto-memory
bank for the error that discipline did not catch.

## Runtime shape

```
content/data/*.json
      ↓ ContentLoader.load      (decode, readable errors, FNV-1a content hash, NEVER sorts)
   ContentBundle                 DTOs, not yet validated
      ↓ ContentValidator         identity · enums · references · localization · ladders · timeScale
   GameContent  (DTO snapshot)   → GameData.install
   DomainContent (domain snapshot) → Catalogs.install
      ↑
  ALL 15 catalogs — Item · Enemy · Recipe · WeaponUpgrade · Bag · EstateUpgrade · Zone (8E)
  Trader · Tavern · Market · Guild · Arena · Master · Plot · Fortune · Quest · King (09-21) · TrainingGround (09-27)
  — every one reads Catalogs.current
```

`content/data/` holds 24 files: `arena · bags · enemies · estate_upgrades · events · fortune · guild · items · king · manifest · market · master · plots · quests · rarities · recipes · sets · stable · tavern · trader · training_ground · treasury · weapon_upgrades · zones` (`training_ground` since schema v14, 2026-09-27; `treasury` since schema v22, 2026-10-11; `events` since schema v29, 2026-10-29 — the holidays: their times, their manor's creatures as archetype contracts scaled, `EventMath` solving each level's line at install (the manor optional since v35, 2026-12-03, with the `cub` / `carols` / `deer` blocks); `stable` since schema v33, 2026-11-08 — the wagon's places and its rental lengths, `WagonCatalog`).
(The list had drifted twice before 2026-09-21: `rarities` and `sets` arrived in
Phase 6 and were never added here, and `king` in the decree chain. Counted from the
directory, not from memory.) **No Swift catalog array
remains** (Phase 3 closed 2026-08-29; `zones.json` was the last holdout, two
arrays inside `ExplorationService.rollLoot` that Phase 8E pulled out when
foraging became part of the food economy), so `ContentExporter` and
`--export-content` are gone. `ContentDigest` stays — it is the "confirm only the intended change" step
of the add-content workflow, not a migration leftover.

**Two snapshots on purpose.** The domain types (`Item`, `Enemy`, …) still live in
the main target, so `ROIContent` can only hold DTOs. Mapping DTO → domain on
every `find()` would allocate inside combat loops, so it happens once in
`DomainContent`. `ContentBootstrap.load` is the ONLY installer of either and
installs both from one bundle, so they cannot drift.

**Holders** use `nonisolated(unsafe)` + `NSLock`, not `Synchronization.Mutex`
(macOS 15, package targets 14) and not `@TaskLocal` (task-locals do not cross
`Task.detached`, and six long-lived detached tasks read catalogs). The façade
accessors must stay synchronous, non-throwing and nonisolated — ~315 call sites
read them from `Sendable` contexts.

**Boot order is load-bearing.** `ContentBootstrap.load` runs in `configure` right
after `Dotenv.configure` and BEFORE the database block: the dev-inventory seed
and `GearConditionService.backfillWeaponDurability` later in the same function
both touch a catalog, and `all` is a computed property that traps if read before
install. No `static let` anywhere may reference a catalog.

## Tuning tables (Phase 4)

`content/data/tuning/` holds six balance tables — plus `budget.json`, the item stat budget (below), seven
files in all — the numbers the formulas consume, as opposed to the rosters the player scrolls through. They decode by
rules of their own:

| File | Owns |
|---|---|
| `combat.json` | hit/crit/variance, technique gates, 3 stances, 3 special attacks, 3 special defenses, flee (per-class chance + the per-fight `maxFailures` ceiling), per-class Defend, the training-dummy id |
| `vigor.json` | 7 action costs, starvation, idle HP regen, and (2026-12-22, optional) `ration` — the King's ration: 50% off every cost up to estate tier 2 |
| `exploration.json` | the three-tier revisit weight table (six buckets since the plants' `herb`, 2026-11-05 — its pool is `zones.json` → `herbs`, schema v31), trip damage and (2026-12-19) `tripMaxInARow` — never three trips in a row, optional like `winter`, loose silver's denominations, and the passive block: its weights, XP and loot multipliers, the daily budget and (2026-10-12) the HP share the governor turns at |
| `progression.json` | `maxLevel`, XP curve with (2026-12-22) its optional `late` markup — +15% a level past 15, ×2 at most —, stat-growth levels, per-class starting stats + starter weapon, warehouse caps |
| `economy.json` | repair shave, salvage share (2026-09-27), per-fight wear budget — fractions since 2026-10-24 (schema v27), a fraction being a chance per fight (`WearMath`). The durability start left on 2026-10-05 (schema v18): a piece's durability is its item's `maxDurability`, a laddered weapon's its `durabilityByTier` — `GearConditionService.startingDurability(for:)` |
| `time.json` | `scale` + `gameTime` (scaled) + `realTime` (never scaled) |

- **Everything decodes as REQUIRED.** Optional-with-default is right for a
  record whose sub-field is genuinely absent and catastrophic for a constant — a
  missing `baseHitChance` silently becoming 0 is the drift the pipeline exists to
  stop. `vigor.drain.idle` is 0 and is stated anyway, because an absent key and a
  deliberate zero must not look alike. Five keys did get a default — the
  `silver` event weight (both weight tables), `passive.dailyBudgetMinutes`,
  `silverDenominations`, `realTime.restSweepInterval` — and the shipped bundle
  states all five, so no default is read in play. `passive.retreatBelowHpPercent`
  arrived optional on 2026-10-12 and was made required the same day. Do not add
  a sixth.
- **Per-class rows are ARRAYS carrying an explicit `class`**, not objects. A
  JSON object decodes to `[String: T]`, where an absent `mage` reads as "the
  mage has no flee chance" rather than as an error. `DomainContent.init` then
  refuses a bundle missing any class from any of the five per-class tables,
  because those accessors are non-throwing and would otherwise have to invent a
  number.
- **`time.json` splits `gameTime` from `realTime`, and the split is load-bearing.**
  `time.scale` divides everything in `gameTime` and nothing in `realTime`.
  `tavernDeletableAfter` is the sharpest case: Telegram refuses to delete a
  private-chat dice message younger than 24 h, so scaling it would not rebalance
  the tavern — every delete would fail and the rows would never clear. The trade
  TTLs and the 12:00 rollover are the same kind of constant.
- **The plot sweeper is DERIVED, not stored**: `max(minSeconds, plotInterval /
  divisor)`. The one property that matters is "never slower than what it
  sweeps", and deriving it makes that hold by construction. It is deliberately
  not a function of `scale` — it is a DB polling cadence, and scaling it would
  make database load a function of game balance.

## Item stat budget (Phase 6)

`budget(itemLevel, slot, rarity) = slotWeight · (base + perItemLevel · itemLevel) · rarityBudget`,
in `tuning/budget.json`. Every stat an item carries is that budget SPENT at the
exchange rates in the same file, so one number bounds a piece. The combat
denominators were derived from this curve, which is what makes adding items
forever safe: respect the budget and no stat's PERCENTAGE can drift.

- **The overspend rule carries an ABSOLUTE rounding slack**, not a percentage.
  Rounding a stat can only add half a point of it, so the error is a fixed
  number of points — a percentage tolerance would be far too tight on a level-1
  piece and far too loose on a level-40 one.
- **`itemLevel` is not `tier`.** Tier is a crafting-ladder position (1–9 since
  2026-10-04); item level is the budget input (1–40). The weapon ladder maps
  tiers to levels 1/5/10 … 40, each rung's item level equal to the player level
  it opens at (`spec-items.md` §9). Before that, five rungs sat at 1/10/20/30/40.
- **Rarity decouples budget from value** (×1.45 against ×16 at the top). Tying
  them makes selling a legendary the largest silver faucet in the game.
- **An enchant level budgets the armour piece at an item level** (2026-10-06,
  `spec-items.md` §11) — the armour's ladder, lifted by `EnchantLadderRules.scale`
  from the budget curve and gated by its PRICE alone (no player level; the
  owner's call, so `master.json` → `enchantSteps[].silver` is a balance number).
  Never flat points: the
  same +32 DEF is 267% of a level-1 chest and 14% of a level-40 one. And never a
  fixed percentage of the piece either, which it was from Phase 6: 4% of a
  level-1 piece is under one point of any stat, so most levels changed nothing.
- **Set bonuses are capped against their members' combined budget**, because a
  set bonus is a third power axis bought with slot freedom.
- **The reference-character check** in `--content-digest` rebuilds the design's
  published character from the budget. DEF and absorption land exactly; the
  residual HP gap is the two unspent accessory slots, printed rather than hidden.

## Bestiary and combat model (Phase 5)

`enemies.json` carries an `archetypes` table beside the roster: six rows of
design input (rounds-to-kill, HP loss per encounter, absorption / dodge / crit
targets, XP / loot multipliers, default spawn weight). The silver multiplier went
with monster coins in 8C, and since tier 2 (2026-10-02) the XP multiplier is 1.0 for
every archetype: XP follows the creature's number alone. Every enemy's stats are
GENERATED from its level and archetype at design time, never scaled to the player at
runtime — runtime scaling makes each gear upgrade evaporate as it is equipped.

**The one runtime multiplier reads the ESTATE (2026-10-03, `spec-bestiary.md` §11).** A
spawnable creature fights with HP and ATK × `1 + perTier·(tier − 1)` (`tuning/combat.json` →
`estateScaling`, 0.1; content schema v15). It does not reopen the trap, because a building the
player chooses to raise cancels no gear and no level. The rule's mechanics:
- the formula and its rounding live in `CombatMath.scaled(_:forEstateTier:spec:)`;
- the game reaches them only through `Enemy.scaled(forEstateTier:)`, which leaves the `0...0`
  dummy and dog alone;
- exactly two funnels call that: `ExplorationService.rollEncounter`, where an encounter is born,
  and `ExplorationState.combatEnemy(for:)`, where a fight in progress is read back.

The verification has four parts:
- `tuning.combat.estate_scaling_negative` refuses a negative step;
- the digest's `tuning` half replays the façade on a synthetic pair, so an edited creature row
  never moves it;
- `combat model` checks four anchors on the real roster;
- `simulate` prints «the forest by estate tier» and prices it into the pace, but never bands it.
  The bands keep measuring the authored contract.

- **`pickFor` returns nil past coverage.** The old `?? all.first` tail answered
  any uncovered km with the first enemy in the file, so everything past km 35 was
  a wild boar and the deepest zone was the easiest. `rollEncounter` already
  treated nil as "no encounter" — the call site had been written for the honest
  answer all along. A gap is now a validator finding.
- **The walk has no edge, so the roster must not have one (2026-10-20, schema v25).**
  Past the horizon — the deepest spawnable band, km 49 — a step found nothing for 93% of
  rolls: the gap walk stops at the level cap and the digest replayed km 1–40, so nothing
  saw it until a player walked to km 70 (`spec-bestiary.md` §12). Now `enemies.json` and
  `zones.json` carry an optional `beyondHorizon`: the marked rows (the rabid bear, the
  rabid pack, and the deepest forage band — the deep wood until 2026-10-23, the 41–49 band
  since) answer every km past the horizon as well as their own band,
  through `ForestHorizon.covers` (ROIContent), which `EnemyCatalog.pickFor` and
  `ZoneCatalog.zone(forDepth:)` both ask. The horizon is derived, never typed. Guards:
  `enemy.horizon_empty` / `zone.horizon_empty` / `zone.horizon_ambiguous` (warnings),
  `enemy.beyond_never_spawns` (error); the digest replays km 1–60.
- **A plot costs materials (2026-10-24, schema v26).** Every `plots.json` row carries a
  `buildCost` (one recipe) and the file a `build` rule: the player's Nth plot — their plots
  plus one, never the slot index — pays the recipe × `multiplierByPlotNumber[N − 1]`, the first
  less `firstPlotLeavesOut`. `PlotBuildCost.inputs` (ROIContent) is the only reading, for the
  card, `PlotService.claim`, the validator and `spec gates` / `spec economy`. Both fields
  decode as optional and the validator refuses them missing (`plot.build_cost_missing`,
  `plot.build_rule_missing`), so a forgotten recipe is an error, never a free plot; the
  schema bump is what keeps the bundle off an older binary. The digest's `records` replays
  `PlotCatalog.buildCost` over plot numbers −1…8 (`spec-progression.md` §7).
- **A plot the estate grants (2026-11-01, schema v30).** A `plots.json` row marked
  `"granted" : true` — the hazel — stands in slot index 0 of every estate, is never offered or
  built, and has no `buildCost` (`plot.build_cost_missing` exempts it). New errors:
  `plot.granted_more_than_one`, `plot.granted_has_build_cost`, `plot.granted_produces_nothing`,
  `plot.granted_without_a_slot` (tier 1 of `plotSlotsByTier` must hold it — the table counts its
  slot, 1…7) and `king.plot_type_granted`; `plot.build_multiplier_short` measures the slots less
  the granted. N is `PlotBuildCost.nextPlotNumber` (built plots only), `FoodBudget` adds the
  granted plot to every mix rather than choosing it, and `spec gates` prints its yield under the
  estate table. The digest's `records` names the flag (`spec-progression.md` §8).
- **A plot has levels (2026-11-11, schema v34).** A `plots.json` row's `tuning` block is gone: `levels` (level 1
  first) say what a FULL holds, stream by stream (`yield`), with an optional name slug (`plot.level.<slug>.name` /
  `.gender`); the file's required `fillIntervals` (5) is the fill at every level, and its `upgrade` rule
  (`silverByStep`, `recipesByStep`) prices a step — the hazel, never built, carries its own `upgradeRecipe` and
  `upgradeSilver`. `PlotLevels` (ROIContent) is the only reading: `row`, `nameSlug`, `stepCost`, `grown`,
  `leftover`. The validator refuses a level that yields nothing or holds 0, a stream that shrinks or disappears with
  a level, a main stream that changes, a level with more than two streams (a plot has two clocks since 2026-11-12, `plot.level_streams_over_two`), a malformed slug, a step recipe with a line listed twice or an item nothing yields, an empty step-silver table (2026-11-12, the audit), a non-positive fill, step or silver, a missing rule or
  recipe, a furnace input nothing yields, and a trader row for an input only a plot yields (the ore); it warns on a
  step table shorter than the ladder and a step cheaper than the one before. The mine's second stream is
  `mat.iron_ore`, smelted by the one `furnace` recipe. `spec plots` prints the ladder; the digest's `records`
  replays levels 0…8, the names, every step and the furnace (`spec-progression.md` §9).
- **A fight wears less (2026-10-24, schema v27).** `economy.gear.wearBudget` is a win ½, a flee 1, a
  death 2, decoded as `Double`. A fraction is a chance per FIGHT: `WearMath.points` (ROISim) lands the
  whole part always and the rest with its probability, and `GearConditionService.WearEvent.points
  (fights:)` is the game's only reader — the forest's three ends and the passive run's tally. The digest's
  `tuning` hashes each budget and replays the roll seeded through that accessor (`SplitMix64`), so a
  change to the roll moves it even when the numbers do not.
- **Shadow Veil's knife is its own number (2026-10-27, schema v28).** `combat.specialDefense.
  shadowVeilChipFraction` (required; a fraction under `tuning.combat.chip_fraction_range`) used to BE the
  archer's Defend chip, `defendChipFraction × defend.archerChipMultiplier`. When the owner set the three
  Defend to their numbers (parry 40%, knife 45% with dodge ×2, barrier 30% off + a 30% spark), the veil was
  held at 15%. `CombatService.chipDamage(…fraction:)` names it, and the digest's `tuning` combines it. A
  `defendChipFraction` edit now reaches the three Defend, and Iron Bulwark only through rounding: its 50% is
  sized against the parry's chip.
- **A re-level keeps each creature's share of the contract (2026-10-30, `spec-bestiary.md` §14).** №5–14 moved a
  level up as every stat × contract(L+1) ÷ contract(L), so DEF, crit and dodge land exactly on the new level's curves
  and HP and ATK keep their share. The §10.8 method (the 10-02 wardrobe) reproduces the old lines exactly but carries
  that wardrobe's L10 weapon rung, which the 10-04 ladder no longer has. `SimulatorTests`' roster fixture is now held
  to `enemies.json` by `testTheFixtureIsTheShippedRoster` — it stayed green on the old levels before.
- **A holiday's capital look starts at `artFrom` (2026-10-31, `events.json`, optional: absent = `preludeAt`).** The
  pictures, the palace's empty throne and the square's welcome follow `GameEvent.showsArt`; only the decrees go out
  from the prelude, each at its own time. `event.art_window` refuses one outside preludeAt ≤ artFrom < endsAt. The
  digest's `records` names it since the same night — until then it moved only the content hash
  ([[feedback-digest-names-constants]] again).
- **What the fortune teller buys, and the Master's smelt (2026-12-23, schema v36, live since 2026-12-24 15:02).** `fortune.json` → `buys` (`{itemId, silver}`; `fortune.buy_price`,
  `fortune.buy_arbitrage`) and `master.json` → `smelt` (a furnace recipe by id, `leavesOut`, the fee; four `master.smelt_*` rules — never below what the trader pays
  for the iron). Both required, both a `/reload` knob after the first release. `spec-teller-buys.md`, `spec-master-smelts.md`. `master.json` → `weaponRepairPerPoint`
  (required, > 0: `master.weapon_repair`) joined v36 the same night; the repair's arithmetic is `ROISim/RepairMath`.
- **A holiday may have no manor (2026-12-03, schema v35, `event-christmas-2026.md` + `-part2.md`).** An event's
  `entranceKm`, `creatureLevelOffset`, `creatures` and `rooms` decode as optional (absent = 0 / none;
  `EventDTO.hasManor` = an entrance km), so a v34 binary would stop on the Christmas event — the handshake names it.
  Three optional blocks carry the Christmas parts, each read by its own funnel: `cub` (`EventCubDTO`: the meat item,
  km 1–5, the find chance, the stage starts in the full window's days, the portions, the step line's chance —
  `CubMath` is the one schedule), `carols` (`EventCarolsDTO`: the start, the bowl, the daily caps, the bonus hours,
  the kutia, the light each side) and `deer` (`EventDeerDTO`: the start, the km floor and minimum top, the tracks,
  the bow's light, the antler and its price); the notice kind `farewell` is each reader's own finale. The validator
  refuses manor parts without an entrance, a cub's chance outside (0, 1), a km range outside the forest, stage starts
  not increasing inside the window, a portion below 1, a window under four days, a part starting outside its window,
  and carols or a bow that pay nothing; every block's keys are required in both locales only with the block
  (`EventKeys`). **`spec events --event <id>` prints one holiday**, so each spec quotes its own and a new holiday moves
  no older spec's block. The digest's `records` hashes the three blocks; its tuning half replays only holidays with a
  manor, so the Christmas event moved `records` alone. `event_cubs.event_id` is in `LiveReferenceQuery` (a live cub
  keeps its holiday); `event_light` / `event_deer` / `event_windows` / `event_carols` are history, like `event_blood`.
- **Combat curves come in two shapes and they are separate TYPES.**
  `MitigationCurveDTO` is `min(cap, DEF/(DEF+K))` where `cap` is a CEILING;
  `RatingCurveDTO` is `scale·R/(R+K)` where `scale` is a leading coefficient.
  Reading one as the other inflates derived values by ~80%.
- **The `--content-digest` run prints four live checks** beside the hashes: the
  façade lookups, the plot-sweeper equivalence, `combat model` (which replays the
  design's published anchors — five mitigation pairs, the warrior dodge line, the
  levelDiff clamps, four XP-curve costs), and the reference character rebuilt from
  the item budget. They are printed rather than hashed because a number that has
  drifted is worth seeing as a number.
- **Phase 8 gave the tables a second reader.** `swift run roi-content simulate`
  rolls the SAME `CombatMath` the bot calls over levels × archetypes × classes ×
  profiles × gear offsets. Run it after touching `tuning/combat.json`,
  `tuning/progression.json`, `tuning/budget.json` or the archetype table: the
  digest says WHAT moved, the simulator says whether the move was survivable.
  `--strict` exits 1 on a broken band.
- **A trader row may omit its buy side (2026-11-12, schema v34).** `trader.json` → a row without `buyPacketQty` /
  `buyPacketSilver` is one the trader only BUYS (the ingot, 120 🪙); both or neither (`trader.buy_packet_half`). The
  sell ≤ buy check reads only rows he sells, and `trader.recipe_arbitrage` closes the loop one recipe long: no
  forge/furnace/kitchen output he buys may pay more than its inputs cost through him. `spec economy` prices an
  item he does not sell by its recipe bought from him (the ingot 208).

## Adding content

It is a data edit. There is no Swift array to touch.

1. Append to the right `content/data/*.json`.
2. Add locale keys to **both** `Localizations/en.json` and `uk.json`.
3. `swift run roi-content validate --strict` → must exit 0.
4. `swift run RestOfIryna --content-digest` → confirm only the intended change.
5. If a balance table moved, `swift run -c release roi-content simulate --strict`.

**Write JSON in the Swift `JSONEncoder` style** the files already use — two-space
indent, `"key" : value` WITH the space before the colon, keys sorted, empty array
as `[]`. A tool that re-emits them python-style reformats every line and buries
the real change in a 900-line diff. (It cannot move the digest — that hashes
values, not bytes — but it does move the bundle's content hash.) The one exception
is a re-emit proven byte-for-byte: `json.dumps(obj, indent=2, sort_keys=True,
ensure_ascii=False, separators=(',', ' : ')) + "\n"` reproduces all 32 files
(2026-10-02, tier 2 was emitted this way; re-checked 2026-10-11, when `treasury.json` was emitted this way, and 2026-12-05, when
`treasury.json` → `stars` and the new `referrals.json` were). Swift's `JSONEncoder` on the Mac and a DTO
round-trip do not.

Locale keys are **derived** unless overridden: `item.<id>`, `<nameKey>.desc`,
and an enemy's key is its own id. A tiered weapon resolves `.t<tier>` instead,
so its base `.desc` is never used and must not exist.

### Adding a cooked dish (2026-09-18)

`recipes.json` carries three blocks, and a dish usually touches all of them:

- `recipes` — the recipe itself. **Its Vigor is not a choice:** a dish restores the trader
  buy-price of its inputs, and its HP is a quarter of that. Price the inputs
  (`project-food-is-priced-not-picked`).
- `starterRecipeIds` — cookable from day one, no DB row.
- `unlocks` — `{recipeId, npc, minEstateTier}` rungs an NPC teaches through its daily job,
  resolved by `RecipeUnlockDTO.next` (`project-npcs-teach-recipes`).

**The fortune teller's recipes** (2026-11-07, schema v32, `spec-tinctures.md`) sit in the same `recipes` block, category `tincture`,
each with a `silverFee`. The category is not `isCraftable`: `TinctureService.brew` is their funnel, not `CraftingService`. Their
outputs are `potion`s, whose `effects` gained `restore_vigor_percent`, `restore_hp_percent`, `sleep_ward` and `vigor_thrift` (a percent CHANCE since 2026-12-22, as a card's `vigorDrainMultiplier` is the average of one) (with
`seconds`); the validator keeps those four off every other item type. The digest names the fee, the kinds and the seconds.

Every rung also needs **its own line of copy** in both locales, keyed `<recipeId>.taught`,
because the innkeeper says something different about each dish. In uk a line may instead be a
`.m`/`.f` pair — the lessons say «ти», so a past tense about the player is gendered — which the
validator counts as present and the render site reaches by retrying through the gender overload.
The validator refuses a rung whose line is missing, which is why no generic line stands in for
one. The shared line under every lesson is `quest.recipe_learned`.

**A kitchen recipe must have a source, and the rule now checks the real one.** Reachability
counts a starter, an unlock rung, or a scroll that something in the bundle actually
produces — `obtainableItemIds` reads beast loot, zone forage, plot output, recipe outputs and
the four shop lists. It used to accept "an item with `teachesRecipe` exists", which is how five
scrolls that nothing granted kept five dishes looking reachable for months. If you ever
reintroduce a findable recipe, give the scroll a source in the same commit
(`feedback-a-checker-that-cannot-fail`).

## Verification discipline

Three layers, learned the hard way (both lessons cost a real bug):

- **Layer 0 — domain equivalence.** Rebuild the domain value from the DTO and
  compare field-complete fingerprints against the original. A round-trip stays
  byte-stable even when the mapper never captured a field, because both
  directions drop it consistently. Proven: deleting `teachesRecipe` from the
  mapper (which would have removed all five recipe scrolls from the game) left
  the round-trip green.
- **Layer 1 — canonical round-trip.** `domain → DTO → JSON → DTO → domain → DTO
  → JSON` byte-identical, with `.sortedKeys`.
- **Layer 3 — migration digest** (`--content-digest`). Record fingerprints in
  catalog order, a seeded `pickFor` replay, and an **accessor replay**
  (`nextStep`, `capForTier`, `durability`, `stats`, `leagueKey`, `tithe`) over
  in- and out-of-range inputs. The accessor half exists because fingerprinting
  data does not verify the code that reads it. It earns its keep: the Arena
  league bands are never fingerprinted as records, so moving a boundary from
  1150 to 1151 (a boundary of that day) is caught by the `leagueKey` replay **alone**.
- **Replay proof for a catalog that is code, not data.** When the shipped
  catalog is control flow (`ArenaCatalog.leagueKey` was a `switch`), the table
  cannot be read off it — it has to be hand-translated, and the translation
  proven before the flip: replay the shipped implementation against the new
  table across the whole input range and refuse to write on the first mismatch.
  Run it WIDER than the digest does; the digest replayed honor 0…2000 while
  `case ..<1000` also swallowed negatives, so the export check ran −500…3000.
  `PlotCatalog` and `QuestCatalog` are the same shape.

The digest has **four** halves: `records`, `tuning`, `spawns`, `quests`. Keeping
`tuning` separate is what let Phase 4 prove it moved the balance tables and
nothing else — the three catalog halves stayed at their Phase 3 values through
the whole migration.

All four have been negative-tested: reordering enemies moves `records` and
`spawns`; dropping `?? all.first` from `pickFor` moves only `spawns`; perturbing
`baseHitChance`, a bloodlust modifier, a `statGrowthLevels` member, a bare-tier
weight and the tavern delete window each moved `tuning` to a distinct value
while the catalog halves held. Phase 8D added three more: Shadow Veil ×2.1 and
the archer's Defend ×1.6 each moved `tuning` to a distinct value, and an elite
floor of 15 moved `records` alone. `spawns` covers foraging too since 8E — the
zone pools are picked by a weighted walk in declaration order, so a reordered
pool changes every draw while leaving each entry byte-identical. 8E's own three:
a forage weight of 2 → 3 moved `spawns` alone, while the plot-slot ladder (T7
6 → 5) and a farm capacity (6 → 7) each moved `records` alone. **2026-11-13:** a forage row may
carry a `quantity` range (the ore's 2–4; absent = `ForageEntryDTO.defaultQuantity`, 1–2), read by
`rollLoot`, `OpeningLedger` (each row at its mean) and the digest, which hashes every row's range
as read — the ore at 2–5 moved `spawns` alone, and the id replay draws as before. A herb row may
not carry one (`zone.herb_quantity_unread`). A beast's `loot.quantity` is a number or such a range since v38 (absent = 1; `identity.loot.quantity`). The enemy half of
the spawn replay is unchanged across the phase, which the printed distribution
shows directly — the same seven counts as before, with the forage rows appended.

**A hash cannot see a value the shipped configuration masks.** The sweeper's
`intervalDivisor` is invisible to the digest at `scale = 60`, because the 60 s
floor swallows every sane divisor — the hash is identical for 12 and for 6. It
is covered instead by the two-point equivalence check printed on every digest
run (`interval 3600s → 300s`, `60s → 60s`), which fails loudly. When a
derivation has a clamp, check the unclamped branch somewhere the hash is not
looking.

## Migration pattern (historical — Phase 3 is closed)

Kept because the same shape recurs whenever behaviour moves from code to data.

1. Extend `ContentDigest` to cover the catalog **while it is still Swift-backed**;
   capture the baseline.
2. Add DTO + mapping + loader + `GameContent`/`DomainContent` fields.
3. Add it to `ContentExporter`; run `--export-content`; commit the JSON verbatim.
   *(That tool was deleted at the end of Phase 3. Phase 4 skipped this step and
   hand-wrote the six tuning files instead — safe ONLY because step 1 had
   already put every one of the ~80 constants under the digest, so a
   transcription typo could not survive step 5. Without that coverage, rebuild
   the exporter from git.)*
4. Flip the catalog to a façade, delete the Swift array.
5. Re-run the digest — must be identical.
6. **Remove it from `ContentExporter`** — re-exporting a façade writes back what
   was just loaded, and a self-check over that circle proves nothing.

Normalize nothing during a migration. Sentinels (`0...0` depth ranges) and
declaration order are preserved so any behavioural difference is provably a
pipeline bug rather than a design change.

## Gotchas

- `Dictionary(uniqueKeysWithValues:)` **traps** on a duplicate id. Snapshots use
  `uniquingKeysWith:`; duplicates are a validator error.
- `ClosedRange` traps when `min > max`. Ranges are validated as a `{min,max}`
  pair and only built after passing.
- Swift does **not** apply property defaults for missing keys in a synthesized
  `Decodable` — every DTO writes `init(from:)` by hand. Locked by a test.
- **Records tolerate a missing key; tuning scalars must not.** A ladder step's
  absent `inputs` sensibly means "no cost", so it decodes with
  `decodeIfPresent`. A constant has no such reading: `market.json`,
  `guild.json` and `arena.json` decode every field with `decode`, so a missing
  `memberCap` fails the boot instead of silently becoming 20. Locked by
  `CapitalCatalogTests`.
- **A round-trip is blind to a transposed pair.** `maxOfficers` written into
  `memberCap` encodes and decodes flawlessly. The scalar files' layer 0 is
  therefore encode → decode → compare each field against the live Swift
  constant, not a round-trip.
- `all.first { … }` returns the **first** match, so a dictionary replacing it
  needs `uniquingKeysWith: { first, _ in first }`. The `{ _, last in last }`
  reflex changes which row a duplicate id resolves to.
- Files that are scalars-only cannot use an empty-array sentinel for "absent",
  because a zero has to stay a validation ERROR. `ContentBundle` holds the five
  capital files as **optionals**; `DomainContent` throws `incompleteBundle` on a
  nil rather than booting a game whose guild cap is silently zero.
- **A `private static let` inside the catalog is the sharpest edge in a flip.**
  `FortuneCatalog.lookup` read `all` at type-init; harmless while `all` was also
  a `static let`, a guaranteed trap the moment `all` reads the snapshot. Grep
  inside the catalog, not just at its call sites.
- **Absence can be a value.** A plot with no `tuning` is how the estate
  controller knows to open a training fight instead of a harvest, so nil-ness is
  compared explicitly rather than flattened to an empty struct.
- **A no-op default is per-field.** `FortuneEffect` omits 0 for bonuses but
  **1.0** for multipliers; one "skip falsy" rule would decode a card that zeroes
  the stat it scales.
- **Never iterate a catalog's Dictionary for a digest or an export.** `pools`
  and `t1Tunings` hash in an arbitrary per-process order; walk `allCases`.
- `TimeInterval` fields are `Double` on the wire. `45` and `45.0` decode to the
  same value and the digest interpolates them as `"45.0"`, so JSON formatting
  cannot move the digest. Locked by a test.
- `nextStep` on the bag and estate ladders indexes `progression[toTier − 2]`, so
  the validator demands contiguous tiers and the snapshot sorts on load.
- 21 `en.json` keys have no plain `uk.json` form; uk supplies `.m`/`.f` instead.
  `LocaleIndex.has` accepts either, or the validator emits 21 false errors.
- The Lingo emoji bug is encoded as a rule: any scalar wider than one UTF-16 unit
  before the LAST `%{…}` breaks interpolation. Currently 0 occurrences.
- `manifest.json` carries no `generatedAt` — a timestamp would dirty every
  re-export and destroy byte-for-byte comparison. `contentHash` is the identity.
