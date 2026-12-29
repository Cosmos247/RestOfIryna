# ROI — Implementation Progress Tracker

**Legend:** `[ ]` not started | `[~]` in progress | `[x]` done | `[-]` skipped/deferred

---

## Phase 0: Foundation (Infrastructure & Scaffolding)

### 0.1 Core Infrastructure
- [x] Swift 6.2 project setup with SPM
- [x] Hummingbird HTTP server (health endpoint)
- [x] PostgreSQL + Fluent ORM integration
- [x] Telegram Bot (long polling via swift-telegram-sdk)
- [x] HummingbirdTGClient (AsyncHTTPClient-based)
- [x] Environment config (.env + SwiftDotenv)
- [x] Logging system

### 0.2 Bot Framework
- [x] Router-Controller state machine
- [x] RouterStore actor (thread-safe dispatch)
- [x] TGDispatcher (auth + global cmds + routing)
- [x] Context object (bot, db, lingo, session, args)
- [x] Command system (Commands enum, Command class)
- [x] ContentType matching (text, callback, media, etc.)
- [x] Arguments parser (Scanner-based)
- [x] Session caching (actor, 5min TTL, auto-cleanup)

### 0.3 Basic Controllers
- [x] RegistrationController — language selection
- [x] MainController — greeting, settings nav
- [x] SettingsController — language change
- [x] GlobalCommandsController — /help, /settings, /buttons

### 0.4 Localization
- [x] English (en.json)
- [x] Ukrainian (uk.json)
- [x] Lingo integration + SupportedLocale enum
- [x] Multi-locale button registration pattern

### 0.5 Project Tooling
- [x] .memory/ session-persistent knowledge base
- [x] CLAUDE.md AI assistant reference
- [x] TODO.md progress tracker
- [x] Prompt.md session primer

---

## Phase 1: Character System & Registration Rework

### 1.1 User Model Expansion
- [x] Add character stats fields (hp, max_hp, attack, defense, crit, dodge, accuracy)
- [x] Add level + XP fields
- [x] Add class field (warrior/archer/mage enum)
- [x] Add vigor fields (current_vigor, max_vigor)
- [x] Add gold currency field (the premium currency was named «златник» on 2026-10-10 — see Phase 10.1)
- [x] Create migration for new User fields (AddCharacterFields, AddProfileStyle, AddGameStats)
- [x] Update User model with applyStartingStats(for:) method

### 1.2 Registration Rework
- [x] Add class selection step after language (warrior/archer/mage with descriptions)
- [x] Set starting stats based on class choice
- [x] Add nickname input step (2-20 chars)
- [x] Add estate name input step (2-30 chars)
- [x] Create tutorial/onboarding message sequence — lore-driven 6-step registration (Artanian welcome → name → class → King's Oath → wolf encounter → estate naming)
- [x] Add localization keys for class names, descriptions, registration flow

### 1.3 Main Menu Rework
- [x] Add Profile button to main menu keyboard
- [x] Character profile view with 3 switchable display styles (inline buttons + message editing)
- [-] Show character status in main menu (HP, Vigor, Level, Gold) — deferred by user; stats shown in Profile view
- [x] Add navigation buttons: Explore, Estate, Capital (stub controllers for future phases)

---

## Phase 2: Vigor & Inventory Systems

### 2.1 Inventory Model
- [x] Design Item model (id, name, type, tier, stackable, effects) — code-based catalog in `Swift/Models/Item.swift`
- [x] Design Inventory model (user_id, item_id, quantity) — Fluent model in `Swift/Models/InventoryEntry.swift`
- [x] Create item type enum (food, material, gear, potion, recipe, artifact)
- [x] Create migrations for Inventory table (item catalog lives in code, not DB)
- [x] Implement inventory add/remove/has/totalQuantity/list helpers

### 2.2 Vigor System
- [~] Implement vigor drain on actions (configurable rates) — `VigorService.drain(_:action:)` ready; callers wired when Exploration/Combat ship (Phase 3/4)
- [~] Implement starvation penalties (stat reduction, HP drain, slow travel) — `effectiveAttack`/`effectiveDefense` apply −25% when starving; `applyStarvationHPLoss` ready; travel slowdown is Phase 3
- [x] Implement food consumption (restore vigor from inventory) — inline Use buttons in InventoryController + `VigorService.consume`
- [x] Add vigor display to status messages — profile shows 😵 Starving suffix when vigor is 0; effective ATK/DEF reflect penalty
- [x] Add localization keys for vigor states and food use

### 2.3 Equipment System
- [x] Design Equipment slots (helmet, chest, legs, boots, main-hand, off-hand, accessory x2) — `EquipmentSlot` enum + `GearStats` struct + slot/gearStats attached to all 4 starter gear items
- [x] Add equipped gear fields to User or separate EquippedGear model — `equipped_slot` column on `inventory` + 5 cached `gear_*_bonus` fields on `users`; migrations `AddEquipSlotToInventory` and `AddGearBonuses`; `recomputeGearBonuses` stub on User (real impl in 2.3.3)
- [x] Implement equip/unequip logic with stat recalculation — `EquipmentService` (pure-ish: touches DB for atomic slot swap + user save); `User.effective*` now read `base + gearBonus − vigor penalty`; registration auto-equips starter weapon
- [x] Create EquipmentController or integrate into ProfileController — integrated into `InventoryController` (gear-category rows toggle between 🛡 Equip and ❌ Unequip; each gear item carries a persistent per-item icon via `Item.icon`) + profile gets a "Main hand" line

---

## Phase 3: Exploration System

### 3.0 Inventory slot limit *(landed)*
- [x] Fixed 50-slot cap on `InventoryEntry` (equipped gear doesn't count; Workshop will raise it later)
- [x] `slotsUsed` / `canAccept` helpers; `add` throws `InventoryError.inventoryFull`
- [x] `WarehouseService.deposit/withdraw` return typed enum results (success / nothingToTransfer / inventoryFull on withdraw)
- [x] `EstateController.handleWarehouseTransfer` shows precise toast per failure mode (e.g. "backpack is full")
- [x] `/grant` dev cmd catches `.inventoryFull` and reports
- [x] Inventory root header shows `X/50 slots` indicator
- [x] 2 new locale keys per locale: `inventory.full`, `inventory.slots_label`

### 3.1 Active exploration MVP *(landed)*
- [x] ExplorationState model + migration (user_id unique, stepsDeep)
- [x] Enemy bestiary (code-based EnemyCatalog, 5 animals across 4 tiers — wild family: boar/moose/buffalo drops meat+hide; rabid family: lynx/wolf drops hide only)
- [x] ExplorationService.rollStep — weighted events (nothing 40 / loot 30 / encounter 25 / trip 5), depth-aware loot, autobattle stub for encounters, vigor/starvation integration
- [x] ExplorationController rewritten: step / bag (scoped to consumables) / return / death
- [x] Reply keyboard [🚶 Step] [🎒 Bag] [🔙 Return] while expedition is active
- [x] Death flow: wipe non-equipped inventory, respawn at HP=1, vigor preserved, end ExplorationState
- [x] Return flow: end ExplorationState, back to main with farewell message
- [x] Main/Inventory/Estate onExplore wired to `showExploration` (resume or begin)
- [x] ~20 new locale keys per locale (EN + UK) — expedition UI, outcome narratives, enemy names

### 3.2 Return path with per-room visit decay *(landed, reworked)*
- [x] `visited_rooms` JSON dict on `ExplorationState` (km → visit count) via migration `AddExplorationReturnState`
- [x] `ExplorationService.rollStep` takes `priorVisits: Int` and picks a three-tier weight table: fresh (20/40/30/10) → reduced (50/20/20/10) → bare (100/0/0/0 — only .nothing / .starvationOnly can fire)
- [x] Passive HP regen at estate (5%·maxHp per minute) via `HealingService.tick` fired on every interaction from `RouterStore.process`; `User.lastHpTickAt` pins the clock during expeditions and at full HP to prevent banked regen
- [x] Expedition reply keyboard: `[🚶 Step fwd] [🔙 Step back]` / `[🎒 Bag]` (no direction state)
- [x] Step Back decrements `stepsDeep`; at km 0 or 1 ends expedition with clean arrival (no event)
- [x] Each step records the entered room's visit; repeated entries escalate the decay tier
- [x] Three `.nothing` narrative variants (fresh / thinned / bare) keyed on prior visit count
- [x] `/start` + stray Cancel button = force-end (no walk-back) — dev escape hatch
- [ ] Event-snapshot per room (future: remember *what* happened in each room for richer return narration)

### 3.3 Passive timed expeditions *(MVP landed in test mode)*
Design note: the 5-min room transition is **passive-mode-only**. Active reconnaissance (3.1/3.2) is fully tap-driven — no timer, no gating.
- [x] `AddPassiveExpeditionFields` migration adds `mode` / `ends_at` / `report_json` to `exploration_state`
- [x] `ExplorationMode` enum + helpers on `ExplorationState` (isPassive / hasReadyReport / secondsRemaining)
- [x] `PassiveExpeditionService` — duration enum (30/60/90 units), `testMode` flag (seconds vs minutes), `start` + detached `Task.sleep` scheduler, `simulate` reusing `ExplorationService.rollStep` with priorVisits=0, `PassiveReport` JSON blob, full report rendering, startup `rescheduleInflight`
- [x] `ExplorationController` mode picker [🏃 Розвідка / 🏕 Експедиція] as first screen when no state; duration picker edits message in place; countdown status for inflight; report delivery on re-open
- [x] Background push — the detached task sends the report message directly to the player's chat when the timer fires
- [x] Startup rescheduler in `configure.swift` picks up in-flight passive expeditions across bot restarts
- [x] ~~Flip `testMode` to `false`~~ — **retired, not flipped.** Phase 4b deleted all three
      `testMode` flags and folded them into one `time.scale`, which has been **1.0 since
      2026-09-09**: the 30/60/90 authored minutes are now real minutes.
- [x] **Per-user daily expedition budget** *(2026-09-09)* — shipped as
      `passive.dailyBudgetMinutes` = **180** (3 h, not the drafted 2 h), counted in authored
      minutes so the number of runs cannot change with `time.scale`, and rolling at **12:00
      Kyiv** via `GameDay` rather than server midnight — every daily system keys off that one
      helper. The picker offers only what the day can still pay for AND the handler re-checks;
      the charge lands after `beginPassive` succeeds.
- [ ] Early-cancel button for in-flight passive

### 3.4 Mode exclusivity *(landed)*
- [x] Data-layer exclusivity inherited from `exploration_state` unique(user_id) — one row per player regardless of mode
- [x] `showExploration` branches (passive in-flight → countdown; passive with report → deliver; active → resume; none → mode picker) — UI can't offer mode picker while a state exists
- [x] Main menu reply keyboard swaps `🗺 Explore` → `🕒 On expedition` via `User.transientInExpedition` (refreshed by `RouterStore.process` every dispatch). Tapping the busy label still leads to `showExploration` which shows the countdown/report.
- [x] Busy label registered in Main / Estate / Inventory routers so pass-through works from any screen
- [x] Idempotency guards on `explore:mode:active` / `explore:mode:passive` / `explore:dur:*` — stale picker taps redirect to `showExploration` instead of silently overwriting an existing expedition
- [x] Estate + Capital entry guarded — "governor is away" notice, no routerName transition. Both controllers now own their routerName transition so blocking is clean.
- [x] Explicit flag resets in end-paths (home-reached / force-end / death / passive report delivery) so the reply keyboard rebuilds with the normal label in that same response

### 3.5 Content expansion (post-MVP)
- [ ] Expanded event pool ("hidden cache / shrine", "dungeon entrance every 7th room", rare events)
- [ ] More enemy tiers (T2-T4 + Boss) and biome variety
- [ ] Flavor text pools per outcome

---

## Phase 4: Combat System

### 4.1 Interactive PvE combat MVP *(landed)*

Turn-based "Standoff" duel triggered when active-mode `rollStep` rolls an encounter. Passive expeditions keep using `ExplorationService.resolveAutobattle`. Class identity comes from existing stat differences + class-flavoured button labels (mechanics are identical; class-specific techniques are deferred to 4.2).

- [x] Migration `AddCombatFields` — nullable `combat_enemy_id: String` + `combat_enemy_hp: Int` on `exploration_state`. Embedded: combat lives inside the active expedition row; both columns null = not in combat.
- [x] `ExplorationState` Fluent fields + helpers (`isInCombat`, `beginCombat(enemyId:hp:)`, `endCombat()`).
- [x] `CombatService.applyAttack(...)` returning `AttackOutcome (miss / hit / crit)`. `hitChance = clamp(70 + acc − dodge, 10, 95)%`; on hit `critChance = crit %`, ×1.5 crit multiplier; damage `max(1, (atk − def) * variance[0.9..1.1] * critMult)`. `chipDamage` for Defend's 30%-of-base parry-counter (always lands, no crit). `resolveAutobattle` refactored onto the same primitives so passive autobattle gains crit / dodge / accuracy semantics for free.
- [x] `StepOutcome.encounterStarted(Enemy)` + `rollStep(mode:)`. Active `rollStep` returns it; `ExplorationController.handOffToCombat` stamps the combat fields, flips `routerName = "combat"`, calls `CombatController.showCombat`. Passive `runLive` passes `mode: .passive` so it keeps the autobattle path.
- [x] `CombatController.swift` with class-flavoured `[Attack] [Defend] / [Flee]` keyboard, vigor costs (2 / 1 / 3), DEF×2 on Defend, 50/50 flee with forced full-damage counter on fail, victory loot via `awardEncounterDrops`, defeat via shared static `ExplorationController.handleDeath(causeNarrative:)`. `EnemyCatalog.find(_:)` helper for rehydration. `VigorAction` gained `combatAttack / combatDefend / combatFlee` cases (kept `combatRound` for autobattle).
- [x] Registration wolves fight (step 4) routes through CombatController too — `Registration.handleCombatEnd(won:)` is the registration-specific end path. Soft retry on defeat / flee / `/start` (full HP heal, re-show wolves prompt). Victory advances to estate naming. Estate-name prompt and the wolves-retry preamble both ship `ReplyKeyboardRemove` so combat-button labels can't be entered as the estate name.
- [x] Locale keys: 9 button labels (3 actions × 3 classes) + 11 narratives (encounter.intro, you.{hit,crit,miss}, enemy.{hit,crit,miss}, defend.absorbed, flee.{success,fail}, victory, defeat) + 2 registration keys (fight_wolves, wolves_retry). 214 → 236 per locale.
- [x] Build clean, en/uk parity.

### 4.2 Class-specific techniques *(landed 2026-04-27)*

All 9 class techniques across all 3 classes are wired up. Submenu UX, per-fight budget, persistent effects, and stance/special-attack/special-defense composition all working.

#### Warrior (Knight)
- [x] **Розкол** *(Cleave)* — Special Attack. −10% hit chance, ignores enemy DEF entirely, +12 flat damage, +20 crit. Risky high-impact swing. 4 vigor.
- [x] **Залізна стіна** *(Iron Bulwark)* — Special Defense. Full block + 50%-of-clean-hit chip damage + persistent armor-split debuff that zeroes enemy DEF for the next swing. 3 vigor.
- [x] **Кровна жага** *(Bloodlust)* — Super stance, 3 rounds. +5 ATK, +3 DEF, ×2 vigor drain while active. 4 vigor to activate.

#### Archer
- [x] **Влучний постріл** *(Vital Shot)* — Special Attack. Cannot miss, +20 crit, ignores DEF. Tradeoff: long aim zeroes player dodge for the enemy counter. 4 vigor.
- [x] **Тінь лісу** *(Shadow Veil)* — Special Defense. Full dodge this round + lingering +50 dodge next round. 3 vigor.
- [x] **Око сокола** *(Hawk's Eye)* — Super stance, 3 rounds. +15 crit, +10 accuracy, +10 dodge. 4 vigor.

#### Mage
- [x] **Полум'я душі** *(Soulfire)* — Special Attack. Cannot miss, ignores DEF, +5 flat damage. 5 vigor.
- [x] **Дзеркальний щит** *(Mirror Ward)* — Special Defense. Full block + reflects 50% of would-be enemy damage back at them. 4 vigor.
- [x] **Магічний резонанс** *(Arcane Resonance)* — Super stance, 3 rounds. ATK ×1.5, +5 DEF. 5 vigor to activate (concentration burn).

#### Shared infrastructure
- [x] Migration `AddCombatStanceFields` — `combat_stance` + `combat_stance_rounds_left`
- [x] Migration `AddCombatDefenseFields` — `combat_enemy_def_debuff` + `combat_player_dodge_buff`
- [x] Migration `AddCombatTechniqueUses` — `combat_special_atk_uses` (max 2) + `combat_special_def_uses` (max 2) + `combat_super_uses` (max 1)
- [x] `[🪄 Techniques]` submenu opens edit-in-place via `editMessageReplyMarkup`; rebuilds from live state so spent buttons hide and remaining show " × N" suffix
- [x] `CombatService` extended with `AttackModifiers` (folded into `applyAttack`), `StanceModifiers`, `SpecialAttack` / `SpecialDefense` namespaces
- [x] `VigorService.drain(_:action:multiplier:)` accepts optional multiplier so stance buffs scale per-action drain
- [x] 32 new locale keys per locale (techniques submenu + 3 supers + 3 special atks + 3 special defs + status indicators + no-uses toast); `combat.special_def.archer.no_target` removed (unused)
- [x] Lingo emoji-prefix gotcha — every Phase 4.2 narrative string stored emoji-free; CombatController prepends class-flavoured icons in Swift
- [x] Class-specific Flee chances: knight 40% / archer 70% / mage 90% (mage pays extra +2 vigor for the teleport, layered on top of the stance multiplier) — *landed 4.3.1*
- [ ] Unlock-by-level wiring — *deferred until the leveling system lands*

### 4.3 Combat polish

- [x] **4.3.1 Class-specific Flee chances** — landed. `CombatService.fleeChance(forClass:)` + `fleeVigorExtra(forClass:)`; warrior 40 / archer 70 / mage 90; mage pays +2 vigor.
- [-] **4.3.2 Edit single message in-place per round** — *deferred by user; preference is to keep all combat logs visible as separate messages. Moot since the 2026-05-27 reply-keyboard switch (combat actions are now reply-keyboard buttons that replace the main keyboard; every action re-sends a message).*
- [-] **4.3.3 XP grant on victory** — *deferred; XP system will be re-designed during Phase 5 to feed estate progression directly (player XP → estate level), not character level. Phase 5.0's "estate level computed from `user.level`" derivation will be replaced once the new XP-to-Estate model lands.*
- Status effects (rabies from rabid family, cured at chapel) — *moved to Future / Backlog (Phase 6 dependency)*
- Per-enemy AI hooks (aggression, fleeResist) — *moved to Future / Backlog*
- Combat log persistence + replay — *moved to Future / Backlog (Arena dependency)*

### 4.4 Bestiary expansion *(landed)*
- [x] T1–T4 enemy roster (5 animals, wild + rabid families) — see `Swift/Models/Enemy.swift`
- [x] T5 regular mob added: **wild_bear** 🐻 (km 21–30; rabid_wolf range extended to 16–25 so the families share the 21–25 overlap; HP 95 / ATK 17 / DEF 5, drops meat ×2 + hide ×1)
- [x] T6 regular mob added: **rabid_bear** 🐻‍❄️ (km 25–35; overlaps with wild_bear at 25–30, alone at 31–35; HP 120 / ATK 22 / DEF 4 — rabid family pattern, drops hide ×2 only)
- [-] T5 *boss* tier — *deferred to Phase 3.5* once the boss-fight mechanics are designed (separate from regular mobs)
- [x] Create `content/bestiary.md` reference document

### 4.5 PvP combat *(later phase)*
- [ ] Challenge system
- [ ] 30-second per-round timer (timeout = Defend)
- [ ] Mutual Auto = instant resolution
- [ ] Arena integration (separate from territorial PvP)

---

## Phase 5: Estates & Crafting *(started out of order — while Phase 3/4 were paused)*

> **XP-to-Estate redesign — DROPPED (decided 2026-06-16).** Was: replace the player-level-driven estate progression with XP feeding estate tier directly. No longer pursued — the current model is the intended one: XP → player level → player-level gate on manual `EstateUpgradeService.upgrade`. That already makes "experience advances the estate" true enough. Do not resurrect this redesign.

### 5.0 Estate navigation skeleton *(landed)*
- [x] Estate level computed from `user.level` (every 5 player levels → +1 estate level)
- [x] `EstateController` tree nav: Root (image placeholder + text + level) → [🏠 House] / [🌾 Plot]
- [x] House drill-down with stubs for [🛠 Workshop] [🍳 Kitchen] [📦 Warehouse]
- [x] Per-level artwork loader (`Assets/estate/level_<N>.jpg`, text-only fallback)
- [x] Photo/text edit-mode switch in callback handler (editMessageCaption vs editMessageText)
- [x] Main-nav pass-through on EstateController's router (main reply keyboard stays reachable)
- [x] Warehouse: real storage — `WarehouseEntry` Fluent model (separate table from `inventory`), category root with live counts, per-category drill-down with item list. Dev seed mirrors the inventory seed set.
- [x] Warehouse deposit/withdraw: `WarehouseService` moves one unit per tap. Category drill-down renders each distinct item as `[Name] [N ⬆️] [M ⬇️]` — deposit from inventory / withdraw to inventory. Union of inventory + warehouse items; equipped gear is excluded from transferable inventory count. Toast feedback, in-place refresh.

### 5.1 Plot system *(landed 2026-04-30)*

Pragmatic MVP path — abstract per-user plot list (no 30×30 spatial grid — closed 2026-05-18, and the adjacency-based territorial PvP that depended on it closed 2026-09-15). Plus a Training Ground non-producing plot that opens a sparring fight with a dummy.

- [x] `Plot` Fluent model + `CreatePlots` migration (user_id FK, slot_index, plot_type, tier, last_harvested_at, notified_full)
- [x] `PlotCatalog` code-based config (5 types: Farm 🌾 / Lumberyard 🪚 / Mine ⛏ / Coop 🐔 / Training Ground 🥋); `PlotTuning` with optional `bonusOutput` for Mine's iron-alongside-pebble drop
- [x] `PlotService` helpers (lazy `accumulated` / `bonusAccumulated`, `harvest` deposits to **WarehouseEntry**, `claim` validates slot allowance, `slotsForLevel` — currently flat 5 override pending XP-to-Estate)
- [x] `PlotProductionService` background ticker (single Task.detached, 60s test / 300s prod, pushes "🌾 ready to harvest" message when cap reached, `notified_full` flag suppresses repeats)
- [x] EstateController plot drill-down (slot list, claim picker, harvest, training entry); inline status banners on harvest with current/cap on both primary and bonus
- [x] Training Ground combat mode (clean damage, no vigor drain, no enemy counter, dummy auto-revives). *2026-05-27: with the combat reply-keyboard switch, `handleTrainingSpar` now flips routerName to "combat" (was "estate"); `onTrainingExit` restores routerName + the estate keyboard. The `combat:*` callback forwarding from Main / Inventory / Estate / Settings is now just a stale-button safety net.*
- [x] Initial farm grant at registration completion (slot 0 = farm)
- [x] Iron resource overhaul: `mat.iron` (Iron Lump 🔩, raw — foraging + Mine bonus) + `mat.iron_ingot` (Iron Ingot 🔳, placeholder for Phase 5.x Workshop crafting); legacy `mat.old_iron` retired with `RemoveOldIron` data migration
- [x] Foraging pool → weighted (`pickWeighted` helper); iron weight 2 vs 10 staples = ~5% medium-zone drop
- [-] 30×30 spatial estate grid — **removed from the roadmap (2026-05-18).** User explicitly closed this design direction; the abstract slot-index Plot model is the final design, NOT a placeholder. Do not propose this as a future feature. See line further down ("do not resurrect this approach") for the long-form rationale.
- [-] Manor 7×7 interior rooms — **closed 2026-09-15**, same substrate as the 30×30 grid above; abstract House nav is the final model
- [-] Slot count formula → logarithmic table — *currently flat 5 override; restore once XP-to-Estate progression lands*

### 5.2 Workshop crafting *(landed — Forge + Tannery + 5.2.1 Kitchen + 5.2.2 Weapon upgrade; bag upgrade lives in 5.3d. **Armour crafting removed 2026-09-28** — the Master is the only source; the tannery recipes stay as patterns for salvage)*
- [x] `Recipe` code-based catalog (id, category, inputs, output) — `Swift/Models/Recipe.swift`. Two categories shipped: 🔥 Forge (smelting) + 🧵 Tannery (leather armor)
- [x] `CraftingService.craft(...)` — pure: pulls inputs from inventory + warehouse pool (inventory first to free slots), output lands in inventory; `CraftResult` enum (success / missingMaterials / inventoryFull / unknownRecipe / unknownItem); post-drain slot accept-check so a craft never refuses spuriously
- [x] First recipe: `mat.iron × 10 → mat.iron_ingot × 1` (Forge)
- [x] Forester's leather set (Tannery) — 4 pieces consuming hide only:
  - 🪖 Forester's Hood (helmet, +1 DEF) — 2× hide
  - 🦺 Forester's Jerkin (chest, +3 DEF) — 6× hide *(replaces retired `gear.leather_vest` via `RenameLeatherVest` migration)*
  - 👖 Forester's Breeches (legs, +2 DEF) — 5× hide
  - 🥾 Forester's Boots (boots, +1 DEF, +1 dodge) — 3× hide
  Full set = 16 hide for +7 DEF / +1 dodge
- [x] Workshop UI in EstateController (replaces stub) — section header per category, recipe block with `🎒 inv + 📦 wh = total/need ✅|❌` per ingredient, one `[🔨 RecipeName]` button per recipe; success → inline status banner above refreshed view, shortages → modal alert listing missing inputs, bag full → modal alert
- [x] `RenameLeatherVest` migration — remaps existing `gear.leather_vest` rows in inventory + warehouse to `gear.forester_jerkin`
- [x] **Phase 5.2.1 — Kitchen cooking** (nine dishes; three starters always-available, six taught
  by the innkeeper's `unlocks` ladder since 2026-09-18 — the recipe scrolls it originally ran on
  were deleted, nothing had ever granted one, so five dishes had been unreachable the whole time)
  - `RecipeCategory.kitchen` (3rd category) gated by per-user `LearnedRecipe` set; Forge / Tannery still always available
  - 7 dishes added to `ItemCatalog` (Baked Potato / Roasted Meat = 1 food ingredient, Forager's Omelette / Hunter's Stew / Meat Ragout / Forest Berry Tart = 3, Governor's Feast = 5). **Every kitchen recipe also burns 1× 🪵 pine_lumber for the cooking fire** — authenticity + soft farm-cooking cap; lumber sourced from Lumberyard plot or shallow-zone foraging
  - Kitchen-specific success banner ("Cooked ..." / "Приготовано ...") via `RecipeCategory.craftedAlertKey` — Workshop keeps "Crafted ..." / "Викувано ..."
  - 5 recipe scrolls added for the non-starter dishes (`artifact.recipe.<dish_id>`, non-stackable, `📜` icon, lore description); using one teaches the recipe via the new "📖 Learn" action button (replaces "✨ Use" when `item.teachesRecipe != nil`)
  - **Baked Potato + Roasted Meat have no scrolls** — they're always-available starters listed in `RecipeCatalog.starterRecipeIds` (a `Set<String>`); the Kitchen UI unions this with the player's learned set so every player can cook them from day one with no DB row needed
  - New `LearnedRecipe` Fluent model + `CreateLearnedRecipes` migration (per-user known-recipe set, unique on user_id+recipe_id) for the five scroll-locked recipes
  - Kitchen UI in EstateController mirrors Workshop (compact list → detail screen with Recipe + Effects sections + `[🍳 Cook]` / `[🔙 Back]`)
  - Dev seed bumped (5× of every cooking ingredient, all 5 scroll-locked recipes)
- [x] Weapon upgrade flow (Phase 5.2.2) — **superseded 2026-10-04 by `spec-items.md` §9: nine rungs opened by the player level, the first reforge a lesson at the Master.** Workshop button `[⚔️ Upgrade weapon]` advances the player's class starter weapon one tier at a time. Three weapons × 5 tiers (Rusty Sword → Knight's Sword / Simple Bow → Hunter's Longbow / Wooden Staff → Archmage's Scepter). Stats + materials live in `WeaponUpgradeCatalog`; T1 stats match legacy `Item.gearStats`. Tier persisted on `InventoryEntry.tier` (`AddInventoryTier` migration, default 1). Estate-level gate (tier N requires estate ≥ N), no skip-ahead — sequential progression. `WeaponUpgradeService.upgrade(for:on:)` drains materials from combined inventory + warehouse pool, bumps tier in place (item id never changes). Tier-aware display names via `ItemDisplay.nameKey(for:tier:)`. Tiered weapons can't be warehoused (new `notTransferable` result on WarehouseService.deposit).
- [x] Create `content/recipes.md` reference doc
- [-] Blueprint learning (recipe unlocks via drops / purchases) — *moved to Phase 6.3 Capital Hub, where Quest Board will hand out recipe scrolls as rewards*

### 5.3 Player XP / level → estate-tier derivation + per-level unlocks *(landed — 5.3a/b/c/d/e all shipped)*

Decision (2026-05-11): keep single source of truth on `User.level`/`User.xp` (Strategy A); estate level is derived as `(level - 1) / 3 + 1`. 21 player levels → 7 estate tiers. Two-track unlocks: estate-tier (every 3 levels) for structural unlocks (rooms, plot slots, weapon tiers), player-level (each level) for personal unlocks (techniques, stat growth, bag size).

#### 5.3a Base XP/level system *(landed 2026-05-11)*
- [x] `Enemy.xpReward: Int` per-tier (T1=5 / T2=12 / T3=25 / T4=50 / T5=100 / T6=175 / dummy=0)
- [x] `User.maxLevel = 21`, `User.xpRequiredToReach(_)` softcap helper (×2 to L5, ×1.4 after), `User.xpToNextLevel`, `User.grantXP(_) -> XPGrantResult` (returns `levelsGained` + `estateLeveledUp` + `newLevel` + `newEstateLevel`)
- [x] `User.estateLevel` formula `(level - 1) / 3 + 1` replaces `/5 + 1`
- [x] `CombatController.finishVictory` grants XP + appends `📊 +N XP` / `🎉 Level N!` / `🏰 Estate tier N!` banners (skipped during registration tutorial; training dummy is xpReward=0 natural no-op)
- [x] `PassiveExpeditionService` accumulates XP via `RunningPassiveReport.xpEarned`, grants at `finalizeAndPush`, surfaces in report (`PassiveReport` gains `xpEarned` / `levelsGained` / `newLevel` with backwards-compat Codable)
- [x] Profile XP visualization in all 3 styles (compact / text-bar / emoji-bar); `Max` label at L21
- [x] 6 new locale keys × 2 locales; parity 418/418

#### 5.3b Stat growth on level-up *(landed 2026-05-11 part 2)*
- [x] On level-up, grant +5 maxHP / +1 ATK / +1 DEF at L2, L3, L5, L6, L9, L12, L15, L18 (8 boosts total → +40 maxHP / +8 ATK / +8 DEF by L21)
- [x] Current HP bumps alongside maxHP (RPG-standard "you feel stronger" cadence)
- [x] `User.statGrowthLevels` Set + per-stat constants; `XPGrantResult` extended with `maxHpGained` / `attackGained` / `defenseGained` totals
- [x] maxVigor stays 100 always — no growth (per design)
- [x] Banner suffix: combat → "🎉 Level N! 💪 +H maxHP +A ATK +D DEF"; passive report rebuilt from 3 composable fragments behind separate locale keys (shared `level_up.stat_boost`)

#### 5.3c Room / plot-type / plot-slot gates + manual estate upgrade *(landed 2026-05-11 part 3)*
- [x] Kitchen unlocks at estate T2; Workshop at T3; ~~Tannery sub-category in Workshop at T4~~ (gone with armour crafting, 2026-09-28)
- [x] Training Ground plot type unlocks at estate T3 (other 4 types available from T2 with the first plot slot)
- [x] First plot slot at T2; slot count `[0,1,2,3,4,5,6]` by tier — restored from flat 5; registration auto-Farm grant dropped
- [x] `WarehouseService` capacity by tier: T1=50, T2=100, T3=150, T4=200, T5=300, T6=400, T7=500. New `.warehouseFull` only blocks creating new rows (stackable merges always succeed). Warehouse root UI shows `📦 X/Y slots`
- [x] Stale-callback defensive alerts: `estate.locked.room`, `estate.plot.type_locked`, `estate.warehouse.full`
- [x] **Manual estate upgrade pivot:** `User.estateLevel` converted from computed `(level-1)/3+1` to stored `@Field` (default 1) via `AddEstateLevel` migration. New `EstateUpgradeCatalog` (6 transitions: T1→T2 ... T6→T7, each with `requiredPlayerLevel` 4/7/10/13/16/19 + materials list scaling from ~33 units to ~313 units). New `EstateUpgradeService` mirrors `WeaponUpgradeService`. EstateController gains `[🏠 Upgrade estate]` root button + detail screen with current+next tier names, player-level gate (✅/⛔), materials with have/need, `[🏗 Upgrade]` confirm. Result enum: success/maxTierReached/playerLevelTooLow/**insufficientGold**/missingMaterials — all failures → modal alert, success → in-place refresh + banner.
- [x] **Gold cost for T3+ transitions:** `EstateUpgradeStep.goldCost: Int` (default 0). T1→T2 + T2→T3 cost 0 (free onramp), T3→T4=50g, T4→T5=150g, T5→T6=400g, T6→T7=1000g. Drained directly from `User.gold` (not an inventory item — lives on the User row, never appears in the backpack or warehouse). Gold gate checked between player-level and material snapshot for cleaner failure attribution. Gold source = quest rewards in Phase 6+ (no mob drops); dev grants via Postico. UI line `⛔ 💰 50 gold (30/50)` sits outside the `📜 Materials` block when goldCost > 0; ✅/⛔ marker matches the player-level gate style.
- [x] 7 tier names per locale (Wooden Hut → Settler's House → Forester's Lodge → Manor → Knight's Manor → Baron's Estate → Lord's Holdings). Locale parity 442/442 (+19 keys total — 17 base 5.3c + 2 gold)
- [x] `XPGrantResult.estateLeveledUp` is now structurally always false (XP grants no longer change estate); inert banner branches kept as forward-compat hooks

#### 5.3d Bag size / starter rebalance + craftable bag upgrades *(landed 2026-05-11 part 5)*
- [x] Starter bag drops 50 → 20 slots (`User.bagTier = 1` default). Warehouse stays generous so safe storage > carry capacity makes narrative sense.
- [x] Bag becomes upgradable in Workshop via `BagUpgradeService` (parallel to weapon upgrade): T1 Linen Sack 20 → T2 Leather Bag 30 (5× hide + 2× iron, est T3+) → T3 Reinforced Backpack 40 (10× hide + 3× ingot, est T4+) → T4 Hunter's Pack 55 (15× hide + 5× ingot, est T5+) → T5 Master's Knapsack 75 (20× hide + 8× ingot, est T6+). Materials only — no gold cost.
- [x] `User.bagTier` Int field (default 1) + `AddUserBagTier` migration. `BagCatalog` (5 tiers + per-step materials + estate gates) and `BagUpgradeService` (mirrors `WeaponUpgradeService` pattern).
- [x] `InventoryEntry.slotCap` converted from `static let = 50` to `static func slotCap(for user: User) -> Int` reading `BagCatalog.capForTier(user.bagTier)`. All call sites updated (`CraftingService`, `InventoryController.renderRoot`, internal `canAccept` / `add`).
- [x] Workshop UI: second universal button `[🎒 Upgrade bag]` after the weapon button. Detail screen mirrors weapon flow with capacity delta (`+10 slots`), estate-tier gate (✅/⛔), materials with have/need, `[🧵 Sew]` confirm. Failures → modal alert; success → in-place refresh + `✅ Bag upgraded to tier N — Name · K slots` banner.
- [x] 15 new locale keys × 2 locales (5 tier names + 10 UI keys); parity 457/457.

#### 5.3e Technique gates + "learn at Training Ground" flow *(landed 2026-05-11 part 7)*
- [x] Unlock-by-level gating for the 3 class-bound technique slots (Special Atk / Special Def / Super) — each player has exactly one of each, resolved by `User.characterClass`. Class-agnostic IDs `special_atk` / `special_def` / `super` stored in `LearnedTechnique`.
- [x] Player-level thresholds: Special Atk @ L8, Special Def @ L11, Super @ L14 (via `CombatService.requiredLevel(for:)`)
- [x] Per-fight uses growth: 1/1/1 initial → 2 at L17 (atk) / L20 (def) / L21 (super) via `CombatService.initialUses(for:playerLevel:)`. `ExplorationState.beginCombat` takes uses as parameters; all 3 call sites updated (active encounter, training dummy, registration wolves)
- [x] Combat submenu (Variant 2): learned + uses → "<name> × N"; spent learned → hidden; unlearned → "🔒 <name>" (same callback). Handlers call `sendLockedToastIfUnlearned` first; locked tap → modal alert via `combat.tech.locked` with required-level interpolation
- [x] Training Ground screen replaces direct-to-spar: per-kind status lines (✅ learned / 📖 learnable / 🔒 locked) + `[📖 Learn X]` buttons (only shown for learnable kinds) + `[🥋 Spar]` + `[🔙 Back]`. Learn handler defensively re-checks level gate. Spar reuses the existing dummy combat flow.
- [x] `LearnedTechnique` Fluent model + `CreateLearnedTechniques` migration (unique on user_id+technique_id, mirrors LearnedRecipe shape)
- [x] 11 new locale keys × 2 locales (combat.tech.locked + estate.training.{title,description,kind.{learned,learnable,locked},button.{learn,spar,back},banner.{learned,already_known}}); parity 468/468

**Phase 5.3 series complete.** All sub-phases (a/b/c/d/e) landed. Next: Phase 6.

#### 5.3 — Future / deferred
- [-] L21 max-level perk — **closed 2026-09-15**: `maxLevel` is 40, not 21, and "nothing new unlocks between 21 and 40" is a deliberate standing deferral of the rebalance
- [ ] Granular per-stat curve tuning (ATK/DEF growth rates may need rebalance after playtesting)

### 5.4 Estate Placement *(abandoned 2026-05-11)*
- [-] **30×30 spatial estate grid + frontier placement + 8-neighbor adjacency** — replaced by a different PvP-on-estate attack mechanic (TBD, lives in Phase 7+ as a clean-sheet design). The original GDD plan around adjacency-gated territorial wars is no longer the direction; do not resurrect this approach.

---

## Phase 6: Economy & Capital

### 6.0 Capital travel + nav skeleton *(landed)*
- [x] `TravelState` Fluent model + `CreateTravelState` migration (per-user, unique, destination + ends_at)
- [x] `User.location` stored field + `AddUserLocation` migration (default "estate")
- [x] `TravelService` (Task.detached + Task.sleep, `rescheduleInflight` on bot start, flips location + routerName on arrival, pushes welcome screen)
- [x] `CapitalController` rewritten — reply-keyboard with 6 location buttons + utility row [Inventory] [Profile] + 🏡 Back-to-estate
- [x] `Assets/capital/welcome.jpg` + atmospheric lore + auto-loader (`renderLocation` picks up `Assets/capital/<id>.jpg` if present; removed 2026-10-12, dead once every place had its own screen)
- [x] Cross-controller guards: travel countdown in Main / Estate / Exploration; explore-from-capital blocked; estate-from-capital starts return trip
- [x] Bugfix: inventory-from-capital no longer flips routerName (preserves capital nav); `inv:*` callbacks forwarded from CapitalController
- [x] ~~Flip `TravelService.testMode = false`~~ — **retired, not flipped** (Phase 4b folded
      it into `time.scale`; at 1.0 a trip to the capital is 2 real minutes). The road also
      gained a turn-back on 2026-09-10, priced off `endsAt` since 09-11.

### 6.1 Trader (Crамар) *(landed)*
- [x] `TraderCatalog` static catalog — 11 listings, asymmetric (sell/buy) packets, per-tier pricing
- [x] `TraderService.sell(qty) / buy(qty)` — quantity-aware with atomic preflight; typed result enums
- [x] Two-step UI in CapitalController — Menu (Buy/Sell choice) → list (edit-in-place over the merchant photo `Assets/capital/trader.jpg`)
- [x] Per-row 2-line layout: info-label (description modal) + action row `[💸/💰 ×1] [✏️ N]`
- [x] `[✏️ N]` flow — bot prompt + `[❌ Cancel]`, `EphemeralChatState.PendingTraderTransfer`, `unmatched` text intercept, invalid-input keeps prompt, validation-failure clears + banner, success clears + banner
- [x] Sell list filtered to items the player has (qty ≥ 1) — no dead-tap rows
- [x] **Economy v2 rebase (2026-05-17)**: pebble anchored at 1 unit = 1g, all tiers doubled per-unit sell price (1/2/3/5/10g across T1-T5, ingot 100g), packets all = 1 unit, UI labels collapse `1·Xg` → just `Xg`

### 6.2 Tavern (Шинок) *(landed)*
- [x] `TavernCatalog` — 7 cooked-dish prices (20-200g, ~5× old scale) + shared wager tiers [10, 25, 50]
- [x] `TavernService.buyDish` (atomic, mirrors trader buy) + pure `resolveWager(playerScore:houseScore:) → WagerOutcome`
- [x] Tavern entry screen — `Assets/capital/tavern.jpg` + lore + `[🍲 Меню][🎲 Кості][🎯 Влучанка]` inline buttons
- [x] Menu sub-screen — sells all 7 dishes bypassing recipe scrolls (no scroll-gate, tavern's value prop)
- [x] Dice + darts gambling — button-driven (bot-rolls model since Telegram doesn't let bots author messages as the player); wager tap → "Готовий?" confirm + `[🎲 Кинути][❌ Скасувати]` (no debit yet, free cancel), Roll tap debits + sequences (player label + N×sendDice → sleep → house label + N×sendDice → sleep → result + replay/back). Dice = 2 throws each, darts = 1.
- [x] Result message has `[🔄 Зіграти ще раз][🔙 До шинка]` — replay edits text in place at same wager, back sends fresh photo tavern entry

### 6.3 Photo infrastructure *(landed; reworked 2026-05-20)*
- [x] `PhotoCache` actor + `sendCachedPhoto` helper — file_id cache (no repeat uploads). **Reworked 2026-05-20**: dropped the scenery-slot auto-deletion — photos now stay in chat as history (players wanted a record of visits; file_id dedup makes accumulation free).
- [x] PNG MIME auto-detect (for tarot card art and future PNG assets)
- [x] ALL player-visible art on `sendCachedPhoto` — capital + estate backdrops AND registration narrative art (converted from direct `bot.sendPhoto` on 2026-05-20)
- [x] Tavern dice 24h cleanup — Telegram blocks deleting private-chat dice <24h old, so `TavernGameMessage` table + `TavernCleanupService` sweeper delete each round once it ages past 24h

### 6.4 Fortune Teller (Ворожка) *(landed)*
- [x] `FortuneCatalog` — 22 Major Arcana cards (0_fool through 21_world) + `FortuneEffect` struct (14 optional fields covering stat bonuses + multipliers + one-shots + Wheel-style random)
- [x] `FortuneService.draw(for:on:)` — 24h cooldown gate + 10g gold + uniform random draw + one-shot apply + state stamp *(by the odds of the player's level since 2026-12-27; the 24 h went on 2026-10-09: the next card waits for the later of the card's 6 h and the next 12:00 — `User.fortuneAvailableAt`, `248dc43`)*
- [x] 3 new User fields + 2 migrations (`AddFortuneFields` + `AddFortuneCooldownField`; split fields after 6h-buff vs 24h-cooldown design call)
- [x] Effect hooks in 5 sites: User.effectiveAttack/Defense/Crit/Dodge/Accuracy, User.grantXP, ExplorationService.rollStep (loot weight), VigorService.drain (drain multiplier composes with stance)
- [x] UI: showFortune (3 render states — can-draw / cooldown-with-buff / cooldown-only), reveal screen with card portrait + lore meaning + buff description + 6h countdown
- [x] Profile fortune line (`🔮 <Card> · HH:MM`) on all 3 profile styles
- [x] 22 card PNGs in `Assets/capital/fortune/` + entry portrait `Assets/capital/fortune.jpg`
- [x] Reply-keyboard insurance — inline `[🔙 До столиці]` back button on fortune/tavern/trader entries (also re-attaches reply keyboard if a Telegram client collapsed it)
- [x] Bugfix: `CapitalController.onCallbackQuery` forwards unknown callbacks (pstyle, stale explore/combat) to MainController instead of returning false — no more "Unsupported content type"
- [x] **The dispel and the second card** *(2026-10-10, `7860aaa`, deployed 2026-10-11 13:21 — a players' proposal, the owner's rules)* — «🕯 Відчарувати» (30) ends the FREE card's running duration effect after a question; only then one final «🔮 Друга карта» (20). None after a one-shot or a card that ran out, no dispel of the second card, the free card's time never sooner. `FortuneStage`, `users.fortune_stage` (`AddFortuneStage`), `dispelPrice` / `secondDrawPrice` in `fortune.json` (schema v21)

### 6.5 Capital Hub (remaining)
- [x] **Market** *(landed 2026-05-28)* — player-to-player marketplace. `MarketListing` model + `CreateMarketListings` migration + `MarketCatalog` (flat `listingFee = 5` silver sink, `maxActiveLots = 5`) + `MarketService` (createListing / buyListing / cancelListing, typed results, DB-only). Stackables only (gear excluded via `Item.stackable`). **Escrow at listing** — units leave the seller's bag onto the lot row; cancel returns them (fee kept). **Two-level item-grouped buy board**: Level 1 = one row per distinct item (`<item> · lots: K · from 🪙U`), Level 2 = that item's lots sorted cheapest-per-unit first (`×N · 🪙total (🪙U/ea) · @nick`) → confirm → buy. Buying debits buyer, credits seller, delivers items, deletes the lot, and pushes the seller a "sold" notification (PlotProductionService-style fire-and-forget). Sell = two-prompt flow (quantity → price, fee shown inline) via `PendingMarketListing` two-stage `EphemeralChatState` + `unmatched` text intercept. My-lots screen cancels with one tap. `onMarket` → `showMarket` (was the `renderLocation` stub). 37 locale keys × 2 (all neutral — no gendered words). `Assets/capital/market.jpg` not supplied yet → text fallback via `sendCachedPhoto`.
- [x] **Trade** *(landed 2026-06-10)* — synchronous player-to-player exchange (MMO-style trade window), reached via the Market menu `[🤝 Обмін]` button. New `TradeStore` actor (in-memory: lobby presence + live sessions + `byUser` busy-index, TTL sweeper) + `TradeService` (offerable-items list + validate-then-mutate atomic swap) + `PendingTradeInput` in `EphemeralChatState` (silver / stack-qty text prompts). Flow: presence lobby (only players who opened the exchange; busy hidden) → invite → accept/decline push → both bags open (toggle stackables w/ qty prompt + gear by exact instance + `[+ срібло]`) → stage-1 `[✅ Погодити]` (both ready → lock) → combined-offer screen → stage-2 `[✅ Підтвердити обмін]` → commit. **Gear moves as the exact `InventoryEntry` row** (enchant/durability/tier preserved); bound starter weapon excluded (`WeaponUpgradeCatalog.isUpgradable`). No DB persistence — bot restart cancels in-flight trades. 33 locale keys × 2 (all neutral). Build clean. Known v1 limitation: a simultaneous double-confirm can briefly show a stale screen (state stays consistent, self-heals).
  - *Post-playtest polish (2026-06-15):* uk renamed Ринок→**Базар** across the locale; fixed the `🪙 Срібло: %{silver}` button (Lingo emoji-before-`%{}` bug) + dropped unused `від %U` from the buy-board row; `mutateBuilding` resets only the editor's ready-flag (1 tap each at selection — partner's «Погодити» no longer wiped by your edits); `finishTradeSuccess` posts a permanent per-side gave/got trade record at the bottom of chat (+`capital.trade.gave`/`got`, 35 keys × 2); transient numeric prompts now delete on submit/cancel while banners + the record stay.
- [x] **PvP Arena** *(landed Phase 8.3)* — shipped as a **live** duel, not the drafted
      async snapshot: `ArenaStore` (actor holding lobby, challenges and in-flight duels, rolling
      the dice inside the actor so roll and HP mutation cannot interleave) + `ArenaService` (DB
      side: validation, Honor ELO, stake settlement, sweeper). Nothing about a live duel is
      persisted — a restart cancels it. Daily fight budget via `ArenaProfile.fightsSpentToday`.
      Still open from §4.5: a per-round timer and mutual-Auto instant resolution.
- [x] **Master** *(landed 2026-05-21, expanded 2026-05-22)* — armor shop / repair / enchant; the first real silver sink. Durability system on `InventoryEntry.durability`/`max_durability` + `enchant_level` (via `AddGearCondition`); `GearConditionService` model-C wear (win 1 / loss 3 / flee 5, point-by-point across random equipped pieces). **2026-05-22 expansion:** (1) enchant gives a class-identity bonus on top of flat DEF (⚔️ +DEF / 🏹 +dodge / 🔮 +crit), cap raised +3→+5, non-linear point curve (1/2/3/5/8), step costs 40/100/220/450/850🪙 + hide; (2) premium armor buy prices (Forester set 485🪙 ≈4× material value) + heavier craft recipe (40🦴 + 8🔩 iron); (3) **weapon durability** by tier (`WeaponUpgradeCatalog.durabilityByTier` 30/40/50/70/100) — weapon joins the wear pool, at 0 keeps HALF its stats (lore: King's weapon can't break), repair is 1🪙/point with no max shave, class-flavoured repair buttons (🗡 Sharpen / 🏹 Restring / 🔮 Re-empower); (4) inventory gear-detail card (tap → HTML message with stats + durability + enchant). Gem inlay still deferred. **2026-10-06:** the Master's screen photo `Assets/capital/master.jpg` is supplied (the owner's art); `showMaster` already sent it through `sendCachedPhoto`, so no code moved — every sub-screen now edits the photo's caption, the longest (the lesson card) ≈450 of Telegram's 1024.
  - *2026-10-10 (`7995d2a`, deployed 2026-10-11 13:21):* **the armour repair halved** on players' complaints — `repairCostFraction` 0.5 → 0.25 (a point: hood 0.5, boots 0.8, breeches 1.25, jerkin 1.5; the set from zero 203, was 405; the weapon keeps 1). The max shave, the cut maxima and the Master's screens were asked about and kept.
  - *2026-10-24 (`a0386b1`, live since the 2026-10-31 02:01 restart):* **the armour repair back at ×0.5** once a fight wore half as much — `repairCostFraction` 0.25 → 0.5 (a point: hood 1, boots 1.6, breeches 2.5, jerkin 3; the set from zero 405; the weapon keeps 1). The owner's call on the per-player reckoning (`.memory/rebalance.md` → "The repair back at ×0.5").
  - *2026-12-23 (`e98a1bd`, live since 2026-12-24 15:02):* **every repair halved** on players' complaints — `repairCostFraction` 0.25, the weapon ½ 🪙 a point (`weaponRepairPerPoint`, data now); the shave kept a third time (`.memory/rebalance.md` → "The repair halved for good measure").
- [x] **Two streets** *(landed 2026-09-20, live since the 2026-09-22 00:22 deploy)* — the capital keyboard had reached
      six rows and was the constraint on adding anything else to town, so the places split
      across two streets and the arrival square kept none of them. **👑 Замкова** (Castle
      Street) carries 🛒 Базар · ⚔️ Ристалище · 🏰 Гільдії — everything with another player
      or the Crown on the far side; **🏘 Поділ** (the Lower Town) carries 💼 Крамар ·
      🛠 Майстер · 🍺 Шинок · 🔮 Ворожка — the errands of an ordinary visit. The square holds
      `[👑 Замкова][🏘 Поділ]` + `[🎒 Сумка][👤 Профіль]` + `[🏡 До маєтку]`, three rows
      where there were six, and each street has room for two more places before it is back
      to what one screen used to carry.
      **A street is a keyboard, not a router.** `routerName` stays `"capital"` all over town,
      so every location button and every inline callback (trader, tavern, market, master,
      quest board) stays registered on all three screens and needed no rewiring at all — and
      a street keyboard left on a player's screen across a restart still does the right
      thing, because the street decides what is VISIBLE, not what is reachable. The choice
      is `User.capitalStreet` (nullable, `AddCapitalStreet`) rather than
      something an actor holds, because `generateControllerKB` is synchronous: it is what
      `currentKeyboard(for:)` calls on the refusal path, with nowhere to await.
      Three new handlers, `renderStreet` mirroring `renderLocation` (removed 2026-10-12, dead), and `renderCurrentScreen`
      for the two paths that redraw "here" without deciding where here is — stray text in
      `unmatched`, and `beginTrip`'s `alreadyAtDestination` — since drawing the square's prose
      under a street's keyboard would put the words and the buttons on two different screens.
      The street is cleared in exactly two places: `showCapital`, the single re-entry point
      every other controller uses, which is what makes "back lands on the square" true for the
      Arena and the Guildhall without either of them knowing about streets; and `beginTrip`,
      because leaving town in either direction ends the street.
      **Which place sits where is a frequency decision before a thematic one.** The standard
      visit — sell the haul, mend the gear, buy food — is one street, so it costs exactly one
      extra tap instead of three; the fortune teller joined it because a 24 h cooldown makes
      her an errand too, and because a room behind a wool curtain belongs in the lower town
      rather than under the palace. 7 locale keys × 2 and a rewritten `capital.welcome` that
      names both roads and what stands on each, since nothing else tells the player what is up
      there. `Assets/capital/street_castle.jpg` and `street_lower.jpg` were supplied on
      2026-10-06 — the capital map, the same image as the square's `welcome.jpg`.
- [ ] Tutorial prompt that flags "you can travel to the capital" — currently players discover it by tapping the existing main-menu button

---

## Phase 7: Social Systems

### 7.1 Guild System
- [x] **Guild model + membership** *(landed 2026-06-16)* — `Guild` (name unique, tag, emblem, leader, treasury, motto) + membership on `User` (`guild_id` + `guild_role`, one guild per player) + `GuildInvite` + `GuildVaultEntry` + `GuildCatalog` (memberCap 20, maxOfficers 2, foundCost 500🪙, foundLevelGate 5, vaultUnitCap 3000) + `GuildRole` enum. Migrations: `CreateGuilds` → `AddUserGuildFields` → `CreateGuildInvites` → `CreateGuildVault`.
- [x] **GuildController** *(landed 2026-06-16)* — capital `🏰 Гільдії` button → routerName `"guild"`; membership-branched reply keyboard. Found (silver sink + level gate; **tag left empty, game-creator-assigned via DB** — name prompt directs the player to `@TGUserName`), invite (by nickname/@username + push) / accept / decline, roster, kick / promote / demote (officer cap 2), leave / disband. All via `GuildService` (typed results).
- [x] **Guild vault (shared storage)** *(landed 2026-06-16)* — item vault `🏦` (stackables only, deposit any member / withdraw leader+officers, cap 3000) **and** silver treasury `🪙` (deposit any member / withdraw leader+officers, `Guild.treasury`).
- [ ] Guild chat (bot-proxied broadcast) — deferred (rate-limit-aware fan-out)
- [ ] Guild banner on estate (cosmetic) — deferred
- [-] Non-aggression pacts — **closed 2026-09-15** with its only dependency: territorial PvP (7.2) is off the roadmap
- [x] Leadership transfer *(live since 2026-12-29 21:19)*
- [x] **The guild's house, stage one** *(live since 2026-12-29 21:19 — `content/spec/spec-guild-house.md`)*. Later: trophies, a rating by merit, a shared giant beast, levels past 3

### 7.2 Territorial Warfare — **removed from the roadmap (2026-09-15)**
- [-] Territorial challenge / win-loss counters / tile loss / cooldown / counter reset —
**closed as a design direction.** All five stood on map TILES, and the estate has had no
location since the 30×30 spatial grid was removed on 2026-05-18 (see 5.4 and 5.1 above):
an abstract slot-index plot list cannot be adjacent to anything, so there is nothing to
challenge for. Reviving this means reviving the grid first, which is itself a closed
direction. Original five bullets kept in git history; `GDD.md` §11 is marked SUPERSEDED.
- [ ] **Estate-attack PvP, clean sheet** — the 2026-05-11 placeholder (see 5.4) is NOT closed
by the above: what died is the adjacency model, not the idea of attacking an estate. Design
TBD, Phase 7+, and it must stand on something the game actually has — honor, the arena, a
guild — never on a map.

### 7.3 Player Interaction
- [ ] Implement estate visiting (/visit @username)
- [x] ~~Implement direct trading (two-player confirmation)~~ — shipped **2026-06-10** as the
      synchronous Trade window; see Phase 6.5 above for the full entry
- [ ] Implement player search/lookup

---

## Phase 8: Pets & Arena

### 8.1 Pet System
- [ ] Design Pet model (species, stats, level, bond, role)
- [ ] Implement taming mechanic (cure button, success chance)
- [ ] Create PetController (manage, assign, train)
- [ ] Implement passive buffs from active pet
- [ ] Implement worker pets (estate plot bonus)

### 8.2 Pet Battles
- [ ] Implement pet-vs-pet combat mode
- [ ] Implement pet XP and leveling
- [ ] Pet leagues (ranked ladder) — may defer to post-v1

### 8.3 Arena — "Ристалище" *(live герць, started 2026-07-20)*
Design locked with the user: name **Ристалище**, **live** real-time turn-based duel (not async), rating currency **Честь** (ELO). Matchmaking: **queue + lobby-challenge** (both). Start HP: **current** (heal before fighting). Penalties: **no gear/vigor wear** — silver stake is the only cost. Non-lethal (loser floored at 1 HP, no inventory wipe).
- [x] **ArenaController** *(landed 2026-07-20)* — capital `⚔️ Ристалище` → routerName "arena"; membership-style reply keyboard branches hub `[⚔️ Виклик][🏆 Честь]/[🔙 Столиця]` vs live fight `[⚔️ Атака][🛡 Оборона]/[🏳 Здатися]`. Both fighters keep the fight keyboard the whole duel; the actor rejected out-of-turn taps (no keyboard swapping) until the 2026-10-03 simultaneous rounds, where a second tap in a round is answered «вибір уже зроблено».
- [x] **Live герць engine** *(landed 2026-07-20)* — `ArenaStore` actor (TradeStore-shaped: lobby + pending challenges + live duels + byUser busy-index; combat dice rolled INSIDE the actor via `CombatService.applyAttack` so roll+HP mutation are atomic). Alternating turns, 45 s turn timer, auto-defend on timeout, forfeit after 2 consecutive misses — all superseded on 2026-10-03 by simultaneous rounds (entry below). `ArenaService` does the DB work: match validation (alive + solvent + daily cap), Honor ELO, settlement (stake transfer loser→winner minus King's tithe = silver sink, HP carry-over, win/loss tally, daily counter). `ArenaProfile` model + `CreateArenaProfiles` migration + `ArenaCatalog` tunings. Background sweeper in configure (challenge expiry + turn timeouts + forfeit settlement).
- [x] **Honor rating + leaderboard** *(landed 2026-07-20)* — ELO on `ArenaProfile.honor` (start 1000, K=32); leagues by threshold (five since 2026-12-24: Новак 0 / Боєць 900 / Вартовий 1100 / Гвардієць 1300 / Воєвода 1500; Новак/Боєць/Ветеран/Чемпіон before); `🏆 Честь` screen shows honor/league/W-L/daily + top-10 board. 58 arena locale keys × 2 (all neutral).
- [x] **Simultaneous rounds** *(2026-10-03, `cad61c3`, deployed 2026-10-06 21:39)* — alternating, the challenger's first blow won 60–66% of mirror duels. Both fighters now choose blind and both blows land together (`DuelMath`): 15 s a round, a missing choice is a forced Defend, three missed rounds in a row a technical defeat, both falling → the heavier blow (equal blows draw). Lines from the viewer's side; the result screen opens with the final round. Details in the polish log, 2026-10-03.
- [x] **Defend made a real choice** *(2026-10-03, `f0c1749`, deployed 2026-10-06 21:39)* — the duel became a cycle of three: Attack beats the class special attack, the technique breaks Defend, Defend turns Attack. Arena-own numbers in `arena.json` → `duel`; the arena admits only those who learned the special attack. Details in the polish log, 2026-10-03.
- [ ] **Queue matchmaking** — auto-pair by Честь (the second half of the "both modes" decision; lobby-challenge shipped first). Reuses the same `ArenaStore` engine.
- [ ] Ranked vs unranked (casual/no-stake) queues
- [ ] Seasons + end-of-season league rewards (silver / cosmetic title)
- [ ] Escrow-on-restart refund (in-flight duel during a bot restart currently just cancels with no settlement — acceptable while testing)

---

## Phase 9: Content & Polish

### 9.1 Tuning & Balance — **superseded by the Full Rebalance (below)**

The original five bullets turned out to be under-scoped: an audit (2026-08-29) found the
math itself is broken, not merely mistuned. Kept here for provenance; the work now lives in
the phased plan.

- [-] Create `content/tuning.md` — **obsolete**: tuning is data, not a doc. Six tables in `content/data/tuning/`
- [-] Balance damage formula through playtesting — done by the rebalance (`CombatMath`, `roi-content simulate`)
- [-] Tune exploration event weights per depth — done (three-tier visit decay + `passive.weights`)
- [-] Tune vigor drain vs food availability — done (Phase 8E: no regen; `FoodBudget` models estate income)
- [-] Balance economy (silver sinks vs sources) — measured in `spec-economy.md`; the open half is sinks, tracked there

---

## Full Rebalance (pre-release) — started 2026-08-29

**Why:** 868,585 XP to L21 against a 175-XP best mob (≈4,963 kills); `max(1, ATK − DEF)` is
scale-free so a geared warrior takes 1 damage from the strongest mob while a fresh mage takes
28 from a boar; enemies have no crit/dodge/accuracy (always `0/0/0`); monsters drop no silver
(the audit read this as a missing faucet; Phase 8C settled it the other way — see below)
and the tavern has exactly 0% house edge; all three `testMode` flags are `true`, so every time
gate is 60× compressed.

**Decisions:** full data-driven content · full wipe at release · 3+ months to cap ·
`maxLevel = 40` · death stays harsh · slow vigor regen + food · framework + levels 1–15
authored · **content spec approved before authoring**.

**Model (calibrated, Monte-Carlo verified at 4,000 fights/cell):** DEF becomes
`min(0.70, DEF/(DEF+K_def(L)))`; crit/dodge/accuracy become ratings→percent with denominators
*derived from the item budget curve* (hand-picked ones let a stat rot — archer dodge would fall
below its L1 value by L40); per-level growth is proportional, not flat; enemies are generated
**at design time** from archetype tables (runtime generation would nullify every gear upgrade);
`xpToNext(L) = max(11.4·L^3.30, 120L)`, `mobXP(L) = 26·L^1.55·archXP` → 19.4M XP ≈ 110 days at
80% engagement; rarity budget multipliers capped at 1.45 (the drafted 2.45 gave 4.15× power).

Full plan: `~/.claude/plans/roi-session-primer-eventual-wirth.md`

- [x] **Phase 0 — Scaffolding** *(2026-08-29)* — `ROIContent` / `ROISim` / `roi-content` /
      `ROIContentTests` targets; DTOs for Item/GearStats/ItemEffect/Enemy/Recipe/Manifest;
      `ContentLoader` (readable decode errors, FNV-1a hash, never sorts), `GameData` snapshot
      holder (`nonisolated(unsafe)` + `NSLock`, keeps catalog façades synchronous),
      `GameContent`, `LocaleIndex` (uk `.m`/`.f` aware), `ContentValidator` (identity · enums ·
      references · localization · timeScale). 24 tests green. **`@_exported import` spike passed** —
      `ContentBootstrap.swift` compiles with no import of its own, so the ~315 existing catalog
      call sites need no churn. Platform stays macOS 14 (`NSLock` instead of `Mutex`).
      Provably inert: +26 lines in `Package.swift`, +6 in `configure.swift`, nothing else touched.
- [x] **Phase 1 — Exporter + first JSON** *(2026-08-29)* — `ContentExporter` + `--export-content`
      argv branch in `entrypoint.swift` (runs before `configure`, so no DB/token/network);
      `ContentMapping` gives domain⇄DTO in BOTH directions, so `toDomain()` is ready for Phase 2.
      Exported `content/data/{manifest,items,enemies,recipes,weapon_upgrades}.json` — 33 items,
      9 enemies, 12 recipes, 3 ladders. **Nothing normalized**: the `0...0` depthRange sentinel
      is exported verbatim, declaration order preserved (`pickFor` uses `filter().randomElement()`,
      so order decides seeded rolls). Three verification layers pass: **layer 0 (domain
      equivalence)**, layer 1 (canonical round-trip byte-identical), layer 2 (counts + id sets +
      order); two independent exports are byte-identical. Layer 0 was added during the audit and
      is the load-bearing one: `domain→DTO→domain→DTO→JSON` stays byte-stable even when the mapper
      never captured a field, because both directions drop it consistently. Proven by negative
      test — deleting `teachesRecipe` from the mapper (which would have silently removed all five
      recipe scrolls from the game) left layers 1 and 2 **green**; only layer 0 caught it.
      Independently cross-checked by parsing the Swift sources in Python: all 11 item fields ×
      33 items and all 10 enemy fields × 9 enemies match the JSON. `roi-content validate` on the real bundle: **0 errors, 1 warning**
      (`timeScale 60.0`, truthful — the three `testMode` flags are still on). `--strict` exits 1
      on it, as intended. 37 tests green.
      **Scope note:** `weapon_upgrades.json` was pulled forward from Phase 3 — the localization
      rules cannot be correct without it. `ItemDisplay` appends `.t<tier>` for laddered items, so
      the base `.desc` key is never resolved and all three shipped weapons legitimately lack it;
      without ladder data the validator emitted six false warnings.
- [x] **Phase 2 — Catalog façades** *(2026-08-29)* — `ContentBootstrap.load` wired into
      `configure` right after `Dotenv.configure` and BEFORE the database block (the dev-seed and
      `backfillWeaponDurability` later in the same function both touch a catalog). `ItemCatalog` /
      `EnemyCatalog` / `RecipeCatalog` are now façades over a `DomainContent` snapshot;
      **397 lines of hardcoded arrays deleted, replaced by 40 lines of routing**. `all` changed
      from `static let` to a computed property — verified no `static let` anywhere reads a catalog
      at type-init.
      **Verification layer 3 (`--content-digest`)**: field-complete record fingerprints + a seeded
      `pickFor` replay (40 depths × 200 draws). Baseline from the Swift arrays and the result from
      JSON are **identical: `545017168ce60953`**. Non-vacuous by two negative tests — reordering
      two enemies in JSON moved both halves; dropping `?? all.first` from `pickFor` left `records`
      byte-identical and moved `spawns` alone, which is exactly the class of bug record hashes
      cannot see. Plus a live façade smoke test: every recipe input/output, loot id, scroll,
      starter recipe and class starter weapon resolves through `find()`.
      `pickFor` was unified to a single implementation (the argument-free overload delegates to the
      seedable one) so the digest can never replay different logic than the game runs. The
      `?? all.first` km≥36 fallback bug is preserved deliberately — fixing it belongs to Phase 5.
      `ContentExporter` narrowed to Swift-backed catalogs only, since re-exporting a façade is
      circular. 37 tests green.
- [x] **Phase 3 — Remaining catalogs** *(2026-08-29 — 12 of 12 done)*
  - [x] **Batch A** *(2026-08-29)* — `WeaponUpgradeCatalog`, `BagCatalog`, `EstateUpgradeCatalog`
        are façades; `bags.json` + `estate_upgrades.json` exported (weapon_upgrades.json landed in
        Phase 1). **386 lines of Swift arrays deleted.** Migration digest identical across the
        flip. Cross-checked independently by parsing the pre-flip Swift arrays out of git: maxTier,
        capacities, every ladder step and `durabilityByTier` all match.
        **Digest gained an accessor replay** during the audit — the record fingerprints cover the
        DATA, but `nextStep` / `capForTier` / `durability(forTier:)` / `stats(for:tier:)` bodies
        were rewritten and nothing checked them. Verified by reverting only the three catalog files
        to HEAD and re-running the *same* digest code: identical, including out-of-range tiers.
        New validator rules: tier contiguity (`nextStep` indexes `progression[tier − 2]`, so a gap
        silently hands out the wrong upgrade), ladder-vs-`capacities` disagreement, capacity
        regression, estate level-gate regression. 42 tests green.
  - [x] **Batch B** *(2026-08-29)* — `TraderCatalog`, `TavernCatalog`, `MarketCatalog`,
        `GuildCatalog`, `ArenaCatalog` are façades; `trader.json` + `tavern.json` + `market.json`
        + `guild.json` + `arena.json` exported. **Migration digest identical across the flip
        (`9242a2c1501994ed`).** The batch was heterogeneous — 18 ordered records, 22 tuning
        scalars and one table — and each shape needed a different guarantee:
        · **Records** (trader, tavern) keep declaration order, because it is the order the player
        scrolls; layer 0 rebuilds the domain value and compares fingerprints, as the ladders do.
        · **Scalars** (market, guild, arena timings) decode as REQUIRED — never `decodeIfPresent`.
        A missing `memberCap` must fail the boot; defaulting it to 20 is precisely the silent
        balance drift this pipeline exists to prevent. Their layer 0 is encode → decode → compare
        each field against the live Swift constant, which is what catches a transposed pair that a
        self-consistent round-trip is blind to.
        · **`ArenaCatalog.leagueKey` was control flow, not data**, so the table could not be read
        off the catalog — it was hand-translated, then *proven*: the exporter replayed the shipped
        `switch` against the new table over honor −500…3000 and refused to write on any mismatch.
        The range runs wider than the digest's 0…2000 because `case ..<1000` also swallowed
        negatives, and the table's `?? first` tail has to swallow them identically.
        **28 new validator rules, every one negative-tested against a perturbed bundle:** trader arbitrage (`sell ≤ buy`
        compared per unit by cross-multiplication — the one economic invariant the shipped catalog
        held only by convention, one typo away from an unbounded silver faucet), unknown/duplicate
        listing ids, packet quantities, tavern price floor, strictly-ascending wager and stake
        ladders, market fee/lot bounds, guild name bounds and officer headroom, arena tithe range,
        K-factor, rating floor, positive timings, **sweeper-slower-than-a-turn** (warning — the
        sweeper is what enforces `turnSeconds`), league table non-empty · strictly ascending ·
        no gap above the rating floor, and league keys present in both locales. 62 tests green.
        Digest coverage re-proven non-vacuous per file: perturbing `memberCap`, a league boundary,
        `tithePercent`, trader row order, a wager tier and `listingFee` each moved it to a
        distinct value.
  - [x] **Batch C** *(2026-08-29)* — `MasterCatalog`, `PlotCatalog`, `FortuneCatalog`,
        `QuestCatalog` are façades; `master.json` + `plots.json` + `fortune.json` + `quests.json`
        exported. **Digest identical across the flip (`8053216102eceff7`).** 172 lines removed from
        the four catalogs (49 of them data literals), net −78 after the façade code. Step 1 was real work this time — the digest had no coverage yet — so it
        gained a `records` extension (22 cards × 14 effect fields, 9 jobs, 4 plot tunings, the
        Master ladder) **plus a third half, `quests`**: a seeded replay of `daily()` over 200
        users × 4 days × 3 NPCs.
        **That third half is the batch's whole point.** `daily` is
        `pool[stableHash("<uuid>:<npc>:<day>") % pool.count]`, so pool ORDER is the assignment —
        reordering silently reassigns the entire playerbase. Proven by negative test: dropping the
        day from the hash key left `records` **byte-identical** and moved `quests` alone.
        Five more negative tests pinned the pure-code accessors, which have no backing array at
        all — `icon(.mine)` ⛏→🪓, the `repairCost` coefficient 0.5→0.6, a card multiplier
        1.35→1.36 and `enchantPerLevelPoints` each moved `records`.
        **Two hand-translations, both proven before a byte was written:** `repairCostFraction`
        (the 0.5 lifted out of `repairCost` — the exporter recomputed the whole formula from the
        extracted value over 6 items × missing −5…120) and the exported pool order (replayed
        against `daily()` over 200 users × 4 days × 3 NPCs).
        **`FortuneCatalog.lookup` was a `private static let` reading `all`** — after the flip that
        would have run at type-init and trapped before `ContentBootstrap.load`. It moved into
        `DomainContent`, which is the only reason the boot survived.
        Staying in Swift on purpose: `PlotType` (persisted in `Plot.plotType`), `QuestNPC`
        (callback token + locale infix), `QuestCounter` (names the four hook sites),
        `weaponRepairCost` (`max(0, missing)` has no magic number to lift).
        **28 new validator rules, every one negative-tested**, including `master.points_short`
        (a short points table silently stops granting at the top of the ladder),
        `master.levels_not_contiguous` (`enchantStep` looks up by level, so a gap strands the
        player one short of the cap), `plot.type_missing` (a `PlotType` the file forgets is a DB
        row the game cannot describe), `fortune.unsafe_id` (the id is also a PNG filename),
        `fortune.half_wheel` (the wheel needs both sides or it is ignored entirely) and a
        cross-pool `quest` id uniqueness check. 85 tests green.
        **`ContentExporter` deleted** along with the `--export-content` branch: Phase 3 is over,
        no Swift array remains, and there is nothing left for it to export.
- [x] **Phase 4 — Tuning tables + `time.scale`** *(2026-08-30)*
  - [x] **4a — six tuning tables** — `content/data/tuning/{combat,vigor,exploration,progression,
        economy,time}.json`. ~80 constants moved out of `CombatService` / `VigorService` /
        `HealingService` / `ExplorationService` / `User` / `CharacterClass` / `WarehouseService` /
        `GearConditionService` and the six time sites. **Migration digest identical across the
        flip (`tuning a8b3c0fa99f86e3c`)**, with the three catalog halves held at their Phase 3
        values — the proof that Phase 4 moved balance numbers and nothing else.
        The digest gained a FOURTH half for exactly that reason, negative-tested five ways
        (a plain scalar, a stance modifier reachable only through an accessor, a `Set` member, a
        bare-tier weight, a `realTime` constant) — each moved `tuning` to a distinct value while
        `records` / `spawns` / `quests` held.
        `ExplorationService`'s weight-tier `switch` was extracted into `weights(forPriorVisits:)`
        **before** the flip, so the baseline was captured through the accessor and the flip was a
        plain no-op — strictly safer than batch B's hand-translate-then-prove. Its lookup is
        "exact match, otherwise the LAST row": the shipped `default:` arm swallowed NEGATIVE visit
        counts, and a "greatest row at or below" lookup would have handed them the fresh-room
        weights instead. **No exporter** — it died with Phase 3, so the JSON was hand-written;
        safe only because step 1 had already put every constant under the digest.
        **48 new validator rules**, each negative-tested: the ones that matter guard values read
        straight into an operation that TRAPS — an inverted `variance` (`ClosedRange`), a
        non-positive `eventWeightTotal` (`Int.random`), an empty warehouse table (subscript), a
        zero `maxDurabilityStart` (`MasterCatalog.repairCost` divides by it) — plus a contiguous
        revisit-tier run, weights that must sum to the total, an unknown time zone (`GameDay`
        silently falls back to UTC and moves every daily reset), and Telegram's 24 h delete floor.
        Two warnings now fire truthfully: the audit's `flee (5) > defeat (3)` gear-wear inversion,
        and the time scale. 130 tests green.
  - [x] **4b — `testMode` → `time.scale`** — the three booleans and `manifest.timeScale` are gone;
        `tuning/time.json` → `scale` is the single knob, and `schemaVersion` bumped to 2.
        **Verified no-op: all four digest halves identical across the collapse.** The flags were
        never one scale (`PlotProductionService`'s sweep was 5×, the rest 60×), which is why the
        sweeper became DERIVED — `max(minSeconds, plotInterval / divisor)` — a DB polling cadence
        rather than a game-time gate, calibrated so 3600/12 = 300 s reproduces production and the
        60 s floor reproduces test mode. `EstateController`'s `/hr` vs `/min` label now reads the
        interval instead of the deleted boolean. `time.json` splits `gameTime` (scaled) from
        `realTime` (never scaled) because Telegram's 24 h dice-delete window is a protocol
        constant: scaling it would not rebalance the tavern, it would break the sweep.
        Left at **`scale: 60`** deliberately — Phase 11 flips it to 1.0 as a one-number change.
- [x] **Phase 5 — New combat model** *(2026-08-30)* — four commits' worth of work in one:
  - [x] **5A — bestiary data** — `EnemyArchetype` + the six-archetype table in `enemies.json`;
        `Enemy` gains `level`, `archetype`, `crit`/`dodge`/`accuracy`, `silverReward`,
        `spawnWeight`. `pickFor` is weighted and returns **nil** past coverage instead of
        `all.first` — the fallback that made every encounter past km 35 a wild boar, so the
        deepest content in the game was also its easiest. `rabid_bear` extended to km 40 to close
        the hole honestly; a real gap is now a validator finding. Level = the depth an enemy
        starts appearing at, which is what gives `levelDiff` meaning. 17 validator rules.
  - [x] **5B — progression** — proportional growth (`base × (1 + rate·(L−1))`, 0.056 / 0.100 /
        0.085) replaces +5/+1/+1 on eight chosen levels. Under flat growth a warrior's dodge
        RATING rose while its PERCENT fell 5.3% → 1.4%, which reads as a bug. `maxVigor(L) =
        100 + 5L`, and Vigor **regeneration exists at all** for the first time (whole pool per
        6 h, `VigorService.regenTick`, deliberately NOT suspended during an expedition).
        *(Phase 8E deleted the regeneration entirely — and that "deliberately NOT suspended"
        is exactly why: it meant a player could stand at km 25 and wait out a full pool, so
        depth had no gate. The line stays because the reasoning is worth reading; it is
        history, not intent.)*
        `applyLevelDerivedStats` recomputes rather than accumulates, so it is idempotent and a
        startup backfill moves old rows onto the new line.
  - [x] **5C — combat model** — absorption replaces `max(1, ATK − DEF)`; crit/dodge/accuracy
        become ratings through curves whose denominators grow with level; `levelDiff`; hit band
        85 / floor 40. `maxLevel` 21 → 40 with the power-law XP curve and `mobXP` **landed as a
        pair** (the exponent is solved, not chosen). Enemy stats regenerated from the archetype
        table. Adding levels to `applyAttack` made the compiler find all nine call sites,
        including two `chipDamage` ones a text search would have missed. Enemies had passed
        literal `0/0/0` for crit/dodge/accuracy — no beast had ever landed a critical hit.
        `MitigationCurveDTO` and `RatingCurveDTO` are separate TYPES because `0.70` is a ceiling
        where `55/50/30` are scales; conflating them had already cost one wrong enemy table.
  - [x] **5D — techniques, flee, weights, passive, silver** — all three special attacks moved off
        `defenderDEFFraction = 0`, which absorption turns into a 0.44–0.59× trade (+11% damage
        against trash for +150% Vigor). Warrior → armour break for 3 rounds (worth MORE the more
        armour the target has), archer → guaranteed crit at ×2.0, mage → burn 0.35×ATK for 3
        rounds that absorption cannot touch. `WearEvent.flee` 5 → 2 (fleeing cost more than
        dying). Event weights → 5/45/40/10. Passive expeditions charge full Vigor per round, roll
        the decayed tier past the first step, and pay 70% XP / 70% silver / 100% materials — they
        had measured 53% MORE efficient than active play. **Monsters drop silver**, the game's
        first combat-side coin faucet.
        Verification: the digest's `combat model` check replays the design's published anchors on
        every run; 40 enemy values were independently re-derived from the shipped tables; total
        XP to the cap comes out at **19,437,688** against the plan's 19,437,688. 155 tests.
- [x] **Phase 6 — Rarity, sets and the item stat budget** *(2026-08-30)*
      `budget(itemLevel, slot, rarity) = slotWeight · (6.0 + 1.5·itemLevel) · rarityBudget`, with
      every stat an item carries being that budget SPENT at fixed exchange rates. One number now
      bounds a piece, and because the combat denominators were derived from this same curve, an
      item that respects its budget cannot move any stat's percentage however many items follow.
      `rarities.json` (5 tiers, ×1.00→×1.45 budget against ×1→×16 value — decoupled, because tying
      price to power makes *selling a legendary* the largest silver faucet in the game),
      `sets.json` + a second pass in `recomputeBonuses`, `Item.itemLevel`/`rarity`/`setId`, and
      **gear gains an HP stat** (sixth cached bonus + migration) without which the class armour
      profiles cannot be expressed at all.
      **Enchant is now a percentage of the item's own budget** — `1 + 4% × level`, capped at +20% —
      replacing flat points plus a class-identity stat. No flat number works: +32 DEF is 267% of a
      level-1 chest and 14% of a level-40 one.
      **Regenerated the 7 shipped items and all 3 weapon ladders from the curve**, which dissolves
      the documented T5 asymmetry: the three top weapons now spend ~100% of the same budget where
      the warrior's had carried ~15% more for no stated reason. Ladder tiers map to item levels
      1/10/20/30/40 — five rungs across forty levels, not five item levels.
      **This is the phase that made balance checkable.** `--content-digest` now builds the design's
      reference character from the budget and compares: **DEF and absorption reproduce the
      published table exactly** for all three classes (225/136/99, 38.0%/27.0%/21.2%) and ATK
      exactly for warrior and mage. The residual 4–10% HP gap is precisely the two empty accessory
      slots — 1.0 of slot weight nobody has spent yet.
      **New validator rules, each negative-tested**, including the budget overspend check (with an
      absolute rounding slack, since rounding error is a fixed number of points and a percentage
      tolerance would be far too tight at level 1), the rarity ceiling (which rejects the design
      draft's own ×2.45 legendary at 2.94× a common), a set-bonus budget cap, and ladder item
      levels that must ascend. A round-trip test caught `GearStatsDTO` silently dropping `hp` on
      encode — the Phase 1 layer-0 lesson, one field later. 176 tests.
- [x] **Phase 7 — `/reload` hot swap + `LiveReferenceCheck`** *(2026-08-30)* — `/reload` and
      `/content` in `GlobalCommandsController`, gated on `developerUsers`.
      **The whole safety story is the ORDER: parse → validate → live-check → build → install.**
      Everything that can fail happens before anything is touched and `install` is a reference
      store that cannot fail, so a refused reload leaves the running game on exactly the snapshot
      it was already serving — which is what makes this safe to run with players mid-expedition.
      `LiveReferenceCheck` is the rule that makes a hot swap safe at all: every other check asks
      whether a bundle is internally consistent, this one asks whether it is consistent with the
      game already in progress. Drop `mat.iron` while four players carry it and every one of their
      rows becomes an item the game cannot name, price, equip or sell.
      **The design listed six columns; the schema has ten.** The three additions all fail SILENTLY,
      which is worse than loudly: `combat_stance` (the player's Super does nothing),
      `quest_progress.quest_id` (a job in progress cannot be rendered) and
      `active_fortune_card_id` (a buff they paid for evaporates). `learned_recipes.recipe_id` was
      the fourth.
      Split so it is testable: the MATCHING lives in `ROIContent` (Foundation-only) and the
      queries in the main target. The failure worth catching is a category error — item ids checked
      against the bestiary would report every row as dangling, or none, and either way the rule
      would look like it was working. 9 tests, no database required.
      Not reloaded: **Lingo** (`AppState.lingo` is a `let` captured by every controller, so new
      strings still need a restart) and armed timers, which carry their deadline in the database.
      The boot path runs the same check as a warning once the database is up — it cannot refuse
      there, because content loads before the DB block and half of boot has already read the
      snapshot. Digest unchanged: Phase 7 added machinery, not content. 185 tests.
- [x] **Phase 8 — simulator + constant lock-in** *(2026-08-30)*
  - [x] **8A — the math moves into `ROISim`** — `CombatantStats`, `CombatMath` (absorption, rating
        curves, `levelDiff`, `applyAttack`, `chipDamage`, stance + special-attack modifiers, all
        generic over `RandomNumberGenerator`), `ProgressionMath`, `BudgetMath`. `CombatService` /
        `User` / `ItemBudget` / `VigorService` keep their whole public API and delegate, so there is
        ONE implementation and the report cannot drift from the game. `EquipmentSlot` moved to
        `ROIContent/Vocabulary.swift` — it had been transcribed three times (enum + two literal
        lists in the validator) and `BudgetMath` needed a fourth. **Digest `a4d825a8d728f4f8` held
        across the move**, and its `tuning` half replays `baseStats`, `xpRequiredToReach` and all
        four curves, so the refactor is proven bit-identical rather than assumed so.
  - [x] **8B — `swift run roi-content simulate`** — `EnemyGenerator` (inverts the archetype targets
        at design time), `ReferenceCharacter` (on curve and one ladder rung behind), `FightSimulator`
        (the round order copied from `CombatController.finishRound`; `.basic` = the passive
        autobattle, `.techniques` = super then specials), `Statistics`, and a report with bands:
        level invariance (means, ratios, two-sided), the tail (p90 < 100%, win rate), stalemates,
        pace to the cap, the class ±7% band on days-to-cap, and the shipped roster against its own
        archetype contract. `--strict` exits 1 on a broken band; warnings never fail. 8 new tests.
        **Results: 18 of 18 rows level-invariant** (mean HP loss ×1.01–×1.16 across levels 1–40),
        no broken bands, 8 warnings.
  - [x] **8C — act on what it found** — three changes, all measured before and after.
        · **every stance lift is a multiplier now** (schema v8): the five `*Bonus` fields are gone
          from `StanceTuningDTO`, replaced by `*Multiplier` fields that are REQUIRED on decode.
          bloodlust attack ×1.35 / defence ×1.15 / vigor ×1.5 (was ×2.0 for a bonus that had rotted
          to +5%), hawks_eye crit ×1.60 / accuracy ×1.15 / dodge ×1.15, arcane_resonance attack
          ×1.50 / defence ×1.15. The warrior's techniques went from saving 5% of a fight to 13–21%.
        · **the warrior's budget was re-spent toward offence**: weapon attack 0.72 → 0.80 (accuracy
          0.14 → 0.06, which overshot the 95% hit cap by level 40 anyway), armour defence 0.82 →
          0.78 into HP, base attack 10 → 12. **Days-to-cap spread 17% → 9%**, inside the ±7%-of-mean
          band — and the tank trade finally shows: the warrior loses 50–53% of a bar to an elite
          where the mage loses 65%.
        · **monster silver removed entirely** — `enemies.silverReward`, `archetypes.silverMultiplier`,
          `exploration.passive.silverMultiplier`, both award sites and both locale lines. Every
          faucet left is a player-facing system with a sink attached, which also closes the
          "silverReward has no curve" gap by deleting the thing that needed one.
        · **the failed-flee counter was the last `max(1, ATK − DEF)` in the game** and was dealing
          1 HP to every class at every level (0.2–1.0% of a bar), so a failed escape was free.
          Routed through `applyAttack` with `cannotMiss` and crit rating 0: now 6.1% of a bar for
          a warrior, 8–9% for an archer or mage, 9–14% against an elite, and the same percentage
          at every level. Found by reading the diff — the simulator has no flee policy.
        **Result: 18 of 18 level-invariance rows pass, 0 broken bands.** New baseline
        `583a32cb5a9d9dc7` — `records` and `tuning` moved, `spawns` and `quests` did not.
        Still open after 8C and reported by every run: two flat dodge bonuses, the mage's 93%
        win rate against an elite at level 5, and the half-strength bestiary. 8D closed the
        first two.
  - [x] **8D — the last flat lifts, the archetype floor, and the noisy gate** *(2026-08-31)* —
        schema v9. `specialDefense.shadowVeilDodgeBonus` → `shadowVeilDodgeMultiplier ×2.0` and
        `defend.archerDodgeBonus` → `archerDodgeMultiplier ×1.5`, both REQUIRED on decode.
        The values were picked on the EFFECT rather than the rating: the flat +50 was worth
        16.1 points of dodge chance at level 1 and 4.0 at the cap, and ×2.0 is worth **+9.0 pp at
        level 1 and +9.4 at level 40** — what the old bonus was worth around level 10, now worth
        that everywhere. Defend: +11.6 → +2.5 pp becomes a flat +5.3 → +5.6. The report MEASURES
        both instead of trusting them, because a multiplier only holds if the rating's
        denominator grows with the rating and the curve is the only thing that can say so.
        · **Every archetype row gained a required `minLevel`; elite and boss are 14** — the floor
        the plan specified and nothing enforced. Enemy stats are frozen at design time, so
        `enemies.json` is the only place it can break; the shipped roster already complies (one
        elite, level 25), which makes this a lock for Phase 10's generator rather than a fix.
        Negative-tested both ways plus a level-14 positive control, and applied to the `0...0`
        sentinels too — a rule with an "unless it is unreachable" clause is a rule nobody checks.
        The tail band now skips cells below the floor, so the report stopped raising findings
        against content the validator refuses; the worst shippable tail is `mage L20 vs elite —
        p90 89% HP, p99 100%, win 96.2%`.
        · **`simulate`'s default sample size 2000 → 8000**: the level-invariance band is a ±15%
        ratio of two means, and at 2000 the mage-vs-skirmisher row read ×1.16 from the same seed
        that gives ×1.13 at 8000 — so `--strict`, the gate the workflow depends on, was failing
        on noise at HEAD. The sweep costs 2.6s at 8000 against 0.7s at 2000.
        **Result: 0 broken bands, warnings 11 → 7** (the seven left are the half-strength roster).
        At equal sample size every fight number is byte-identical before and after — the
        simulator models neither Defend nor Special Defence, so the change is provably confined
        to the two techniques it does not roll. New baseline `dfe1ff8e24605e0d` — `records` and
        `tuning` moved, `spawns` and `quests` did not. 201 tests — the two beyond the floor
        rules cover the schema handshake itself, which four version bumps had leaned on with
        nothing exercising it (a v8 bundle would decode `+50` straight into a multiplier).
        **Deferred on purpose:** `zones.json` (foraging pools still in `ExplorationService`).
        Zones have to answer to the vigor rework — depth gating and the food economy are one
        question — so moving them first would mean moving them twice.

- [x] **Phase 8E — the vigor rework** *(2026-08-31)* — schema v10. **Passive Vigor
      regeneration is gone**: `regenTick`, `regenPerMinute`, `ProgressionMath.vigorRegenPerMinute`,
      the `routes.swift` call site, `progression.vigorPool.fullRegenHours` and the
      `last_vigor_tick_at` column (`RemoveVigorTick`). Reverses the plan's "slow regeneration
      plus food" on purpose: regen did NOT pause during an expedition, so a player could stand
      at km 25 and wait out a full pool — there was no depth gate, only patience. HP regen is
      untouched and still pauses in the wilderness.
      · **A wrong number, caught by building the model.** The first estimate ("a 2-slot estate
      at level 1 feeds ~540 Vigor/day") came from `PlotService`'s file header, which described
      a pre-5.3c ladder while the code four lines below read `[0,1,2,3,4,5,6]` — **tier 1 has
      no plots at all**. Header corrected; the ladder is now content
      (`estate_upgrades.json` → `plotSlotsByTier`), which is what lets the simulator read the
      same table the game grants from.
      · **`FoodBudget` replaces "one pool plus 4× regen"** as the pace model: it enumerates
      every plot layout the slots allow (84 at six slots), cooks each through any recipe whose
      inputs it produces, eats the rest raw, and keeps the best — no assumed mix. The only
      hand-picked constant left is the harvest cadence (3/day), which the report prints.
      · **Retuned to the decided pace.** The first run measured 36–40 days against the old
      51–56 — the estate was more generous than the regen. The call was to go SLOWER than the
      old number, so "3+ months" sits in the figure rather than in an assumption about
      imperfect play: farm 4/h cap 20 → **1/h cap 6**, coop 2/h cap 12 → **1/h cap 5** (forest
      and mine untouched, so building materials keep their pace). **85–93 days** as measured then,
      **78–87** since the pace moved to the densest room on 09-10, and taps fell
      from **1,211/day to 513** on the way. The `pace.too_fast` band moved 45 → 72 days with
      the model it judges.
      · **Two findings left standing on purpose.** `restore_vigor` is flat against a pool that
      grows (the best dish is 33% of a level-1 pool and 12% of a level-40 one; the Feast is 69% and
      24% since the 09-18 repricing) — the same
      defect as the stances, now in the whole economy; deferred with batch cooking to after the
      rebalance, and warned about every run. *(Batch cooking BUILT 2026-11-04 as the kitchen's «🍳 ×5» /
      «🍳 Усі (N)» — it saves taps; the flat restore still stands.)* And levels 1–3 have no estate at all, which is a
      feature: the first days are lived off the trail, and it gives the estate a reason to exist.
      · **`zones.json`** — the foraging pools left `ExplorationService.rollLoot` (two arrays and
      a nested ternary), the last content in Swift. **Proved equivalent by replaying the shipped
      arrays out of git for km 1–40: identical, including weights and ORDER** (the roll walks
      the array, so order is behaviour). Two deliberate differences: the `?? "mat.pine_lumber"`
      fallback is gone — an uncovered km now finds nothing and the validator reports the gap,
      the same lesson as `pickFor`'s `?? all.first` — and past km 40 foraging finds nothing
      where it used to hand out the deep pool forever, matching the encounter table's own
      horizon. Nine validator rules, a seeded forage replay folded into the digest's `spawns`
      half, and `pickWeighted` deleted as dead.
      **Result: 0 broken bands, 222 tests.** Baseline `abbdaa0e82efb78f` — `records`, `tuning`
      and `spawns` moved, `quests` did not.

- [x] **Phase 9 — Content specs in `content/spec/`** *(2026-08-31 → 2026-09-01, all 5 approved)* —
      the numbers are PRINTED, never typed: `roi-content spec <progression|gates|bestiary|items|sets|economy>`
      emits every table from the code that owns the maths (`ProgressionMath`, `EnemyGenerator`,
      `BudgetMath`), so a spec cannot drift from the generator it feeds. That command is also the
      seed of Phase 10's generator.
  - [x] **`spec-progression.md`** — the skeleton. Decisions: the **authored band is 1–25**, not
        the plan's 1–15 (1.3% of the climb against 12.8%, and every technique and estate gate
        lands inside it); **nothing new unlocks between 21 and 40 and that is deferred on
        purpose** — the hole is real, 78% of the XP with only stats and gear in it, but what
        fills it is better decided after the game has been played than guessed now; **past km 40
        the deep zone continues** rather than ending in a wall. It also writes down the rule the
        shipped roster always obeyed and nobody had stated: **an enemy of level N spawns from km
        N to km N+9**, so at km K a player meets levels K−9…K and depth is the difficulty dial.
        The elite floor of 14 becomes a place: no elite before km 14.
  - [x] **`spec-bestiary.md`** — decisions: **no new creatures**. Nine were proposed and turned
        down; the seven that exist are re-spread instead (boar 1, moose 4, bison 7, lynx 10,
        wolf 13, bear 16, rabid bear 22 — levels only, families and archetypes untouched). The
        spacing was searched, not chosen: all four common archetypes are now met by km 10, the
        Blight thickens with depth in the ratio (3:1 wild in the thicket, 3:3 in the old wood),
        and density goes 2.2 → 2.6 candidates per km with the gain exactly where it was needed —
        km 4–9 had one creature and now has three. **The boss stays unmembered** by decision.
        **The three zone systems were reconciled and applied**: Гущавина 1–10 / Старий ліс 11–25
        / Пуща 26–49, in `zones.json` and `lore.md` both. Cost, weighed: foraged iron and clay
        move from km 3 to km 11, so the mine plot stops being optional in the first week.
  - [x] **`spec-items.md`** — a FRAME, not a list: **no new items are authored in the
        rebalance**. `roi-content spec items` was extended to print two new tables so the
        gap is generated rather than typed, and what it printed reset the phase plan.
        **The shipped wardrobe is 7 items**: three weapons that ladder 1→40, four armour
        pieces frozen at itemLevel 1 forever, and three slots (`off_hand`, both accessories)
        with nothing in them. A fully enchanted kit is **97% of the on-curve budget at
        level 1 and 40% at level 25** — the game starts on curve and leaves it at once.
        **The finding that moved the plan:** the bestiary carries ~50% of its archetype
        contract and the player ~40% of theirs, so **the two half-strength errors have been
        cancelling**, and Phase 10 was scheduled to remove exactly one of them.
        *(Phase 10's re-spread later moved the roster to ~60% without touching a stat — a
        lower level is a lower archetype target. The decision stands; the margin is thinner.)*
        Decisions: the weapon ladder **generalises to a gear ladder** (the Forester set
        climbs the same rungs 1/10/20/30/40 — zero new items, and mechanically what "sets of
        different levels" means; `EquipmentService.nominalStats` already resolves by
        `itemId + tier` with no slot check), **built after the rebalance**; therefore
        **Phase 10 does NOT regenerate the bestiary's strength** — an amendment to the
        approved `spec-bestiary.md` §9, applied there — and the ladder and the regeneration
        land together as one correction. The uncapped `gear_multiplier` (a set could grant
        ×3.0 and validate cleanly) is **recorded, deferred to `spec-sets.md`** with the
        flat→multiplier transition, since the shipped flat bonus rots 23% → 4% across the
        band. Accessories additionally have **no class share profile** in `tuning/budget.json`,
        so they cannot be authored at all until that is a tuning decision.
  - [x] **`spec-sets.md`** — measuring the inherited fix first showed it walks into the
        defect it repairs. Two corrections to the record: **the flat bonus does NOT rot
        today** (the set never climbs, so 8.4 points against 36 is a stable 23% at every
        level — it rots only when the ladder lands), and **`gear_multiplier` scales the
        WRONG THING**: `EquipmentService.recomputeBonuses` applies it to the wearer's whole
        equipped contribution, weapon included, and the weapon is not a member of the set.
        The same ×1.05 costs **8% of the members' budget at L1 and 33% at L40** — a flat
        bonus decays, a whole-kit multiplier compounds, and both are one defect: a bonus
        measured by a denominator that is not its own. Under that reading the largest legal
        multiplier falls ×1.15 → ×1.04, so **no single value is legal for a whole lifetime**;
        scaling the members only is a constant ×1.24. Decisions: **a multiplier scales the
        set's own equipped members** (inert — no set uses the case); **the 25% cap is
        extended to multipliers**, costed `(factor − 1) × members' spent points`; **set
        strength is a LADDER whose top rung is the ceiling**, independent of the members'
        item level — and `set.forester` is rewritten as **the first and weakest rung, one
        four-piece threshold at ×1.07 = 29% of the ceiling** (not its present 23%: a starter
        outfit claiming three-quarters of the ceiling leaves later sets nowhere to climb).
        **Six-piece thresholds are unreachable** until the empty slots have items, and the
        class tilt waits for the second and third sets, where it lives in *which* set a
        player wears rather than in a new effect case. **All of it ships with the gear
        ladder, after the rebalance.** New: `roi-content spec sets`.
  - [x] **`spec-economy.md`** — the last, and its finding is not about silver.
        **The opening is Vigor-bankrupt, and an approved spec said otherwise.**
        `spec-progression.md` §3 justified levels 1–3 having no estate with "about eleven
        kills to reach level 4" — **eleven reaches level 2**. Level 4 is 788 XP = **79 boars**
        at 10 XP, and at ~16.8 Vigor a kill against 8.4 returned as meat that is **664 Vigor
        of deficit against a 105 pool**: short by six pools. The game's real answer was never
        written down — the boar is `trash` (XP ×0.4) and the only creature at km 1–3, but the
        shipped moose at level 6 from km 6 pays **418 XP** (223 after the re-spread), so the intended
        opening is **to walk deeper than is comfortable, immediately**. `spec-progression.md`
        §3 amended in place. Decided: **measure before retuning** — add a simulate band for
        levels 1–3 (the report gives pace 1→40 as an aggregate and says nothing about the one
        stretch with no estate behind it); the one-number fix (boar meat 0.70 → ~1.4) waits
        for a number the report can check.
        **Silver is a faucet with almost nothing to drain it**: mandatory spend is **1,600
        across the whole game**, quests alone pay **220/day ≈ 19,800 over 90 days**, and
        buying every material instead of gathering it costs ~21,900 — so the trader is the
        only real sink and using it is optional. Three shapes nobody chose, recorded and left
        alone: the spread is a uniform −50% on every line, **the forge adds no value in either
        direction** (10 iron = 200 to buy = 1 ingot = 200; both sell for 100 — it is inventory
        compression wearing an economy's clothes), and **the tavern has exactly a 0% house
        edge** (win pays ×2, tie refunds, two fair dice = EV zero).
        **`lootMultiplier` is wired up and multiplies QUANTITY, not chance** — chance is a
        probability and saturates (the boar's 0.8 hide would become 2.4). The fractional part
        of `quantity × multiplier` becomes a probability rather than a rounding, because at a
        base quantity of 1 rounding collapses ×0.5/×1.0/×1.2/×1.7 into 1 or 2. It lands with
        the bestiary regeneration, and **the loot tables are re-normalised to a base in the
        same pass**: the elite's 1.80 hide is already a hand-written answer to "elites drop
        more", and the multiplier would apply it twice (the printed `hide ×mult` column shows
        1.80 → 5.40). New: `roi-content spec economy`.

- [x] **Phase 10 — the level re-spread** *(2026-09-01)* — `spec-bestiary.md` §3 applied and
      nothing else: six enemies change `level`, `depth` and `xpReward`; the boar does not move;
      HP/ATK/DEF/crit/dodge are **untouched** (`spec-items.md` §3 — the roster stays
      half-strength on purpose, because the wardrobe is too). `xpReward` DID move, because it is
      solved, not authored: it was exactly `mobXP(level)` for every enemy before the change and
      is again after, read off `roi-content spec bestiary` rather than recomputed by hand
      (moose 418→223, bison 2032→1008, lynx 1390→1199, wolf 1911→1385, bear 5536→3632, rabid
      bear 12216→10020). Renamed Wild Buffalo → **Wild Bison / Зубр** in `en.json`, `uk.json`
      AND `lore.md` — the spec claimed the uk name and lore "already say" Bison and they did
      not, so the rename is three files, not one; corrected in the spec.
      **The one thing the plan did not foresee:** applying the plain N…N+9 rule to the rabid
      bear (22–31) opened a nine-km hole at km 32–40 where exploration rolls no encounter, and
      the validator refused it (`enemy.depth_gap`). Its band shipped as 25–40 precisely because
      nothing else lives out there — an exception `spec-progression.md` §4 already records — so
      the level moves to 22 and the band stays stretched to **22–40**. Filling it needs a new
      creature, which this release rules out.
      Measured after: the roster moved from **~50% to ~60% of its archetype contract with no
      stat change at all** — a lower level is a lower target, so the same HP is a larger
      fraction of it (worth knowing: it thins the cancellation `spec-items.md` §3 relies on
      without breaking it, and that spec is annotated). Density km 1–25 goes **2.24 → 2.56**
      candidates per km, all four common
      archetypes are met by km 10 (trash 1 · normal 4 · brute 7 · skirmisher 10), and km 4–9
      goes from one creature to three. Digest moved **exactly** the two predicted halves —
      `records` and `spawns`; `tuning` and `quests` held. 222 tests, `simulate --strict` 0
      broken bands.
- [ ] Phase 11 — wipe, `--strict` clean, invite-only access, Pi deployment; only the deliberate first-hour walkthrough is left
  - [x] **`WipeForRebalance`** *(2026-09-02)* — the full wipe agreed at the start of the
        rebalance. Registered **last** in `configure.swift` on purpose: it truncates every
        table the migrations above create, so anything registered after it would be wiped
        before it existed. On a fresh database it is a **no-op**, because it runs in the same
        batch as the `Create…` migrations; it bites exactly once, on a database that predates
        it.
        **Why a wipe and not a backfill:** most of the rebalance heals itself
        (`applyLevelDerivedStats` recomputes rather than accumulates, gear stats resolve out
        of the catalog by `itemId + tier`), but every STORED QUANTITY sits on a curve that
        moved — XP totals are on a ladder whose cap went 21 → 40, Vigor pools changed shape
        and stopped regenerating in 8E, and silver balances are inflated by a faucet 8C
        deleted. A session against those rows measures the hybrid, not the game.
        **The table list is explicit, and that is the point:** deleting `users` and leaning on
        the FK cascades looks tidier and is wrong — `tavern_game_messages` stores a raw
        `telegram_id` and carries no foreign key at all, so a cascade would leave it standing.
        Rather than trust the list OR the cascade, `prepare` asks `information_schema` what
        tables exist afterwards and **refuses to finish while any of them holds a row**, so a
        table added later and forgotten here fails the boot instead of quietly surviving.
        Counts are taken before the truncate and logged, because a wipe with no record of what
        it removed cannot be told from one that never ran.
        Verified statically: a wiped database is not a broken one — `User._session` creates a
        row on first contact with `routerName = "registration"`, so the playtest starts at the
        actual beginning. **Not executed yet** — it runs at the next bot launch.
  - [x] **Pre-push pass** *(2026-09-07, four commits)* — bug fixes and UX/balance work on top
        of Phase 11, none of it moving a combat or progression number.
        **Bugs:** the character screen renders one layout (`RemoveProfileStyle` drops
        `profile_style`); **HP regen is stamped at both ends of an expedition**
        (`HealingService.beginResting` / `suspendResting`) — an interaction-driven tick cannot
        observe a transition that happens while nobody is interacting, so one half healed
        nothing between coming home and the next tap and the other refunded a passive run's
        whole damage; the player is addressed by their chosen nickname, never the Telegram
        one; the level-up became its own message listing all seven level-derived stats, and
        the estate tier-up likewise. `estateLeveledUp` was deleted — it compared a field
        `grantXP` never touches, a leftover of the XP→estate design dropped 2026-06-16.
        **Copy:** 170 uk strings moved to «ви»; nine gendered `.m`/`.f` pairs collapsed
        because plural past tense is genderless; three latent gender bugs (keys with no
        variants that shipped masculine) died with them.
        **Quests:** a job is now **taken at the NPC** (`QuestProgress.accepted`) — `record`
        neither creates nor ticks an unaccepted row, and taking a job starts the count rather
        than backfilling the day; each job carries a `minLevel` filtered before the daily
        hash; rewards were halved and now ride curves (XP on the `mobXP` exponent, Vigor on
        the pool, silver 1.5%/level). Six early forage jobs authored so a level-1 board still
        offers three per NPC — new content by explicit exception. Faucet 220 flat → 78–153.
        **Naming:** the mage ladder used three nouns for one object; both ladders stay on
        посох / Staff and `locale.ladder_name_drift` warns when no word survives a ladder.
        The Master's screens rendered inventory rows through a tier-blind label.
        **New screens:** an equipment sheet under the profile's journal, and the player's
        purse on both trade screens. Digest: `records 0ff4f5c01c2c7b43` ·
        `tuning fa84304a356e65a0` · `spawns eaea309f4813dfa2` (held) ·
        `quests 30de20902006e3b9`. 234 tests.
  - [x] **Invite-only access** *(2026-09-08)* — the hardcoded `allowedUsers` array is gone.
        `allowed_users` table (`AllowedUser` / `CreateAllowedUsers`, seeded with `foundingUsers`
        and listed in `WipeForRebalance.preserved`), `AccessControl` (actor cache whose MISS
        queries the DB, so a hand-added row works on the next message), `InviteToken`
        (encrypted UNIX timestamp + HMAC tag on SHA256(bot token), 16 letters, 5 REAL minutes)
        and developer-only `/link`. The gate is in `TGDispatcher` ahead of routing, so a refused
        stranger never gets a `User` row, and it accepts the token as a `/start` payload **or**
        pasted as a bare message — live, the deep link delivered no payload at all.
  - [x] **Deployed to the Raspberry Pi** *(2026-09-09)* — pm2 app `ROI`, debug build (pm2 already
        pointed there and it reuses artifacts: 81 s vs tens of minutes), `pm2 save` so it survives
        a reboot. Exposed a Linux-only build error three months old: `fflush(stdout)` compiles on
        Darwin and fails under Glibc, where `stdout` is a mutable global Swift 6 strict
        concurrency refuses. `fflush(nil)` instead. **A green Mac build proves nothing about the
        Pi.**
  - [x] **HP regen retuned** *(2026-09-08/09)* — `healing.regenPerMinute` 5% → 20% → **10%** of
        max HP per real minute; a full rest at the estate is ten minutes. `tuning` alone moved
        each time.
  - [x] **`scale` 60 → 1.0** *(2026-09-09)* — game time is real time. Plot cycle 60 s → 1 h,
        plot sweeper 60 s → 300 s, passive runs 30/60/90 s → 30/60/90 min, a trip to the
        capital 2 s → 2 min. `validate --strict` reports **zero errors and zero warnings**
        for the first time. Two digest halves moved and both were predicted: `tuning`, and
        `records` — the latter hashes the DERIVED `PlotCatalog.intervalSeconds` on purpose,
        a guard from Phase 4b so retiring the `testMode` flag could not silently change the
        value it produced. `simulate --strict` did not move (0 broken bands, 12 warnings):
        the pace model always worked in per-hour rates, never in wall clock. The estate
        pace (78–87 days) is measurable from here on; it never was before.
  - [x] **The docs stopped being a changelog** *(2026-09-12, `1c04d6b`, no game code)* —
        `CLAUDE.md` + `Prompt.md` + the auto-memory index came to **~20,300 tokens of session
        preamble**, about 45% of it narrative the memory bank already held in a fuller version.
        One narrative existed in **three** places — `sessions.md`, `INDEX.md` and `Prompt.md`,
        thirteen topics one-to-one in the same order — which is the mechanism by which they
        drift apart. Split applied: **the doc keeps the RULE, the memory bank keeps the
        REASON.** `Prompt.md` 547 → 287 lines, `CLAUDE.md` 440 → 442 but 4.3 KB lighter,
        `INDEX.md` 165 → 45 and an index again. Preamble **20,300 → ~13,000 tokens**. Every
        "never do X" guard deliberately stayed in the repo doc, because auto-memory FILES are
        not loaded each session — only the index lines are. No deletion was accepted until
        every backticked identifier (168) and multi-digit figure (37) in the removed text was
        greped against the whole surviving corpus; one real loss surfaced and was fixed (four
        2026-09-07 commit hashes that only `Prompt.md` had mapped to their work, now in
        `sessions.md`). Seven stale records fell out of the same pass — two still documented
        the hardcoded `allowedUsers` array, `game-core.md` priced a turn-back from `createdAt`
        when that WAS the bug, the locale count was four low, and `turnBack`'s docblock argued
        against its own body. Lesson: auto-memory `feedback-docs-keep-the-rule`.
  - [x] **The same stat had two names, and gear had two stat sets** *(2026-09-11,
        reported from play)* — `accuracy` was «Влучність» on the character sheet, the
        level-up banner, the item card and the fortune effect, and «Точність» in the
        inventory and the workshop: two key families (`profile.*` / `workshop.stats.*`)
        kept in step only by hand, and the glossary listed neither of the three rating
        stats. Unified on «Влучність» — the sheet's word, and the root the whole archer
        vocabulary is built on. Auditing the gear renderers for the same class turned up
        two more: **HP was missing from four of the five**, hiding the entire Forester
        set's HP (+4/+6/+5/+3) everywhere except the shop card seen once before buying;
        and **crit was labelled `%` on four of them** though it is a rating worth 4.2% at
        level 1 and 1.35% at the cap. All five now render the same six fields in
        `GearStats` order, and the false `%` is gone from the character sheet too — every
        screen now speaks the one unit gear is priced in, so item, banner and sheet add up
        against each other. Converting the sheet to real percentages was built and then
        walked back deliberately: it breaks that arithmetic on its own, and the level-up
        banner cannot follow it in any case, because the percentage falls on **26% of
        level-ups** (93 of 351, to −0.48 points) and a celebration screen must not announce
        a loss. `CombatService.critPercent` and friends are there for when it returns —
        beside the rating, not instead of it.
  - [x] **A countdown between a minute and an hour hid its seconds** *(2026-09-11,
        reported from play)* — `Countdown.format` printed two units for hours (`2год 5хв`)
        and one for minutes, so `1хв` covered everything from 1:00 to 1:59. On a two-minute
        road that is a whole crossing of doubt, and the road is where it was noticed. The
        minutes branch now mirrors the hours branch: `1хв 22сек`, with an exact value still
        dropping its tail, so the whole-minute callers stay clean — the five-minute invite
        window is still `5хв` and the three-hour passive budget still `3год`. One formatter,
        17 call sites, no new locale keys. Only non-round durations under an hour change.
  - [x] **Turning back twice priced a two-minute road at five seconds** *(2026-09-11,
        reported from play)* — `↩️ Розвернутись` said "back to the estate — 7s", then a
        second tap said "back to the capital — 5s". `turnBack` read the walk already done
        as `now − createdAt`, which is right only for a leg that began at an endpoint: a
        turn-back row is created MID-road, so its elapsed time measures how far the player
        has come back, not how far they stand from either end. Now `travelSeconds −
        remaining`, `remaining = endsAt − now` clamped to one crossing — `endsAt` is
        anchored to a destination and a destination is always an END, so it locates any
        row. The overdue-arrival case falls out instead of being capped into place. The
        alternative the original commit explicitly rejected was the correct one; that
        reasoning is marked superseded in `sessions.md` rather than deleted. `ArenaStore`
        and `PassiveExpeditionService` read `createdAt` too and are both fine — neither
        row is ever replaced mid-flight, which is what breaks the meaning.
  - [x] **The forest was empty on the way home** *(2026-09-10, reported from play)* —
        two screenshots: three `Сліди витоптані` and three roots inside six steps. The decay
        table decayed the WRONG bucket — encounters 40 → 20 → 0 against forage 45 → 45 → 25,
        backwards in the fiction, since a beast wanders back onto a walked km and a stripped
        bush does not regrow. The walk home is ALWAYS `priorVisits == 1` by construction, so
        35% of its steps were empty-or-hurt and a DP over the 17-step return leg puts a run
        of three dead steps at **37.9% per expedition** — not bad luck, the shipped odds.
        Tier 1 → `8 / 35 / 52 / 5` (return-leg fights 3.4 → 8.8, dead steps 35% → 13%,
        P(3 in a row) → 2.9%); the fresh tier gave up half its roots into forage.
        Three consequences, none of them the ask: **(a)** tier 1 was also the whole passive
        expedition, and sharing it would have made unattended play denser in fights than
        active play (51.3% vs 45.8%) while taking its daily Vigor bill 161 → 288, past what
        a T3 estate feeds — so passive got its own required `passive.weights` row and the
        schema went **v10 → v11**, plus a `ContentDigest` line, because an unhashed knob is
        an unguarded one; **(b)** `BalanceFormatter` called the fresh tier "the CHEAPEST way
        to find a fight" and the pace a floor — no longer true, so it reads the densest tier
        and the landmark moved **85–93 → 78–87 days**; **(c)** `spec-economy.md` carried a
        hand-pasted pace table posing as generated, under a sentence claiming the
        simulator printed it — accurate until (b) moved the pace and stale the moment it
        did, with nothing able to catch it. Now dated and labelled a quote.
        `validate --strict` clean, 236 tests, `simulate --strict` 0 broken bands / 12
        warnings, 0 drifted spec blocks, and only the `tuning` digest half moved.
  - [x] **A full warehouse said the bag was empty** *(2026-09-10, reported from play)* —
        `📦 Виклати все` answered a refusal with "У сумці немає речей цього типу" while the
        bag was visibly full: `depositAll` returned a bare count, and zero reads as both
        "nothing of this type" and "no room for any of it". It returns
        `DepositAllResult` now — moved · cappedOut · used · cap — and the handler names the
        cap with its numbers. A PARTIAL bulk deposit gets its own line too, because "moved
        7" while the rest stays in the bag is the same silence one step smaller. Two locale
        keys per language. The audit found the same lie one case over — an unequipped tiered
        weapon is listed on the screen but never movable — so the refusal names that too,
        reusing the existing `not_transferable` line. The single `+1` and `✏️ N` paths were
        already correct.
  - [x] **Turn back on the road** *(2026-09-10)* — a trip could only be waited out.
        `↩️ Розвернутись` now takes the Explore slot in the nav keyboard for as long as
        the road lasts, which is free real estate: Explore is refused mid-trip anyway
        (`guardedByTravel`), and it dodges Telegram's one-markup-per-message rule that
        would otherwise force the trip messages to choose between inline buttons and the
        nav keyboard. Walking back costs exactly what has been walked — measured from
        `createdAt`, not `travelSeconds − remaining`, since after the first turn the leg
        is no longer a full crossing — and capped at one crossing so a trip left overdue
        by a restart cannot price hours. `TravelService.turnBack` REPLACES the row rather
        than editing it: `begin` inserts a new id and `arriveIfStillScheduled` looks its
        trip up by id, so the task asleep on the old clock wakes, finds nothing and
        returns. Turns are symmetric (the button rides every leg; each turn costs only
        that leg, so oscillating converges rather than explodes). Keyboard state is
        passed into the builder, never looked up — `generateControllerKB` is synchronous
        with no database — and the three async entry points that can land
        mid-trip ask (`showMainMenu`, `/menu`, the restart broadcast); anything colder
        self-heals on the next Estate or Capital tap.
  - [x] **Resting is a place** *(2026-09-10)* — HP regenerated while the player walked to
        the capital and while they stood in it, because `HealingService` only ever checked
        for an `ExplorationState` row. `canRest(_:inExpedition:onTheRoad:)` now names all
        three suspensions — wilderness, road, capital — and the road needs its own check
        since `location` is not flipped until arrival. Away from the estate the clock is
        cleared rather than skipped; `TravelService.start` stamps the departure;
        `RestNotificationService` applies the same rule (one bulk `TravelState` query beside
        the expedition one) so it cannot heal or announce a player it should leave alone.
        Potions stay the away-from-home heal. No content moved.
  - [x] **Leaderboards in the journal** *(2026-09-12)* — four all-time boards reached from
        the quest journal: ⚔️ level · 🎖 arena honor · 🌲 deepest km · 🚶 total km walked, as
        tabs that redraw one message through `editScreen`. Shaped by the audit finding that
        **the game stored no cumulative counter at all**, and that a depth record could never
        have been recovered — it lived only in `exploration_state.steps_deep`, deleted when
        the expedition ends. So `deepest_km` / `total_km_walked` join `users`
        (`AddWalkCounters` + four indexes), written only by `User.recordWalk(toKm:)` from the
        `rollStep` funnel every kind of step shares, plus `handleHomeReached` for the last
        stride that rolls no event. The way home counts on purpose; excluding it would make
        🚶 a copy of 🌲. Ranks tie-share on the board's own metric — the tiebreak orders the
        display only — and a view costs two queries however many players there are. Top 10
        plus the viewer's row, suppressed when already listed; unranked and empty states have
        their own copy. `Leaderboard` in code, «Рейтинги» on screen. All-time is the first
        period, not the only one. Not a content-schema bump; all four digest halves held.
        16 keys × 2 locales. **Deployed 2026-09-12 19:43** — Linux build 64.4 s, migration
        prepared cleanly, columns + four indexes confirmed in the database, zero NULLs.
        **The pre-commit audit then found the 🎖 board already existed**: `ArenaController`
        had rendered the same honor ladder since Phase 8.3 with `var rank = 1` (no
        tie-sharing) and a `User.find` per row, so equal honor read 1st/2nd there and shared
        🥇 in the journal — one ladder, two screens, two answers. The Arena now renders
        `LeaderboardService.view(.honor,…)` and `ArenaProfile.leaderboard(limit:)` is
        deleted. Three smaller audit fixes went with it: a doc comment that had swallowed
        `estateLevel`'s, a viewer row queried separately even when already on the page, and
        an unread `LeaderboardView.board`.
  - [x] **The Mine runs on one clock, and says out loud that it holds iron**
        *(2026-09-15, asked for after reading the plot screens)* — iron was 1/hr against
        pebble's 8, capped at 20 against 40, so the two streams that share one
        `lastHarvestedAt` filled in **5 h and 20 h**. The cap was therefore unreachable
        without loss: iron accrues at a flat rate whatever the cadence, so harvesting on
        the pebble clock yielded the same 20 iron per 20 h as idling for it — and four
        times the pebble. Reaching the iron cap was never anything but a mistake. Now
        **2/hr (8 ÷ 4) capped at 10**, so both fill at exactly **5 h**, iron output per
        pebble-clock cycle doubles (5 → 10), and a full Mine is exactly one
        `recipe.iron_ingot` (10 → 1). **The picker names the second stream** — a line built
        from `bonusOutput`, so any future two-stream plot gets it free and it cannot drift
        from the JSON; a player used to choose the Mine knowing half of what it makes.
        **The ready notification lists both**, with the bonus read from the LIVE accumulator
        rather than its cap, so a future slower bonus is not over-reported. Three copy
        defects went with it: **`cap` was an English literal** inside a Ukrainian sentence
        (now `estate.plot.capacity_label` — «єм» / "cap", and «8/год» instead of «8 /год»);
        **«заповнена» was hardcoded feminine** though the same template serves Курник (now
        `plot.type.<type>.gender` in uk only, with `.m`/`.f` variants); and **«40 Річкова
        галька готові»** was a nominative where the count needed a case — rephrased so the
        name is a list label, the shape `formatYields` already uses, which is the
        "phrase around the noun" half of the rule rather than a declension table for the
        whole catalogue. The suffix rule moved onto `Lingo.localize(_:agreeingWith:)` and
        `ItemDisplay` now wraps it: plots were the second kind of noun to need it and will
        not be the last. Validator gained `locale.plot_gender_missing` / `_invalid`,
        mirroring the item rule, **negative-tested by hand** (key removed → warning; «ж» →
        error, `--strict` exit 1) and locked in by two tests. `validate --strict` 0/0
        (hash `15782bee` → `b1a1af00`), **248 tests** (246 + 2); digest `records
        bef20549a700d5e0 → a5eca6451d8f6236`, `tuning` / `spawns` / `quests` byte-identical
        — exactly the two plot numbers moved.
        **Then the lore stopped being dead copy.** All five `plot.type.<t>.desc` blurbs are
        written, translated and required by the validator, and exactly one was rendered:
        the Training Ground's, because `descriptionKey` was read only in the branch for
        plots that produce NOTHING. The picker now prints the blurb for every type (the
        Training Ground's moved off its own line onto the shared one), and the Mine's gained
        the iron it never mentioned — «Кар'єр на березі: галька для фундаменту і стін, і час
        від часу кайло дзвенить об залізо», with no number in the prose, where drift lives.
        **Every claimed slot got a card.** A tap used to open the "where?" prompt, or — on
        an empty plot — a toast that vanished, so the screen a player visits daily never
        said what the plot was. The card carries the name, the lore and every stream against
        its own ceiling, and the two destinations ride ON it rather than behind it, so a
        harvest is still slot → where. They are hidden when there is nothing to send
        anywhere, and the way back reads «🔙 До ділянок». `estate.plot.harvest.where_prompt`
        and `…button.cancel` lost their last reader and were deleted from both locales;
        `alert.harvest_empty` stays, it still serves the race where a harvest finds the plot
        already taken. One defect caught in review: the card's text and its keyboard each
        called `Date()`, so a tick landing between them would print 0 under a button
        offering to collect it — one `now` is passed to both now, and the sweeper hands its
        own `now` to the notification for the same reason. **Not deployed** (a content
        change AND new locale keys, so `/reload` alone will not do it).
  - [x] **The depth board banks on arrival, and the forest lost its back door**
        *(2026-09-15, reported from play)* — 🌲 Глибина counted kilometres from expeditions
        nobody came back from, while its own subtitle read «Найглибша миля, куди ви заходили —
        **і поверталися**». Both halves were deliberate, which is why it survived:
        `rollStep` raised the record the moment a step was paid for, and `User.swift` said so
        outright — *"`deepestKm` is a RECORD and never decreases, not even on death: the walk
        happened"*. Two decisions made months apart, contradicting each other; the user kept
        the words. `deepestKm` is now banked by `User.bankDepth(_:)` ONLY at the manor —
        `handleHomeReached` and the passive report's surviving branch — from
        `ExplorationState.maxDepthKm`, because `stepsDeep` counts back down on the way home
        and the run's deepest km is gone by the time the player reaches the door. The mark is
        raised by **`ExplorationState.moveTo(km:)`**, the one funnel every depth change goes
        through (step out, step back, the passive walk, the flee that pushes you back a km);
        `rollStep` never sees the state row, so putting it there would have meant three
        callers each remembering it. `totalKmWalked` still rises per step through
        `recordStep()` — its own board was honest about a fatal walk all along.
        **The escape hatch had to close, on two screens.** `/start` (and a stray Cancel)
        force-ended an expedition from any depth with the bag intact, and
        `CombatController.onStart` deleted the expedition row outright — so banking at the
        door would have made `/start` the cheapest way to bank a record, and closing only the
        walk screen would have moved the loophole one screen in (poke a beast, then `/start`).
        Both re-render now — the walk via `showExploration`, the fight via `showCombat`, the
        way `guardInCombat` already did — which is **strictly better for the case the hatch
        existed for**: a lost or stale keyboard is what a redraw fixes. The one exit left is a
        fight whose enemy id no longer resolves, which ends the expedition rather than
        trapping the player. One trap caught on the way: in the passive path the only
        `saveAndCache` after finalization is guarded by `if xpResult.xpAwarded > 0`, so a
        quiet run that killed nothing would have banked the record in memory and dropped it —
        the bank persists itself. **The board was zeroed once** (`ResetDeepestKm`, on the
        user's call after the concern was raised): the column changed what it MEASURES, so
        old and new values cannot share a ladder — `total_km_walked` was left standing, and
        that is the test. `LeaderboardService` filters `metric > 0`, so 🌲 reads «Поки
        порожньо» until somebody walks out and back; `leaderboard.unranked.depth` reworded to
        «Ви ще не поверталися з лісу», 1 key × 2 locales. Two migrations —
        `AddExplorationMaxDepth` (schema) and `ResetDeepestKm` (data, throws rather than
        skipping on a non-SQL driver, `WipeForRebalance`'s reasoning). Build clean, `validate
        --strict` 0/0, 246 tests, digest untouched. **Not deployed.**
  - [x] **The Master repairs a row, not a loadout** *(2026-09-15, reported by a tester)* —
        two screenshots a minute apart differed by exactly one button: «🏹 Перетягнути
        тятиву · 0/100» was absent while the bow lay in the bag and present once it was
        worn. `editToMasterRepair` listed armour through `ownedArmorRows` — every owned row,
        worn or not — but looked the WEAPON up by its slot, so an unequipped weapon dropped
        off the repair list with nothing said while the four forester pieces at 0/17 · 0/21 ·
        0/19 · 0/20 stayed listed throughout. `MasterService.repair` never had the
        restriction: it repairs any row the player owns, so only the SCREEN was broken and
        the workaround (put it back on, then repair) was one the player had no way to guess.
        One query over `GearConditionService.durableSlots` now, armour first then weapons;
        the class-flavoured verb («Нагострити меч») still addresses the weapon IN HAND, while
        a spare in the bag is named through `itemLabel(_:tier:)` with the ROW's tier, per
        `feedback-ladder-names-one-noun`. The title said «⚒️ Ремонт броні» while repairing
        weapons too — «⚒️ Ремонт спорядження» / "⚒️ Repair gear", 1 key × 2 locales, so it
        needs a restart rather than a `/reload`. Build clean, `validate --strict` 0/0, 246
        tests. **Not deployed.**
  - [x] **Gear state travels with the unit** *(2026-09-15, found while reading the durability
        system for the report above)* — `WarehouseEntry` carried only `item_id` + `quantity`,
        and a deposit DELETES the backpack row while a withdraw CREATES a new one through
        `InventoryEntry.add`, whose `init` stamps tier 1, 30/30 and enchant 0. So storing a
        worn piece and taking it back was a **free full repair that also restored the shaved
        maximum** — undoing `repairMaxShave`, the one mechanic that makes armour wear out at
        all, and walking around the Master's silver sink — while **burning the enchant
        without a word**. The tester's boots at 0/17 would have come back 30/30 for nothing.
        `GearState` (tier · durability · maxDurability · enchantLevel) is now a value both
        tables carry and every row-creating path takes as `carrying:`; four columns on
        `warehouse` via `AddWarehouseGearState`, defaulting to exactly what a withdraw was
        already handing back, so nothing a player is holding changes value. all three paths that
        PICK a row — `withdraw`, `deposit`, `depositAll` — take the OLDEST one now that WHICH
        instance moves is observable (none of the three had a `sort`), and the two N-flows
        route non-stackables through the per-row path
        instead of the by-id bulk transfer, which would have handed back N fresh pieces.
        `TradeService` never had the bug — it reassigns the row's owner instead of
        re-creating it — and the Market cannot have it: it takes stackables only. The
        weapon's storage ban stays, but it is now the design rule it always also was rather
        than a fence around a missing column, and three comments claiming the latter were
        corrected. Build clean, `validate --strict` 0/0 (hash `15782bee`, unchanged — no
        content touched), **246 tests**; all four digest halves untouched. Not unit-tested:
        `Tests/ROIContentTests` has no Fluent in its graph by design, so this is checked by
        walking it. **A DB migration, so it ships with the binary. Not deployed.**
  - [x] **The escape has a ceiling** *(2026-09-15, on a player report)* — a player pressed
        Flee seven times, never got away and was killed. It was the probability, for one
        class: the roll is flat and per class (warrior 40 / archer 70 / mage 90) with no
        level, enemy or depth input, so seven failures is **2.80% for a warrior — one fight
        in 36** — against 0.022% for an archer and 0.00001% for a mage. What made it lethal
        is that a failed escape is not a free round: 3 Vigor plus a `cannotMiss` counter
        with the player's DEF HALVED and nothing dealt back, which is **43–51% more damage
        than an ordinary enemy counter** for a warrior and 69–77% for an archer. A level-10
        player in a full on-curve kit pays 6.3% of the bar per failure to a rabid lynx and
        **16.3% to the level-22 rabid bear — death in exactly seven**. Fix is a CEILING, not
        a bigger chance: `combat.json` → `flee.maxFailures = 4`, so the attempt after four
        failures is granted without a roll, to every class at every level against every
        enemy. It cuts the tail and barely moves the mean — warrior attempts 2.50 → 2.31,
        archer and mage unchanged to two decimals; 12.96% of warrior escapes now end on the
        guaranteed try. The class chances were left alone deliberately (they are the class
        fantasy) and so was the backstab (Phase 8C rebuilt it from a free 1 HP on purpose).
        Counter is per FIGHT — `ExplorationState.combat_flee_fails`, 0 on `beginCombat`,
        cleared on `endCombat`; per expedition it would be a resource the player spends
        rather than a floor under one bad run. The roll went into
        `CombatMath.fleeSucceeds(chance:priorFailures:rules:using:)` even though the
        simulator has no flee policy, because a roll and its ceiling are one rule and the
        second copy forgets the ceiling; `CombatRules` carries `fleeMaxFailures` as a
        scalar, since that struct is copied per swing and promises it holds no arrays.
        **Content schema v11 → v12** (`flee` became a section: `byClass` + `maxFailures`).
        One migration, `AddCombatFleeFails`. `validate --strict` 0/0 (hash `93923ad1` →
        `15782bee`), `simulate --strict` exit 0 with the same 12 warnings, **246 tests**
        (242 + 4: the ceiling holds over 500 seeds at a 1% chance, a 0 ceiling escapes
        first try, the roll still decides below the ceiling, and a negative ceiling is a
        validator error). Digest: `tuning` moved, `records` / `spawns` / `quests`
        byte-identical. No new copy — the ceiling reads as luck on the fifth try, which is
        the obvious follow-up. **Not deployed.**
  - [x] **Coins on the ground** *(2026-09-15)* — a fifth step event paying **2 / 5 / 10 /
        20 silver**, credited on the spot. **Not monster silver**: `feedback-no-monster-silver`
        closes coin drops from kills, and this is a find on a STEP — no tie to what was
        killed, no per-creature curve, unfarmable by picking soft enemies; hanging it off a
        victory would have been the deleted mechanic renamed. Denominations are a RULE, not
        four chosen numbers: weights **10 : 4 : 2 : 1** are `1/amount` scaled to integers,
        so chance is inversely proportional to the find and every denomination contributes
        the same expected silver (1.18 each, 4.71 a find). Frequency **2 of 100, taken from
        `loot`** in every row including passive — one step in fifty pays, a twenty turns up
        once every 850 km, ≈94 silver per 1000 km against quest income of 96–152 a day.
        Depth deliberately does not enter. Two traps caught before shipping: 🪙 is U+1FA99
        and sits immediately before the amount, the exact case where Lingo drops the
        following `%{}` — both coins pass as interpolation values and it was **rendered
        through real Lingo to prove it**; and Ukrainian needs three noun forms with the
        11–14 band checked first, so `UkrainianPlural` moved to `ROIContent` where tests
        reach it (the shipped 2/5/10/20 never touch the trap, so it would have waited for
        the first eleven). Five validator rules, each negative-tested. Cost: the 2 weight
        left `loot`, so km 1 went −647 → −665 Vigor and km 7 −11 → −13, and
        `opening.vigor_bankrupt` reads 13 rather than 11. It makes the ~20,000 silver
        surplus worse and ships anyway, sized low, on the user's call. `validate --strict`
        0/0, `simulate --strict` exit 0, 242 tests; digest `tuning` moved and nothing else.
        Design record: `spec-economy.md` §4b. **Not deployed.**
  - [x] **Mob XP halved** *(2026-09-14, on live-database evidence)* — the user reported
        players levelling too fast and asked for options, mob XP only. The rows settled it:
        the archer was **level 24, estate T7, km 41, in 5.94 days** — 2,296,342 XP at
        **386,590 a day**, 3.9 levels a day, which reaches the cap in ~50 days against a
        design asking for 90+. `quest_progress` settled which lever could work: the
        **warrior reached level 13 with zero claimed jobs**, and the archer's 17 jobs are
        ≈51k against 2.3M — so kills are **95–100%** of everything earned.
        `mobXP.coefficient` **26.0 → 13.0** and every `xpReward` rebaked with it (10→5,
        34→17, 76→38, 223→110, 1008→500, 1199→600, 1385→690, 3632→1800, 10020→5000),
        solved then **rounded to two significant figures** — a documented step recorded on
        `Enemy.xpReward`, not a hand-edit. **Both halves are required**: the game never
        reads the coefficient, it reads `xpReward` from `enemies.json`, so changing one
        alone either moves nothing for the player or strands the next authored creature on
        the old scale. The exponent was left alone on purpose — `questReward` rides it —
        and the `quests` digest half came out byte-identical, which is the constraint
        proving itself. Pace to the cap 83/79 → **173/167 days**; c=11 was measured and
        trips `pace.too_slow`, so half is the most the design tolerates. The cost the
        report named on its own: the opening finding changed from
        `opening.shallow_is_bankrupt` to **`opening.vigor_bankrupt`** — no depth is now
        both survivable and profitable before the estate exists, because XP and Vigor are
        one currency at one remove. `validate --strict` 0/0, `simulate --strict` exit 0,
        12 warnings, 236 tests; digest `records` + `tuning` moved, `spawns` + `quests` held.
        **Not deployed.**
  - [x] **Bestiary tier 1** *(2026-09-14)* — first content added since the rebalance shipped,
        and the start of a tier-by-tier fill. 🐍 `enemy.wild_viper` L1 `trash` and 🦅
        `enemy.wild_eagle` L1 `skirmisher` (km 1–10, **no loot by decision**); 🐗
        `enemy.wild_boar` L1 `trash` → **L2 `normal`** (km 2–11, stats regenerated from the
        contract: HP 34→88, DEF 6→16, XP 10→76); 🫎 `enemy.wild_moose` HP **73→114** so a
        level-2 boar is not tankier than a level-4 moose. **The XP ladder was the ask, and
        XP has exactly two inputs** — `round(26 · level^1.55 · archetype.xpMultiplier)`, with
        HP and ATK nowhere in it — so the first step fell from **×22.3 to ×3.4**
        (`10 → 34 → 76 → 223`) by choosing levels and archetypes, not by editing a stat.
        Km 1 reaches level 4 in 53.4 kills instead of 92.2. **Tier 1 sits on its own stat
        recipe — HP 100% of contract, ATK 65%** — because `gear.rusty_sword` IS the budget's
        main_hand at itemLevel 1, so a real level-1 player's attack is on curve and only the
        armour is missing (DEF 12 vs the reference's 30.9); a full-contract mob would cost
        them 1.5× their archetype's share of the bar. `content.roster_off_curve` warns on
        those four ATKs permanently and that is the intended state. Two accepted prices,
        both measured in a sandbox before anything was written: km 1 drops no food at all,
        and a level-1 creature spawns across km 1–10 so it drags that band's average XP down
        — the opening ledger's km 4 fell +44 → +3, km 7 +66 → +45. **That recurs on every
        tier added below an existing one.** Two unrelated defects fixed in the same pass:
        `exploration.outcome.encounter.lost` was masculine past tense («Скажена рись
        **прорвав** ваш захист», wrong since the lynx shipped) and is now present tense, and
        `SpecTables.economy` hardcoded `enemy.wild_boar` under prose reading "the pure-boar
        path at km 1–3" — it looks the creature up now and names none. `validate --strict`
        0/0, `simulate --strict` exit 0 (0 broken bands, 12 → 14 warnings), 236 tests;
        digest `records` and `spawns` moved, `tuning` and `quests` byte-identical. Spec
        amended, not contradicted: `spec-bestiary.md` §3 and §8. **Not committed, not
        deployed.**
  - [x] **The rest of the roster, re-solved** *(2026-09-14, same pass)* — putting tier 1
        on its contract made the other five measurable against it, and **danger was
        collapsing with depth**: bison 45% of its archetype's contracted cost, lynx **21%**,
        wolf 33%, bear 33%, rabid bear **26%**, against tier 1's 54–61%, with a 100% win
        rate against all nine. A level-10 lynx cost the same 6% of the bar as a level-1
        viper, and the level-1 eagle (17%) was more dangerous than the level-22 **elite**
        (16%, contract 62%). Re-solved: bison 121/13 → **138/15**, lynx 75/14 → **109/20**,
        wolf 124/12 → **156/15**, bear 183/17 → **216/20**, rabid bear 240/23 → **319/30**,
        with DEF/crit/dodge off the Phase-10 freeze (the bison had been absorbing like a
        level-11 creature, the bear like a level-21 one) — plus the moose, whose DEF 24 →
        **20** / crit 8 → **7** / dodge 4 → **3** was the last pre-re-spread curve in the
        file and was inconsistent with its own 114 HP, which the generator solves against
        DEF 20. Levels, archetypes, km bands, loot
        and XP untouched. **The figures are 65–78% of contract, not 100%, which is why this
        did not need the gear ladder** — `project-post-rebalance-package` blocks
        "regeneration" because regenerating to 100% doubles every enemy against a player who
        did not move, and solving against the wardrobe that exists (40–53% of the on-curve
        kit) is a third option: +14…+45%, not ×2. Verified on contract against that
        wardrobe: 7.0 rnd/43%, 4.0/29%, 5.0/25%, 7.0/42%, 8.0/62%. **Provisional** — the
        gear ladder would require re-solving. The price is in the ledger's WIN column, not
        its Vigor column: km 10 fell 95% → 88%, km 13 66% → 46%, km 17 34% → 8%; the
        cheapest depth a level 1–3 player can hold moved **km 10 → km 7**. `simulate
        --strict` exit 0, `roster_off_curve` 9 → 7, total warnings back to **12** — the
        count before any of this. What stats could not fix, and tier 2 will have to: the XP
        ladder's biggest step is now **×4.5 between the moose (L4) and the bison (L7)**, the
        level gap 16 → 22 is the widest in the game, and density falls from 6 candidates at
        km 10 to 2 at km 20.
  - [x] **Bestiary tier 2** *(2026-10-02, `f03d502`, committed, deployed 2026-10-06 21:39)* — the
        owner's own design, recovered from a lost session's transcript.

        **What it is.** Fourteen creatures numbered in order, five of them new from
        Ukrainian lore: Скажена лисиця, Олень-рогач, Вепр-сікач, Тур, Скажена зграя.
        - The number is the level (from №5 the number + 1 since 2026-10-30, `spec-bestiary.md` §14), and the band is km 3N−3…3N+1. The rabid bear is stretched
          to km 49, the owner's choice over an empty km 44–49.
        - XP comes from the number alone: every archetype `xpMultiplier` is 1.0.
        - **The XP level-gap penalty is off** (`xpLevelDiff.perLevel` 0; back since 2026-12-25, milder — `spec-bestiary.md` §17), because a creature's
          number is a depth rung, not a player level. The damage shift `levelDiff` is kept.
        - The validator guard that forbade a zero penalty became `enemy.xp_falls_with_depth`.

        **How it was measured.** An expedition model that walks every trip from the manor,
        built because `simulate`'s pace cannot see depth. Days to L40:
        - penalty kept: a wall, ~3,070;
        - no comparison at all: 811;
        - **shipped: 399**;
        - real gear with the authored lines: 392, against today's 598.

        **The stat lines.** The tier-1 recipe for №1–4; for №5+ the reconstructed 09-14
        wardrobe method, solving against the reference kit scaled to the obtainable share.

        **Also in the change.** The four oblique-case enemy-name lines were rewritten in the
        owner's wording. Five stale code comments and the `SimulatorTests` fixture were fixed
        by the audit.

        **Verified.** `validate --strict` 0/0; `simulate --strict` 0 broken bands, 18 warnings
        (+6 `roster_off_curve`); the opening finding is back to `opening.shallow_is_bankrupt`;
        324 tests; `records` / `tuning` / `spawns` moved.

        Spec `spec-bestiary.md` §10, research `.memory/rebalance.md`. Next: the
        estate-scaling spec, decided at +10% HP/ATK per estate tier, strength only — done
        2026-10-03 as `4be2758`, the next entry.
  - [x] **Creature strength follows the estate tier** *(2026-10-03, `4be2758`, deployed
        2026-10-06 21:39)* — the owner's 10-02 decision, specified as `spec-bestiary.md` §11 and shown
        before any code.

        **What it is.** A spawnable creature fights with HP and ATK ×
        `1 + 0.1·(estate tier − 1)`: ×1.0 at T1, ×1.6 at T7. The knob is
        `tuning/combat.json` → `estateScaling.perTier`, and the content schema went to v15.
        - XP, loot, DEF, the ratings and the level stay as authored, so `levelDiff` still
          makes an outgrown creature cheap.
        - The dummy and the dog never scale.
        - No screen announces it, on the owner's word.

        **Where it lives.**
        - One formula and one rounding: `CombatMath.scaled(_:forEstateTier:spec:)`.
        - One façade: `Enemy.scaled(forEstateTier:)`.
        - Two funnels: `rollEncounter`, and `ExplorationState.combatEnemy(for:)`, which
          replaced five bare `EnemyCatalog.find` calls.
        - `fight_log.estate_level`, added by the `AddFightLogEstateLevel` migration.

        **Verified.**
        - 336 tests; `validate --strict` 0/0; `simulate --strict` 0 broken bands and 18
          warnings, with pace 167.0 / 159.6 / 150.9 days, up from 125.5 / 120.9 / 113.8;
        - `tuning` alone moved; every new checker was negative-tested;
        - the harness rebuilt against the repo reproduced the 10-02 fight table byte for byte,
          giving L40 in 477 days against 392 unscaled.

        Against today's live roster it is slower up to L30. Research: `.memory/rebalance.md`.
  - [x] **The 🪙 Багатство board** *(2026-10-17, `8320b92`, Swift + locales, deployed 2026-10-17 17:40)* — the
        owner: «Хочу додати рейтинг за багатством». A mockup on the live purses and four picks: the
        purse as it stands (`users.silver`), an empty purse unlisted, the tab on a row of its own,
        and **places only** — other players' sums are never shown, the viewer's own row keeps
        theirs (`showsOthersValues`). Paged like the rest; every live page matched Postgres `rank()`.
  - [x] **A Telegram name escaped in the registration welcome** *(2026-10-17, `fb72d0d`, Swift only,
        deployed 2026-10-17 17:40)* — nine `can't parse entities: Unsupported start tag "🌷rilenx🌷"` in the log:
        the welcome printed the first name «<🌷RILENX🌷>» raw under HTML, Telegram refused it, and the
        throw skipped the language picker, so the account sat on step 0 through nine `/start`s. The
        name goes through `TelegramHTML.escaped` (ROIContent; the `/reload` echo delegates to it) +
        3 tests (437), the escape order mutation-tested.
  - [x] **The leaderboard pages** *(2026-10-17, `1f0ca8b`, Swift only, deployed 2026-10-17 17:40)* — the owner:
        «Зроби так щоб у рейтингу можна булу перелистувати сторінки тта дивитись більшше ніж на 10
        гравців». A mockup on the live board first, then three picks (all the recommended ones):
        the arrows wrap round, «2/4» only says where you are, ten a page. The page row «◀️ N/M ▶️»
        sits under the tabs only when a board has two pages or more; the viewer's line stays under
        the rule on every page they are not on. A page's first rank is COUNTED (strictly better +
        1): two level-8 players shared 10th across the first edge, so page 2 opens «10.». Every
        sort ends on the row id. `LeaderboardPaging` (ROIContent) + 6 tests (434); every page of
        all four live boards matched Postgres `rank()`. The Arena's «Найкращі бійці» stays page 1.
  - [x] **The 🏕 Expedition walks there and back** *(2026-10-12, `fac8d5f`, content + Swift,
        deployed 2026-10-13 18:54)* — the owner's report: the governor «телепортує додому після максимального км». The
        run walked km 1 → 17 and was home the moment its last step ended (the road back free, the 17
        km banked on 🌲 Глибина), ran one step short of its label (`derivedStepCount` floored 89.99
        minutes) and never turned back. Four quizzes chose the rebuild:
        - half the strides out and half home, the last one the door; a 3-minute stride
          (`unitsPerStep` 5 → 3: 30/60/90 min = 5/10/15 km);
        - turning below 50% HP (`passive.retreatBelowHpPercent`), or when the Vigor only covers the
          road home and nothing is left to eat;
        - eating any food in the bag only when needed, the smallest first and a taken job's food
          last; the bag locked while he is out (look, change nothing); no minutes refunded on an
          early return;
        - the depth on the picker, 📍 on the waiting screen, and in the report the food eaten, an
          early turn and a death's losses.
        `PassiveRoute` (ROISim) holds the rules, with 10 tests; the route is stamped on the running
        report, and a run started before the rework resumes on its own plan and walks home. Content
        schema **v23**: the old binary refuses this content, a `/reload` included.
  - [-] **Eating several units at once** *(2026-10-12)* — a players' proposal («з'їсти одразу багато
        ягідок/горішків одним махом»), built as the owner's variant A («Скільки … з'їсти?», typed,
        stopping where a unit restores nothing) and **rolled back by the owner the same day, before it
        was committed**. One tap still eats one unit in both bags. Do not rebuild it without asking.
  - [x] **The silver line on every question that spends silver** *(2026-10-11, `ed01b79`, Swift only,
        deployed 2026-10-13 18:54)* — a players' proposal, the Master's repair confirm as the screenshot: «було б
        зручніше, якби показувало скільки гравець має золота». The Master's repair and buy confirms,
        the market's lot confirm and the fortune teller's «Відчарувати» each replaced a screen that
        carried the balance and quoted a price with none. Each now ends with «✅/❌ 🪙 Срібло
        (є/треба)», the line the Master's enchant and lesson cards already printed; the owner picked
        that format and all four places. `RequirementLine.silver` is now the one builder of all nine
        silver lines, the five old ones moved onto it with their output unchanged. Rendered on the
        real code: the longest caption 284 UTF-16 (buying the jerkin), the market's text 349.
  - [x] **A broken piece no longer counts toward its set** *(2026-10-11, `37a0ebc`, Swift only,
        deployed 2026-10-13 18:54)* — the owner's question «Зламана броня дає якийсь + до статів?» found it: armour at
        0 granted nothing of its own, but `applyBonuses` counted it toward the set, so a Forester set
        worn to 0 kept +2 DEF · +6 HP · +2 dodge. `EquipmentService.isBroken` is now the one test for
        both. Checked on the real code in a scratch copy, before → after: all broken 2/6/0/2 → 0; the
        jerkin broken 10/18/3/4 → 8/12/3/4; an intact set unchanged (14/24/4/5). Nobody on the Pi
        wore a broken piece (10-11 23:18, any armour). The broken weapon's half was recorded as «floored»; it
        rounds half up (the t1 sword's 7 ATK → 4), and the FAQ, the comment and an old entry are
        corrected.
  - [x] **A lone unit needs no quantity** *(2026-10-11, `37a0ebc`, Swift only, deployed 2026-10-13 18:54)* — a
        players' proposal: «не доводилось писати кількість, якщо предмету одна одиниця». The owner
        picked variant A of three: A, a lone unit acts at once; B, «1» / «Усі (N)» buttons in every
        prompt; C, both. When the side the units come from holds exactly one, the tap acts on it:
        - the trader sells it (`sellOrAsk`);
        - the market skips to the price, which is still typed;
        - the trade offers it;
        - the guild vault moves it (`vaultMoveOrAsk`);
        - the warehouse's ✏️ N moves it after «Куди?».
        A taken job that needs the item keeps the trader's and the market's prompt and its ⚠️
        (`loneUnitWithoutJob`). Buying is unchanged. The typed path and the lone unit share one
        mover each (`performVaultMove`, `finishWarehouseTransferN`).
  - [x] **An apostrophe in a name** *(2026-10-11, `37a0ebc`, Swift only, deployed 2026-10-13 18:54)* — found
        while sampling the estate-name hint, built on the owner's answer: the nickname and the
        estate name refused «Дар'я» and «Солов'їний гай» as "symbols", under a message telling the
        player to use letters only. An apostrophe between two letters is now accepted in all three
        keyboard forms (' ʼ ’) and stored as U+0027; anywhere else it is refused with the old
        message. `PlayerNameRules` (`ROIContent`) is the one rule: registration validates through
        it, and the guild invite's nickname lookup normalizes through it. 6 tests, three planted
        mutants caught. The two players' proposals asked in the same quiz (eating from the
        warehouse, the step-6 hint) were dropped by the owner — "Open, decided but not done".
  - [x] **The delivery jobs break even against buying** *(2026-10-11, `a9e5a98`, content only, deployed 2026-10-13 18:54 with the restart)*
        — the owner's rule, after a table of every job against its items' trader price: no job
        may pay less silver than buying its items costs, at the level it opens. Five raised to the
        minimum (authored): `trader.hides` 30 → 60, `trader.iron` 50 → 91, `master.ore` 50 → 141,
        `tavern.supplies` 30 → 60, `tavern.cook` 30 → 40. The jobs' daily take 78 → 98 at L1 and
        153 → 217 at L40 (`spec-economy.md` §4, amended). Why: `.memory/rebalance.md` → "The
        delivery jobs break even against buying".
  - [x] **The fight names both fighters, a weapon shows its own icon, «тир» is «рівень»**
        *(2026-10-09, `33551dd`, deployed 2026-10-09 01:30)* — three player reports. The fight's
        status card names the player's line like the creature's: «⚔️ Ви — ❤️ 8/95  🍖 25/110»
        (`combat.you`, the class icon). The profile, the gear sheet and the weapon decree print
        the weapon's own icon: 🗡 sword, 🏹 bow, 🪄 staff. The sword itself went ⚔️ → 🗡. 27 uk lines
        say «рівень» where they said «тир».
  - [x] **The fortune teller once a game day** *(2026-10-09, `248dc43`, deployed 2026-10-09 01:30)*
        — the owner's rule. The next card waits for the later of the drawn card's 6 h and the next
        12:00, in `User.fortuneAvailableAt`. `fortune.cooldownSeconds` is gone, so the content schema
        is v20. «🔮» and «📜» falling on one minute are one message.
  - [x] **The starving players' four** *(2026-10-08, `36e33af`, deployed 2026-10-09 01:30)* — from a
        snapshot of newcomers fighting mostly at 0 Vigor:
        - the hunger tick only on a step that begins at 0 Vigor;
        - «Ви повністю відпочили» for every rest that tops out (`RestedToFull`);
        - the road open at 0 Vigor;
        - the forest edge saying what hunger costs.

        Its two food lines were taken out of the commit itself before the deploy.
  - [x] **One road card per trip** *(2026-10-08, `2ed296e`, deployed 2026-10-09 01:30)* — a
        player asked for the estate ↔ capital crossing to be visible; the owner had the picture
        (`Assets/travel/road.jpg`). Setting out, `↩️ Розвернутись` and "how long is left" are that
        picture with a new caption; `CapitalController.sendRoadCard` sends the new card and deletes
        the trip's previous one (the owner picked replacing over editing in place, and kept the
        arrival home as text). «Спершу поїж» → «поїжте».
  - [x] **The poll loop froze four times; the SDK's rate limiter is off** *(2026-10-08, `ee7437e` +
        `94620a4`, deployed 11:45 / 11:55)* — pm2 `online`, no Telegram socket, the queue growing,
        every thread idle. Cause: swift-telegram-sdk 4.6's `LimiterAsync` deadlocks when its last
        tick releases exactly `maxRequests` waiters (10 calls reproduce it; a restart's backlog is
        such a burst). `apiRequestLimitLongPolling: nil`; `PollWatchdog` exits after 120 s without a
        completed `getUpdates`; the client is HTTP/1.1 with timeouts (the first suspect, cleared).
  - [x] **The open door, and guilds from level 30** *(2026-10-07, `f200fa5`, deployed 18:34)* — the
        public test: `ROI_OPEN_ACCESS=1` admits every account that writes (source `open`), and
        `guild.json` → `foundLevelGate` 5 → 30.
  - [x] **The Master's enchant is the armour's ladder** *(2026-10-06, `bad142b`, deployed 2026-10-06 21:39)*
        — the owner asked how the armour enchant works, what it does to the game and how to improve
        it. Spec `spec-items.md` §11; each decision over a quiz with the set's real numbers.
        - Found: +4% of the piece's own stats a level, on item-level-1 armour. Thirteen of twenty
          purchases on the Forester set changed no number, and the whole +5 (6,640 🪙, 380 hides)
          gave +3 DEF and +4 HP. The price table and the hint were May's flat mechanic's.
        - The owner turned down "sell only the levels that change something, at a share of the
          piece's price" for: keep the steps, make the upgrade worth buying.
        - Now: a level budgets the piece at item level 5 / 10 / 15 / 20 / 25 with 75% of the
          curve's growth — the weapon ladder's law. The set at +5 is 🛡55 ❤️83 💥20 💨15 where it
          was 🛡15 ❤️22 💥4 💨3.
        - No player level gates it. A gate a level was built first (it was in the option the owner
          picked) and refused on the report: «краще зробити просто велику вартість». The price is
          the gate — 50 × level² silver a piece, 50 / 200 / 450 / 800 / 1,250, 11,000 a set — the
          cheapest of three ladders offered between the old prices and 100 × level². The hides are
          unchanged, and an enchant never fails.
        - The card prints the stat deltas and the costs; the banner names what was added. The
          player-facing word is «покращення»: «заточка» is slang, the owner's call, and left
          every screen, the two lines that had carried it before this change included.
        - Measured: below about level 10 a level bought early beats the forest as solved, so the
          price carries the balance; at the chosen prices the fastest saver buys +3 at level 7, +4
          at 15, +5 at 22 and is never more than 5% above the solved forest; a fight at the edge
          of a trip costs 16–37% less HP.
        - Schema v19, no migration; 395 tests; `validate --strict` 0/0; `simulate --strict` 0
          broken bands, 18 warnings; `records` alone moved.
  - [x] **Durability is the item's own, and the Forester set is 50** *(2026-10-05, `bf15669`,
        deployed 2026-10-06 21:39)* — the owner opened a day of gear work. Spec `spec-items.md` §10, each decision
        over a quiz with the testers' real pieces.
        - `items.json` → `maxDurability` on every piece a fight wears outside a weapon ladder.
          `economy.gear.maxDurabilityStart` is gone; it stamped the class weapon too, so a bare
          30 → 50 would have made a new sword 50/50 and dropped it to 40/40 at the lesson.
        - `GearConditionService.startingDurability(for:)` is the one reader: fresh rows, the repair
          price and the salvage share. The validator has five `durability.*` rules.
        - The Master's prices ×5/3 (set 810 🪙, was 485), so a repaired point costs what it did.
        - `RaiseArmorDurability`: +20 in both numbers on every existing piece; a broken one comes
          back at 20.
        - `EquipmentService.backfillGearBonuses` at every boot. It also closes a wider hole under
          the weapon ladder: four testers would have fought their first post-deploy fight on the
          old rung's ATK (Дарина +60 against +27).
        - Schema v18; 379 tests.
  - [x] **The Master's enchant draws from the bag alone** *(2026-10-05, `4fe5b7a` + `fd6e6e1`, deployed
        2026-10-06 21:39)* — a tester read «треба 15 шкури, а я маю 14» with 0 in the bag: `enchant` summed
        the bag and the estate's warehouse and drew from both, while the Master's lesson counted the
        bag alone. Now one rule (the capital has no warehouse); the card is `RequirementLine`s, a
        refusal a modal that keeps the card. The audit caught a regression (a late tap answer would
        spin on a throw) and the fill commit gave the lesson the same `catch`.
  - [x] **«💛 Допомога грі» in Settings** *(2026-10-04, `b0c9d80` + `e569bca`, deployed 2026-10-06 21:39)* — the
        owner's text on whom to contact to support the game; the fill also fixed «⚙️ Налаштування».
  - [x] **The watchman says when a task is ready** *(2026-10-04, `0b53e82`, deployed 2026-10-06 21:39)* — a
        player's request. One unnamed «📓 … загляньте в нотатник» per sweep, once per decree or taken
        job, readiness the boards' own test; `AddReadyNotifiedFlags`.
  - [x] **A Vigor reward that will not fit is asked about** *(2026-10-04, `47e0e8f`, deployed 2026-10-06 21:39)*
        — a tester turned a Vigor-only decree in at full Vigor and got an empty «💰». A warning on
        the card, a question on the tap, the loss named in the banner; decrees and NPC jobs alike.
  - [x] **The tarot, phrased once** *(2026-10-04, `e861c73` + `a91226f` + `c1c0570`, deployed 2026-10-06 21:39)* —
        the owner asked how a card reads. The reveal prints through `FortuneDisplay` (22 hand-typed
        `buff_desc` gone), silver «+🪙 30», the window on the price line, «Ієрофант», 💰 for every
        reward; «Витрата снаги», the Chariot ×0.5 and the card's multiplier on the techniques
        (−25% rounded away to nothing — `.memory/rebalance.md`); the later one-shot line without
        «отримано»; the Hanged Man +15% XP so the Chariot no longer dominates it.
  - [x] **The weapon follows the player level, and its first rung is the Master's lesson**
        *(2026-10-04, `9ab349c`, deployed 2026-10-06 21:39)* — the owner found the weapon growth too big. Measured,
        the gate was the cause: rungs authored at item level 1/10/20/30/40 but opened by the
        estate at T2–T5 (L4/7/10/13). Spec `spec-items.md` §9, every decision over a quiz.
        - Nine rungs, one every five levels, each with `requiredPlayerLevel`; 75% of the shipped
          growth; t6–t9 recipes t5 × 1.5/2/2.5/3; durability to 180; new names (the staff's
          «Посох архімага» moved to t9).
        - Tier 1 → 2 only at the Master, as a lesson (the rung's materials from the bag +
          30 🪙): a fifth button, a card, then the banner and one NPC message. The workshop sells
          tier 3 and up, shows the player-level gate, and says «Ви ще не вмієте…» at tier 1.
        - A live defect fixed on the way: the upgrade lives only in the T3 workshop, so
          «Гострий край» (L4, weapon T2) held the chain to L7. The four weapon decrees moved to
          L5/10/15/20, and `king.weapon_tier_before_its_gate` now refuses the slip.
        - Migrations: `ClampWeaponTiersToLevel` (testers back to their level, silver refund),
          `ReseatDecreesById` (positions by decree — no skip, ≤2 back).
        - 366 tests; `validate --strict` 0/0; `simulate --strict` 0 broken bands, 18 warnings,
          pace unchanged; `records` and `king` moved, schema v17.
  - [x] **The quest board as a scroll** *(2026-10-03, `95e8492`, deployed 2026-10-06 21:39)* — the owner saw a
        similar layout in another game and asked for a different look with different emoji.
        Three played mockups (scroll / bar / status tags); the owner took the scroll with a
        progress bar, the bar on the NPC board only. *(The bar removed 2026-11-15, the owner: off every screen.)*
        - Board: «🛠 Майстер · замовлення», «🪶 <b>title</b>», the description in «», then the
          decree's own `RequirementLine` (`❌ 8× 🔩 Шматок заліза  (3/8)`, a counter as
          `❌ ⚔️ Переможено звірів  (2/5)`), an 8-cell bar `▰▰▰▱▱▱▱▱` (rounded down, never full
          before the job is), and «💰 За роботу: …». An offer shows neither line nor bar.
        - Journal: «<b>🛠 Майстер</b> — 🪶 title», the same requirement line (« — можна здавати»
          when ready) and «💰 …»; no bar, and the quoted description is gone — the line says
          which item and how many.
        - Icons: Досвід is 📖 everywhere it was 📊 (profile, rewards, combat victory, passive
          report, fortune) — the owner's pick; the board's Снага is 🍖 like the profile (its 🍗
          was the roasted meat's icon), and so are the King's decree reward and report banner, which
          said 🔋 (the owner's call) — one Снага icon on every player screen. The spec tables keep
          🔋 as a column header; they are generated docs, not a screen.
        - `CapitalController.questRequirementLine` / `questProgressBar`; four `quest.counter.*`
          labels, required by the validator (with its failing test); `quest.progress` and
          `journal.status.ready` deleted as dead. 353 tests; digest unmoved.
  - [x] **The arena duel as a cycle of three** *(2026-10-03, `f0c1749`, deployed 2026-10-06 21:39)* — the owner
        asked to make Defend a real choice, and whether the forest's Defend would have to change
        too. It does not: the arena's Defend was already its own code, sharing only
        `defendChipFraction`, which three forest moves also read.

        **Measured first.** With two blind choices no brace works — every one tried (DEF ×2,
        blocks of 50/65/80%, a block with a riposte, a block that makes the next blow a sure
        crit) put Defend at 0% or 100% of the equilibrium, and 100% tripled the duel. A third
        choice that beats Defend and loses to Attack is the only fix; the owner made it the class
        special attack. Every figure: `.memory/rebalance.md` → "The arena cycle, measured".

        **What it is** (each rule the owner's, over quizzes and a played sample).
        - Attack beats the technique: the wind-up is cut off, deals nothing and takes a full hit.
        - The technique breaks Defend: an ordinary blow ×1.0 that cannot miss a defender (it may
          crit); the defender answers nothing.
        - Defend turns Attack: 65% of the hit blocked and a 60% riposte. Defend against Defend
          chips 30%. Two techniques both fizzle.
        - The technique is free and unlimited in the arena; a use limit breaks the cycle once spent.
        - The clock's forced Defend blocks and answers nothing, so silence never beats a choice.
        - The arena admits only those who have LEARNED the special attack — at the capital's door
          and again at the arena's home: «🏟 Ристалище пускає лише тих, хто опанував перший
          прийом, — його вчать у Тренувальному дворі з 10 рівня.» The floor is printed from the
          technique's own `requiredLevel`.
        - The keyboard: [⚔️ Атака] [🛡 Оборона] / [🪓 Розкол | 🎯 Влучний постріл | 🔥 Полум'я
          душі] [🏳 Здатися]; the opening adds «⚔️ б'є прийом · прийом пробиває 🛡 · 🛡 відбиває
          ⚔️»; new lines «блок і відповідь», «оборону пробито», «<прийом> пробиває оборону[,
          критичний удар]», «<прийом> зірвано[ — прийоми зіткнулися]», «пропуск — оборону пробито»,
          and the forced Defend's line lost its number.

        **Where it lives.** `DuelMath.Action.technique`, `DuelMath.Rules` and `Blow.Kind`;
        `CombatMath.chipDamage(fraction:)` so the arena's chip and the forest's are one formula;
        `ArenaFileDTO.duel` (content schema v16) with four validator rules, one of them the
        warning `arena.duel_defend_loses`; `ArenaCatalog.duelRules` / `admissionTechnique`;
        `ArenaService.isAdmitted`. `braceDefenseMultiplier` is gone.

        **Measured as shipped** (through `DuelMath`): mirror equilibria 48–51 / 34–39 / 13–15%
        Attack / Defend / technique at L10 and L25; duels 1.6× longer (warrior 9.4 → 15.3 rounds,
        about 4 minutes at 15 s). Class is not fixed: the warrior wins 75–76% against the archer
        and the mage (open list).

        **Verified.** 352 tests (+8: the four cycle edges round by round, a technique against
        10,000 dodge, the forced Defend, the shipped numbers closing the cycle over 2,000 duels
        per edge — a riposte of 0.2 fails it — and four validator cases); `validate --strict`
        0/0; `records` alone moved (`259f6cb6ca152450` → `1b5577693d8733af`), `tuning` held
        through the `chipDamage` refactor; content hash `6963c31b`; every new line rendered in
        both locales.
  - [x] **The arena duel in simultaneous rounds** *(2026-10-03, `cad61c3`, deployed
        2026-10-06 21:39)* — the owner's ask: players should not move in turn, because that is not
        fair; they move at once, with 10–15 s a move, whoever misses defends, and the final
        blow shows as it does in PvE. Measured first on `CombatMath`: alternating, the
        challenger won 60–66% of mirror duels at every level.

        **What it is.**
        - Both fighters choose blind. The first tap locks the choice and gets a banner naming
          the round; the round is played on the second choice, or after 15 s
          (`arena.json` → `turnSeconds` 45 → 15) with a missing choice played as a forced Defend.
        - A Defend braces against the SAME round's attack (DEF ×2) and chips as before.
        - Both falling in one round — 20–32% of mirror duels — goes to the heavier blow, and
          equal blows draw: stakes and Honor unchanged, the HP and the day's count kept. The
          owner's pick, over a quiz.
        - Three missed rounds in a row is a technical defeat (`maxMissedTurns` 2 → 3); both at
          once calls the duel off with nothing written.
        - Every line is written from the viewer's side («⚔️ Ви: удар — 26 ОЗ» over «🩸 Petro:
          удар — 32 ОЗ»), approved on a played-out mockup. The result screen opens with the
          round that ended the duel; it used to receive the last blow and never print it.
        - Fifteen older lines put the nick where Ukrainian needs a case it cannot take («проти
          / від / до / у / із %{nick}», «Очікуємо %{nick}», «гравцю %{nick}»), which a Cyrillic
          nick cannot decline. All rewritten in the owner's approved wording so the nick stays
          nominative — six in the arena («Суперник — %{nick}. …», «%{nick} викликає вас на
          герць — прийнято / відхилено / час на відповідь минув / скасовано», «%{nick} не
          відповідає на ваш виклик.»), one at the bazaar («…? Продавець — %{nick}.»), six in the
          trade («Обмін — %{nick}», «%{nick} ще думає…», «Чекаємо, поки підтвердить %{nick}…»,
          «%{nick} більше не має предмета / не має досить срібла / не має місця в сумці — обмін
          скасовано.») and two in the guilds («Запрошення надіслано: %{nick}.», «Вигнано з
          гільдії: %{nick}.»).

        **Where it lives.** `DuelMath` in `ROISim` (the round, the brace, the heavier blow,
        `walkover`), with `CombatService.resolveDuelRound` as its façade; `ArenaStore.choose`
        and `sweep` for the clock; `ArenaController.finish` as the one exit every ending takes.
        The sweeper ticks every second (`sweepInterval` 10 → 1), which is the clock's precision.

        **Fixed on the way.**
        - Settlement loaded its own `User` copies, so `/start` mid-duel saved the stale session
          straight after it. It now takes the session-cached `User` (`liveUser`, the
          background-writer rule).
        - An invite accepted from the main hub or the capital left every fight tap on that
          controller; accepting now sets `routerName`.

        **Verified.**
        - 344 tests: +8 `DuelMathTests`, each mutation-tested — an inverted heavier blow, an
          ignored brace, a brace on chips and the old first-strike edge all fail them;
        - `validate --strict` 0/0;
        - `records` alone moved (`696d3c25c1a74d98` → `259f6cb6ca152450`), and only because of
          `arena.json`: with the old file the digest reads the HEAD baseline byte for byte;
          content hash `7f6a7317`;
        - every arena key rendered in both locales from the real templates.
  - [x] **Live-play polish, part 5** *(2026-09-12)* — a root that looked twice as strong.
        A player at 211 max HP read `перечепилися об корінь ❤️ −22 ОЗ`; the root took 11 and
        hunger took the other 11 on the same step, printed as one number under the root's own
        label. Both are 5% of `effectiveMaxHp`, from two different knobs, so a trip while
        starving is exactly double. The tick was applied once in `rollStep` and then each
        branch had to remember to carry it, and of the ten exits reachable while starving only
        two did: a `.loot` that found something and an `.encounterStarted` took the HP and said
        nothing at all, the passive encounter outcomes moved the report's total without
        attributing any of it, and a hunger death on an encounter step blamed a beast that never
        appeared (`.encounterLost(rounds: 0)`). `rollStep` now returns `StepResult` (event +
        `starvationHpLost`); `.starvationOnly` is gone; hunger prints its own line on the step
        screen, the death screen and before the combat hand-off, and gets its own two totals
        in the passive report instead of an `outcomeCounts` bucket (both report structs decode
        the new fields with `?? 0`, so no migration). Reporting only — all four digest halves
        byte-identical. **Deployed 2026-09-12 19:43.**
  - [x] **Live-play polish, part 3** *(2026-09-10)* — three symptoms reported from live play
        (a fight starting under the walking keyboard, arriving in the capital with the estate
        keyboard, taps that produced no message at all) turned out to be four defects, none of
        them in game logic. **The router was chosen from a stale `routerName`**: the SDK gives
        every update its own detached task, so two quick taps were both read before either had
        transitioned, and `TGDispatcher` passed the key it read into a queue that only THEN
        serialized — the second tap was delivered to the controller the first had just left.
        Routing now happens inside the serialized section, on the routerName as it stands
        (`[ROUTE]` warns when the two differ, which measures the race in production).
        **Exploration had no in-combat guard** — a step during a fight left the beast standing
        and an encounter one km on overwrote it; it now refuses and re-renders the fight, which
        re-asserts the combat keyboard, so the mis-tap repairs the screen. **`TravelService` and
        `PassiveExpeditionService` were background writers holding their own `User` copy**
        (`RestNotificationService`'s rule, unapplied): arrival wrote the two fields that decide
        the keyboard, so losing that race published the pre-tap row back over it. Every refusal
        notice now carries the keyboard of the router the player is actually on
        (`TGControllerBase.currentKeyboard`).
        Then `Helpers/ScreenEdit.swift` — **one photo-aware `editScreen` for all 20 edit call
        sites**, with the text↔caption fallback and the call site in the log. 310 of the 807
        API refusals in the 09-09→09-10 Pi log were `editMessageText` against a caption, every
        one swallowed by `try?`; the warehouse list after a withdraw-N had therefore never
        refreshed (the estate root is artwork). `TelegramAPIError` replaces `BotError` at the
        throw site so a refusal can be branched on rather than re-parsed, and the 497 benign
        refusals (already-correct screen, already-gone message) drop to `debug`. No content
        moved: all four digest halves byte-identical, `validate --strict` 0/0, 234 tests.
  - [x] **Live-play polish, part 2** *(2026-09-09)* — one `Countdown` format for every timer
        (`MM:SS` and `HH:MM` were indistinguishable: `05:30` was minutes on the trail and hours
        at the fortune teller) and no hand-written duration left in the copy — the expedition
        buttons, the tarot "Активна 6 год" prefix on 17 cards × 2 locales and the invite window
        are printed from the values that own them. `RestNotificationService`: a 60 s watchman for
        HP topping out, the fortune cooldown and the 12:00 rollover, mutating the SESSION-CACHED
        user (`SessionCache.peek`) so it cannot undo a tap made a second earlier. **3 h/day
        ceiling on passive expeditions** (`passive.dailyBudgetMinutes`, counter + day stamp,
        charged after the run starts). **The warehouse cap applied to plot harvest** — every hand
        deposit checked it, the one path that fills the warehouse by itself did not — and the
        `isDeveloper` bypass removed from all four checks. **Starvation was charging double** on
        loot / encounter / trip (10 HP where the message said 5) because
        `applyStarvationHPLoss` already mutates. Digest: `tuning` moved twice, both constants
        named in it; the other three halves held.
  - [x] **Live-play polish pass** *(2026-09-09, five screens)* — driven by playing the
        deployed build; no combat, progression or content number moved (all four digest
        halves byte-identical, `validate --strict` 0/0, 234 tests).
        **The expedition bag prints its occupancy** (`🎒 Сумка (6/20)`) using the inventory
        root's own two numbers, so the screens cannot disagree.
        **The fortune screen says what the card does** — `FortuneDisplay` generates the line
        from the card's own `FortuneEffect`, and the profile prints the same string from the
        same helper. It also stopped lying: a pure one-shot stamps an expiry too, so Lovers /
        Wheel / Tower / Judgement / World counted down an effect `activeFortuneEffect` had
        already stopped returning.
        **What a one-shot actually paid is now remembered** (`AddFortuneOneShot`, four
        `last_fortune_*` columns written on every draw) — the Wheel rolls 50/50 and a loss is
        clamped to the purse, so only a stamped record can answer the question hours later.
        **An item card before the purchase question** in all four shops (`ItemCard`): name,
        lore, and what it grants, read from the item's own `effects` / ladder rung. The
        "needed for" line was built and dropped on the user's call — so a raw material's card
        is lore plus price.
        **Selling into a job you took warns you** — `QuestService.acceptedDeliveries` reads
        EXISTING rows only, deliberately not `status`, which lazily creates the day's row and
        would have turned looking at a sale into a job on the books.
  - [x] **The opening ledger** *(2026-09-02)* — the debt `spec-economy.md` §7 booked before
        the playtest: `roi-content simulate` reported pace 1→40 as an aggregate and said
        nothing about the only stretch with no estate behind it, which is exactly the first
        hour a playtest measures. `Modules/ROISim/OpeningLedger.swift` prices that stretch at
        every depth against the trail — walk plus fight out, forage in — and the section it
        prints answers §7's question directly.
        **The answer inverts the spec's prose: the opening is not bankrupt, the SHALLOW
        opening is.** km 1 ends 335 Vigor short; km 4 ends **+44**; km 10 ends **+73** and is
        the deepest km a level-1–3 player still wins 95% of fights at. Past km 11 survival,
        not Vigor, becomes the binding constraint (66% at km 13, 9% at km 20) — so depth has
        a measured optimum instead of an open ceiling, and the design's "walk deeper than is
        comfortable" is now a number rather than a claim.
        Three things the ledger refuses to fudge, each of which moves the answer: **raw meat
        is not income** (it restores nothing as found and every recipe that makes it a portion
        is a kitchen recipe — a room of the estate this stretch ends by unlocking), so it is
        printed as `if cooked` and left out of the net; **only forage that is edible as found
        counts** (half the km 1–10 pool is lumber and pebble); and **kills use the level-gap
        scaler** — 92.2, not the flat 788 ÷ 10 = 79, because a level-3 player earns 8 XP from
        the boar and not 10. New warning `opening.shallow_is_bankrupt`; `--strict` still
        passes at 0 broken bands, 12 warnings. +10 tests (232).

### 9.2 Content Authoring
- [ ] Full bestiary (all enemy types with stats and loot)
- [ ] Full recipe book (all crafting tiers)
- [x] **Daily NPC quests — v1** *(landed 2026-08-23)* — three quest-giving capital NPCs (Trader / Master / Innkeeper), 3 jobs each, **one auto-assigned job per NPC per game day** (no picking, no journal). Assignment is *derived*, not stored: stable FNV-1a over `userId:npc:GameDay.stamp()` indexes the pool, so it survives restarts and needs no DB write; only progress + claimed live in `quest_progress` (`QuestProgress` model + `CreateQuestProgress`, unique on user+npc+day). Two objective shapes — `deliver` (progress read live from the bag, items consumed at turn-in) and `counter` (ticked by hook sites: combat victory, passive-expedition kills, forge output, trader sales, tavern wins). Rewards: silver on every job + per-NPC accent (Trader = more silver, Master = XP, Innkeeper = Vigor); payouts funnel through `QuestService.payOut` and echo the combat level-up banner. `[📜 Замовлення]` on each NPC menu → board screen edited in place, plus a **quest journal «Нотатник»** on the profile screen (row under the 1/2/3 style buttons; read-only digest of all three jobs + countdown to the 12:00 rollover; claim-free by design). 43 locale keys × 2 (neutral except the gendered journal title).
- [ ] Quest definitions — chains + weeklies (deferred from v1: forester set, governor's feast, blood week, guild co-op, fortune-teller streaks)
- [ ] Flavor text pools for exploration events
- [ ] Achievement/milestone definitions

### 9.3 Localization Expansion
- [ ] Game strings for all new controllers/features (EN + UK)
- [ ] Class descriptions, item names, enemy names
- [ ] Combat log text, event descriptions
- [ ] Consider additional language support

### 9.4 Scale & Performance
- [ ] Load testing with simulated concurrent users
- [ ] Redis/in-memory actor for PvP combat state
- [ ] Telegram rate limit batching for guild announcements
- [ ] Database query optimization and indexing
- [ ] Message edit strategy for combat (reduce message spam)

---

## Phase 10: Monetization & Launch Prep

### 10.1 Premium Currency — the zlatnyk («златник»)
- [x] **Named** «златник» (en *zlatnyk*, the owner's spelling), icon 🟡 — the owner's pick,
      2026-10-10. Why, and the names turned down: auto-memory `project-premium-currency-zlatnyk`.
- [x] **The balance, credited by hand** (2026-10-11, the owner's three answers; deployed 2026-10-11 13:21):
      `users.zlatnyks` (`AddZlatnyks`), deliberately NOT a field of `User`, because the owner edits
      the cell in DBeaver (`.memory/live-ops.md` → "Crediting zlatnyks") and a cached copy would go
      stale. `ZlatnykService` reads it fresh. Within a sweep of the edit the watchman writes
      «🟡 Вам нараховано 100 златників. Тепер у вас 110.» — once per change; a cut is recorded and
      not announced.
- [x] **The profile line** (built with the balance): `🟡 25 златників` right under silver, through
      `unit.zlatnyk` (.one/.few/.many; en `zlatnyks`), **only while the balance is above 0** (the
      owner's answer: nothing reminds a free player of the shop). Not the main menu — status lives
      in the profile.
- [x] A purchase flow in the bot — Telegram Stars only (the only way a bot may sell digital goods): BUILT 2026-12-04
      (`80b257e`, `content/spec/spec-stars.md`), live since the 2026-12-15 move — packs on «⚙️ → 💛 Донат» («💛 Допомога грі» until 12-15), `/terms`, `/paysupport`,
      `/refund`, `/reconcile`. Hand credits in DBeaver still work for gifts and rewards.
- [x] **The Chancellery, selling the class change** (2026-10-11, the owner's quizzes; deployed 2026-10-11 13:21): «🟡 Канцелярія»
      (renamed from «Скарбниця» the same night — the guild already has one; the code keeps `treasury`)
      under the palace card. It opens to the Chancellery (the balance, «Як отримати златники — ⚙️ Налаштування
      → 💛 Допомога грі»), then the class card, the «now → after» preview, and the purchase banner. The
      weapon is reforged at its tier and wear, and the techniques carry over by themselves. No limit but
      the price (`treasury.json`, `content/spec/spec-economy.md` §7b). Every purchase is logged in
      `zlatnyk_purchases`. First version: no new name, no estate name, no upgrades, and gender stays
      unchangeable.
- [ ] More entries, each a `TreasuryKind` with its handler, on the owner's word. Their screens, from the
      2026-10-11 sample:
      - the header of the screen that sells or spends them: `🟡 Ваші златники: 25`, as the Trader
        prints silver;
      - any price in zlatnyks: `RequirementLine`, `✅ 🟡 Златники  (25/10)`.
- [x] **The rename charters** (2026-12-16, LIVE since the 2026-12-17 23:44 restart): «📜 Грамота про зміну імені», «📜 Грамота про зміну назви маєтку» —
      `content/spec/spec-chancellery.md`; the prices the owner's.
- [ ] Premium cosmetics system
- [ ] Convenience items (slot expansions, speed-ups)

### 10.2 Launch Preparation
- [x] ~~Remove hardcoded allowedUsers for public access~~ — 2026-09-08: moved to the `allowed_users` table with `/link` invites. Still a CLOSED list; opening it to the public is a separate decision (drop the gate in `TGDispatcher`)
- [ ] Webhook mode for production (replace long polling)
- [x] Production deployment setup — the Pi under pm2 since 2026-09-09; recipe in auto-memory `linux-build-gap`
- [ ] Admin tools (ban, announce, debug commands)
- [ ] Monitoring and alerting

---

## Future / Backlog *(reviewed before / after release)*

A parking lot for "interesting but not critical" ideas — collected as the project grows, revisited just before launch (or right after, depending on signal). Items here are not on the active roadmap; they will be promoted into a phase if/when they make sense.

- **Per-enemy AI hooks** *(was 4.3.4)* — add `aggression: Int` (0–100, biases enemies toward Attack vs Defend) and `fleeResist: Int` (0–100, makes the fail roll on Flee harsher) to `Enemy`. Threaded into passive autobattle and active combat's Flee resolution. Cheap once the data is in `EnemyCatalog`; main work is per-tier tuning.
- **Status effects (rabies)** *(was 4.3.5)* — bites from the rabid family (`enemy.rabid_lynx`, `enemy.rabid_wolf`) carry a chance to infect. Effect ticks over time (HP drain, stat penalty, vigor drain — TBD), persists across expeditions, cured at the Capital Chapel (Phase 6 dependency). Needs a generic status-effect system on `User` or a new model.
- **Class sets** *(concept parked 2026-10-05, nothing approved)* — three branches (warrior / archer / mage) from L10 to L40, five pieces each with a class off-hand, the stats on `tuning/budget.json` → `classProfiles` at 75% growth, ×1.19 on the set's own members, commissioned at the Master piece by piece from the bag. Full tables, recipes, the fight impact (+65–71% survivability at L20) and four unanswered forks: `.memory/class-sets-concept.md`. It is item 1 of the post-rebalance package (the gear ladder), so it ships with the bestiary re-solve, `spec-sets.md`'s own-members multiplier and cap, and a repair price for forged pieces.
- **Combat log persistence + replay** *(was 4.3.6)* — record round-by-round combat events (damage rolls, hit/miss, technique uses, stance state) into a Codable blob; expose a "view replay" surface. Mostly useful once the Arena (Phase 8) lands, since solo PvE replays have low replay value.
- **New estate levels and buildings with levels** *(shown 2026-12-24, put aside by the owner the same night, nothing approved)* — the estate past level 7 and rooms that grow, each paid in
  materials and none paying XP: a watchtower, a trophy hall, the Crown's weekly orders, a crew of workers, a kennel, an old mine … With the resource budget to level 40 and a price
  ladder: `.memory/rebalance.md` → "What the estate could grow into".
- *(more items will be added by user as the project grows)*

## The King's decrees — a tutorial spine (started 2026-09-21)

Designed across the 2026-09-20 and 09-21 sessions; the motivation is the owner's, in their
words: the first levels are hard, and a new player has nothing telling them what to aim at.
A linear chain of **39 decrees, levels 1–25**, one open at a time, taken in the palace on
Castle Street. Spec: `content/spec/king.md`. Every number printed by
`roi-content spec king`.

**Phase 1 — data, generator, spec. DONE 2026-09-21 (`978eef7`).**
- [x] `content/data/king.json` — 39 decrees, array order is the chain order
- [x] `KingDTO.swift` — tagged-union conditions (17 kinds), rewards with named food
- [x] Loader / bundle / snapshot wiring; **schema v12 → v13** (a new required file)
- [x] `ContentValidator.validateKingChain` — 17 rules, every one with its failing test
- [x] `roi-content spec king`, and the fifth digest line `king`
- [x] 19 tests (`KingChainTests`); suite 271 → 290
- Verified: `validate --strict` clean · `simulate --strict` 0 broken bands / 12 warnings
  (the documented baseline) · the four existing digest lines **byte-identical**

**Phase 2a — the palace and the engine. DONE 2026-09-21 (`520513e`).**
- [x] **The palace** — `Location.palace` inside `CapitalController`, a fourth row on
      Castle Street, the decree card and the `king:report` callback. A location, not a
      controller: `routerName` stays `"capital"` all over town, so the split's own rule
      holds. Its art, `Assets/capital/palace.jpg`, was supplied on 2026-10-06.
- [x] **`KingProgress` + `CreateKingProgress`** — one row per player, unique on `user_id`,
      two numbers in it (`decreeIndex`, `counter`). Created lazily at decree 0; no
      backfill, so every existing player starts at the top and walks the backlog one
      decree at a time, which is what the owner chose over settling it in one screen.
      Added to `WipeForRebalance.playerTables`.
- [x] **`KingService`** — 10 of the 17 condition kinds are live state reads, 7 are events.
- [x] **All seven event hooks**, each beside the counter that already passes through that
      site: combat victory and passive kills → `beastKill`, trader sale → `traderSale`,
      job turned in → `questTurnedIn`, craft → `dishCooked` / `crafted` split by the
      recipe's own category, expedition sent → `passiveSent`, harvest → `plotHarvested`.
- [x] **Locale, complete** — all 39 names and descriptions in BOTH languages, 17 condition
      labels, the palace, and the banners. `requireKey` for every one of them landed in the
      same commit as the screen that renders them.
- Verified: `validate --strict` clean · 292 tests · digest unmoved.

**Phase 2b — the journal and the charter. DONE 2026-09-21 (`ad09c74`).**
- [x] **`KingCard`** — ONE renderer for the decree block (name, description, conditions
      through `RequirementLine`, reward). Three screens show the same decree now, so they
      get one implementation rather than three that will drift.
- [x] **The journal** — 👑 Указ Короля at the top of 📓 Нотатник, above the NPC jobs. It is
      the only thing on that screen a player can see before ever reaching the capital.
- [x] **The charter** — one message after `registration.complete`, carrying the first
      decree as the scroll the King has just handed over. No herald: registration step 4
      already puts the player in front of him.
- **The journal stays READ-ONLY, against the quiz option that promised a report button
  there.** `showJournal` carries a standing rule — "nothing is claimable here: turn-in
  stays at the NPC who gave the job, so the journal can never become a remote-control for
  the capital" — and the option text was written without having read it. It costs nothing:
  the chain is linear and decree 3 is "present yourself at the palace", so the first three
  are turned in there in one visit anyway.
- Not covered by tests: the journal, the charter and the palace are game-target code, and
  `Tests/ROIContentTests` has no Fluent or Telegram in its graph by design. What IS tested
  is every content rule behind them.

**One trap still open.** `KingProgress` stores a decree INDEX, not an id, so nothing in
the database points at a content id and `LiveReferenceQuery.collect` needs no entry. If a
future column ever stores a decree id, it must go in there — that is the check `/reload`
leans on.

**Decisions worth not relitigating.** No "decree N of 39" counter on any screen. Only the
six levels that unlock an estate tier (4, 7, 10, 13, 16, 19) carry a level decree, plus the
finale at 25 — an unpaid step is a screen tapped through for nothing. Material conditions
read the **warehouse only**, deliberately unlike every upgrade service, because the first one
sits at level 3 and its job is to teach that the warehouse exists. Existing players walk the
backlog one decree at a time.

**Two decrees cut, to be restored when the content exists:** "wear something in every slot"
(eight slots, items for five, no off-hand or accessory item in the game at all) and "join or
found a guild" (the owner's cut — the guild is now the only shipped system the chain never
points at). Auto-memory `project-king-decrees-deferred`.

**Phase 3 — iron, ore and plot levels in the chain and the jobs. DECIDED and BUILT 2026-11-14, LIVE since the 2026-11-29
17:10:48 restart, with plot levels.** Spec: `content/spec/king.md` §6 (what read wrong, the owner's picks and what each was
picked over, the build's list). In short: «Камінь і залізо» asks 20 🪨 + 8 🟤 for 160 🪙 + 3 🍗;
«Руки майстра» asks 5 🔩 smelted; four new decrees — a built plot at level 2 / 4 / 6 (L6 / L14 / L22) and a
tincture brewed (L9); a player past a new decree skips it; «Виплавка» 2 🔩 smelted for 30 🪙 + 15 XP,
«Ковальська руда» 8 🟤 from L5 for 23 🪙 + 20 XP, «Оптовий день» 150 🪙 for 15 🪙 (all authored).
- [x] The copy (2026-11-14, by quiz at the owner's request — `king.md` §6.6): the four new decrees' names and
      descriptions, «Камінь і залізо»'s description, three condition lines, the jobs' descriptions and counter,
      the workshop's description naming the smelt. The English lines are written at the build
- [x] **With it, the fortune teller's job board** (`spec-tinctures.md` §7, decided the same day): `QuestNPC.fortune`,
      «📜 Замовлення» on her screen, her pool — «Трави для ворожки» (2 herbs, L1), «Гадюча отрута» (1 💧, L1),
      «Орлине перо» (1 🪶, L2), «Варево» (counter `tinctureBrewed` 1, L3), each 25 🪙 + 20 🍖 authored — and the
      counter's hook in `TinctureService.brew`; her board measured against the 1,024-character caption
- [x] `KingConditionDTO` + validator + `KingService`: `smelt_iron`, `plot_level` (built plots only),
      `brew_tincture`; the two hooks (the furnace, `TinctureService.brew`); a failing test for every rule (+11 tests,
      four rules mutation-checked; `EstateTierGates` moved into `ROIContent` for the smelt rule — `king.md` §6.8)
- [x] `QuestCounter.ironSmelted` (validator list, label in both locales, the furnace's hook); `quests.json`
      (`ironIngotForged` removed with its hook and labels)
- [x] `king.json` (two in place, four inserted) and the shift migration — a pure function beside
      `KingChainReseat` (`positionKeepingDecree`), tests, one transaction (`ShiftDecreesPastInserts`)
- [x] Rehearsed on a scratch Postgres (2026-11-14, the 41dc5f1d harness with fresh binaries): 13 decree rows and 6 job rows seeded at
      the Pi's OLD state, then the two migrations over them — 10 of 13 moved with the right skips, 2 «Виплавка» rows kept done; the
      scenarios through the real services 93 of 93, a fourth boot 47 of 47 (nothing moves twice); both migrations mutated (the marker
      left behind, the done rows left at 1) fail 9 checks each
- [x] ~~Schema v35~~ rides v34 (`king.md` §6.8); `spec king` and `spec economy` blocks re-printed, 20 of 20 reproduce;
      the digest moved `king` / `quests` / `records` alone, as predicted
- [x] Read off the Pi (2026-11-14, `king.md` §6.5): nobody on #15, one player on #21, 15 rows to shift; two
      open «Виплавка» rows already done under the old ask, two open «Ковальська руда», two «Оптовий день» at 0;
      every plot at tier 1; the changed jobs paid 3,394 🪙 in the week, 1,016 under §6
- [x] The deploy's migration also sets open `master.smelt` rows with progress ≥ 1 to 2 (the owner: done stays done;
      `KeepSmeltJobsDone`); the open «Ковальська руда» rows are left alone (their `ready_notified` cleared since
      2026-11-22, `king.md` §6.10); «Руки майстра» stays at 5 🔩
- [ ] Read `king_progress` and the open rows again right before the restart — players move
- [x] **The pre-deploy review's fixes** (2026-11-16 review of the eight unpushed commits by three independent readers,
      nothing blocking; decided by quiz 2026-11-22, the recommended option every time — `king.md` §6.10):
      «⬆️ Рівень збудованої ділянки» and the three plot-level descriptions name BUILT plots; «Руки майстра»'s second
      sentence asks for the smelt; `KeepSmeltJobsDone` clears `ready_notified` on open «Ковальська руда» rows; a find
      the full bag took none of prints «4 🟤 Залізна руда» without «+» and bold; `QuestWarning`'s «⚠️ Взяте замовлення»
      on the tincture card and every recipe card of the estate — the smelt, the ingot, the dishes
      (`QuestWarning.lines(itemIds:)`, each job once by its id; worst captions: a tincture ≈ 300 — one warning at most,
      since only her own jobs take her ingredients and she gives one at a time — a dish ≈ 510, of 1,024); `PollWatchdog` on `ContinuousClock` (the Pi's reboots — "Open", the 11-22 block). 680 tests, `validate --strict`
      clean, the digest unmoved
- [x] *(not run on a scratch database — the owner deployed on 11-29 first; on the Pi it left the one open «Ковальська руда» row
      at `ready_notified` false and «Виплавка» done at 2/2)* **Run the `master.ore` reset on a scratch Postgres** — the two statements against seeded rows (an open announced
      row cleared; a quiet one, a claimed one, an untaken offer, «Виплавка» and her venom left alone; a second pass
      clears nothing). The 11-22 session's run of it was refused by the permission classifier; the owner's call
- [ ] **Update the testers' page** (https://claude.ai/artifact/4dTazVuaSZQx4wet3Bhwqj, written 11-16, chip «Наступне
      оновлення») with what came after it — `6570c79` (the plot-level decrees' copy, «Руки майстра», the warnings on the cards,
      the full-bag find), `24b812c` (a tarot card as text), `ba3dd9a` (the rest's timer), `f319909` («Продати всі») — and date
      it after the deploy
- [x] *(2026-11-29: the owner's `/news` at 16:02, 36 of 49 delivered; the backup on the Pi in `~/roi-backups/`; after the
      restart the histogram read exactly as computed and the column is on the table — `.memory/sessions.md` → `## Deploy —
      2026-11-29`)* **Before the restart:** a `/news` some hours ahead (harvest every plot; taken jobs pay the new prices; a duel open
      at the restart ends without loss). The draft shown 11-22 (not yet approved): «🌾 Сьогодні о <час> — оновлення гри:
      ділянки отримають рівні. / Зберіть урожай з усіх ділянок до цього часу. Після оновлення кожна ділянка почне з 1-го рівня,
      і те, що на ній лежатиме понад його місткість, пропаде. Найбільше втратить шахта: її залізо зникне повністю. / Замовлення,
      які ви вже взяли, при здачі заплатять за новими цінами. / Герць, що йтиме в момент оновлення, обірветься без втрат.»; the arena's lobby empty; `pg_dump -t king_progress -t quest_progress` on the
      Pi (the owner's OK); if the reboots are power cuts, deploy right after the power comes back. **After:** the `decree_index` histogram (0–16 as
      before, 17–20 +1, 21–28 +2, 29–37 +3, 39 → 43) and `second_harvested_at` on the table
- [x] Records: `CLAUDE.md` (39 → 43, the condition count, the third migration shape, four boards), auto-memory,
      `status.md`, `file-map.md`; after the deploy, the live-ops FAQ (the iron jobs, her board)
- [x] **The review before the commit** (2026-11-15, an independent read; `king.md` §6.8): both migrations check the
      content only when there are rows; «Руки майстра» done under its old ask stays done at 5/5 (the owner's pick) and
      «Камінь і залізо»'s old marker is let go; `king.plot_type_granted` on `plot_level`. Rehearsed again: 107 of 107,
      55 of 55, and a fresh database with a 42-decree chain boots
- [x] **The arena's Defend parries an Attack whole and answers a whole blow** (2026-11-15, the owner: «атака
      найпрофітніша»; picked by quiz from measured variants — `.memory/rebalance.md` → "The arena's parry, measured"):
      `DuelMath` (`.parried`, no `blockFraction`, no `throughBrace`), `arena.json` riposte 1.0, a forced Defend parries and
      answers nothing; `arena.duel_block_range` gone, `arena.duel_riposte_below_technique` in place of `duel_defend_loses`;
      «📜 Правила герцю» on the arena's home (`rulesBlock`, every number from `arena.json`); the round's lines; 679 tests,
      both rules and the parry mutation-checked; `records` → `28cec7acf497402b`, content hash `a06463ff`
- [x] **The progress bar off every screen** (2026-11-15, the owner: «Хочу прибрати це взагалі з усіх екранів»):
      `questProgressBar` and its line on the NPC boards — the only screen that drew `▰▱` — removed; the requirement
      line's `(have/need)` is the progress. Swift only, no copy, the digest unmoved; rides this deploy
- [ ] **Walk it on the test bot** (ask before starting it), with plot levels:
  - the palace: «Камінь і залізо» reads «❌ 20× 🪨 Річкова галька» and «❌ 8× 🟤 Залізна руда»; the description «Хто
    викидає руду, той купує залізо…»; turned in, the stone and ore stay on the shelf, 160 🪙 + 3 🍗 paid
  - «Добра земля» (L6): the hazel at level 3 leaves «⬆️ Рівень збудованої ділянки (1/2)» ((0/2) with nothing built); a lumberyard raised to 2 closes
    it; the description «…Ліщина росла тут і без вас — покращіть до другого рівня ділянку, яку ви збудували самі.» (11-22)
  - «Руки майстра»: «🔥 Виплавлено заліза (0/5)», five smelted close it, the description «…Розпаліть горно й виплавте
    залізо з власної руди.» (11-22); «Отрута на ліки»: one tincture closes it
  - the Master: «Виплавка» «🔥 Виплавлено заліза (0/2)», «Ковальська руда» offered from L5 asking 8 🟤
  - the fortune teller: «📜 Замовлення» under the cards in both states; her board «🔮 Ворожка · замовлення»; the herbs'
    four-name line; «🔙» back to her screen; a turn-in pays 🪙 + 🍖; the journal shows a fourth block
  - every board (the four NPCs): no `▰▱` bar under the requirement line, «💰 За роботу» right below it
  - the noon notice and the capital hint name «Ворожки»; the workshop's description names the ore
  - (11-22) with «Гадюча отрута» taken, «Мала настоянка»'s card ends «⚠️ Взяте замовлення: Гадюча отрута — 1/1»; with
    «Ковальська руда» taken, the smelt's card ends with its line; with «Мисливські припаси» taken, a meat dish's card
    carries «⚠️ Взяте замовлення: Мисливські припаси — N/6» under its ingredients; a full bag's ore find reads «4 🟤 Залізна руда»
    without «+» and bold, then «Сумка повна — лишається на землі.»
  - `/content`: 43 decrees, 19 quests, hash `a06463ff` (`58430cf4` before the arena's parry, `4380e205` before the jobs' XP curve)
  - the arena (11-15): its home prints «📜 Правила герцю» under the stats in ten lines, the technique named by the class and free,
    «на 100% сили», «3 пропуски»; in a duel an Attack into a Defend reads «💢 X: атаку парировано» beside «🛡 Y: парирування й відповідь —
    N ОЗ», a missed timer's Defend parries and answers nothing, the opening's cycle line ends «🛡 парирує ⚔️»

## Walk list — shipped surfaces nobody has opened

Moved here from `Prompt.md` on 2026-09-20: it had reached 261 lines, 53% of the session
primer, and a QA checklist read at the start of every session is not a primer. Grouped by
what shipped when, newest first.

**2026-12-24:** the migration's statement and the window's `UPDATE … RETURNING` ran on the server's `artania_test` in a rolled-back transaction before the restart; the sale and the smelt did
not. The sale to the fortune teller, the Master's smelt and his lesson
went out without a database rehearsal (asked 2026-12-23, not answered; the embedded Postgres needs the owner's yes) — each writes silver and items, so a complaint about one is read first.

**Added 2026-12-29 — asking to join a guild (`spec-guild-house.md` §14; NOT live: Swift, Lingo and a MIGRATION `CreateGuildRequests`, a restart):**
- [ ] «📜 Список гільдій»: a card a guild; «✉️ Подати заявку» below level 7, to a full guild and with a guild of one's own is refused; sent, the button is «❌ Забрати заявку».
- [ ] The notice reaches the leader and both officers; tapped in the forest, in a fight and in ⚙️ it works; the other two copies say it is answered and lose their buttons.
- [ ] A request to a second guild: the card warns, the first guild's notice is dead. Accepted: the player is told and, in the Guildhall, holds the member's keyboard.
- [ ] «⚙️ Керування» → «✉️ Заявки (1)»: the list, the card, both answers, «🔙 Назад»; a full guild refuses and keeps the request. An invitation still lets in as before.
- [ ] «👤 Профіль»: «🐺 Гільдія «Вовки» [ВВК] · Ватажок» under the estate; without a guild no line.

**Added 2026-12-29 — a beast past its own ground (`spec-bestiary.md` §18; LIVE since the 2026-12-29 21:19 restart):**
- [ ] A walk to km 20: beside the bison now and then a viper, an eagle, a boar, a fox, a moose or a stag — about three meetings in ten; on km 1–4 nobody new. The 🏕 report the same.
- [ ] «📖 Довідник» → «🐾 Звірі»: «Тут звір удома. Далі вглиб він теж трапляється, тільки рідше.» under every page, above «📖 — повний досвід».
- [ ] About a week after the restart, against the read of 12-28 (`.memory/rebalance.md` → "Beasts past their own ground"): wins by beast, the mean km, XP an active hour, hides and meat a day.

**Added 2026-12-27 — the tarot's odds by level (`spec-vigor-chance.md` §7; LIVE since the 2026-12-29 21:19 restart):**
- [ ] «🔮 Ворожка»: a card is dealt as before, the free one and the second.

**Added 2026-12-27 — the ratings' first fifty (LIVE since the 2026-12-29 21:19 restart):**
- [ ] 📓 → 🏆 Рейтинги → ⚔️ Рівень: «◀️ 1/5 ▶️», ◀️ from page 1 opens 5/5, its last row the 50th; an account below it reads its own line under every page.
- [ ] An old «▶️» left in chat on a page past the fifth opens the fifth.

**Added 2026-12-27 — the guild's house (`spec-guild-house.md`; LIVE since the 2026-12-29 21:19 restart). Its SQL was rehearsed on
`artania_test` on 2026-12-29 at the tree of `8d1aece` (25 checks in a rolled-back transaction, two gifts at once) and at `db02234` (15, the raising and the portions); no screen has been opened, so walk it with two accounts first:**
- [ ] Founding: from level 10, 3,000 🪙; the name, then the tag («вв», «вв1», a taken one, «BBK» beside «ВВК» are refused and asked again, nothing paid); `[ВВК]` on every rating.
- [ ] The emblem: 🐺 passes; «🐺🐺», a word, a sticker and an emoji another guild has are asked again; 🎲 and ❤ pass; the last question shows the guild and the silver, «🔙 Інший герб» goes
      back, two fast «✅ Заснувати гільдію» pay once; «🐺 Вовки» as a NAME is refused. The emblem on the hall, the house, the list, the ratings, an invitation, `/card`.
- [ ] An invitation to a player below level 7 is refused, and so is accepting one; the thirteenth member at house level 1.
- [ ] «🏰 Дім»: a gift by the button, by a typed number, a number over what is missing; a second tap gives nothing; silver from the purse and, for the leader, from the treasury;
      Two members giving the last boards at once: the house grows once and nobody pays for what was not missing.
- [ ] The last piece: «Усе для дому 2 рівня зібрано»; the leader and the officers get the message and the button «🏰 Звести дім 2 рівня», a Ратник the line who can; two fast taps
      raise one level. Then every member is told, «🍲 Трапезна» opens at 2 and «📜 Дошка справ» at 3; a new heap is empty.
- [ ] The pot: only the dishes one knows; two choosing at once — one pot; the officer's cancel puts the food into the vault, a full vault refuses; «🥄 Насипати порцію» — five quick
      taps are five units in the bag and «+1 …» each; a full bag refuses, with the wagon in town it goes there; the tenth empties the pot.
- [ ] The board: a win, a step, a 🏕 run and a job move it; 401 wins of one player count for 400; «🎁 Забрати» pays once; Monday 12:00 turns the week and last week's silver waits.
- [ ] Handing over: the question, both told, the old leader an officer; «🔙 Назад» of the list draws «⚙️ Керування» over it. «🏰 Гільдії» in the ratings: names alone, no medals.
- [ ] Disbanding, leaving and 👢 ask first; «🔙 Назад» under the expulsion's question brings the card back, the card's own the list; two fast taps on «👢 Так, вигнати» expel once and keep the receipt.
- [ ] «👥 Керувати»: one button a person, the card behind it; 🎖 / ⬇️ redraw the same card, two fast taps change the rank once and «… тепер хорунжий.» stays; with every place
      taken the card says «Хорунжих: 2/2» and has no 🎖; an officer sees plain members alone, with 👢 alone.
- [ ] «👥 Учасники»: 👑 and 🎖 alone, a plain member's name bare. «Ваше звання»: 👑 Ватажок, 🎖 Хорунжий / Хорунжа, 🧑 Ратник / Ратниця; a woman raised and lowered reads «хорунжа» in both messages.
- [ ] `/content`: schema v39, hash `700a208a` (the tarot's odds and the beasts past their ground with it); the guide's «🏰 Гільдії».

**Added 2026-12-25 — an outgrown beast pays less, and leaner drops from the moose on (`spec-bestiary.md` §17; `572dbf8` · `662ff1e`; LIVE since the 2026-12-25 21:46 restart):**
- [x] *(2026-12-25 21:56, four live walks of levels 7, 10 and 15: the XP stored equals the rule's to the unit)* A win over a beast 6+ levels below pays the table's XP; one 5 or fewer below pays in full.
- [ ] A 🏕 run's XP falls the same way.
- [ ] A moose or deeper gives 1 or 2 🥩, or none; the line, «Принесено:» and the bag agree. The boar still gives one.
- [ ] «📖 Довідник» → «👤 Персонаж» → «✨ Рівні»: «різниця до 5 рівнів досвіду не зменшує…»; under every page of «🐾 Звірі» one line «📖 — повний досвід…».
- [ ] About a week after the restart: XP an active hour at levels 14–17 (9,300 before) and the share of their walks past km 25 (17% before).

**Added 2026-12-24, late evening — the hunter's fire (`spec-winter-forest.md` §2.19; `a0e835e`; LIVE since the 2026-12-25 21:46 restart):**
- [ ] 🥩 ×2 and 🥔 ×5 in the bag: «🍗 Засмажити 🥩 ×2» and «🍠 Спекти 🥔 ×3»; the meat first — its receipt, «Жару вистачить ще на 1.», «🍠 Спекти 🥔 ×1»; then both receipts, no buttons.
- [ ] A double tap on one button roasts once; the next step after a half-used fire takes the buttons and keeps the receipts; «Принесено:» at the door lists 🍗 and 🍠.
- [ ] Only 🥔 in the bag: the offer comes (a talk before). Neither: a talk, and the fire may come again. With «Мішок картоплі» taken the ⚠️ line stands under the offer.

**Added 2026-12-24, evening — a window lit once a day (`d0a7d67`; LIVE since the 2026-12-25 21:46 restart):**
- [ ] The host after the day's third carol: «🕯 Миска порожня — вікно згасло. Сьогодні у вас уже колядували тричі, засвітити знову можна після 12:00.»; on «🏰 Маєток» the line
      stands and «🕯 Засвітити вікно» does not; an old «Засвітити» in chat answers it in a popup and takes no nuts. After 12:00 the button is back.
- [ ] A bowl that empties on the day's first or second carol (begun the day before): «Засвітити знову можна тією самою кнопкою», and the button lights it.
- [ ] A bowl lit twice before the restart: «Вікно світить · … · сьогодні колядували: 3 з 3»; after 12:00 it is on the carolers' list.

**Added 2026-12-24, evening — the deer's tracks at 0.42 (LIVE since the 2026-12-25 21:46 restart):**
- [ ] On a walk the deer is out on, about every other quiet step before it carries a tracks line; none under a fight's step, none after a bow.

**Added 2026-12-24, evening — the carols' bonus in the list of plots (`c1ee777`; LIVE since the 2026-12-25 21:46 restart):**
- [ ] «🏰 Маєток» → «🌾 Ділянка» after a carol: «⛏ Ділянка 3 · Рудня, рівень 3 — 2/21 🪨 · 🎶 +8 · 1/12 🟤 · 🎶 +4»; a plot nobody caroled keeps its row; after a harvest the mark is gone.

**Added 2026-12-24 — the carols before their first evening (`event-christmas-2026-part2.md` §9; LIVE since the 2026-12-24 15:02 restart):**
- [ ] 17:00: the star's notice — the story, «🕯 Чекаєте колядників?», «🎶 Йдете колядувати?»; both paths lead where they say.
- [ ] 🏛 Столиця → 👑 Замкова → 👑 Палац → «🌟 Колядувати»: «🕯 Нік — «Маєток»», ten a page, «◀️ 1–10» / «21–30 ▶️» only past ten windows; no «За ніком»; «🔙 Назад»
      from a window opens the page it was picked on.
- [ ] On the way there «⏳ Статус»: «🎶 До маєтку «…» ще N.»; on the way back «🐎 До столиці ще N.».
- [ ] Two carolers and a window with one portion: the second one's tap reads «Тут сьогодні вже відколядували. Оберіть інше вікно.» and the list is redrawn without it.
- [ ] ~~The host after the third carol of the day: «🕯 Миска порожня — … Нові колядники прийдуть після 12:00.»~~ (reworded the same evening — the block above)

**Added 2026-12-23, late night — the Master teaches smelting (`spec-master-smelts.md` §8; LIVE since the 2026-12-24 15:02 restart):**
- [x] *(2026-12-24 15:03: 38 = 38, none below level 3; the log says 38)* **Right after the restart, the table:** `SELECT count(*) FROM learned_recipes WHERE recipe_id = 'recipe.smelt_iron'` equals `SELECT count(*) FROM users WHERE estate_level >= 3`;
      the log says «TeachSmeltToWorkshopOwners: N workshop owner(s) know the smelt».
- [ ] An account with a workshop from before: the smelt works as it did, no lesson in the Master's menu.
- [ ] An account that reaches estate level 3 after it: «🔩 Шматок заліза» without «✅» and the modal «Ви ще не вмієте плавити руду…»; an old smelt card in chat — the same modal.
- [ ] His menu: «🔥 Урок: плавити руду», «✅» with 4 🟤, 2 🪵 and 30 🪙 in the bag; short of one — its modal. The lesson: the banner, his words as a message of their own, the
      button gone, the workshop smelting. A double tap pays once. Below estate level 3 there is no button.
- [ ] The paid smelt for 10 🪙 works before the lesson and after it; the lesson moves neither «Руки майстра» nor «Виплавка».

**Added 2026-12-23, late night — Міцна настоянка at 25% for 30 minutes (LIVE since the 2026-12-24 15:02 restart):**
- [ ] Her card, the bag's card and the guide: «🍖 +30% Снаги · 25% шанс не витратити снагу · 30хв»; drunk — the profile's clock starts at 30 minutes; a bottle drunk before the
      restart keeps its hour and its 50%.

**Added 2026-12-23, late night — the repair halved (LIVE since the 2026-12-24 15:02 restart):**
- [ ] «🛠 Майстер» → «⚒️ Полагодити»: a jerkin asks 1,5 🪙 a missing point (20/50 — 45), a weapon half its missing points; the silver taken is the silver asked; the armour's
      maximum still falls by 1. The guide's «🔧 Знос і ремонт»: «зброя — 🪙 0,5 за очко», «броня — 25% її ціни».

**Added 2026-12-23, late night — the arena's five leagues (LIVE since the 2026-12-24 15:02 restart):**
- [ ] «⚔️ Ристалище» and «🏆 Честь»: «Честь: 1000 · ліга «Боєць»», everyone's Honor as it was; the guide's «Ристалище» lists the five with their thresholds.
- [ ] `/card` in the players' chat names the same league as the arena — look at a fighter with Honor 900–999 («Боєць»; «Новак» there = the chat bot was not restarted).

**Added 2026-12-23, night — «💬 Чат гри» in five more places (LIVE since the 2026-12-24 15:02 restart):**
- [ ] The last line, a link that opens the chat: «👑 Замкова», «🏘 Поділ», «🍺 Шинок» and «🛒 Базар» (their first screens, after «🔙» from an inner one too), the restart
      notice. No chat card under the Market (it goes as text) nor under the notice. Not on the inner screens, the estate or the registration's welcome.

**Added 2026-12-23, night — «🏃 Звіт розвідки» (LIVE since the 2026-12-24 15:02 restart):**
- [ ] Home from a walk: the arrival line, then «🏃 Звіт розвідки» — depth, ОЗ and Снага before → after, 📖, 🪙, «Події в поході (N)», 🍴, «Принесено:» last with
      «📦 Викласти на склад», whose result still lands under the list. A flee is «🏃 втеча», the cub's chase «🐺 прогнано», a meeting its own icon.
- [ ] A tincture drunk on the walk: «🧪 Дорогою випито: 🌿 …», not «з'їдено». Hunger: «🥀 Голод точив вас …».
- [ ] A death: the round, the loss, then the report without ОЗ and without «Принесено», the lost fight in the events («💀 поразка × 1»), the cub's line last; a death by
      a root or by hunger — no «поразка». Under Сонна настоянка — «Принесено:» and the button.
- [ ] A walk begun before the restart comes home with the older «Принесено:»; turning round at the gate prints none. The 🏕 report reads as it did.

**Added 2026-12-23, evening — the Master smelts ore (`spec-master-smelts.md`; LIVE since the 2026-12-24 15:02 restart):**
- [ ] «🛠 Майстер» → «🔥 Виплавити залізо» for everyone, «✅» after it with 4 🟤 and 10 🪙 at hand; the card on his photo: his words, the two lines, «🔥 Виплавити»,
      «🔥 Усі (N) · 🪙 M» from two pieces, «🔙 До майстра».
- [ ] One piece, then «Усі»: the banner «✅ Виплавлено 4× 🔩 Шматок заліза — у сумку 🎒 · −🪙 40», the card with what is left; a double tap smelts once; short of
      ore or silver — the modal. With the wagon in town its ore counts; with a full bag the iron goes to the bag's freed places.
- [ ] With «Виплавка» taken or «Руки майстра» open — the ℹ️ line, and neither moves after a smelt; with «Ковальська руда» taken — the ⚠️ line; with «Камінь і залізо» open and under
      8 🟤 in the warehouse — «⚠️ Відкритий указ: Камінь і залізо — на складі 3/8 🟤», gone once 8 lie there. The workshop's own
      smelt still counts for both.
- [ ] The guide: «🛠 Майстер», «Майстерня», «Де взяти залізо?». `/content`: schema v36, hash `8925e616`.

**Added 2026-12-23, evening — the fortune teller buys (`spec-teller-buys.md`; LIVE since the 2026-12-24 15:02 restart):**
- [ ] «🔮 Ворожка» → «💸 Продати» under «🧪 Настоянки», with a card to draw and while one waits; the list on her photo: only what is in the bag (and
      on the wagon in town), «🌿 Чебрець · 🎒 6 · 🪙 5»; with nothing — «При вас немає ні трав, ні трофеїв для казана.»; «🔙 Назад» → her screen.
- [ ] A row → «Скільки «Чебрець» продати?», «💰 Продати всі (6) · 🪙 30», a typed number, «❌ Скасувати»; the banner, the list
      redrawn with the new balance. ONE unit: «Продати «Сон-трава» за 🪙 20? Назад Ворожка не продає.» → «✅ Продати»; a word typed → «❌ Оберіть кнопку». A double tap on «Продати всі» sells once. With «Гадюча отрута» taken, 💧 shows the ⚠️ line.
- [ ] A sale to her does not move «Оптовий день» nor the decree that asks for a sale to the trader; the trader himself sells as before, his too.
- [ ] The guide: «🧪 Настоянки» lists the nine prices, «💼 Крамар» and «🐾 Звірі» name her.

**Added 2026-12-23, evening — the cub's reminder (LIVE since the 2026-12-24 15:02 restart):**
- [ ] «🏠 Дім»: «🐺 Вовченя 🥩» before the feeding (without meat too), «🐺 Вовченя 🤍» after it, «🐺 Вовченя» once stroked; stroked first — still 🥩.
      The «🏠 Дім» button itself carries no mark. After 12:00 the 🥩 is back.
- [ ] The first 12:00 after the restart: «🐺 Вовченя чекає вас біля печі: голодне й скучило.»; from the young wolf (6.01) «🐺 Вовк … голодний і скучив.».

**Added 2026-12-23 — the 12-23 release (live since 11:34, nothing walked):** the ration, the chance to spare Vigor and its marks, the hint at 0 Vigor
— their steps stand under Open → "Sparing Vigor is a chance" and "The King's ration"; and here:
- [ ] A technique's price in a fight (3 / 2 / 3); the profile's «відновиться за N хв» against 15 minutes for a full bar; the guide's «🍖 Снага».
- [ ] 25.12 12:00: a first-day cub's teen line and new picture; «🐺 Прожени!» — the beast runs, «📖 +N досвіду», the walk's XP at the door counts it.

**The blocks added 2026-12-03 → 12-15 went live at the move (2026-12-15 19:58: `@artania_gamebot` on a Hetzner server, a fresh
database) — the big test-bot walk was cut short by it, so most of them shipped unwalked; the techniques block at the 2026-12-16 19:25
restart.** The Christmas event's blocks are LIVE since it opened on production 20.12 12:00 (the 11:47 restart; the deer from the 17:02
one) — unwalked. **The blocks added 2026-12-19 → 12-20 went live at the 2026-12-20 restarts** (11:47:57 `2496b2a` — `AddTripStreak`,
`CreateHomeHauls` verified on the table, 111 migrations; 17:02:06 `fdbb21b`).

**Every defect this project has found came from someone glancing at a screen**, not from
running anything, so this is the highest-yield thing available and it costs one session in
Telegram. **Every block is LIVE and unwalked** — the five on top (2026-10-12: the expedition there and
back; 2026-10-11: the silver line, a broken piece and its set, a lone unit needs no quantity, an
apostrophe in a name) since the 2026-10-13 18:54 restart, the six under them (2026-10-11: the Chancellery, the level-up HP
fix, the zlatnyks; 2026-10-10: the repair halved, the fortune teller's dispel, the recipe notebook)
since the 2026-10-11 13:21 restart, the five under them since the 2026-10-09 01:30 restart (the
weapon's own icon with «рівень», the named HP line, the fortune teller, the starving players' four,
the road card). The guild-gate block went live at the 2026-10-07 18:34
restart; the fifteen under it — the three 2026-10-06 blocks (the screen art, the audit's fixes,
the armour ladder), the 2026-10-05 durability and enchant blocks, the 2026-10-04 support-button,
task-ready, Vigor-reward, tarot and weapon blocks, the 2026-10-03 quest-board block, the two
2026-10-03 arena blocks, the estate block and the 2026-10-02 tier-2 block — at the 2026-10-06
21:39 restart; the six 2026-09-27/28 blocks under them at the 2026-09-28 22:11 restart. Since
2026-10-07 real newcomers walk the opening every day; their screens are not this list's blocks.
**The four blocks added 2026-11-05 → 11-07 went live at the 2026-11-07 21:16 restart** (`11d16bb`, schema v32; `AddSleepWard` and `AddVigorThrift`
verified on the table). **The blocks added 2026-10-24 → 10-31 (the autumn road down to a plot's cost) went live at the 2026-10-31 02:01
restart** (`20f5681`, schema v29; the holiday's three migrations verified on the tables). **The twelve
2026-10-20/23 blocks under them went live at the 2026-10-23 22:46 restart** (`7ac11f0`, schema v25; `AddExplorationHaul` verified on the table). **The four
blocks under them** (the 2026-10-17 wealth board, welcome and leaderboard pages, and the 2026-10-13
barrier) went live at the 2026-10-17 17:40 restart.

**Added 2026-12-19 — the players' asks (committed `1a764b2` … `7bda056`, LIVE since the 2026-12-20 11:47 restart):**
- [ ] A walk: never three trips (🦵 / in winter 🧊) in a row; two still happen. The 🏕 report's «ожеледь × N» unchanged in shape.
- [ ] 👤 Профіль with a Compass: «🧭 1 компас» / «2 компаси» / «5 компасів» under the zlatnyks; none without one.
- [ ] Each Chancellery purchase short of zlatnyks (class, both charters, Бричка, Скакун, Компас): the modal's second line
      «Як отримати златники — ⚙️ Налаштування → 💛 Донат.».
- [ ] 📖 Довідник → 🌲 Ліс → 🐾 Звірі: four pages (1–10 / 11–20 / 21–30 / від 31 км), arrows naming the next ranges, a blank line between
      beasts, the second line in italics; 🏰 Маєток → 🏡 Рівні маєтку: «· 1–5» and «· 6–7», «рівні 6–7 ▶️».
- [ ] 📓 → 🏆 Рейтинги, every board, and the Ристалище's «Найкращі бійці»: «🥇 🏹 Nick — 11», your line «⚔️ Ви».
- [ ] **The width check (the owner, on a phone):** 🎒 Сумка → 🍖 Їжа and 🧪 Настоянки, the Базар's «🛒 Купити на базарі», a guild
      vault picker — no label cut, no blank line under the title. Tune `ScreenWidth.fillersPerUnit` / `buttonPadding` / `maxUnits` if so.
- [ ] 💼 Крамар's board at L1–2: «Мішок картоплі» can come up (3× 🥔 → 21 🪙); «Оптовий день» only from L13; a level 6–12 player
      already holding it can still turn it in.

**Added 2026-12-20 — the holiday's copy (the owner; Lingo — a RESTART, not `/reload`):**
- [ ] The opening notice: «❄️ Уночі впав великий сніг — …» (no «перший»), the fortune teller's words going on «… Неподалік від маєтку
      скажена вовчиця лишила по собі живе маля, без піни на писку. Маля, яке зігріли й нагодували, не забуває
      теплої руки».
- [ ] «🐾 Забрати додому»: «🐾 Вовченя гріється у вас за пазухою й тихо сопе. Удома для нього знайдеться місце біля печі: 🏰 Маєток →
      🏠 Дім → 🐺 Вовченя.» — and the path is true: the button is in «🏠 Дім» at estate level 1.
- [ ] A lit window: «🕯 Вікно засвічене. У мисці куті: 🥣 3 — …»; the manor's line «🕯 Вікно світить · у мисці куті: 🥣 N · …»; the host's
      message after a carol «… У мисці лишилось куті: 🥣 N.»
- [ ] 🏰 Палац → «Колядувати»: each window's button reads «🕯 «Маєток» — Нік» (AMENDED 12-24: the nick first), no «· сьогодні …»; the windows nobody has caroled today
      still come first.

**Added 2026-12-20 — no «🎁 Обдарувати» / «🙏 Подякувати» (the owner; `event-christmas-2026-part2.md` §6; Swift + Lingo — a RESTART):**
- [ ] Two accounts. The caroler's «🎶 Заколядувати»: one message — «🎶 Ви заколядували під вікном маєтку «…».», «🌟 Ви отримали: 🥣 Кутя,
      🌟 світло (усього 🌟 N).», the carols left, the road back; the kutia on the warehouse (else the bag, else «Кутя не вмістилася…»).
- [ ] The host: «… колядує під вашим вікном …» and «🌟 Світло: +1 (усього 🌟 N). У мисці лишилось куті: 🥣 N.» — no question, no buttons.
- [ ] The next 12:00: the caroler gets no second «Світло з маєтку «…» дійшло…» (paid once); the light board counts 1 🌟 each side.

**Added 2026-12-21 — «Піти» keeps the deer; one walk in five (in four since 2026-12-23), one in two once left; at most km 20 (the owner; part 2 §8; the keep, the
once-a-walk and the cap LIVE since the 20:02 restart; the two chances Swift + data — a build and a RESTART):**
- [ ] Meet the deer, «🚶 Піти»: the rest of that walk never meets it again; a later walk it is out on (1 in 2 once left; 1 in 5 before
      meeting it, never the day's first) meets
      it on the SAME km (`event_deer.outcome` `left`) until 12:00; at 12:00 a new km as for everyone. «🙇 Вклонитися» ends the day.
- [ ] A player banked past km 20 draws the deer at km 20 at most; one drawn above 20 before the build is redrawn at its next walk.

**Added 2026-12-20, afternoon — the deer from 20.12 17:00 (the owner; part 2 §7; data + Lingo — a RESTART):**
- [ ] 20.12 17:00: «🦌 Мисливці з Пущі кажуть… може, тому й маля під її боком лишилося здоровим.» to every player, once. After it a walk: never the game day's first; then tracks
      («На снігу старі сліди…») and the meeting on one walk in ten. 21.12 12:00: the new-day message carries «🦌 Кажуть, у лісі знову бачили…».
- [ ] 24.12 17:00: «🌟 Святвечір…» ends at «…засвітіть вікно.» — no 🦌 paragraph.
- [ ] The meeting's buttons: [🙇 Вклонитися] [🗡 Вбити] [🚶 Піти] for a warrior, 🏹 for an archer, ⚡ for a mage; the question «🗡 Вбити
      оленя? …» with [🗡 Вбити] [🔙 Ні]; the kill «🗡 Олень падає в сніг…» and the antler line.

**Added 2026-12-20 — every friend on «👥 Запросити друзів» (a player's ask; the owner's pick: twenty a page; LIVE since the 2026-12-20 11:47 restart):**
- [ ] With 8 friends: all eight listed, no «…і ще», no arrows. With 21+ (a test DB): «21–40 ▶️» under the list; page 2 «◀️ 1–20»; the
      newest first; «🎁 Забрати» and «📤 Поділитися» still under it; an old arrow on a shrunk list lands on the last page.

**Added 2026-12-20 — «Зимові знамення» dates set (the owner): opens 20.12 12:00, «Святвечір» 24.12 17:00, closes 8.01 12:00 (data only, `/reload`):**
- [x] ~~First on the test bot on the Pi~~ — production opened it by the 2026-12-20 11:47 restart instead (the owner's pick; the Pi's test
      bot was down since its 03:53 reboot).
- [x] 20.12 12:00: «❄️ Уночі впав великий сніг…» marked for 100 by 12:01 (103 by 17:03); the log: only 403s from blocked chats; 40 cubs
      found by 17:03.
- [ ] A cub found on 20.12 shows the puppy on 22.12; the 12:00 message carries its line.

**Added 2026-12-19, late night — the developer's gifts `/silver`, `/give`, `/items` (the owner's picks: onto the warehouse, an id + `/items`,
a preview first, the player's standard line alone; LIVE since the 2026-12-20 11:47 restart):**
- [ ] `/silver 500 <a nick>`: «👤 Гравець: … · рівень N», «🪙 Нарахувати 500 срібників? Зараз у гравця: …», «Гравець побачить: 🪙 Вам нараховано
      500 срібників.», «✅ Надіслати» / «❌ Скасувати». ✅: the receipt with the new balance and «Повідомлення доставлено.»; the player gets the line
      and their profile shows the sum even if they tap at once. A second tap on ✅ (or ❌ after ✅): the toast «Вже виконано — дивіться повідомлення.», the receipt stays. ❌: «❌ Скасовано.» After a restart
      an old ✅: «Це підтвердження вже не діє…».
- [ ] `/items юшка` lists «🍲 Юшка мисливця — food.hunters_stew»; `/give 3 food.hunters_stew <a nick>` → the preview with «Склад гравця: M/cap»,
      ✅ → «📦 На ваш склад покладено: 🍲 Юшка мисливця × 3.» on the player's side, the dish on the warehouse. A warehouse without room: refused
      with the free count. A class weapon id: refused. A wrong nick, a wrong id, a bare `/silver`: the usage or the reason.
- [ ] A player who blocked the bot: the gift lands, the receipt says «не доставлено».

**Added 2026-12-19, late night — «💬 Чат гри» (the owner's pick of four; LIVE since the 2026-12-20 11:47 restart):**
- [ ] 🏛 Столиця: the line under the square reads «💬 Чат гри», the emoji inside the link; the tap opens the game's chat.

**Added 2026-12-19, late night — the meal button counts the warehouse at home (a player's ask; the owner's picks: the bag first, the
short guide line; LIVE since the 2026-12-20 11:47 restart):**
- [ ] At the manor, 🎒 Сумка → 🍖 Їжа → a food held in both stores (3 in the bag, 20 in the warehouse, Vigor short): the card reads
      «🎒 У сумці: 3» then «📦 На складі: 20», the button «🍴 До повної снаги (N)» counts both. Tap: the bag's units go first, then the
      warehouse's; with the bag emptied the card closes back to the list, the banner names the meal.
- [ ] The same card in town, on the road, on a walk (the trail bag) or during a 🏕 run: no «📦» line, the button counts the bag alone.
- [ ] «🍴 Зʼїсти» (one portion) still takes from the bag. A card drawn in town and tapped at home redraws with the new N, eating nothing.
- [ ] 📖 Довідник → 🛡 Спорядження → 📦 Склад ends «Удома кнопка «До повної снаги» на картці їжі в сумці бере і зі складу.»

**Added 2026-12-19, night — «📦 Викласти на склад» under a return's list (a player's ask; the owner's picks: exactly the list, both returns,
the label; LIVE since the 2026-12-20 11:47 restart):**
- [ ] Walk home with finds: «👇 Оберіть, куди далі» (the hub's keyboard), then «🏰 Ви повертаєтеся додому…» with «Принесено:» and
      «📦 Викласти на склад» under it. Tap: the same message keeps the list, the button goes, the last line reads «✅ Викладено N одиниць
      на склад · 📦 Склад: M/200 місць»; the bag holds what it did less exactly the listed units (a brus carried from home stays).
- [ ] A walk home empty-handed (or only 🪙/📖), and a turn at the gate: one message as before, no button, no extra line.
- [ ] A 🏕 run home with finds: the pushed report carries the button itself. A run the governor died on: no button — unless under
      Сонна настоянка: the report's list carries it. An active walk's death under the ward: «👇 Оберіть, куди далі», then the death
      screen («Сонна настоянка…», «Принесено:») with the button; a death without the ward: one message, no button.
- [ ] Eat or sell part of the list, then tap: only what is left of it goes. Sell all of it: «У сумці вже немає нічого з цього списку.»
      and the button goes. A full warehouse: the «Склад заповнений» modal, the button stays; a nearly full one: «📦 Викладено 9 одиниць —
      далі склад заповнений (200/200).», the button goes, the rest in the bag.
- [ ] Two walks without tapping: the first message's button is taken away when the second return arrives. The old button kept in
      chat anyway (a tap before the edit landed): «Цей список уже викладено або замінено новішим.»
- [ ] Tap it from the forest, on the road or in town: «📦 Склад — у маєтку: …», nothing moves. A double tap moves once.
- [ ] The warehouse's own «📦 Викласти все» with ONE unit: «Викладено 1 одиницю на склад ⬆️» (was «1 одиниць»).

**Added 2026-12-19, night — a recipe stays in the journal (a player's ask; the owner's picks: recipes only, the cap kept at 3; LIVE since the 2026-12-20 11:47 restart):**
- [ ] 🏠 Кухня → a dish → «📌 У нотатник», cook it once: 📓 → 📌 Рецепти (1) still lists it, its line counting what the next one lacks; the
      dish's card still reads «📌 Прибрати з нотатника». The same for a workshop craft (🔩 Шматок заліза) and for a tincture brewed at Ворожка.
- [ ] «❌ <name>» in the journal, or «📌 Прибрати з нотатника» on the card, takes it out; an upgrade's note (Сумка → рівень N) still goes by
      itself once reached. With three notes, a fourth pin gets the old modal.

**2026-12-17 23:5x — the Christmas event POSTPONED** (the owner): every date a year on as a placeholder (`events.json`, opens
2027-12-18); waiting for the owner's dates — then set all of them (part 1, part 2's «Святвечір» on 24.12, the farewell), refresh
`spec events --event christmas_2026` in both specs, and `/reload`.

**Added 2026-12-17 — the level board ranks on XP (LIVE since the 23:44 restart, unwalked; Swift only, no migration):**
- [ ] 📓 → 🏆 Рейтинги → Рівень: two players on one level stand on two places, the one with more XP into the level above; the rows print
      the level alone («🥇 A — 12», «🥈 B — 12»); two with equal level AND XP share a place, and the next takes its own position.
- [ ] Page 2 of the board continues the places of page 1 (no «🥇» at the top of page 2); the viewer's own line under the rule has the
      same place as their row on the board.

**Added 2026-12-17 — the walk's XP (LIVE since the 23:44 restart, unwalked; Swift + uk/en, no migration — `exploration_state.haul` is JSON and an older haul decodes with 0):**
- [ ] Win two fights on an active walk and go home: «Принесено:» ends with «📖 +N досвіду», N the sum of the fights' own «+N досвіду» lines
      (a tarot card's multiplier included); a walk that only fought no longer reads «з порожніми руками».
- [ ] Die after a win: under «Ліс забрав…» (or «Сумка була порожня…») «📖 +N досвіду за похід — смерть його не забирає.»; under Сонна
      настоянка the door's list below names it instead.

**Added 2026-12-17 — the Compass (LIVE since the 23:44 restart, unwalked; Swift + uk/en + `treasury.json`, one migration `CreateDeathStashes` — rehearsed on a scratch
Postgres 2026-12-17 with the Skakun's and the Brychka's, `spec-compass.md` §9). The owner's price (12-17): 20 🟡:**
- [ ] 🟡 Канцелярія lists «🧭 Компас · 🟡 N»; its card: the scribe's lines, «🧭 Компасів у вас: N», «🟡 Ваші златники: N», «🧭 Купити · 🟡 N»;
      the question with `✅/❌ 🟡 Златники (have/N)`; «✅ Купити» → «✅ Компас ваш · 🟡 −N, залишилось M.»; a double tap buys one.
- [ ] Die in the forest at km N with things in the bag: the death screen as before. Without a Compass the edge says nothing; with one:
      «🧭 Стрілка компаса тягне до N-го км: там ваші речі.»
- [ ] Walk to km N (out or home): the step reads «🧭 Стрілка компаса завмерла.», no fight; under it «🧭 Компас тремтить: тут ваші речі.»
      [🎒 Відкрити схованку] → the list, «вільно в сумці N», each row a button (gear with its wear and +N), «📥 Взяти все, що влізе».
- [ ] With a nearly full bag: a row takes what fits; «Взяти все» gear first; a full bag → «У сумці немає місця: вільно 0.»; eat or
      discard and take again; the door's «Принесено:» lists what came back; a piece keeps its wear and enchant.
- [ ] Step on after opening: «🧭 Компас розсипався. Решту ліс лишив собі.»; the edge no longer names the km; «Компасів у вас» one less.
- [ ] (2026-12-18, LIVE since 09:38) Step on WITHOUT opening: «🧭 Ви пройшли повз схованку: компас лишився з вами…»; the edge still names the km, the count
      unchanged; stepping back onto the km finds it again.
- [ ] Several quick «Крок» onto the km: the ones sent before the find appeared get the find's lines again and keep the stash.
- [ ] A second death before the find replaces the stash; a death with an empty bag keeps it; a death under Сонна keeps it; a 🏕 death
      leaves one at its km and a 🏕 run walks past it; a flee back onto the km finds it.
- [ ] `/help` → the death page's paragraph, «🟡 Златники» and the palace name the Compass.

**Added 2026-12-17 — the Skakun (`aa63b39`, LIVE since the 23:44 restart, unwalked; Swift + uk/en + `stable.json` + `treasury.json`, one migration
`AddHorseFastUntil` — rehearse it off production; `spec-skakun.md`). The owner's prices (12-17): 20 / 100 🟡 for a day / a week, no month:**
- [ ] 🟡 Канцелярія lists «🏇 Скакун · від 🟡 N» under the Brychka; its card: the «подорожня» (1хв · 2хв · 3хв), «🟡 Ваші златники: N»,
      «🏇 1 день · 🟡 N» …
- [ ] A length → «🏇 Найняти скакуна на … за N златників?» with `✅/❌ 🟡 Златники (have/N)`; «✅ Найняти» → «✅ Скакуна найнято на … ·
      🟡 −N, залишилось M.» and the card again with «Скакун ваш ще …»; short → «Не вистачає златників: have/N»; a double tap pays once.
- [ ] With a silver Rysak already running: the card and the stable say «Скакун ваш ще …, далі рисак ще …»; the plain time is not lost.
- [ ] No wagon: the estate's door asks nothing, the road takes 1хв both ways, the road card «🏇 Скакун ще …», the profile «🏇 Скакун: ще …».
- [ ] With a plain silver wagon: the door asks «🐎 Верхи · 1хв» / «🫏 З возом · 3хв»; with the wagon the road is 3хв.
- [ ] With the Brychka running: the door asks nothing (1хв with the wagon); the Skakun's question warns «Бричка ваша ще … — з нею дорога
      й так 1хв.»; the Brychka's question warns «Скакун ваш ще … — поки є бричка, він вам не потрібен.»
- [ ] The stable: the Rysak's question warns «Скакун ваш ще … — цей найм почнеться після нього.»
- [ ] When the Skakun ends with nothing after it: «🏇 Оренда скакуна скінчилась.»; with a Rysak part after it: no notice, the next trip 1хв 30сек.
- [ ] `/help` → «🟡 Златники», the palace and the stable name the Skakun («Найшвидші — бричка й скакун…»).

**Added 2026-12-17 — the Brychka (committed at placeholder prices, LIVE since the 23:44 restart, unwalked; Swift + uk/en + `stable.json` + `treasury.json`, one migration
`AddWagonFastUntil` — rehearse it off production; `spec-brychka.md`). The owner's prices (12-17): 30 / 150 🟡 for a day / a week, no month:**
- [ ] 🟡 Канцелярія lists «🫏 Бричка · від 🟡 N» under the charters; its card: the «подорожня», «🟡 Ваші златники: N», «🫏 1 день · 🟡 N» …
- [ ] A length → «🫏 Найняти бричку на … за N златників?» with `✅/❌ 🟡 Златники (have/N)`; «✅ Найняти» → «✅ Бричку найнято на … · 🟡 −N,
      залишилось M.» and the card again with «Бричка ваша ще …»; short → «Не вистачає златників: have/N»; a double tap pays once.
- [ ] With a silver wagon already running: the card says «Бричка ваша ще …, далі віз ще …»; the plain time is not lost.
- [ ] The estate's door asks nothing; the road takes 1хв both ways (the road card); the warehouse, the bag and the profile read
      «🫏 Бричка: N/200 · ще …».
- [ ] The stable: «🫏 Бричка ваша ще …, далі віз ще … · на возі …»; the Rysak's question warns «— з нею дорога й так 1хв.», the wagon's
      «— цей найм почнеться після неї.»
- [ ] When the Brychka ends with nothing after it: «🫏 Оренда брички скінчилась.» and the carter's delivery; with a plain part after it:
      no notice, the next trip 3хв and the door asks again.
- [ ] `/help` → «🟡 Златники», the palace and the stable name the Brychka.

**Added 2026-12-16 — the registration funnel (`d20d0f4`, LIVE since the 2026-12-16 23:24 restart; Swift + uk/en + `tuning/time.json`, one migration
`AddRegistrationNudge` — rehearse it off production before the restart; auto-memory `project-registration-funnel`):**
- [ ] A new account: after the gender, the welcome ends «✏️ Напишіть ім'я у відповідь — від 2 до 20 символів.» with «✅ <your Telegram
      first name>» under it; the tap registers that name exactly as typing it would. A profile name another player holds → no button,
      the line adds «Ім'я «…» уже зайняте — додайте до нього слово чи цифру.»; a name the rule refuses (℣iktor) → no button, no extra line.
- [ ] Type a taken name → «❌ Ім'я «…» уже зайняте. Додайте до нього слово чи цифру, наприклад «… 7».» (the example without the end emoji).
- [ ] The estate step ends «✏️ Напишіть назву маєтку у відповідь — від 2 до 30 символів.»
- [ ] Leave a step for an hour → ONE «⏳ …» line for that step with «▶️ Продовжити», which shows the step again (mid-dog-fight: the fight
      with its buttons); no second reminder, ever. After the deploy the accounts already standing in registration get theirs within a
      minute — verify `users.registration_step_at` / `registration_nudged_at` on the TABLE, and the `[REG] … reminded` lines.
- [ ] The log: `[REG] <id> step a → b` on every move, `[REG] <id> name refused (…): «…»` on every refusal.
- [ ] `/start` on any registration step (and Telegram's «Start») → that step again, nothing reset; mid-dog-fight → the dog again at full
      HP. A restart sends nothing to an account in registration (no «бот перезапущено», no «/start» button).

**Added 2026-12-16 — the rename charters in the Chancellery (`7efd29e`, LIVE since the 2026-12-17 23:44 restart, priced 50 / 50; Swift + uk/en + `treasury.json`, no migration, schema
v35 stays; `spec-chancellery.md`). The owner's prices (12-17): 50 / 50 🟡:**
- [ ] 🟡 Канцелярія lists «📜 Грамота про зміну імені · 🟡 N» and «📜 Грамота про зміну назви маєтку · 🟡 N» under the class change.
- [ ] The name's card: the title, «Писар перепише ваше ім'я…», «Зараз: <nick>», `✅ 🟡 Златники (have/N)` (❌ when short),
      [✏️ Вписати нове ім'я] [⬅️ До канцелярії].
- [ ] [✏️ Вписати нове ім'я] → a message «✏️ Напишіть нове ім'я (2–20 символів).» with [❌ Скасувати]; «❌ Скасувати» takes it, the card stays.
- [ ] Type a double space / a «<» / one letter → the question edits itself with registration's line and waits; type your own nick →
      «❌ Це ваше теперішнє ім'я…»; another player's nick in another case → «❌ Це ім'я вже зайняте…».
- [ ] Tap «🏰 Маєток» on a stale estate keyboard while the question is open → not taken as a name; the question still waits.
- [ ] A good name → the question goes, the palace bubble reads «📜 «old» → «new»», the price and «Повернути старе ім'я можна лише ще
      однією грамотою, якщо його ніхто не візьме.», [✅ Скріпити печаткою] [✏️ Інше ім'я].
- [ ] Seal → «✅ Тепер ви — «new». 🟡 −N, залишилось M.», the Chancellery redrawn; the profile, the leaderboards and the arena name you
      anew; a second account can take the OLD nick at once. One row in `zlatnyk_purchases` («old → new», the old nick as the buyer).
- [ ] A double tap on the seal pays once; the old preview's seal after the rename buys nothing; short of zlatnyks → the modal
      «Не вистачає златників: have/N», and after a top-up the same seal works.
- [ ] «✏️ Інше ім'я» → the card is drawn back and a new question asked.
- [ ] A taken name in the rename question, and as the seal's modal → registration's «❌ Ім'я «…» уже зайняте. Додайте … «… 7».»
- [ ] The estate's charter: «✏️ Напишіть нову назву маєтку (2–30 символів).», a name another player's estate has passes, no «повернути»
      line; the estate screen reads «🏰 Маєток «new»».
- [ ] `/help` → «🟡 Златники» names both charters and their prices; the palace page «…клас, ім'я чи назву маєтку».

**Added 2026-12-14 — the winter estate art and the road's «⏳ Статус» (LIVE since the 2026-12-15 move; Swift + uk/en + `Assets/registration/`, no migration,
the digest unmoved):**
- [ ] Registration as each class, man and woman: the rabid-dog step shows the SNOWY estate with the right figure (sword / bow / staff).
- [ ] Setting out (both ways, on the Rysak and with the wagon): «👇 Передумали — «↩️ Розвернутись» внизу.» with the road keyboard, the card
      under it with «⏳ Статус»; a tap → a popup «🐎 До маєтку ще …», nothing new in chat; from the bag, the profile and ⚙️ too.
- [ ] «↩️ Розвернутись»: the old line and card go, a new pair comes; the keyboard stays.
- [ ] Arrival: the arrival's message with its keyboard, then the line is gone; the last card stays without its button.
- [ ] A carol at the host's window: «⏳ Статус» → «🎶 Ви стоїте під засвіченим вікном маєтку «…».».
- [ ] After a restart mid-trip, then arrival: the old card's «⏳ Статус» → «Ви вже прибули.», and the button goes.

**Added 2026-12-15, night — the techniques at 10 / 15 / 20 (LIVE since the 2026-12-16 19:25 restart; `tuning/combat.json` only — a `/reload` on the running binary):**
- [ ] The Training Ground's card at level 2 asks for player level 15 (was 11), at level 3 for 20 (was 14); a level-14 player with the
      materials is refused at level 2 and pays nothing.
- [ ] `/help` → «🪄 Прийоми» names 10, 15 and 20 (it reads the data).

**Added 2026-12-15, evening, later — «⚖️ Правила гри» in the guide (LIVE since the 2026-12-15 move; Swift + uk/en, no content, the digest unmoved):**
- [ ] While `rules.url` is empty: `/help`'s menu is the twelve sections and nothing under them.
- [ ] With the owner's telegra.ph address in `rules.url` (both locales; a restart — Lingo is not reloaded): «⚖️ Правила гри» on a
      row of its own under the sections, opening the page in Telegram; not on any section or topic page. In English «⚖️ Game rules».

**Added 2026-12-15, evening — «Чат гри» (LIVE since the 2026-12-15 move; Swift + uk/en, no content, no migration, the digest unmoved):**
- [ ] The capital's square — on arrival and every time it is drawn again (a street's «назад», Settings' «Назад», «🔙 До столиці»):
      «Чат гри» under the text as a link, tapping it opens the chat; no preview card. In English «Game chat».
- [ ] `/help` → «Повідомити про помилку» (the report topic): «чат гри» is a link to the same chat; no preview card on that page or
      any other, sent or turned to.

**Added 2026-12-15, afternoon — «💛 Донат» and «👥 Запросити друзів» (LIVE since the 2026-12-15 move; Swift + uk/en, no content, no migration, the digest unmoved):**
- [ ] ⚙️ Налаштування reads [📖 Довідник] [💛 Донат] / [👥 Запросити друзів] [🌐 Мова] / [🔙 Назад] (the owner's layout); in English too.
- [ ] «💛 Донат»: the bold title «💛 Донат», the balance, the lore line, the contact, the packs — no link, no friends, no «🎁 Забрати», no «📤 Поділитися».
- [ ] «👥 Запросити друзів»: «👥 Запросіть друзів — …», the link, the friends, «📤 Поділитися»; «🎁 Забрати» on top while a reward is owed, and
      after a claim this same message is redrawn without it.
- [ ] The Chancellery («🟡 Канцелярія»): «Як отримати златники — ⚙️ Налаштування → 💛 Донат.»; a purchase refused for the terms names «💛 Донат».
- [ ] `/help` → «👥 Запросити друзів» reads «… ⚙️ Налаштування → 👥 Запросити друзів»; the zlatnyks' page «… → 💛 Донат».

**Added 2026-12-15 — a class's card at registration (LIVE since the 2026-12-15 move; Swift + uk/en, no content, no migration, the digest unmoved):**
- [ ] The class step: the three descriptions as before, then «Натисніть на клас, щоб роздивитися його ближче.»; a class's button turns the
      SAME message into its card — the description, «Сили на старті:» with the six numbers, the weapon's line, «🏃 Втеча з бою: N%» —
      with [✅ Обрати] [🔙 Назад]; each class once (⚔️ 120/12/12/10/5/5 · 🗡 +7/+3/+3 · 40%; 🏹 90/14/8/14/8/10 · 🏹 +6/+3/+3 · 70%;
      🔮 80/15/6/10/6/12 · 🪄 +7/+1/+5 · 90%).
- [ ] «🔙 Назад» → the list again in the same message; «✅ Обрати» → the card stays without buttons, the King's charter, ONE weapon worn.
- [ ] A word typed at the class step (the list comes twice): a card opened from the FIRST list, then «✅ Обрати» there — one weapon; the
      other list's buttons afterwards show the current step. In English too.

**Added 2026-12-08 — the eight known defects (LIVE since the 2026-12-15 move, committed as `6e5ad93`; Swift + uk/en + `quests.json`, no migration, schema v35 stays):**
- [ ] One open question: «Скільки … продати?» at the Крамар, then the same for another item — the first leaves the chat, and a typed number sells
      the second. Then a lot at the Базар over the Крамар's question, a guild's name, the warehouse's «✏️», the wagon's, and the carols'
      «🔎 За ніком» (a number typed for the Крамар is no longer read as a nick; the search itself went 2026-12-24).
- [ ] «❌ Скасувати» under each of them takes its own question away; after a restart an older question's «❌ Скасувати» does too. The warehouse's
      question open, 👤 Профіль, «❌ Скасувати» from there, back to the estate, a number: the hint, and nothing moves.
- [ ] `/menu` with a question open: «⌨️ Клавіатура відновлена.», the question stays and a number still answers it.
- [ ] `/menu` on the road (with «Розвернутись»), in the bag on the road, at the estate, on both streets and the square, in Settings (its own
      buttons), on the walk (the walk redrawn), in a fight (the notice with the fight's buttons), in a TRAINING fight («🚪 Вийти» stays), in a
      LIVE duel (the round redrawn for that fighter alone, the clock still running), in the middle of registration (the step again).
- [ ] Two accounts, a trade: a refusal → «❌ N пропонує вам обмін — відхилено.» with no buttons, the inviter told and back on the Базар's menu; the
      inviter cancels → «🚫 … — скасовано.»; five minutes of silence → «⌛ … — час на відповідь минув.», the inviter told, his waiting screen
      without «❌ Скасувати»; a fast double tap on «✅ Погодитись» → the trade opens and goes on; an open trade left for five minutes → both
      screens lose their buttons; a restart under an open invite, then «✅ Погодитись» → «Запит більше не дійсний.» and no buttons.
- [ ] The same trade answered from elsewhere: the invitee opens «🤝 Обмін», steps into the Гільдії (then the Ристалище, then ⚙️) and declines — the inviter is
      told at once; accepts — «⌨️ Клавіатура відновлена.» with the capital's buttons and the trade opens; sets off home and accepts — both
      read that it is off («🚫 … — скасовано.», «❌ Обмін скасовано.»). An open trade, one side in the Гільдії taps «✅ Погодити» — it goes on.
- [ ] The Master → «✨ Покращення броні»: every button carries the wear; a piece at 0 reads «💥 Зламано — не дає бонусу, доки не полагодите»
      under its name on the card, and «✅ Так» still works.
- [ ] A level-1 account: the Крамар offers boards or berries, the Шинкар nuts or berries; hides and raw meat join at level 3.
- [ ] After the deploy, off the Pi: no `fight_log` row with `outcome = 'win'` and `hp_end = 0` (a mage the fire outlived ends on 1).

**Added 2026-12-06, night — the player's guide (LIVE since the 2026-12-15 move; Swift + uk/en, no content, no migration; `spec-help.md`):**
- [ ] `/help` from the main menu: the menu of twelve buttons; every section, every topic, «🔙 Назад» from each — one message all along.
- [ ] «📖 Довідник» in ⚙️ Налаштування opens the same; the buttons under the input field stay Settings' own.
- [ ] `/help` on the walk, in a fight, on the road, in the capital: the pages open, and the fight goes on from its own buttons.
- [ ] `/help` at registration's name step: the guide, and no «❌ Можна: …» under it; its buttons work, then a name is taken as usual.
- [ ] `/settings` typed at the estate, in the bag, on both capital streets, in the guild and in the Arena's lobby: ONE Settings menu, and «🌐 Мова»,
      «💛 Донат», «👥 Запросити друзів», «📖 Довідник» and «🔙 Назад» work under it. In a fight and in a live duel: the fight stays, with its own buttons, and
      the duel is not surrendered. At registration: the step shows again.
- [ ] The tavern's 🎲 and 🎯: «Поставте ставку».
- [ ] 🏕 Експедиція as a man and as a woman; 🐾 Звірі and 🪄 Прийоми on a phone (the two longest); the language switched to English.

**Added 2026-12-06, evening — the event's scene pictures (LIVE since the 2026-12-15 move; Swift only, no copy, no migration; `event-christmas-2026.md` §10):**
- [ ] With NO file in `Assets/events/christmas_2026/`: the cub's find, the deer's choice and the farewell arrive as text, exactly as
      before (walk the find's «🐾 Забрати додому» and the walk moving past it; the deer's bow / shoot / leave and walking past it).
- [ ] With the files (all in since 12-06; after «🙇 Вклонитися» the photo itself changes to the bow): the scene arrives as a picture with the same text under
      it and its buttons; taking the cub, the walk moving on, a bow, a shot and walking past all edit the caption (no `[SCREEN]`
      recovery line in the log); a file dropped while the bot runs shows at the next send with no restart.
- [ ] `farewell_deer.jpg`: at the farewell's notice (the event's dates moved in a working copy) a player whose wolf the deer takes gets
      the picture with the farewell's lines under it; one who shot the deer, and one with no cub, get the text alone; a player who
      blocked the bot is skipped as before.
- [ ] The cub's card wears its stage's picture (`cub_blind|pup|teen|wolf.jpg`, all in since 12-06); «🔙» to the house puts the manor back.

**Added 2026-12-06 — old chat buttons before the wipe (LIVE since the 2026-12-15 move, committed as `a0dc205`; Swift only, no copy, no migration, the digest unmoved; nothing
of it reaches `swift test` — Fluent and the controllers are not in the test target, so this block is the proof):**
- [ ] Registration: start a fresh account (or `/start` mid-way), type a word at the class step so the class prompt comes twice,
      pick a class on the second, then tap the FIRST one's other class — the oath step is shown again, no second weapon in the
      bag; at step 0 tap an old «бій із собакою» or an old ⚙️ language picker from another account's history (or a forwarded
      one) — the current step is shown, nothing skipped. Any old game button during registration loses its buttons and the
      current step comes back.
- [ ] An old button no screen claims (a weeks-old card in chat, tapped from the main menu) stops spinning at once and loses its
      buttons; a fresh one (under 48 h) is deleted as before. The same for an old ⚙️ language picker in Settings: the language
      changes, the picker loses its buttons.
- [ ] An estate at T1 or T2 (a fresh account): an old workshop card in chat («🔥 Виплавити», the ingot, «⚔️ Покращити зброю»)
      answers «🔒 … рівня маєтку 3» and makes nothing; at T1 an old kitchen card answers «… 2». At T3 they work as before.
- [ ] A plot's build card → build another plot first → tap the first card's «✅ Будувати» — the card redraws at the new price
      (or «ділянка зайнята» if it was the same slot); a step card for a farm, with a mine on that slot in the test copy — the
      mine's own step card is drawn, nothing paid. A normal build and a normal step work in one tap.
- [ ] The Chancellery: open a class preview, change class by another path (or edit the price in a working copy of
      `treasury.json` + `/reload`), tap the old «✅ Скріпити печаткою» — the class choice is drawn again, no zlatnyks taken. A
      normal change works; a double tap pays once and leaves the first banner.
- [ ] A carried job: ask «Відмовитись», turn the job in, take the next day's, tap the old «Так, відмовитись» — the board is
      redrawn, the new job stays.
- [ ] The decree's question with Vigor to lose: eat something, then tap «Здати однаково» — the palace is redrawn and the report
      asks again with the new number (or pays at once if nothing is lost now).
- [ ] An April passive report's «Закрити» (the owner's chat), tapped mid-walk: the walk goes on, the report loses its button.
- [ ] Велесова ніч's old «🎁 Отримати нагороду» on a collected prize, tapped away from the palace: the button goes, no alert.

**Added 2026-12-06 — the name rules (LIVE since the 2026-12-15 move, committed as `714cb02`; Swift + uk/en, no migration, the digest unmoved;
`content/spec/spec-names.md`):**
- [ ] Registration: «Анна-Марія», «Dark_Knight», «St. George», «José», «🐺 Вовк 🔥», «🇺🇦 Козак» pass; «Во🐺вк», «🐺🐺 Вовк», «🅰 Вовк»,
      «Вовк.», «Ыгрок» get «❌ Можна: латинські й українські літери, цифри…». A nickname another player holds — «вовк», «Вовк 🐺»,
      «Bовк» with a Latin B against «Вовк» — gets «❌ Це ім'я вже зайняте. Оберіть інше.». The estate's name: the same characters, no
      uniqueness.
- [ ] A guild: «<Хрест>» or «Орден&Co» refused with the same list; a double space «Не більше одного пробілу поспіль.»; the invite by
      «вовк 🐺» finds «Вовк» (the carols' «За ніком» went 2026-12-24).
- [ ] **On the Pi before the restart: `swift test --filter PlayerNameRulesTests`** — the key's accent fold and the composition run
      through Foundation on Linux, and the tests have only run on the Mac (the review of 2026-12-06).
- [x] **`AddNicknameKey` rehearsed 12-06** on a scratch Postgres (the required tier's rehearsal line): the older gets the key, the
      younger none and the log names them; a held key refused as `PSQLError`, read as taken; a fresh database boots it in the
      same batch. It also ran on `roi_test` at the test bot's 12-06 15:37 boot («2 key(s) written»).
- [ ] After the deploy: `\d users` shows
      `users_nickname_key_unique`, and `SELECT count(*) FROM users WHERE nickname IS NOT NULL AND nickname_key IS NULL` is the
      number the log named (0 after the wipe). On the test bot: a taken nickname is still refused at registration and by
      `/rename`; a fresh registration and a rename to a free name save.
- [ ] `/rename Вовк | Сірий Вовк` (a developer): «✅ «Вовк» → «Сірий Вовк».», the player reads «✏️ Канцелярія Короля переписала ваше
      ім'я: тепер ви — «Сірий Вовк».»; `/rename estate …`, `/rename guild …` (every member told); a taken or bad name refused;
      `/rename` alone prints the usage.

**Added 2026-12-06 — the owner's changes from the first test-bot walk (LIVE since the 2026-12-15 move, committed as `a8ac404`; Swift + uk/en + `events.json`
(`carols.roadSeconds`, `deer.walkChance`) + `tuning/exploration.json` (winter weights) + `AddDeerFirstWalk`):**
- [ ] A carol: the road card reads «… Ще 30сек. З колядкою час летить — і дорога минає, мов одна мить.» (30 s on the Rysak and
      with the wagon too); after it the host's manor picture with «🎶 Ви стоїте під засвіченим вікном маєтку «…».» and «🎶
      Заколядувати»; the tap: «🎶 Ви заколядували під вікном маєтку «…».» (no plot), the day's carols left, 30 s back; the host
      still reads what grew. While waiting: «↩️ Розвернутись» goes back without the carol (the palace list then shows the window and
      the day's count unchanged); a second tap on the card does nothing; at 12:00 the carol is dropped and the caroler is in the
      capital. A window gone dark on the way: the old «Поки ви йшли…» line and no picture.
- [ ] The capital's square: [🏡 До маєтку][⚙️ Налаштування]; Settings' «Назад» lands on the square (in town) and on the main menu
      (at home, on the road). A carol host's «🙏 Подякувати» tapped while in Settings works (it used to be deleted). *(The button went 2026-12-20.)*
- [ ] On the road between the capital and the estate: [↩️ Розвернутись][🎒 Сумка] / [👤 Профіль][⚙️ Налаштування], no place
      buttons; an old keyboard's 🏛 / 🏰 still answers with the countdown.
- [ ] The deer: never on the first active walk after 12:00 (no tracks either); then (the test copy sets `walkChance` 1) its km
      reads «🦌 На галявині, по коліна в снігу, стоїть олень…» and the choice at once — no fight; tracks only on its walks.
- [ ] Winter's fire and sled noticeably rarer (1 of 100 each).

**Added 2026-12-05, night, later — «Баланс» (LIVE since the 2026-12-15 move, committed as `49cb899`; content only — `items.json`, `weapon_upgrades.json`; the
digest moves `records` alone; a `/reload` on a binary that already has the schema):**
- [ ] A mage's workshop card for the staff's t3: «1× 🧱 Дика глина» among the materials (was 3).
- [ ] 🥧 Лісовий пиріг in the bag, the kitchen card and the tavern's card: «+10 ОЗ», Vigor still 32, the tavern's price still 80.

**Added 2026-12-05, night, later — «Перше враження» (LIVE since the 2026-12-15 move, committed as `5d2fae3`; Swift + uk/en, no content, the digest unmoved):**
- [ ] The fortune teller: «🔮 Тягнути карту» → the card arrives below, and the screen above now shows the running card and when the
      next comes — no «Тягнути карту» left on it. The same after «🔮 Друга карта», and after a tap with too little silver.
- [ ] The archer in a fight: «🌑 Тінь лісу» → «… Тінь не розвіється одразу.», and the card's effect line reads «🌑 Тінь лісу — 1 раунд
      ухилення ×2.».
- [ ] The plurals: a passive report with fights won in 1, 3 and 5 rounds («перемога за 1 раунд / 3 раунди / 5 раундів»), a fight lost
      («після 3 раундів»), hunger («Голод точив вас 2 кроки»), the warrior's split armour («Розколота броня — 2 удари»).

**Added 2026-12-05, night — a double tap pays once; a refused picture goes as text; the tarot as JPEG (LIVE since the 2026-12-15 move, committed 2026-12-05 as `4e700dd`;
Swift + the 22 card pictures — no content, no copy, no migration, the digest unmoved).** Ask before starting the test bot. Old buttons
left in chat from before the build redraw their screen and pay nothing:
- [ ] The Master: «🛡 Купити» → a piece → «✅ Так» twice fast: one piece, one payment, one banner, the list. Buying another the
      ordinary way works.
- [ ] The tavern: «🍲 Меню» → a dish → «🪙 Купити» twice fast: one dish, one banner, the menu.
- [ ] The fortune teller: «🧪 Настоянки» → a card with enough for two → «🧪 Зварити» twice fast: one tincture, one banner, the card
      with what is left; tap it again: the second brews.
- [ ] The furnace: «🔥 Виплавити» twice fast: one ingot; «🔥 ×5» twice fast with ore for ten or more: five. The kitchen's
      «🍳 Приготувати» and «🍳 ×5» the same; «🍳 Усі (N)» still cooks N. The workshop's «🔨 Створити» twice fast: one.
- [ ] The weapon's «🔨 Перекувати» twice fast with the level and the materials for two rungs: one rung. The bag's «🧵 Зшити»
      likewise: one tier.
- [ ] Dice: a stake → «🎲 Кинути кубики» twice fast: one round, the picture back at the stakes. «🔄 Зіграти ще раз» twice fast:
      one round; only the newest result keeps its buttons. A double tap after a tie: still one round. Darts the same.
- [ ] After a restart: an old «🔄 Зіграти ще раз» loses its buttons and plays nothing; a «Кинути» on the tavern's picture shows the
      stakes again.
- [ ] Tarot: a card's picture arrives (a JPEG), quickly the first time after a restart. After the first evening,
      `grep '\[PHOTO\]' ~/.pm2/logs/ROI-out.log` names any picture Telegram refused — its text must have arrived.

**Added 2026-12-05 — the invite-a-friend programme on «⚙️ → 👥 Запросити друзів» (its own screen since 2026-12-15; LIVE since the 2026-12-15 move, committed 2026-12-05 as `4d8dc47`; Swift +
`referrals.json` + uk/en + `CreateReferrals`, schema stays v35; `content/spec/spec-referrals.md`).** Opens at `referrals.json` →
`opensAt`; on the test bot set it in a working copy to a past time, never committed. Two accounts (the second a brand-new one):
- [ ] «👥 Запросити друзів» on the first account: «👥 Запросіть друзів…», the link, «Прийшло друзів: поки нікого.», «📤 Поділитися»
      opens Telegram's share sheet with «🌲 Королівству потрібні сміливці…» and the link.
- [ ] The second account opens the link (its first contact ever): nothing new in its welcome; the first account's screen lists
      «новий гравець — рівень 1», then the nick once registered.
- [ ] Raise the second account to 5 (DBeaver `users.level`, or play): within a minute both get the notice — «👥 <нік> уже
      5-го рівня. Корона дякує вам за нового Намісника.» (Намісницю for a woman) and «👥 Ви вже 5-го рівня…» — each with
      «🎁 Забрати: 🪙 200 · 🍗 ×4».
- [ ] «🎁 Забрати» from the notice: the banner «🎁 Отримано: 🪙 200 · 🍗 Смажене мʼясо ×4», the notice loses its button, the
      screen's button is gone; a second tap anywhere: «Нагороду вже забрано.»
- [ ] On a walk: «Нагороду можна забрати, коли повернетеся з лісу.»; with a full bag: the room it needs, nothing taken; with room
      for part of it: what fits is paid and «Решта нагороди чекає — звільніть місце в сумці.»
- [ ] After the deploy: `referral_codes`, `referrals`, `referral_rewards` on the Pi's tables.

**Added 2026-12-04 — zlatnyks for Telegram Stars on «⚙️ → 💛 Донат» («💛 Допомога грі» until 2026-12-15; LIVE since the 2026-12-15 move, committed 2026-12-04 as `80b257e`; Swift + `treasury.json` →
`stars` + uk/en + `CreateStarPayments`, `AddStarsTermsVersion`, schema stays v35; `content/spec/spec-stars.md`).** Never paid for on
Telegram. On the test bot (ask before starting it), with a working copy of `treasury.json` holding a pack of 1 🟡 · 5 ⭐, never committed:
- [ ] «💛 Донат»: «🟡 Ваші златники: N», the lore line, the contact, four (five) pack buttons — and nothing of the invitations.
- [ ] The first pack: the terms with «✅ Погоджуюсь» / «🔙 Назад»; «🔙» brings the shop back; «✅» brings it back AND sends the invoice.
- [ ] The invoice: «5 златників», the description, «Сплатити ⭐5»; pay — «✅ Зараховано 🟡 N златників. Тепер у вас M.», no second
      «Вам нараховано» from the watchman a minute later; the developer's silent «⭐ Покупка: …» with the number.
- [ ] A second pack: the invoice at once, no terms.
- [ ] `/paysupport` lists the payment with its number; `/terms` prints the terms from any screen.
- [ ] `/refund <number>`: the star comes back, «↩️ Покупку скасовано…» to the player, the balance down; a second `/refund` says it is
      already refunded; spend the zlatnyks first (the Chancellery) and `/refund` refuses with the balance named.
- [ ] `/reload` a changed price while an old invoice sits in chat, then pay it: Telegram shows «Цей пакет більше не продається…».
- [ ] The hamburger menu shows /terms and /paysupport (set at boot).
- [ ] `/reconcile` after the payments: «Зараховано пропущених оплат: 0»; the log a minute after boot reads `[STARS] boot reconciliation`.
- [ ] After the deploy: `star_payments`, `zlatnyk_carryover` and `users.stars_terms_version` on the Pi's tables.

**Added 2026-12-03 — the Christmas event «Зимові знамення» (named 12-06), both parts (LIVE since the 2026-12-15 move; audited and committed 2026-12-04 as `28603e4`; Swift + `events.json` →
`christmas_2026` + `food.kutia` / `mat.golden_antler` + uk/en + `CreateEventCubs`, `AddCubToExplorationState`, `CreateEventHolidayTables`,
content schema v35; `content/spec/event-christmas-2026.md` + `-part2.md`). `swift test` reaches the cub's schedule, the find's roll, the
blocks and every validator rule — none of the screens, the taps, the 12:00 sweep or the migrations, so this block is the proof. Walk it on
the test bot (ask before starting it) with the event's times moved to "now" in a working copy of `events.json` only — never commit them:**
- [ ] The opening: every player gets «❄️ Уночі впав перший великий сніг…» once.
- [ ] The find, on an active walk: a step that lands on km 1–5 (out or back) may read «🐾 Під ялиною в заметі лежить скажена вовчиця —
      давно замерзла.» with a second message — the rest and «🐾 Забрати додому»; with no find before it, the step onto km 1 heading home
      always brings it (a flee onto km 1 too). The next step closes an untapped offer with «Вовченя лишилося в заметі…»; an old button
      answers that as an alert and loses its button. The tap: «Вовченя гріється у вас за пазухою…». Never in the 🏕 run, never a second cub.
- [ ] Found with under four days left (move the times): «Поруч сидить вовченя: худе, змерзле…», the card at the stage of the spec's §5 table.
- [ ] «🏠 Дім» carries «🐺 Вовченя» («🐺 Вовк» from the young wolf). The card: the stage's own picture (in since 12-06), the stage's
      title and line, «🤍 Турбота: N», «Сьогодні:» and «✅ 1× 🥩 Сире м'ясо (5/1)». «🥩 Нагодувати» takes the portion from the bag, then the
      warehouse, answers В12 + «🤍 Турбота: N» in a message of its own and redraws the card without the button; «🤍 Погладити» likewise
      with В13; both done: «На сьогодні все. Завтра з 12:00 — знову.» Short of meat: the shortage modal, nothing taken. A double tap or
      yesterday's card: redrawn, nothing taken. During a walk the taps are refused, the card still opens.
- [ ] The 12:00 message carries «🐺 Вовченя чекає вас біля печі: голодне й скучило.» (the tail since 2026-12-23; without a cub «🐾 Знак у снігу досі чекає вас у лісі…»), and the
      stage's line on a stage day.
- [ ] From the puppy: the forest edge's line, a line under about one step in five, the death screen's «🐺 Вовченя вже вдома…».
- [ ] From the teen: a forest fight sends the cub's stand line and carries «🐺 Прожени!» under the fight's buttons; the tap ends the fight
      «… — <beast> тікає між ялинами. Бій скінчено.» — the km kept, no XP, no loot, no wear, no job or decree tick; `fight_log` reads
      `chased`. Once a walk; never in the arena, the training dummy or the registration fight.
- [ ] 24.12 17:00 (or "now"): the star and the deer's opening in one message.
- [ ] At the manor «🕯 Засвітити вікно» asks with 3× 🌰 + 3× 🫐 as `RequirementLine`s (bag + warehouse); «Засвітити»: «Вікно засвічене.
      У мисці …»; the manor's screen shows «Вікно світить · у мисці … · сьогодні колядували: N з 3».
- [ ] Two accounts. The caroler at the palace: «🌟 Колядувати» → the lit windows (those nobody caroled today first; AMENDED 12-24: ten a page, no «За ніком»); a window
      → its manor and plots («Що звеличати колядкою?…») → a plot sets out on the road (AMENDED 12-06: 30 s on any mount, then the
      manor's card and «🎶 Заколядувати» — the 12-06 block), with `users.location` still `capital`. On the tap «Ви заколядували під вікном
      маєтку «…».» (AMENDED 12-06: no plot named), then
      «Сьогодні можна ще N колядки.» / «На сьогодні це була остання колядка.» and the road back. A turn-back on the way there drops the
      carol (nothing counted); the road back does not turn.
- [ ] The host: «<nick> колядує під вашим вікном і звеличує 🪚 Лісопилку: +N 🪵 понад повну.», the bowl's line, «🎁 Обдарувати» /
      «🙏 Подякувати» (AMENDED 12-20: no buttons — the 12-20 block); 1 🌟 at once. The plot's card shows the bonus apart («… · 🎶 +N»); a harvest takes it all, the warehouse cap still holds.
- [ ] ~~RETIRED 2026-12-20 (the buttons went — the 12-20 block)~~ «🙏 Подякувати»: the caroler gets 1 🌟 + 1 🥣 Кутя (the warehouse, else the bag, else lost with its line). «🎁 Обдарувати»: the bag's
      food and materials in a message under the question, the quantity by «×1», «×5» (only above five), «Усі (N)»; the gift lands in the
      caroler's warehouse («На склад: …»), a full one refuses «Склад гостя повний…» and thanking still works. A double tap gives once.
- [ ] 12:00: an unanswered carol pays the caroler («Світло з маєтку «…» дійшло…») and the host's buttons go («Настав новий день — …»).
      (AMENDED 12-20: only a carol whose payment failed at the carol; the host is told nothing.)
- [ ] The caps: 3 carols a day a caroler, 3 a day under one window, one carol a house a day; an empty bowl puts the window out.
- [ ] The deer (AMENDED 2026-12-06: no fight, never on the day's first walk, then 1 walk in 10 — the 12-06 block above): the day's
      first carol names its km; tracks under about one step in four — far / near / close — on the walks it is out on; on its km the
      step is «На галявині… стоїть олень…» and at once «Олень не тікає…» with «🙇 Вклонитися» (5 🌟), «🏹 Стріляти» (asked first) and
      «🚶 Піти». Walking past the choice ends its day.
- [ ] The shot: «🦌 Золотий ріг» to the bag, else the warehouse; with no room in either, «Сумка повна» and no antler lost; the deer never
      comes again this holiday. The trader does not buy it; the winter sled offers «Продати» beside «💪 Підсобити» — 100 🪙 from the bag,
      or from the warehouse («…сам заїду по нього до вашого маєтку») with the manor's note once; the button stays after a help and
      goes with the next step (fixed by the 12-04 audit).
- [ ] The 12-04 audit's fixes (`event-christmas-2026-part2.md` §4.11–16): the host's «У мисці лишилось 🥣 N» counts the bowl, and «Миска
      порожня — вікно згасло» comes on its last portion; «↩️» on a carol's road there drops the carol (the host gets nothing), on the road
      back it shows the countdown; a gift's «×5» refused while a 🏕 run is out; a gift on an active walk not in the door's «Принесено». With
      the times moved: a carol set out at 11:59 counts on the new day and the host may still answer; a deer choice left open across 12:00
      does nothing when tapped and the new day's deer still comes.
- [ ] The farewell, 6.01 12:00 (or "now"): every carol paid and every bowl back as 1 🌰 + 1 🫐 a portion first; then each player reads
      В18 / О18 / О17 with «🌟 Світло: +N» (none at 🤍 0) and «🌟 За свята ви зібрали світла: N.»
- [ ] While it is open: no flask, no 🩸 board, no «King is ill» line in the capital, no manor entrance on the walk.
- [ ] After the deploy: the three migrations on the tables (`event_cubs`, `event_light`, `event_deer`, `event_windows`, `event_carols`;
      the new columns of `exploration_state`, `plots` and `travel_state`); `/content` reads schema v35 and the digest `Prompt.md` expects.

**Added 2026-12-01 — winter on the walk (LIVE since the 2026-12-02 00:26:05 restart, `af37fd4`; Swift + `tuning/exploration.json` → `winter` + uk/en + `AddWinterMeetingsToExplorationState`,
schema stays v34; `content/spec/spec-winter-forest.md`). `swift test` reaches the window, the weights, the beast ahead, the haul, the pay and
every validator rule — none of the screens, the taps or the migration, so this block is the proof:**
- [ ] Between 1.12 and 1.03 a trip reads «🧊 Крига на струмку…» or «🧊 Ви посковзнулися…» with the root's damage; never «🦵 корінь».
      The 🏕 report's row reads «🧊 ожеледь × N».
- [ ] A silver find reads the frozen puddle (❄️) or the pouch from the fir (🌲), the amount declined («2 срібники», «5 срібників»).
- [ ] The fire (AMENDED 2026-12-24: potatoes too, three portions, new words — the 12-24 block): «🔥 На галявині тліє вогнище…» + the next band's beast (km 11 → «🫎 Дикий лось»; past the last band «Глибше я вже
      не ходжу…»). With 🥩 in the bag a second message «„Сире м'ясо при собі?…“» + «🍗 Засмажити 🥩 ×2» (×1 with one); the tap turns
      them into 🍗, the message reads the roast and «🥩 Сире м'ясо ×2 → 🍗 Смажене мʼясо ×2»; «Принесено:» at the door lists the 🍗.
      With «Припаси» taken, the offer carries the ⚠️ line. No meat: the hunter only talks, no second message — and he may come
      again later in the walk (a talk does not spend the walk's one fire).
- [ ] The sled: «🛷 Сани з крамом застрягли…» + a second message with the carter's call and «💪 Підсобити · 🍖 2»; the tap takes 2 🍖
      and pays 15 🪙 at L1 (17 at L10) — or, one help in three, «Ох… кишеня порожня…» and 🍖 −2 alone. Under 2 🍖: the modal
      «❌ 🍖 Снага (1/2)», nothing spent. Under Міцна or the Chariot the button reads 🍖 1.
- [ ] The next step (or a step back, or the door) turns an untapped offer into «🔥 Вогнище лишилося позаду.» / «🛷 Незнайомець лишився
      позаду…»; an old button then answers «Вогнище лишилося позаду.» / «Сани лишилися позаду.» and loses its button, keeping its text.
      A double tap roasts or pays once.
- [ ] Each meeting comes at most once a walk; never in the 🏕 run, never inside a holiday's manor.
- [ ] After the deploy: `AddWinterMeetingsToExplorationState` added its four columns (`\d exploration_state`); the digest's `tuning`
      reads `a32cd943d2618bf1`, content hash `0f30ca2b`.

**Added 2026-12-01 — the winter art (LIVE since the 2026-12-02 00:26:05 restart, `67821dc`; pictures only — no Swift, no copy, the digest unmoved; on the Pi a `git pull` and
`pm2 restart ROI`, no build: a REPLACED file keeps its cached Telegram id until the restart):**
- [ ] 🏛 Столиця, «👑 Замкова» and «🏘 Поділ» show the winter map — one file in three slots, the same ten labels as the autumn one.
- [ ] A trip both ways shows the winter road from the saddle (setting out, «↩️ Розвернутись», «how long is left»).
- [ ] The estate itself at every level 1–7 (`level_<N>.jpg`, the picture every room swaps back to) is winter — level 5 with its
      round tower (the first batch sent level 4's picture twice; the right file came later).
- [ ] The lumberyard, the mine, the farm, the coop and the hazel cards, the workshop, the kitchen, the warehouse and the Training Ground wear
      the winter pictures (swapped in place on the estate's one message); the trader and the palace in town.
- Not replaced, still green or autumn: the registration scenes (seen once); the Master, the tavern and the fortune teller are interiors without a season.
- [ ] Also 12-01, one `uk.json` line (needs the same restart): the 🏕 report's events tag reads «🪙 срібники», not «срібняки».
- The autumn files are the parent of the commit that swapped them (`git show 67821dc^:Assets/…`); the summer road `2ed296e`, the green
  map `873e426`.

**Added 2026-11-11 — plot levels, the mine's ore and the workshop's furnace (LIVE since the 2026-11-29 17:10 restart; Swift + content schema v34 + uk/en + `AddPlotSecondClock` (2026-11-12); `spec-progression.md` §9). `swift test` reaches the ladder, the growth, a harvest's leftover on two clocks, the step prices and every validator rule; the harvest, the step and the furnace ran on a scratch Postgres on 11-12 (53 of 53) — the SCREENS have not run anywhere, so this block is the proof:**
- [ ] «🌾 Ділянка»: every row reads «Ділянка N · <name>, рівень 1 — a/cap» with the new level-1 numbers — a farm /5, a lumberyard /15, the mine «Каменярня» /15 🪨 and no iron; a button is the level's name («⛏ Каменярня»), and a type standing twice still counts within the type («⛏ Каменярня (1)», «⛏ Рудня (2)» — does that read right?)
- [ ] A plot's card: «Ділянка N · <name> · рівень N», one line a stream «… — <b>a/cap</b>», «Повна за 5год.», [⬆️ Покращити до рівня 2] with «✅» only when every line of its card is green
- [ ] Growth at a non-whole rate: a lumberyard at level 2 (18 a full, one every 16 min 40 s) shows 3 after 50 min; a harvest at 70 min takes 4, and the next board shows about 13 min later, not 17 (the part-grown unit kept, not lost)
- [ ] The step's card: the header (with «: Хутір» on the step to level 3), «За повну (5год):» and «🥔 Картопля 5 → <b>7</b>», «📜 Матеріали» by `RequirementLine`, the silver line; «📌 У нотатник» pins «🌾 Ферма, рівень 2 · Ділянка, маєток» in the journal; «🔙 Назад» goes back to the plot's card
- [ ] «✅ Покращити» short of a material: the modal, the card redrawn; short of silver: «🪙 Бракує срібників…»; with everything: the plot's card at level 2 and «✅ Ділянка N — тепер 🌾 Ферма, рівень 2: 7 🥔 за повну.»; two fast taps: one level, one payment
- [ ] The ore's own clock (2026-11-12): harvest a «Рудня» every ~20 minutes for an hour or two — the ore still comes, one every
  50 minutes, though each harvest takes only pebbles in between (on one shared clock it never came); the card's ore line keeps counting
  after a pebble-only harvest
- [ ] The mine to level 2: «Рудня», a second line «🟤 Залізна руда — 0/6», the ready push «⛏ Рудня (ділянка N) заповнена. Готово до збору: 18 🪨 …, 6 🟤 …» (feminine), the harvest banner names both
- [ ] The workshop (no «🔥 Піч» since 2026-11-12): its list reads «🔩 Шматок заліза» (with «✅» when 4 🟤 + 2 🪵 are in hand) then «🔳 Залізний злиток» → the iron's card: «🔩 Шматок заліза», «4× 🟤 Залізна руда + 2× 🪵 Сосновий брус → 1× 🔩 Шматок заліза», «📜 Рецепт» with the two lines, then a column: «🔥 Виплавити», «🔥 ×5», «🔥 Усі (N)», «📌 У нотатник», «🔙 Назад» (to the workshop); a smelt's banner «✅ Виплавлено N× 🔩 Шматок заліза — у сумку 🎒»; the trader neither buys nor sells ore
- [ ] The ingot (2026-11-12): its card asks 10× 🔩 + 2× 🪵; «🔨 Створити» takes both; the trader's buy list shows no 🔳, an old «Купити» for one redraws his list, and he buys one for 120 🪙 («🧺 Продати»)
- [ ] A coop to level 3 renames it «Пташник» and the push reads «заповнений»; the hazel's step costs 10 🪵 10 🪨 + 10 🪙
- [ ] «км» (2026-11-13, separately from the ore): the card under a step and the one after a won or fled fight read «🌲 Глибина: 7 км»
  (they read «7 km»); in English "Depth: 7 km"
- [ ] The forest's ore (2026-11-13, `spec-bestiary.md` §13.6): a find reads «✨ Під корінням вивернутого буревієм дуба ви знайшли кілька
  важких грудок бурої руди.» and «+2…4 🟤 Залізна руда»; iron is never found; a bag with no room leaves the rest «на землі»; the 🏕 report
  and the door's «Принесено:» list the ore; the ore's card reads «Бура, наче вкрита давньою іржею… що терпляче чекає свого вогню.» (fits
  a phone?), the iron's «Шматок сирого заліза, щойно виплавлений з руди…»
- [ ] `/content` reads schema v34 and hash `f27d770f` (it read `bbbe69b7` before the forest's ore of 2026-11-13, `6bb11762` before the
  ingot change of 2026-11-12)
- [ ] After the deploy: rewrite the live-ops FAQ rows «Where iron drops» (the mine gives ore from level 2, the forest ore 2–4 a find, iron is smelted in the workshop — the post-deploy text and its reply already sit in the row since 2026-11-13) and «Руки майстра» (two workshop recipes now; the ingot 10 🔩 + 2 🪵)
- [ ] After the deploy, on the Pi: `AddPlotSecondClock` is in `_fluent_migrations`, `plots.second_harvested_at` exists and is NULL on every
  row until the first harvest of a two-stream plot

**Added 2026-11-10, night — pictures for the estate's rooms and plots (LIVE since the 2026-11-10 23:05 restart; Swift + nine files in `Assets/estate/`, no copy, no migration, the digest unmoved). Built only: nothing here has run against Telegram.**
- [ ] «🏠 Дім» → «📦 Склад»: the photo becomes the warehouse (the FIRST tap after a boot uploads the file — the new multipart path); a category, a card, the wagon and back keep it; «назад у дім» puts the manor back; a second visit swaps from the cache
- [ ] the same for the kitchen, the workshop and the Training Ground (its build / upgrade card too)
- [ ] «🌾 Ділянка» → a built farm, sawmill, mine, coop and the hazel: each its own picture; back to the list and a harvest's redraw put the manor back
- [ ] every picture is on its own screen (placed by the order they were sent, not looked at)
- [ ] no `[SCREEN] … refused its picture` line in the log
- [ ] OPEN, asked 11-10, unanswered: a build card and the picture — the Training Ground's wears it before it is built, a plot's does not

**Added 2026-11-09, night — «✅» after a button's name (LIVE since the 2026-11-10 23:05 restart; Swift only, no copy, no migration, the digest unmoved). The checks ran against a scratch Postgres; no screen has been drawn in Telegram:**
- [ ] The fortune teller's «🧪 Настоянки»: no 🧪 on the five buttons, ✅ after the name only where the card's lines are all green; one unit or one silver short, nothing. Does «Середня настоянка зцілення ✅» fit on a narrow phone?
- [ ] With the wagon in town the tinctures count its cargo; ridden out «🐎 Верхи», they do not.
- [ ] The kitchen and the workshop's recipes, the Master's «✨ Покращення» rows and the plot picker's two columns.
- [ ] One button each: «🏠 Розбудувати маєток», «⚔️ Перекувати зброю», «🎒 Покращити сумку», «🔨 Урок: перекувати зброю», the Training Ground's next level, and its button in the house while unbuilt (once built, that one carries no mark).
- [ ] A full bag with every ingredient: ✅ stays, and the tap's refusal says there is no room.

**Added 2026-11-09, later — a double tap on three ladders pays once (LIVE since the 2026-11-10 23:05 restart; Swift only, no migration, the digest unmoved). Rehearsed on a scratch Postgres at the service level; the buttons' new callbacks have not run in Telegram:**
- [ ] «✨ Покращити» at the Master: tap «так» twice fast: one level, one payment, one banner. Then the next level asked for properly works.
- [ ] Покращення маєтку: two fast taps move the estate one tier and take one recipe. The same for the Training Ground's build or next level.
- [ ] A question left in chat from before the restart: a redraw, nothing paid, on all three.

**Added 2026-11-09 — the stable's Rysak «🐴 Рисак» (LIVE since the 2026-11-10 23:05 restart; Swift + `stable.json` → `horse` under schema v33 + uk/en + `CreateHorses`; `content/spec/spec-horse.md`). `swift test` reaches the arithmetic and the validator; the hire, the crossings and the screens' text were rehearsed on a scratch Postgres, never in Telegram, so this block is the proof:**
- [ ] «🐎 Стайня» on Поділ: the carter's new line, «🐴 Рисак — дорога 1хв 30сек замість 2хв…» above the wagon's, the buttons in two columns: 🐴 on the left, 🫏 on the right. Поділ's caption ends «наймають рисака чи віз під товар».
- [ ] «🐴 3 год · 100 🪙»: the question ending in «✅ 🪙 Срібло (N/100)»; «❌ Ні» goes back and takes nothing; «✅ Найняти»: the banner «🐴 Рисака найнято на 3 год · −100 🪙», the stable redrawn with «🐴 Рисак ваш ще …» and «🐴 +1 год · 50 🪙». Short of silver: the modal, nothing taken. Two fast taps on «✅ Найняти»: one payment, one banner, the end moved once, for the wagon too. A stable button from chat history at home or on the road: the message is deleted (the main router's default, the wagon's too).
- [ ] The road home: «Прибуття за 1хв 30сек», «🐴 Рисак ще …» under it, also on «how long is left» and after a turn-back; a turn-back returns as long as was ridden. From the estate with no wagon: «Столиця» asks nothing, 1хв 30сек.
- [ ] With a wagon too: the door reads «Верхи — 1хв 30сек» and [🐎 Верхи · 1хв 30сек] [🫏 З возом · 3хв]; «З возом» really takes 3 min and the card names only the wagon; «Верхи» takes 1хв 30сек both ways.
- [ ] The profile: «🐴 Рисак: ще …», gone after the end. The end of a hire: one «🐴 Оренда рисака скінчилась.» (offer to move `horses.ends_at` on `roi_test`), the next trip 2 min, the 🏕 and the walk untouched.

**Added 2026-11-08, later — the estate's door asks «🐎 Верхи» or «🫏 З возом» (LIVE since the 2026-11-10 23:05 restart; Swift + uk/en + `AddWagonLeftHome`; `spec-wagon.md` §2.11). `swift test` reaches only `WagonMath`, so this block is the proof:**
- [ ] Hire running, «Столиця» at the estate: «🐎 Дорога до столиці», «🫏 Віз: N/200 · ще …», the two lines and [🐎 Верхи · 2хв] [🫏 З возом · 3хв], an empty wagon too. Without a hire, or at a hire that ran out: straight on the road, as before.
- [ ] «🐎 Верхи»: the buttons go, «Прибуття за 2хв», no «Позаду торохтить». In town the trader, the Master, the fortune teller, a delivery job and a trade see the bag alone; the bag and the profile read «… · чекає вдома». Home in 2хв.
- [ ] «🫏 З возом»: «Прибуття за 3хв» with «🫏 Позаду торохтить віз: N/200.», the cargo counts in town, home in 3хв, no question in town.
- [ ] A hire bought in town rides home in 3хв. A longer hire bought while the wagon waits at home leaves it there («чекає вдома» stays).
- [ ] Back home on horseback, «чекає вдома» is gone, the warehouse's wagon screens work, and the next «Столиця» asks again. A turn-back on either road returns as long as was ridden.
- [ ] A question left in chat: tapped from the road, the forest or town it starts nothing and draws where the player is; «Столиця» twice leaves one question; a button of the main menu removes it (asked from the estate's or the bag's screen it can stay in chat). Opened Settings with the question still there: its button starts the trip.
- [ ] A running hire ending while the wagon waits at home: the usual notice, the cargo in the warehouse, and a new hire in town starts beside the player.

**Added 2026-11-08 — the stable's wagon «🫏 Віз» (LIVE since the 2026-11-10 23:05 restart; Swift + content schema v33 `stable.json` + uk/en + `CreateWagons`, `AddTravelCrossing`, `AddWagonCargoGear`). `content/spec/spec-wagon.md`. `swift test` reaches the arithmetic and the validator only — none of the screens, the hire, the moves, the capital's second store or the end of a hire — so this block is the only proof:**
- [ ] Поділ shows a third row «🐎 Стайня»; the stable reads the carter's line, «🫏 Віз — 200 місць під матеріали…» and four buttons
      «🫏 1 год · 100 🪙» «🫏 3 год · 190 🪙» / «🫏 1 день · 670 🪙» «🫏 7 днів · 2160 🪙», then «🔙 До столиці».
- [ ] A length asks «🫏 Найняти віз на 1 год за 100 срібників?», the terms and «✅ 🪙 Срібло (have/100)»; «❌ Ні» returns; «✅ Найняти»
      takes 100 🪙, redraws «🫏 Віз ваш ще 59хв · на возі 0/200» and posts «🫏 Віз найнято на 1 год · −100 🪙». Short of silver: the modal.
- [ ] Hired again while it runs: the buttons read «🫏 +1 год · …», the question «…ще на 1 год…», and the time adds to the end.
- [ ] Road home and back with the wagon: «🫏 Позаду торохтить віз: N/200.» under every road card (setting out, «скільки лишилось», a turn-back);
      the crossing reads «Прибуття за 3хв» while it rides along (2хв without it); a turn-back after a minute comes back in a minute.
- [ ] Anything the warehouse takes goes on the wagon: food and tinctures through a card like materials; a piece of gear as its own
      button «⬆️ 🫏 🦺 … +1 40/50» / «⬇️ 📦 …», and it comes back as worn and as enchanted as it went; the class weapon never shows.
- [ ] Home → 🏠 Дім → 📦 Склад: «🫏 Віз: 0/200 · ще …» and «🫏 Віз (0/200)»; its list «🪵 … · 📦 N / 🫏 M»; a card loads with «⬆️ 🫏 1» /
      «Усі (N)» / «✏️» and unloads with «⬇️ 📦 1» / «Усі» / «✏️»; a load past 200 says what stayed; «📦 Розвантажити все» with a full warehouse.
- [ ] In town: the trader's rows read «· 🎒 4 · 🫏 100 · 🪙 2»; a sale takes the bag first; «Скільки … купити? (у 🎒 вільно N · у 🫏 вільно M)»;
      a purchase past the bag lands on the wagon; past both, «Сумка й віз повні…».
- [ ] In town: the Master's enchant and lesson cards, the fortune teller's tincture card and a delivery job count bag + wagon and take the
      bag first; the Базар's sell list and the guild vault's deposit list include the wagon's materials; a trade offers them.
- [ ] The bag: «🫏 Віз: N/200 · ще …» under the header and «🫏 Віз (N/200)» opening a read-only list; the profile's «🫏 Віз: N/200 · ще …».
- [ ] The forest: the wagon stays home — a death leaves it whole; the warehouse's wagon buttons refuse while the walk or the 🏕 run lasts.
- [ ] The end of a hire (hire 1 год and wait, or shorten `ends_at` on `roi_test`): «🫏 Оренда воза скінчилась. Візник відвіз на склад N
      одиниць.», with a full warehouse «… N не вмістились — лежать на возі…»; the remainder moves in once room is made; the wagon
      no longer travels or loads; «🫏 Віз: N/200 · оренда скінчилась» on the warehouse and the profile; hiring again takes the same wagon.
- [ ] `/content` on the Pi reads schema v33 after the deploy, and `CreateWagons` made both tables (verify on the table).

**Added 2026-11-07 — every discard is asked (LIVE since the 2026-11-07 21:16 restart — Swift + uk/en, no migration, the digest unchanged). The players' ask, the owner's pick: every item, both bags. `swift test` does not reach `BagCard`,
so this block is the only proof:**
- [ ] A stack of 6: «🗑 Викинути 1» → «🥔 Картопля — викинути 1? Повернути не вийде.», nothing gone yet; «🔙 Назад» → the card, still
      6; «🗑 Так, викинути» → the card reading 5, «🗑 Викинути всі (5)», and the banner «🗑 Викинуто: 🥔 Картопля × 1».
- [ ] A lone unit: the single «🗑 Викинути» asks the same; «Так» lands on the list, with the banner.
- [ ] A double tap on «🗑 Так, викинути»: one unit goes, the card stands, one banner.
- [ ] The same on a walk: the trail bag's card asks, «🔙 Назад» returns to it, and «Принесено» at the door nets the unit out.
- [ ] A taken job's berries: the ⚠️ under the question. While the governor is out: the bag's modal, no question.
- [ ] A card left in chat from before the restart: its «🗑 Викинути 1» asks, it does not throw away.

**Added 2026-11-07 — the fortune teller's tinctures (LIVE since the 2026-11-07 21:16 restart — Swift + content schema v32 + uk/en + `AddSleepWard`). `content/spec/spec-tinctures.md`. `swift test` reaches none of the brew, the drink or the
wipe, so this block is the only proof. The test bot last ran `4bdfb78` (stopped since 19:03), both migrations ran on `roi_test`,
and the developer account holds all five tinctures there:**
- [ ] `/content` reads schema v32, hash `b6cb33a2`, 42 items, 19 recipes; `users.sleep_ward` and `users.vigor_thrift_percent` exist
      after the boot. *(The schema and hash are superseded: v33, `0b82dc59` since the 2026-11-10 23:05 restart; v34, `f27d770f`
      after plot levels. The two columns still apply.)*
- [ ] The capital → «🏘 Поділ»: the caption ends «…за таємничим пророцтвом або настоянкою.»
- [ ] «🔮 Ворожка»: the description ends «…вона вміє варити настоянки.», on a male and a female account; «🧪 Настоянки»
      sits under «🔮 Тягнути карту», and while a card runs under «🕯 Відчарувати» / «🔮 Друга карта»; a card's reveal
      does not carry it.
- [ ] «🧪 Настоянки»: the same photo, the room, her words, five buttons, «🔙 Назад» redrawing her screen in the same message.
      Each tincture reads its own icon on every screen: 🧪🌼 both heals, 🧪🌿 both thymes, 🧪🌸 sleep; the bag's category stays 🧪.
- [ ] A card: the description, the effect, the rows counted in the BAG (a plant on the warehouse reads 0), the silver line;
      «🧪 Зварити», «📌 У нотатник», «🔙 Назад».
- [ ] Short of an input: the modal, the card stands. Short of silver: the silver modal. Neither takes anything.
- [ ] A brew: «✅ Ворожка зварила: 🧪 … × 1 · −🪙 N», the card redrawn with less, the tincture in the bag's «🧪 Настоянки», the
      purse down by the fee, a note on that recipe gone.
- [ ] «📌 У нотатник»: the note reads «🧪 Name · Ворожка, Поділ», the rows from the bag, the silver; a fourth pin is refused.
- [ ] Drinking, at home and on a walk, by the card's «🧪 Випити» (2026-11-07, it read «🍷 Використати»): a heal +25% / +50% of max HP, thyme +30% of the pool, the usual banner; at full pools
      «Без ефекту», nothing spent; no «До повної снаги» on a tincture; no way to drink in a fight.
- [ ] Сонна: the banner; the profile's «🌸 Сонна настоянка: смерть не забирає сумку до повернення додому» while it works and not
      after; a second one refused in its own words and kept; a death on a walk prints the 🌸 line and «Принесено:» under the
      screen, and takes nothing;
      the next death wipes. Drink, walk, come home, die on the next walk: the bag goes. Drink, open a walk, turn back at the
      gate: still up.
- [ ] Міцна (its effect and wording since 2026-12-23: the block of that day): a second is refused with the time left and kept; at a full pool the clock still starts;
      once it runs out the profile's lines are gone.
- [ ] A 🏕 run: the governor drinks no tincture; dying under the ward the report prints its line and «Принесено»; home alive, the
      ward is gone.
- [ ] The forest edge shows no armour warning under the ward. The market takes a tincture and its card prints the share.

**Added 2026-11-05, late evening — plants in the grass (LIVE since the 2026-11-07 21:16 restart — Swift + content schema v31 + uk/en + tests, no
migration). `spec-bestiary.md` §16. Try it on the test
bot first:**
- [ ] `/content`: see the tinctures block above (they ship together).
- [ ] Walk fresh km: about one step in 33 reads «🍃 Знахідка в траві — 🌿 Чебрець × 1.» — thyme the commonest, pasque
      flower about one plant in ten; «🕊 Лише тиша» is rarer on fresh ground than before.
- [ ] With a full bag: «🍃 Знахідка в траві — 🌼 Звіробій × 1, але сумка повна — доводиться лишити.»
- [ ] The manor door's «Принесено:» lists the plants; a 🏕 report's events row shows «🍃 рослина × N» and its haul the
      plants.
- [ ] The bag → «🪨 Матеріали»: the four plants, each card with the owner's description and «🗑 Викинути»; the trader's
      sell list does not show them; the warehouse takes them.
- [ ] The bag and the warehouse read «🧪 Настоянки», not «Зілля» (2026-11-07, uk/en, the same restart).

**Added 2026-11-05, evening — the kill trophies (LIVE since the 2026-11-07 21:16 restart — content + uk/en + tests, no migration). `spec-bestiary.md`
§15. Try it on the test bot first:**
- [ ] `/content`: see the plants block above (they ship together).
- [ ] Win fights at km 1–7: about one viper in twenty leaves «✨ Знайдено 💧 Отрута × 1.», about one eagle in twenty «✨ Знайдено
      🪶 Перо × 1.»; a boar's «🦷 Ікло» line comes after its meat and hide.
- [ ] With one free place a boar takes its meat; the hide and the fang go to the ground («✨ Ви помічаєте … але сумка
      повна…»), never the meat for the fang.
- [ ] The manor door's «Принесено:» and the 🏕 report list the trophies («• 💧 Отрута × N»).
- [ ] The bag → «🪨 Матеріали»: the five sit together at the end. A trophy's card: its name and description, «🎒 У сумці:
      N», «🗑 Викинути 1» / «🗑 Викинути всі (N)», «🔙 До списку» — no «Зʼїсти», no ingredient line.
- [ ] The warehouse takes them and gives them back; the trader's sell list does not show them.
- [ ] Deeper (km 12+): «📯 Ріг» and «🐾 Кіготь» at about one fight in seven; the rabid bear's claws come two at a time.

**Added 2026-11-04, night — `/news`, a developer's message to every player (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, the same restart as
the hazel; no migration, the digest unchanged). Try it on the test bot first:**
- [ ] From a developer account: `/news` → «📣 Надішліть повідомлення для гравців… Його отримають N гравців.» with
      «❌ Скасувати»; N is the registered players less the sender. From any other account `/news` does nothing new.
- [ ] Send a text with bold and a link: the bot shows its copy, then «Вище — так його побачать гравці. Надіслати N
      гравцям?» [✅ Надіслати] [❌ Скасувати]; the screen you stood on did NOT redraw at your message.
- [ ] ✅ → «📣 Надсилаю…» → «📣 Надіслано S з N.» (+ «Не доставлено F…» if anyone blocked the bot); a second account
      receives the copy with its formatting, no «переслано», its keyboard unchanged. A second ✅ on the same question
      answers «Ця чернетка вже неактуальна…» and sends nothing.
- [ ] A photo with a caption goes out as a photo with that caption. ❌ at either step: «Скасовано. Нічого не
      надіслано.» A command (`/menu`) typed while the draft waits works as usual and is not taken as the news.
- [ ] An album of two photos after `/news`: ONE preview and one question (the first photo); delete your message, then ✅:
      «Не доставлено жодному. Можливо, ваше повідомлення видалено…».

**Added 2026-11-04, evening — «слот» retired from the Ukrainian copy (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — uk.json + four call sites, the same
restart as the hazel; no migration, the digest unchanged):**
- [ ] 🏰 Маєток → 🌾 Ділянка: «Ділянок зайнято: 2 / 3. Тапніть ділянку…», «🌳 Ділянка 1 · Ліщина — 5/5 🌰», «➕ Ділянка 3 ·
      вільна»; the buttons are the plot's own icon and name — «🌳 Ліщина», «🪚 Лісопилка», a repeated type numbered within itself in
      place order («🌾 Ферма (1)», «🌾 Ферма (2)»), an empty place «➕ Ділянка 3» (do two to a row fit a phone?); the picker «Що збудувати на ділянці 3?»; the build banner
      «✅ 🌾 Ферма закладена на ділянці 3.» (a coop «…закладений…»); a harvest «✅ Ділянка 2 — …, додано на Склад 📦».
- [ ] A full plot's push: «Ферма (ділянка 2) заповнена.»; an estate upgrade's banner line «🌾 Ділянки: 4 (+1)».
- [ ] 🎒 Сумка: «5/35 місць (вільно 30)». A full bag at the trader, the tavern and a plot harvested to the bag: «Сумка
      повна — вільно 1 місце / 3 місця / 5 місць…» (try 1, 3 and 11 free: «11 місць»).

**Added 2026-11-04, later — the bag's free room (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, the same restart as the hazel; no migration,
the digest unchanged):**
- [ ] 🎒 Сумка, at the estate and in town: «🎒 Сумка  5/35 місць (вільно 30)» — the cap less what is carried, worn
      gear not counted.
- [ ] On the forest trail the bag reads «🎒 Сумка (5/35, вільно 30)»; it moves with every find and meal.
- [ ] Склад → a stack's card → «⬇️ ✏️»: «Скільки бажаєте взяти в сумку? (вільно 30)»; type more than fits → «❌ Не
      вміститься, у сумці місця на 30.» — the same number. An old «✏️ N» → «Куди?» → «⬇️ 🎒» left in chat asks
      the same. «⬆️ ✏️» still reads «Скільки покласти на склад?».
- [ ] Крамар → buy: «Скільки «Лісові ягоди» купити? (у 🎒 вільно 30)» (the 🎒 drawn, no raw `%{…}`); type a letter → the
      question again, number and all, with «❌ Введіть додатне число». Sell: «Скільки «Лісові ягоди» продати?».

**Added 2026-11-04 — the kitchen cooks several at once (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, the same restart as the hazel; no
migration, the digest unchanged):**
- [ ] 🍳 Кухня → «🍠 Печена картопля» with 7 🥔 and 12 🪵 between the bag and the warehouse: a column, a button a
      row — «🍳 Готувати», «🍳 ×5», «🍳 Усі (7)», then «📌 У нотатник» and «🔙 Назад». Five possible: only «🍳 Усі (5)»
      under «🍳 Готувати»; one possible: «🍳 Готувати» alone.
- [ ] «🍳 Усі (7)» → «✅ Приготовано 7× 🍠 Печена картопля — у сумку 🎒», the card redrawn at «❌ 1× 🥔 Картопля
      (0/1)» with no batch buttons. «🍳 ×5» cooks five and the card offers what is left.
- [ ] A bag that fills during a batch: «✅ Приготовано N× … — K у сумку 🎒, M на склад 📦», every icon drawn (no raw
      `%{…}`).
- [ ] Eat a potato with the card still open, then tap its old «🍳 Усі (N)»: the card redraws with the new count and
      nothing is cooked.
- [ ] 🛠 Майстерня → «🔳 Залізний злиток»: «🔨 Створити» alone, one at a time (the owner's «Лише кухня»).
- [ ] At level 4 «Вогонь у печі» (cook a dish) is answered by a batch as by one dish.

**Added 2026-11-02, evening — the autumn capital map (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — a picture only, the same restart as the hazel):**
- [ ] 🏛 Столиця (the square), «👑 Замкова» and «🏘 Поділ» each show the autumn map with pumpkins, the castle labelled
      «Палац» (the green map said «Корона») — the owner's picture, one file in three slots (`welcome`, `street_castle`,
      `street_lower`), as the green one was. The owner did not call it seasonal; the green map, if wanted back:
      `git show 873e426:Assets/capital/welcome.jpg` into all three, then a restart (the bot caches a picture's Telegram
      id in memory until it restarts). **Replaced 2026-12-01** by the owner's winter map (the winter-art block).

**Added 2026-11-02 — the blood board only while a holiday is open (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift, `3384600`, the same restart as the hazel;
no migration, the digest unchanged):**
- [ ] 👤 Профіль → 📓 Нотатник → 🏆 Рейтинги: the five tabs and «🔙», no «🩸 Кров для Короля» row.
- [ ] A 🏆 screen left in chat from before the restart: its «🩸 Кров для Короля» tab (and its ◀️ / ▶️, if the board
      had pages) opens «⚔️ Рівень», page 1 — not an empty blood board.
- [ ] At the palace a flask-holder who has not collected still reads the place under the King's words («🥇 1-ше
      місце · N 🩸», «7-ме місце · N 🩸») and can collect: the prize ranks by `EventStandings`, never by the board.

**Added 2026-11-01, late night — the plot's «📌 У нотатник» and «ємність» (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, the same
restart as the hazel; no migration, the digest unchanged):**
- [ ] «➕ Ділянка N» → a type → the build card: three buttons, each on its own row — «✅ Будувати», «📌 У нотатник»,
      «🔙 Назад»; the yield line reads «— 2/год, ємність 10» (no «єм»), the picker's lines too, the mine's iron line
      included.
- [ ] «📌 У нотатник» → «📌 Записано в нотатник (1/3)», the button turns «📌 Прибрати з нотатника» (does it fit
      its row on a phone?). 📓 Нотатник → 📌 Рецепти: «🌾 Ферма · Ділянка, маєток» and the card's materials,
      counted bag + warehouse, «❌ Ферма» under them.
- [ ] Build ANOTHER type first: the farm stays in the journal at the next plot's price (×N+1). Then build the farm on
      any slot: the note is gone from 📌 Рецепти, silently.
- [ ] With three notes already, «📌 У нотатник» on a plot: the modal «У нотатнику вже 3 рецепти…», the card unchanged.
- [ ] A build card left in chat for a slot since built on: «📌» answers «🚧 Ця ділянка вже зайнята.» and pins nothing.
- [ ] English: "capacity" for "cap", "Plot, estate" in the journal.

**Added 2026-11-01, night — the hazel every estate starts with (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + content schema v30 + uk/en and the
`PlantHazel` migration, which REWRITES ROWS; `content/spec/spec-progression.md` §8):**
- [x] Before the restart, on the Pi: `SELECT slot_index, plot_type, count(*) FROM plots GROUP BY 1, 2 ORDER BY 1, 2`
      and `SELECT count(*) FROM users WHERE registration_step >= 7`. After it, the same: slot 0 is `hazel` alone, one
      per registered account, and every built plot one slot higher. Verify the TABLE, not the log line.
      **Done 2026-11-05 13:28:** before, 60 plots in slots 0…5 and 45 accounts at step ≥ 7; after, slot 0 is `hazel` ×45
      alone, every type's count one slot higher, 105 plots, no registered account without its hazel, no slot held twice;
      the log: «60 plot(s) moved down a slot, 45 hazel(s) planted».
- [ ] A new account: the welcome ends «🌳 Біля хати ростуть кущі ліщини, і горіхи вже стиглі. Зберіть їх: 🏰 Маєток →
      🌾 Ділянка.»; 🏰 Маєток → 🌾 Ділянка reads «Ділянок зайнято: 1 / 1» and «🌳 Ділянка 1 · Ліщина — 5/5 🌰»; no push came
      for that first fill.
- [ ] «🌳 Ліщина» (the button): «🌳 Ділянка 1 · Ліщина», the description, «🌰 Лісові горіхи — 5/5 · 1/год»; «🎒 До сумки» → «✅ Ділянка 1 —
      +5 🌰 Лісові горіхи, додано в Сумку 🎒», the list at 0/5. Five hours later the push «🌳 Ліщина (ділянка 1)
      заповнена. Готово до збору: 5 🌰 Лісові горіхи».
- [ ] An estate that existed (T3, a farm and a coop): «Ділянок зайнято: 3 / 3», the hazel ripe on top, the farm and the
      coop in slots 2 and 3 with what they held; no push for the hazel.
- [ ] Estate T2: «➕ Ділянка 2 · вільна»; the picker lists four types, no hazel; the farm asks 10 🪵 2 🟫 3 🥔 — still the
      light first price, no 🧱 or 🔩.
- [ ] «Перша ділянка» (L4): «🌾 Зайняти ділянку» stays ❌ with the hazel alone, ✅ after «✅ Будувати»; «Урожай»
      closes on a harvest of nuts.
- [ ] An old plot list from before the restart: its «Слот 1» opens the hazel's card (harmless); an old «➕ Слот N» for
      a slot that is now built says «🚧 Ця ділянка вже зайнята.» (old buttons keep the old word)
- [ ] `/content` reads schema v30, hash `95421568`.
- Existing players are NOT told in the game (2026-11-04, the owner: «Нічого в грі» — offered a line in «📟 Артанія
  прокидається…» or the first-fill push): their hazel is planted ripe with no push, and the welcome reaches new accounts
  only. The chat announcement (the testers' list) carries it; the ready reply for «my farm moved» is in
  `.memory/live-ops.md`.

**Added 2026-11-01, evening — the bag's item card, step 3: the warehouse (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, the same build as
steps 1–2; no migration):**
- [ ] 🏰 Маєток → 📦 Склад → 🍖 Їжа / 🪨 Матеріали: one button per item, «🫐 Лісові ягоди · 🎒4 / 📦12», no
      «⬆️ +1 / ⬇️ +1 / ✏️ N» under it; «📦 Викласти все» still under the list.
- [ ] A name: the card in place — description, «🎒 У сумці: 4 · 📦 На складі: 12», «⬆️ 📦 1» «⬆️ Усі (4)» «⬆️ ✏️»,
      «⬇️ 🎒 1» «⬇️ Усі (12)» «⬇️ ✏️», «🔙 До списку» (the words «На склад 1» / «У сумку 1» became 📦 / 🎒 on 2026-11-05). A side with none has no row, a side with one only its «1».
      No «Викинути».
- [ ] «⬇️ Усі (40)» with 10 free places in the bag: 10 move, «🎒 … ×10 — забрано зі складу. Решта (30) не вмістилась:
      сумка повна (25/25).»; with the bag full: the modal «🎒 Сумка повна…», nothing moves. The same way up, full
      warehouse.
- [ ] «⬇️ ✏️»: «Скільки бажаєте взяти в сумку?» at once (no «Куди?»); type 3 → the card redraws with the new counts.
- [ ] 🗡 Спорядження: copies end in 🎒 or 📦; a tap opens the copy's card (stats, wear) with «🛡 Одягнути» and «⬆️ На
      склад» / «⬇️ У сумку» — since 2026-11-05 «⬆️ 📦» / «⬇️ 🎒» (a class weapon has no «⬆️ 📦»).
- [ ] «🛡 Одягнути» on a 📦 hood while a hood is worn: the list shows the old hood 📦 (its own wear and «+N»), the new
      one is worn (the profile's 🛡 Спорядження), the bag's count unchanged. On a 🎒 copy: the old one goes to the bag.
      **The 11-01 test-bot run never reached the 📦 case** (read on `roi_test`: no hood went to the warehouse) — give the
      two hoods different wear first, so the swap shows which kept what.
- [ ] A warehouse screen left in chat, tapped during a walk or a passive run: the modal «🏕 Ваш намісник у дикій пущі…»,
      nothing moves.
- [ ] An old warehouse message from before the restart: «⬆️ +1» / «⬇️ +1» still move one, «✏️ N» still asks «Куди?»
      and lands on the card.

**Added 2026-11-01, afternoon — the bag's item card, step 2: the trail bag (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift, the same build as step 1;
no migration — a walk in progress across the restart keeps its «Принесено»):**
- [ ] On a walk, «🎒 Сумка»: ONE list — the food first, then the materials — «🫐 Лісові ягоди × 9», no «🍴 Зʼїсти»
      in it; «🔙 Назад» still closes the bag.
- [ ] A name: the same card as at home, in place; «🔙 До списку» draws the list again.
- [ ] «🍴 Зʼїсти» / «До повної снаги (N)» / «Зʼїсти всі (N)» on the walk as at home; raw food has no «Зʼїсти».
- [ ] «🗑 Викинути 1» and «🗑 Викинути всі (N)» on the walk: a material leaves the bag, the title's «(N/25)» drops,
      and the next find that would not have fit now fits.
- [ ] The door: find 5 pebbles, throw 3 away, eat 2 of 9 berries found → «Принесено:» lists 🪨 × 2 and 🫐 × 7, never
      the thrown or eaten ones.
- [ ] A trail-bag message from before the restart: its «🍴 Зʼїсти» eats one and lands on that item's card.
- [ ] In the holiday manor the bag works the same; a passive run's bag still refuses every card button.

**Added 2026-11-01, midday — the bag's item card, step 1 of 3 (LIVE since the 2026-11-05 13:28:03 restart, `46437bf` — Swift + uk/en, a Pi BUILD and
`pm2 restart ROI`; no content change, the digest unchanged; the design: `.memory/sessions.md` → the 11-01 midday entry):**
- [ ] 🎒 Сумка → 🍖 Їжа: one button per item («🍲 Юшка мисливця × 3»), no «🍴 Зʼїсти» in the list, «🔙 До категорій».
- [ ] A dish's name: its card in the SAME message — name, description, «🍖 +42 Снаги · ❤️ +11 ОЗ», «🎒 У сумці: 3»,
      «🍴 Зʼїсти», «🗑 Викинути 1» «🗑 Викинути всі (3)», «🔙 До списку».
- [ ] «🍴 Зʼїсти»: the usual banner, the card stays with «У сумці: 2»; the last portion lands on the list (the root if
      the category emptied).
- [ ] The many-portion button, on a level-5 account (pool 125): at 🍖 20/125 with 5 × 🍽 «🍴 До повної снаги (2)» →
      «✅ Бенкет Намісника × 2 — +105 снаги (125/125), +36 ОЗ (…), 🍖 снага повна», then no such button; 4 berries at
      20/125 → «🍴 Зʼїсти всі (4)»; at 122/125 none (one berry fills it).
- [ ] A stale card: eat in another bag message, then tap the old card's «До повної снаги (N)» — the card redraws with
      the new N and nothing is eaten.
- [ ] 🥔 Картопля / 🥩 Сире м'ясо: «🔥 Це інгредієнт: спершу на кухню.», no «Зʼїсти».
- [ ] «🗑 Викинути 1» and a lone unit's single «🗑 Викинути»: asked since 2026-11-07 — the block of that date.
- [ ] «🗑 Викинути всі (6)»: «🥔 Картопля — викинути всі 6? Повернути не вийде.» → «🗑 Так, викинути» → «🗑 Викинуто:
      🥔 Картопля × 6» and the list; «🔙 Назад» returns to the card.
- [ ] A taken delivery job (the innkeeper's «Солодке до столу», 6 berries): the berries' card and the discard question
      carry «⚠️ Взяте замовлення: Солодке до столу — N/6»; the trader's sell prompt still carries it (`QuestWarning`).
- [ ] 🪨 Матеріали: the card with the description, «🎒 У сумці: N» and the two discard buttons only.
- [ ] 🗡 Спорядження: worn rows end in ✔️; a tap draws the card IN PLACE (it used to be a new message) with «❌ Зняти»
      or «🛡 Одягнути»; the tap flips it and the banner says so; spare boots put on → the worn pair goes back to the bag
      and the ✔️ moves. A sword's card reads «(рівень 2)», not «(T2)». No «Викинути» on gear.
- [ ] During a passive run a card opens, and every button on it answers «🏕 Сумка з намісником у поході…».
- [ ] A bag message from before the restart: its «🍴 Зʼїсти» still eats one, a name opens the card.

**Added 2026-11-01 — the prizes at the palace (LIVE since the 2026-11-01 17:21:25 restart, `b04bef3`; spec §4.8):**
- [x] After the restart, the TABLE: `rewarded_at` is `timestamp with time zone`, nullable; 16 flasks, all NULL, 15 with
      blood (read 17:21:47).
- [x] At 18:00 the finale, then in the same sweep «👑 Король кличе до палацу…» to the participants ONLY (not Leyfor,
      flask without blood; not a player who never went in): `event_notices` → `rewards_call` = the flasks with blood.
      Read 18:02: `finale` 44 markers 18:00:43–:50, `rewards_call` 15 at 18:00:51–:53 = the 15 flasks with blood; 22 × 403
      in the log since the restart (the restart notice's 11 and the finale's 11 — players who blocked the bot), no
      409 / 429 / 5xx, no `[WATCHDOG]`.
- [ ] In the palace a participant sees, under the palace card, the King's words, «🥇 1-ше місце · N 🩸» (a medal for
      1–3 only) and «💰 …» with «🎁 Отримати нагороду»; a non-participant sees nothing new.
- [ ] The tap: 🟡 / 🪙 / 5 × 🍽 as the place pays (spec §4.8 table), the button goes, the receipt banner names each
      part with its balance; NO separate «🟡 Вам нараховано…» from the watchman afterwards.
- [ ] A second tap (or the offer on a second palace visit, tapped twice) pays nothing; the offer is gone on the next visit.
- [ ] A full bag: the modal «🎒 У сумці бракує місця…», nothing paid, the offer still there.
- [ ] Who has collected: `SELECT u.nickname, b.total, b.rewarded_at FROM event_blood b JOIN users u ON u.id = b.user_id
      WHERE b.event_id = 'veles_night_2026' AND b.total > 0 ORDER BY b.total DESC;`

**Added 2026-11-01 — the prize announcement (LIVE since the 2026-11-01 09:56 restart; sent to 44 players at 10:00:36):**
- [x] At 10:00 Sunday every registered player gets «📜 <b>Оголошення Палацу</b> …» once, «до 18:00» in it; count it:
      `SELECT count(*) FROM event_notices WHERE event_id = 'veles_night_2026' AND notice_id = 'prizes';`
- [ ] A player who first turns up after 18:00 is not sent it (its `until` is the close).
- [ ] `/content` reads hash `6e734f14` after the restart (the older blocks' `231acc72` is the hash from the 10-31 02:01
      restart until this one).

**Added 2026-10-31 — the autumn road (LIVE since the 2026-10-31 02:01 restart; a picture only):**
- [ ] A trip between the estate and the capital, both ways, shows the autumn forest from the saddle (setting out,
      «↩️ Розвернутись», «how long is left»). The owner: for the whole autumn, not just the holiday. **When autumn is
      over**, put the green summer road back (`git show 2ed296e:Assets/travel/road.jpg > Assets/travel/road.jpg`) or the
      owner's winter one, and restart: the bot caches a picture's Telegram id in memory until it restarts. **Done 2026-12-01:**
      the owner's winter road (the winter-art block).

**Added 2026-10-30 — stronger beasts (LIVE since the 2026-10-31 02:01 restart — content only; `spec-bestiary.md` §14):**
- [ ] `/content` reads hash `231acc72` after the restart (the holiday's `artFrom` moved it from `30a590f0`).
- [ ] A fight with the moose (km 12–16) on a T1 estate shows ❤️ 102 on the creature's line (94 before); the rabid bear
      at km 39+ shows 236 at T1 (×1 + 0.1·(tier − 1) above it).
- [ ] A kill pays the XP it paid before (the moose 160, the rabid bear 780).
- [ ] The viper, the eagle, the boar and the fox are unchanged (the fox ❤️ 86 at T1).
- [ ] A fight in progress across the restart carries on (its HP over the new maximum).
- [ ] Велесова ніч's bats and rats are untouched (their lines come from `EventMath`, not the roster).
- [ ] A 90-minute 🏕 run (it turns at km 15) meets the raised moose: read a report's fights and HP.

**Added 2026-10-29 — Велесова ніч (LIVE since the 2026-10-31 02:01 restart — schema v29, the three migrations verified on the tables;
`content/spec/event-veles-night.md`). It runs ONCE, so it is walked as it happens:**
- [ ] Before Sat 09:00 nothing shows; at 09:00 / 14:00 / 16:00 the three decrees, each once (`event_notices`).
- [ ] Sat 12:00: the new day reads «🌑 Новий день, та сонце з самого ранку світить, як у сутінках…», the boards'
      line kept (and the «locked» tail for a carried job); Sun 12:00 the second one, «…сьогодні о 18:00».
- [ ] Before 12:00 the capital is as usual (only the 09:00 decree has gone out); from 12:00 the welcome ends
      «…долинає марення.» and the palace reads «Тронна зала порожня…» under the empty throne — both lines go with
      their pictures (the owner, 2026-10-31).
- [ ] From 12:00 the art (not 09:00 — the owner, 2026-10-31; `events.json` → `artFrom`): before noon the usual pictures;
      then the capital map with pumpkins on the square AND both streets, the empty throne in the
      palace; the manor's picture on the first screen after «🕯 Увійти» only. After Sun 18:00 the usual art again.
- [ ] Sat 18:00: ONE message, the summons («🕯 З палацу. Гінці скачуть…», reworked 10-30) — no story pushed.
- [ ] From 18:00 «👑 Палац» without the flask: the card as usual, then 🕯 the story and 📜 the scribe with
      «🩸 Взяти флягу» («до неділі, 18:00,»); again on the next visit if not taken. The tap strips the button,
      the words stay, «✅ Срібна фляга…» above the input; the next visit is the card alone. A tap from the estate
      works too; after the close the button goes with the ruin's alert.
- [ ] km 5 without the flask: the manor with «Брама прочинена, та писар кликав спершу до палацу…» and no button.
- [ ] Sun 12:00 without the flask: «Хто ще не забрав у палаці флягу — поспішайте.»; with it, the old sentence.
- [ ] From 18:00 the tavern and the fortune teller carry their line under the usual greeting (m and f).
- [ ] An active walk WITH the flask reaching km 5 gets the entrance once («🕯 Увійти до маєтку»); a quiet step, a forest fight
      won at km 5 and a resume at km 5 each show it; walking 5 → 6 → 5 does not repeat it.
- [ ] The gate's question lists what a death would take (or «Сумка порожня…»); «🌲 Лишитися в лісі» puts the
      entrance back; an old entrance tapped at km 7 is an alert; tapped after the close, the ruin.
- [ ] Inside: «🚶» is a fight every time, bats and rats both turn up; the room's line at depths 4, 7, 10; «🔙» is
      refused; the fight has NO flee button (a typed flee is refused too); «🎒 Сумка» eats between fights.
- [ ] A bat pays ⌈d/2⌉, a rat d (`🩸 +N`), the card under the fight says «За цей похід · у флязі» (was «спуск» to 10-31); XP 38 / 57.
- [ ] «🎃 …Велесовий гарбуз…» on about one step in ten: no fight, the depth moves on, «✅ +N снаги (…), +M ОЗ (…)»
      a quarter of the maximum each (capped, «… повна» when topped), the next creature one deeper; on a room's first depth NO room line over it (10-31).
- [ ] «🏆 Рейтинги» shows «🩸 Кров для Короля» from 18:00 (a row of its own), ranks with ties shared.
- [ ] A death in the manor: «💀 Ви полягли в маєтку Велеса», the flask's line, the bag gone, the home at 1 HP.
- [ ] Sun 18:00: the finale to everyone — the podium, «Ви принесли N 🩸 — K-те місце», or «Цього разу ви до
      маєтку не ходили»; a player still inside is walked out at the next tap; a kill after 18:00 pays nothing.
- [ ] `/reload` while someone is inside is refused if the bundle drops the holiday (`LiveReferenceCheck`).

**Added 2026-10-27 — the forest's Defend set by the owner's numbers (`83002a6`, LIVE since the 2026-10-31 02:01 restart;
schema v28):** one account of each class, a beast of about their level (the
numbers are means — read several taps).
- ⚔️ «🛡 Парирувати»: its line strikes about 40% of a clean hit (Надійка against 🦬 Зубр ≈11, was ≈8); the beast's
  answer is unchanged (DEF ×2).
- 🏹 «💨 Ухилитися»: the knife strikes about 45% (Лайкмен against Зубр ≈14, was ≈5); the beast misses a little more
  often (dodge ×2).
- 🔮 «🌀 Магічний бар'єр»: the spark strikes about 30% (Ivan against Зубр ≈9, was ≈5); 70% of a landed blow comes
  through (was 40% — Ivan ≈6 against Зубр, was ≈3.5).
- 🏹 «🌑 Тінь лісу» (L11, Training Ground): its knife stays small, about 15% — unchanged on purpose; «🏰 Залізна стіна»
  and «🪞 Дзеркальний щит» unchanged. The arena's duel and the 🏕 run unchanged. `/content` reads hash `231acc72` (schema v29 — the whole restart's, with Велесова ніч and the stronger beasts; it was `a3f69d76` before them).

**Added 2026-10-24, night — the armour repair back at ×0.5 (`a0386b1`, LIVE since the 2026-10-31 02:01 restart;
content only):** an account wearing Forester pieces with some wear.
- 🏛 Столиця → «🏘 Поділ» → «🛠 Майстер» → «⚒️ Полагодити»: a hood missing 10 points costs 10 🪙 (5 before the
  restart), boots 16, breeches 25, jerkin 30; a piece at 0/50 costs 50 / 80 / 125 / 150. One point missing: hood 1, boots 2, breeches 3,
  jerkin 3 (rounded, at least 1).
- The weapon's line still costs 1 🪙 a point; after any armour repair the piece's maximum is 1 lower, as before.

**Added 2026-10-24, evening — the gear sheet explains the wear (`cf6e3ea`, LIVE since the 2026-10-31 02:01 restart;
Lingo):** any account.
- 👤 Профіль → «🛡 Спорядження»: under the slots, «🔧 Як зношується», then «Кінець бою в лісі знімає міцність з
  випадкової одягненої речі: перемога — 1 очко з шансом 50%, втеча — 1, смерть — 2. У поході 🏕 — так само за кожну
  сутичку. Арена й тренування не зношують.» and «На 0 броня нічого не дає й не рахується в комплект, а зброя має
  лише половину сили. Лагодить Майстер у столиці; кожен ремонт броні зрізає 1 з її максимуму.» The old line «Знос
  витрачається в боях…» is gone.
- English: «How gear wears», «a win — 1 point at a 50% chance, a flee — 1, a death — 2».

**Added 2026-10-24, later — a fight wears less (`6620d39`, LIVE since the 2026-10-31 02:01 restart; schema v27):**
an account wearing the Forester set and its weapon, the durability of each piece noted first (🎒 → the piece →
«Міцність N/M»).
- Ten won fights in the forest: the kit loses about five points in all, spread over random pieces — some wins
  take nothing, none takes two.
- A successful escape («🏃 Відступити» / «🌑 Сховатись у тіні» / «🔮 Телепортація»): exactly one point; a death: exactly two (worn pieces survive the wipe).
- A 🏕 run of several fights: its report's won fights cost about half a point each, a lost one two.
- `/content` reads schema v29 and hash `231acc72`, the whole waiting restart's (the repair price above moved it from
  `90abd2c4` to `c8d337fe`, the Defend to `a3f69d76`, Велесова ніч to `42ec1955`, the stronger beasts to `30a590f0`, the
  holiday's pictures from 12:00 to `231acc72`).

**Added 2026-10-24 — a plot costs materials (`bac1a70`, LIVE since the 2026-10-31 02:01 restart; schema v26):** an
account with an empty slot and no plots yet (a first plot), and one that has plots (a later one).
- 🏰 Маєток → «🌾 Ділянка» → «➕ Ділянка N» (it said «➕ Слот N» until 2026-11-04) → the picker (unchanged) → «⛏ Шахта»: the card as before, then «📜 Матеріали»
  with «12× 🪵 Сосновий брус» and «3× 🟫 Шкура» — a FIRST plot asks no 🧱 and no 🔩 — each line ✅ / ❌ with
  «(have/need)» counted over the bag and the warehouse together, then «⚠️ Ділянку не можна перебудувати.»
- One short: «✅ Будувати» → the modal «🚧 Не вистачає матеріалів:» and the ❌ row; the card stays, redrawn.
- Enough: «✅ Будувати» → the plot list and «✅ ⛏ Шахта закладена на ділянці N.» («🐔 Курник закладений…» since 2026-10-31); what was in the bag is taken first, the
  warehouse gives the rest.
- A second plot, a coop: «16× 🪵 · 10× 🪨 · 2× 🧱 · 6× 🥚»; a third farm «30× 🪵 · 6× 🟫 · 3× 🔩 · 9× 🥔»; a sixth
  mine «72× 🪵 · 18× 🟫 · 12× 🔩 · 6× 🧱».
- Plots built before the restart are untouched, and nothing is charged for them. English: «📜 Materials»,
  «🚧 Not enough materials:».

**Added 2026-10-23 — clay costs 24 / 12; «Мʼясо в глині» is 2 🥩 + 1 🥔 + 🧱 + 🪵 (`34fe88c`, live since 2026-10-23 22:46):**
any account,
plus one at estate T6+ that knows the dish (Nerif, Дарина, Володимир and анія do).
- «💼 Крамар» → «💰 Купити» → «🪨 Матеріали»: «🧱 Дика глина · 🪙 24»; its card «Ціна: 🪙 24»; «🪙 Купити», 10:
  «✅ Дика глина ×10 — куплено за 🪙 240». «💸 Продати»: the clay row reads «🧱 Дика глина · 🎒 N · 🪙 12».
  Iron still 20 / 10.
- «🍺 Шинок» → the menu: «🫕 Мʼясо в глині · 🪙 135»; its card grants +54 снаги and +14 здоров'я; the Feast
  still «· 🪙 180».
- 🏠 Дім → 🍳 Кухня → «🫕 Мʼясо в глині»: 2× 🥩 Сире м'ясо, 1× 🥔 Картопля, 1× 🧱 Дика глина, 1× 🪵 Сосновий брус;
  under «📊 Ефекти» «+54 🍖 Снага» and «+14 ❤️ Здоров'я». Cook one and eat it: +54 Vigor, +14 HP. A portion
  cooked BEFORE the restart restores 54 / 14 too (the value is read at eating). A «📌» note on the dish
  lists the new ingredients.
- Unchanged, glance only: the estate's T3 → T4 card still asks 10× 🧱, the mage's staff t2 → t3 still 3× 🧱.

**Added 2026-10-23 — the archer's Defend is «💨 Ухилитися» (`e9bdb78`, live since 2026-10-23 22:46):** an archer account.
- In a forest fight the top row reads «🏹 Випустити стрілу» · «💨 Ухилитися». Tap it: «💨 Ви пірнаєте вбік і
  черкаєте ножем — 🐗 … втрачає N ОЗ.», then the beast's line. A warrior's «🛡 Парирувати» still prints «🛡 Ви
  тримаєте удар і зачіпаєте у відповідь — …»; a mage's barrier its spark.
- The training dummy: the same line. English: «💨 Dodge», «You duck aside and nick … with your knife for N HP.»
- A fight left open across the restart: its keyboard still says «💨 Швидкий маневр»; tapping it answers
  «⚔️ …» with the new keyboard, and the next tap works.

**Added 2026-10-23 — the manor door names what an active walk brought (`ea52cf6`, live since 2026-10-23 22:46; the
`haul` column verified at 22:46):** any account at the estate, the bag with a few free slots.
- BEFORE the deploy restart: «🗺 Дослідити» → «🏃 Розвідка», walk to km 2 or more and leave the walk open.
  After the restart, walk it home: «🏰 Ви повертаєтеся додому…» alone, no «Принесено:» (its finds before the
  restart were never counted).
- After the restart, on Postgres: `exploration_state` has a `haul` column (verify the table, not the log).
- A new walk: a few km out, a find or two, a won fight with a drop, eat one found berry from «🎒 Сумка»,
  walk home. Under the arrival line: «Принесено:», one «• 🫐 Лісові ягоди × N» row per item, the berries one
  fewer than found; «🪙 Знайдено N срібників» under them if a step found silver.
- Fill the bag, then find something it refuses («Сумка повна — лишається на землі.»): the door does not list it.
- Walk to km 1 and straight back with nothing: «Принесено:» and «з порожніми руками». Step back at km 0
  (never left): the arrival line alone.
- A passive run's report is unchanged — a refused find still reads «× 0 (N лишилось у лісі — сумка повна)».

**Added 2026-10-23 — every material is foraged at every km (`8308be6`, live since 2026-10-23 22:46):** any account.
- `/content` (developer): the content hash reads `30b0d499` (with the other 10-20/23 changes loaded, the
  clay price among them; `8c6e2610` before it).
- Walk km 1–10 for a while: berries, nuts, lumber and pebbles still come most often, and now and then
  a potato, a duck egg, iron (about one new km in 67) and, rarely, clay (about one in 134) — each with
  its own «✨ …» find line, all eight already in the locales.
- Past km 40: potatoes and eggs lead, iron and clay come more often than in the shallows, and berries,
  nuts, lumber and pebbles still turn up. A passive run's «Принесено:» shows the same mix.

**Added 2026-10-22 — the forest edge names armour a death would take; an old edge opens nothing
(`4ebc80b`, live since 2026-10-23 22:46):** an account at the estate wearing the hood, with boots
bought from the Master still in the bag.
- «🗺 Дослідити»: under «На узліссі ви обираєте свій шлях:» — «⚠️ У сумці броня, яку ви не одягли:»,
  «   🥾 Чоботи лісника 50/50», «Смерть у лісі забирає все із сумки, а одягнене лишається з вами.»; the
  buttons «🛡 Одягнути», «🏃 Розвідка», «🏕 Експедиція».
- «🛡 Одягнути»: the same message redraws without the block; the banner «✅ Чоботи лісника — одягнено 📍»;
  the profile shows the boots worn.
- Take the boots off (🎒 Сумка → Спорядження → ❌ Зняти), «🗺 Дослідити» → «🏕 Експедиція»: the duration
  picker carries the block and «🛡 Одягнути» above the durations; tapping it redraws the duration picker.
- A spare: a second hood in the bag while one is worn — the block lists it and there is NO «🛡 Одягнути».
  Two hoods in the bag and none worn: the button puts on the better one (the higher «+N», then more wear
  left) and the other stays listed. Starving as well: the hunger line first, then the block.
- The old edge: open «🗺 Дослідити» BEFORE the deploy restart and leave it in the chat. After the restart,
  ride to the capital and tap «🏃 Розвідка» on it: the edge disappears and «🏛 Дикий ліс межує лише з
  маєтком…» answers (on the road: the road card; mid-walk: the walk resumes). At the estate it works.

**Added 2026-10-22 — «Руки майстра» names the place (`c011f9f`, live since 2026-10-23 22:46):**
an account holding the level-8 decree «Руки майстра» (👑 the palace's decree card): the line reads
«❌ 🔨 Викувати щось у Майстерні  (0/1)», where it said «Виготовити річ».

**Added 2026-10-22 — the road names the way back (`c011f9f`, live since 2026-10-23 22:46):** any account, 🏛 Столиця from
the estate.
- On the road to the capital tap 🏰 Маєток: «🐎 Ви в дорозі до столиці. Прибуття за …» and under it
  «Щоб повернути до маєтку — ↩️ Розвернутись.»; nothing turns. Tap 🏛 Столиця: the countdown alone.
- ↩️ Розвернутись, then 🏛 Столиця: «…в дорозі до маєтку…» with «Щоб повернути до столиці — ↩️ Розвернутись.»
- The same from the bag opened on the road (🎒 Сумка, then a place button on the keyboard under it).

**Added 2026-10-22 — a find that half fits (`c011f9f`, live since 2026-10-23 22:46):** an account whose bag has exactly
one free slot (fill it from the warehouse until the bag reads 24/25 at level 1).
- Walk the forest until a find of two (berries, lumber, pebbles…): «+1 🫐 Лісові ягоди» and under it
  «Сумка повна — ще 1 лишається на землі.»; the bag reads 25/25. A find of one still reads «+1 …» with no
  line; with the bag full, «+2 …» and «Сумка повна — лишається на землі.» as before.
- Kill a beast that drops 🥩 ×2 (Дикий лось, Олень-рогач, Зубр, Вепр-сікач, Дикий ведмідь, Тур — km 12–37) with one slot free: «✨ Знайдено
  🥩 Сире м'ясо × 1.» and the same «ще 1» line; a second drop after it reads «…але сумка повна…».
- A passive run that fills the bag: the report's loot line reads «• 🫐 Лісові ягоди × N (1 лишилось у лісі —
  сумка повна)», and the bag holds the N (a find of two used to land wholly in the brackets).

**Added 2026-10-21 — the warehouse's ℹ️ on a weapon (`40b52df`, live since 2026-10-23 22:46):** an account with a
spare class weapon — e.g. a «Простий лук» and an «Обточений лук».
- 🏰 Маєток → 📦 Склад → Спорядження: tap a bow's name, in the bag's rows and in the warehouse's — the alert
  shows that copy's own description («Грубо тесане дерево…» for the first, «Кору зчищено…» for the
  second), never `item.gear.simple_bow.desc`.
- An armour piece's name still shows its description; Матеріали and Їжа still show theirs.
- Move a piece, then tap its name on an older copy of the screen: the list redraws.
- With it (10-22), «майданчик» for «двір»: an account without the special attack at the capital's
  ⚔️ Ристалище reads «…його вчать на Тренувальному майданчику з 10 рівня.»; 🚪 Вийти from a training
  fight reads «🥋 Ви відходите від манекена — майданчик стихає.»

**Added 2026-10-21 — the keyboard stays (`6ac0351`, live since 2026-10-23 22:46):** an account at estate level 4+.
- 🥋 Тренувальний майданчик → a fight with the dummy → 🚪 Вийти → harvest a plot: the menu buttons stay
  under «✅ Ділянка N — …» («✅ Слот N — …» until 2026-11-04), and «🥋 Ви відходите від манекена…» stays in the chat above it.
- On a trader card, type «5» before «🪙 Купити» → «🔢 Спершу оберіть дію…» → buy: the buttons stay.
- At the estate (any screen of it), type a word: «👇 Оберіть, куди далі» with the menu buttons, no new
  estate photo; the estate screen above still answers its buttons. A fight button left on the keyboard
  («⚡ Удар магією») at the estate: the same line, and the fight's buttons are gone.
- The bag opened from the menu, a word typed: the same line; on the road, «↩️ Розвернутись» is on it.

**Added 2026-10-20 — the hub stops saying hello (`266ad57`, live since 2026-10-23 22:46):** any registered account.
- ⚙️ Налаштування → 🔙 Назад: the menu keyboard comes back under «👇 Оберіть, куди далі», no «👋 Вітаю».
- `/start` from the estate, the capital and the bag; a word typed on the hub: the same line.
- Registration's last step still says its own hello.

**Added 2026-10-20 — the forest goes on past km 49 (`1b99a3f`, live since 2026-10-23 22:46):** a
character that can reach km 50 — about level 25 by the spec's walk (`spec-bestiary.md` §10.6), or a
test account with the HP and Vigor for it.
- Walk past km 49: steps find things again («🥔 Картопля», «🥚 Качине яйце», «🧱 Дика глина», «🔩 Шматок
  заліза»), and a «🐺 Скажена зграя» or a «🐻‍❄️ Скажений ведмідь» steps out — about five packs to a
  bear. «🕊 Лише тиша» should be rare (5% of a fresh km), not twenty steps in twenty-one.
- Km 41–49 is still the bear's alone: no pack there.
- On the way back over km 50+ (a km walked once), the bear and the pack still step out.
- A passive run never reaches it (15 km at most) — nothing to check there.

**Added 2026-10-17 — the 🪙 Багатство board (`8320b92`, live since 2026-10-17 17:40):** any
account with some silver, and one with none.
- 📓 Нотатник → 🏆 Рейтинги: a third row «🪙 Багатство» under the four tabs; the tap opens «Хто має
  найбільше срібла» with «◀️ 1/3 ▶️» (26 purses on 10-17).
- Every other row reads «4. Amae» — a place and a name, no sum; your own row «11. Ви — 391 🪙», bold.
- Players with equal purses share a place («23.» three times on 10-17).
- An account with 0 silver: «У вас поки немає срібла.» under the rule, and it is listed nowhere.
- Spend some silver and reopen the tab: your place moves down at once.

**Added 2026-10-17 — a Telegram name in the welcome (`fb72d0d`, live since 2026-10-17 17:40):**
the stuck player, `7803243068`, has no way to know — their next message should get «👋 Welcome,
<🌷RILENX🌷>!» (the brackets shown as typed) and the language picker under it. Check `users` for their
`registration_step` leaving 0. To see it yourself: a test account whose Telegram first name holds
`<x>`, deleted from `users` first, then `/start`.

**Added 2026-10-17 — the leaderboard pages (`1f0ca8b`, live since 2026-10-17 17:40):** any account.
- 📓 Нотатник → 🏆 Рейтинги → ⚔️ Рівень: under the tabs «◀️ 1/4 ▶️» (37 players on 10-17); ▶️ redraws
  the same message, and page 2 opens «10. …» — the second of the two players sharing 10th, not «11.».
- ▶️ on the last page opens the first, ◀️ on the first the last; «1/4» redraws the same page.
- Your own line under «— — — — —» on every page you are not on, bold on the page you are.
- Switch to 🎖 Честь: page 1, and no arrow row while it has ten fighters or fewer.
- An old 🏆 button higher in the chat still works and opens page 1. The Arena's «Найкращі бійці» is
  still the top ten.

**Added 2026-10-13 — the mage's barrier strikes back (`32cf650`, live since 2026-10-17 17:40):**
a mage in any forest fight.
- «🌀 Магічний бар'єр»: «🌀 Магічний бар'єр мерехтить навколо вас і б'є іскрою у відповідь — 🐺 Скажений
  вовк втрачає 6 ОЗ.» (≈15% of a plain hit — 5–6 against the wolf at L9), then the beast's line as before
  with the blow cut by 60%.
- A beast left with fewer HP than the spark dies on it: the victory screen follows the barrier line.
- 🥋 The Training Ground's dummy takes the spark too; the warrior's and the archer's Defend lines are
  unchanged.

**Added 2026-10-12 — the expedition there and back (`fac8d5f`, live since 2026-10-13 18:54):**
an account with full HP and some Vigor. A run in flight at the restart resumes on its old 5-minute
plan and walks home.
- 🌲 → 🏕 Експедиція: the buttons read «30хв · 5 км», «1год · 10 км», «1год 30хв · 15 км» (only
  what today's budget still pays for).
- Send 1 h 30 and tap 🌲 mid-run: «📍 Намісник зараз на N км — іде вглиб.», later «… — повертається
  додому.», between the countdown and «Ви ще в поході 🏕.».
- 🎒 during the run: «🏕 Сумка з намісником у поході: …» under the title; «🍴 Зʼїсти», «Одягнути»,
  «Зняти» and «📖 Вивчити» answer with the modal «🏕 Сумка з намісником у поході. Повернеться через …».
  So does «🍴» on an old trail-bag message from an earlier 🏃 Розвідка.
- The report: «Досягнута глибина: 15 км», and the same km on 🌲 Глибина once he is home.
- Send him at 0 Vigor with a few berries: «🍴 Дорогою з'їдено: …» in the report, and «Принесено»
  without what he ate. With no food: «↩️ Розвернувся на 1 км: Снаги лишилось лише на дорогу, а їсти
  нічого.», home in 6 minutes.
- Send him under half HP: «↩️ Розвернувся на 1 км: ОЗ упали нижче половини.»
- A death names the losses after «… що він мав при собі:» (largest first), «дорогою додому» when on the
  way back.
- A female character: «Намісниця», «Розвернулася», «з намісницею».

**Added 2026-10-11 — the silver line on every question that spends silver (`ed01b79`, live since 2026-10-13
18:54):** an account with some silver.
- 🛠 Майстер → ⚒️ Полагодити → a worn piece: under «Бажаєте відремонтувати … за 🪙 N?» stands
  «✅ 🪙 Срібло  (have/N)» — ❌ when the purse is short.
- 🛡 Купити броню → a piece: the same line under «Бажаєте купити … за 🪙 N?».
- 🛒 Базар → 🛒 Купити → a lot: the same line under «Купити … ×N за …?».
- 🔮 Ворожка → 🕯 Відчарувати: the same line under the question.
- The enchant card, the lesson, the estate upgrade and the Training Ground print their silver line
  exactly as before.

**Added 2026-10-11 — a broken piece no longer counts toward its set (`37a0ebc`, live since 2026-10-13
18:54):** an account wearing the whole Forester set.
- Note the profile's 🛡 Захист and ❤️ maximum with every piece whole.
- In DBeaver set the worn jerkin's `durability` to 0 and restart, or let a fight break it: 🛡 drops
  by 6 and the ❤️ maximum by 12 — the jerkin's own 4 🛡 · 6 ❤️ plus the four-piece +2 🛡 · +6 ❤️ (it
  used to drop by 4 and 6). The two-piece +2 dodge stays. Mended at the Master, both come back.

**Added 2026-10-11 — a lone unit needs no quantity (`37a0ebc`, live since 2026-10-13 18:54):** an
account holding exactly one unit of something.
- 💼 Крамар → 💸 Продати: a row reading «🎒 1» sells on the tap, with «✅ … ×1 — продано за 🪙 N»
  and the list redrawn. «🎒 2» or more still asks «Скільки … продати?». Take a job that needs the
  item, and the lone unit asks again, with the ⚠️ line.
- 🛒 Базар → 🏷 Продати: a lone unit asks the price straight away («Яку ціну за весь лот (1×
  …)?»); the lot appears after the price.
- 🤝 Обмін: a lone stackable joins the offer on the tap; a second tap takes it back out.
- 🏰 Гільдії → 🏦 Сховище: a lone unit deposits or withdraws on the tap.
- 📦 Склад → ✏️ N → «⬆️ 📦» / «⬇️ 🎒» («⬆️ На склад» / «⬇️ У сумку» until 2026-11-05): with one unit on that side it moves at once, the
  prompt is gone and the banner says «×1».
- 💼 Крамар → 💰 Купити asks «Скільки … купити?» as before.

**Added 2026-10-11 — an apostrophe in a name (`37a0ebc`, live since 2026-10-13 18:54):** a NEW
account, since only registration writes a name.
- Step 2: «Дар'я» — typed with whatever apostrophe the keyboard gives — is accepted, and the class
  prompt greets «Дар'я».
- Step 6: «Солов'їний гай» is accepted; «✅ Ласкаво просимо…» and the estate screen read «Солов'їний
  гай».
- Still refused, with the old «❌ Лише літери, цифри та одиничні пробіли…»: «'Дарья», «Дар''я»,
  «Дар' я», «Дар'я!».
- 🏰 Гільдії → invite «Дар’я» typed with ’ (iOS): the invite finds the account.

**Added 2026-10-11 — the Chancellery: the class change (`1c39595`, live since 2026-10-11 13:21):**
an account at the capital with 100+ zlatnyks credited in DBeaver.
- 👑 Палац: «🟡 Канцелярія» under the decree card, always. «✅ Доповісти Королю» joins it above once a
  decree is done.
- 🟡 Канцелярія → the balance, «Як отримати златники — ⚙️ Налаштування → 💛 Допомога грі»,
  «📜 Грамота про зміну класу · 🟡 100», and «⬅️ До тронної зали» back to the decree card.
- 📜 Грамота про зміну класу → the title repeats it, «Зараз: 🏹 Лучник», «✅ 🟡 Златники  (N/100)» (❌ when short), and the two other classes.
- A class → the preview under «📜 🏹 Лучник → ⚔️ Лицар»: six stats now → after, the weapon reforged at its tier and wear, the
  learned techniques renamed, «Писар перепише вас за 🟡 100. Повернутися до … можна лише ще одним записом.»
- «✅ Скріпити печаткою» → «✅ Тепер ви — ⚔️ Лицар. 🟡 −100, залишилось N.». Then:
  - the profile shows the new class, weapon and stats;
  - a weapon decree reads the reforged weapon;
  - one row lands in `zlatnyk_purchases`.
- Under 100: the modal «Не вистачає златників: N/100», and nothing moves.
- Mid-duel: «Змінити клас не можна посеред двобою на Ристалищі.»

**Added 2026-10-11 — a level-up keeps the armour's HP (`021e9ac`, live since 2026-10-11 13:21):** a geared player at
full HP levels up and stays full at the new maximum. It used to drop by the armour's whole HP share.

**Added 2026-10-11 — the zlatnyks and the profile's silver (`1f4b442`, live since 2026-10-11 13:21):**
- In DBeaver set a test account's `users.zlatnyks` to 100. Within a minute «🟡 Вам нараховано 100
  златників. Тепер у вас 100.» arrives, and the profile shows «🟡 100 златників» under silver; at 0
  there is no line.
- Lowering it sends nothing; a typed minus is refused by the CHECK.
- Silver declines: «🪙 202 срібники», «🪙 21 срібник».

**Added 2026-10-10 — the armour repair halved (`7995d2a`, live since 2026-10-11 13:21):**
an account with worn Forester armour.
- 🛠 Майстер → ⚒️ Полагодити → a piece: the confirm quotes half of today's price — the jerkin
  from 0/50 «за 🪙 75» (it was 150), the hood 25, the boots 40, the breeches 63. The weapon is
  unchanged: 1 🪙 a point.
- The banner and the max: «✅ 🦺 Жилет лісника — полагоджено за 🪙 75 (49/49)» — the shave stays.

**Added 2026-10-10 — the fortune teller's dispel and second card (`7860aaa`, live since 2026-10-11 13:21):**
an account at the capital with 60+ silver and a free card ready (a fresh account, or after the next 12:00).
- 🔮 Ворожка → «🔮 Тягнути карту». Under a DURATION card the screen ends «Ви можете відчарувати
  карту за 30 срібників.» + «🪙 Ваші срібники: N» with «🕯 Відчарувати» above «🔙 До столиці».
  Under a one-shot (Закохані, Колесо, Вежа, Суд, Світ) there is neither.
- «🕯 Відчарувати» turns the caption into «Відчарувати «<карта>» за 30 срібників? Дія скінчиться
  одразу, а безкоштовна карта буде, як і була, через …» with «✅ Відчарувати · 🔙 Назад»; «Назад»
  brings the screen back unchanged.
- «✅ Відчарувати»: the banner «✅ «<карта>» відчаровано · −🪙 30», the screen «Карти втомились.
  Нова карта через: …» — the SAME time as before — then «Ви можете витягнути другу карту за 20
  срібників. Її вже не можна буде відчарувати.» and «🔮 Друга карта». The profile no longer shows
  the card.
- «🔮 Друга карта» reveals a card like the first; back on the screen there is no «Відчарувати» and
  no second offer. The old «🔮 Друга карта» and «✅ Відчарувати» left in chat redraw the screen and
  charge nothing.
- With under 30 / 20 silver: «❌ Не вистачає срібників: N/30» (or /20), nothing changes.

**Added 2026-10-10 — the recipe notebook (`d77d600`, live since 2026-10-11 13:21):**
an account at estate level 4+, so every card is in reach; a second at level 5 for the lesson.
- Eight cards carry «📌 У нотатник» on a row of its own: the Master's «🔨 Урок перековки» (under
  «Перекувати · До майстра») and an armour piece's «✨ Покращення броні» (under «Так · Ні»); the
  workshop's «⚔️ Перековка зброї», «🎒 Покращення сумки» and «🔳 Залізний злиток»; a kitchen dish;
  «🏠 Розбудова маєтку»; the Training Ground's card (under «Збудувати/Покращити · Назад»). The
  action button stays even when something is missing.
- A tap shows the toast «📌 Записано в нотатник (1/3)» and the button turns into «📌 Прибрати з
  нотатника»; a second tap «📌 Прибрано з нотатника». A fourth pin: the modal «У нотатнику вже 3
  рецепти — приберіть один: 📓 Нотатник → 📌 Рецепти», and the card stays as it was.
- 👤 Профіль → 📓 Нотатник: «📌 Рецепти (N)» above «🏆 Рейтинги», at 0 too. It opens over the same
  bubble: each note, «❌ <назва>» two to a row, «🔙 До нотатника»; with none, the hint.
- The numbers are the card's: the Master's notes count the bag only, the estate's bag + warehouse.
- Done goes silently: reforge, raise, sew or cook once and the note is gone the next time the
  journal opens. An armour note survives a trip to the warehouse and back.

**Added 2026-10-09 — a weapon's own icon, and «рівень» for «тир» (`33551dd`, live since 2026-10-09 01:30):**
- 👤 Профіль: «🗡 Основна рука: Іржавий меч» for the knight, «🏹 … Простий лук» for the archer,
  «🪄 … Дерев'яний посох» for the mage; the same in «🛡 Спорядження» with the wear.
- The sword shows 🗡 in the bag, the warehouse and its card (it was ⚔️). The class icons are
  unchanged: «⚔️ Лицар», «🏹 Лучник», «🔮 Маг».
- A weapon decree: «❌ 🏹 Рівень зброї  (1/2)» with the player's own weapon icon.
- No «тир» anywhere in Ukrainian: the bag and estate upgrades read «Зараз: рівень 2 — …», «Маєток
  піднято до 3-го рівня — …»; a locked room «…на 4-му рівні маєтку»; the decrees «🏡 Рівень
  маєтку», «🎒 Рівень сумки», «…до другого рівня».

**Added 2026-10-09 — the player's HP line in a fight is named (`33551dd`, live since 2026-10-09 01:30):** any
account, one fight in each class if possible.
- A fight's screen: «🐍 Гадюка — ❤️ 52/55» and under it «⚔️ Ви — ❤️ 8/95  🍖 25/110» (🏹 for the
  archer, 🔮 for the mage), on the intro and after every round.
- At 0 Vigor the line ends «· 😵 Голодні». The training dummy and the registration dog read the
  same.

**Added 2026-10-09 — the fortune teller once a game day (`248dc43`, live since 2026-10-09 01:30):** an
account in the capital with 10 🪙.
- Draw a card in the evening (say 22:00): «Нова карта через: …» counts to 12:00, not to 22:00
  tomorrow.
- Draw at about 11:00: the wait is 6 hours; at 17:00 the button is back. Draw again: the next wait
  runs to the following 12:00.
- After an evening card, at 12:00 ONE message: «🔮 Карти знову готові — ворожка чекає вас у
  столиці.» on top, «📜 Новий день — …» under it. A player whose card is not ready gets the «📜»
  alone, as before.
- A card drawn before the restart under the old 24 h: after the restart it waits by the new rule
  (an evening card is free at 12:00).

**Added 2026-10-08 — the starving players' four (`36e33af`, live since 2026-10-09 01:30):** an account at
the estate, damaged, with Vigor to spend down.
- Walk out with exactly 2 Vigor and step: 🍖 2 → 0 and NO «🥀 Голод…» line; the next step has it.
- At 0 Vigor tap «🌲 Дослідити»: under «На узліссі ви обираєте свій шлях:» the line «😵 Ви голодні:
  кожен крок забирає 5% ОЗ, а АТК і ЗАХ нижчі на 25%.» and no line about food (the food lines
  were removed on 2026-10-09). With Vigor above 0 the picker reads as before. «🏕 Експедиція» → «🔙 Назад» redraws the same lines.
- At 0 Vigor set out for the capital: the trip starts (no «Сил на дорогу не лишилось»); in town at
  0 Vigor, «🏡 До маєтку» starts the trip home.
- Rest at the estate while tapping around (plots, warehouse, bag): within a minute of the fill
  «❤️ Ви повністю відпочили — …» arrives once. Fill up, then walk straight into the forest: no
  notice. Eat a dish to full HP: no notice.

**Added 2026-10-08 — one road card per trip (`2ed296e`, live since 2026-10-09 01:30):** any account.
- Set out for the capital: the road picture with «🐎 Ви підганяєте коня до столиці…».
- Tap `↩️ Розвернутись` twice: each time a NEW card appears under the tap and the previous one is
  gone — one road picture in the chat at any moment.
- Tap «Маєток»/«Столиця» mid-road: the same, with the countdown.
- Open the bag mid-road, then `↩️ Розвернутись` from there: the new card lands at the bottom.
- Arrive: the capital square picture (or the estate's text line), and the trip's last road card
  still above it. Set out again: that old card must NOT disappear.
- ~~At 0 Vigor try to set out: «…Спершу поїжте.»~~ — the refusal is gone with the starving
  players' change above: 0 Vigor sets out like any other.

**Added 2026-10-07 — guilds from level 30 (`f200fa5`, live since 18:34):** an account below
level 30 taps «Заснувати гільдію» → «❌ Щоб заснувати гільдію, потрібен рівень 30.»; joining by
invite still works at any level.

**Added 2026-10-06 — the owner's screen art, and the King's first line (deployed 2026-10-06 21:39):** any
account in the capital, and a fresh registration for the last two items. The NEW files (the
Master, the palace, both streets) show as soon as they are on the Pi — `sendCachedPhoto` never
caches a missing asset. The REPLACED ones (the square, the charter, the six rabid-dog scenes)
and the King's line need the restart.
- **the square, 👑 Замкова, 🏘 Поділ** each open on the capital map.
- **👑 Палац** opens on the throne room. With a decree done, «✅ Доповісти Королю», the Vigor
  question and the next decree all redraw under the same photo (≈500 of 1,024 at the longest).
- **🛠 Майстер** opens on the art: the blacksmith at his bench, the castle in the window.
- **every sub-screen redraws under the same photo**: «🛡 Купити броню» and an item's card,
  «⚒️ Полагодити» and its confirm, «✨ Покращити» and its card, «🔨 Урок: перекувати зброю»,
  «📜 Замовлення» (the board), and «🔙 До майстра» back to the menu. None may fall back to a new
  text message or freeze; the longest, the lesson card, is ≈450 of the caption's 1,024.
- **an old, text-only Master message** left in chat from before still answers its buttons.
- **a new registration, both genders**: the King's oath sits under the new charter art and begins
  «Король жестом підкликає вас до себе і протягує вам згорток:»; the rabid-dog step shows the
  scene for the chosen class and gender.

**Added 2026-10-06 — the pre-deploy audit's four fixes (`f2ae7ea`, deployed 2026-10-06 21:39):** an account at full Vigor
with a decree or a job that pays Vigor ready; two accounts for the arena.
- **the palace, the double tap**: «✅ Доповісти Королю» on a Vigor decree asks the question; tap
  «✅ Доповісти все одно» twice, fast. The first reports, and its banner stays. The second
  only redraws the palace: the next decree, if it is complete, shows its own button and asks
  its own question; nothing else is handed in.
- **the palace, a question left in chat**: get the question, then walk to another location of
  the capital and back, report the decree the ordinary way, and tap the OLD question's button.
  The palace redraws and nothing is paid.
- **an NPC job, the same two**: «✅ Здати все одно» (a counter job's «💰 Забрати все одно») tapped
  twice pays once and leaves the payout's banner; an old question tapped after the next job is taken redraws the board.
- **a decree that pays XP with a card drawn** (the Hanged Man, the Hierophant or the Hermit): the
  banner's «📖 N Досвіду» is the boosted number (150 → 173 under the Hanged Man). A decree whose XP
  crosses a level (e.g. «Пуща», 19,660) sends the level-up banner after the payout's.
- **the arena, a picker left behind**: open «Виклик», pick an opponent, leave for the capital,
  then tap «🪙 N» on the old picker. «❌ Виклик уже недійсний.», the picker's buttons vanish,
  and no invite reaches the opponent. The same from the estate or a walk.
- **the arena, «❌ Скасувати»** on a picker: its buttons go, the text stays.
- **a player without the technique**, standing in the arena with an old picker: the tap sends
  them to the capital with «🏟 Ристалище пускає лише тих…».

**Added 2026-10-06 — the Master's enchant is the armour's ladder (`bad142b`, deployed 2026-10-06 21:39):**
an account with Forester pieces, silver and hides in the bag.
- **🛠 Майстер**: the button reads «✨ Покращити» and the list is titled «✨ Покращення броні», as
  before, with a new hint — «Майстер покращує броню щабель за щаблем: кожен рівень помітно додає
  речі сили й коштує дорожче за попередній. Найвищий — +5.» — and one button a piece,
  «🦺 Жилет лісника · +1→+2».
- **the word «заточка» is on no screen**: look for it on the Master's screens, the bag card
  («✨ Покращення: +2») and the banner.
- **the card** (the jerkin at +1): «🦺 Жилет лісника +1 → +2», then «+6 → +9  (↑+3) 🛡 Захист»,
  «+10 → +14  (↑+4) ❤️ Здоров'я», «+2 → +2 💥 Крит», «+2 → +2 💨 Ухилення», then
  «✅ 🪙 Срібло  (540/200)» and «✅ 8× 🟫 Шкура  (12/8)». No level line: nothing but the price
  gates a level, at any player level.
- **the prices**, a piece: +1 50 🪙 + 4 hides · +2 200 + 8 · +3 450 + 15 · +4 800 + 26 ·
  +5 1,250 + 42.
- **[✅ Так]**: the banner «✅ 🦺 Жилет лісника — покращено до +2: +3 🛡 Захист · +4 ❤️ Здоров'я»,
  and the profile's DEF and HP rise by exactly that when the piece is worn. It never fails.
- **short of silver or hides**: the modal, and the card stays (the 2026-10-05 block below).
- **a piece enchanted before the restart**: its «+N» is unchanged and its stats are the
  ladder's, at once. A hood at +3 reads 🛡9 ❤️12 where it read 🛡3 ❤️4, on any wearer.
- **+5**: the piece leaves the list; with every piece there, «Більше нема що покращувати.» A
  stale card on a +5 piece answers «Ця річ уже на межі покращення.»
- **🔨 Розібрати** on an enchanted piece: «Зачарування +N буде втрачено.», as before.

**Added 2026-10-05 — durability is the item's own, the Forester set at 50 (`bf15669`, deployed
2026-10-06 21:39):** any account, ideally one that had Forester pieces before the restart.
- **existing pieces**: every Forester piece in the bag, on the body («🛡 Спорядження») and in the
  warehouse reads +20 in both numbers — 6/12 → 26/32, an untouched 30/30 → 50/50.
- **a piece that was at 0** (анія's worn set): 20/45…47, no ⚠️, and the profile counts its
  DEF / HP again from the first screen after the restart, before any fight.
- **the weapon, after the restart**: a t2+ weapon's ATK on the profile is the new rung's at once
  (Дарина's sword +27, not +60), before any fight — the boot pass, not the first fight's wear.
- **🛡 Купити броню**: «🪖 Каптур лісника · 🪙 100», boots 160, breeches 250, jerkin 300; a hood
  bought lands 50/50 in the bag.
- **⚒️ Ремонт**: «Бажаєте відремонтувати 🦺 Жилет лісника (21/46) за 🪙 75?» — the price 25 points
  cost before; after it, 45/45.
- **🔨 Розібрати**: a fresh 50/50 jerkin gives 7 hides + 2 iron, one at max 45 gives 6 + 1.
- **a new character**: the starter weapon reads 30/30, not 50/50; the Master's lesson takes it to
  40/40.

**Added 2026-10-05 — the Master's enchant draws from the bag alone (`4fe5b7a`, deployed 2026-10-06 21:39):**
an account with armour to enchant, hides in the estate's storage and few or none in the bag.
- **the card** («✨ Покращення броні» → a piece): «🦺 Жилет лісника +2 → +3», the stat lines of
  the block above, then «✅ 🪙 Срібло (540/450)» (220 until 2026-10-06) and «❌ 15× 🟫 Шкура
  (0/15)», counted in the BAG — hides in the estate's storage do not count.
- **[✅ Так] short of hides**: a modal «🚧 Не вистачає матеріалів: ❌ 15× 🟫 Шкура (0/15)», the
  card stays; short of silver, the trader's «Не вистачає срібників» modal.
- **with enough in the bag**: the banner «… — покращено до +3: …», the list again; the warehouse
  count is untouched.

**Added 2026-10-04 — «💛 Допомога грі» in Settings (`b0c9d80`, deployed 2026-10-06 21:39):** any account.
- **⚙️ Settings**: the keyboard reads [🌐 Мова] [💛 Допомога грі] / [🔙 Назад].
- **the tap**: «Якщо маєте бажання фінансово допомогти у розвитку гри, ви можете звернутись до
  @irina_chemeris1998.», the handle a tappable link; the settings keyboard stays.
- **🔙 Назад** under it goes to the main menu, as from Settings — there is no separate help
  screen to come back from.
- **English**: [💛 Support the game] and its sentence.
- **the Settings button** reads «⚙️ Налаштування» (it was «Налаштуваня»); an old keyboard's
  misspelt button redraws the screen with the new one.

**Added 2026-10-04 — the watchman says when a task is ready (`0b53e82`, deployed 2026-10-06 21:39):** any
account with an open decree or a taken NPC job; the notice comes within a minute.
- **a decree completes** (e.g. the charter's first, on walking home from km 3 — depth is banked
  on arrival) → a message
  «📓 Одне з ваших завдань виконано — загляньте в нотатник.», once; the journal shows «✅ готово —
  доповісти в палаці».
- **a delivery fills** in the forest (the tenth hide) → the same message, mid-walk; the walk
  screen still works under it.
- **two at once** → «📓 Кілька ваших завдань виконано — загляньте в нотатник.»
- **once only**: no second message for the same task, even after selling the hides and finding
  them again; turning a task in within the minute sends nothing.
- **after the restart**: anything already ready is announced once by the first sweep.

**Added 2026-10-04 — a Vigor reward that will not fit is asked about (`47e0e8f`, deployed 2026-10-06 21:39):**
any account with a finished decree or a ready NPC job that pays Vigor, at full or nearly full
Vigor.
- **the card**: under «💰 Нагорода» a line «⚠️ Снага повна (120/120) — 🍖 60 не вміститься. Указ
  може зачекати, поки ви витратите снагу.» (or «Вміститься лише 10 з 🍖 60 (снага 110/120).»),
  also in the journal; on the NPC board the same with «Замовлення може зачекати…».
- **the tap**: [✅ Доповісти Королю] / [✅ Здати] / [💰 Забрати нагороду] first redraws into the
  question with [✅ Доповісти / Здати все одно] or [💰 Забрати все одно] and [🔙 Повернуся пізніше],
  which brings the card back.
- **reporting anyway**: the banner «✅ Указ виконано: Свій дім» then «🍖 Снага повна (120/120) — 60
  не вмістилось.» — no bare «💰» line; a partial fit shows «💰 🍖 10 Снаги» above it.
- **with room**: no warning, no question, the tap pays at once as before.

**Added 2026-10-04 — a tarot card phrased once, 💰 for every reward (`e861c73`, deployed 2026-10-06 21:39):** any
account with 10 🪙, at the fortune teller; the journal and the palace for the 💰.
- **the entry**: the intro says «на найближчі години», and the price line «Розклад коштує 10
  срібників · карта діє 6год».
- **a duration card** (e.g. the Hermit): name, the meaning in italics, «📖 Досвід: +35% · 💰
  Здобич: −15%», «Дія до завершення: 6год» — one time line, no «Активна 6год».
- **a one-shot**: the Wheel shows «50/50: +🪙 30 або −🪙 15», «Миттєво: +🪙 30» (or −🪙 15) and
  «🪙 Ваші срібники: N»; Judgement «Миттєво: −🪙 20 · 📖 +75 досвіду»; the Lovers «Миттєво: ❤️
  повне здоров'я · 🍖 повна снага» — each said once.
- **after the draw**: the fortune screen and the profile print the same line; a one-shot reads
  «Карта дня: Колесо Фортуни · +🪙 30» — no «отримано», sign before the coin; the Tower reads
  «· −🪙 25».
- **💰**: the King's «💰 Нагорода: …» in the journal and at the palace, the report banner's second
  line, the NPC board's «[💰 Забрати нагороду]» on a finished counter job.
- **the card name**: «Ієрофант».
- **the Hanged Man**: «💨 Ухилення: −10 · 📖 Досвід: +15% · 🍖 Витрата снаги: −50%»; a kill worth
  100 XP pays 115 while it is active.
- **the Chariot**: «🍖 Витрата снаги: −50%»; under it a forest step costs 1 🍖 instead of 2, an
  attack 1, a special attack 2 (mage 3), a stance 2 (mage 3). Under the Devil a step costs 3 and
  a special attack 6 (mage 8).

**Added 2026-10-04 — the weapon by player level and the Master's lesson (`9ab349c`, deployed 2026-10-06 21:39):** a
tester above level 5 at estate T3+, and a fresh account taken to level 5.
- **after the restart**: the tester's class weapon is at the tier their level allows (L10 → t3,
  ATK 16 on the sword), with silver refunded for the rungs removed, and the King's journal shows
  the same decree they were on (or the one before it).
- **the Master at level 5, weapon t1**: a fifth button «🔨 Урок: перекувати зброю» appears; below
  level 5, or once the weapon is t2, it is absent.
- **the card**: the class intro line; «⚔️ Іржавий меч → Очищений меч» with the three «+7 → +11
  (↑+4) ⚔️ Атака» lines; «📜 Ціна уроку» with the bag-counted material line and «🪙 Срібло
  (N/30)»; «[🔨 Перекувати] [🔙 До майстра]».
- **refusals on the card**: too few materials (the shortage modal), too little silver (the
  trader's «not enough silver» modal).
- **after the lesson**: the banner «✅ ⚔️ Очищений меч — рівень 2», then ONE message — the
  Master's class line and «🔨 Ви навчилися перековувати зброю. Далі — самі, у 🛠 Майстерні
  маєтку: наступна перековка відкриється на 10 рівні.» (the «вже чекає» line if the player came
  at level 10+); the menu redraws without the button.
- **the workshop**: «⚔️ Перекувати зброю» / «⚔️ Перековка зброї»; at t1 the screen says «Ви ще не
  вмієте перековувати зброю…» with no button; at t2 below level 10, the gate line «❌ Рівень
  гравця (7/10)» and the modal «🔒 Наступна перековка відкриється на 10 рівні. Зараз у вас 7.»
- **the King's chain**: «Гострий край» opens at level 5 and sends the player to the Master;
  «Королівська криця» sits at level 20 with its new text.
- **the staff**: t5 reads «Рунний посох», t9 «Посох архімага».

**Added 2026-10-03 — the quest board as a scroll (`95e8492`, deployed 2026-10-06 21:39):** any account, at the three
NPCs and in the journal.
- **an offer**: «📜 Замовлення ще не взяте…» and «💰 За роботу: …», no bar.
- **a taken delivery**: «❌ 8× 🔩 Шматок заліза  (3/8)» ~~with the bar «▰▰▰▱▱▱▱▱» under it~~ (removed 2026-11-15); the
  innkeeper's cook job names both dishes «3× 🍗 Смажене мʼясо / 🍲 Юшка мисливця».
- **a counter job**: «⚔️ Переможено звірів», «🔥 Виплавлено злитків», «🎲 Виграно раундів»,
  «🪙 Виторг у крамаря» with the count in brackets.
- **the journal**: one heading per NPC «🛠 Майстер — 🪶 …», the requirement line with « — можна
  здавати» when ready, no bar; the profile and every reward say 📖 for Досвід.

**Added 2026-10-03 — the arena as a cycle of three (`f0c1749`, deployed 2026-10-06 21:39):** two accounts that have
learned the special attack, plus one that has not.
- **the door**: the account without the technique taps «⚔️ Ристалище» and stays on the street
  with «🏟 Ристалище пускає лише тих, хто опанував перший прийом, — його вчать у Тренувальному
  дворі з 10 рівня.»
- **the keyboard** in a duel has the class's own technique under Attack and Defend, beside
  «🏳 Здатися»; the opening carries the cycle line «⚔️ б'є прийом · прийом пробиває 🛡 · 🛡
  відбиває ⚔️»; a first tap on the technique says «ви обрали 🪓 Розкол».
- **every pairing once**: Defend vs Attack «🛡 …: блок і відповідь — N ОЗ» over «… удар крізь
  оборону»; technique vs Defend «🪓 …: Розкол пробиває оборону — N ОЗ» over «🛡 …: оборону
  пробито»; technique vs Attack «💢 …: … зірвано»; both techniques «💢 …: … зірвано — прийоми
  зіткнулися» on both lines.
- **silent against a technique**: «⌛ …: пропуск — оборону пробито»; silent against an Attack:
  «⌛ …: пропуск, вимушена оборона» with no number, and the attack blocked.

**Added 2026-10-03 — the arena in simultaneous rounds (`cad61c3`, deployed 2026-10-06 21:39):** two accounts
in the capital, one challenging the other.
- **the opening** reaches both chats: «⚔️ Герць почався! Суперник — …, ставка 🪙 N.», the board
  «❤️ Ви 150/150 · … 150/150» and «🗡 Раунд 1: оберіть дію — 15сек.».
- **tap first**: «✅ Раунд 1: ви обрали ⚔️ Атаку — чекаємо на суперника.»; a second tap in the
  same round answers «⏳ Раунд 1: вибір уже зроблено…». The other's tap plays the round at once,
  and both chats get it, each written from its own side.
- **one side silent**: after 15 s the round plays with «⌛ …: пропуск, вимушена оборона» (the
  number went with the cycle of three, the same day);
  three silent rounds in a row end it as a technical defeat on both screens.
- **Defend** against Defend reads «🛡 …: оборона й підріз — N ОЗ», and an attack into a Defend «…
  крізь оборону».
- **the final screen** opens with the last round's two lines. A plain knockout adds
  «Суперникові лишалося ❤️ N/M» for the loser; both falling adds «⚖️ Обидва удари смертельні —
  ваш важчий» (or the opponent's).
- **«🏳 Здатися», or «🔙 Столиця» mid-duel**: «🏳 Ви здаєтеся.» / «… здається.», the stake moves, and
  the leaver's silver on the next screen is the settled figure.
- **a stray message mid-duel** redraws the board and the time left in YOUR chat only.
- **the invite bubble**, once answered, declined, expired or called off, reads «⚔️ / 🏳 / ⌛ / 🚫
  … викликає вас на герць — прийнято / відхилено / час на відповідь минув / скасовано»; the
  stake picker reads «Суперник — …. Скільки срібла ставите на герць?»; an unanswered challenge
  tells the challenger «⌛ … не відповідає на ваш виклик.» Try it with a Cyrillic nick.
- **the nick elsewhere, same change**: the bazaar's buy confirmation ends «…? Продавець — …»;
  a trade window reads «Обмін — …», «✅ Ви готові. … ще думає…» and «⏳ Чекаємо, поки
  підтвердить …», and a failed trade «… більше не має предмета / не має досить срібла / не має
  місця в сумці — обмін скасовано.»; the guild says «✅ Запрошення надіслано: ….» and «👢
  Вигнано з гільдії: ….».

**Added 2026-10-03 — creature strength follows the estate tier (`4be2758`, deployed 2026-10-06 21:39):**
- **After the deploy, check the data first.** A deploy that takes everything to HEAD shows
  schema v18 and content hash `41455b84` in `/content` (this change alone would read v15 and
  `be4350a5`). `fight_log` has an `estate_level` column, null on every older row:
  `SELECT estate_level, count(*) FROM fight_log GROUP BY 1`.
- **A T1 player** (levels 1–3) meets every creature exactly as before: 🐍 Гадюка reads ❤️ 55/55.
- **A T4 player** meets 🐗 Дикий кабан at ❤️ 131/131 (authored 101), and it hits harder. At T5
  the same boar reads 141, and the rabid bear at T7 reads 360.
- **The training dummy** reads ❤️ 200/200 at any tier, and the registration dog is unchanged.
- **A fight read back** after a restart, `/start` or a stale button keeps the maximum it was
  shown at the intro, never «❤️ 151/131».
- **A passive run** at T4 and above fights the stronger creatures; its report reads as before.
- **The estate upgrade card and the tier-up banner** say nothing about the forest, by decision.
- **The King's «Пуща»** (km 26 at level 17) stays reachable. The mage has the least margin.

**Added 2026-10-02 — tier 2 of the bestiary (committed, deployed 2026-10-06 21:39):**
- **after the deploy, the data first**: `/content` shows 16 enemies and content hash `cd9d73bf`
  for tier 2 alone, or `41455b84` when the restart takes everything to HEAD (schema v18);
  nothing in `fight_log` breaks on the old creature ids (history, not a live reference).
- **km 1–2** roll only 🐍 Гадюка; **km 3** brings 🦅 Беркут; the boar first appears at **km 6**,
  so km 1–5 drop no meat.
- **the five new names** render in every combat line, in the nominative and at the head of the
  sentence — «🦊 Скажена лисиця вистрибує з кущів», «… — Скажена зграя втрачає N ОЗ»: the fox at
  km 9–13, the stag 15–19, the tusker 27–31, the aurochs 33–37, the pack 36–40.
- **a victory pays the number's XP in full** at any level: a level-20 player killing the boar
  (№3) gets 71, not the 10% floor. The rabid bear pays 780 now, not 5,000.
- **km 41–49** roll the rabid bear alone; before tier 2 (its band was km 22–40) they rolled nothing at all.
- **the King's depth decrees** (km 3 at level 1, km 7 at level 3, km 26 at level 17): reachable,
  and what is met on the way is the new roster.
- **a passive run** reports the new names and full XP (× its own 0.7).

**Added 2026-09-28 — the workshop no longer makes armour (live since 2026-09-28 22:11):**
- **🛠 the workshop** lists [weapon upgrade] [bag upgrade] [🔨 Розібрати спорядження] and the
  ingot — no Forester piece — and its description reads «…зброя — гострішою, сумка — місткішою,
  а зношене спорядження — знову сировиною.»
- **an old armour [Craft] button** still in chat answers «Невідомий рецепт.» and crafts nothing.
- **🔨 Розібрати** still takes a Forester piece apart for hide and iron, exactly as on 09-27.
- **the Master's armour section** reads «Броню в цих краях робить лише Майстер — і бере за це
  чесну ціну.», prices 60 / 95 / 150 / 180 🪙.
- **the T4 estate banner** no longer lists «🧵 Кравецька».

**Added 2026-09-27 — the technique rework (live since 2026-09-28 22:11):**
- **after the deploy, the tables first**: `fight_log` exists and fills as fights end
  (`SELECT outcome, enemy_id, rounds, max_blow, max_blow_source FROM fight_log ORDER BY
  created_at DESC LIMIT 10`), and `exploration_state.combat_tally` exists.
- **tap a stance** (🩸 / 🦅 / ✨): ONE message — the stance's line (no numbers in brackets any
  more), then «Ви влучаєте — X втрачає N ОЗ» and the beast's answer; the status card reads
  «🩸 Кровна жага — 2» after it; Vigor drops by the activation alone (4 / 4 / 5).
- **🌑 Тінь лісу** (archer): «Ніж зачіпає на відході — X втрачає N ОЗ», the beast does not hit
  that round, next round dodge ×2. **🪞 Дзеркальний щит** (mage): always reflects — «Бар'єр
  витримує» can no longer appear. **🏰 Залізна стіна**: «Контрудар — X втрачає N ОЗ».
- **🎯 Влучний постріл** hits about half again a plain hit now, not double: Nerif (26) against a
  Дикий ведмідь should no longer kill it in one shot.
- **one row per fight**: win, death and a successful escape each leave a `fight_log` row; a
  training bout and the registration dog leave none. On a win `damage_dealt` equals the beast's
  HP (the sums count HP removed); `max_blow` is the raw roll.
- **a burn round** (🔥 «X горить — втрачає N ОЗ»): the status card under it shows the beast's
  HP AFTER the tick — it used to show the HP from before it.

**Added 2026-09-27 — the Training Ground as a house room (live since 2026-09-28 22:11):**
- **after the deploy, the table first**: `SELECT count(*) FROM plots WHERE plot_type =
  'training_ground'` is 0, and `users.training_ground_level` exists at 0 for everyone.
- **🏠 Дім at T4+** lists 🥋 Тренувальний майданчик; below T4 it does not. Unbuilt, it opens
  the build card (🪙 150 · 🪵 30 · 🪨 20 · 🟫 5, player level 10) with [🔨 Збудувати].
- **a player who already knows techniques** (Nerif, Дарина, анія know all three): the card
  says the ground goes straight to level 3, and after paying the build it IS level 3.
- **a new player**: build → «Вивчено …» for the special attack; the screen shows 🔒 for the
  next two with their levels; [⬆️ Покращити до рівня 2] opens a card, a short player level is
  a modal, not a spent payment. [🥋 Тренувальний бій] runs the dummy and comes back here.
- **the freed plot slot** is empty and claimable; the plot picker offers four types.
- **«Наука бою»** (now decree 25) asks «🤺 Збудувати тренувальний майданчик», and it comes after
  «Зрілість» (level 10) and «Третя сходинка» (estate T4) since the reorder the same day — the
  ground needs both. «Перший прийом» follows it and closes with the same purchase, on purpose.
- **after the deploy, the table**: `SELECT count(*) FROM king_progress WHERE decree_index
  BETWEEN 23 AND 25` is 0 (`RewalkReorderedDecrees` sends anyone standing there back to 22).

**Added 2026-09-27 — combat lines and the death screen (live since 2026-09-28 22:11):**
- **an archer's 🎯 Влучний постріл** (it always crits): «Стріла впивається в живу плоть!
  Критичний постріл — X втрачає N ОЗ». Then a warrior's 🪓 and a mage's 🔥, a burn tick «X
  горить — втрачає N ОЗ» and a plain hit «Ви влучаєте — X втрачає N ОЗ».
- **die in a fight**: the death screen shows the last round (your action and the blow that
  killed), «Ворогу лишалося ❤️ N/M», any piece that broke, and «Ліс забрав усе, що ви
  несли:» with one line per item. With an empty bag: «Сумка була порожня, тож ліс нічого не
  забрав.»
- **die in the forest without a fight** (hunger, a trap): the same list of what was taken.

**Added 2026-09-27 — the workshop takes armour apart (live since 2026-09-28 22:11):**
- **🎒 the gear list with two copies of one piece** (buy a spare hood from the Master): each
  row prints its own wear, and [Одягнути] on the worse one puts on THAT one. An old inventory
  message in chat with two copies must redraw the list rather than pick one.
- **🛠 → 🔨 Розібрати спорядження** at estate T3+: worn pieces first, 🎒/📦 says where each
  lies. The card must match `SalvageMath` — a fresh Жилет лісника 7 шкур + 2 заліза, one at
  15/15 3 + 1, one at 1/1 «нічого» — and name a lost enchant. After [✅ Розібрати] the piece is
  gone and the banner says where the materials landed; with the bag full they go to the
  warehouse.
- **the warehouse's gear rows**: each copy with its wear; ⬆️/⬇️ moves exactly that copy.

**Added 2026-09-27 — the stray-number hint (live since 2026-09-28 22:11):**
- **a trader card:** Крамар → Купити → any item, then type `5` without tapping
  [🪙 Купити]. A `🔢` banner must answer and the card must stay the last screen — no street
  backdrop. Then tap [🪙 Купити] and type `5`: the purchase goes through as before.
- **the warehouse «Куди?»:** [✏️ N] on any row, type `5` before choosing. «Куди?» must
  gain a `❌` line under it with both buttons still live, and no estate photo arrives. Then
  pick a direction and type the number: the transfer goes through as before.
- **words still redraw:** type `привіт` on the same two screens. That still sends the
  street / the «Куди?» hint respectively — the street redraw is the stale-keyboard repair
  and is meant to survive.

**Added 2026-09-22 — the King's decree chain, which no human has seen at all:**
- **a NEW character, start to finish.** The royal charter must arrive as its own message
  right after the welcome, carrying decree 1 — and the main keyboard must survive it (the
  charter is sent with no markup on purpose). Read it: it should read as the scroll the King
  handed over in step 4, not as a stranger's errand.
- **📓 Нотатник from the first minute.** 👑 Указ Короля stands above the NPC jobs, with the
  condition line and the reward. It is READ-ONLY by that screen's own standing rule; when the
  decree is done the line says «готово — доповісти в палаці» and there is no button.
- **👑 Палац on Замкова.** On its art once the 2026-10-06 files reach the Pi. The
  `✅ Доповісти Королю` button must appear ONLY when every condition is met.
- **an EXISTING character's first visit.** The chain starts at decree 1 for everyone, so the
  early ones are already satisfied and turn in back to back. Check that the banner quotes
  what LANDED, not what was authored — Vigor clamps to the pool, and tapping five in a row on
  a full bar is meant to waste it.
- **a decree that asks for materials** (`Ліс годує`, `Камінь і залізо`, `Повна комора`) —
  they read the WAREHOUSE, deliberately unlike every upgrade service, which read the combined
  pool. The first sits at level 3 and its job is to teach that the warehouse exists.
- **a food reward into a full bag.** It must refuse, leave the decree open and take nothing.
- **the seven event hooks**, one each: a kill, a sale to the trader, an NPC job turned in, a
  dish cooked, anything crafted, a passive expedition sent, a plot harvested. Each should tick
  only while the decree asking for it is the open one.

**Added 2026-09-20 — the capital is two streets now; this walk is the whole hub:**
- **arrive in the capital.** The screen must offer `[👑 Замкова][🏘 Поділ]` / `[🎒 Сумка]
  [👤 Профіль]` / `[🏡 До маєтку]` and nothing else — three rows — and the welcome text must
  name both roads and what stands on each. This is also the only place a player is told what
  is up there, so read it as a first-timer would.
- **walk both streets.** Поділ: `[💼 Крамар][🛠 Майстер]` / `[🍺 Шинок][🔮 Ворожка]` /
  `[🎒 Сумка][👤 Профіль]` / `[🏛 На площу]`. Замкова: `[🛒 Базар][⚔️ Ристалище]` /
  `[🏰 Гільдії][🏛 На площу]` / `[🎒 Сумка][👤 Профіль]`. Each street has its own prose; there
  is no art yet, so both arrive as text — that is the fallback working, not a defect.
- **open every place from its street** and confirm the keyboard does not change under you:
  the trader, the Master, the tavern and the fortune teller all keep Поділ's keyboard, and
  the bazaar keeps Замкова's. Hopping Крамар → Майстер → Шинок must still be one tap each.
- **the Arena and the Guildhall come back to the SQUARE**, not to Замкова — that is the
  decision, not a bug. Same for 🎒 Сумка → back, and for `/start` → Capital.
- **type something random on a street.** It must redraw THAT street, not the square.
- **`/menu` on a street** must hand back that street's keyboard.
- **leave from a street**: 🏡 До маєтку is deliberately NOT on a street keyboard, so it is
  `[🏛 На площу]` then `[🏡 До маєтку]` — two taps. If that reads wrong in play, it is one row.
- **come back from the estate**: the square again, never the street you left from.
- **EN locale** — walk the same path in English: `👑 Castle Street` / `🏘 Lower Town` /
  `🏛 Back to the square`, and the rewritten welcome.
- **after the deploy**: the column is nullable, so every existing player starts on the square,
  which is exactly the screen they had. Nothing to verify in the table beyond the column
  existing.

**Added 2026-09-19 — live since the 2026-09-22 00:22 restart (`328bf88`). A taken job no longer burns at noon (owner's design):**
- **take a job and leave it past 12:00.** The board must then show THAT job — no date header,
  by request — with «🔒 Нове замовлення відкриється, щойно здасте це.» and no Take button.
  Turn it in: the usual banner, then the board flips to today's offer in place.
- **tap ✅ Здати on yesterday's board message** after noon. It must hand yesterday's job in —
  before this it answered «Замовлення ще не взяте».
- **❌ Відмовитися** must appear only on a job from an earlier day, never on one taken today.
  It asks first; «❌ Так, відмовитися» drops it with no reward and opens today's offer, and
  «🔙 Назад» returns to the board with the job untouched.
- **the journal** (Profile → 📓 Нотатник) shows a carried job like any other, plus the 🔒 line.
- **the 12:00 notice** gains «Там, де лишилося незавершене замовлення, нове відкриється після
  його здачі.» — only for a player holding one.
- **after the deploy** `CloseBurnedQuestJobs` keeps only the newest open job per player and NPC
  from today or yesterday (a dry run on 09-19 data: 9 of 33 kept). Check the TABLE, not the
  log line: `SELECT day_stamp, count(*) FROM quest_progress WHERE accepted AND NOT claimed GROUP BY 1`.

**Added 2026-09-18 — LIVE since 09-19 14:21, never walked. The whole kitchen changed; this is the biggest walk in the list:**
- **do a job for the innkeeper.** Take his 📜 Замовлення, finish it, and watch two messages
  arrive: the usual «✅ Замовлення виконано …» banner, then the innkeeper's own bubble — his
  words, then «📖 Рецепт вивчено: <страва>. Тепер ви можете готувати цю страву на 🍳 Кухні в
  маєтку.» Then open 🍳 Кухня and check the dish is really cookable. **Each dish has its own
  line** (`<recipeId>.taught`, six of them), all six written by the owner on 2026-09-19. They
  say «ти» ON PURPOSE and open with your nickname, and three (печеня, мʼясо в глині, бенкет)
  are split `.m`/`.f` — «наміснику / наміснице», «здатен / здатна», «заслужив / заслужила» —
  so read those on a male AND a female account, and read all six as you climb the ladder.
- **read his board BEFORE taking the job.** The reward line must NOT mention the recipe —
  silver and Vigor only, and the journal (Profile → 📓 Нотатник) the same, since both render
  one function. The recipe is the innkeeper's surprise at the payout (changed 2026-09-19; it
  used to be quoted as `📖 Рецепт: <страва>`).
- **do a second job the same day** — there is none, one per NPC per day. So come back tomorrow:
  the next rung must be the next tier up, one per job, never two at once.
- **check the Trader's and the Master's boards are untouched** — no recipe line, and no extra
  database read on their behalf.
- **the ladder is T2 деруни · T3 пиріг · T4 печеня · T5 юшка · T6 мʼясо в глині · T7 бенкет.**
  An estate below T2 must be offered nothing at all.
- **eat everything.** Every dish's Vigor changed: печена картопля 10, омлет 10, смажене мʼясо 14,
  деруни 16, пиріг 32, печеня 38, юшка 42, мʼясо в глині 50, бенкет 72 — and every taught dish
  now heals a quarter of that. A raw качине яйце is **3** now, not 7. *(From the next restart мʼясо в
  глині is 54 and heals 14 — 2 🥩 + 1 🥔 + 🧱 + 🪵, clay at 24 since 2026-10-23.)*
- **open the kitchen on a fresh account.** THREE recipes must be there from day one, not two —
  the omelette joined the starters and is one egg plus a board.
- **visit the shinkar's menu.** Nine dishes, 25 · 25 · 35 · 40 · 80 · 95 · 105 · 125 · 180 (the 125 reads
  135 from the next restart — 2026-10-23).
- **look for a recipe scroll in your bag.** There must not be one — all five items were deleted.
  Anyone holding one before the deploy would see an unresolvable row, which is why
  `LiveReferenceCheck` is what refuses a reload that would do that.
- **мʼясо в глині needs 🧱 дику глину**, which no plot produces — it is foraged at km 11+. That
  is deliberate: the T6 dish cannot be cooked without walking deep. *(Superseded at the next
  restart: since 2026-10-23 clay is foraged at every km as the rarest find — `spec-bestiary.md` §13.)*

**Added 2026-09-17 part 4 — LIVE since 09-19 14:21, never walked. Reported from play:**
- **equip and unequip an upgraded weapon.** The banner must now name the row, not the
  ladder's first rung: «✅ Очищений меч — одягнено», «✅ Знято: Очищений меч». The button
  above it always said «Очищений меч»; the banner said «Іржавий меч».
- **fight until a piece breaks.** The «⚠️ … зламався» line — in the fight screen and in the
  passive expedition's push — must name the weapon at its current tier too. Armour is
  unaffected (it has no ladder), so the piece to watch is the weapon.

**Added 2026-09-17 part 3 — LIVE since 09-19 14:21, never walked. From the owner:**
- **claim an empty slot and tap a type.** It must NOT build any more: it must open that
  type's card — icon, «Ділянка N · <тип>», the lore, the rate and ceiling of every stream
  it has, and «⚠️ Ділянку не можна перебудувати» — with [✅ Будувати] and [🔙 Назад].
- **tap 🔙 Назад.** It must return to the PICKER (the five types), not to the plot list.
- **tap ✅ Будувати.** Same result as before: the plot list plus the «✅ …» banner.
- **the Training Ground's card** (estate T3+) has no production lines at all — lore and
  warning only. That is right: it produces nothing.
- **an OLD picker message from before the restart** must now lead to the question too, not
  build — the question inherited the old callback precisely for that.

**Added 2026-09-17 part 2 — LIVE since 09-19 14:21, never walked. Ten screens, one sentence:**
- **open any recipe in the kitchen or the workshop.** Every ingredient must now read
  «✅ 1× 🪵 Соснова дошка  (12/1)» — the «1×» is what the recipe asks for, the bracket is
  what you hold against it, and «маєте N» is gone. The ✅/❌ is what you scan; the numbers
  only matter where it is ❌.
- **open the estate, weapon and bag upgrade screens.** The material lines must match the
  recipe exactly, and the gate lines above them must now read «✅ Рівень гравця  (4/3)»,
  «❌ 🪙 Срібло  (120/250)», «✅ Рівень маєтку  (3/3)». ⛔ must not appear anywhere.
- **the bag screen used to say «Тир маєтку» where the weapon screen said «Рівень маєтку»**
  for the very same gate. Both now read «Рівень маєтку» from one key.
- **tap Cook / Upgrade without the materials.** The modal rows must be the same line as the
  screen behind them — «❌ 🔩 Шматок заліза  (1/3)» — and no longer «• … треба ще 2 (1/3)».
  All four modals (kitchen, weapon, estate, bag) share one function now, so if one of them
  differs, that is a real bug.
- **the two modals that used to show NOTHING at all.** Tap Готувати on 🍲 Бенкет Намісника
  with an empty bag, and Покращити on any estate step from T4 up. Both were over
  Telegram's 200-character alert ceiling and were silently refused; the feast must now show
  all six rows, and the biggest estate step five rows and «… +1».
- **check the English side too** — the three new labels are «Player level», «Silver»,
  «Estate level», and the fraction itself needs no translation at all.

**Added 2026-09-17 — LIVE since 09-19 14:21, never walked. This one came from the owner's own account:**
- **die with the class weapon in the bag.** Take the weapon off, walk out, and die on
  purpose; a passive run that dies counts too. Everything else in the bag must be gone and
  the weapon must still be there, unequipped — re-equip it and watch the profile's ⚔️ move.
  Before this, one tap on «❌ Зняти» plus one death destroyed it permanently, and nothing in
  the game grants a second one.
- **die with spare gear in the bag.** A crafted hood, a potion, loot — all of it must still
  be wiped. The exception is the bound weapon and nothing else, so if armour survives too,
  the predicate is wrong.

**Added 2026-09-16 part 3 — LIVE since the 09-17 00:10 deploy. The arena one came from a tester:**
- **send a duel invite and decline it.** The bubble must lose its buttons and become
  «🏳 Виклик від <нік> — відхилено. Ставка була 🪙 N.» Tapping it again must be impossible;
  before this the buttons stayed live forever and every tap said «недійсний».
- **accept one**, and **let one expire** (120 s). Same thing: «⚔️ …прийнято» and
  «⌛ …протерміновано», no buttons. The challenger still gets their own «⌛ не відповів».
- **then look at the opponents list.** BOTH players must be back in it within their 180 s
  presence window — this is the other half of the report. A challenge used to delete both
  lobby entries with nothing to restore them.
- **a bubble from BEFORE the 00:10 restart is beyond saving** — its id was never stored,
  so its buttons stay, and the actor's `pending` was emptied by the restart anyway. Tapping
  gives an honest «недійсний». Only invites created after 00:10 are clean.
- **the capital's Master** must now read «Столична майстерня, що гучніша за кузню…
  З вашої сировини тут нічого не зроблять…», while the estate keeps «🛠 Майстерня».

**Added 2026-09-16 part 2 — LIVE since 09-17 00:10, never walked:**
- **walk into the forest and tap 👤 Профіль.** It must open over the walk screen, and the
  step buttons must still work underneath. Then 📓 Нотатник → switch a leaderboard tab →
  🔙 back → step forward. Every one of those taps was silent before: the profile's buttons
  answered nothing at all on the trail, so they spun forever.
- **sell something on the market and wait for it to sell.** The push must now name the
  buyer: «Ваш лот продано: … Купує <нік>. Срібло зараховано.»

**Added 2026-09-16 — LIVE since 09-17 00:10, never walked; two came from players:**
- **cook with a full bag.** It must now cook and say «— сумка повна, тож на склад 📦»,
  and the dish must really be in the warehouse. Before this the button spun forever and
  the ingredients were eaten. The worst case to try is the one that broke: ingredients on
  the WAREHOUSE, bag at exactly its cap, and a dish you already own a portion of.
- **fill the warehouse too, then cook.** One modal: «🎒 Сумка і 📦 склад повні» — and
  nothing may be consumed. Check the ingredient count is unchanged afterwards.
- **open any recipe.** Every ingredient line must carry ✅/❌ and the number you hold,
  counted across bag + warehouse TOGETHER. (The wording moved on in the 09-17 part 2 block
  above — it is a fraction now, not «маєте N».) Cook once without leaving the screen: the
  numbers must tick down in place.
- **a recipe you cannot afford.** The ❌ lines must match what the shortage modal says if
  you tap Cook anyway — they are the same reading now, so a disagreement is a real bug.
- **the ladders from `dc5f037`** — a farm at 2/год, єм 10 (ємність 10 since the 11-01 build) filling in 5 h, and the bag
  upgrade screen quoting **+15** at both of the top two steps (T6 now 90).
- **turn back from inside the bag.** Travel to the capital, open 🎒 Сумка, tap
  «↩️ Розвернутись». It must turn you around, not redraw the bag.

**Added 2026-09-15 part 5 — LIVE since the 09-16 00:32 deploy, never walked:**
- **claim a slot and read the Mine's line.** It must now be two lines: «Річкова галька,
  8/год, єм 40» and «і 🔩 Шматок заліза, 2/год, єм 10» — «єм», not «cap», and «8/год»
  with no space. (From the restart after 2026-11-01 the word is «ємність», in English "capacity".)
- **let a Mine fill (5 h).** Both numbers must cap together now, `40/40 🪨 · 10/10 🔩`,
  and the notification must name both.
- **let a Курник fill.** It must read «Курник (ділянка N) заповнений» — masculine. Three of
  the four plots are feminine, which is why this read wrong for months without anyone
  noticing.
- **collect 10 iron and check the forge** — a full Mine should be exactly one Залізний
  злиток.
- **read the plot picker.** Every type must now carry its lore under the numbers, the
  Mine's must mention iron, and the Training Ground's blurb must have moved onto its own
  line like everyone else's.
- **tap a claimed slot, full and empty.** Both must open a card — «⛏ Ділянка 3 · Шахта»,
  the lore, then each stream against its ceiling. Empty shows «💤 Ще нічого не
  накопичилось» and only [🔙 До ділянок]; full also shows the two destinations, and
  collecting must still land you on the plot list with the usual ✅ banner. This replaces
  the old «Куди покласти?» screen, so it is the change most likely to be felt.

**Added 2026-09-15 part 4 — LIVE since 09-16 00:32. The board IS zeroed; that is the migration, not a bug:**
- **the depth board is empty after the deploy.** 🌲 Глибина must read «Поки порожньо» for
  everyone — `ResetDeepestKm` zeroed it. 🚶 Шлях must be UNTOUCHED: if that one is empty
  too, the wrong column was reset.
- **walk out and back, then look at 🌲.** It should show the deepest km of that run, and
  only after you are home — check it is still «порожньо» while you are standing in the
  forest.
- **die in the forest on purpose, deeper than your record.** The board must not move.
  Then walk a shallow run home: it must not LOWER what you already earned either.
- **type `/start` while walking, and again inside a fight.** Both must redraw the screen
  you are on — not drop you at the manor. This was a free exit from any depth and is the
  change most likely to be felt as a regression, so it is worth trying the way a stuck
  player would.
- **a passive run that kills nothing.** Its depth must still bank — the only save on that
  path used to be conditional on XP.

**Added 2026-09-15 part 3 — LIVE since 09-16 00:32, never walked:**
- **take the weapon OFF, then visit the Master.** The repair line for it must still be
  there, named by the item («Мисливський довгий лук · 0/100») rather than by the verb;
  put it back on and the verb («🏹 Перетягнути тятиву») returns. Both must repair.
- **take off a WORN-DOWN piece of armour** (equipped gear cannot be stored), **deposit it
  in the warehouse and withdraw it again.** It must come back in the condition it went in
  — same `x/y`, same `+N` enchant. Before this it came back 30/30 with the enchant gone,
  which was a free repair and the reason to check it first on a piece you do not mind.
- **verify the columns**, not the log line: `tier` · `durability` · `max_durability` ·
  `enchant_level` must exist on `warehouse`.

**Added 2026-09-15 — LIVE since 09-16 00:32, never walked. Walk it FIRST:**
- **fail a flee four times on a warrior.** The fifth attempt must always work, whatever
  the enemy. 40% means four failures happen in 13% of escapes, so this is reachable in a
  session rather than a curiosity — tap Flee at a beast you can survive and count. The
  player is told nothing, so what you are checking is that the fifth tap ends the fight.
- **check the counter does NOT carry between fights.** Fail twice, escape, walk into the
  next encounter and fail there: the second fight must start its own count from zero.

**Added 2026-09-14 — LIVE since the 09-14 22:14 restart, walkable today, never walked:**
- **km 1 and km 2.** A new character should now meet 🐍 Гадюка or 🦅 Беркут, never a
  boar, and the boar should first appear at km 2. Check the eagle actually feels like the
  spiky one — its contract is 28% of the bar and it measured 28% median / 47% p90 / 72%
  p99 against a real armourless level-1 player. Two bad eagles in a row can kill.
- **the two new mobs drop nothing.** That is deliberate, not a bug; the loot line should
  simply be absent.
- **a defeat message with a feminine enemy** — «🐈‍⬛ Скажена рись проламує ваш захист».
  It read «прорвав» until now.
- **the deep half of the forest is a different game now.** Every creature from km 7 down
  was re-solved; the lynx gained 45% HP and the rabid bear 33%. Four accounts are
  mid-progression around level 10 and will feel it immediately. The ledger says a level
  1–3 character can no longer hold km 10 (88% win, was 95%) — km 7 is the new edge.

**Added 2026-09-12 — live, never walked:**
- **the four boards** — Profile → 📓 Нотатник → 🏆 Рейтинги. ⚔️ Рівень and 🎖 Честь have
  data from the first second; 🌲 Глибина and 🚶 Шлях read "порожньо" until somebody walks,
  because the counters started at zero (no depth record was ever stored to backfill from).
  Walk one km and they should both come alive. Check the tabs redraw ONE message.
- **the honor ladder on TWO screens** — the journal's 🎖 board and the Arena's own
  «Найкращі бійці» now render from the same `LeaderboardService`. They must agree, ties
  included; they did not before 2026-09-12.
- **a starving step** — walk Vigor to 0. The root and the hunger tick must print on
  SEPARATE lines now. Also check a starving step that finds loot, and one that starts a
  fight: both used to take HP and say nothing at all.

**From the older list, still never walked:**
- **the forest on the way home** — the return leg should be noticeably more fight-heavy
  than the walk out (8.8 fights over 17 km against 3.4 before). Walk to km 15–18 and back
  on foot. With a full bag and low HP this is a real risk: death still wipes the bag.
- **the road** — turn back twice in a row; the second should quote most of the crossing
  (~`1хв 58сек`), not five seconds.
- **the character sheet and any Forester piece** — three rating stats with no `%`, and a
  `❤️ Здоров'я` line on armour that was invisible before.
- **a fight lost, a flee, the trade screens**, and one run of **`/reload` + `/content`**
  against a real database — `/reload` has still never run against one.

## Open, decided but not done

Moved here from `Prompt.md` on 2026-09-20. Each was raised deliberately and kept out of an
unrelated commit on purpose.

**After the move (2026-12-15/16) — open, each the owner's; build none unasked** (the readings behind them: `.memory/live-ops.md` → "The move"):
- **Buttons as wide as their text — `dbd2af1`, LIVE since the 2026-12-20 11:47 restart; still to check on a phone** (the owner's variant A):
  open 🎒 Сумка → 🍖 Їжа and → 🧪 Настоянки, the Market's «🛒 Купити на базарі» and a guild vault picker. Still cut → raise
  `ScreenWidth.fillersPerUnit` (or `buttonPadding`); a blank line under a title → lower it, or `maxUnits`. The owner adds pictures for
  the Market and the Stable later (`Assets/capital/market.jpg`, `stable.jpg` — missing, so both go out as text).
  **Offered 2026-12-19, not answered — build nothing:** keep the U+2800 run off a first line that ends in a bare link or
  opens `<a>` / `<code>` / `<pre>` (no such screen today; the review's finding 2). **Also offered on the night of 12-19, not answered:**
  a guide line on «📦 Склад» for «📦 Викласти на склад» («Після походу принесене можна покласти сюди одразу…»); a guide line on
  «📜 Замовлення» that a job can be dropped only after the next 12:00 rollover (the fortune teller's question). Left as is on the owner's
  pick: a double tap on «📦 Викласти на склад» answers its second tap with the «вже викладено» modal.
  **Offered 2026-12-20, NOT picked — the owner may add it during the event:** the Christmas cub fed and stroked TWICE a day — how
  «twice» counts (halves split at 00:00 / any time / a 6-h gap), 🤍 per action (1 each → ≤ 76 / ½ each → ≤ 38), meat a feeding
  (1/1/1/2 → 42 🥩 / 1/1/2/2 → 58 / 1/2/3/3 → 92). Auto-memory `project-cub-second-feeding-options`; build nothing until he picks.
  **Offered 2026-12-23, not answered — build nothing:** a line on the arena's win screen when a fighter enters a new league (it prints only «Честь: 1093 → 1109»);
  a read of the fighters' real Honor on production, to compare with the simulated shares (`.memory/rebalance.md` → "The arena's leagues").
  **The feeding reminder, picked 2026-12-23 and built the same day:** the 12:00 line and the mark on the «🐺 Вовченя» button alone
  (`event-christmas-2026.md` §4.2, §4.5). Not taken: the mark on «🏠 Дім» too, an evening push. Auto-memory `project-cub-second-feeding-options`.
  **Asked 2026-12-20, not answered:** start the test bot on the Pi again (down since its 03:53 reboot) and `pm2 save` it. Its checkout
  `da04499` carries the owner's test dates in `content/data/events.json` as a local edit, and `fdbb21b` changed that file — set the
  edit aside (`git stash`) before `git pull --ff-only`, then re-apply what the test still needs.
- [x] **Sparing Vigor is a chance — built 2026-12-22** (`spec-vigor-chance.md`), with worn ground's finds at 10 and the estate's hint at 0 Vigor. LIVE since 12-23 11:34.
  - [ ] The owner's look at the guide's paragraph on the chance (§3).
  - [ ] Walk: Міцна alone and under a card, «(−0)» in a fight and on a step; the Devil, «(−4)»; a redraw after it without the mark; a 🏕 run under
    each; the sled; the estate at 0 Vigor with food in the bag, in the warehouse alone, with none.
- [x] **The techniques at 3 / 2 / 3 Vigor — 2026-12-22** (`tuning/combat.json`; `.memory/rebalance.md` → "Vigor in the fight"). LIVE since 12-23 11:34.
  - [ ] **Offered 2026-12-22, not picked — build nothing:** the ration to estate tier 3 by `/reload` after a week; Bloodlust's ×1.5 on the
    warrior's blows.
- [x] **The King's ration — built 2026-12-22** (`spec-ration.md`): half the Vigor on estate tiers 1–2. LIVE since 12-23 11:34.
  - [ ] The owner's look at the guide's paragraph (§3).
  - [ ] **The first ten minutes** — 33 of the 47 who left stopped at level 1 with Vigor left, 12 without a fight. Offered as work of its own,
    not picked.
  - [ ] Walk: a new account's welcome; an attack and a step at T1 (1 each); the T2 → T3 card, the banner, the carter.
- [x] **The leaders' pace — DECIDED 2026-12-22: the XP curve and a slower rest.** `xpCurve.late` (+15% a level past 15, ×2 at most, from 22);
  levels 1–15 unmoved. **And the estate's rest 10 → 15 min** (`regenPerMinute` 0.0667), the owner's the same evening: the leaders lose
  2–20% of their XP by the 12-22 read (`.memory/rebalance.md` → "The late levels' markup"); levels 4–8, who fight hungry, feel it most.
  - [x] *(12-23 11:34, nobody at 16)* **The restart must land before the first player reaches 16** (the top one, at 15 on 12-22, could on 12-23). If someone is past it,
    move `afterLevel` to that level first.
  - [ ] **Re-read the leaders in a week** (~12-29) against `.memory/live-ops.md` → "The baseline before the 12-22 changes". And the newcomers at levels 1–8: does the 15-min rest cost them walks or players.
- [x] ~~**The Christmas event was never walked in Telegram; POSTPONED 2026-12-17.**~~ The dates set 12-20; OPEN on production since
  2026-12-20 12:00 (the owner's pick: no test-bot walk first). The test bot became the Pi (`@ROfIr_bot`, 12-19), not the Mac — stopped
  since the Pi's 12-20 03:53 reboot; the Mac's `.env` still holds production's token — never start a bot on the Mac.
- **Revoke `@artania_gamebot`'s token** (it was typed into a chat; the owner pastes the new one into the server's `.env`) and look at the
  bot's name in @BotFather («Артанія (тест)» on 10-31).
- [x] **Copy the Pi's `ArtaniaDB` off the Pi** — DONE 2026-12-16 20:03 on the owner's word: `~/RestOfIryna-backups/ArtaniaDB-2026-12-16-old-game.dump` on the Mac (2026-12-16 20:03, `pg_dump -Fc`, 2.1 MB, 26 tables with data, sha256 `d77d16c9…`; the same file on the Pi).
- **Decree #8 «Ліс годує» is the wall of day one** (9 of 42 at level 4–6; 15 🪵 + 15 🪨 + 5 🟫 on the warehouse, most short of pebbles
  with 2–17 silver): lower it (e.g. 10 / 10 / 3), or count the bag as well as the warehouse. Offered 12-16, not answered.
- **Decrees #1–2 done and never reported** (7 players): merge them (open since 12-08), or let the ready notice name the palace.
- **The estate-name step** (3 players stood there for hours): an example in its prompt, and a look at what the name rules refuse.
  **Superseded 2026-12-16 21:40 by the registration read** (30 of 86 stuck: name 11, class 6, the dog 7 — 5 mid-fight —, estate 4;
  auto-memory `project-registration-funnel`). **Picked:** a «type it» line on steps 2 and 6, a Telegram-name button on step 2, «add a
  word or a digit» when a name is taken, ONE reminder after 1 h (the 30 included), `[REG]` log lines. Not picked: a fight hint, ready
  estate names. Copy to the owner, then the build.
- **Iron before the workshop**: the estate's T3 asks 8 🔩 at level 7, smelted only in the workshop that T3 opens — 160 🪙 at the trader
  (by design, `CLAUDE.md`). Offered: 4 instead of 8, the furnace at T2, or iron as a decree's reward. **Answered 2026-12-23 another way:** the
  Master smelts ore for 10 🪙 a piece from level 1 (`spec-master-smelts.md`, built, not live) — the 8 🔩 cost 80 🪙 + 32 🟤.
- **A defect: registration leaves the Vigor ceiling at 100**, not `User.maxVigor(at: 1)` = 105 — `applyStartingStats` sets the class
  line and not the pool; the boot's `backfillLevelDerivedStats` and the first level-up repair it (the 12-15 00:29 and 12-16 19:25 boots
  each touched the fresh registrations). A one-line fix offered, not asked.
- **A defect: the estate name can take a combat button's label** — «⚡ Удар магією» became 💅Sh1bob1💅's estate: a fast second tap on
  the dog fight's attack arrives at step 6 after the first one won. Offered: refuse any game button's label at that step and ask again.
  The rename to «⛩️Tokyo⛩️» is the owner's `/rename estate Sh1bob1 | ⛩️Tokyo⛩️` (whether it was typed is not recorded).
- [ ] **A short filter of obscene names** (the owner, 2026-12-27: the list now, the filter later — build it on their word). The list and how it
  matches: `content/spec/spec-names.md` §3.2, measured on 3.96 M Ukrainian word forms. A data file (`content/data/names.json`, `/reload`), one
  `NameFilter` in `ROIContent`, asked at registration's two steps, the guild's founding, the two charters and `/rename`. A new data file is a schema
  move: a build and a restart first. Needs from the owner: group 4 («сука», «курва» …) in or out, and the refusal line. Until then — `/rename`.
  **The guild's three-letter tag has a list of its own** (§3.3, 163 whole tags), asked at the founding's tag step and `/rename tag`; group 4 and group 5
  (the enemy's marks, hatred) are the owner's yes or no.
  - [ ] The rules' page (telegra.ph, the owner's) says nothing of names, only of the chats (point 6): a line on nicknames, estates and guilds. Offered.
- **Newcomers walking deep at level 1** (two died to the moose at km 14 on their first walk): a warning at the forest edge, offered.
  **Built 2026-12-17** (the players' read: fifteen first deaths at levels 1–2 deeper than decree #1's 3 km — the boar at 6–10 km 11
  times, the moose at 12–16 km 3): «🧭 Поки рівень невисокий, тримайтеся перших кількох кілометрів…» on the forest edge up to level 3
  (`ExplorationController.newcomerAdviceMaxLevel`) — the owner's pick over a warning on the step and a decree-#1 hint. With it «Занадто
  коротке» for the nickname and the estate now says «…2 літери чи цифри; емодзі не рахуються» (one player stopped at step 6 after «😻»,
  «😼🙀»; a separate emoji-only refusal and emoji-only estate names were offered and not taken). NOT committed.
- **The Super's second use at 21**, one level after it opens since 12-16 — not asked, offered.
- **Done 2026-12-17 — the donation menu's prices** (one quiz): the class change 50 (100 before), the nickname 50, the estate's name 50, the Compass 20, the Brychka 30 / 150 and the Skakun 20 / 100 for a day / a week (the month dropped). The rest of
  the 12-16 list («оновимо список і вирішимо», `spec-chancellery.md` §7) and the six new options of 12-17 wait for the owner's pick.
- **The class change at 100 before 12-17**: anyone who bought it at 100 paid twice the new price — a read of `zlatnyk_purchases` on the
  server was offered, not answered.
- **Five testers' rewards wait in the carry-over** (Dmytro, Піно, Віталій Дабика, CatImperator, Likeman, 20 🟡 each): the bot cannot
  write to them first — a word in the game's chat.
- **The branch `wipe-2026-12-14`** can go from GitHub (merged into `main`).
- **The four KIBER UA ad variants** — offered to keep in `content/ads.md`, not answered.

**Moved from `CLAUDE.md` on 2026-12-05** (open defects that sat inside the rules): eight older bag-full refusals and
`InventoryEntry.unitsThatFit` still hand-roll the bag's room left instead of reading `InventoryEntry.freeSlots`
(found 2026-11-04, `.memory/sessions.md` → that entry). The rest that sat there are already below: the double-tap
buttons, `CapitalController.pushTradeInvite`'s discarded message id, the photos without a text fallback.

**Raised 2026-12-06 by the review of the test-walk changes — both ASKED and BUILT the same night (live since the 2026-12-15 move; part2 §5.7–8):
a line of its own for the waiting caroler; the first walk STARTED after 12:00 is the day's first.** As raised:
- A caroler who waited at the window while its bowl ran out (or its 3 carols filled) reads «Поки ви йшли, вікно … згасло» on the
  tap, though he was standing, not walking — a line of its own would be new copy. Standing at a window reserves nothing, so several
  carolers can wait at one.
- A walk that runs across 12:00 becomes the new game day's first walk for the deer (the first walk to consult it after the redraw),
  so the walk actually started that day gets the 1-in-10 chance. Consistent with "the day's first walk to look"; may not be what
  the owner pictures.

**Triage for the wipe (2026-12-05) — CLOSED by the move of 2026-12-15** (what happened: `.memory/live-ops.md` → "The move"): everything
below that was built shipped at once; the big walk was cut short (its blocks: the Walk list); the event's English copy stays the owner's.
As written then: The owner asked for every deferred
item, then for a split into what matters for the wipe and what can follow the release. The argument: the wipe is the cheapest
moment for any balance or decree-order change — every player restarts at level 1 on the first decree, so nothing needs a
migration and nobody's rules change mid-game. The owner's next answer was «З чого почнемо?» left open.
**Picked first, 2026-12-05 night: «Надійність» and «Гроші» — built, LIVE since the 2026-12-15 move** (the quiz: only the newest tavern result replays; the
weapon's and the bag's confirms in the same pass; the tarot as 1280-px JPEG). Every known paid button now names what its question
showed; `sendCachedPhoto` sends the text alone when a picture does not go; the 22 cards went from 69 MB to 10 MB. The walk is the
2026-12-05 night block of the "Walk list". Committed as `4e700dd`. The tiers below stay PROPOSED, the done items taken out
(last brought up to date 2026-12-06, after «Новачки», `d9e0867`).
- **Before the wipe — required — what is LEFT (after `d9e0867`, 12-06):**
  1. **the ONE big test-bot walk** once everything is built (the owner's word): every unticked block of the Walk list — the stars
     with a real payment and `/refund` / `/reconcile` (a 1 🟡 · 5 ⭐ pack in a working copy), the referrals with two accounts, the
     event with its times moved to "now" in a working copy, the double taps, «Перше враження», «Баланс», the 12-06 event changes,
     the names and the nickname index, the old buttons — **with every walk payment refunded before the swap** (the block below);
     and the name tests run on the Pi itself (Linux's Foundation; the 2026-12-06 name-rules block);
  2. **the event's English copy** — 136 lines of working translation, the 12-06 ones shown with no remark; optional, the owner's;
  3. **the wipe branch brought up to `main`** before the deploy (`wipe-2026-12-14`, `b709cd6`, cut from `a296f21`);
  4. **14.12 at 20:00 — the owner's own steps** (the "Before and on 14.12" block below).
- **Done in the required tier (12-06, live since the 2026-12-15 move):** the wipe's migration `WipeForTheMove` and its rehearsal (the DECIDED block
  below); `opensAt` = 14.12 20:00; the stars' terms — points 5 and 6 and point 3's exception, `termsVersion` 2; `ROI_MOVED_TO`;
  the event named «Зимові знамення» and its changed uk copy kept after the owner's look; the Pi's tables checked (no stray one);
  the old chat buttons (`a0dc205`). **The deploy's eight migrations REHEARSED 12-06** (the owner's permission): a scratch Postgres
  15.8 on the Mac, a harness copy of the tree (`ROI_DRYRUN`, exits after the migrator) — a fresh batch (all eight +
  `WipeForRebalance`), then seven players seeded with two shared keys, the eight rolled back to the v34 schema and applied again:
  39 checks pass (the oldest keeps the key, three younger keyless and logged, the index UNIQUE, every table and column back,
  every `User` decodes, a fresh `User` reads its nickname, a second registration of a held key refused as `PSQLError` and read as
  taken, the restore leaves no key pending, lookups, a raw duplicate refused); the verifier mutation-tested (keys handed newest
  first → 4 FAILs). Not covered: seeded walks or event rows (the new tables and columns were met empty). The scratch database
  and binaries deleted; the harness source stays in the session scratchpad.
- **Old chat buttons — READ and BUILT 2026-12-06, LIVE since the 2026-12-15 move** (the owner's pick; a read of every callback against a fresh
  post-wipe character, Claude + two read-only agents, each finding re-checked in the code; all eight fixed the same day on the
  owner's pick as `a0dc205` — Swift only, no copy, no migration, the digest unmoved; the walk is the 2026-12-06 old-buttons block of the Walk
  list). Holes, most serious first:
  1. **Registration's buttons act at any step** (`RegistrationController.onCallbackQuery`): `set_lang:` / `set_gender:` /
     `set_class:` / `reg:to_estate` / `reg:fight_dog` never compare `registrationStep`, and a re-sent prompt (`showCurrentStep`,
     on any typed text) leaves the earlier one's buttons live. An old `reg:fight_dog` at step 0–4 → the dog → step 6 → a
     registered character with no nickname, gender, class, stats or weapon; an old `set_class:` past step 3 grants a second class
     weapon; the old Settings language picker (`set_lang:` too) sends any step back to 1. And any OTHER old button at registration
     only loses its keyboard: nothing answers, nothing is drawn — the likely first tap after the wipe. Shape: each acts only at its
     own step; everything else answers and `showCurrentStep`.
  2. **The workshop's and kitchen's inner buttons skip the room's tier**: the rooms are gated (`estate:home:workshop` T3,
     `estate:home:kitchen` T2) but `craft:detail:` / `craft:` / `craft:n:` / `craft:all:` / `craft:pin:` and
     `weapon:upgrade:detail` / `confirm` are not (salvage and the Training Ground are) — an old card smelts ore into iron at T1
     (iron is only bought before the workshop), cooks the starter dishes at T1, reforges the weapon to t3+ before T3. The craft's
     stamp is no bar: a mismatch redraws the card with a fresh one. Shape: the room's tier asked in `CraftingService.craft` and on
     every inner card; the refusal is the existing «🔒 estate.locked.room».
  3. **The class change's yes names only the target** (`treasury:class_ok:<item>:<to>`): an unconfirmed old preview spends the
     carried-over zlatnyks and changes the new character's class off a screen of another class and maybe another price. Shape:
     stamp the class it started from and the price.
  4. **The plots' yeses name too little**: `estate:plot:build:<slot>:<type>` builds at the CURRENT plot number's price, unseen
     (the card showed its own N); `estate:plot:upok:<slot>:<level>` raises whatever type stands on that slot now. Shape: the
     build carries N, the step carries the type.
  5. **`quest:abandon_ok:<npc>` names no job** — an old «Так, відмовитись» drops the job the NPC holds now, unasked. Nothing is
     paid. Shape: carry the row, as `do_ok` does.
  6. **`explore:passive:close`** (on reports until `ab374c6`, April) ends any `exploration_state` row with no check — a free exit
     from an active walk, a running 🏕 run or a holiday manor. Likely only in the owner's chat. Shape: end only a passive row with
     a report, or delete the handler.
  7. **Spins**: `MainController`'s default `try await deleteMessage` — every old button no router claims (Telegram refuses to
     delete a message older than 48 h) throws unanswered; Settings' `set_lang:` the same before it saves. Shape: answer, `try?`
     the delete, strip the markup when it fails.
  8. Small: an old `king:report_ok:<decree>` becomes valid again when the new character reaches that decree and skips the
     overflow question (pays only a complete decree; the banner names the loss); `event:reward:` off the palace tells a player
     with nothing owed to come to the palace.
  Read and SAFE: the King's report, a job's take and turn-in, the trader, the fortune teller, the market, trades, the tavern,
  the Master, the stable, the carols, guilds, the arena, the bag, the forest edge (`edgeIsStale`), the step events, stars,
  referrals, harvests, the warehouse, the Training Ground, the stamped upgrades. **The 11-12 «old estate buttons during an
  expedition» is moot by the code**: `showEstate` refuses while any `exploration_state` row stands, a walk moves the router to
  `exploration` or `main`, and neither acts on `estate:` / `craft:`. **For the wipe's design, not a button:** prizes still owed
  in `event_blood` are truncated, not carried over — read off the Pi 2026-12-06 on the owner's word: all 15 Велесова ніч prizes
  collected, nothing owed, so moot for this wipe; ask again if a holiday with prizes closes before a later one.
  **The fixes, as built:** registration's five buttons act only at their own step, anything else answers and `showCurrentStep`;
  `TGControllerBase.removeStaleButtons` (delete, else strip) in `MainController`'s catch-all, Settings' `set_lang:` and the old
  `explore:passive:close`, which no longer touches a row; `RecipeCategory.roomTier` asked by `CraftingService.craft`
  (`.roomLocked`) and `refusedByRoom` on `craft:detail|pin|n|all|<id>` and `weapon:upgrade:detail|confirm|pin` (the bag's
  upgrade left alone: its own T3 step gate refuses already); stamps `estate:plot:build:<slot>:<type>:<n>`,
  `estate:plot:upok:<slot>:<type>:<level>`, `treasury:class_ok:<item>:<from>:<to>:<price>`,
  `quest:abandon_ok:<npc>:<row>`, `king:report_ok:<decree>:<lost>` — each mismatch, and each bare older form, redraws its
  question; `event:reward:` asks `owed` first and only strips the button when nothing is owed.
- **DECIDED 12-06 (quiz, the "required" block):** **the move happens WITH the wipe** — the new game starts on `@artania_gamebot`, the
  stars ship there (no separate stars deploy on the old bot), the old bot announces the move by `/news`; **the wipe and the move
  on Mon 14.12 at 20:00 Kyiv** (= `referrals.json` → `opensAt`, `2026-12-14T20:00:00+02:00`; the restart at that moment or later);
  **the old bot becomes the owner's TEST bot** after the move (his words: «Я зупиню його для гравців, а собі залишу як тестовий»)
  — the tokens swap, the Mac runs the old token on `roi_test`, and a player writing to it meets the closed door; the event's name:
  «Зимові знамення» (the owner's pick of five, 12-06); the owner allowed starting the test bot for the walks and a scratch Postgres on
  the Mac for the rehearsal (12-06); the stars' terms gain
  **«Якщо гру буде закрито, ми попередимо щонайменше за 30 днів. Невитрачені златники не повертаються і не компенсуються.»** and
  **«Купувати златники можна лише з 18 років.»** (BUILT 12-06 as points 5 and 6, `termsVersion` 1 → 2). **Built the same day:**
  `opensAt` = 14.12 20:00; `ROI_MOVED_TO` — the closed door says «🚚 Гра переїхала: @…» (the old bot's `.env` on the Mac, after
  the move; logged, not sent to the owner); **the wipe's migration `WipeForTheMove`, BUILT and REHEARSED 12-06** on its OWN commit,
  deployed only on 14.12 (the owner's pick over a `.env` switch): one transaction — every positive balance ADDED into
  `zlatnyk_carryover`, the truncate of `WipeForRebalance.playerTables`, the schema asked; registered LAST. Rehearsed on a scratch
  Postgres: a no-op on a fresh batch; five players (0/30/120/0/7 🟡) with bags, a carry-over already there (50 for one of them, 40
  for a stranger), an unlisted table with a row → the boot stops naming it and NOTHING moved (players, bags and carry-over as
  before); the table dropped → 13 checks pass (players and bags gone; `allowed_users`, `star_payments`, `referral_codes` kept;
  30 / 50+120 / 7 carried, none for a zero, the stranger's untouched; a new registration claims 170 and spends the row); the
  verifier mutation-tested (DO NOTHING on conflict → 2 FAILs). **The rehearsal caught a real defect**: `sum()` of a bigint is
  NUMERIC in Postgres and the decode failed — the 14.12 boot would have stopped; cast to bigint.
- **Before and on 14.12 — the owner's steps — SUPERSEDED 2026-12-15:** the move ran on a Hetzner server on a FRESH database, so no dump
  was taken and none restored; the Pi's `ArtaniaDB` stands untouched (copying it off the Pi is still owed — the "After the move" block);
  no Revoke yet; no star payment was ever made, so none needed a refund. As written then:
  - **FIRST, a full backup of `ArtaniaDB`** (raised 12-06 by a side note): the wipe cannot be undone — `WipeForTheMove.revert`
    is a no-op — and without a copy no player's «в мене було…» can be checked and the unread `fight_log` is gone. `pm2 stop ROI`, then on the Pi `mkdir -p ~/RestOfIryna-backups && sudo -u postgres pg_dump -p 5433 -Fc ArtaniaDB >
     ~/RestOfIryna-backups/ArtaniaDB-2026-12-14-pre-wipe.dump` (the redirect is the rpi5 shell's, so the postgres user needs no
     access to the home), checked with `pg_restore -l` on that file (it lists `users`, `inventory`, `fight_log`…), and copied off the
     Pi: `scp rpi5@192.168.0.203:~/RestOfIryna-backups/ArtaniaDB-2026-12-14-pre-wipe.dump ~/RestOfIryna-backups/` on the Mac.
    The dump is the owner's: a `pg_dump` of the Pi by Claude was refused as a production read. Taken with the bot stopped, so
    nothing is written between the copy and the wipe; the 09-02 wipe's copy is in the same folder;
  - **a NEW token for `@artania_gamebot`, on the day itself** (a side note, 2026-12-08; the owner: «Я хочу щоб основним ботом залишався саме
    @artania_gamebot» — it does, Revoke changes the key and nothing else: the name, the chats and the stars' history stay): the current
    token was typed into a chat on 10-31 and sits in the Mac's prompt history, and from 14.12 this bot takes real money. In @BotFather,
    Revoke, and the owner pastes the new one into the Pi's `.env` himself, never into a chat. Not before the big walk: the Mac's test
    bot runs on the same token until the swap;
  - **the bot's own face in @BotFather, before the `/news`** (found 2026-12-08): `@artania_gamebot` was set up on 10-31 as «Артанія (тест)», and nothing on
    this list renames it — the name, the picture and the description of the bot players will see, and «(тест)» moves to the old one. The
    record is from 10-31: the owner looks at what it says now;
  - **refund every star payment the walks make on the test bot** before the swap — `@artania_gamebot`'s transaction history goes
    with its token, and the Pi's reconcile (a minute after boot) credits every unrefunded payment missing from production's
    `star_payments` (into a player or the carry-over); a check: `SELECT charge_id FROM star_payments WHERE refunded_at IS NULL` on
    `roi_test` returns nothing;
  - **before the OLD token first boots on the Mac (`roi_test`)**: wipe `roi_test` (boot the wipe branch there once) or at least
    empty `tavern_game_messages` — those message ids are the other bot's, and the dice sweeper would delete same-numbered
    messages in the old bot's chats; then `ROI_MOVED_TO=artania_gamebot` in the Mac's `.env` (it now beats `ROI_OPEN_ACCESS`);
  - a stray table on production outside both wipe lists would stop the 14.12 boot (safely — the wipe refuses): **READ off the Pi
    2026-12-06 on the owner's OK** (table names and approximate counts only): 26 tables, 24 in `playerTables`, 2 preserved, **no
    stray one**; the seven not there yet are created by the deploy's own migrations and are listed. Read again only if a table
    is added by hand before the day.
- **Terms points 3 and 5 reconciled (the owner's quiz pick, 12-06):** point 3 now reads «…поки златники цієї покупки не витрачені,
  окрім випадку з п. 5.» (en: «…except in the case of point 5.»); `termsVersion` stays 2 — no build with version 2 has run. The test bot stopped (the owner, 12-06): the walks are ONE big pass once everything is built.
  Links need no edit: `/link`'s and the referral links are built from `getMe`, the ads carry `@…` placeholders.
- **The move to the test bot — what it touches** (raised 12-06 with the plan): the stars are bound to the bot that took them (payments and `/refund`), so ship them on the new bot and
  not before the move; the new bot cannot write to anyone who has not pressed Start in it, so the move is announced by `/news` on
  the old one; the Mac's test bot needs a token of its own (one bot per token); what the old bot does after (stopped, its old
  buttons answer nothing). Not touched: player ids, `allowed_users`, the referral links (`getMe`), the photo cache (in memory).
  The old chat buttons would mostly stay behind in the old chat; the fixes still cover re-sent prompts, messages over 48 h and
  the testers' own chats with that bot.
- **Before the wipe — strongly advised:** «Новачки» — **answered 12-06 (quiz, numbers first):** the 90-minute 🏕 run for L1–5 —
  **LEFT AS IS** (the model: 26–60% deaths at L3–5; no real data exists — a delivered report is deleted and the autobattle logs no
  death); cheaper Vigor — **LEFT AS IS** (shown: step 2 · attack 2 · defend 1 · flee 3, the opening −286 at km 1, −87 at km 5,
  +100 at km 6 with the kitchen; the 11-03 variant's pace and pacing-refill costs recalled); «Камінь і залізо» (#15, L5, 20 🪨 +
  8 🟤) before «Добра земля» (#18) — **the Pi read first** (12-06, on the owner's OK): nobody stands on #15; the active players are
  past it or at #3 / #5 / #8; 16 at #1 and 7 at #2, on them 51 and 42 days on average with no fight in 3 days — no evidence either way, the ore ask live only since 11-29.
  **The owner: leave it, look after the wipe** — a Pi read of who stands on #15 (index 14) a week after 14.12 (a reorder then
  costs a migration: `ReseatDecreesById`'s shape). **Raised by the name rules'
  review, answered 12-06:** uniqueness lived in code alone, so two registrations in the same instant could both pass — **the
  owner: do it** («Сумніваюсь що так вийде, але давай зробимо»), described first, then **BUILT the same day (LIVE since the 2026-12-15 move, `38fdea0`)**:
  `users.nickname_key` under a UNIQUE index (`AddNicknameKey`, filled oldest first by `PlayerNameRules.keyHolders`), written by
  `User.setNickname`, a refused save answered as a taken name. **Its scratch-Postgres rehearsal is NOT done**: running downloaded
  Postgres binaries on the Mac was refused by the session's safety check — it goes with the deploy's rehearsal of the other
  migrations, on the owner's word. A nickname saved at registration's step 2 by someone who never finishes stays taken — **LEFT AS
  IS, the owner's word** («Це не страшно, нехай так і залишається»).
- **The owner's, later (nothing to build until then):** the guide's chat link and its line on obscene names (`/help` itself is BUILT
  12-06, `spec-help.md` §6); the same warning line under the name prompts. (A deletion tool for obscene names is NOT needed for now, the owner 12-06 — dropped; the word filter
  DECLINED 12-06; an obscene name goes by `/rename` or by hand.)
- **Done, LIVE since the 2026-12-15 move:** the first pick «Надійність» + «Гроші» (`4e700dd`): the paid buttons that paid twice and the smelt's double
  tap; the tarot as JPEG; the text fallback for every picture. The second, «Перше враження» (`5d2fae3`): the fortune screen after
  a draw, the archer's one name «Тінь лісу» (the owner's pick), the five declined plurals; «Скільки Лісові горіхи продати?» had
  been closed on 11-04 by quoting the name. The third, «Баланс» (`49cb899`): the staff's t3 at 1 🧱 (54 🪙); the forest pie at
  10 HP, alone (the owner's picks); the arena riposte's level gap LEFT AS IS (the owner, after the measurement). The test-walk
  changes (`a8ac404`): the carol at the window, the deer without a fight, winter's fire and sled at 1/100, Settings on the
  square, no place buttons on the road. The fourth, the name rules (`714cb02`, `spec-names.md`): ' - _ . between letters, Latin
  diacritics, an emoji at each end, unique nicknames, the same rule for guild names (which also closes «/menu» founding a guild),
  `/rename`, the refusal naming what is allowed, and `ILIKE`'s `%` and `_` escaped in the guild and invite lookups. The fifth,
  the old chat buttons (`a0dc205`, the block above): registration's buttons at their own step only, no spinning old buttons,
  the workshop and kitchen cards behind their rooms' tiers, five yeses stamped; the 11-12 «estate buttons during an expedition»
  moot by the code; the holiday prizes all collected (a Pi read). The sixth, unique nicknames held by the database
  (`AddNicknameKey`, `38fdea0`; rehearsed 12-06). The seventh, the move's decided parts (`4485a5a`, `4e5312e`) and the wipe on its
  branch (`b709cd6`). «Новачки» answered: all three left as is.
- **After the release:** the zlatnyk wagon, class sets, the inviters' leaderboard, Telegram's affiliate programme, the event
  drops, repair for hides, the Master's «Відновити»; the event's finale thresholds and prizes (before 6.01);
  «Принесено» undercount, the stale fortune button (the trader's «❌ Скасувати» and the two questions done 12-08); an invalid flag pair
  (🇫🇺) in a name reads as letters on some clients; the bag's upgrade card opens behind no room gate (nothing is spent: its own
  steps start at T3);
  **a week after 14.12: read who stands on decree #15 «Камінь і залізо»** (the owner, 12-06; a change then is a migration);
  the monochrome icons, level-name descriptions, t6–t9 weapon descriptions, the emblem, the class-change banner's gender,
  Defend's silent lines; `HealingService.tick`'s test, `is_persistent`, the capital square's
  re-send, the `treasury` rename, the spark's validator ceiling, the Master and a piece at 1/1.

**Re-read 2026-12-08 (the owner: «Продивись, що за останні 3 місяці … я залишав "на потім" і так до цього не повернувся»)** — every prompt since 09-08 and
every quiz answer since early November, each item then checked in the code. Put off in the owner's own words and MISSING from the 12-06 list
(none is asked for now; big ones after the release, each moves the balance):
- the arena's special defence («спецзахист додамо пізніше», 10-03) — as a class upgrade of Defend, auto-memory `project-arena-technique-cycle`;
- «Тінь лісу» («повернемось, коли будемо перероблювати всі прийоми», 10-27; first 09-09);
- more estate levels («корисних рівнів маєтку скоро буде більше, ми зробимо це пізніше», 10-02) — still 7;
- more beasts («Я буду додавати більше звірів потім», 10-13) — still 14 on the trail;
- the two decrees cut on 09-21 («запам'ятай на майбутнє»): «Не в лахмітті» (no item fills the off-hand or the accessories) and «Серед своїх» (a guild);
- seasonal leaderboards (09-12); a use for 🐾 Кіготь (11-05: the other four trophies went into tinctures; since 12-23 the fortune teller buys it at 14 🪙).
**Shown the same day, NOT answered — build none of it unasked:** decrees #1 and #2 as one (23 of the 54 players in `king_progress` on 12-06 stood on them; #2's
five beasts count only from #1's report at the palace, so a newcomer rides to town twice — `MainController`'s comment «turned in there in one
visit» is wrong about #2); the guild's founding level (30; the last decree, level 25, was reached by 3 of 54 in two months, and the wipe takes the guild that
exists); «виграйте герць» counting a duel played, not won (#34: two players on it for 21 days on average); zlatnyks to the testers
before the wipe (`WipeForTheMove` carries them) — **PAID 2026-12-16** by the owner's own table, 460 🟡 (auto-memory `project-tester-rewards-2026-12`); a daily copy of the database off the Pi; a weekly task of the King's (7 stood on #30, level 13).

**The invite-a-friend programme (2026-12-05, built, `spec-referrals.md`) — what is owed before it opens:**
- [x] **The commit** — 2026-12-05: `4d8dc47`, after the audit (spec §7.8–12), and the records after it.
- [x] **Set 12-06 to 14.12 20:00 (`4485a5a`). `referrals.json` → `opensAt` set to the wipe's exact moment** — it holds 18.12 12:00 (the event's opening) as a
      placeholder; an account that first writes to the bot between the wipe and `opensAt` is never counted. A `/reload` moves it.
- [ ] **The test-bot walk** ("Walk list", the 2026-12-05 block).
- [x] (`WipeForTheMove`, 12-06, rehearsed: `referral_codes` kept) The next wipe's migration keeps `referral_codes` (it is in `WipeForRebalance.preserved`) and takes `referrals` and
      `referral_rewards` (in `playerTables`).

**Zlatnyks for Telegram Stars (2026-12-04, built, `spec-stars.md`) — what is owed before it ships** (the owner's pick: a deploy of its own
BEFORE the wipe, carrying the Christmas event's code closed by its dates):
- [x] **The commit** — 2026-12-04: `80b257e`, after the audit (spec §6.10–14), and the records after it.
- [ ] **The test-bot walk** ("Walk list", the 2026-12-04 block) — the first real payment, and a refund.
- [x] **The event's three migrations rehearsed against a v34 database** — done 12-06 with all eight (the required tier's rehearsal);
      normal play walked on the test bot is part of the ONE big walk.
- [x] **Built 12-06 as `WipeForTheMove`** (branch `wipe-2026-12-14`, rehearsed). **The wipe** (designed with the event): it must copy `telegram_id, zlatnyks` of every row above 0 into `zlatnyk_carryover` in the
      same transaction BEFORE its truncate (`spec-stars.md` §4.8); `StarShopService.claimCarryover` already runs at registration's end.
      **Only that migration, never a hand truncate in DBeaver** (the owner, 2026-12-04: keep for the future): a manual wipe copies
      nothing — hand-credited zlatnyks are lost, and the ledger shows what was bought, not what was spent. Rehearse it on a copy of the
      database before the deploy.
- [x] **Answered 12-06** (closure: 30 days' notice, no refund — point 3 names the exception; 18+ only; `termsVersion` 2). **Asked of nobody yet:** the terms say nothing of what happens to zlatnyks if the game closes, or of an age limit (§5.2) — the owner's.

**The Christmas event «Зимові знамення» (2026-12-03, built; audited and committed 2026-12-04 as `28603e4`) — what is owed before it ships** (part 1 before Fri 18.12
12:00, part 2 before Thu 24.12 17:00; one deploy of both before 18.12 also works):
- [x] **The commit** — 2026-12-04: `28603e4` (the event, with the audit's seven fixes, part 2 §4.11–16), the records after it.
- [ ] **Before the test-bot walk: `deer_day`** — the audit added `exploration_state.deer_day` to `CreateEventHolidayTables` itself, which is
      safe only because that migration has never run anywhere. If `roi_test` has it in `_fluent_migrations` (it should not — nothing of the
      event has run), the column needs a migration of its own, or every walk query fails.
- [ ] **The test-bot walk** ("Walk list", the 2026-12-03 block; ask before starting the bot), the times moved to "now" in a working copy only.
- [x] **Done 12-06 with the deploy's eight migrations. A scratch-Postgres rehearsal** of `CreateEventCubs`, `AddCubToExplorationState` and `CreateEventHolidayTables` (auto-memory
      `reference-deploy-rehearsal`).
- [x] **The owner's EIGHT pictures — ALL IN 12-06** (live since the 2026-12-15 move; 12-06: the cub's four and four scenes — `event-christmas-2026.md` §10 lists each file, what it
      shows and the format, ~1280 × 850 JPEG): `cub_blind|cub_pup|cub_teen|cub_wolf.jpg` (the card keeps the house's picture until
      then), and `cub_find.jpg`, `deer.jpg`, `deer_bow.jpg`, `farewell_deer.jpg` — **their slots built 12-06** (live since the 2026-12-15 move; with no file the scene is text, as
      before). The farewell's shows only when the deer takes the wolf. The captions are measured (the longest
      ~220 UTF-16 units). The first stage is LITTLE, not blind (the owner, 12-06): В3, В4, В10, В12 re-worded by quiz; the teen's and the wolf's card lines too, to fit their pictures.
- [ ] **The finale's 🌟 thresholds and prizes** — the owner's numbers (never propose them); a prize mechanism is still to build before 6.01
      (the farewell shows the total only).
- [x] **The event's display name** — **«Зимові знамення»**, the owner's pick of five (2026-12-06); «Три знаки зими» was the working
      name. No game string carries it (the announcements and the ads do); the id `christmas_2026` stays.
- [ ] **The English copy** — a working translation, not approved (136 lines; the 12-06 ones shown to the owner, no remark; optional).
- [x] **The owner's look at the copy the build changed — DONE 12-06, everything KEPT as built** (quizzed with previews; for the three
      new lines alternatives were offered and he kept the built ones) (`event-christmas-2026-part2.md` §4, `event-christmas-2026.md` §9): the estate's
      name after «маєтку» (a typed name cannot be declined); К12's accusative «звеличує 🪚 Лісопилку»; the new lines «На сьогодні це була
      остання колядка.», «🌟 Світло: +N», «🌟 За свята ви зібрали світла: N.»; the gift's «×1» «×5» «Усі (N)».
- [ ] **Small things the 12-04 audit left for the owner** (none blocks the deploy; ask before building any):
  - **done 2026-12-08 (the one-open-question rule):** the carols' nick search («🔎 За ніком») never expires: a number typed later for the
    trader's «Скільки?» is read as a nick once («Засвіченого вікна з таким ніком немає»), and the next number works;
  - three numbers are typed into the copy while the data owns them — «Сьогодні ви вже колядували тричі» (`carolerDailyCarols`), «Ділянка
    підросте на 2 години» (`bonusHours`), «3 порції» (`bowlPortions`): a `/reload` that changes one leaves the words behind;
  - `CreateEventHolidayTables` makes seven schema changes without `database.transaction` (DDL only, like every Create migration here; a
    failure halfway would stop the next boots at «already exists»);
  - database errors in the carol and cub taps throw before the tap is answered (the button spins; the house-wide shape);
  - a turn-back that loses to the carol's arrival before the road back exists shows the main menu instead of the road (the road back
    comes a moment later and arrives as usual); a carol landing in the ≤ 60 s before the farewell's sweep is paid by that sweep.

**Known open defects — to fix AFTER the plot-levels deploy (the owner, 2026-11-29: «Усі відомі дефекти які відкриті, запиши
в туду, буду їх виправляти після деплою патчу»).** Collected from the reviews of 11-12, 11-16, 11-22 and 11-23 by a re-check of the
13 unpushed commits (`bb1d339` … `9510352`): everything picked for the deploy is fixed in the code, and the tree is green (build, 688
tests, `validate --strict`, `simulate --strict`, the digest as Next action 00 expects). None of these blocks the deploy, and none is
to be built before it. The detail stays in the blocks named:
- [x] **A double tap on «🔥 Виплавити» and «🔥 ×5» smelts twice** — **Done 2026-12-05** (LIVE since the 2026-12-15 move): the single craft and «×5» carry what the card counted (`CraftMath.covered`), for the furnace, the kitchen and the workshop alike; the walk is the 2026-12-05 night block. Was: `craft:<id>` and `craft:n:<id>:<preset>` carry no stamp
      (`EstateController.swift` `recipeDetailKeyboard`); «×5» repeats while 6+ can be smelted (`CraftMath.offer`); only «Усі (N)»
      is safe, its N on the button. Nothing is lost (the ore becomes iron), but it can smelt the ore a taken «Ковальська руда»
      waits for. The kitchen's single cook and «🍳 ×5» are the same two callbacks (live since 11-04). Shape: the button carries what the card
      saw, a mismatch redraws the card. The 11-16 block below.
- [x] **Four live paid buttons still pay twice** — **Done 2026-12-05** (LIVE since the 2026-12-15 move): the Master's buy and the tavern's dish carry the balance, the tincture what the card counted, the roll the round count, the weapon and the bag the tier. Was: the Master's armour (`master:buyok:`), a tincture (`tincture:brew:`), a tavern
      dish (`tavern:food:buy:`), a tavern roll (`tavern:roll:`); materials only, same shape: `weapon:upgrade:confirm`,
      `bag:upgrade:confirm`. Each delivers what it charged for. Shape: a yes that carries the balance it saw. The 11-08 block
      below, auto-memory `project-double-tap-audit`.
- [x] **Done 2026-12-08 (LIVE since the 2026-12-15 move), with its four twins** — the market's, the trade's, the guild's and the warehouse's (`TGControllerBase.cancelQuestion`: the
      TAPPED question goes, and the bot stops waiting only for that one). Was: **«❌ Скасувати» on an older trader question deletes the newer one** — `cancelTraderBulkPrompt`
      (`CapitalController.swift`) takes the pending transfer without comparing its `promptMessageId` with the tapped message,
      so the question the trader is waiting on goes and the tapped one stays. Older than «Продати всі» (found in its 11-23
      review). Shape: take the pending only when it is the tapped message, otherwise delete the tapped message alone.
- [x] **The fortune screen still offers «🔮 Тягнути карту» after a draw** — **Done 2026-12-05 (LIVE since the 2026-12-15 move):** a draw, the second card and «not enough silver» redraw the tapped screen too. Was: the reveal is a new message and `handleFortuneDraw`
      redraws the tapped screen only on the cooldown, which invited the second tap of 11-22. Redraw it on a success and on «not
      enough silver» too. The 11-22 tarot block below.
- [x] **Three more photos lose their message when Telegram refuses the picture** — **Done 2026-12-05** (LIVE since the 2026-12-15 move): `sendCachedPhoto` sends the text alone on any failure but a 403 (`[PHOTO]` in the log), the tarot's own fallback folded into it; the 22 cards are 1280-px JPEGs. Was: the tarot's defect: the road card
      (`CapitalController.sendRoadCard`, after `TravelService.start`), the arrival's welcome (`CapitalController.sendWelcome`,
      a failure only logged) and the holiday manor's entrance (`ExplorationController+Manor`). The option: the text fallback
      inside `sendCachedPhoto` itself, leaving a 403 (a blocked player) alone. With it, the 22 tarot PNGs of 3.0–3.5 MB.
      The 11-22 tarot block below.
- [x] **The arena's riposte ignores the level gap** — **CLOSED 2026-12-05: left as is, the owner's pick** (measured 12-05 over 20,000 duels a pairing, full kits, random choosers, the weaker side's wins warrior / archer /
mage: L10 v L13 9.5 / 16 / 16% (5 / 11 / 12% with the gap on the riposte), L10 v L15 1.7 / 5 / 5% (0.3 / 2 / 2%), L20 v L23
15 / 21 / 21% (9 / 15 / 16%)); the riposte stays the weaker side's chance, and a challenge must be accepted. Was: `CombatMath.chipDamage` (`Modules/ROISim/CombatMath.swift`) has no
      `levelDiffMultiplier` and no crit, while the attack has both. Measured: the weaker side wins 7.0% (warrior) / 15.0% (mage)
      three levels down, ≤ 0.1% ten down. The older gap under it: a challenge pairs any two levels. The 11-16 block below.
- [ ] **Old chat buttons after the deploy** — an old ingot card's «🔨 Створити» takes 2 🪵 it never listed; an old mine build card
      builds a «Каменярня» at level 1. Both harmless; watch whether a player notices.
- [ ] **`HealingService.tick` has no test** — `HealingMath` is covered (`HealingMathTests`), but a revert of `tick`'s one line
      (`last + clockAdvance` back to `now`) passes every test: Fluent is not in the test target.
- [x] **Moot by the code, 2026-12-06** (the old-buttons read: `showEstate` refuses while any `exploration_state` row stands, so
      the router is never `estate` during a walk; still worth one tap on the test bot). **Check first: old estate buttons during an expedition** (the 11-12 review: «still act during an expedition, as the build
      and the craft do»; recorded only in `.memory/sessions.md`). On a read of the routing on 11-29 it looks moot: an expedition
      moves the player off the `estate` router (to `exploration` or `main`), `EstateController` is the only reader of
      `estate:` / `craft:` callbacks, and `MainController` deletes what it does not claim. Not tried in Telegram: walk it once on
      the test bot (a workshop card in chat, start a 🏕 run, tap «🔥 Виплавити») before closing it.

**«💰 Продати всі» at the trader (2026-11-23, a player's ask; decided by quiz, built, LIVE since 11-29 17:10):** on the quantity question
«Скільки «Шкура» продати?», above «❌ Скасувати»: «💰 Продати всі (12) · 🪙 36» (the owner's label; asked to drop the «—» of
the first draft, the owner picked « · »).
«All» is the bag plus the wagon in town, what `TraderService.sell` can take — and then the label names both, «💰 Продати
всі (🎒 4 · 🫏 100) · 🪙 104» (asked after the build, on a side note that the quiz had not; the owner's pick over one number,
the bag only and two buttons); the button carries the count
(`trader:sellall:<item>:<N>`, ≤ 40 bytes), so a double tap or a stock that moved sells nothing: the open question is redrawn
with the new count (or removed, the list redrawn, when nothing is left); an older question, or one a restart forgot, is
removed. Shown even when a taken job waits for the item — the warning stands right above it (the
owner's pick); the trader only, not the Базар (the owner's pick). Works after a restart without the pending question, then
without redrawing the list. The typed number still works; the invalid-number redraw keeps the button AND the job warning
(the review of 11-23 found the redraw dropped the warning, older than this change, and the button would have stood bare). Walk: 12 hides → the
button reads «(12) · 🪙 36», a tap sells them, «✅ Шкура ×12 — продано за 🪙 36», the list redrawn; tap it twice fast — one
sale; open a question, sell a few by typing in a second one, then tap the first one's button — it is taken away; drink or
sell one unit while a question is open, then tap its button — it redraws with the new count; type a word into a question
with «Постачання шкур» taken — the redraw keeps the ⚠️ line above the button; with
«Постачання шкур» taken the warning stands above the button; with the wagon in town and a load on it the label reads «(🎒 4 ·
🫏 100)» (or «(🫏 100)» with the bag empty) and a tap empties both.

**The rest's timer in the profile (2026-11-22, the players' ask; decided by quiz, built, LIVE since 11-29 17:10):** «❤️ Здоров'я: 52/194 ·
відновиться за 8хв» on the profile's HP line, in whole minutes rounded up (the owner: no «повне», no seconds), only at the estate
and only while short — nothing away from it (the owner's pick), the profile only (not the estate's screen). With it, the rest no
longer throws its fraction away: a paying tick moves the clock by what the HP cost (`HealingMath`), so a 194-HP warrior from 52
fills in 7 min 20 s at any rhythm of taps — it took 7½–8½ min left alone and up to 1.94 times the formula tapping (every 3 s).
`HealingMathTests` (8), the carry mutation-checked (the old reset fails five assertions in three tests). Walk: at the estate after a fight, the line reads «відновиться
за N хв» and N falls by one a minute; at full, in town, on the road and in the forest the line is bare; «Ви повністю
відпочили» arrives within a minute of the profile's moment.

**From the 2026-11-22 tarot report** (players: «карта довго дістається», no message saying which card, the effect in the
profile). Telegram answered `400 IMAGE_PROCESS_FAILED` to the reveal's photo three times that day, after the draw was
written. Fixed in code (`renderFortuneReveal` falls back to text; the cooldown tap redraws the fortune screen); open:
- **Done 2026-12-05 (the owner's pick, LIVE since the 2026-12-15 move):** 1280-px JPEGs at q82, 0.39–0.57 MB, 10 MB in all. **The 22 card pictures are 3.0–3.5 MB PNGs (69 MiB)** — every other picture in `Assets/capital` is 150–260 KB. The file_id
  cache is in memory, so after every restart (seven boots 11-17 → 11-22) each card's first draw uploads 3.3 MB from the
  Pi: the "slow card". Scaled to 1280 on the long side (Telegram's own largest size; most cards are 941×1672, ten a few
  pixels off, the Tower and the Star about 1040×1510) as JPEG q80 they read 0.38–0.56 MB, depending on the encoder. A swap of
  the owner's art (and `FortuneCatalog.assetPath`'s `.png`) — asked and done 2026-12-05.
- **Done 2026-12-05 (LIVE since the 2026-12-15 move), inside `sendCachedPhoto`.** **The same defect at other photos** (the 11-22 review): a write, then a `sendCachedPhoto` as the only receipt and keyboard —
  the road card after `TravelService.start` (`CapitalController.sendRoadCard`), the arrival's welcome (`sendWelcome`, called
  from `TravelService`, a failure only logged), the holiday manor's entrance (`ExplorationController+Manor`); lower risk, the
  estate's and registration's photos (a tap repairs them). The fallback could live in `sendCachedPhoto` itself, which already
  sends text for a MISSING asset (and `editScreen(_:art:)` already redraws without a refused picture) — one implementation
  instead of the tarot's own; it would need to leave a 403 (a blocked player) alone. Not asked.
- **Done 2026-12-05 (LIVE since the 2026-12-15 move).** **The fortune screen after a draw still offers «🔮 Тягнути карту»** (the reveal is a new message), which invited the second
  tap; redrawing the tapped screen on a success and on «not enough silver» would close it (the review's suggestion). Not asked.
- Persisting `PhotoCache`'s file_ids across restarts would end the re-uploads for every picture — not asked.

**From the 2026-11-16 pre-deploy review — proposed on 2026-11-22 to leave as they are (the review's advice); the owner
was not quizzed on these, so each is still open (`king.md` §6.10):**
- **CLOSED 2026-12-05 — left as is (the owner's pick, after a fresh measurement: the "Known open defects" block).** **The arena's riposte ignores the level gap** (`CombatMath.chipDamage` has no `levelDiffMultiplier`, no crit). Measured
  11-16 in a temporary probe: the weaker side now wins 7.0% (warrior) / 15.0% (mage) three levels down, ≤ 0.1% ten down
  — the stronger still wins ≥ 85%. The real gap is older: a challenge pairs any two levels.
- **Done 2026-12-05 (LIVE since the 2026-12-15 move).** **A double tap on the single «🔥 Виплавити» and on «🔥 ×5» smelts twice** (`craft:<id>` has no stamp; «×5» repeats
  while 6+ can be smelted; «Усі (N)» is safe). Nothing is lost — the ore becomes iron. Fix with the other open double
  taps (`project-double-tap-audit`).
- **Old chat buttons** after the deploy: an old ingot card's «🔨 Створити» takes 2 🪵 it never listed; an old mine build
  card builds a «Каменярня» at level 1. Both harmless.
- **«Камінь і залізо» (L5) asks 8 🟤 before «Добра земля» (L6).** (12-06: left as is before the wipe, the owner — read #15 a week
  after 14.12.) On it the estate is T2 — the hazel and one built plot;
  a Рудня makes 6 🟤 in 5 h, the forest ~0.76 🟤 a walk to km 10. Read how many stand on it (#15, index 14) a week after the deploy.

**From the 2026-11-22 session — the Pi's reboots (likely power cuts — not confirmed):** seven boots from 11-17 to 11-22
(one every week or two before). The Pi boots on `fake-hwclock`'s last saved time (every boot in `last` reads «:17»), so
it starts hours behind and NTP steps the clock forward; the three
`[WATCHDOG]` lines of 11-17 / 11-18 / 11-21 («11975s», «13392s», «5360s») were those steps on `Date()`, not freezes —
each followed by pm2 restarting a healthy bot within 6 s (fixed in code, live since 11-29 17:10). A battery for the RTC would fix the clock itself.
The bot also crash-loops on DNS until the network is up after a boot (`ROI-error.log`); pm2 rides it out.

**From the 2026-11-13 session (the forest's ore, «км»):**
- **A compiler warning older than this work:** `Tests/ROIContentTests/BudgetTests.swift:169` interpolates an Optional into an
  assertion message («string interpolation produces a debug description for an optional value»). It shows in every clean build;
  not fixed unasked.

**From the 2026-11-11 session (plot levels, `spec-progression.md` §9.11) — the owner: «Все що не вирішено також буде додано в наступній сесії»:**
- ~~**The iron ingot joins the furnace's screen** (10 🔩 → 1 🔳, today in the workshop's list); «🔥 Піч» then opens a list.~~
  Settled on 2026-11-12, another way: no furnace screen, the smelt and the ingot (10 🔩 + 2 🪵) on the workshop's list, the
  trader buying ingots only, at 120 🪙.
- ~~**What stands on the plots at the restart**~~ — decided 2026-11-12, «Розіслати /news»: some hours before the restart a `/news` asks
  everyone to harvest every plot; what still stands is cut to level 1 (`spec-progression.md` §9.2.20). No migration.
- ~~**«Оптовий день»** (sell 300 🪙 in a day; 49 of 53 finished in the week to 11-08): two full mines today, five full level-6 mines or
  lumberyards, or twenty level-1 mines, after. Keep it, or lower the target.~~ Decided 2026-11-14: 150 🪙 for 15 🪙 authored — the
  King's decrees' Phase 3 (`content/spec/king.md` §6), not built.
- ~~**«Ковальська руда»** (the Master's job, 8 🔩) could ask for ore — which the forest yields too since 2026-11-13.~~ Decided
  2026-11-14: 8 🟤 from player level 5, 23 🪙 + 20 XP authored — the same Phase 3, not built.
- ~~**The forest's iron**~~ — decided 2026-11-13: the forest yields ore in iron's place, 2–4 a find, and before the workshop iron is
  only bought — from the trader or at the Базар (`spec-bestiary.md` §13.6, `spec-progression.md` §9.2.21–22).
- **The monochrome icons** — «Не зараз» (11-11): ⛏ 🗡 🍽 🕯 in the data and 50+ text-default symbols in the copy lack U+FE0F.
- **A description per level name**, beyond the mine's and the lumberyard's rewritten ones.
- **Boards in the mid-game** (measured 11-11, not a decision): at estate T5–T6 with ONE lumberyard the furnace and the steps leave
  24–45 🪵 a day for dishes (63–74 today); a second lumberyard by T5 fixes it. Nothing in the game says so.

**From the 2026-11-08 session (the wagon):**
- **A separate zlatnyk wagon that rides faster** (the owner, 2026-11-09: «Потім буде окремий, донатний віз, який йде швидше»): not designed, build
  nothing until asked. Under 2 minutes it needs its own rule, because `stable.wagon_faster_than_road` refuses any wagon faster than the road.
- **Done 2026-12-05 (LIVE since the 2026-12-15 move), the materials-only ones too.** **Four live paid buttons can still pay twice** (the owner took the three worst first, 2026-11-09): the Master's armour (`master:buyok:`), a tincture (`tincture:brew:`), a tavern dish (`tavern:food:buy:`), a tavern roll (`tavern:roll:`). Each delivers what it charged for. The shape to use is a yes that carries the balance it saw. Materials only, same shape, not read in detail: `weapon:upgrade:confirm`, `bag:upgrade:confirm`, and the crafts — `craft:` and the batches `craft:n:` / `craft:all:`, the kitchen's and since 2026-11-12 the smelt's (the audit: a double tap on «🔥 ×5» smelts ten while the ore lasts; every iron is paid for, nothing is lost).
- **Trips are recorded nowhere**, so what a day's or a week's hire of the Rysak saves is unmeasured (`spec-horse.md` §5).
- **Gear on the wagon is read by no place in town** (the build's own limit, spec §3.4): the Master's repair and enchant and a trade's
  gear name the bag's rows. Offer, if a player asks, the Master reading wagon copies too.
- **The capital's other puts stay bag-only**: the Master's armour shop, the tavern's dishes, the fortune teller's brew and the King's
  food reward add to the bag alone — the spec listed the trader, the Базар, the guild vault and a trade as the places that spill onto
  the wagon, and the owner's «можна все» was about loading.

**From the 2026-11-07 session:**
- **The plants thinned the Fool's +20% loot** — found while pricing the tinctures, not decided. `lootChanceMultiplier` takes
  its rise from `nothing` and is capped by it, and `spec-bestiary.md` §16 cut `nothing` 5 → 2 and 8 → 5: under the card a fresh
  km's loot is 50 (+4%, was 53, +10%), a second visit's 38 (+15%, was 40, +21%). A third visit and the 🏕 run are unchanged.
  A loot-raising tincture would hit the same cap, so none was offered.
- **The tinctures left open** (`spec-tinctures.md` §5): 🐾 Кіготь has no recipe; the wormwood's card promises appetite and a cure for a poison the game does not have. A holiday's gate still lists the bag under the ward (`deathPreview`),
  harmless until a holiday is scheduled.
- **A dead key:** `capital.location.fortune.body` («Тьмяний намет… у планах») is read by no screen, in either locale. Left alone, a
  mention written there reaches nobody; deleting it is one line each if the owner wants it gone.
- **A 🏕 governor plans at the full step cost** under Міцна настоянка and the Chariot alike (`walkCost`), so he eats and turns earlier
  than he must. On the safe side; asking the charged cost instead would change a live card's behaviour, so it was not done unasked.
- **Ideas for future events** (the owner, 2026-11-07: the four extra drops offered on 11-05, kept for holidays, not for the forest's
  everyday loot): foam of the Blight from every rabid creature, the wild bear's fat, sinew from the big wild grazers, rare second
  trophies (the eagle's talon, the viper's shed skin). Nothing built; `spec-bestiary.md` §15.2.

**From the 2026-11-03 → 11-04 sessions:**
- **Cheaper Vigor — computed, then PUT OFF by the owner** («Поки відкладемо це», 11-04, before answering which to
  build). The owner's variant: step 1, attack 1, flee 2 (the mage's +2 gone), every technique 2, the autobattle round 1
  (parity with the attack). Measured on scratch copies, nothing changed in the tree: an L1 walk to km 5 and back 45 → 27
  Vigor, L10–14 to km 10 89 → 47; `simulate`'s pace 136–151 → 68–76 days (`pace.too_fast` fires for the mage at 68),
  taps a day ~800 → ~1,360, and `opening.shallow_is_bankrupt` goes (km 1 −286 → +47). **The finding to carry: at a
  step of 1 the walk pays for itself in finds** — a km entered a third time has no fights and finds on 23% of steps,
  ≈0.84 Vigor raw / ≈1.2 cooked per step, so pacing over cleared ground refills the pool (the trickle Phase 8E
  removed); the offered fix was that tier's find rate 23% → 10%. The step-2 alternative (fights cheap only): 45 → 36,
  89 → 66, 82–89 days, the opening still −106 at km 1. Also: with base costs of 1 the Chariot's and the Hanged Man's
  ×0.5 rounds back to 1, so the cards would save nothing on a step or an attack. Full numbers: auto-memory
  `project-vigor-cost-variants`.
- **`simulate` still counts two taps per portion** («cook it, then eat it», `BalanceFormatter`'s pace), stale since the
  bag's «Зʼїсти всі (N)» (11-01) and the kitchen's «🍳 Усі (N)» (11-04): `taps/day` and `pace.food_taps_dominate`
  overstate the food loop. Not changed — the pace table's numbers sit in the spec blocks.

**From the 2026-11-01 session (past midnight):**
- ~~**Велесова ніч's prizes, handed out at the palace — decided, NOT built**~~ — BUILT 2026-11-01 on «Давай зробимо фінал
  івенту» (spec §4.8; the walk block «the prizes at the palace» above). The table in `events.json` agrees with the
  announcement's typed numbers (`EventTests.testShippedPrizesAreTheOwners`).
- ~~**The bag's item card — PAUSED mid-design**~~ — DESIGNED in full and **step 1 (the bag) BUILT** 2026-11-01, midday
  (the walk block «the bag's item card, step 1»; every decision in `.memory/sessions.md` → the 11-01 midday entry).
  **Step 2 (the trail bag) BUILT 2026-11-01, afternoon** (its walk block; `BagCard` is now the one card of both bags,
  and every unit it takes out is netted out of «Принесено» through `ExpeditionHaul.dropped`). **Step 3 (the warehouse)
  BUILT 2026-11-01, evening** (its walk block) — «✏️» in each row (the owner's pick: no «Куди?»), as decided:
  - **3 — the warehouse** (`EstateController`, `estate:wh:*`): one row per item «Name · 🎒N / 📦M»; the card «⬆️ На склад
    1 / Усі (N)», «⬇️ У сумку 1 / Усі (M)», «✏️ Інша кількість» (the typed prompt, the direction from the button — no
    «Куди?»); **no discard from the warehouse** («Ні, лише зі сумки»); «Усі» moves what fits and the banner names the
    rest, as «📦 Викласти все» does; gear: a row per copy ending in 🎒 or 📦 (the owner's pick over words), the bag's gear card with
    «🛡 Одягнути» + the move button — putting on from the warehouse SWAPS places: the worn piece lies down on the
    warehouse in its stead (armour only — the class weapon never reaches the warehouse). Stale warehouse buttons during
    an expedition must refuse, as the estate's door does.
  - Offered, not answered (so nothing built): hiding the empty «🧪 Настоянки» / «💎 Артефакти» categories — nobody can
    obtain either.
  - Found 11-01, told, not changed: a holiday's finale picks the reader's line by blood > 0, so a flask-holder who went
    into the manor and brought nothing reads «Цього разу ви до маєтку не ходили» — reword it before the next holiday. Found and told, nothing changed: «❌ Зняти» with a full bag takes the piece off anyway and the bag
    reads e.g. 26/25 — so it is today.

**From the 2026-10-30 session — AFTER THE HOLIDAY (the owner: «Цей баг запиши в туду лист після івенту»):**
- **«Принесено:» undercounted a walk — cause NOT found.** Ліліт (mage L5, tg `429654667`), 2026-10-30 21:46–21:47:
  left with an empty bag, found 🌰 ×2 (km 2, a step forward) and 🫐 ×2 (km 3, a step back) and 🪙 2 (km 2, back),
  ate one 🫐 from the trail bag at km 1 — the door said «🌰 Лісові горіхи × 1» and the silver, where the bag (right)
  held 🫐 ×1 and 🌰 ×2. Checked: the Pi runs `7ac11f0` (the haul code unchanged since); her four `fight_log` rows
  (21:47:01 / :07 / :13 / :22, km 1 / 3 / 4 / 1) match the screenshots' HP; the bot log is silent 21:45–21:49 (no
  error, no `[ROUTE]`); no second instance, no 409; no player holds two `exploration_state` rows; one `RouterStore`,
  and callbacks share the per-user chain. Her exact sequence replayed through `ExpeditionHaul` and its JSON gives
  «🫐 × 1, 🌰 × 2, 🪙 2» — so the live haul held numbers the code would not write, and the row is deleted at the door,
  so nothing is left to read. A second oddity on the same screenshots: the walk began at 🍖 0/125 «Голодні», the bag
  empty, and the first step showed 🍖 25/125 with NO hunger tick — equally unexplained, maybe the same cause.
  Offered and NOT picked (the owner asked to clarify, then parked it here): count «Принесено» from the bag itself —
  a snapshot of the bag in the haul at `begin`, the door lists what grew, the old count logged where it disagrees —
  or a log line only. A ready reply to the player was given: nothing was lost, only the list was wrong.

**From the 2026-10-29 session** — Велесова ніч (built, live since 2026-10-31 02:01 — `content/spec/event-veles-night.md`):
- **Reworked 2026-10-30** (spec §3, §4.2–4.5, §7): the reveal is told in the palace and the flask collected there
  («🩸 Взяти флягу»), «Велесовий гарбуз» on one step in ten, the owner's three pictures. Decided in the build and
  listed in §7, not asked: the story repeats until the flask is taken, the button works from anywhere while the manor
  is open, hunger before the pumpkin, the meal's «… повна» markers under it. The manor picture shows the approach
  while its screen speaks of the yard — told to the owner, not changed.
- **The English copy is unapproved** — written to the uk pattern («Veles's Night», «the clerk», «the Lower Town»).
- ~~**The top three's zlatnyks** are the owner's to credit in DBeaver after Sun 18:00~~ — *superseded 2026-11-01*: the
  prizes of spec §4.8 (🟡 100 / 60 / 40 among them), handed out at the palace — the 2026-11-01 block above.
- **Four small lines the flow needed were written, not approved** (the spec's §7): the entrance tapped away from
  km 5, the gate's question with an empty bag, the manor's death with an empty bag, and «7-ме місце».
- **The km lives in the copy as a word** («на п'ятому кілометрі»); moving `entranceKm` needs the copy and a restart.
- **After the holiday:** the blood board's tab shows only while a holiday is open (2026-11-02, the owner — it used to
  stay after the close); a next holiday is a new `events.json` row with its own `event.<id>.*` text — the finale
  promised «Наступна Велесова ніч — восени», but the owner does not plan this one again (11-02). The board's own words
  are this holiday's and sit in shared keys: «Кров для Короля», «Ви ще не заходили до маєтку Велеса»
  (`leaderboard.board.blood*`, `leaderboard.unranked.blood`) — a different holiday rewrites them.

**From the 2026-10-27 session** — the forest's Defend set by the owner's numbers (built, live since 2026-10-31 02:01;
`.memory/rebalance.md` → "The forest's Defend, set by numbers"):
- ~~**Step 2, stronger beasts**~~ — **DECIDED and built 2026-10-30**: A (№5–14 a level up), the shift kept at 6%, the
  lines keeping each creature's share of the contract (`spec-bestiary.md` §14). The 10-27 record, kept: **measured 2026-10-27 night, PARKED by the owner** («Всі ці розрахунки і відповіді
  запам'ятай, ми повернемось до них пізніше»). The owner's idea is to raise the beasts' levels, keeping the first ones
  («мобів перших рівнів не обов'язково піднімати»). Shown: A, +1 from the moose (№5); B, +1, then +2 from the wolf
  (№9); C, +2 from №5. All three keep the first four (the viper, the eagle, the boar, the fox), because raising the
  fox kills newcomers at km 9–13. A second question was the level shift for outgrown beasts (keep 6%, or 5% / 4%):
  82% of the week's fights are with №1–4, and no re-level from the moose touches them. Recommended: A, and 6%. The
  owner MARKED A and 6% in the dialog, but pressed «clarify» instead of submitting and then parked it. That is a
  leaning, not a decision: re-confirm it before building. Every table: `.memory/rebalance.md` → "Stronger beasts — step 2". Re-read the Pi before resuming: the
  numbers age.
- **Is the 90-minute 🏕 run a trap for newcomers?** — **ASKED 2026-12-06: left as is, the owner's pick** (no real data — reports
  are deleted on delivery and passive deaths are logged nowhere). (Raised 2026-10-30 in the stronger-beasts audit.) It turns at km 15 for everyone (`PassiveRoute`), and a model of the run — the autobattle never defends,
  home below 50% HP, the governor's meals and hunger left out — kills a level 1–5 player in 40–60% of runs already
  today, by the fox and the boar on the way back; a passive death takes the bag. Players L1–5 do send 90-minute runs
  (Catimperator L3 on 10-30, Leyfor L5 on 10-26, two L1s on 10-12). Read a few real reports first; the question for
  the owner is whether the picker should offer depth a newcomer can survive (`spec-bestiary.md` §14.5).
- **Shadow Veil's knife** is held at 15% by its own `specialDefense.shadowVeilChipFraction` — the owner: «До тіні
  лісу ми повернемось, коли будемо перероблювати всі прийоми». Revisit with the techniques.
- Raised in the 10-27 report, not asked: the three Defend lines kept their copy, so the archer's 45% knife still «черкає».

**From the 2026-10-24 session** — a plot costs materials (built, `spec-progression.md` §7, live since 2026-10-31 02:01);
found while building it, NOT raised with the owner yet — build nothing unasked:
- ~~**«%{type} закладена на слоті %{slot}» is feminine for every plot type**~~ — **FIXED 2026-10-31** on the owner's
  word («Виправ курник»): `estate.plot.alert.claimed.m` / `.f` read through `Lingo.localize(_:agreeingWith:locale:)`
  with `plot.type.<type>.gender`, as the ready notification does — «🐔 Курник закладений на слоті N.» Only `.m` and
  `.f` exist, like `plot.ready.notification`: no plot is `n` or `pl`; a new one that is needs its variant.
- ~~**No «📌 У нотатник» on the plot's build card.**~~ **BUILT 2026-11-01** — the owner asked for it («Треба
  додати можливість…»); see the walk block «the plot's «📌 У нотатник»».

**From the 2026-10-23 night session** — the clay price raised to 24 / 12 and «Мʼясо в глині» re-cut to
2 🥩 + 1 🥔 + 🧱 + 🪵 = 54 Vigor (built, `spec-bestiary.md` §13.5; it closes the clay price the forage session
postponed); raised in the same report, NOT answered — build nothing unasked:
- **Done 2026-12-05 (the owner's pick, LIVE since the 2026-12-15 move): 1 🧱, 54 🪙.** **The staff's t3 rung keeps its 3 🧱.** At 24 it costs 102 🪙 against the sword's 50 and the bow's 38 (the
  whole staff ladder is still the cheapest of the three, 7,390). «1 🧱 instead of 3» (54 🪙) was offered.

Asked to be recorded by the owner the same night, answering «Що таке "Серпанок тіні"?» — NOT decided,
build nothing unasked:
- **Done 2026-12-05 (LIVE since the 2026-12-15 move):** «Тінь лісу» everywhere (the owner's pick): the effect line and the activation's last sentence («Тінь не розвіється
  одразу»); en's effect line «Shadow Veil». **One effect, two names.** The archer's special defence is «🌑 Тінь лісу» on the button and «🌑 Серпанок
  тіні» on the fight card — `combat.effect.shadow_veil`, the dodge ×2 that lingers into the next round; the
  activation line ends «Серпанок не розвіється одразу».
- **Done 2026-12-05 (LIVE since the 2026-12-15 move):** `.one` / `.few` / `.many` in uk.json and `localize(_:count:)` at the four call sites. **Five uk lines print a number with an undeclined noun** — «раунд(ів)», «удар(ів)», «крок(ів)»:
  `combat.effect.shadow_veil`, `combat.effect.armor_split`, `exploration.outcome.encounter.won` and `.lost`
  (the passive report's fight lines), `exploration.passive.report.starvation`. The house rule is
  `lingo.localize(key, count:)` with `.one` / `.few` / `.many` (`CLAUDE.md` → Localization).

**From the 2026-10-23 archer session** — the archer's Defend renamed «💨 Ухилитися» (built); then asked,
NOT decided:
- **Done 2026-12-05 (the owner's pick, LIVE since the 2026-12-15 move): the pie alone at 10 HP** — level with the T4 roast, under the T5 stew; ⅜ for
  every dish (pie 12) and ⁵⁄₁₆ for every dish (pie 10) were shown and not picked; Vigor and the tavern price unchanged. **The forest pie at 12 HP instead of 8.** Every taught dish restores ¼ of its inputs' price in HP (the
  pie: 32 silver → 32 Vigor, 8 HP), and no validator checks it. Two shapes shown: the pie alone at 12 (it
  would out-heal the dearer T4 roast, 10, and T5 stew, 11), or every taught dish at ⅜ of the price (pancakes
  6, pie 12, roast 14, stew 16, clay-baked meat 20 — 19 before the 10-23 night re-cut — feast 27). Vigor
  and the tavern's price move in neither. The owner rejected the quiz to clarify; nothing was built.

**From the 2026-10-21 session** — the vanishing keyboard: the deleted banners and the estate's and the
bag's fallback fixed (A and B of the owner's quiz); raised in the same report, NOT picked — build none
unasked (auto-memory `project-reply-keyboard-lives-on-its-message`):
- **`is_persistent` on the reply keyboards** (variant C). None of the ten sets it, so a phone lets the
  keyboard be hidden behind the ⊞ icon. The trade-off: the player can no longer hide
  the buttons. Not seen for certain on the 10-20 screenshots.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move), variant D by another road: the per-user chain.** **`/menu` is handled twice** (variant D). `TGControllerBase.unmatched` passes only `["/buttons",
  "/help", "/settings"]`, and the SDK runs every matching handler, so `/menu` also reaches the
  screen: in Settings it races the move to the menu (the settings keyboard can land under the main
  router); an open prompt takes it as the answer («❌ не число» at the trader, market, trade, warehouse)
  — and **the guild's found-name prompt accepts «/menu» as a name and charges 500 silver** (3–24
  characters, no character rule); in a training fight `/menu` returns the non-training keyboard,
  whose flee button does nothing there (`CombatController` ~557) — the next attack or `/start` brings
  «🚪 Вийти» back, since every round re-sends the state-aware keyboard.
- **Done 2026-12-06 (`714cb02`, LIVE since the 2026-12-15 move): a guild name has no character rule** — the «/menu» case above and the HTML hole
  raised 10-17; `PlayerNameRules` is the shape. Founding now runs the player's name rule at the guild's own length, so «/menu»
  and «<» are refused before any silver is taken.

**From the 2026-10-20 session, later** — the hub's «👋 Вітаю» replaced; found in the same sweep, raised
and not changed:
- **The capital square re-sends itself on every return.** Back from the arena, the guild or the palace,
  `showCapital` → `renderWelcome` (`CapitalController`, ~line 346) posts the photo and «🏛 Столиця —
  серце королівства…» again. It is the square's own screen, as a street's is, so it may be by design;
  ask before touching it. The code calls it `welcome` (`capital.welcome`, `sendWelcome`), which is
  what made it look like a greeting.
- **`/help` was the template's — DONE 2026-12-06 (`79fe411`, LIVE since the 2026-12-15 move): the player's guide**, `content/spec/spec-help.md`.

**Found while building the guide (2026-12-06) — both FIXED the same night on the owner's word (`79fe411`, LIVE since the 2026-12-15 move):** `/settings` typed away from the
main menu showed Settings' keyboard and moved nobody, so its buttons did nothing (`TGControllerBase.openSettings` now); the tavern's
«Постав ставку» ×2 and the guild's «розпусти гільдію» say «ви».

**From the 2026-10-20 session** — the forest past km 49 built; found in the log on the way:
- **FIXED 2026-10-21 (the owner's A; live since 2026-10-23 22:46): the info button carries the row's id,
  and the handler reads the description at the row's tier (`EstateController.handleWarehouseInfo`).
  An item-id button left in chat answers when every copy the list shows shares one tier, and otherwise
  redraws the list. B — the bag's full gear card from the warehouse — offered, not picked.**
  **The warehouse's ℹ️ on a laddered weapon prints a raw key** — `item.gear.simple_bow.desc` (once in
  `ROI-out.log`, 10-19/20). The gear tab lists every unequipped piece with `estate:wh:info:<item id>`,
  and its handler (`EstateController`, ~line 1129) reads `item.descriptionKey` bare, while a ladder
  weapon has only `.desc.t1…t9`; the inventory and `ItemCard` already go through
  `ItemDisplay.descriptionKey(for:tier:)`. The button names the ITEM, so the fix needs the row's tier
  — a row-id button, as the deposit and withdraw beside it already carry. The forest bag's
  `explore:info:` (`ExplorationController` ~1090) reads the bare key too, but lists only food and
  potions, so no weapon reaches it. (First attributed to the forest bag in the report; the 10-20
  audit found it lists no gear.) The next bug on the list.
- **A dead handler is a way out of the forest.** `explore:passive:close` (`ExplorationController`,
  ~line 971) ends ANY expedition, an active one included, and sends the player home: no depth banked,
  no death wipe, no `beginResting`. Nothing has emitted that button since `ab374c6` (2026-04-23), so a
  public-test player cannot reach it — but a chat that still holds a pre-April passive report (the
  founding testers') can tap it from any km. Found in the 10-20 audit; raised, not asked. Two shapes:
  delete the handler, or end only a passive row in it.

**From the 2026-10-17 session** — the Telegram name in the welcome escaped:
- **Done 2026-12-06 (`714cb02`, LIVE since the 2026-12-15 move — the first shape, the name rule at founding):**
  **A guild name is checked for length only** (`GuildController.handleFoundNameInput`), so `<`, `>`
  or `&` in one makes Telegram refuse every HTML message that prints it — the welcome's defect again,
  for every member. One guild live, clean. Two shapes: hold it to `PlayerNameRules`' characters at
  founding, or escape it at every render through `TelegramHTML`. Raised, not asked.

**From the 2026-10-13 Defend session** — the mage's barrier spark built; the rest in discussion
(measurements: `.memory/rebalance.md` → "The forest's Defend, measured"):
- **«Звір замахується» — CLOSED, declined twice.** The proposal gave Defend a moment: on 20% of its turns
  the beast winds up (no blow that round), the next blow is ×2 without a crit, a Defend stops it; no
  wind-ups in the autobattle. Measured here: stop only (−20…−24% HP a fight for a player who reads it,
  +0.2…1.3 taps) and stop + a full answering blow (−31…−32%, no longer fights); the owner rejected the
  quiz to clarify and began with the barrier. Proposed again 2026-10-27 on the week's fights with a played
  sample; the owner: «Давай не придумувати нового, а просто змінювати показники», and the Defend was set by
  numbers instead (the 10-27 block above). Do not raise it again unasked.
- **Defend's lines say nothing about what it did** — after a Parry the beast's line is the same «б'є у
  відповідь. Ви втрачаєте N ОЗ»; no screen says what each Defend does. Raised, not asked. *(The archer's
  half is done 2026-10-23: the button became «💨 Ухилитися» and its line «💨 Ви пірнаєте вбік і черкаєте
  ножем — …», no longer the warrior's «Ви тримаєте удар…»; waits for a restart.)*
- **A validator ceiling on the barrier's spark** — the line it would guard moves with the cut: at 60% off
  it fell between a 20% and a 22.5% spark (`mageChipMultiplier` 0.67–0.75 at the old 0.3), and since
  2026-10-27, at 30% off, even a 40% spark never beats attacking — so a ceiling would have to read both
  halves. It is a doc comment and a `CLAUDE.md` sentence, not a rule. Could become a warning like
  `arena.duel_defend_loses`; offered, not built.

**From the 2026-10-11 evening sessions** — the apostrophe built (the expedition researched then is
built since 2026-10-12, above):
- **A lone unit sells on one tap — chosen knowingly.** Variant A drops the question that doubled as
  a confirmation, so a mis-tap on a lone 🔳 Залізний злиток sells it for 100 and it costs 200 to buy
  back. Shown before the choice; the «1» / «Усі (N)» buttons (B) are the alternative if it bites. (2026-11-22: the
  trader's quantity question gained «💰 Продати всі (N) · 🪙 M» on a player's ask — the lone unit still sells on one tap.)
- **Done 2026-12-08 (LIVE since the 2026-12-15 move).** **«❌ Скасувати» on an older trader question deletes the NEWER pending one**, not the one tapped
  (`cancelTraderBulkPrompt` deletes `pending.promptMessageId`); the tapped bubble stays. Older than «Продати всі», found by
  its review (2026-11-23). Not fixed — not asked.
- **Closed 2026-11-04 (found stale 12-05):** the prompts quote the name — «Скільки «Лісові горіхи» продати?». **The trader's prompt reads «Скільки Лісові горіхи продати?»** — the item name in the nominative
  where Ukrainian needs the genitive (`capital.trader.bulkN.sell_prompt` / `buy_prompt`). Offered
  to rephrase on 10-11, no answer; copy is the owner's.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** one open question a player — asking a new one takes the older out of the chat (`TGControllerBase.closeOpenQuestions`, all
  five kinds and the carols' search by nick). **Two open questions: the older one takes the number** (found 2026-10-12). In town a
  trader, market and trade question can be open at once, and the capital's `unmatched` checks them in
  a fixed order, so a number typed for one can answer another left open. One open question at a time
  (opening one closes the others) would close it.
- **Done 2026-12-06 (`714cb02`, LIVE since the 2026-12-15 move — the refusal lists what is allowed, apostrophe included):**
  **The refusal copy does not mention the apostrophe.** An apostrophe inside a word is allowed
  since 10-11 (`PlayerNameRules`), but `registration.*.invalid_chars` still reads «Лише літери,
  цифри та одиничні пробіли — без символів, емодзі чи розділових знаків.» — true of every name it
  refuses, silent about the apostrophe. Copy is the owner's: offered, not changed.
- **Done 2026-12-06 (`714cb02`, LIVE since the 2026-12-15 move — a nickname is looked up by `uniqueKey`, the `@username` and the guild-name `ILIKE`
  escape `%`, `_` and `\`):**
  **The guild invite's nickname lookup is an `ILIKE` on the typed text**, so `%` and `_` act as
  wildcards: typing «%» invites the first account the query returns. Latent (the invitee can
  decline); found while normalizing the apostrophe, not fixed.

**From the 2026-10-11 sessions** — raised while building the zlatnyks and the Chancellery, not built:
- **Rename the code's `treasury` to `chancellery`** (files, keys, `treasury.json`, the `treasury:`
  callbacks) — offered after the player-facing rename; no answer.
- **The class name is not feminized** in the class-change banner («Тепер ви — ⚔️ Лицар»), as in the
  profile («Дарина — Лицар») and at registration — noticed, not asked.
- ~~**Telegram sells digital goods for Stars only.** If players pay outside the bot specifically for
  zlatnyks, that rule is the risk; gifts and rewards are outside it. Raised as a caution, left with
  the owner.~~ CLOSED 2026-12-04: zlatnyks are sold for Stars inside the bot (`80b257e`, `spec-stars.md`); the
  donation contact on «💛 Допомога грі» earns nothing in the game.
- Declined that night. The guards are in `CLAUDE.md` and auto-memory
  `project-premium-currency-zlatnyk`:
  - for sale: a new name, a new estate name, the notebook 3 → 6, a supporter mark, a gender change
    (paid or free);
  - for crediting: a cached zlatnyk column, a `/zlatnyk` command;
  - for the class change: a weapon reset to tier 1, a free repair, any limit on how often.

**From the 2026-10-10 sessions** — raised while building the dispel and halving the repair, not
built:
- **Repairing at the estate's workshop for hides**, without the trip to the Master — raised, not
  quizzed. A design of its own: what a hide buys, whether the weapon goes too, and the shave.
- **A stale fortune button tapped off the capital deletes the fortune photo.**
  `MainController.onCallbackQuery` deletes any inline message it does not own, so a `fortune:*`
  button tapped from the estate, the forest or the arena removes the photo from chat history — true
  of every fortune button, before the dispel too. Offered as a separate fix; no answer.
- **The fight volume is far above the model** (observed, no change): the economy model counts ≈25
  kills a day, and newcomers' busiest days ran 105–350 fights. Every per-fight cost — wear, Vigor —
  was sized on the model (`.memory/rebalance.md` → "The repair, measured on live play").
- Declined that day (the guards: `CLAUDE.md` and the auto-memories `project-repair-cost-complaint`,
  `project-fortune-dispel-and-second-card`): a softer shave, restored maxima, «🔧 Полагодити все»
  and prices on the repair buttons; a re-roll, an unlimited ladder of paid cards, a second card after
  a card that ran out or a one-shot, and a dispel of a one-shot or of the second card.

**From the public test, 2026-10-07/08** — found answering players. On 2026-10-08 the owner
decided in three quizzes, and four changes were BUILT (`36e33af`, deployed 2026-10-09 01:30 —
the walk-list block on top): the hunger tick only on a step that begins at 0 Vigor, «Ви повністю
відпочили» for every rest that tops out, the road open at 0 Vigor, and the forest edge explaining
hunger (its food lines removed on 10-09, the owner's word). **The owner's rule from that evening: a question left unanswered
means nothing is built for it** — never fill one in with a default (auto-memory
`feedback-unanswered-means-nothing`).
- **DROPPED on 2026-10-11 by the owner — eating straight from the warehouse, and a hint under the
  estate-name prompt.** Both were chosen on 10-08 with their form left unanswered (the «🍴 Зʼїсти»
  button in the row of ⬆️/⬇️/✏️ or beside the name; «✍️ Напишіть назву у відповідь…» or «✍️ Надішліть
  назву звичайним повідомленням…»). On 10-11 both forms were asked again on live samples, skipped
  again, and the owner: «питання про кнопку на складі й рядок на кроці 6 можеш взагалі забути».
  **Do not raise either again.** What the Pi showed that evening (22:08), for the record: six players
  at the estate at 0 Vigor with no food in the bag and edible food in the warehouse; Iren still at
  step 6 since 10-07 18:35, the unnamed account at step 2 since 10-08 00:27.
- **A market lot is bought whole.** A 40-unit lot cannot be bought by a 25-unit starter bag even
  when empty. Offered on 2026-10-08 (a partial buy: as much as fits, the rest stays listed) and not
  chosen.
- **Starving is how the newcomers play** (observed 2026-10-08 22:20, no change): four active
  newcomers fought most of their fights at 0 Vigor (DIABLO 125 of 184), two with 54–75 Vigor of
  food in the bag. Walk out starving, fight at −25%, walk home, rest 10 minutes for free: free rest
  makes Vigor optional for them. A balance question for the owner, not raised as a change.
- **New players die at km 3–10 on level 1–3** (5 of 10 had died at least once by 21:19 on the first
  evening, 7 of 10 by midnight): the eagle at km 3–7 and the fox at km 9–10 kill healthy players;
  the km 1–2 deaths were players walking out starving on 3–5 HP. No change made; the ready answer
  for players is "stay within 2–3 km until level 3, never walk out at 0 Vigor".

**From the 2026-10-06 pre-deploy audit** of `8ae6772..HEAD` (`.memory/sessions.md`). Its four
fixes are `f2ae7ea`; these were found, verified and left:
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** both open at level 3 (the owner's quiz pick; `spec-economy.md`). **Two level-1 jobs need km 6 or deeper since tier 2.** `trader.hides` (10 hides) and
  `tavern.supplies` (6 raw meat) are `minLevel` 1. The boar, the first source of both, moved from
  km 2–11 to km 6–10, and the viper and the eagle drop nothing. Both jobs can still be done
  (deeper, or with silver at the trader) and dropped; raise their `minLevel` if a new player
  stalls on one.
- **FIXED 2026-10-11 (the owner's word, `37a0ebc`; live since 2026-10-13 18:54) — a broken piece counted toward
  its set** (since Phase 6). `EquipmentService.applyBonuses` counted worn rows whatever their
  durability, so a Forester set worn to 0 still granted +2 dodge, +2 DEF and +6 HP while every
  piece granted nothing. The set pass now skips a piece `isBroken` names — the test
  `contributedStats` uses.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** the list prints the wear («🦺 Жилет лісника 34/50 · +1→+2 ✅»); a broken piece may still be enchanted and its card says
  «💥 Зламано…» in the bag's own line (the owner's quiz pick over a refusal and over hiding it). **The enchant list names no row.** «🦺 Жилет лісника · +0→+1» is one button per piece. So:
  - two copies at one level are identical buttons;
  - wear is not shown;
  - a broken spare can be enchanted at full price;
  - the card and the banner print a gain that `contributedStats` withholds until the piece is
    repaired.

  The rule is "a gear list names ROWS", which the bag, the warehouse and the repair list keep.
- **The task notice can announce a task already on screen.** It fires on a delivery taken with
  the items in the bag, and on decree N+1 already complete when N is reported. Marking it in
  `QuestService.accept` and after `row.advance()` would silence both.
- **The armour's ladder would hit an enchanted weapon.** `EquipmentService.stats(ofItem:tier:
  enchantLevel:)` lifts any row with a level, measured from the ITEM's item level (1 for the class
  weapons), so a t9 sword at +5 would read ×4.6. No path writes a weapon's enchant: the Master has
  been armour-only since `4a13163`. A one-line guard (armour only) closes it. Before the deploy:
  `SELECT count(*) FROM inventory WHERE enchant_level > 0 AND item_id IN ('gear.rusty_sword',
  'gear.simple_bow','gear.wooden_staff')`, and the same over `warehouse`, should read 0.
- **The arena's four.**
  - **Done 2026-12-08 (LIVE since the 2026-12-15 move):** answered and stripped inside the arena, never handed to Main. An `arena:` datum no case claims recurses between `ArenaController` and `MainController` with
    no await between. Only five forms were ever emitted, so it is latent; acknowledge and return
    instead.
  - The accept-time refusals are written for the challenger and shown to the acceptor: a broke
    challenger reads as the acceptor's own balance.
  - A choice carries no round number, so a late or double tap commits the next round blind, and a
    choice landing after the 1 s sweep on the third miss forfeits; about 1 s of grace would help.
  - The sweeper's round push can land after a tap's own result (a stale fight keyboard, repaired
    by the next tap).
- **A fight in progress at the restart reads back with the new numbers.** HP above its new
  maximum (300/225), ATK and XP changed mid-fight, `fight_log.estate_level` written as if scaled.
  Once, at the deploy; ask the testers not to be in a fight.
- **The plain «✅ Доповісти Королю» double tap.** When the next decree is not complete, its refusal banner
  replaces the payout's (`postStatusBanner` deletes the previous one). The question's answer no
  longer can; this tap still does.
- **Copy for the owner to decide**, not unified unasked:
  - ~~`arena.locked` names «Тренувальний двір»~~ — read 2026-12-08: it says «на Тренувальному майданчику» already;
  - ONE weapon decree still says «Покращіть зброю» (`king.tempered_steel.desc`; read 2026-12-08), while the weapon's verb is
    «перекувати» and «✨ Покращити» is the armour's button at the Master;
  - English says "the Podil" next to the "Lower Town" button.
- **Decided, no change: the bag gates +4 and +5.** The Master draws hides from the bag alone,
  +4 / +5 cost 26 / 42 and the starter bag holds 25, so +4 needs bag tier 2 (estate T3) and +5
  bag tier 3 almost empty, or tier 4. The owner: «Просто лишити як є, гравець повинен
  здогадатись сам» — no hint on the card. Do not propose one again.

- **Armour above item level 1 has no ladder yet** (2026-10-06, `spec-items.md` §11.8). An
  enchant level budgets a piece at an ABSOLUTE item level (5 … 25), so a piece authored at item
  level 20 would gain nothing from +1…+4. The validator refuses such a piece
  (`master.enchant_level_changes_nothing`). The class sets have to decide how their ranks and the
  enchant share one axis before the first of them is authored (`.memory/class-sets-concept.md`).
- **The armour's ladder stops at +5, item level 25** (2026-10-06). That is where the authored
  band stops; the weapon runs to 40.
- **The enchant's price is its only gate, so wealth is power and it moves** (2026-10-06, the
  owner's call). Below about level 10 a level bought early beats the forest as it was solved:
  a set at +5 on a level-5 player pays 51% more XP per Vigor. The chosen prices keep a player
  who earns them from getting there, but a finished set — or the silver for one — can be handed
  to a new player. If it shows in play, the levers are the price or binding an enchanted piece
  to its owner. A duel between an enchanted fighter and a bare one was not measured either.
- **The Forester's flat set bonus now rots** (2026-10-06). It is 23% of the set as bought and
  5% of it at +5, as `spec-sets.md` §2's second table prints. The fix that spec already owes (a
  multiplier on the set's own members) has a second thing to decide: the validator's 25%
  ceiling reads the members' AUTHORED budget.
- **ANSWERED at the 2026-10-06 21:39 deploy — what the testers had enchanted.** анія +3/+2/+3/+4
  on her worn set, Володимир +1 on all four worn pieces, Nerif a +5 jerkin in the bag. The boot pass
  lifted анія's cached DEF 15 → 39 and Володимир's 14 → 21. (Before the deploy the read of the Pi's
  rows had been refused by the permission layer.) The query:
  `SELECT u.nickname, u.level, i.item_id, i.enchant_level FROM inventory i JOIN users u
  ON u.id = i.user_id WHERE i.enchant_level > 0` (and the same over `warehouse`).

- **Armour the Master does not sell is repaired as if it cost 30 🪙** (2026-10-05).
  `MasterCatalog.repairCost` prices from his listing and falls back to `?? 30`. Today every piece
  is his. The first set that is found rather than bought needs a repair price of its own: a
  price on the item, or a rule. The owner expects items outside any set.
- **A `/reload` leaves the cached gear bonuses stale** (2026-10-05). The boot pass
  (`EquipmentService.backfillGearBonuses`) re-derives them on a restart. A hot swap that moves an
  item's stats, a rung or a set bonus changes what worn rows grant under running sessions until
  each player's next fight. Running the same pass after an installed reload is cheap.
- **A piece that never wears gives nothing back at the workshop** (2026-10-05). Its starting
  durability is 0, and `SalvageMath` returns nothing for a start below 1. No such piece has a
  recipe today; the first one that does should salvage at the full share.

- [x] **The Devil doubles a defend** — RESOLVED 2026-12-22: the Devil is a 50% chance to spend twice, +50% on any price (`spec-vigor-chance.md`). Was (2026-10-04): Costs round half up, so ×1.5 turns a 1-Vigor defend
  into 2 (+100%, not +50%). The owner kept the rounding when the Chariot moved to ×0.5; a
  fractional carry (one column) or stochastic rounding would make every card exact
  (`.memory/rebalance.md` → "The tarot's Vigor multipliers, measured").
- **The tarot gives flat bonuses** (2026-10-04). ±5/±10 to ATK, DEF and the ratings is a lot at
  level 1 and almost nothing at 40 — exactly what `CLAUDE.md`'s "never a flat bonus" forbids for
  items and techniques. Raised in the first tarot review; the owner left it out of that pass.
- **The watchman evaluates every registered player each minute** (2026-10-04). The task-ready
  question runs `KingService.standing` and the open jobs' bag counts per player per sweep —
  trivial for the testers, a cost at the target roster. Restrict it to recently active players
  when the roster grows.
- **A one-shot that landed nothing reads «разова дія, вже отримано»** (2026-10-04). A Tower drawn
  with an empty purse clamps its loss to 0, and the fortune screen and the profile then say
  "already received" about nothing. Rare and harmless; the reveal shows the balance line instead.

- **Weapon rungs 10 and 11 (levels 45 and 50) wait for a level cap of 50** (2026-10-04,
  `spec-items.md` §9). The owner had the ladder computed to 50 and shipped 9 rungs to L40.
  Raising the cap is its own change: the Vigor pool, `simulate`'s 1–40 sweep, the specs, the
  budget's item levels and the decree chain all stop at 40 or earlier.
- **The tier-2 stat lines were solved against the old obtainable-kit share** (2026-10-04).
  `spec items`' obtainable column fell (L10 48% → 44%, L40 36% → 29%) when the weapon moved to
  the player level. The lines are frozen and were not re-solved; §9.7's probe measured the
  fights directly. Re-solve with the gear ladder, not before.
  **Since 2026-10-06 it also depends on what the player paid**: the armour has a ladder (the
  enchant) with no level gate, so `spec items` prints the kit as bought beside the kit fully
  enchanted (L10: 44% and 108% of curve) and cannot say which a level-10 player wears. §11.6
  measured the fights and the pace directly.
- **The workshop's T3 gate is a Swift constant the validator cannot see** (2026-10-04).
  `EstateTierGates.workshop` hides the workshop below T3, and tiers 3–9 are bought only there.
  Today the chain is safe because «Другий щабель» (T3) sits before every workshop-only weapon
  decree, and `king.weapon_tier_before_its_gate` checks levels, not this. The same hidden gate
  is what stalled «Гострий край» before the lesson moved tier 2 to the Master. A reorder that
  put a tier-3+ weapon decree ahead of the T3 decree would ship unnoticed; moving the room gates
  into content would let the validator see it.
- **The estate no longer opens the weapon** (2026-10-04). T2–T5 lost that pull. The upgrade's
  value as `spec-bestiary.md` §11.5 measured it never counted the weapon (the model's weapon was
  level-gated), so nothing approved moves. But players may now hold an estate upgrade back to
  keep the forest soft — `fight_log.estate_level` is where that would show.

- **Level and class decide a duel, and nothing brackets them** (measured 2026-10-03 on reference
  characters). L10 against L12 wins 2.5% of duels and against L13 0.1%; at L10 the warrior beats
  the archer 73–87% and the mage 75–90%, and the cycle of three left that at 75–76% — every
  class's technique is the same blow, so 204 HP against 150 still decides. The owner's probable
  cure, recorded for later: each class's forest effect in the arena (armour break / sure crit /
  burn), balanced one by one; and the special defence (L11) as a class upgrade of Defend. The
  invite shows only the nick and the stake. The "±3 bracket" existed only in a comment, corrected 2026-10-03, and
  queue matchmaking (§8.3) is still open.
  **Measured again on 2026-10-06 with real kits** (`spec-items.md` §11.6, both sides on the
  equilibrium's mix): the warrior beats the archer 66–71% and the mage 73–74% at levels 10–25.
  Between equally enchanted fighters the armour's ladder narrows that by one to four points and
  adds about three rounds to a duel. With no gate on the enchant, an enchanted fighter can now
  meet a bare one at any level; that pairing was not measured.
- **A challenger who leaves by `/settings` while waiting** keeps the challenge and is not moved
  back when it is accepted, so their fight taps would land on another controller. The accepter
  is moved (2026-10-03); the challenger is not, because that would write another player's
  session from the accepter's tap, for a path that needs a global command mid-wait.
- **T5→T6 gains no XP per day under the estate scaling** (×0.9, `spec-bestiary.md` §11.5),
  because T6 adds only 90 food against a full step of strength. The owner kept T6 as it is until
  new estate tiers add food. Any new tier should pass the same XP-per-day upgrade check before it
  ships, and `fight_log.estate_level` will show whether players hold the upgrade back.
- **«Пуща» (km 26 at level 17) has no margin left for the mage** under the estate scaling. The
  deepest safe trip at level 17 is km 28 / 27 / 26 (warrior / archer / mage) in the expedition
  model, and km 28 for every class one level later. Kept as it is: the decree is reachable.
- **№3–4 run above contract for a player without armour** (tier-2 sandbox, 2026-10-02). The boar
  takes 29% of a bar and the fox 36%, against 24% and 28%. Today's moose sat at 29% on the same
  tier-1 recipe, and the fox is 24% once the Forester set is worn. Kept as it is: the recipe is
  §3's, and the opening's own knobs are where this gets fixed.
- **The opening ledger fights with the armoured reference character.** That is why tier 2 can
  show km 12–17 as "holdable" for levels 1–3 when a real level-3 player loses ~47% of a bar per
  moose there. The same was true before tier 2; the finding's text just never said so.
- **`simulate`'s pace cannot see depth.** It prices every kill as an on-level fight with 1.9 rooms
  of walking and never walks from the manor, so a roster change cannot move it. The
  expedition model of `spec-bestiary.md` §10.5 was built in a scratch package on 2026-10-02 and
  is not in the repo. Building it into `simulate` is separate work, offered and not asked for.

- **The kit still never saves Vigor** (measured 2026-09-27, the owner told, prices untouched).
  After the rework an elite fight with the full kit costs +35% (warrior), +16% (archer) and
  +36% (mage) more Vigor than plain attacks, for ~20% fewer rounds. The prices (4/4/5, 3/3/4,
  stance 4/4/5) were left alone on purpose until the owner says otherwise.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** the fire wins and the mage is left on 1 HP (the owner's quiz pick over a death) — `CombatMath.hpAfterBurnKill`, asked by
  the fight and by the simulator, which had counted the same round as a DEFEAT; the report's numbers did not move. With it, 0 HP on the
  walk cannot happen that way any more. **A mage can win a fight at 0 HP** (found 2026-09-27). `finishRound` ticks the
  burn BEFORE it checks the player's HP, so when the enemy's counter drops the player to 0 and
  that same round's burn finishes the enemy, the fight is a victory and the player walks on at
  0 HP — the next step (`rollStep` returns `.nothing` at 0 HP) kills them with an empty step
  narrative. Needs the owner's call on who loses such a round before the order changes. From the
  09-27 deploy on, `fight_log` records such a round as `win` with `hp_end = 0` — rarer now the
  burn is 0.15 of ATK. **Also undeclared:** at 0 HP the walk screen still offers the bag, and
  `explore:eat:` has no HP guard, so the player can eat and walk on (2026-10-06 audit). The
  estate scaling (`4be2758`) makes the lethal counter during a burn more likely.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** `/menu` and `/buttons` left the global handlers for the per-user chain (`TGControllerBase.restoreKeyboard`), as `/settings` did
  on 12-06 — the one-line filter proposed here would have put the arena's hub keyboard over a live duel and the forest's over a training
  fight. **`/menu` is missing from the base `unmatched` filter** (found 2026-09-27). The
  SDK runs EVERY matching handler, so `/menu` both restores the keyboard (global handler) and
  falls through to the current controller's root re-render. `TGControllerBase.unmatched`
  filters `/buttons`, `/help`, `/settings` only; adding `/menu` is one line.
- ~~**Four lines still put an enemy's name after a preposition or as an object**~~ — **fixed
  2026-10-02 with tier 2**, in the owner's wording (`.memory/localization.md` has the four new
  lines). The original note, kept for the record: the nominative-only name cannot carry
  them («Ви подолали Скажений ведмідь»): `exploration.outcome.
  encounter.won`, `combat.defend.absorbed`, `combat.flee.success`, `combat.in_progress`. Raised
  2026-09-27 while fixing the attack lines; the owner scoped that fix to the attacks, so these
  wait. There were eight — the technique rework the same day rewrote the three
  `combat.special_def.*.activate` lines and deleted `combat.special_def.mage.no_damage`. The
  rule and the sweep: `.memory/localization.md`.
- ~~**The estate calls one place two words.**~~ — **DONE 2026-11-04** («Продивись де взагалі використовується "слот"… Зараз ми будемо міняти це слово в усіх місцях», the owner's picks): every «Слот N» is «Ділянка N», the
  bag's «слотів» is «місць», and the bag-full refusals' «комірок» went with them, their form following the number
  («вільно 1 місце / 3 місця / 5 місць»). The record: ~~«наділ»~~ went on 2026-09-21: all three keys
  that carried it (`estate.plot.picker.header`, `.picker.back`, `.alert.slot_empty`) now say
  «ділянка», on the owner's call. What is left is **«Слот» in 18 keys** against «Ділянка» in
  the titles and cards — `estate.plot.row.claimed`, `.button.claim`, `.list.header` and the
  rest. One locale pass in two files and no code. Raised 2026-09-16, half-done 2026-09-21, left
  open on purpose rather than folded into an unrelated commit.
- **`InventoryEntry.remove` does not look at `equipped_slot`** — not when it counts
  (`totalQuantity` sums worn rows too) and not when it deletes (oldest row first, and a
  starter weapon is the oldest row an account owns). Nothing reachable in play passes a worn
  item's id to it today: the trader lists no gear, the market and the guild vault take
  stackables only, the warehouse and a trade refuse the bound weapon. But `/revoke
  gear.simple_bow 1` would take the bow straight off the body, and so would the first gear
  item ever given a trader listing. Raised 2026-09-17 beside the death fix and deliberately
  not folded into it — same shape as `project-fit-check-matches-the-writer`: the check
  counts something the writer does not. The bag also still offers «❌ Зняти» on the class
  weapon, left alone on purpose now that taking it off is no longer fatal.
- **Done 2026-12-08 (LIVE since the 2026-12-15 move):** closed on every ending with a caption, the duel invite's shape (the owner's quiz pick over a delete): «❌ … — відхилено.»,
  «🚫 … — скасовано.», «⌛ … — час на відповідь минув.»; a timed-out trade's two screens lose their buttons too.
  **`CapitalController.pushTradeInvite` discards its message id**, exactly as the arena's
  duel invite did before `b63f835`, so a trade invite keeps live buttons after the session it
  belongs to is gone. Found by the pre-commit audit on 2026-09-16 and left alone on purpose:
  the fix is mechanical but the trade flow has its own delete-vs-keep policy, so which shape
  the closed bubble takes is a design call. Auto-memory `project-close-the-bubble-you-opened`.
- **The recipe-scroll machinery is unreachable but kept**, from 2026-09-18: `Item.teachesRecipe`
  / `ItemDTO.teachesRecipe`, `InventoryController.handleLearnRecipe` and its 📖 Learn branch, the
  locale keys `learn.success` / `learn.already_known`, and the `skipItems` loop in the dev seed.
  No shipped item sets `teachesRecipe` since the five scrolls were deleted, so none of it can
  fire. Kept on purpose for the day a recipe is worth finding in the world — and the validator
  now refuses to count a scroll nothing grants as a source, so reintroducing one without a drop
  cannot go unnoticed again. Deleting it instead is a standalone cleanup.
- **The Master's blade trial names a zone it does not mean.** «Випробуйте крицю в Пущі —
  убийте 5 звірів» points at km 26–49, while the counter takes ANY kill and the job is offered
  from level 1. Noticed 2026-09-19 while auditing which jobs could strand a player now that a
  taken job blocks its NPC; it is a one-key copy fix in both locales and was left out of that
  commit on purpose.
- **`walkRoomDoubleSpeed` is a dead knob** (found 2026-10-02 while modelling expeditions).
  `tuning/vigor.json` → `drain.walkRoomDoubleSpeed` (4) is decoded, validated, hashed into the
  digest and mapped by `VigorAction.walkRoomDoubleSpeed`, but nothing ever drains it: no
  double-speed walk exists, and every step goes through `.walkRoom`. Deleting it changes a
  required DTO field, the content and the `tuning` digest, so it is a standalone cleanup, not
  part of any feature. Left on 2026-10-12 when the dead functions went: the restart waiting
  then is checked against that digest.
- **The standing deferrals below** — flat food portions, the level 21–40 unlock gap, thirteen
  `roster_off_curve` warnings (since tier 2, every line is solved
  against the real kit) and `opening.shallow_is_bankrupt` (back since tier 2) — are all
  reported by every `simulate` run and all deliberate. ("No estate at levels 1–3" left this list with the hazel,
  2026-11-01: `pace.levels_without_an_estate` no longer fires in the tree.)

---

*Last updated: 2026-11-07, night — the kill trophies, the plants and the fortune teller's tinctures committed (`7285cec`, `6661229`,
`4bdfb78`), schema v32, not deployed; the test bot stopped. The 11-05 footer follows.*

*Last updated: 2026-11-05 13:28 — everything from `266d28e` to `46437bf` LIVE (the restart 13:28:03; schema v30, the
digest matched the Mac in every line before it; `PlantHazel` verified on the table). The 11-01 night footer follows.*

*Last updated: 2026-11-01 night — the hazel every estate starts with (`spec-progression.md` §8): built and rehearsed,
NOT deployed (schema v30 + `PlantHazel`). The evening footer follows.*

*Last updated: 2026-11-01 evening — the bag's item card: all three steps (the bag, the trail bag, the warehouse) built,
NOT deployed. The 10:01 footer follows.*

*Last updated: 2026-11-01 10:01 — the prize announcement LIVE (the 09:56 restart, sent 10:00:36 to 44 players)
and Велесова ніч's prizes decided (spec §4.8, not built); the bag's item card paused mid-design. The 10-31 02:01 footer
follows.*

*Last updated: 2026-10-31 02:01 — the deploy: `20f5681` on the Pi (schema v29, content hash `231acc72`), and with it
every block built since 10-23 — the plot cost, the softer wear and its sheet, the repair at ×0.5, the Defend
numbers, Велесова ніч with its 10-31 polish, the stronger beasts, the autumn road and the coop's banner. The 10-24
footer follows.*

*2026-10-24, night — the armour repair back at ×0.5, built and NOT live with the gear sheet's wear block
(«🔧 Як зношується», `cf6e3ea`), the softer wear (a win ½, a flee 1, a death 2) and the plot cost before it (schema v27,
content hash `c8d337fe`; a restart). Under it:*

*2026-10-24 — a plot costs materials (`bac1a70`), built and NOT live.*

*2026-10-23, the 22:46 deploy — the Pi runs `7ac11f0` (schema v25, content hash
`30b0d499`): the twelve 2026-10-20/23 changes are live — the forest past km 49, the hub's line, the keyboard,
the warehouse's ℹ️, a find that half fits, the road's hint, «Руки майстра», the forest edge's armour warning,
the forage at every km, the manor door's «Принесено», the archer's «💨 Ухилитися» and clay at 24 / 12 with
«Мʼясо в глині» re-cut; `AddExplorationHaul` verified on the table. Nothing waits for a build or a restart.*

*2026-10-21 — the keyboard no longer deleted with a banner and given back by the estate and
the bag (Swift), the hub's «👋 Вітаю» replaced by «👇 Оберіть, куди далі» (Swift + locales) and the forest
past km 49 (content + Swift, schema v25, 446 tests), all waiting for a restart; the Pi
still runs `83176b8` (schema v24, content hash `19c94a81`).*

*2026-10-17, the 17:40 deploy — the Pi runs `83176b8` (schema v24, content hash
`19c94a81`): the barrier's spark, the leaderboard pages, the escaped welcome and the 🪙 Багатство
board are live; the stuck player's apology sent. Nothing waits for a build or a restart.*

*2026-10-17 — the 🪙 Багатство board, the leaderboard pages and the escaped
registration welcome built (Swift only, 437 tests) and waiting for a restart with the barrier's spark; the Pi read off the machine (the
10-15 restart was the host's reboot); the nine `🌷rilenx🌷` refusals traced to the welcome and fixed;
a guild name's same hole raised.*

*2026-10-13, evening — the forest's Defend measured for all three classes; the mage's
barrier spark built (15%, content schema v24, content hash `19c94a81`) and waiting for a restart; the
wind-up proposal open with the owner.*

*2026-10-13, the 18:54 deploy — the Pi runs `dda286f` (schema v23, content hash
`9dba2746`): the delivery jobs, the apostrophe, the lone unit, the broken set piece, the silver
line, the expedition and the sync pass's cleanup are live. Nothing waits for a build or a restart.*

*2026-10-12, the sync pass — the expedition there and back (`fac8d5f`) recorded
everywhere, seven dead functions removed, the dead knob's note kept. Nothing is waiting for a build;
everything after `98580ce` waits for one restart — the delivery jobs, the apostrophe, the lone unit,
the broken set piece, the silver line, the expedition and the cleanup (content schema v23, so not a
`/reload`). The Pi runs `98580ce` since 2026-10-11 13:21, which took the six 10-10/11 walk-list
blocks.*

*2026-10-10, the sync pass — every record of the dispel and the halved repair brought
to the tree; the research behind both is in `.memory/rebalance.md`, the live-data SQL in
`.memory/live-ops.md`. Nothing was waiting for a build; three commits waited for the restart
(`d77d600`, `7860aaa`, `7995d2a`). The Pi still ran `de0e062`.*

*2026-10-10, evening — the armour repair halved (`repairCostFraction` 0.25), not deployed: it
rides with the next restart. The 10-10 "later" footer follows.*

*2026-10-10, later — the fortune teller's dispel and second card is built and
rehearsed (81 checks on a scratch Postgres, five mutants caught), NOT deployed: content schema v21,
a migration and new strings, so `content/data` and the binary ship together with a restart. The
recipe notebook (`d77d600`) waits for the same restart; the Pi still runs `de0e062`.*

*2026-10-10 — the recipe notebook (`d77d600`) is built and rehearsed (82 checks on
a scratch Postgres), NOT deployed: it needs a restart (a migration and new strings). The Pi still
runs `de0e062`. The 10-09 footer follows.*

*2026-10-09 — the Pi runs `de0e062` since 01:30. That restart took the road card, the
starving players' four, the fortune teller once a game day, the named fight line, the weapon's own
icon and «рівень». The recipe notebook was designed and approved, not built. The 10-08 footer
follows.*

*2026-10-08 — the public test is running (the door opened 2026-10-07 18:34); the Pi runs `94620a4`
(the SDK limiter off); `2ed296e`, the road card, waits for a restart. The 10-05 footer follows.*

*2026-10-05 — the newest commit was **durability is the item's own, the Forester set
at 50** (`bf15669`, hash fill `e4e67ad`). It changes content schema v18 and adds one migration
(`RaiseArmorDurability`) and a boot pass that re-derives the cached gear bonuses. The class-sets
concept was parked beside it, with nothing built (`.memory/class-sets-concept.md`).*

*Everything committed since `8ae6772` went live at the 2026-10-06 21:39 restart — in one restart,
as planned:*
- *tier 2, the estate scaling, the arena in simultaneous rounds and as a cycle of three;*
- *the quest board, the weapon ladder and the tarot pass;*
- *the Vigor-reward and task-ready notices, the support button, the enchant fix and the
  durability change.*

*Five migrations ship with it; the digests matched and the tables verified are in `.memory/sessions.md`
→ `## Deploy — 2026-10-06 21:39`. Their walk-list blocks head the list above.*

*Earlier footers, kept as a record:* on 2026-10-03 the arena duel in simultaneous rounds was the
newest commit (`cad61c3`, fill `2dcf87c`, then a sync pass that removed five dead arena members),
on top of the estate scaling (`4be2758`, content schema v15) and tier 2 (`f03d502`, fill
`b407840`).

**Everything up to `8ae6772` is deployed** (the Pi runs it since the 2026-09-28 22:11 restart):
the seven game changes of 09-27/28 — the stray-number hint, the
workshop's «Розібрати», the combat lines with the death screen, the Training Ground as a house
room, the technique rework with its fight log, the decree reorder and the workshop no longer
making armour — went live together, five migrations, the tables checked after.

The 2026-09-20 change splits the capital into two streets, because six keyboard rows had become the
constraint on adding anything else to town. 👑 Замкова takes the bazaar, the arena and the
guilds; 🏘 Поділ takes the trader, the Master, the innkeeper and the fortune teller; the
square keeps only the two roads and the way home. A street is a KEYBOARD and not a router —
`routerName` stays "capital" everywhere in town — so no location flow, callback or sub-
controller had to change, and the whole cost is one nullable column (`AddCapitalStreet`),
three handlers and 7 locale keys × 2. It is a DB migration but an additive one, and nothing in
`content/data` moved: **content schema stays v12** and all four digest halves are unchanged
(`records 6588329ab2bdbc70` · `tuning 43b809a87450a3b8` · `spawns c9bdb57d456adc26` ·
`quests 30de20902006e3b9`). Locale strings moved and Lingo is not hot-reloaded, so `/reload`
carries none of it.

Under it, `328bf88`. It is the first data migration since `ResetDeepestKm`:
a daily job the player has TAKEN no longer burns at noon but stays open until turned in, that
NPC offering nothing new meanwhile, and `CloseBurnedQuestJobs` closes once the 33 rows the old
rule had left marked as taken. Verify the `quest_progress` TABLE after that restart, not the log
line.

Before it: the innkeeper's six recipe lessons became the owner's own copy — «ти» by decision,
opening with the player's nickname, three of them `.m`/`.f` because «ти» genders the player
again — and the board and the journal stopped quoting the recipe at all, since it is his gift at
the payout.

**Deployed 2026-09-19 14:21: ten commits in one pull** (`7050933` → `536fbf6`), schema v12, no
migration in that batch; the Pi's own `--content-digest` matched the Mac byte for byte before the
restart was ordered, `Code: 400` held at 913, and nothing below is waiting on a deploy any more —
only on a human opening the screens.

Fourth: one sword had two names — the bag's button passed the row's tier and the equip/unequip banner under it did not,
reported from play with a screenshot. The same shape was found one layer down, where
`GearConditionService` reported broken pieces as bare item ids and lost the tier before any
screen could print it. Third: choosing what to
build on an estate slot now asks first. Nothing in the code can delete a plot or change its
type, so the single tap on a paired picker button was permanent; it now opens that type's own
card and asks, with the write moved to a new callback so stale picker buttons lead to the
question. Second: every
"what it costs / what you have" line in the game is now one sentence —
`✅ 🪵 Соснова дошка  (12/1)` — rendered by `RequirementLine` for all four material lists,
all four gate lines and all four shortage modals. Twelve call sites had said it four ways, and
two gate lines disagreed about the word for the estate level. ⛔ is retired in favour of ❌.
Locale keys moved, and Lingo is not hot-reloaded, so this needs the restart even more than
the first.

First: a death no longer destroys the
bound class weapon left in the bag. It came from the owner's own account, whose bow was gone
with no way in the game to obtain another; `InventoryEntry.wipeOnDeath` is now the single
implementation of what a death takes, called by both the active and the passive path. Code
only — no migration (schema v12 stands) and no content moved (all four digest halves
unchanged) — so **`/reload` cannot carry it**; the Pi needs a pull, a build and
`pm2 restart ROI`. Three sibling fixes were declined and are recorded in "Open,
decided but not done" below, the one that matters being that `InventoryEntry.remove` still ignores
`equipped_slot` altogether.

Before it, everything committed was deployed. The Pi took `b63f835` at
**00:10** with no migration (schema v12 stands); the Linux build ran 66.6 s and the Pi's own
`--content-digest` matched the Mac byte for byte before the restart was ordered. `Code: 400`
held at its 913 baseline.

**Per-entry "Not deployed" markers in the polish log below are as-of-writing and are all
superseded** — the authority on what is live is this footer and `Prompt.md`, never a line in
the log.

That deploy carried four commits. The newest repairs the arena invite, reported by a tester:
the bubble kept live buttons forever because its message id was thrown away, and issuing a
challenge deleted both players from the lobby with nothing to put them back. **The trade
invite still has the first half of that defect** and is untouched.

Before it, one adds a Profile key
to the walk keyboard — and, in doing so, closes the silence behind it: the profile's own
buttons answered nothing during an expedition, because a callback no controller claims never
reaches `unmatched`. The market's sold-notification also names the buyer now; the buy board
had always named the seller.

Before it, one repairs the
kitchen: cooking with a full bag hung the button forever and ate the ingredients (a fit
check counted rows against a cap counted in units), and a full bag now routes the dish to
the warehouse instead of refusing. The recipe screen also shows what you hold per
ingredient — until now that number existed only in the shortage modal. Locale strings
changed, and Lingo is not hot-reloaded, so this needs a restart even more than the last one.

Before it: the farm went to 2/h cap 10, the
bag's top two steps were re-spread to +15 each (T6 now 90 slots), and the Turn back button
that the bag swallowed mid-trip was fixed. Swift changed, so **`/reload` cannot carry it** —
the Pi needs a pull, a build and `pm2 restart ROI`. No migration: **schema stays v12**.

Before it, everything committed was deployed. The Pi took `201f093` at
**00:32** with the schema bump (v11 → v12) and four migrations — `AddCombatFleeFails`,
`AddWarehouseGearState`, `AddExplorationMaxDepth` and the one-shot `ResetDeepestKm` — each
verified against the TABLES rather than the log line: no NULLs in the new NOT NULL columns
across 32 warehouse rows, `deepest_km` zero for all 8 users, `total_km_walked` intact (max
3149). `Code: 400` held at its 913 baseline. Linux build 113 s; the Pi's own
`--content-digest` matched the Mac's byte for byte before the restart was ordered.

The five that shipped, newest first: the Mine on one clock plus a card for every claimed
slot; depth banked on arrival with the forest's back door closed; the Master's repair list
and `GearState` on the warehouse; the escape ceiling; coins on the ground. Before them, live
since 09-14 22:14: bestiary tier 1 and the re-solved roster, and mob XP halved on what the
live database showed.

**Next is one session in Telegram.** Everything up to `8ae6772` is deployed (tier 2 waits on the
next restart) — five deploys' worth of surfaces have never been opened by a human,
the whole kitchen and the entire King's chain among them, and every defect this project has
found came from someone glancing at a screen. The walk list, grouped by what shipped when, is
the "Walk list" section above.

Left open on purpose: ~~the estate calling one place two words now that «наділ» is
gone but «Слот» still stands in 18 keys~~ (done 2026-11-04: «Ділянка» everywhere), the Master's blade trial naming Пуща while any kill
counts, and six functions dead since April (removed 2026-10-12). All of them are in "Open, decided but not done"
above. (The "three innkeeper lines missing from `uk.json`" that led this list on 09-22 were a
false alarm, corrected 2026-09-27: `.m`/`.f` pairs since `536fbf6`, read through a gendered
retry.)*

**Added 2026-12-22 — the chat bot's card (`spec-chat-bot.md` §5; LIVE since 2026-12-22 19:28):**
- [ ] 🍺 Шинок: a win, a tie, a loss at «Кості» and «Влучанка» — `tavern_records` counts the win, keeps the streak on a tie, ends it on a loss; the silver won and lost
      without the stake.
- [ ] `/card` in the group's topic: the owner's card as a reply in the same topic; an unregistered account and an anonymous administrator
      each get their line; `/card@artania_gamebot` is not answered.
- [ ] «картка» alone (LIVE since 2026-12-26 00:13) does what `/card` does, as an answer too; «моя картка» and a sentence with the word get nothing.
- [ ] `/card` as an answer to another player's message: their card; a plain `/card` in a topic: one's own.
- [ ] «🦵 Падінь у лісі» on the card (LIVE since 2026-12-26 00:13): 0 for everybody at first, one more after
      a slip on the walk and after each one of a 🏕 report's «🧊 ожеледь × N».
- [ ] A thanks by a tag (LIVE since 2026-12-29 22:05; §3.8): «@нік дякую» without an answer → +1 for the tagged player, the line under the thanks; somebody without a username, tagged
      by name; two tags → the first alone; an answer with a tag → the one answered; a tag and «Дякую» on different lines → silence.
- [ ] Thanks (LIVE since 2026-12-26 00:13; §3.8): «дякую» as an answer to a player → «🤝 …: +1 подяка» under THEIR message and one more on their card; the same person under the same
      message or within an hour, «ні, дякую», a thanks without an answer, to oneself, to the bot, to somebody who does not play → silence.
- [ ] The names: a player gets the game's name beside theirs, an administrator and a non-player nothing; a rename in the game
      changes it within the hour.
- [ ] The greeting (ten texts, LIVE since 2026-12-26 00:13; §3.6): a stranger by day gets one of the three plain ones, at night the 🌙 one; a player up to
      level 5 the 🌱 one with their estate, from 15 the ⚔️ one; two who join within 10 seconds one 👥 message; the right topic; no text twice in a row.
- [ ] «Базар», from an account that is not an administrator: talk, a sticker and a reply go, with a notice gone in 30 seconds; a tagged post
      and a tagged album stay; an administrator's word stays; `/card` there gets no answer.
- [ ] Open: updates into the topic, titles, phrases (§4).
