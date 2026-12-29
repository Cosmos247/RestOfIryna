//
//  ContentSchema.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Version handshake between the compiled binary and the on-disk content
//  bundle. `manifest.json` carries a `schemaVersion`; the loader refuses to
//  boot when it disagrees with `ContentSchema.current`. This is what catches
//  "deployed a new binary, forgot to pull content" (and the reverse).
//
//  Bump `current` whenever a DTO gains a required field or changes meaning.
//  Adding an optional field with a default is backwards-compatible and does
//  NOT need a bump.
//

import Foundation

public enum ContentSchema {
    /// Schema version this binary understands.
    /// v2 (Phase 4b): `manifest.timeScale` and `plots.testMode` are gone,
    /// replaced by `tuning/time.json` → `scale`. A binary reading a v1 bundle
    /// would find no scale at all and run every gate at release pacing, so the
    /// handshake has to refuse rather than default.
    /// v3 (Phase 5A): `enemies.json` gains a required `archetypes` table, and
    /// every enemy a required `level` and `archetype`. A v2 bundle has neither,
    /// and defaulting them would misprice every encounter silently.
    /// v4 (Phase 5B): `progression.statGrowth` changes shape entirely — flat
    /// per-level bonuses on named levels become proportional rates — and gains
    /// `vigorPool`. A v3 bundle's `statGrowth` would decode as garbage, so the
    /// handshake has to refuse rather than reinterpret.
    /// v5 (Phase 5C): `combat.json` gains `curves` and `levelDiff`, and
    /// `hitChance` changes meaning (base 70 → 85, floor 10 → 40) because damage
    /// is absorbed rather than subtracted. A v4 bundle would decode into the
    /// new formula and produce silently wrong fights.
    /// v6 (Phase 5D): `exploration.json` gains a required `passive` block and
    /// `combat.json` the rebuilt technique effects.
    /// v7 (Phase 6): gear stats gain `hp`, items gain `itemLevel` / `rarity` /
    /// `setId`, and `master.enchantPerLevelPoints` becomes a budget FRACTION.
    /// A v6 bundle's flat point table would decode as nothing at all.
    /// v8 (Phase 8C): every Super stance's five stat lifts become MULTIPLIERS of
    /// the character's own stat — `attackBonus` and friends are gone. A v6/v7
    /// bundle's `+15 critBonus` would decode into a field that no longer exists,
    /// and silently leaving the multiplier at 1.0 would delete the technique.
    /// Monster silver went with it: `enemies.silverReward` and
    /// `archetypes.silverMultiplier` are no longer read.
    /// v9 (Phase 8D): the last two flat rating bonuses become multipliers —
    /// `specialDefense.shadowVeilDodgeBonus` → `shadowVeilDodgeMultiplier`,
    /// `defend.archerDodgeBonus` → `archerDodgeMultiplier` — and every
    /// archetype row gains a required `minLevel`. A v8 bundle carries `+50`
    /// where a multiplier is now read: decoded as one it would be a ×50 dodge,
    /// so the handshake has to refuse rather than reinterpret.
    /// v10 (Phase 8E): `progression.vigorPool.fullRegenHours` is gone with the
    /// mechanic it drove — Vigor no longer regenerates at all. A v9 bundle
    /// still carries the field, and silently ignoring it would leave the
    /// operator believing a trickle they can no longer get.
    /// v11 (2026-09-10): `exploration.passive` gains a required `weights`
    /// block. A v10 bundle has none, and passive steps read the
    /// `priorVisits == 1` row instead — which in a v11 bundle is the walk-home
    /// tier, now DENSER in encounters than fresh ground. Defaulting to it would
    /// silently hand the unattended mode a higher fight rate than active play,
    /// so the handshake has to refuse rather than fall back.
    /// v12 (2026-09-15): `combat.flee` stops being a bare per-class array and
    /// becomes a section — `byClass` plus a required `maxFailures`, the pity
    /// ceiling that guarantees the attempt after N failures. A v11 bundle
    /// carries an ARRAY where an object is now read, so the decode fails
    /// outright; the handshake is what turns that into a sentence about the
    /// bundle instead of a `typeMismatch` about a coding key.
    /// v13 (2026-09-21): the bundle gains a required `king.json` — the King's
    /// decree chain. A v12 directory does not have the file at all, and the
    /// loader would fail with a bare `missingFile("king.json")`; the handshake
    /// turns that into the sentence that actually names the cause, which is a
    /// binary and a content directory from different commits.
    /// v14 (2026-09-27): the bundle gains a required `training_ground.json` —
    /// the Training Ground left the plot list to become a building of the
    /// house, raised for silver and materials, one technique per level. A v13
    /// directory has no such file and still lists `training_ground` as a plot
    /// type the new binary no longer knows.
    /// v15 (2026-10-03): `combat.json` gains a required `estateScaling` — the
    /// forest's creatures grow with the player's estate tier
    /// (`spec-bestiary.md` §11). A v14 bundle has no such key, and defaulting
    /// it to "off" would run every fight unscaled without a word, so the
    /// handshake has to refuse rather than fall back.
    /// v16 (2026-10-03): `arena.json` gains a required `duel` section — the
    /// arena's own block, riposte, chip and technique numbers, for the duel
    /// played as a cycle with the class special attack as its third choice.
    /// A v15 bundle has no such key, and the forest's Defend numbers are not a
    /// fallback for it: they are a different move.
    /// v17 (2026-10-04): the weapon ladder follows the PLAYER level — nine
    /// rungs, each with a `requiredPlayerLevel`, in place of five opened by the
    /// estate — and `master.json` gains a required `weaponLessonSilver`, the
    /// fee for the Master's lesson that sells the first rung
    /// (`spec-items.md` §9). A v16 ladder has no gates and would open every
    /// rung at level 1, so the handshake refuses rather than falls back.
    /// v18 (2026-10-05): durability moves onto the item. `items.json` gains a
    /// `maxDurability` on every piece a fight wears outside a weapon ladder,
    /// and `economy.gear.maxDurabilityStart` — one number for all armour — is
    /// gone. A v17 binary decodes that key as required and would die on a
    /// bare `keyNotFound`; a v18 binary reading a v17 bundle would find armour
    /// with no durability at all, which is broken from its first fight. The
    /// handshake names the cause in both directions.
    /// v19 (2026-10-06): the Master's enchant becomes the armour's ladder
    /// (`spec-items.md` §11). `master.enchantBudgetFractionPerLevel` — 4% of
    /// the piece's own stats a level — is gone; `enchantGrowthShare` replaces
    /// it, and every `enchantSteps` row gains a required `itemLevel`. A v18
    /// bundle has neither, and a ladder whose levels budget the piece nowhere
    /// would lift nothing, so the handshake refuses rather than falls back.
    /// v20 (2026-10-09): `fortune.cooldownSeconds` — a flat 24 h between two
    /// tarot draws — is gone. The next card waits for the later of the drawn
    /// card's window (`buffDurationSeconds`) and the next 12:00 rollover, so a
    /// card is drawn at most once a game day. A v19 binary decodes the key as
    /// required and would die on a bare `keyNotFound`; a v20 binary reading a
    /// v19 bundle would ignore a number the operator believes still governs
    /// the fortune teller, so the handshake names the cause in both directions.
    /// v21 (2026-10-10): `fortune.json` gains a required `dispelPrice` and
    /// `secondDrawPrice` — «🕯 Відчарувати» ends the free card early, and only
    /// then may one second card be drawn (`FortuneStage`). A v20 binary would
    /// ignore two prices the operator believes are charged; a v21 binary
    /// reading a v20 bundle would die on a bare `keyNotFound`.
    /// v22 (2026-10-11): the bundle gains a required `treasury.json` — what the
    /// palace's Treasury sells for zlatnyks, the first entry being the class
    /// change. A v21 directory has no such file, and the loader would fail with
    /// a bare `missingFile("treasury.json")`; the handshake names the cause.
    /// v23 (2026-10-12): the passive expedition walks there and back
    /// (`PassiveRoute`), and `gameTime.passiveExpedition.unitsPerStep` goes
    /// 5 → 3 as the stride of a route that comes home. A v22 binary would read
    /// it as a step of its old outward-only walk and march the 90-minute run
    /// 29 km deep before landing home — and a `/reload` of this bundle on that
    /// binary is exactly how it would get it. The bundle still decodes there,
    /// so only the handshake can refuse it. `exploration.passive` gains a
    /// required `retreatBelowHpPercent` with it — the share of HP below which
    /// the governor turns for home.
    /// v24 (2026-10-13): the mage's barrier strikes back — `combat.defend`
    /// gains a required `mageChipMultiplier` (15% of a clean hit at 0.5). A
    /// v23 binary would ignore it and keep a barrier that strikes nothing while
    /// the operator believes it chips; a v24 binary reading a v23 bundle would
    /// die on a bare `keyNotFound`. The handshake names the cause either way.
    /// v25 (2026-10-20): the forest goes on past its horizon at km 49
    /// (`ForestHorizon`). `enemies.json` and `zones.json` gain an optional
    /// `beyondHorizon` — the rabid bear, the rabid pack and the deep wood answer
    /// for every km past it. The field is optional, so a v24 binary would decode
    /// this bundle without a word and keep the silent forest the operator
    /// believes is fixed — only the handshake refuses it. A v24 bundle on a v25
    /// binary is refused the same way; were it read, nobody in it is marked.
    /// v26 (2026-10-24): a plot costs materials. Every `plots.json` row gains a
    /// `buildCost` and the file a `build` rule — the player's Nth plot pays N
    /// recipes, the first without clay and iron (`PlotBuildCost`). Both decode
    /// as optional, so a v25 binary would read this bundle without a word and
    /// keep handing out free plots the operator believes are paid for; only the
    /// handshake refuses it. A v25 bundle on a v26 binary is refused the same
    /// way, where the validator would only have said "no build cost".
    /// v27 (2026-10-24): a fight wears less — `economy.gear.wearBudget` is a
    /// win ½, a flee 1, a death 2 (was 1 / 2 / 3), and its three numbers are
    /// fractions now, a fraction being a chance per fight (`WearMath`). A v26
    /// binary decodes them as whole numbers and dies on the 0.5 with a bare
    /// type mismatch; the handshake names the cause instead. A v26 bundle on a
    /// v27 binary would decode — its whole numbers are valid fractions — and
    /// keep the old wear the operator believes is softened; the handshake
    /// refuses that too.
    /// v28 (2026-10-27): the three classes' Defend are set by the owner's
    /// numbers, and `combat.specialDefense` gains a required
    /// `shadowVeilChipFraction` — Shadow Veil's knife, which used to be the
    /// archer's Defend chip and is held at 15% while that chip goes to 45%. A
    /// v27 binary would read this bundle without a word and swing the veil at
    /// 45% the operator believes is held; a v27 bundle on a v28 binary would die
    /// on a bare `keyNotFound`. The handshake names the cause either way.
    /// v29 (2026-10-29): the bundle gains a required `events.json` — the
    /// holidays, the first being Велесова ніч (`content/spec/event-veles-night.md`).
    /// A v28 directory has no such file, and the loader would fail with a bare
    /// `missingFile("events.json")`; a v28 binary would never read the file and
    /// run no holiday the operator believes is scheduled. The handshake names
    /// the cause either way.
    /// v30 (2026-11-01): the plot every estate starts with — `plots.json` gains
    /// the `hazel` row marked `"granted" : true` (no `buildCost`), and
    /// `estate_upgrades.json` → `plotSlotsByTier` counts its slot (1…7). The
    /// field decodes as optional, so a v29 binary would take the hazel for a
    /// buildable plot with no price and its validator would refuse the bundle
    /// with a bare `plot.build_cost_missing`; the handshake names the cause. A
    /// v29 bundle on a v30 binary would install an estate with no hazel and a
    /// slot table that hands slot 1 out to be built on — refused the same way.
    /// v31 (2026-11-05): a plant in the grass — the step gains a sixth event,
    /// `herb`, weighted in every `weightTiers` row and in `passive.weights`,
    /// and `zones.json` gains the pool it rolls from (`herbs`). Both decode as
    /// optional, so a v30 binary would drop both keys, and its validator would
    /// refuse every row with a bare `weights_dont_sum` (97 without the herb's
    /// 3); the handshake names the cause instead. A v30 bundle on a v31 binary
    /// is refused the same way; were it read, no plant would ever be found.
    /// v32 (2026-11-07): the fortune teller's tinctures — items gain new
    /// effect kinds (`restore_vigor_percent`, `restore_hp_percent`,
    /// `sleep_ward`, `vigor_thrift` with its `seconds`, so four) and
    /// `recipes.json` a `tincture` category with a `silverFee`. A v31 binary
    /// would stop on the first unknown kind with a
    /// coding path; a v31 bundle on a v32 binary would install a teller with
    /// nothing to brew. The handshake names the cause either way.
    /// v33 (2026-11-08): the wagon — a required `stable.json` (the capacity, the
    /// crossing's minutes with the wagon and the rental lengths). A v32 binary would never read it and offer no
    /// stable; a v32 bundle on a v33 binary would stop on a bare
    /// `missingFile("stable.json")`. The handshake names the cause either way.
    /// The Rysak (2026-11-09) joined `stable.json` under the same number: no
    /// binary that reads v33 had been deployed yet.
    /// v34 (2026-11-11): plot levels (`spec-progression.md` §9). `plots.json`
    /// trades every type's `tuning` block (a whole rate an hour) for `levels` —
    /// what a full holds, stream by stream — and gains a required
    /// `fillIntervals` and the `upgrade` rule; `items.json` gains the mine's ore
    /// and `recipes.json` the furnace's `furnace` category. A v33 binary would
    /// decode a v34 plot as producing nothing at all, and a v33 bundle on a v34
    /// binary would stop on the missing `fillIntervals`; the handshake names the
    /// cause either way.
    /// The iron package (2026-11-14, `king.md` §6) joined v34 under the same
    /// number, as the Rysak joined v33: three decree conditions (`smelt_iron`,
    /// `plot_level`, `brew_tincture`) and the fortune teller's quest pool. No
    /// binary that reads v34 had been deployed yet — the Pi still ran v33.
    /// So did the arena's whole parry (2026-11-15): `arena.json` → `duel` drops
    /// `blockFraction`, and `riposteFraction` is a whole blow.
    /// v35 (2026-12-03): a holiday without a manor (`event-christmas-2026.md`).
    /// An event's `entranceKm`, `creatureLevelOffset`, `creatures` and `rooms`
    /// may be absent, and an optional `cub` block carries the wolf cub. A v34
    /// binary would stop on the Christmas event's missing `entranceKm`; the
    /// handshake names the cause instead.
    /// Zlatnyks for Telegram Stars (2026-12-04, `spec-stars.md`) joined v35
    /// under the same number: `treasury.json` gains an optional `stars` block,
    /// and no binary that reads v35 had been deployed yet — the Pi still ran
    /// v34.
    /// So did the invite-a-friend programme (2026-12-05, `spec-referrals.md`):
    /// a required `referrals.json`. Read by no deployed binary either.
    /// v36 (2026-12-23): the fortune teller buys (`spec-teller-buys.md`).
    /// `fortune.json` gains a required `buys`; a v35 binary would read the file
    /// and never offer the sale, a v35 bundle on a v36 binary would stop on the
    /// missing key. The Master's smelt (`master.json` → `smelt`, required,
    /// `spec-master-smelts.md`) joined it the same evening, and the weapon's
    /// repair rate (`master.json` → `weaponRepairPerPoint`, required) and his smelting
    /// lesson's fee (`smelt.lessonSilver`, required) the same night, before any binary that reads v36 was deployed.
    /// v37 (2026-12-24): the hunter's fire roasts a LIST (`spec-winter-forest.md` §2.19) —
    /// `tuning/exploration.json` → `winter.campfire.roasts` in place of one `input` and
    /// `output`. Neither side can read the other's fire.
    /// v38 (2026-12-25): the XP of outgrown beasts and their leaner drops
    /// (`spec-bestiary.md` §17). `tuning/progression.json` → `xpLevelDiff.freeLevels`
    /// is required, and a beast's `loot.quantity` may be a range — a v37 binary
    /// would stop on the moose's `{ "min" : 1, "max" : 2 }`.
    /// v39 (2026-12-27): the guild's house (`spec-guild-house.md`). `guild.json` holds
    /// `levels`, the tag, the pot and the week's `tasks` in place of `memberCap`,
    /// `maxOfficers` and `vaultUnitCap`. Neither side can read the other's file.
    /// The tarot's odds by level (the same day: a card's `minLevel` and `fade` in
    /// `fortune.json`, both optional) joined v39 — a v38 binary would read the file
    /// and deal every card alike, and no binary that reads v39 had been deployed.
    /// So did the beasts past their own ground (2026-12-29, `spec-bestiary.md` §18):
    /// `tuning/exploration.json` → `roaming`, required.
    public static let current: Int = 39
}
