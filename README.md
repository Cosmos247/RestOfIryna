# Rest Of Iryna (ROI) ⚔️🐺

[![Build Status](https://img.shields.io/badge/Build-Passing-brightgreen)](https://github.com/Maxim-Lanskoy/GPTGram/actions)
[![Swift](https://img.shields.io/badge/Swift-6.2-orange)](https://github.com/swiftlang/swift/releases/tag/swift-6.2-RELEASE)
[![Hummingbird](https://img.shields.io/badge/Hummingbird-2.10-blue)](https://github.com/hummingbird-project/hummingbird)

**ROI** is a massively-multiplayer medieval text RPG for Telegram, built in Swift. Players explore a kingdom plagued by an epidemic of rabies spreading through its wildlife, expanding their personal estates, battling mad beasts, banding together in guilds and duelling in the capital's arena. (Territorial warfare was removed from the roadmap on 2026-09-15 along with the shared grid it stood on — `GDD.md` §11 is SUPERSEDED.)

> 📖 **Full game design lives in [GDD.md](./GDD.md).** This README covers the project, the stack, and how to run it.

<p align="center">[ <a href="https://docs.hummingbird.codes">Hummingbird</a> ]
  [ <a href="https://docs.vapor.codes/fluent/overview/#fluent">Fluent / PostgreSQL</a> ]
  [ <a href="https://core.telegram.org/bots/api">Telegram Bot API</a> ]
  [ <a href="https://github.com/nerzh/swift-telegram-sdk">Swift Telegram SDK</a> ]
</p>

---

## 🎮 The Game in One Paragraph

The kingdom's forests have fallen to a rabies plague. Playing a **mage**, **warrior**, or **archer**, each player claims a personal estate with a central manor, then ventures out to explore an infinite chain of wilderness rooms — finding resources, fighting rabid beasts, occasionally taming them, and diving into multi-player dungeons deep in the woods. Back home, they upgrade the manor through 7 tiers (Wooden Hut → Lord's Holdings), expand plots for farming / mining / livestock, craft gear and food at the Workshop and Kitchen, and clash with rival estates through estate-attack PvP. The capital hosts markets, quests, guilds, and a PvP arena. See [GDD.md](./GDD.md) for the full system breakdown.

---

## 🏗️ Architecture

ROI is built on a router–controller state machine. Each controller represents a "screen" — registration, main menu, exploration, combat, estate editor, market — and the router dispatches incoming Telegram updates to whichever controller the user is currently in.

```
┌─────────────────────────────────────────────────────────────┐
│                     TGBot + Dispatcher                       │
│              (stored in AppState, shared)                    │
└─────────────────────────────────────────────────────────────┘
                               │
          ┌────────────────────┼────────────────────┐
          ▼                    ▼                    ▼
┌──────────────────┐ ┌──────────────────┐ ┌──────────────────┐
│  Global Commands │ │   Router System  │ │  Session Cache   │
│  (/help /terms)  │ │ (per-user state) │ │ (actor-based)    │
└──────────────────┘ └──────────────────┘ └──────────────────┘
                               │
                    ┌──────────┴──────────┐
                    ▼                     ▼
        ┌─────────────────────┐   ┌───────────────────┐
        │  Game Controllers   │   │   User Sessions   │
        │  (Explore, Combat,  │   │  (PostgreSQL +    │
        │   Estate, Market…)  │   │    cache layer)   │
        └─────────────────────┘   └───────────────────┘
```

### Router–Controller Pattern

1. **Router** — inspects each update and routes it to the right controller, based on the user's `routerName` (persisted in DB), command matching, and content type (text / callback / photo).
2. **Controllers** — each encapsulates a discrete interaction flow. Current and planned controllers:
   - `RegistrationController` — lore-driven onboarding (steps 0–7): language → **gender** (♂️/♀️ — drives Ukrainian feminitives + per-gender estate artwork) → Artanian welcome + name → class descriptions → King's Oath (grants class starter weapon) → rabid-dog encounter with class+gender-specific artwork → real CombatController **tutorial fight** against `enemy.rabid_dog` (wild-boar-level, no loot / no XP; only victory advances; defeat / flee / `/start` is a soft retry with full HP) → estate naming. "Done" is `User.registrationDoneStep` (= 7). First message and the post-fight estate prompt both ship `ReplyKeyboardRemove` so leftover button labels (mode picker / combat keyboard) can't be submitted as names. Nickname + estate-name inputs are validated against digits / Latin / Ukrainian Cyrillic, single internal spaces only, with five distinct error toasts (too short / too long / edge space / consecutive spaces / invalid character). **2026-10-11:** an apostrophe between two letters is allowed too (' ʼ ’, stored as U+0027), so «Дар'я» and «Солов'їний гай» pass — the rule is `PlayerNameRules` in `ROIContent`, which the guild invite's nickname lookup normalizes through as well.
   - `MainController` — town hub / main menu with Explore / Inventory / Estate / Capital / Profile / Settings nav. The profile screen renders one layout (the emoji-bar one; the 1/2/3 style switcher was removed on 2026-09-07) and carries two sub-screens that edit the same bubble in place: the Phase 9.2 quest journal (`[📓 Нотатник]`) — a read-only digest of today's NPC jobs, from which «📌 Рецепти (N)» opens the price cards the player pinned (2026-10-10, up to three, priced afresh, each with its «❌») and «🏆 Рейтинги» the all-time boards — and, under it, the equipment sheet (`[🛡 Спорядження]`, `gear:open`), which lists the six usable slots head-to-foot then hands, filled or empty, with tier-aware names, `+N` enchant and `durability/max` for the slots a fight wears (⚠️ at zero). The two accessory slots are left out until something can fill them.
   - `SettingsController` — [📖 Довідник] [💛 Донат] / [👥 Запросити друзів] [🌐 Мова] (2026-12-15); «💛 Донат» (since 2026-10-04 «💛 Допомога грі») answers with the zlatnyk shop and whom to contact to support the game
   - **The King's decree chain (2026-09-21)** spans three of these screens and one shared renderer. `RegistrationController` closes with the **royal charter** — one message after `registration.complete` holding the first decree, sent as the scroll the King has just handed over in step 4 rather than by a herald nobody has met. `MainController`'s journal carries the open decree above the NPC jobs, **read-only**: that screen's standing rule is that nothing is claimable there, so it can never become a remote control for the capital. `CapitalController` gains 👑 Палац as a `Location` on Castle Street — the card, the conditions and the `✅ Доповісти Королю` button that appears only when the decree is done. All three render through `KingCard.block`, so they cannot drift apart
   - `ExplorationController` — Phase 3.1/3.2/3.3. Tapping 🗺 Explore opens a **mode picker** `[🏃 Reconnaissance]` (active) / `[🏕 Expedition]` (passive) — the picker keeps the player in `MainController`'s routerName so tapping any main-menu button cleanly dismisses the picker and navigates normally (handled via the `EphemeralChatState` actor + `dismissPendingPicker` helper). **Active**: step-forward / step-back / bag / death, reply keyboard `[🚶 Step fwd] [🔙 Step back]` / `[🎒 Bag]`, three-tier visit-decay weights (fresh → reduced → bare). **Passive**: duration picker (30/60/90 minutes — `time.scale` is 1.0 since 2026-09-09, so game time is real time and the old `testMode` flag is gone), capped at `passive.dailyBudgetMinutes` (3 h) per game day. **Since 2026-10-12 the run walks there and back** (`PassiveRoute`): half its 3-minute strides out, half home, the last the manor door — «1год 30хв · 15 км» on the button; the governor turns early below half his HP or when his Vigor only covers the road home and the bag holds nothing to eat, eats from the bag only when he must (smallest first, a taken job's food last), and the bag is locked to the player while he is out; the waiting screen shows «📍» where he is, and the report names the food eaten, an early turn and a death's losses. `PassiveExpeditionService` arms a Task.detached + live per-stride loop, persists per-step outcome counters + loot totals on `state.running_report_json` so a bot restart resumes with the full event history, pushes a combined "🏰 back at estate" + `PassiveReport` message to the player's chat on completion (no Close button — state is auto-deleted), and exits early on death so the report lands immediately. Startup rescheduler in `configure.swift` re-arms any in-flight passive expeditions across bot restarts. Death (in either mode) wipes non-equipped inventory and respawns at HP=1 (vigor preserved).
   - `EstateController` — tree nav: Root (per-level artwork, tiers 1–3 drawn) → House (Workshop with real Phase 5.2 crafting; Kitchen with real Phase 5.2.1 cooking; Warehouse with real deposit/withdraw via `WarehouseService` — stackable types render as a 2-row card per item: an info button showing both counters (`[icon name · 🎒N / 📦M]`, tap opens a description modal) above a 3-button action row `[⬆️ +1] [⬇️ +1] [✏️ N]` where the third button opens a two-stage chat prompt — first picks direction (`[⬆️ To warehouse] [⬇️ To bag]` inline buttons), then edits in place into a quantity question; the player types a number and the bot routes through `WarehouseService.depositN` or `withdrawN` per direction (state lives in `EphemeralChatState.pendingWarehouseTransfer` with a nullable `Direction` field that nil-bumps to `.put` / `.take` on the direction tap); gear renders per physical row with a single-direction arrow since non-stackable items have no quantity to pick) / Plot. **Plot drill-down (Phase 5.1 + 2026-05-18 harvest destination picker)** lists all unlocked slots; each slot shows its production progress (e.g. `⛏ Slot 4 · Mine — 40/40 🪨 · 12/20 🔩` for the Mine plot's primary + bonus output). `[🚜 Slot N]` opens a destination picker (preview `+5 🪨, +1 🔩` + `[🎒 До сумки][📦 На склад][❌ Скасувати]`); on pick `PlotService.harvest(_:to:for:on:)` runs with the chosen `HarvestDestination`. Bag destination has atomic preflight (`InventoryEntry.slotsUsed + total <= slotCap`); on failure returns `.bagFull(primary:bonus:free:need:)` — yield stays on the plot for retry, picker stays on screen so the player can switch to warehouse with one tap. Success flashes a `✅ Slot N — yields, added to Bag 🎒 / Warehouse 📦` banner via `postStatusBanner` and refreshes the plot list. Empty plots short-circuit to the existing "nothing produced yet" toast — picker is suppressed. Empty slots show a `[➕ Slot N]` claim button that opens a 4-type picker (Farm / Lumberyard / Mine / Coop); the Training Ground left the plots on 2026-09-27 (see below). Successful deposits/withdraws emit a `✅ ...` status banner as a standalone message under the inline keyboard via `TGControllerBase.postStatusBanner` (the previous banner is auto-deleted so chat history carries only the latest); failures (nothing to move, backpack full) show a modal alert. **Workshop crafting (Phase 5.2)** opens a compact recipe list (one inline button per recipe, grouped by category through declaration order); tapping a recipe opens its detail screen (description + `📜 Recipe` inputs + `📊 Stats` for gear outputs + `[🔨 Craft]` / `[🔙 Back]`). Craft calls `CraftingService.craft` which drains inputs from the combined inventory + warehouse pool (inventory first to free backpack slots) and deposits the output into the inventory; success posts a `✅ Crafted ...` banner as a standalone message under the inline keyboard via `postStatusBanner`, shortages and bag-full surface as modal alerts. Five recipes ship: Iron Ingot (Forge) + Forester's Hood / Jerkin / Breeches / Boots (Tannery) — **the four armour recipes are patterns since 2026-09-28**: the workshop no longer lists or crafts them (`RecipeCategory.isCraftable`), the Master is the only armour source, and salvage still reads them. **Weapon upgrade (Phase 5.2.2)** sits as a fixed `[⚔️ Upgrade weapon]` button at the top of the Workshop list — universal because every player has exactly one upgradable weapon (their class starter, granted by the King at registration). Tapping opens a dedicated detail screen showing current tier name + stats, an arrow `⤴`, the next tier preview with stat deltas, a `📜 Materials` block (with have/need indicators), and a green-or-red estate-level requirement line. Upgrade calls `WeaponUpgradeService.upgrade` which gates on `user.estateLevel >= nextTier`, drains materials from the combined inventory + warehouse pool, and bumps `InventoryEntry.tier` on the same row — item id never changes, the weapon "grows up" in place. Three weapons × 5 tiers each (Rusty Sword → Knight's Sword for warriors, Simple Bow → Hunter's Longbow for archers, Wooden Staff → Archmage's Staff for mages); T1 stats match the legacy `Item.gearStats` so unmigrated DBs see no number change. Display names are tier-aware via `ItemDisplay.nameKey(for:tier:)` in the profile main-hand line, inventory gear rows, and the upgrade screen. Tiered weapons cannot be deposited to the warehouse (`WarehouseService.deposit` returns `notTransferable`) since the warehouse table doesn't carry a tier column. **Kitchen cooking (Phase 5.2.1)** mirrors the Workshop UI but the recipe list is gated by the union of always-available starters (`RecipeCatalog.starterRecipeIds` — Baked Potato + Roasted Meat, cookable from day one with no DB row) and the player's scroll-learned set (`LearnedRecipe` rows added via the inventory's `📖 Learn` action on `artifact.recipe.<dish_id>` scrolls). The detail screen shows a `📊 Effects` section (Vigor / HP) instead of Stats; the action button reads `🍳 Cook`, success banner reads "Cooked ..." (vs Workshop's "Crafted ..."). Every recipe also burns 1× 🪵 `mat.pine_lumber` for the cooking fire — narrative authenticity + soft farm-cooking cap. Nine dishes ship. Three are always available (Baked Potato / Roasted Meat / Forager's Omelette, via `RecipeCatalog.starterRecipeIds`); the other six are taught by an NPC — `recipes.json` → `unlocks` is a ladder of `{recipeId, npc, minEstateTier}` rungs that the innkeeper's **daily job** pays out, one rung per finished job, lowest estate tier first (T2 Potato Pancakes → T7 Governor's Feast). **A dish restores exactly the trader buy-price of its ingredients in Vigor, and a quarter of that in HP** — see `content/recipes.md`. The recipe-scroll artifacts this used to run on were deleted on 2026-09-18: nothing ever granted one, so five dishes had been unreachable for months. **Phase 5.3c — Estate gates + manual estate upgrade:** Estate level is now a stored `User.estateLevel` field (not derived from `user.level` anymore). The Estate root carries a fixed `[🏠 Upgrade estate]` button that opens a detail screen with the current tier name, next tier preview, player-level requirement (✅/⛔), `📜 Materials` block with have/need from the combined inventory + warehouse pool, and — for T3+ transitions — a `🪙 silvers` line drained from `User.silver` (the field was renamed from `gold` on 2026-05-18, see `RenameGoldToSilver` migration). `EstateUpgradeService.upgrade` validates max-tier / player-level / silver / materials in order and surfaces every failure as a modal alert; success bumps the stored tier, refreshes the screen and sends the tier-up bubble as its own message (`EstateUpBanner` — new tier name, plot slots and warehouse capacity with their deltas, and the rooms this tier opened, gates read from `EstateTierGates`). Six transitions in `EstateUpgradeCatalog` (T1→T2 … T6→T7) with player-level gates 4/7/10/13/16/19 and material costs scaling from ~33 units (cheap onramp) to ~313 units + 1000🪙 (endgame milestone). Silver has no item id (lives on the User row, not in a backpack slot) so it never appears in the inventory or warehouse. Same upgrade lets the **rooms** in the manor open in stages: T1 shows only Warehouse, Kitchen unlocks at T2, Workshop at T3 (the T4 Tannery sub-category went with armour crafting on 2026-09-28). **The Training Ground is a room of the House since 2026-09-27** (estate T4; it was a plot type from T3): built and raised for silver + materials via `TrainingGroundService`, one technique per level, with a build/upgrade card in the estate-upgrade format and the practice fight on its own screen. Plot slot count by tier: `[0, 1, 2, 3, 4, 5, 6]` — T1 has zero slots; the first slot opens at T2. Warehouse capacity also grows with tier — per-unit caps `[200, 400, 600, 800, 1200, 1600, 2000]` since the 2026-05-12 per-unit slot pivot (was `[50, 100, 150, 200, 300, 400, 500]` per-row). Weapons still gate on `user.estateLevel >= nextTier` for upgrades. **Phase 5.3d — Bag upgrade in Workshop**: second universal button `[🎒 Upgrade bag]` next to the weapon upgrade. Detail screen mirrors the weapon flow — current tier name + slot capacity, next tier preview with `+delta` slots, estate-tier gate (✅/⛔), `📜 Materials` block with have/need from the combined pool, `[🧵 Sew]` confirm. Six bag tiers (Linen Sack 25 → Leather Bag 35 → Reinforced Backpack 45 → Hunter's Pack 60 → Master's Knapsack 80 → Grandmaster's Pack 85) with hide + iron costs scaling per tier; T6 craft gates on estate T7 (Lord's Holdings). `BagUpgradeService` validates max-tier / estate-gate / materials and bumps `User.bagTier`. Materials only — no gold cost on the bag track. **Slots count per-unit since 2026-05-12** — every carried unit takes a slot, so `flour × 8` costs 8 of the bag's 25. Same rule applies to the warehouse. `User.isDeveloper` (Telegram id ∈ `developerUsers`) bypasses the BAG cap only — counts still show in the UI, blocks are skipped. **The warehouse exemption was removed on 2026-09-09** from all four of its checks: an unlimited store on the one account that plays the game most is how a ceiling stops being tested by the person who owns it. **Phase 5.3e — Training Ground learn flow** *(superseded 2026-09-27 — the ground is a house room and each level teaches its technique)*: tapping a Training Ground plot now opens a dedicated screen with per-kind technique status (✅ learned / 📖 learnable button / 🔒 locked w/ level hint) plus `[🥋 Spar]` and `[🔙 Back]`. The `[📖 Learn X]` button writes a `LearnedTechnique` row (class-agnostic `special_atk` / `special_def` / `super` IDs) and refreshes with a `✅ Learned X` banner. `[🥋 Spar]` spawns the dummy fight as before. **2026-05-18 cross-controller callback forwarding**: `EstateController.onCallbackQuery` + `InventoryController.onCallbackQuery` forward unknown callbacks (e.g. `journal:` opened from the profile while in estate/inventory routerName) to `MainController.onCallbackQuery` instead of returning false — quiet handling instead of "Unsupported content type."
   - `CapitalController` — Phase 6.0 + 6.1 + 6.2 + 6.4 + 6.5 + 2026-05-18 trader rebuild. Travel-gated city hub reached from the estate via a 2-minute trip handled by `TravelService` (a persisted `TravelState` row, `Task.detached` timer, `User.location` flips on arrival, `rescheduleInflight` survives bot restarts). **2026-09-10 — the road can be turned around:** while a trip is in flight the nav keyboard lends the Explore slot to `↩️ Розвернутись` (Explore is refused mid-trip anyway), and `TravelService.turnBack` walks back exactly what has been walked — elapsed from `createdAt`, capped at one crossing. The row is REPLACED rather than edited, so the task asleep on the old arrival finds nothing under its id. **2026-09-20 — the capital is two streets.** Six keyboard rows had become the constraint on adding anything else to town, so the places split: **👑 Замкова** carries 🛒 Базар · ⚔️ Ристалище · 🏰 Гільдії (everything with another player or the Crown on the far side) and **🏘 Поділ** carries 💼 Крамар · 🛠 Майстер · 🍺 Шинок · 🔮 Ворожка (the errands of an ordinary visit — which is why the fortune teller, once a game day, sits with them). The arrival square keeps no place of its own: `[👑 Замкова][🏘 Поділ]` / `[🎒 Сумка][👤 Профіль]` / `[🏡 До маєтку]`, three rows where there were six, each street with room for two more places. **A street is a keyboard, not a router** — `routerName` stays `"capital"` everywhere in town, so every location button and every inline callback stays registered on all three screens: the street decides what is VISIBLE, not what is reachable, which is why nothing else in the controller had to change and why a street keyboard left standing across a restart still works. The choice lives in `User.capitalStreet` (`AddCapitalStreet`) rather than in an actor, because `generateControllerKB` is synchronous and `currentKeyboard(for:)` calls it on the refusal path. `renderCurrentScreen` backs the two paths that redraw "here" without deciding where here is (stray text in `unmatched`, `beginTrip`'s `alreadyAtDestination`), and the street is cleared in exactly two places — `showCapital`, the single re-entry every other controller uses, so the Arena's and the Guildhall's back buttons land on the square without knowing streets exist, and `beginTrip`, since leaving town ends the street. Before it: a flat reply-keyboard with 6 location buttons (Market / PvP Arena / Trader / Fortune Teller / Master / Tavern) + utility row [Inventory] [Profile] + 🏡 Back-to-estate. Welcome screen sent as photo (`Assets/capital/welcome.jpg`) + atmospheric lore caption when the trip arrives. Estate / Capital / Explore taps during travel show a countdown banner; taps from the capital onto Explore are blocked ("wilderness only borders the estate"); Estate-tap from capital starts the return trip. **Trader** UX rebuilt 2026-05-18 from 2-row info+action to a single button per item, plus Food/Materials category split inside Buy/Sell so the player drills `Trader entry [💰 Купити][💸 Продати] → category picker [🥩 Їжа][🪨 Матеріали] → filtered item list [<icon> <name> · 🪙 <price>]` (sell side adds `🎒 <qty>`). Tapping any item button opens the bulk-N "How many?" prompt directly (item descriptions intentionally not surfaced inside the trader — Inventory drill-down still has them). **2026-10-11:** a lone unit on the sell side is sold on the tap — a quantity whose only answer is 1 is not asked, on any of the five quantity screens (trader sell, market listing, trade, guild vault, the warehouse's ✏️ N), unless a taken job needs the item (`loneUnitWithoutJob`). 11 listings from `TraderCatalog` priced per-unit at 1🪙/2🪙/3🪙/5🪙/10🪙/12🪙/100🪙 sell with flat 2× sell:buy spread (12 is clay, the forest's rarest find, since 2026-10-23). Bulk prompt routed via `EphemeralChatState.PendingTraderTransfer` + `unmatched` text intercept; post-action refresh derives the category from `ItemCatalog.find(itemId)?.type` so the player stays on the same screen. **Tavern (Phase 6.2)**: button-driven Menu / Dice / Darts; menu sells all 9 cooked dishes (25–180🪙, a flat 2.5× of material cost, so every one is 2.50🪙 per Vigor) so a player can buy what nobody has taught them; gambling uses `bot.sendDice` with text labels between pairs since Telegram doesn't let bots author messages as the player. Wager flow: tap stake → "Готовий?" + `[🎲 Кинути кубики][❌ Скасувати]` (no silver debited yet — free cancel) → tap Roll debits + runs the sequence: player label + N dice (2 for dice, 1 for darts) → sleep 4s → house label + N dice → sleep 4s → result message with `[🔄 Зіграти ще раз][🔙 До шинка]`. Each round's messages (labels + dice + result) are recorded via `TavernCleanupService.record` and swept away once they age past 24 h — Telegram blocks deleting a private-chat dice message younger than that, so the round lingers as game history until then. **Fortune Teller (Phase 6.4)**: tarot draws of the 22 Major Arcana for a 6-hour buff. Tap pays 10🪙, draws one card by the odds of the player's level (`FortuneDeck`), applies effects (stat additive bonuses + xp/loot/vigor-drain multipliers + one-shot silver/HP/Vigor/XP / Wheel-style 50/50 random), shows the card art (`Assets/capital/fortune/<id>.jpg`) with name + lore meaning + buff description + 6h countdown. The next card waits for the later of the drawn card's 6 h and the next 12:00 (since 2026-10-09; a flat 24 h before, which is why `lastFortuneDrawAt` is its own field). Since 2026-10-10 a running free card can be dispelled («🕯 Відчарувати», 30🪙), and only then one final second card drawn («🔮 Друга карта», 20🪙) — `FortuneStage`. UI handles 3 states: can-draw / cooldown-with-buff (active card + dual timer) / cooldown-only. Active fortune line surfaces in the profile (`🔮 <Card> · HH:MM`). Effects compose into User.effectiveAttack/Defense/Crit/Dodge/Accuracy + User.grantXP + ExplorationService.rollStep (loot weight) + VigorService.drain (drain multiplier). Inline `[🔙 До столиці]` button always present on entry + reveal. **Master (Phase 6.5, expanded 2026-05-22)** — the game's first real silver sink. Entry `[🛡 Buy][⚒️ Repair][✨ Improve]`, plus the weapon lesson (tier 1 → 2) once the player's level opens it. **Buy** sells the Forester set — the only armour source since 2026-09-28, when the workshop stopped making it — at 810🪙 a set since 2026-10-05 (`MasterCatalog.armorForSale`; 485 before, ×5/3 with the durability). **Durability**: armor + the main-hand weapon carry `durability`/`maxDurability` on `InventoryEntry` (`AddGearCondition` migration). Since 2026-10-05 a fresh piece starts at its item's own `maxDurability` (the Forester set 50), and a weapon at its ladder's tier (30 → 180 via `WeaponUpgradeCatalog.durabilityByTier`). Each fight spends a wear *budget* (win ½ / loss 2 / flee 1 since 2026-10-24, a fraction rolled per fight; was 1 / 3 / 2 — model C) point-by-point across the shared armor+weapon pool via `GearConditionService.drainEquippedGear` (active `CombatController` + passive `PassiveExpeditionService`). At 0: **armor is broken** (0 stats, and since 2026-10-11 it no longer counts toward its set), the **weapon keeps half its stats** (lore: the King's weapon can't break) — both via `EquipmentService.contributedStats`. **Repair**: armor restores to (max−1); a full repair of a fresh piece from 0 costs ¼ of its buy price (since 2026-12-23; ½ before), so a point costs price × 0.25 ÷ the piece's starting durability (slow wear→rebuy); the weapon restores to full at ½🪙/point (1🪙 before 2026-12-23) with **no** max shave, under a class-flavoured button (🗡 Sharpen blade / 🏹 Restring bow / 🔮 Re-empower staff). **Enchant** («✨ Покращити» — the player-facing word is «покращення», never «заточка») is the armour's ladder since 2026-10-06 (`spec-items.md` §11): level N budgets the piece at item level 5 / 10 / 15 / 20 / 25 with 75% of the curve's growth (`EnchantLadderRules.scale`, the weapon ladder's law), cap **+5**, so the Forester set climbs 🛡19 ❤️29 → 🛡55 ❤️83. It is gated by its PRICE alone — 50 × level² silver a piece (50 / 200 / 450 / 800 / 1,250) plus hides, no player level, no chance of failing — and the card prints the stat deltas. It used to add a flat +DEF plus a class-identity stat (May; a flat bonus is 267% of a level-1 chest and 14% of a level-40 one), then `1 + 4% × level` of the piece's own stats (Phase 6) — which on item-level-1 armour rounded to nothing for thirteen of the set's twenty purchases. All run through `MasterService` (typed result enums). The repair banner reads `(cur/max)`. Every buy/repair/enchant tap first opens a **confirm prompt** (`✅ Yes` / `❌ No`, restating item + cost, and since 2026-10-11 the silver line «✅ 🪙 Срібло (є/треба)» under it — `RequirementLine.silver`, as on the market's lot confirm and the fortune teller's dispel) to guard against accidental taps — `master:*ok:` callbacks run the action, `No` returns to the list; list buttons stay terse (buy keeps the price for comparison, repair shows durability, enchant the level step). **2026-05-21**: capital result banners no longer carry an inline `[🔙 До столиці]` button (`backToCapitalBannerKB` removed) — the persistent capital reply-keyboard is always visible, so a banner is just `✅/❌ text`. `onCallbackQuery` forwards unknown callbacks (`journal:`, stale `explore:` / `combat:`) to `MainController.onCallbackQuery` instead of returning false — quiet handling instead of "Unsupported content type." **Market (Phase 6.5, 2026-05-28)** — the first player-to-player feature. `onMarket` opens `showMarket` (photo + silver + active-lot count + `[🛒 Buy][🏷 Sell]` / `[📦 My lots]` / back). Listing accepts only **stackable** items (gear excluded) and **escrows** the units off the seller's bag onto a `MarketListing` row, charging a flat `MarketCatalog.listingFee` (5🪙, non-refundable — the silver sink). The buy board is **item-grouped two-level**: Level 1 one row per distinct item (`<item> · lots: K · from 🪙U`, via `MarketListing.itemSummaries` excluding own), tap → Level 2 that item's lots **cheapest-per-unit first** (`×N · 🪙total (🪙U/ea) · @nick`) → confirm → buy. Buying (`MarketService.buyListing`) debits the buyer, credits the seller, delivers the items, deletes the lot, and pushes the seller a "sold" notification (fire-and-forget, PlotProductionService pattern); a raced double-buy surfaces as "already sold". Selling is a two-prompt flow (quantity → price, fee shown in the price prompt) via `EphemeralChatState.PendingMarketListing` + `unmatched` text intercept; My-lots cancels with one tap (`cancelListing` returns the units, fee kept). `Assets/capital/market.jpg` isn't supplied yet → `sendCachedPhoto` text fallback (drop the art in later, it auto-caches). **Trade / Обмін (Phase 6.5, 2026-06-10)** — a synchronous MMO-style player-to-player exchange reached via the Market's `[🤝 Обмін]` button, driven by the in-memory `TradeStore` actor + `TradeService` atomic swap (see those files below). Flow: presence lobby → invite → accept → both bags open (toggle stackables/gear + `[🪙 Срібло]`) → stage-1 `[✅ Погодити]` → combined-offer screen → stage-2 `[✅ Підтвердити обмін]` → commit; gear travels as the exact `InventoryEntry` row (enchant/durability/tier preserved), bound starter weapon excluded. Both trade screens print the player's own purse (`capital.trader.silver_balance`, the same line the trader and the Master use) — the stake button only ever showed what was already staked. **2026-06-15 post-playtest polish:** the whole feature is the "Базар" (uk renamed Ринок→Базар); `mutateBuilding` resets only the editor's ready-flag so each player taps «Погодити» once even while the partner keeps editing; a successful trade posts a permanent per-side "gave/got + with-whom" record at the bottom of the chat as history; transient numeric input prompts delete on submit while banners + the record stay. **Guildhall (Phase 7.1):** a `🏰 Гільдії` reply button sits on the capital keyboard; tapping it flips `routerName` to `"guild"` and hands off to `GuildController` (full controller, not an inline sub-flow — see its entry above), with `guild.button.back` returning to the capital screen. Every place in town has its own screen; the stub renderer that once loaded `Assets/capital/<id>.jpg` for them was removed on 2026-10-12. Phase 8.3 added the Arena entry (hands off to `ArenaController`), and Phase 9.2 put a `[📜 Замовлення]` quest board on the Trader / Master / Innkeeper menus — one job per NPC per game day, **taken at the NPC before it starts counting** (`quest:take:<npc>` → `QuestService.accept`; `record` ticks nothing for a job that was not accepted), then turned in or claimed right there. Each job carries a `minLevel` and the pool is filtered before the daily hash, so the jobs whose materials live at km 11 (iron) or behind an estate room are simply not offered early. Six early forage deliveries (lumber / berries / nuts / river pebble) were authored alongside the bands so a level-1 board still offers three jobs per NPC rather than the same one every day; pools are five deep each. Rewards are authored at level 1 and scaled at payout by `ProgressionMath.questReward`: silver +1.5% a level, XP on the `mobXP` exponent (a job stays worth the same number of kills), Vigor on the pool it refills. **2026-09-18 — the innkeeper's job also teaches cooking:** `recipes.json` → `unlocks` is a ladder of `{recipeId, npc, minEstateTier}` rungs, and finishing a job pays the lowest rung the player has earned and does not know (`RecipeUnlockDTO.next`), written by `QuestService.payOut` alongside the silver. No screen announces it in advance (2026-09-19): the board and the journal quote silver and Vigor only, and at the payout the innkeeper says his line in a message of his own, with the shared `quest.recipe_learned` line under it — a recipe is not scaled, because it is not a number.
   - `InventoryController` — tree navigation; root shows all 5 category buttons with counts plus a fullness indicator (`X/Y slots` where `Y` reads from `User.bagTier` via `BagCatalog.capForTier`); drill-down renders each item as an inline button plus a type-specific action. Tapping a non-gear item opens a lore modal; tapping **gear** opens a full HTML **detail card** sent as its own message (Phase 6.5, 2026-05-22) — name (+tier for weapons), lore, full-condition stats (tier-aware; armor folds in the enchant + class bonus via `EquipmentService.nominalStats`), and a condition block (`Durability dur/max`, a broken/dulled warning at 0, enchant level). Food/potion consume via VigorService; gear is shown per-row (each physical unit is its own button, no `× N` aggregation) and toggles between 🛡 Equip / ❌ Unequip via EquipmentService, with a persistent per-item icon via `Item.icon`; artifact placeholder until TBD. Gear-row labels stay clean — only a plain `+N` enchant suffix (no icon); durability lives in the detail card and the Master repair screen, not crammed into the button. **Phase 5.3d + per-unit pivot (2026-05-12)** — bag slot cap is per-user, starting at 25 (T1 Linen Sack) and reaching 85 at T6 (Grandmaster's Pack) through Workshop upgrades via `BagUpgradeService`. Each carried unit takes a slot (so `hide × 6` is 6 of those slots — used to be 1 row pre-pivot). Existing rows beyond the new cap stay readable; the limit only blocks new inserts past the limit (same policy as the warehouse cap). Developer accounts (`User.isDeveloper`) bypass the cap entirely — counts still show in the UI (`60/25`), inserts are not refused. Action acknowledgments (eat, equip, unequip) post as a standalone `✅ ...` banner under the inline keyboard via `postStatusBanner` — chat carries only the latest banner since each new one deletes the previous; warnings (raw food, full backpack, empty category, etc.) appear as Telegram modal alerts the player has to dismiss with OK — neither uses the narrow top-strip toast.
   - `CombatController` — Phase 4.1 + 4.2 + 4.3.1 + 2026-05-18 round counter — turn-based PvE duel triggered when active-mode `rollStep` rolls an encounter, plus a Phase 5.1 Training Mode for the estate's Training Ground (a plot until 2026-09-27, a room of the house since). The status card surfaces a `🌀 Раунд N` line once the player has taken at least one action (encounter intro stays clean) — counter lives in `ExplorationState.combatRound` (nullable Int), bumped in `finishRound` before render, cleared by `endCombat`. **Combat is reply-keyboard driven (2026-05-27 switch from inline):** the main keyboard `[Attack][Defend] / [🪄 Techniques][Flee]` is a `TGReplyKeyboardMarkup` that REPLACES the player's previous keyboard (exploration's, or none during registration) for the duration of the fight and is restored to the prior controller's keyboard on victory / flee / death. **The techniques button only appears from the earliest technique gate** (`techniquesUnlocked` — the lowest `requiredLevel` in `tuning/combat.json`); below that the second row is just `[Flee]`, since the submenu behind the button could only say "nothing yet". Actions are matched by button text (registered per class × locale in `attachHandlers`, like exploration's `[Step]/[Bag]`), with class-flavoured labels (warrior = Slash / Parry / Retreat; archer = Arrow / Dodge / Hide; mage = Magic / Barrier / Teleport). Free-form text gets a one-line `combat.in_progress` nudge via `unmatched`. A legacy `callback_query` handler stays only to gracefully recover inline combat buttons lingering in chat history from before the switch. Tapping `[🪄 Techniques]` sends a fresh message with a class-flavoured sub-keyboard — Special Attack / Special Defense / Super stance — listing **only the techniques usable right now** (learned AND with uses left); a `[🔙 Back]` row returns to the main keyboard. Remaining uses (`× N`) show in the message body, not the button label (labels stay static so text routing matches). **Phase 5.3e** gates each kind behind `LearnedTechnique`; unlearned / spent techniques are simply hidden (no `🔒` button), and when none are usable the menu re-sends the main keyboard with a `combat.tech.none_available` note. The per-fight budget itself is per-user-level via `CombatService.initialUses` — 1/1/1 early, bumping to 2 at L17/L20/L21 per kind. Phase 4.2 techniques: warrior (🪓 Cleave / 🏰 Iron Bulwark / 🩸 Bloodlust), archer (🎯 Vital Shot / 🌑 Shadow Veil / 🦅 Hawk's Eye), mage (🔥 Soulfire / 🪞 Mirror Ward / ✨ Arcane Resonance). **2026-09-27 rework**: raising a stance is a strike (`strikeRound` — the tap swings with the stance up and the enemy answers; it used to charge Vigor and hit nothing), every special defence strikes back (Shadow Veil's knife — the archer's Defend chip until 2026-10-27, its own 15% since — Mirror Ward cannot be missed), no technique blow exceeds an ordinary crit (Vital Shot ×1.5, validator `tuning.combat.effect_crit_above_standard`), and the kit is tuned so it shortens an elite fight by ~20% for every class. Every finished forest fight writes a `fight_log` row. Stance + special-atk + special-def modifiers all compose into the same `CombatService.applyAttack` primitive (which delegates to `CombatMath` in `ROISim` since Phase 8A — the bot and the balance simulator run the same lines), and **every lift is a multiplier of the character's own stat**, never a flat bonus; vigor drains scale by stance multiplier; persistent effects (Iron Bulwark armor-split next swing, Shadow Veil lingering **dodge ×2.0**) tick down via `tickDefenseEffects()`. Basic Attack (−2 vigor) runs `applyAttack` both directions; basic Defend (−1) branches by class (`CombatService.Defend` namespace): warrior chip-damages 40% × ATK and doubles effective DEF for the round (canonical parry), archer chip-damages 45% (knife flick while hiding) and gets **dodge ×2** for the round with single DEF, mage sparks back 30% and the landed enemy hit is multiplied by `0.7` (30% damage reduction) — the owner's numbers of 2026-10-27, worth the same against an on-level beast and still below an Attack tap; Flee (−3 base) uses class-specific success chances via `CombatService.fleeChance(forClass:)` — warrior 40% / archer 70% / mage 90%, with mage paying +2 vigor for the teleport. Failure triggers a forced full-damage counter. Victory awards loot via `ExplorationService.awardEncounterDrops` and hands the player back to ExplorationController at the same km; defeat shares `handleDeath`. The same controller also drives the registration tutorial fight (rabid dog) — `Registration.handleCombatEnd(won:)` routes back into the registration flow when `session.registrationStep < User.registrationDoneStep`. **Training Mode** (entered from the Training Ground, a room of the house since 2026-09-27): clean damage on player swings (`cannotMiss = true`, enemy DEF treated as 0), no vigor drain, no enemy counter, dummy auto-revives on HP 0. Since combat now owns the reply keyboard, `handleTrainingSpar` flips `routerName` to `"combat"` (like a real fight) so the combat keyboard's text buttons reach this controller; `[Flee]` is replaced with `[🚪 Exit]` (`combat.button.training_exit`), and `onTrainingExit` restores `routerName = "estate"` plus the main reply keyboard (attached to the exit banner) before re-rendering the Training Ground room (`EstateController.renderTrainingGround`). **Phase 5.3a XP-on-victory landed**: `finishVictory` grants `User.xpFromKill(enemy, playerLevel:)` — the enemy's `xpReward` from `content/data/enemies.json`, 13 for creature №1 up to 780 for №14 since tier 2 (2026-10-02), paid in full at any player level because the level-gap multiplier is 1.0; training dummy = 0 and appends a `📊 +N XP` line to the victory message; a level-up follows as its own bubble (`LevelUpBanner`, every level-derived stat with its delta) rather than a suffix; registration tutorial fight skips the grant (still narrative-only). **Phase 5.3e**: `beginCombat` takes per-fight uses derived from the player's level via `CombatService.initialUsesForUser`, and the technique handlers defensively re-check `LearnedTechnique.has` before executing — stale callbacks for unlearned kinds get the same `combat.tech.locked` alert as the submenu buttons. Per-enemy AI hooks, status effects (rabies), and combat log persistence live in the `Future / Backlog` section of `TODO.md`.
   - `GuildController` — Phase 7.1 (Guilds). Reached from the capital's `🏰 Гільдії` reply button, which flips `routerName` to `"guild"` (this controller then owns the reply keyboard, like CombatController). Top-level nav is a membership-branched reply keyboard — guildless: `[➕ Found][📜 List]` / `[🔙 Capital]`; in-guild: `[👥 Members][🏦 Vault]` / `[🏰 House][🪙 Treasury]` / `[⚙️ Manage][🔙 Capital]`. Drill-downs use inline buttons + text prompts via `EphemeralChatState.PendingGuildInput`. Features: **found** (silver sink `GuildCatalog.foundCost` 500🪙 + player-level gate 30 since 2026-10-07 (was 5); tag left empty, the game creator assigns it manually via DB to avoid bad abbreviations — the name prompt tells the player to message `@TGUserName`), **invite** (leader/officer → nickname/@username prompt → push notice; invitee accepts/declines from the guildless home invites list), **roster** (role-sorted, 👑/🎖/🧑 badges), **kick / promote / demote** (leader manages officers+members, officers kick members only; officer cap 2), **leave / disband** (leader must disband), **item vault** (`🏦` — stackables only, deposit any member / withdraw leader+officers, `vaultUnitCap` 3000), **silver treasury** (`🪙` — deposit any member / withdraw leader+officers, the existing `Guild.treasury` field). All transactions in `GuildService` (typed result enums); cross-player notices are fire-and-forget pushes.
   - `ArenaController` — Phase 8.3 (Ристалище). Entered from the capital's `⚔️ Ристалище` button, which flips `routerName` to `"arena"` so the controller owns the reply keyboard for the duration. Real-time PvP duel played in simultaneous rounds since 2026-10-03 — both fighters choose blind, a 15 s clock defends for whoever has not, and both blows land together (`DuelMath`; the alternating duel gave the challenger 60–66% of mirror duels). The choices are a cycle of three — Attack beats the class special attack, the technique breaks Defend, Defend turns Attack — so only players who have learned the special attack are admitted: `ArenaStore` (in-memory actor holding lobby presence, pending challenges and live duels) rolls the dice inside the actor so roll and HP mutation stay atomic; `ArenaService` does the DB side (match validation, Honor ELO, stake settlement with the Crown's tithe as a silver sink). Daily fight budget resets on the `GameDay` boundary.
   - `GlobalCommandsController` — `/help`, `/terms`, `/paysupport` and the developers' commands (work from any state). `/settings` moves the player and `/menu` (older name `/buttons`) gives back the keyboard of the screen they are on, so each screen answers both in the per-user chain (`TGControllerBase.openSettings` since 2026-12-06, `.restoreKeyboard` since 2026-12-08). `/menu` was added 2026-05-18 alongside `bot.setMyCommands(...)` at startup so the commands surface in Telegram's hamburger menu (the ≡ button left of the input field). Discoverable escape hatch for stuck players + cross-device kb mismatch (player opens chat on phone with stale estate buttons while their routerName moved to capital).
3. **Context** — passed to every controller; holds the bot instance, DB handle, localization (Lingo), user session, and parsed command arguments.

---

## 📁 Project Structure

> **Content is data.** Since the pre-release rebalance the game's rosters live in
> `content/data/*.json`, not in Swift arrays — the `*Catalog` types are façades
> over a validated snapshot loaded at boot. See `.memory/content-pipeline.md`.

```
Modules/                          # Content pipeline (Foundation-only — no Fluent, no Telegram)
├── ROIContent/                   # DTOs · ContentLoader · ContentValidator · GameData snapshot · LocaleIndex · pure rules the tests reach (`QuestCarryOver`, `WeaponLadderRules`, `KingChainReseat`, `EnchantLadderRules`, `FortuneStage`, `FortuneDeck`, `PlayerNameRules`, `LeaderboardPaging`, `TelegramHTML`, `ForestHorizon`, `ForestMix`, `DeathWipe`, `ExpeditionHaul`, `HomeHaulMath`, `GiftCommand`, `FriendPaging`, `PlotBuildCost`, `PlotLevels`, `ScreenWidth` (inline buttons as wide as their text), the Christmas event's `EventCub` / `EventCarolsDeer`)
├── ROITelegram/                  # 2026-12-22 — both bots' way to Telegram: HummingbirdTGClient · TelegramAPIError · PollWatchdog · DotEnv+Env
├── ROISim/                       # The combat/progression/budget MATHS (CombatMath · ProgressionMath · BudgetMath)
│                                 #   + DuelMath (the arena round) · PassiveRoute (the governor's walk) · VigorMath (a spend's luck) · WearMath (a fight's wear) · RepairMath (the Master's repair prices) · HealingMath (the rest at the estate and its timer) · TripStreak (no third trip in a row) · EnemyGenerator · FightSimulator · the balance report · SplitMix64
└── roi-content/                  # CLI — `swift run roi-content validate [--strict]`
                                  #       `swift run -c release roi-content simulate [--strict]`
                                  #       `swift run roi-content spec <table>`  (the spec tables)

Tests/ROIContentTests/            # 981 tests (2026-12-29); fast, since Fluent/Postgres/Telegram are out of this graph

content/data/                     # SOURCE OF TRUTH for game content
├── manifest.json                 # schemaVersion · contentVersion
├── items.json · enemies.json (+ archetypes) · recipes.json
├── rarities.json · sets.json
├── weapon_upgrades.json · bags.json · estate_upgrades.json
├── trader.json · tavern.json · market.json · guild.json · arena.json
├── master.json · plots.json · fortune.json · quests.json · zones.json
└── tuning/                       # BALANCE, separate from content
    └── combat · vigor · exploration · progression · economy · time · budget
```

> **Balance lives in `content/data/tuning/`.** Hit chance, the absorption curve, the XP
> curve, Vigor costs, gear wear and every duration are data, not constants. The item stat
> budget (`budget(itemLevel, slot, rarity)`) bounds every equippable piece, and the
> validator refuses an overspend — which is what makes adding items safe rather than a
> slow power creep. `swift run RestOfIryna --content-digest` prints four live checks,
> including the design's reference character rebuilt from the budget.
>
> **`swift run -c release roi-content simulate` measures those tables.** It rolls the
> same `CombatMath` the bot calls over levels × archetypes × classes × play profiles ×
> gear offsets and reports time-to-kill, the p90 tail, pace to the level cap and the
> shipped bestiary against its own archetype contract. The digest says what moved; the
> simulator says whether the move was survivable.
>
> Dev-only `/reload` hot-swaps the bundle without a restart (`parse → validate →
> live-check → build → install`; a refusal leaves the running game untouched). Locale
> strings are the exception — those still need a restart.

```
RestOfIryna/
├── Swift/
│   ├── Controllers/              # Bot controllers (game screens)
│   │   ├── AllControllers.swift
│   │   ├── MainController.swift
│   │   ├── RegistrationController.swift
│   │   ├── SettingsController.swift
│   │   ├── GiftScreen.swift # 2026-12-19 — the developer's `/silver <amount> <nick>`, `/give <count> <id> <nick>` (onto the warehouse) and `/items <word>`: a preview with «✅ Надіслати», a one-time question, the player's standard line
│   │   ├── GlobalCommandsController.swift
│   │   ├── ExplorationController.swift   # Phase 3.1 active exploration (step/bag/return/death; the return names «Принесено:» since 2026-10-23) — encounters now hand off to CombatController; at 0 Vigor the forest edge explains what hunger costs (`modePrompt`, 2026-10-08); the 🏕 picker prints each run's depth and the waiting screen where the governor is (📍, 2026-10-12)
│   │   ├── CombatController.swift        # Phase 4.1 + 4.2 turn-based PvE duel — Attack/Defend/Flee + [🪄 Techniques] submenu (Special Atk / Special Def / Super) with per-fight budget; registration rabid-dog tutorial fight
│   │   ├── EstateController+Wagon.swift  # 2026-11-08 — the wagon in the yard, reached from the warehouse: its list and cards load from and unload to the warehouse; the warehouse cap holds
│   │   ├── EstateController.swift        # The estate: Root → House (Workshop · Kitchen · upgrades) / plots, warehouse, per-level artwork. **2026-09-17**: claiming a slot is a two-step now — `estate:plot:type:` draws the picked type's card and asks, `estate:plot:build:` is the only writer (nothing in the code can undo a claim), and every «what it costs / what you have» line on its screens renders through `RequirementLine`
│   │   ├── CapitalController.swift       # Phase 6.0–6.5 — travel-gated hub, split across two streets since 2026-09-20 (👑 Замкова: Базар / Ристалище / Гільдії / Палац · 🏘 Поділ: Крамар / Майстер / Шинок / Ворожка · the square holds only the two roads); Trader (buy/sell + ✏️ N) + Tavern (food + dice/darts) + Fortune Teller + Master (armor buy/repair/enchant) + Market/Базар (player-to-player listings + 🤝 Trade); 1 stub left (Arena); since 2026-12-15 the square ends with «Чат гри», a link to `chat.url`
│   │   ├── CapitalController+Brychka.swift # 2026-12-17 — the Brychka in the Chancellery: the card, the length's question and the hire (`spec-brychka.md`)
│   │   ├── CapitalController+Skakun.swift # 2026-12-17 — the Skakun in the Chancellery: the card, the length's question and the hire (`spec-skakun.md`)
│   │   ├── CapitalController+Compass.swift # 2026-12-17 — the Compass in the Chancellery: the card, the question and the purchase (`spec-compass.md`)
│   │   ├── ExplorationController+Compass.swift # 2026-12-17 — the Compass on the walk: the edge's needle, the find, the stash's list, leaving the km
│   │   ├── CapitalController+Renames.swift # 2026-12-16 — the Chancellery's rename charters: the card, the typed name's question, the preview and the seal (`spec-chancellery.md`)
│   │   ├── CapitalController+Treasury.swift # 2026-10-11 — the palace's «🟡 Канцелярія» (code: `treasury`): the Chancellery, the class change card, the «now → after» preview and the purchase, each a caption edit of the palace photo; screens built by pure functions a rehearsal reads
│   │   ├── StarShopScreen.swift # 2026-12-04 — «⚙️ → 💛 Донат» («💛 Допомога грі» until 2026-12-15): zlatnyks for Telegram Stars — the balance, the packs, the owner's contact; the terms with «✅ Погоджуюсь» before the first purchase; the `XTR` invoice (`spec-stars.md`)
│   │   ├── HomeHaulScreen.swift # 2026-12-19 — «📦 Викласти на склад» under a return's «Принесено:» (the walk's door, the 🏕 report, a death under Сонна настоянка): the offer, the send, the tap (at the manor only); claimed in Main's callback chain
│   │   ├── ReferralScreen.swift # 2026-12-05 — «⚙️ → 👥 Запросити друзів», its own screen since 2026-12-15 (a block on the support screen before): the link, the friends, «🎁 Забрати», «📤 Поділитися» (`spec-referrals.md`)
│   │   ├── HelpScreen.swift # 2026-12-06 — the player's guide: `/help` and «⚙️ → 📖 Довідник», sections and topics in one message; since 2026-12-15 «⚖️ Правила гри» under the menu (a link to `rules.url`) and no link preview on any page; since 2026-12-19 a long list on pages with arrows (`help:<section>:<topic>:<part>`: the beasts by the forest's bands, the estate's levels five a page)
│   │   ├── CapitalController+Flask.swift # 2026-10-30 — a holiday's reveal in the palace (Велесова ніч): the story and the scribe under the palace card until the flask is taken; «🩸 Взяти флягу» (`event:flask:<event>`, claimed in `MainController`) makes the empty `event_blood` row that lets a walk through the manor's gate
│   │   ├── CapitalController+Rewards.swift # 2026-11-01 — a holiday's prizes in the palace after the close: the King's words, the place and «💰» under the palace card, «🎁 Отримати нагороду» (`event:reward:`, claimed in `MainController`)
│   │   ├── CapitalController+Stable.swift # 2026-11-08 — the stable on Поділ (`content/spec/spec-wagon.md`, `spec-horse.md`): the Rysak «🐴 Рисак» and the wagon «🫏 Віз» hired for 1 год / 3 год / 1 день / 7 днів, a column each, each asked first; the answer names its length and price
│   │   ├── CapitalController+Tinctures.swift # 2026-11-07 — the fortune teller's tinctures (`content/spec/spec-tinctures.md`): «🧪 Настоянки» on her screen opens the list in the same bubble, a card counts the BAG and her fee, «🧪 Зварити» and «📌 У нотатник» under it
│   │   ├── CapitalController+TellerBuys.swift # 2026-12-23 — what the fortune teller buys (`content/spec/spec-teller-buys.md`): «💸 Продати» on her screen; the question and the sale are the trader's
│   │   ├── CapitalController+Smelt.swift # 2026-12-23 — «🔥 Виплавити залізо» at the Master (`content/spec/spec-master-smelts.md`): the card and its two buttons; his smelting lesson (§8)
│   │   ├── ExplorationController+Manor.swift # 2026-10-29 — a holiday's manor on the walk (Велесова ніч): the entrance at its km, the gate's question, a step deeper that is always a fight, the step back refused, the close that walks the player out
│   │   ├── ExplorationController+Winter.swift # 2026-12-01 — winter on the walk (`content/spec/spec-winter-forest.md`): the ice and the silver's winter lines, the hunter's fire (roasts raw meat) and the trader's sled (a hand for silver), each once a walk
│   │   ├── ExplorationController+Cub.swift # 2026-12-03 — the Christmas wolf cub on the walk (`content/spec/event-christmas-2026.md`): the find on km 1–5 with «🐾 Забрати додому» under the step, the cub's lines at the edge, under a step and on the death screen
│   │   ├── ExplorationController+Deer.swift # 2026-12-03 — the wondrous deer (`event-christmas-2026-part2.md`): a km a day per player, the tracks, the meeting without a fight (2026-12-06), «🙇 Вклонитися» / «Вбити» with the class's attack icon (`killIcon`, 2026-12-20; «🏹 Стріляти» before) / «🚶 Піти», the golden antler sold at the winter sled
│   │   ├── CombatController+Cub.swift # 2026-12-03 — the cub's chase-off «🐺 Прожени!», once a walk from the teen stage: the fight ends with no kill (`fight_log` outcome `chased`), a quarter of the XP since 2026-12-22
│   │   ├── EstateController+Cub.swift # 2026-12-03 — the cub's card in «🏠 Дім»: its stage, «🤍 Турбота», feed (raw meat, bag then warehouse, one transaction) and stroke once a game day
│   │   ├── EstateController+Carols.swift # 2026-12-03 — the host's window: «🕯 Засвітити вікно» (a bowl of kutia), its status line on the manor's screen, the antler's note
│   │   ├── CapitalController+Carols.swift # 2026-12-03 — «🌟 Колядувати» at the palace: the lit windows by nick, ten a page (2026-12-24), the plot picked before the road
│   │   ├── MainController+Carols.swift # 2026-12-06 — the caroler's «🎶 Заколядувати» at the host's window from any screen (`crs:`); the host's «🙏 Подякувати» / «🎁 Обдарувати» (`crl:`) went 2026-12-20
│   │   ├── InventoryController.swift     # tree nav root → category; inline Use/Eat/Equip action buttons; while a passive run is out the bag is the governor's — shown, never changed (2026-10-12)
│   │   ├── GuildController+House.swift # 2026-12-27 — the guild's house: the building, the common table, the week's tasks, handing over (`content/spec/spec-guild-house.md`)
│   │   ├── GuildController+Requests.swift # 2026-12-29 — asking to join a guild: the card, the requests, the notice's answer
│   │   ├── GuildController.swift         # Phase 7.1 — capital Guildhall (routerName "guild"): found/invite/roster/kick/promote/demote/leave/disband + item vault + silver treasury
│   │   └── ArenaController.swift        # Phase 8.3 — capital Arena (Ристалище), routerName "arena": lobby challenge, real-time duel in simultaneous rounds (lines from the viewer's side, the result screen opens with the final round), Honor ELO, daily fight budget on the GameDay boundary
│   │
│   ├── Models/                   # Fluent ORM models + catalog façades (roster data lives in content/data/*.json)
│   │   ├── User.swift
│   │   ├── AllowedUser.swift     # 2026-09-08 — `allowed_users`: who the bot answers at all (telegram_id UNIQUE, username, source seed|invite|open|manual — `open` = walked in through the open door, `ROI_OPEN_ACCESS`, 2026-10-07). Replaced the hardcoded allowedUsers array; preserved by WipeForRebalance
│   │   ├── FightLog.swift        # 2026-09-27 — `fight_log`: one row per finished forest fight (win / death / flee) with its Vigor, HP, biggest blow and what each technique did. Gathered between taps as `CombatTally` JSON on `exploration_state.combat_tally`, written once at the end
│   │   ├── KingProgress.swift    # 2026-09-21 — `king_progress`, one row per player and two numbers in it: `decree_index` (a position in `KingCatalog.chain`, so every decree before it is done and paid, the one at it is open) and `counter` (the open decree's counted event, cleared on every advance so nothing accumulates ahead of time). Created lazily at decree 0 — no backfill, so an existing player starts at the top and walks the backlog one decree at a time Since 2026-10-04 also `ready_notified_index`, the position the watchman last announced as ready.
│   │   ├── KingCatalog.swift     # 2026-09-21 — façade over `content/data/king.json`. `chain` is NEVER sorted or filtered: the array's order is the order the player walks it, and `decree_index` is a position in exactly this array
│   │   ├── Item.swift            # Item/GearStats types + ItemCatalog façade + ItemDisplay (roster in content/data/items.json; `EquipmentSlot` moved to ROIContent in rebalance Phase 8) — Phase 5.2 added the Forester's leather set; Phase 5.2.1 added the cooked dishes + `Item.teachesRecipe`; nine dishes ship now — three starters, six taught by the innkeeper's `unlocks` ladder — and the five recipe scrolls were deleted 2026-09-18 because nothing ever granted one
│   │   ├── Recipe.swift          # Recipe types + RecipeCatalog façade (roster in content/data/recipes.json) (RecipeCategory forge/tannery/kitchen — the tannery holds armour PATTERNS since 2026-09-28, kept for salvage and never crafted; RecipeIngredient, RecipeOutput, Recipe, RecipeCatalog) — Phase 5.2 + 5.2.1. Phase 6.5 (2026-05-22) raised the Forester set cost + added iron (40🦴 + 8🔩 for a full suit) to track the premium Master prices
│   │   ├── LearnedRecipe.swift   # Phase 5.2.1 — Fluent model: per-user scroll-learned-recipe set (user_id, recipe_id, learned_at). has/add/allIds helpers; always-available starters live in RecipeCatalog.starterRecipeIds, not here
│   │   ├── RecipeNote.swift      # 2026-10-10 — `recipe_notes`: a price card pinned to the journal, as `kind · ref · target` (the THING, never a row — the enchant's is the piece + the level, since a warehouse trip re-creates the row); `Kind` and `Key` are the card ↔ note identity. Never a copy of the price
│   │   ├── TrainingGroundCatalog.swift # 2026-09-27 — façade over `training_ground.json`; a level's player-level floor is its technique's `combat.json` row
│   │   ├── Wagon.swift # 2026-11-08 — the hired wagon (`wagons`) and its cargo (`wagon_cargo`); where it is follows from the player, unless they rode off without it
│   │   ├── WagonCatalog.swift # 2026-11-08 — façade over `stable.json`'s wagon: its places and its lengths
│   │   ├── Horse.swift # 2026-11-09 — the hired Rysak (`horses`): when its hire ends and the end already announced
│   │   ├── HorseCatalog.swift # 2026-11-09 — façade over `stable.json`'s horse: its crossing and its lengths
│   │   ├── SkakunCatalog.swift # 2026-12-17 — façade over `stable.json`'s Skakun: its crossing and its lengths in zlatnyks
│   │   ├── HomeHaul.swift # 2026-12-19 — the list under the latest return's «📦 Викласти на склад», one a player, with the message's text and id
│   │   ├── TavernRecord.swift # 2026-12-22 — wins and streaks at dice and darts, for the chat bot's card
│   │   ├── DeathStash.swift # 2026-12-17 — the last death's bag on its km and its rows (`spec-compass.md`)
│   │   ├── TreasuryCatalog.swift # 2026-10-11 — façade over `treasury.json`: what zlatnyks buy, in list order; a `TreasuryKind` is the code that carries an entry out
│   │   ├── ZlatnykPurchase.swift # 2026-10-11 — one row per Treasury purchase, written in the purchase's own transaction; history, not in `LiveReferenceQuery`
│   │   ├── EventCatalog.swift # 2026-10-29 — façade over `events.json`: a holiday's phases (the capital's look from `artFrom` / the manor open / over) and its manor creatures, every level's line solved at install
│   │   ├── EventBlood.swift # 2026-10-29 — the flask (`event_blood`, outside the bag, so a death never takes it) and the notice log (`event_notices`, one row per notice sent)
│   │   ├── EventCub.swift # 2026-12-03 — a player's wolf cub (`event_cubs`): the find's game day, «🤍 Турбота», the days last fed and stroked; its stage is derived, never stored; `event_id` in `LiveReferenceQuery`
│   │   ├── EventHolidayRows.swift # 2026-12-03 — the Christmas event's part 2: `event_light` (the 🌟 ledger, added by one SQL statement), `event_deer`, `event_windows`, `event_carols`
│   │   ├── LearnedTechnique.swift # Phase 5.3e — Fluent model: per-user known-technique set (user_id, technique_id, learned_at). IDs are class-agnostic (`special_atk` / `special_def` / `super`); player's class resolves the concrete technique in combat. has/add/allIds mirror LearnedRecipe.
│   │   ├── InventoryEntry.swift  # per-user item stacks in the backpack (DB) + helpers. Phase 6.5 added gear `durability`/`max_durability` (a fresh row is stamped by `GearState.fresh(for:)` with the item's own starting durability since 2026-10-05 — `maxDurability` from items.json, a weapon's ladder tier 1, 0/0 for what nothing wears) + `enchant_level` (armor, cap 5) columns
│   │   ├── WarehouseEntry.swift  # per-user estate storage (separate table from inventory) + remove helper (Phase 5.2)
│   │   ├── ExplorationState.swift # one row per expedition — active or passive (user_id unique, stepsDeep, mode, ends_at, report_json, running_report_json, visited_rooms)
│   │   ├── Enemy.swift           # Enemy types + EnemyCatalog façade (roster in content/data/enemies.json) — 14 wilderness animals numbered by depth (tier 2, 2026-10-02; spec `content/spec/spec-bestiary.md` §10) + 2 non-exploration mobs (training_dummy, rabid_dog tutorial fight); since 2026-10-03 a spawnable creature fights with HP and ATK × the estate tier's strength (`scaled(forEstateTier:)`, §11); since 2026-10-20 the rabid bear and the rabid pack (`beyondHorizon`) also roam every km past the horizon at km 49 (`ForestHorizon`, §12)
│   │   ├── Plot.swift            # Phase 5.1 — Fluent model for estate plots (user_id, slot_index, plot_type, tier, last_harvested_at, notified_full)
│   │   ├── PlotCatalog.swift     # Phase 5.1 — plot type config over `plots.json` (Farm / Lumberyard / Mine / Coop, and since 2026-11-01 the Hazel every estate starts with — granted, never built), per-tier rate + cap, Mine bonus output (iron)
│   │   ├── WeaponUpgradeCatalog.swift # Phase 5.2.2 — per-weapon tier ladder (3 weapons × 9 tiers since 2026-10-04, each opened by a player level — one every five; stats + materials); ItemDisplay namespace lives in Item.swift. `durabilityByTier` [30 … 180] + `durability(forTier:)` — weapon durability ceiling climbs with tier; `requiredLevel(for:tier:)` and `highestTier(for:atLevel:)` read the gates
│   │   ├── EstateUpgradeCatalog.swift # Phase 5.3c — estate-tier progression (6 transitions T1→T2 … T6→T7, player-level gates 4/7/10/13/16/19, materials + gold cost for T3+)
│   │   ├── BagCatalog.swift      # Phase 5.3d — bag tier ladder (6 tiers: 25/35/45/60/75/90 slots — top two steps re-spread to +15 each on 2026-09-16; per-unit since the 2026-05-12 pivot, which replaced 5 tiers of 20/30/40/55/75), estate-tier gates per step, hide + iron materials only
│   │   ├── TravelState.swift     # Phase 6.0 — Fluent model: per-user in-flight trip between estate and capital (user_id unique, destination, ends_at)
│   │   ├── TraderCatalog.swift   # Phase 6.1 + v2 economy rebase — 11 trader listings, per-unit pricing (1g/2g/3g/5g/10g/100g sell), flat 2× sell:buy spread; **2026-11-12:** a row may omit its buy side — the ingot, which he buys at 120 and never sells (`isSold`)
│   │   ├── TownBuyer.swift       # 2026-12-23 — who in town buys from the bag, the trader or the fortune teller, and what a unit is worth to them
│   │   ├── TavernCatalog.swift   # Phase 6.2 — 9 cooked-dish prices (25–180🪙, a flat 2.5× of material cost since 2026-09-18), shared wager tiers [10, 25, 50] for dice + darts
│   │   ├── FortuneCatalog.swift  # Phase 6.4 — 22 Major Arcana tarot cards. `FortuneEffect` struct with 14 optional fields (stat bonuses, multipliers, one-shots, Wheel random). drawPrice 10g, dispelPrice 30 and secondDrawPrice 20 (2026-10-10), buffDurationSeconds 6h (the 24 h cooldownSeconds left on 2026-10-09: the next card waits for the later of the card's window and the next 12:00). assetPath(for:) → Assets/capital/fortune/<id>.jpg
│   │   ├── TavernGameMessage.swift # 2026-05-20 — Fluent model for the 24h tavern-clutter cleanup (telegram_id, message_id, created_at; no User FK). One row per chat message a dice/darts round leaves; TavernCleanupService deletes them once >24h old (Telegram blocks deleting private-chat dice younger than that).
│   │   ├── MasterCatalog.swift   # Phase 6.5 — the Master's shop economics (armor buy prices — the only armour source; ×5/3 on 2026-10-05 with the durability 30 → 50 — armor repair formula = price × fraction × missing ÷ the piece's own starting durability, weapon repair ½🪙/point since 2026-12-23, enchant steps + cap 5). **2026-10-06**: the enchant is the armour's ladder — each step carries an item level, `enchantScale(level:for:)` lifts a piece by `EnchantLadderRules.scale` at `enchantGrowthShare` (0.75), and the price (50 × level² silver a piece) is its only gate; the 4% of Phase 6 and the flat curve before it are gone. Pure data; durability runtime lives in GearConditionService.
│   │   ├── MarketListing.swift   # Phase 6.5 — Fluent model: one live player-to-player lot (seller_id, item_id, quantity, price, created_at). unitPrice computed; read helpers (allActive/forSeller/forItem/find/activeCount/itemSummaries for the item-grouped board). Escrow lives on the row.
│   │   ├── MarketCatalog.swift   # Phase 6.5 — Market tuning constants: listingFee 5🪙 (flat silver sink), maxActiveLots 5 (per seller). Pure data.
│   │   ├── Guild.swift           # Phase 7.1 — Fluent model: one guild (name unique, the tag and the emblem [the founder's, each unique by its key], leader_id, treasury silver, motto). Read helpers: find/named(ILIKE)/all/members/memberCount/officerCount.
│   │   ├── GuildHouse.swift # 2026-12-27 — the rows of the guild's house
│   │   ├── GuildRequest.swift # 2026-12-29 — a request to join a guild
│   │   ├── GuildCatalog.swift    # Phase 7.1 — façade over `content/data/guild.json` (since 2026-12-27: founding from level 10 for 3000🪙, joining from 7, five levels of the house) + GuildRole enum (leader/officer/member; canManageMembers/canWithdrawVault). Pure data.
│   │   ├── GuildInvite.swift     # Phase 7.1 — Fluent model: pending (guild, invitee, inviter) invitation. Helpers: find/forInvitee/exists/clearAll. Deleted on accept/decline.
│   │   ├── GuildVaultEntry.swift # Phase 7.1 — Fluent model: shared guild item storage (guild_id, item_id, quantity). Mirrors WarehouseEntry; stackables only. add/list/totalQuantity/totalUnits/remove.
│   │   ├── ArenaProfile.swift    # Phase 8.3 — Fluent model: one row per fighter (honor, wins, losses, fights_today + day stamp). Lazily created on first Arena visit
│   │   ├── ArenaCatalog.swift    # Phase 8.3 — Arena tuning: stake tiers, Crown's tithe %, starting Honor, ELO K-factor, league thresholds
│   │   ├── QuestCatalog.swift    # Phase 9.2 (2026-08-23) — daily-quest content: QuestNPC (trader/master/tavern), QuestCounter (beastKill/ironIngotForged/gambleWin/traderSilver), QuestObjective (.deliver/.counter), QuestReward, QuestDef, 3 jobs per NPC. `daily(npc:userId:stamp:)` assigns the day's job via a stable FNV-1a hash — derived, never stored, restart-proof
│   │   └── QuestProgress.swift   # Phase 9.2 — Fluent model: one row per (player, NPC, game day) — npc, quest_id, day_stamp, progress, claimed. Stores only progress; which job it is comes from QuestCatalog. Rows are never deleted (free history for future streaks). Since 2026-09-07 `accepted`; since 2026-10-04 `ready_notified` (the watchman announced the job as ready, once)
│   │
│   ├── Migrations/
│   │   ├── CreateUser.swift
│   │   ├── CreateRecipeNotes.swift # 2026-10-10 — `recipe_notes` (user_id FK cascade, kind, ref, target; unique on all four); a new table, no row touched
│   │   ├── AddFortuneStage.swift # 2026-10-10 — `users.fortune_stage` (default `free`): where a player stands between two free tarot cards; one column, no row rewritten
│   │   ├── AddZlatnyks.swift # 2026-10-11 — `users.zlatnyks` (the premium currency, «златник»; NOT NULL, default 0, CHECK ≥ 0) and `users.zlatnyks_announced` (the watchman's marker); two columns, no row rewritten
│   │   ├── CreateHomeHauls.swift # 2026-12-19 — `home_hauls` (one a player, cascading); a new table only
│   │   ├── CreateTavernRecords.swift # 2026-12-22 — `tavern_records`; a new table only
│   │   ├── CreateGuildHouse.swift # 2026-12-27 — the house's level, the tag's key and five tables
│   │   ├── CreateGuildRequests.swift # 2026-12-29 — requests to join, one a player
│   │   ├── TeachSmeltToWorkshopOwners.swift # 2026-12-23 — whoever has the workshop counts as taught to smelt
│   │   ├── CreateChatCards.swift # 2026-12-22 — the view the chat bot reads
│   │   ├── AddForestFalls.swift # 2026-12-25 — `users.forest_falls` for the chat bot's card, and the view with it
│   │   ├── CreateChatThanks.swift # 2026-12-25 — `chat_thanks`, the one table the chat bot writes; keyed by Telegram account, kept by a wipe
│   │   ├── AddExplorationHaul.swift # 2026-10-23 — nullable `haul` on `exploration_state`: what an active walk put in the bag (`ExpeditionHaul` JSON), named at the manor door; no row touched
│   │   ├── AddTravelCrossing.swift # 2026-11-08 — each trip stamps its crossing (3 min with a hired wagon), which a turn-back reads
│   │   ├── AddWagonCargoGear.swift # 2026-11-08 — the wagon's cargo carries a piece's tier, wear and enchant; one row per copy
│   │   ├── AddWagonLeftHome.swift # 2026-11-08 — the player rode off without the wagon, which waits at home
│   │   ├── AddPlotSecondClock.swift # 2026-11-12 — nullable `plots.second_harvested_at`: the mine's ore keeps its own clock, so a harvest keeps its part-grown unit; no row touched
│   │   ├── ShiftDecreesPastInserts.swift # 2026-11-14 — data: four decrees inserted into the King's chain; every `king_progress` row keeps the decree it holds (a player past a new decree skips it), the ready marker moved with it
│   │   ├── KeepSmeltJobsDone.swift # 2026-11-14 — data: open «Виплавка» rows done under the old ask (an ingot) set to the new target (iron smelted)
│   │   ├── AddWinterMeetingsToExplorationState.swift # 2026-12-01 — four nullable columns on the walk's row for winter's meetings (once a walk; the message under the step)
│   │   ├── CreateEventCubs.swift # 2026-12-03 — `event_cubs`, one row per player per holiday; listed in `WipeForRebalance.playerTables`
│   │   ├── AddCubToExplorationState.swift # 2026-12-03 — three nullable columns on the walk's row: the cub's find message and the once-a-walk chase-off
│   │   ├── CreateEventHolidayTables.swift # 2026-12-03 — four tables (light, deer, windows, carols) and nullable columns on `plots` (the carols' bonus), `exploration_state` (the deer's fight, its choice's message and its game day — `deer_day`, added by the 2026-12-04 audit) and `travel_state` (the carol's leg)
│   │   ├── CreateWagons.swift # 2026-11-08 — `wagons` and `wagon_cargo`, two new tables; listed in `WipeForRebalance.playerTables`, the cargo in `LiveReferenceQuery`
│   │   ├── CreateHorses.swift # 2026-11-09 — `horses`, one new table; listed in `WipeForRebalance.playerTables`
│   │   ├── CreateZlatnykPurchases.swift # 2026-10-11 — `zlatnyk_purchases`, the Treasury's purchase log (who, what, price, what it did, the balance after); a new table, listed in `WipeForRebalance.playerTables`
│   │   ├── CreateEventBlood.swift # 2026-10-29 — `event_blood`, one row per player per holiday; listed in `WipeForRebalance.playerTables`
│   │   ├── CreateEventNotices.swift # 2026-10-29 — `event_notices`, one row per holiday notice sent; listed in `WipeForRebalance.playerTables`
│   │   ├── AddManorToExplorationState.swift # 2026-10-29 — four nullable columns for a manor descent on the walk's row
│   │   ├── AddEventBloodRewardedAt.swift # 2026-11-01 — `event_blood.rewarded_at`, one nullable column: a flask whose prize was collected
│   │   ├── PlantHazel.swift # 2026-11-01 — the hazel every estate starts with: every plot moves down a slot, then a ripe hazel goes into slot 1 of every registered estate (one transaction)
│   │   ├── AddSleepWard.swift # 2026-11-07 — `users.sleep_ward`, one column with a default: Сонна настоянка is working, the next death leaves the bag
│   │   ├── AddVigorThrift.swift # 2026-11-07 — `users.vigor_thrift_percent` and `vigor_thrift_until`: Міцна настоянка чебрецю, stamped at the drink
│   │   ├── CreateFightLog.swift  # 2026-09-27 — `fight_log`; `enemy_id` is history, not a live reference
│   │   ├── AddCombatTally.swift  # 2026-09-27 — `combat_tally` on `exploration_state`, the running fight numbers
│   │   ├── RewalkReorderedDecrees.swift # 2026-09-27 — data: anyone at chain positions 23…25 goes back to 22 after the estate-before-ground reorder
│   │   ├── ClampWeaponTiersToLevel.swift # 2026-10-04 — data: every class weapon comes down to the tier its owner's level allows; the removed rungs refunded in silver at the trader's buy price
│   │   ├── AddReadyNotifiedFlags.swift # 2026-10-04 — `quest_progress.ready_notified` + `king_progress.ready_notified_index`: the once-only guards behind the watchman's «a task is ready» notice
│   │   ├── RaiseArmorDurability.swift # 2026-10-05 — every non-laddered piece that wears moves by its item's new durability − 30, in BOTH numbers (Forester +20: 6/12 → 26/32, a broken 0/25 → 20/45); bag and warehouse
│   │   ├── ReseatDecreesById.swift  # 2026-10-04 — data: `king_progress` positions re-seated BY DECREE after the four weapon decrees moved to L5/10/15/20 — nobody skips a decree
│   │   ├── AddFightLogEstateLevel.swift # 2026-10-03 — nullable `estate_level` on `fight_log`: the estate tier a fight was rolled at, the input of the creature's strength
│   │   ├── CreateKingProgress.swift  # 2026-09-21 — `king_progress`, unique on `user_id`: "one open decree" as a database guarantee, the way `quest_progress` guarantees one job per NPC per day. No backfill on purpose
│   │   ├── AddNicknameKey.swift # 2026-12-06 — `users.nickname_key` under a UNIQUE index, filled oldest first (a younger namesake from before the rule gets none): the database keeps two registrations in the same instant from taking one name
│   │   ├── WipeForTheMove.swift # 2026-12-06 — the zlatnyks into the carry-over, the truncate, every other table required empty — one transaction. Ran at the move (2026-12-15, a fresh database: nothing to wipe); on `main` since 2026-12-16 — a no-op where recorded or empty, a WIPE of any populated database that lacks it (never the Pi's `ArtaniaDB`)
│   │   ├── AddWalkCounters.swift     # 2026-09-12 — `deepest_km` + `total_km_walked`, the first cumulative counters the game stores, plus four leaderboard indexes via raw SQL. Nothing to backfill: a depth record only ever lived in `exploration_state`, which is deleted when the expedition ends
│   │   ├── AddCombatFleeFails.swift # 2026-09-15 — `combat_flee_fails` on `exploration_state`: failed escape attempts of the CURRENT fight, so the attempt after `flee.maxFailures` is granted without a roll
│   │   ├── AddWarehouseGearState.swift # 2026-09-15 — `tier` / `durability` / `max_durability` / `enchant_level` on `warehouse`, the four columns `inventory` has carried since Phase 6.5. Without them a deposit→withdraw round-trip handed back a factory-fresh piece: a free repair that also undid the max shave, and a silently burned enchant
│   │   ├── AddExplorationMaxDepth.swift # 2026-09-15 — `max_depth_km` on `exploration_state`, the CURRENT run's high-water mark. `steps_deep` counts back down on the way home, so the depth record is banked from this column at the manor door
│   │   ├── ResetDeepestKm.swift    # 2026-09-15 — one-shot `UPDATE users SET deepest_km = 0`. Not a season: the column stopped measuring the deepest km REACHED and started measuring the deepest RETURNED FROM, so old and new values are different quantities. `total_km_walked` untouched
│   │   ├── AddCapitalStreet.swift  # 2026-09-20 — nullable `capital_street` on `users`: which of the capital's two streets the player's keyboard is showing, nil for the square. Nullable so every existing row starts on the square, which is the screen they already had. A column rather than actor state because `generateControllerKB` is synchronous — `currentKeyboard(for:)` calls it on the refusal path with nowhere to await
│   │   ├── CloseBurnedQuestJobs.swift # 2026-09-19 — one-shot, no schema change: the old noon rule burned a job by never reading its row again, so 33 taken-but-unfinished rows stayed `accepted`. Clears all but the newest per player+NPC from today or yesterday (`QuestCarryOver.burned`)
│   │   ├── AddFortuneOneShot.swift   # 2026-09-09 — four `last_fortune_*` columns: what a draw's one-shot half actually handed over. The card id cannot answer it (the Wheel rolls 50/50, a silver loss is clamped to the purse)
│   │   ├── AddNotificationFlags.swift # 2026-09-09 — `fortune_ready_notified` + `quest_rollover_stamp`: the once-only guards behind RestNotificationService
│   │   ├── AddPassiveDailyBudget.swift # 2026-09-09 — `passive_minutes_today` + `passive_day_stamp`: the 3 h/day ceiling on passive expeditions, counter plus the game-day key it belongs to
│   │   ├── CreateAllowedUsers.swift  # 2026-09-08 — creates `allowed_users` and seeds the founders from `foundingUsers` (four until 2026-12-19, now two — a fresh DB only); without the seed the first boot locks out everyone already registered
│   │   ├── AddCharacterFields.swift
│   │   ├── AddProfileStyle.swift
│   │   ├── AddGameStats.swift
│   │   ├── CreateInventory.swift
│   │   ├── RemoveCrownsField.swift
│   │   ├── AddEquipSlotToInventory.swift
│   │   ├── AddGearBonuses.swift
│   │   ├── CreateWarehouse.swift
│   │   ├── CreateExplorationState.swift
│   │   ├── AddExplorationReturnState.swift
│   │   ├── AddHpRegenTick.swift
│   │   ├── AddPassiveExpeditionFields.swift
│   │   ├── RenameMaterialIds.swift
│   │   ├── RenameFoodIds.swift
│   │   ├── AddCombatFields.swift
│   │   ├── AddCombatStanceFields.swift     # Phase 4.2.1 — combat_stance + combat_stance_rounds_left
│   │   ├── AddCombatDefenseFields.swift    # Phase 4.2.3 — combat_enemy_def_debuff + combat_player_dodge_buff
│   │   ├── AddCombatTechniqueUses.swift    # Phase 4.2 polish — per-fight budget counters
│   │   ├── CreatePlots.swift               # Phase 5.1 — plots table (user_id, slot_index, plot_type, tier, last_harvested_at, notified_full)
│   │   ├── RemoveOldIron.swift             # Phase 5.1 — wipe legacy mat.old_iron rows from inventory + warehouse
│   │   ├── RenameLeatherVest.swift         # Phase 5.2 — remap gear.leather_vest → gear.forester_jerkin in inventory + warehouse (preserves existing rows)
│   │   ├── CreateLearnedRecipes.swift      # Phase 5.2.1 — learned_recipes table (user_id, recipe_id, learned_at; unique on user_id+recipe_id)
│   │   ├── AddPassiveRunningReport.swift   # Phase 3.3 polish — running_report_json column on exploration_state (persists per-step outcome counters + loot totals so passive reports survive bot restart)
│   │   ├── AddInventoryTier.swift          # Phase 5.2.2 — tier INT NOT NULL DEFAULT 1 column on inventory (consumed only by tiered weapons in WeaponUpgradeCatalog; T1 stats match legacy gearStats so existing equipped weapons see no numeric change)
│   │   ├── AddEstateLevel.swift            # Phase 5.3c — estate_level INT NOT NULL DEFAULT 1 column on users. Converts the previously-computed estateLevel to a stored field so manual upgrade via EstateUpgradeService can advance it
│   │   ├── AddUserBagTier.swift            # Phase 5.3d — bag_tier INT NOT NULL DEFAULT 1 column on users. Default 1 means existing players land at T1 (20 slots); they can sew bigger bags at the Workshop via BagUpgradeService
│   │   ├── CreateLearnedTechniques.swift   # Phase 5.3e — learned_techniques table (user_id, technique_id, learned_at; unique on user_id+technique_id). Mirrors CreateLearnedRecipes. Per-user known-technique set, gated behind player-level thresholds and a visit to the Training Ground plot.
│   │   ├── AddUserLocation.swift           # Phase 6.0 — location VARCHAR NOT NULL DEFAULT 'estate' column on users. Flipped only by TravelService on trip arrival.
│   │   ├── CreateTravelState.swift         # Phase 6.0 — travel_state table (user_id unique FK cascade, destination, ends_at). Presence = en route.
│   │   ├── AddFortuneFields.swift          # Phase 6.4 — adds nullable active_fortune_card_id + active_fortune_expires_at (6h buff window expiry) on users.
│   │   ├── AddFortuneCooldownField.swift   # Phase 6.4 split-fix — adds nullable last_fortune_draw_at, separating the 24h draw cooldown from the 6h buff window (the 24 h went on 2026-10-09; the column still drives the wait).
│   │   ├── RenameGoldToSilver.swift        # 2026-05-18 currency rename — raw SQL `ALTER TABLE users RENAME COLUMN gold TO silver`. In-game name became `silvers` / `срібники`; existing balances survive untouched. Reverse migration flips it back. Historical `AddGameStats` left intact (never edit history).
│   │   ├── AddTutorialTraderHint.swift     # 2026-05-18 polish — adds bool `tutorial_trader_hint_shown` (default false) on users. Flipped to true on the first clean `ExplorationController.handleHomeReached` so the one-shot "there's a Trader in the Capital" tip fires exactly once per player.
│   │   ├── AddCombatRound.swift            # 2026-05-18 — adds nullable `combat_round` (Int) to `exploration_state`. `beginCombat` sets to 0; `finishRound` bumps before render so the first action surfaces `🌀 Раунд 1` in the status card; `endCombat` clears.
│   │   ├── CreateTavernGameMessages.swift  # 2026-05-20 — tavern_game_messages table (telegram_id Int64, message_id Int, created_at; no FK — flat sweep query). Backs the 24h tavern dice cleanup.
│   │   ├── AddGender.swift                  # 2026-05-21 — nullable `gender` (string, "m"/"f") on users. Chosen at registration step 1; drives uk feminitives + per-gender estate art. Nil-safe (male); dev-reset clears it.
│   │   ├── AddGearCondition.swift            # 2026-05-21 — `durability` + `max_durability` (default 30) + `enchant_level` (default 0) on inventory. Backs the Master's repair/enchant + combat wear. Phase 6.5 expansion (2026-05-22) reuses these columns for weapons too (per-tier max, half-stats at 0); no schema change.
│   │   ├── CreateMarketListings.swift        # Phase 6.5 (2026-05-28) — `market_listings` table (seller_id FK cascade, item_id, quantity, price, created_at). Backs the player-to-player Market; lot cap enforced in MarketService, not the schema.
│   │   ├── CreateGuilds.swift                # Phase 7.1 — `guilds` table (name unique, tag, emblem, leader_id FK cascade, treasury, motto). Must run before AddUserGuildFields (FK target).
│   │   ├── AddUserGuildFields.swift          # Phase 7.1 — `guild_id` (nullable FK → guilds, setNull on disband) + `guild_role` (string) on users.
│   │   ├── CreateGuildInvites.swift          # Phase 7.1 — `guild_invites` table (guild_id, invitee_id, inviter_id FKs cascade, created_at).
│   │   ├── CreateGuildVault.swift            # Phase 7.1 — `guild_vault` table (guild_id FK cascade, item_id, quantity, created_at, updated_at). Shared stackable storage.
│   │   ├── CreateArenaProfiles.swift        # Phase 8.3 — `arena_profiles` table (user_id unique FK cascade, honor, wins, losses, fights_today, fights_day_stamp, timestamps)
│   │   └── CreateQuestProgress.swift        # Phase 9.2 (2026-08-23) — `quest_progress` table (user_id FK cascade, npc, quest_id, day_stamp, progress, claimed, timestamps). Unique on (user_id, npc, day_stamp): one job per NPC per day, enforced by the DB
│   │
│   ├── Services/                 # Domain services
│   │   ├── VigorService.swift   # drain (stance × tarot card multiplier; `drain(_:base:multiplier:)` for techniques too since 2026-10-04), overflow (a Vigor reward's clamped part, asked beforehand), consume, starvation penalty, HP loss (pure)
│   │   ├── EquipmentService.swift # atomic equip/unequip, bonus recomputation. Phase 6.5: `nominalStats(of:for:)` (full-condition stats incl. the armour's enchant level; since 2026-10-06 through `stats(ofItem:tier:enchantLevel:)`, which the Master's card asks too) + `contributedStats(of:for:)` (durability-adjusted: armor broken→0, weapon at 0→half, each stat rounded half up; `isBroken` — since 2026-10-11 a broken piece no longer counts toward its set either) — single source summed by `recomputeBonuses`, reused by the inventory detail card. **2026-10-05**: `backfillGearBonuses(on:logger:)` re-derives every player's cached `gear*Bonus` at boot (after the migrations), since a migration or a content edit cannot reach the cache
│   │   ├── WarehouseService.swift # deposit/withdraw between inventory and warehouse; `deposit(listed:)` (2026-12-19) puts a return's list away, the plan from its own reads
│   │   ├── HomeHaulService.swift # 2026-12-19 — a return's offer (`offer` beside the older, `settle` once its message is out, `discard` if it never went), and the tap (`put`: the list and the row's delete in one transaction)
│   │   ├── ExplorationService.swift # step outcome roll + autobattle stub + loot drops. Also the one place a walked km is TALLIED (`user.recordStep()`) — every kind of step comes through here. The depth RECORD is not written here: it is banked at the manor door from `ExplorationState.maxDepthKm` (2026-09-15) The hunger tick lands only on a step that BEGAN at 0 Vigor (2026-10-08).
│   │   ├── LeaderboardService.swift # 2026-09-12 — the boards behind the journal (level · arena honor · deepest km · total km, all-time; and since 2026-10-17 🪙 wealth — the purse as it stands, places only for other players), ten a page since 2026-10-17 (`LeaderboardPaging`; a page's first rank is counted, so a tie across the edge keeps its place), the first 50 rows since 2026-12-27. The viewer's COUNT runs only when they are not on the page shown. Ties share a place; the secondary sort only orders the display. NOT "ratings" — that word means crit/dodge/accuracy here
│   │   ├── HealingService.swift  # lazy HP regen (10%·maxHp per REAL minute) while at the estate; stamped at both ends of an expedition (`beginResting` / `suspendResting`); `RestedToFull` (2026-10-08) — every fill the tick makes, for the watchman to announce; **2026-11-22:** a paying tick moves the clock by what the HP cost (`HealingMath`), and `secondsToFull` feeds the profile's «відновиться за N хв»
│   │   ├── RestNotificationService.swift # 2026-09-09 — the 60 s watchman for what finishes while nobody is looking: HP topping out, the fortune cooldown, the 12:00 rollover and (2026-10-04) a decree or a taken job turned ready. Mutates the SESSION-CACHED user (`SessionCache.peek`), because its own copy would write stale values and be installed as the session. Since 2026-10-08 the full-HP notice covers a fill the player's own tap computed too. **2026-10-11:** a fifth question, of the whole roster — zlatnyks the owner credited by hand («🟡 Вам нараховано N златників. Тепер у вас M.»), once per change; a cut is recorded and not announced.
│   │   ├── PassiveExpeditionService.swift # the passive run there and back (2026-10-12): duration picker, a stride-by-stride Task.sleep runner over `PassiveRoute` (the turn, the meals), report push
│   │   ├── CombatService.swift   # Phase 4.1 + 4.2 + 4.3.1 + 5.1 — applyAttack hit/miss/crit + chipDamage; AttackModifiers / StanceModifiers; per-class special-atk/def tunings; Flee chances; trainingDummyEnemyId
│   │   ├── PlotService.swift     # Phase 5.1 + 2026-05-18 destination picker — pure plot helpers: streams (every stream of the plot's level), harvest(to:HarvestDestination — `.bag` / `.warehouse`, the part-grown unit kept), upgrade (2026-11-11, the yes names the level), claim, slotsForLevel. Two atomic-failure cases — `bagFull` and (2026-09-09) `warehouseFull` — preserve the yield on the plot so the player can retry elsewhere. The warehouse branch used to write with NO cap check at all, which made the estate's own income the one way to overflow the store; it is all-or-nothing so a full store never leaves a half-emptied plot. **2026-11-12:** the second stream (the Mine's ore) keeps its own clock, `second_harvested_at`, so a harvest keeps both part-grown units.
│   │   ├── KingService.swift    # 2026-09-21 — the King's decree chain engine. 12 of the 21 condition kinds are LIVE STATE READS (`plot_level` joined them 2026-11-14; `smelt_iron` and `brew_tincture` are events) (`build_training_ground` joined them 2026-09-27) (depth, level, estate/weapon/bag tier, warehouse shelf, plot claimed, technique learned, duel won), so a decree cannot drift out of step with the thing it is about; the other 7 are events nothing records and tick `KingProgress.counter` through `record`, which fires ONLY when the open decree is the one asking. A harvest is an event, not a state — `Plot.lastHarvestedAt` starts at claim time and resets on every harvest. Turn-in is all-or-nothing and predicts the food's bag fit in the WRITER's units before mutating anything; the counter tick is a targeted guarded UPDATE, because it also runs from the passive expedition's detached sweep Since 2026-10-04 `Payout.vigorLost`, and `readyUnannounced` / `markAnnounced` for the watchman's task-ready notice.
│   │   ├── TrainingGroundService.swift # 2026-09-27 — build/raise the house's Training Ground: T4 gate → level → player floor → silver → materials → teach → catch up
│   │   ├── WagonService.swift # 2026-11-08 — the wagon: hire, the capital's second store (bag first, all or nothing), the yard's moves with the warehouse, the end of a hire
│   │   ├── HorseService.swift # 2026-11-09 — the Rysak: whether a hire runs, the hire, the ended hires still to announce
│   │   ├── TinctureService.swift # 2026-11-07 — the fortune teller's brew: `CraftMath` with the warehouse left out, the drains, the output and her fee in one transaction
│   │   ├── PlotProductionService.swift # Phase 5.1 — single Task.detached ticker; pushes "ready to harvest" notifications when plot caps are reached
│   │   ├── CraftingService.swift # Phase 5.2 — craft(_:times:for:on:) drains inputs from combined inventory+warehouse pool (inventory first) and puts the output in the bag, the warehouse once the bag is full — one transaction, the arithmetic `CraftMath` (2026-11-04: the kitchen's batches, `batchOffer`); CraftResult enum + Shortage struct for the modal alert
│   │   ├── RecipeNoteService.swift # 2026-10-10 — the journal's recipe notes: `toggle` (pin / unpin, 3 at most → `.full`), `remove` (the «❌»), `isPinned` (a card's button), and `live` — every reader's door, which asks the player's rows and DELETES what is finished (a reached tier/level, an enchanted or gone piece, content a reload removed). A recipe's note (dish, craft, tincture) never finishes since 2026-12-19: it stays until the player removes it
│   │   ├── NameService.swift # 2026-12-06 — unique nicknames by `PlayerNameRules.uniqueKey`: `holders` / `isTaken` / `player(named:)` read the stored key (`users.nickname_key`) plus the keyless rows; `isTakenByIndex` reads the index's refusal as a taken name
│   │   ├── ZlatnykService.swift # 2026-10-11 — the zlatnyk balance, read from the database on every screen and deliberately NOT a field of `User`: the owner credits it by hand in DBeaver, and the session cache would show a stale number. `balance(of:on:)` (the profile), `unannounced(on:)` + `markAnnounced(_:on:)` (the watchman: the marker moves BY the difference read). `spend` is ONE statement taking from both columns, run inside the purchase's transaction
│   │   ├── StarShopService.swift # 2026-12-04 — every write to money bought for stars: the pre-checkout answer, the credit (ledger + balance in one transaction, a duplicate delivery credits nothing), the `/refund`, the reconciliation with Telegram's star transactions (after boot, `/reconcile`), the wipe's carry-over claimed at registration or by the watchman (`spec-stars.md`)
│   │   ├── ReferralService.swift # 2026-12-05 — the invite-a-friend programme: codes kept by every wipe, the invitation at first contact, milestones by the watchman, the claim (`spec-referrals.md`)
│   │   ├── RenameService.swift # 2026-12-16 — the rename charters' write: ONE transaction — the name asked again, a nickname's uniqueness, the spend, the row, the log
│   │   ├── ClassChangeService.swift # 2026-10-11 — the Treasury's class change: `apply` (the one transformation: class, stat line, the weapon reforged at its tier and wear, bonuses), `preview` (that, on a stand-in) and `perform` (ONE transaction: class asked, spend, rows, notes, log; refused in an arena duel)
│   │   ├── ManorService.swift # 2026-10-29 — a holiday manor's rules: the entrance, the refusals, the step deeper, the blood a kill pours, the close
│   │   ├── EventRewardService.swift # 2026-11-01 — a holiday's prizes (`events.json` → `rewards`): what a flask is owed at its place, and the claim in ONE transaction (marker, zlatnyks with their announced marker, the bag, the silver)
│   │   ├── RestNotificationService+Events.swift # 2026-10-29 — the watchman's holiday notices (decrees, the reveal, the per-reader finale), each sent once
│   │   ├── CarolService.swift # 2026-12-03 — the Christmas carolers: the window, the carol trip (it never writes `users.location`), the plot's bonus and the 🌟 by single SQL statements, the host's answer, the 12:00 settlement and the farewell's returns
│   │   ├── WeaponUpgradeService.swift # Phase 5.2.2 — pure: upgrade(for:on:) advances the player's equipped weapon one tier. Since 2026-10-04 two doors: the workshop (tier 2 → 3 and up, bag + warehouse) and the Master's lesson (`lesson`, tier 1 → 2, bag alone + the fee); the gate is the next rung's player level. InventoryEntry.tier bumped in place (item id never changes), EquipmentService.recomputeBonuses re-run. Result enum: success/maxTierReached/levelTooLow/missingMaterials/notEnoughSilver/notLearned/alreadyLearned/noWeaponEquipped.
│   │   ├── EstateUpgradeService.swift # Phase 5.3c — pure: upgrade(for:on:) advances User.estateLevel one tier. Validates player-level + gold + materials, drains from combined pool. Result enum: success/maxTierReached/playerLevelTooLow/insufficientGold/missingMaterials.
│   │   ├── BagUpgradeService.swift # Phase 5.3d — pure: upgrade(for:on:) advances User.bagTier one tier. Validates estate-tier + materials, drains from combined pool. Result enum: success(newTier, newCapacity)/maxTierReached/estateLevelTooLow/missingMaterials.
│   │   ├── TravelService.swift     # Phase 6.0 — estate↔capital trip orchestrator. start() validates guards (dead/onExpedition/alreadyTraveling — 0 Vigor is no guard since 2026-10-08, the road costs none), persists TravelState, arms Task.detached timer. On arrival flips user.location + user.routerName, deletes the row, forgets the trip's road card (2026-10-08) and pushes the arrival screen. rescheduleInflight() on bot startup re-arms in-flight trips.
│   │   ├── TraderService.swift     # Phase 6.1 — quantity-aware sell(qty)/buy(qty). Atomic gold + slot preflight. Typed result enums for the UI banners. Called by both ×1 and the ✏️ N prompt flow; `buy` answers `unknownListing` for a row he only buys (2026-11-12).
│   │   ├── MasterSmeltService.swift # 2026-12-23 — the Master smelts a player's ore for silver: the furnace's recipe less the boards, bag and wagon, one transaction; never counted as the player's own smelt; his lesson, which opens the workshop's
│   │   ├── TavernService.swift     # Phase 6.2 — buyDish (atomic, mirrors trader buy) + pure resolveWager(playerScore:houseScore:) → WagerOutcome for dice/darts outcome bookkeeping.
│   │   ├── FortuneService.swift    # Phase 6.4 — tarot draw orchestrator. draw(for:on:) → DrawResult (.success(card, oneShotApplied) / .onCooldown / .notEnoughSilver). Validates the wait for the next card (`User.fortuneAvailableAt`: the later of the card's 6 h and the next 12:00, since 2026-10-09 — a flat 24 h before) + 10 silver, picks a card by the odds of the player's level (`FortuneDeck`, 2026-12-27), applies one-shots (silver/Wheel/XP/HP/Vigor) + stamps active card + 6h buff expiry + draw timestamp. **2026-10-10**: `dispel` (the free card's running effect, keeping its stamped window) and `drawSecond` (only after a dispel, once, final), through the same `deal`.
│   │   ├── GearConditionService.swift # Phase 6.5 — gear durability runtime. **2026-10-24**: a fight's wear is a fraction rolled per fight (win ½, flee 1, death 2) through `WearEvent.points` → `ROISim/WearMath`. **2026-09-17**: `drainEquippedGear` / `wear` return `[BrokenPiece]` (item id + the tier of the ROW that broke) rather than `[String]`, because an id cannot name a laddered weapon. `drainEquippedGear(amount:)` spends a fight's wear budget point-by-point across random equipped armor + weapon (model C, shared pool via `durableSlots`); `WearEvent` victory 1 / defeat 3 / flee 2 (½ / 2 / 1 since 2026-10-24). **2026-10-05**: `startingDurability(for:)` is the one answer to «what does a fresh piece start at» (a laddered weapon's tier 1, else the item's `maxDurability`, else 0) — the global `maxDurabilityStart` 30 is gone, and the slot sets are read off `EquipmentSlot.isArmor` / `isDurable`. `backfillWeaponDurability(on:)` is an idempotent startup pass lifting pre-existing weapons to their per-tier ceiling. At 0: armor broken (0 stats), weapon keeps half (in EquipmentService).
│   │   ├── MasterService.swift     # Phase 6.5 — the Master's actions: buy(itemId) / repair(entryId) / enchant(entryId), each draining User.silver (+ materials/durability). `repair` branches armor (¼ of the buy price from 0 (½ until 2026-12-23); shaves max−1) vs weapon (½🪙/point, no shave). `enchant` takes its hides from the bag alone since 2026-10-05 (the capital has no warehouse); since 2026-10-06 it is the armour's ladder, gated by its price alone. Typed result enums; mirrors TraderService/WeaponUpgradeService.
│   │   ├── MarketService.swift     # Phase 6.5 (2026-05-28) — player-to-player Market, DB-only (no bot I/O). createListing (escrows units off the bag + flat listing fee) / buyListing (debit buyer, credit seller, deliver, delete lot, returns seller info for the push) / cancelListing (returns units, fee kept). Typed result enums; mirrors TraderService.
│   │   ├── TradeStore.swift        # (2026-12-08: the invite's message id kept, so every ending closes it) Phase 6.5 (2026-06-10) — in-memory actor for the synchronous player-to-player Trade (Market → 🤝 Обмін): lobby presence + live sessions (keyed by UUID) + byUser busy-index, TTL sweeper. Methods return decision-snapshots (Telegram I/O stays in the controller). `mutateBuilding` resets only the editor's stage-1 ready-flag (2026-06-15). Not persisted — restart cancels in-flight trades.
│   │   ├── TradeService.swift      # Phase 6.5 (2026-06-10) — DB side of the Trade. tradeableBagItems (non-equipped, non-bound bag rows; stackables summed, gear as rows) + atomic commit (validate-everything-first, then remove stacks → reassign gear rows preserving enchant/durability/tier → add stacks → swap silver — no Fluent transaction needed).
│   │   ├── GuildHouseService.swift # 2026-12-27 — the guild's row lock, the building and the pot as heaps
│   │   ├── GuildRequestService.swift # 2026-12-29 — asking to join and the answer
│   │   ├── GuildTaskService.swift # 2026-12-27 — the week's tasks: counting, the board, the reward
│   │   ├── GuildService.swift      # Phase 7.1 — DB side of guilds (no bot I/O): found / leave / disband / invite / acceptInvite / declineInvite / kick / setOfficer / depositToVault / withdrawFromVault / depositSilver / withdrawSilver. Validate-then-mutate; typed result enums; findTarget resolves @username then nickname (ILIKE).
│   │   ├── TavernCleanupService.swift # 2026-05-20 — deletes tavern dice/darts clutter on a 24h delay (Telegram forbids deleting a private-chat dice message until it's >24h old). record(messageIds:telegramId:on:) persists a round's message ids; startSweeper(on:bot:) (in configure.swift, mirrors PlotProductionService) runs a Task.detached loop — catch-up sweep on boot + every 30 min — deleting each message + row once created_at passes deletableAfter (24h + 60s). Dice stay in chat as history until then.
│   │   ├── ArenaService.swift     # Phase 8.3 — DB side of the Arena: match validation, Honor ELO, stake settlement (loser→winner minus the Crown's tithe), plus the background sweeper for challenge expiry and the round clocks (a round nobody finished choosing is played with a forced Defend)
│   │   ├── ArenaStore.swift       # Phase 8.3 — in-memory actor holding lobby presence, pending challenges and live duels; a round is chosen blind and played on the second choice or the clock; combat rolls happen inside the actor so roll + HP mutation are atomic
│   │   └── QuestService.swift     # Phase 9.2 (2026-08-23) — the daily-quest loop. status(for:npc:) builds the board in one read (deliver progress counted live from the bag, counter progress from the row, day's row created lazily); record(counter:amount:) is the event tick called from combat / passive expedition / forge / trader / tavern hook sites (all best-effort); finish(npc:) turns in the NPC's ONE open job — a carried one first, else today's — draining items for a deliver job or claiming a finished counter job; **since 2026-09-19 a taken job never burns at noon**: it stays open until turned in, `accept` refuses a new one behind it, `abandon(npc:)` drops a carried one and `hasCarriedJob` feeds the 12:00 notice; payOut applies silver + grantXP + Vigor (clamped to cap) and returns the XPGrantResult so banners can echo level-up lines Since 2026-10-04 `liveDone` is the one "units done" the board and the watchman's `readyUnannounced` share, and `Payout.vigorLost` names the Vigor that did not fit.
│   │
│   ├── Telegram/
│   │   ├── Router/               # Routing system
│   │   │   ├── Router.swift
│   │   │   ├── Context.swift
│   │   │   ├── Commands.swift
│   │   │   ├── ContentType.swift
│   │   │   ├── Arguments.swift
│   │   │   └── Router+Helpers.swift
│   │   └── TGBot/
│   │       └── TGDispatcher.swift        # the access gate ahead of routing: an invite redeemed, or since 2026-10-07 the open door (`admitThroughOpenDoor`); since 2026-12-06 `ROI_MOVED_TO` points a refused account to the new bot (`pointToNewBot`)
│   │
│   ├── Helpers/
│   │   ├── TGBot+Extensions.swift  # `TGControllerBase`: the reply keyboard of the current router (`/menu`), opening and cancelling a typed question, the status banner, the stray-number hint, and (2026-12-06) `removeStaleButtons` — delete an old inline message, else strip its buttons
│   │   ├── SessionCache.swift
│   │   ├── VigorRewardNotice.swift   # 2026-10-04 — a Vigor reward that will not fit: a warning on the card, a question on the turn-in tap, and a banner line naming the loss — one phrasing for decrees and NPC jobs
│   │   ├── KingCard.swift            # 2026-09-21 — ONE renderer for the open decree's block (name, description, conditions through `RequirementLine`, reward). Three screens show the same decree — the palace card, the journal and the charter after registration — so they get one implementation rather than three that drift Since 2026-10-04 it takes the user and warns, once the decree is done, when its Vigor would not fit (`VigorRewardNotice`); the reward line leads with 💰.
│   │   ├── AccessControl.swift       # 2026-09-08 — actor holding the allow list; consulted before a session is fetched. A cache MISS queries the DB, so a row added by hand takes effect on the next message. developerUsers are allowed before the table is read
│   │   ├── InviteToken.swift         # 2026-09-08 — the `/link` token: encrypted UNIX timestamp + HMAC tag keyed on SHA256(bot token), base32 over letters only, 16 chars, valid 5 real minutes
│   │   ├── Lingo+Locales.swift
│   │   ├── EphemeralChatState.swift  # in-memory actor — one open question a player (2026-12-08); the trip's road card id (2026-10-08), exploration mode-picker IDs, pending warehouse transfer-N state, pending trader transfer-N state (Phase 6.1), pending Market-listing (qty→price, Phase 6.5) + Trade-input (silver/qty, Phase 6.5) state, latest status-banner message ID per user
│   │   ├── WagonDisplay.swift        # 2026-11-08 — the wagon phrased once: its lengths, «🫏 Віз: 150/200 · ще 2год 41хв», its button
│   │   ├── ChatLink.swift            # 2026-12-23 — «💬 Чат гри» as a screen's last line: the square, both streets, the tavern, the market, the restart notice
│   │   ├── WalkReport.swift          # 2026-12-23 — «🏃 Звіт розвідки»: the active walk's report at the manor door and under a death, in the 🏕 report's shape and its shared lines
│   │   ├── HorseDisplay.swift        # 2026-11-09 — the Rysak's icon and «🐴 Рисак: ще 2год 58хв»
│   │   ├── ReadyChecks.swift         # 2026-11-09 — whether a button earns its «✅»: what its card prints, from where that card counts
│   │   ├── Countdown.swift           # 2026-09-09 (days since 2026-11-08) — the one "time left" format: `2год 5хв` · `1хв 22сек` · `5хв` · `42сек` (two most significant units; 2026-09-11 extended that rule to minutes+seconds, which had printed minutes alone). Replaced an MM:SS / HH:MM pair no screen could tell apart; every countdown and every authored duration now prints from here
│   │   ├── ItemCard.swift            # 2026-09-09 — the "what am I buying" card shown between a shop listing and the purchase question (Trader · Master · Tavern · Market). Name, lore and what it grants, read from the item's own effects / ladder rung
│   │   ├── FortuneDisplay.swift      # 2026-09-09 — what the drawn tarot card is doing, GENERATED from its `FortuneEffect`; `oneShotLine` reads the stamped record instead, because only that knows which way the Wheel fell. Since 2026-10-04 the reveal prints through it too — no locale key carries a card's numbers
│   │   ├── PhotoCache.swift          # Phase 6.3 (+ 2026-05-20 rework) — `[assetPath: fileId]` cache + `sendCachedPhoto(...)` helper (file_id reuse only — no deletion). Default photo path for ALL player-visible art (location backdrops, registration/lore scenes); photos stay in chat history (players keep a scrollable record; file_id dedup makes accumulation free). Was `sendScenicPhoto` with prev-photo auto-delete until the rework dropped the deletion.
│   │   ├── GearStatLines.swift       # 2026-10-04 — a weapon rung's stat lines and the "+N → +M (↑+K)" preview, shared by the workshop and the Master's weapon lesson; since 2026-10-06 the enchant's card and banner too (`gains`)
│   │   ├── RequirementLine.swift     # 2026-09-17 — the one rendering of "what it costs / what you have": `✅ 1× 🪵 Соснова дошка  (12/1)`. Twelve call sites had said it four ways (a recipe in words, three upgrade screens in a fraction, a modal in both, and two gate lines that disagreed about the word for the estate level). Marker, count, label, fraction in brackets — the count rides on `item` only, since a gate has none; ⛔ retired; current-against-maximum (durability, bag, plots) is a DIFFERENT sentence and is not rendered here
│   │   ├── RecipeNoteDisplay.swift   # 2026-10-10 — how a recipe note reads: the card's «📌» row and its tap's answer (a toast, the modal when full — answered on every path), the journal's «📌 Рецепти (N)», and each note priced afresh from the card's own catalog step and store (the Master's in the bag, the estate's in bag + warehouse) through `RequirementLine`: title · place, the card's subject line, gate → materials → silver
│   │   ├── RationDisplay.swift       # 2026-12-22 — «🍞 Королівський пайок»: the welcome, the last-ration line, the carter's farewell
│   │   ├── VigorDisplay.swift        # 2026-12-22 — the pool with what luck did, «53/110 (−0)», and a chance's one phrasing
│   │   ├── ScreenEdit.swift          # 2026-09-10 — `editScreen(...)`, the one sanctioned way to redraw a screen in place (the mirror of `sendCachedPhoto` for edits) + `TelegramAPIError` + `widenedForButtons` (2026-12-19: a text under inline buttons carried out to their width, `ScreenWidth`). Telegram edits a message's TEXT or its CAPTION and never either, so `editMessageText` against artwork fails — 310 times in a day and a half of Pi log, every one swallowed by `try?`, which is what "the tap did nothing" was. `isPhoto` is the caller's expectation and the fast path; a wrong one falls back to the other field and logs the recovery with `#function`. All 20 edit call sites go through it
│   │   └── GameDay.swift             # the shared daily-reset boundary — rolls at 12:00 Kyiv, not midnight. `GameDay.stamp(date)` is the key every daily system counts against (Arena fight budget, quest of the day) `nextRollover(after:)` (2026-10-09) is the next 12:00 as a Date, which the fortune teller's next card also waits for.
│   │
│   ├── entrypoint.swift
│   ├── configure.swift
│   └── routes.swift
│
├── Localizations/
│   ├── en.json
│   └── uk.json
│
├── Assets/
│   ├── registration/                # Artwork used during onboarding
│   │   ├── kings_charter.jpg        # Shown in the King's Oath step (all classes); redrawn 2026-10-06 — the King seated, holding out the scroll
│   │   └── <class>_estate_<m|f>.jpg # Rabid-dog encounter (player's first look at the estate). 6 files: warrior/archer/mage × m/f. Path from CharacterClass.journeyImageName(gender:); replaced 2026-10-06 (1280×699 JPG)
│   ├── events/veles_night_2026/     # 2026-10-30 — Велесова ніч's own art, from its `artFrom` (Saturday 12:00) to the close (`EventArt`): capital.jpg (the map — square and both streets), palace.jpg (the empty throne), manor.jpg (the manor's first screen)
│   ├── events/christmas_2026/       # 2026-12-06 — «Зимові знамення»'s eight pictures, the owner's (`event-christmas-2026.md` §10): cub_blind / cub_pup / cub_teen / cub_wolf (the cub's card by stage), cub_find, deer, deer_bow, farewell_deer (only when the deer takes the wolf)
│   ├── travel/
│   │   └── road.jpg                 # 2026-10-08 — the road card (first-person from the saddle; the winter forest since 2026-12-02, the autumn one 10-31 → 12-01): setting out, turning back and the countdown are this picture with a new caption, ONE card per trip (`CapitalController.sendRoadCard` replaces the last)
│   ├── estate/                      # Per-tier estate artwork — level_<N>.jpg, N = estateLevel 1…7 (all tiers present)
│   │   └── level_1.jpg … level_7.jpg
│   └── capital/                     # Phase 6 — capital + per-location art; each place sends its own through sendCachedPhoto, text while the file is missing (market.jpg not supplied)
│       ├── welcome.jpg              # The capital map (2026-10-06; the autumn one since 2026-11-02) — shown on arrival in capital + on re-entry
│       ├── street_castle.jpg        # 👑 Замкова — the same map (2026-10-06, 11-02); its own file so the street can get its own art
│       ├── street_lower.jpg         # 🏘 Поділ — the same map (2026-10-06, 11-02)
│       ├── palace.jpg               # 👑 Палац — the throne room (2026-10-06); the decree card and the report question edit its caption, ≈500 of 1024
│       ├── trader.jpg               # Crамар (Trader) screen photo
│       ├── tavern.jpg               # Шинок (Tavern) screen photo
│       ├── master.jpg               # Майстер (Master) screen photo — every sub-screen (shop, repair, enchant, lesson, board) is edited into its caption, the longest ≈450 of 1024 (2026-10-06)
│       ├── fortune.jpg              # Ворожка (Fortune Teller) entry photo
│       └── fortune/                 # 22 Major Arcana card portraits (0_fool.jpg … 21_world.jpg, 1280 px; PNG until 2026-12-05)
│
├── Public/
│   └── favicon.ico
│
├── content/
│   ├── bestiary.md               # Per-enemy reference — SUPERSEDED, pre-rebalance numbers; the roster is `content/spec/spec-bestiary.md` §10
│   └── recipes.md                # Phase 5.2 — Workshop recipe reference (categories, inputs, outputs, stats, source-pool rules)
│
├── GDD.md                        # Game design document — read this
├── README.md
├── Package.swift
├── Package.resolved
├── .env.example
└── .gitignore
```

---

## 🚀 Getting Started

### Prerequisites

- **Swift 6.2+** toolchain
- **Xcode 16+** (optional, for IDE support)
- **Docker** (for PostgreSQL)
- **Telegram Bot Token** from [@BotFather](https://t.me/botfather)

### Installation

1. **Clone**:
   ```bash
   git clone <repository-url>
   cd RestOfIryna
   ```

2. **Start PostgreSQL**:
   ```bash
   docker run -d \
     --name roi-postgres \
     -e POSTGRES_USER=roi \
     -e POSTGRES_PASSWORD=your-secure-password \
     -e POSTGRES_DB=roi_db \
     -p 5432:5432 \
     -v roi_pgdata:/var/lib/postgresql/data \
     postgres:16-alpine
   ```

3. **Configure environment**:
   ```bash
   cp .env.example .env
   ```
   ```env
   TELEGRAM_BOT_TOKEN=YOUR_BOT_TOKEN_HERE
   DB_HOST=localhost
   DB_PORT=5432
   DB_USER=roi
   DB_PASSWORD=your-secure-password
   DB_NAME=roi_db
   ```

4. **Project path + Telegram username**:
   - `projectPath` is read from env (`ROI_PROJECT_PATH`) at module load with a Mac dev-path fallback. Set the env in your shell (`~/.zshenv`, systemd `Environment=`, etc.) — `.env` is loaded LATER using this very path, so the var must come from the real OS env, not from `.env`.
   - `@TGUserName` — your Telegram username in localizations

5. **Run**:
   ```bash
   swift build
   swift run
   ```

### Docker Reference

```bash
docker ps                                              # status
docker logs roi-postgres                               # logs
docker stop roi-postgres                               # stop
docker start roi-postgres                              # resume
docker exec -it roi-postgres psql -U roi -d roi_db     # psql shell
docker volume rm roi_pgdata                            # wipe data ⚠️
```

### Running Against a Remote Database

The database does not have to be local. If Postgres lives on another machine and
listens only on that machine's loopback (the usual hardened setup), point `.env`
at `127.0.0.1` and open an SSH tunnel first:

```bash
ssh -f -N -L <local-port>:localhost:<remote-port> <user>@<host>   # -f backgrounds it
```

The tunnel dies with the SSH process, so it has to be re-opened after a reboot.
Two gotchas worth knowing before you go hunting:

- **A host can run more than one Postgres.** A Docker container published on 5432
  and a native cluster on 5433 look alike from the outside; connecting to the
  wrong one fails with `role "<user>" does not exist`, not with a connection
  error. `pg_lsclusters` and `docker inspect <container> --format '{{.Config.Env}}'`
  tell you which is which.
- **Only one bot process may poll a token.** A second instance starves the first
  on `getUpdates` until the 30 s client deadline trips and the process dies with
  `HTTPClientError.deadlineExceeded` — which reads like a network fault but is
  not one. A run stopped at a debugger breakpoint still holds its poll: the
  process survives `kill -9` while the debugger traces it, so kill `debugserver`
  first. Check with `pgrep -fl RestOfIryna` before starting a new run.

### Deployment — the bot runs on a Hetzner server

Production is a **Hetzner Cloud server** (`artania@95.217.16.79`, Helsinki, x86_64, Ubuntu 24.04) since the move of
**2026-12-15 19:58**, running `@artania_gamebot` under **pm2** as the app `ROI` (`~/ecosystem.config.js`, boot unit
`pm2-artania`). Postgres 16 listens on 127.0.0.1:5432 only: `ArtaniaDB` is production, `artania_test` the walk's database
(unused since the move). Swift 6.2 sits in `/opt` on the PATH of a non-interactive ssh. Until the move the game ran on a
**Raspberry Pi 5** (`rpi5@192.168.0.203`, Postgres 15 on 5433): its bot is stopped and saved stopped, and its `ArtaniaDB` is
the old game (dumped to the Mac's `~/RestOfIryna-backups/` on 2026-12-16).

```bash
# on the server
cd ~/RestOfIryna && git pull --ff-only
setsid -f sh -c "swift build --product RestOfIryna > ~/build.log 2>&1"   # detached; incremental 40–180 s, a full one ~13 min
ROI_PROJECT_PATH=/home/artania/RestOfIryna ./.build/debug/RestOfIryna --content-digest   # must match the Mac
pm2 restart ROI                                                       # only on the owner's word
```

Things that are easy to get wrong:

- **Build debug, not release.** pm2's `ROI` app points at `.build/debug/RestOfIryna`. A change to `content/data` alone
  needs no build at all: `/reload` in Telegram, or a restart.
- **`Package.resolved` is not in git.** The server's is a copy of the Pi's (swift-telegram-sdk 4.6.0); never let it
  resolve fresh — the SDK is not upgraded without the burst test.
- **The Mac's `.env` holds production's token** — the same `@artania_gamebot` token the server uses. Never start a bot on
  the Mac until its `.env` holds another one (the plan: the old bot's token, `roi_test`, `ROI_MOVED_TO`).
- **A green Mac build proves nothing about Linux.** Swift 6 strict concurrency rejects
  references to Glibc's mutable globals that Darwin imports as computed properties —
  `fflush(stdout)` compiled on macOS and failed every Linux build for three months.
  Compile on the server before calling a change done.
- **Never build `main` against the Pi's `ArtaniaDB`:** `WipeForTheMove` would wipe the old game at that boot.

Verify from the log: `Content loaded: … hash …` (the hash says which bundle is really
live), `Bot identified as @…` (getMe worked, so `/link` can build invite links), and
Hummingbird listening — that last line only prints if `configure` ran to the end, so it
doubles as proof the database and migrations were fine.

### Finding Your Telegram User ID

DM [@ForwardInfoBot](https://t.me/ForwardInfoBot) — it replies with your ID. Access itself is no longer compiled in: send the account a `/link` invite (developer-only command) and they are added to `allowed_users` when they open it. `developerUsers` in `configure.swift` still names the admin accounts.

---

## 💡 Development Notes

### Adding a New Controller

```swift
final class MyFeatureController: TGControllerBase {
    override func attachHandlers(to bot: TGBot, lingo: Lingo) async {
        let router = Router(bot: bot) { router in
            router["/mycommand"] = onMyCommand
            router.unmatched = unmatched
        }
        await processRouterForEachName(router)
    }

    func onMyCommand(context: Context) async throws -> Bool {
        try await context.respond("Hello from ROI!")
        return true
    }
}
```

Register in `AllControllers.swift`:
```swift
static let myFeature = MyFeatureController(routerName: "myfeature")
static let all: [TGControllerBase] = [
    registration, mainController, settingsController, myFeature
]
```

Transition into it from another controller:
```swift
context.session.routerName = "myfeature"
try await context.session.saveAndCache(in: context.db)
```

### Session Caching

```swift
let session = try await User.cachedSession(for: tgUser, db: db)  // fetch or create
try await session.saveAndCache(in: db)                            // persist + refresh cache
await sessionCache.invalidate(telegramId: session.telegramId)     // drop cache entry
```

### Keyboards

```swift
// Persistent reply keyboard (main menu, exploration nav)
let markup = TGReplyKeyboardMarkup(keyboard: [
    [TGKeyboardButton(text: "🚶 Step fwd"), TGKeyboardButton(text: "🔙 Step back")],
    [TGKeyboardButton(text: "🎒 Bag")]
], resizeKeyboard: true)

// Inline keyboard (callbacks — exploration events, estate tiles, combat actions)
let inline = TGInlineKeyboardMarkup(inlineKeyboard: [
    [TGInlineKeyboardButton(text: "Continue deeper", callbackData: "explore:continue")]
])
```

### Localization

```swift
let text = lingo.localize("welcome", locale: user.locale)
let greeting = lingo.localize("combat.hit", locale: user.locale,
                              interpolations: ["damage": damage])
```

Add a new language by creating `Localizations/<code>.json` and adding a case to `SupportedLocale` in `configure.swift`.

For Ukrainian strings that address the player with a gendered word (past-tense `-в/-ла`, adjective, or намісник/-иця), use the gender-aware overload — it resolves `key.m`/`key.f` for `uk` and the plain `key` for English (no English duplication):

```swift
let text = lingo.localize("exploration.death", gender: user.gender, locale: user.locale)
```

`User.gender` ("m"/"f", nil = male) is picked at registration step 1. See `.memory/localization.md` for the full gendered-key list and the variants-vs-neutral-phrasing rule.

---

## 🔧 Configuration Reference

| Variable | Description | Required |
|----------|-------------|----------|
| `TELEGRAM_BOT_TOKEN` | Bot token from BotFather | Yes |
| `DB_HOST` | PostgreSQL host | Yes |
| `DB_PORT` | PostgreSQL port (default 5432) | No |
| `DB_USER` | PostgreSQL username | Yes |
| `DB_PASSWORD` | PostgreSQL password | Yes |
| `DB_NAME` | PostgreSQL database name | Yes |
| `PG_CONN_STR` | Full connection URL (alternative) | No |
| `ROI_OPEN_ACCESS` | `1`/`true`/`yes`/`on` opens the door: every account that writes is added to `allowed_users` (source `open`). Unset = invite-only via `/link`. Read at boot — a restart applies a change; the public test runs with it on since 2026-10-07 | No |
| `ROI_MOVED_TO` | The new bot's username (an `@` allowed): the closed door answers «🚚 Гра переїхала: @…» instead of refusing, and the door stays shut even with `ROI_OPEN_ACCESS` set. For the old bot after the 14.12 move, run as the owner's test bot. Read at boot | No |

Bot-level settings in `configure.swift`:
- `foundingUsers` — the ids the `allowed_users` table is SEEDED with; access itself lives in that table (`/link` to add someone, or `ROI_OPEN_ACCESS` to admit everyone)
- `developerUsers` — admin accounts; allowed unconditionally, before the table is read
- `SupportedLocale` — enum of languages with flag emojis

---

## 📚 Dependencies

- **[Hummingbird](https://github.com/hummingbird-project/hummingbird)** — HTTP server (webhook / health endpoint)
- **[Fluent](https://docs.vapor.codes/fluent/overview/)** — ORM
- **[FluentPostgresDriver](https://github.com/vapor/fluent-postgres-driver)** — Postgres driver
- **[AsyncHTTPClient](https://github.com/swift-server/async-http-client)** — HTTP client for Telegram API
- **[swift-telegram-sdk](https://github.com/nerzh/swift-telegram-sdk)** — Telegram Bot API bindings
- **[swift-dotenv](https://github.com/thebarndog/swift-dotenv)** — `.env` support
- **[Lingo](https://github.com/miroslavkovac/Lingo)** — localization

---

## 🗺️ Roadmap

ROI targets **1,000–3,000 concurrent players** in a shared world. Version 1 includes the full game vision: exploration, combat (PvE + PvP), estates, guilds, dungeons, taming, and the capital city with arena. (Territorial wars were part of that vision until 2026-09-15; see `GDD.md` §11.)

**The pre-release rebalance is done as code, and the game is deployed.** The
mathematics was rebuilt and all content plus all tuning moved into `content/data/`.
Phases 3–11 are closed: the data migration, the tuning tables, the new combat model, the
item budget, hot reload, the balance simulator that measures all of it, the Vigor rework
that made the estate load-bearing, the five content specifications
([`content/spec/`](./content/spec/), all approved), the bestiary level re-spread they
called for, the full wipe, invite-only access and the deployment (a Raspberry Pi until 2026-12-15, a Hetzner server since). Every number in a
spec is emitted by `roi-content spec`, never typed, so a specification cannot drift from
the generator it feeds.

**`time.scale` is 1.0 since 2026-09-09** — game time is real time. The wipe ran
2026-09-02, four accounts played the rebalanced build through 09-09 and reached level 10
on a tier-4 estate, and `validate --strict` reports zero errors and zero warnings.

**What is happening now is live-play polish: fixing what playing the deployed build
reveals**, plus the occasional small feature the play surfaces a need for. Thirteen
commits between 2026-09-09 and 09-12, and every single defect came from someone playing
rather than from a test — a forest that went quiet on the walk home, a road that priced a
second turn-back at five seconds, a rating labelled as a percentage, a full warehouse that
claimed the bag was empty, a tripping root that reported its own damage plus the hunger
tick as one number. The pattern worth knowing: each was a place where the code was right
and could not say so, or where a number was shown in a unit it was not measured in.

**The game is in a public test since 2026-10-07** — the bot's door is open to anyone who writes
to it (`ROI_OPEN_ACCESS`). **Since 2026-12-15 19:58 it is `@artania_gamebot` on a Hetzner server, on a fresh database** — the move
and the wipe in one, everyone from level 1; `820f710` runs since the 2026-12-16 19:25 restart (the deployed commit is kept in
[Prompt.md](./Prompt.md)). Everything below is live:
- since the 2026-09-28 restart: the bestiary's first tier and a roster re-solved against the gear
  players actually carry; mob XP halved on what the live database showed, loose silver on the
  trail, an escape that fails at most four times a fight; four all-time leaderboards; the capital
  split into two streets, and the King's 39-decree chain; the technique rework with a log of every
  forest fight, and the Training Ground as a room of the house;
- since the 2026-10-06 restart: tier 2 of the bestiary (fourteen creatures numbered by depth, a
  kill paying its full XP at any player level — until 2026-12-25); the forest growing with the manor (a creature's HP
  and ATK +10% per estate tier); the arena duel in simultaneous rounds as a cycle of three; the
  quest board as a scroll; the weapon following the player level with its first reforge a lesson
  at the Master; a tarot card phrased once; notices for a Vigor reward that will not fit and for
  a task turned ready; a support button; durability as each item's own; the Master's enchant as
  the armour's ladder, gated by its price alone (`content/spec/spec-items.md` §11); the fixes of a
  pre-deploy audit; the owner's screen art;
- since 2026-10-07/08: the open door, guilds founded from level 30, and a fix for the bot
  freezing (the SDK's own rate limiter deadlocked after a burst — it is off — plus a watchdog that
  restarts a frozen poll loop);
- since the 2026-10-09 restart: one road card per trip with the owner's picture; hunger charged
  only on a step that begins at 0 Vigor, and the forest edge saying what it costs; «Ви повністю
  відпочили» for every rest that tops out; the road to the capital open at 0 Vigor; the fortune
  teller once a game day (the next card at the later of the card's 6 h and the next noon); a
  fight's own HP line named «Ви» with the class icon; each weapon's own icon on the profile, the
  gear sheet and the weapon decree; «рівень» for «тир» on every Ukrainian screen.

**Live since the 2026-10-11 13:21 restart, built 2026-10-10:** the recipe notebook — «📌 У нотатник» on every price card (the
Master's lesson and enchant, the workshop, the kitchen, the estate, the Training Ground) and up to
three pinned cards behind «📌 Рецепти (N)» in the journal, priced afresh and gone silently once
done (`CreateRecipeNotes`). And the fortune
teller's dispel — «🕯 Відчарувати» ends a running card for 30 silver, and only then one final
«🔮 Друга карта» for 20 (`FortuneStage`, `AddFortuneStage`). And
the armour repair halved (`repairCostFraction` 0.25: the Forester set from zero 203 where it was 405).

**Live since the same restart, built 2026-10-11:**
- The premium currency, the **zlatnyk** («златник» 🟡). The owner credits it by hand in DBeaver: it is
  a `users` column outside the cached `User`. The watchman tells the player once per credit, and the
  profile shows «🟡 N златників» under silver while there are any.
- The palace's **«🟡 Канцелярія»** (the code's `treasury`), which sells one thing: the class change
  for 50 🟡 (100 until 2026-12-17), offered as «📜 Грамота про зміну класу». The class weapon is reforged at its tier and wear, and the techniques carry over. It
  runs in one transaction, with a purchase log.
- The profile's silver now declines («7262 срібники»).
- A level-up no longer takes the armour's HP.

Four migrations in all (`CreateRecipeNotes`, `AddFortuneStage`, `AddZlatnyks`, `CreateZlatnykPurchases`)
and content schema v22, shipped with the binary in one restart.

**Live since the 2026-10-13 18:54 restart, built 2026-10-11/12** (content schema v23, shipped with
the binary):
- the 🏕 Expedition walks there and back: half its 3-minute strides out and half home, so 30 / 60 /
  90 minutes turn at 5 / 10 / 15 km. The governor turns early below half his HP, or when his Vigor
  covers only the road home; he eats from the bag when he must, and holds the bag while he is out.
  The report names what he ate, an early turn and a death's losses (`PassiveRoute`);
- the silver line on every question that spends silver («✅/❌ 🪙 Срібло (є/треба)»);
- an apostrophe in a name («Дар'я»); a lone unit needs no quantity; a broken armour piece no
  longer counts toward its set;
- every delivery job pays at least what its items cost at the trader.

**Live since the 2026-10-17 17:40 restart, built 2026-10-13/17** (content schema v24, shipped with
the binary):
- the mage's «🌀 Магічний бар'єр» strikes back — a spark of 15% of a plain hit, the archer's size, on
  top of its 60% cut; it struck nothing before;
- the leaderboards turn pages of ten, and a fifth board, «🪙 Багатство», ranks the silver in the purse
  — other players by place only, never their sums;
- the registration welcome escapes a Telegram name, which had kept one player from ever seeing the
  language picker.

**Live since the 2026-10-23 22:46 restart, built 2026-10-20/23** (content schema v25, shipped with the binary;
one database migration, `AddExplorationHaul`):
- the forest goes on past km 49 — the rabid bear and the rabid pack roam every km past it and the
  deepest forage band answers there; until then 93% of steps past the horizon read «Лише тиша»;
- the hub stops saying hello: every way back to the menu reads «👇 Оберіть, куди далі»;
- the keyboard stays: a status line that brought the buttons back is no longer deleted with them,
  and a word typed at the estate or in the bag gives the menu buttons back;
- the warehouse describes a class weapon by its own tier, where it printed a raw key;
- a forest find or a kill drop takes as much as the bag still holds and leaves the rest («Сумка повна —
  ще 1 лишається на землі.»); one free slot and a find of two used to lose both;
- on the road, the button of the place the player is coming from names the way back («Щоб повернути до
  столиці — ↩️ Розвернутись.») under the countdown;
- the decree «Руки майстра» reads «🔨 Викувати щось у Майстерні», where «Виготовити річ» dated from
  craftable armour.
- the forest edge names the armour a death would take — «⚠️ У сумці броня, яку ви не одягли:», each
  piece, «Смерть у лісі забирає все із сумки, а одягнене лишається з вами.» — with «🛡 Одягнути» first,
  which puts it on in the empty slots; the duration picker carries it too. An edge left in the chat
  across a restart no longer starts an expedition from the capital or the road;
- every material is foraged at every km: the three zones no longer lock clay, potato, eggs and iron out of
  the shallows or berries, nuts, lumber and pebbles out of the deep — the chances shift with depth instead,
  and clay is the rarest find everywhere;
- coming home from a reconnaissance walk names what it brought — «Принесено:», the finds less what was
  eaten on the road, then «🪙 Знайдено N срібників» — where the manor door said only «Ви повертаєтеся додому»;
- the archer's Defend is «💨 Ухилитися» (was «Швидкий маневр»), with a line of its own — «Ви пірнаєте вбік і
  черкаєте ножем — …» — where it borrowed the warrior's «Ви тримаєте удар»;
- clay costs 24 🪙 at the trader, who buys it at 12 — the dearest of the forest's finds, where at 4 / 2 the
  rarest one was priced like a pine board; «Мʼясо в глині» is cooked from 2 🥩 + 1 🥔 + 🧱 + 🪵 and restores
  54 Vigor and 14 HP (135 🪙 at the tavern), so it still restores exactly what its ingredients cost.

**Live since 2026-10-31 02:01** (`20f5681`, content schema v29 with the binary):
- a plot costs materials: each type its own recipe — the farm 10 🪵 2 🟫 1 🔩 3 🥔, the sawmill 8 🪵 10 🪨 2 🔩 1 🧱,
  the mine 12 🪵 3 🟫 2 🔩 1 🧱, the coop 8 🪵 5 🪨 1 🧱 3 🥚 — the player's second plot twice that, the sixth six
  times, and the first without clay and iron. The build card lists them under «📜 Матеріали»; plots already
  built stay as they are.
- a fight wears less: a win takes one durability point in about half the fights, a flee 1 point (was 2), a death
  2 (was 3); a passive run rolls each of its fights the same way.
- the profile's «🛡 Спорядження» explains the wear under the list («🔧 Як зношується»): what each fight's end takes,
  the run, what a piece at 0 still gives, and the repair's shave — every number read from the data.
- the armour repair is back at its price before 10-11 — a point: hood 1, boots 1.6, breeches 2.5, jerkin 3 (the
  weapon stays at 1); the set from zero 405. With the softer wear, a day of fights costs about a tenth less repair
  than before the restart.
- the three Defend buttons strike harder, on the owner's numbers: «🛡 Парирувати» answers with 40% of a plain hit
  (was 30%) and still doubles DEF, «💨 Ухилитися» doubles the dodge (was ×1.5) and its knife strikes 45% (was 15%),
  «🌀 Магічний бар'єр» takes 30% off a blow (was 60%) and sparks 30% (was 15%). «🌑 Тінь лісу»'s knife stays at
  15%; an Attack is still the stronger tap.
- Велесова ніч, the first holiday (Sat 31.10 09:00 → Sun 01.11 18:00): the sick King's decrees, the palace's story
  and the flask, Veles's manor at km 5 left only by dying, the «🩸 Кров для Короля» board
  (`content/spec/event-veles-night.md`).
- the beasts from the moose on are a level stronger (2026-10-30): the moose … the rabid bear each a level up, about
  5–10% more HP and attack; the first four, the XP, the bands and the holiday's creatures unchanged
  (`content/spec/spec-bestiary.md` §14).
- the road between the estate and the capital shows an autumn forest from the saddle (2026-10-31, for the autumn).
- a coop's build banner agrees with its noun: «🐔 Курник закладений на ділянці N.» (it said «закладена»; «на слоті» until 2026-11-04).

**Live since 2026-11-05 13:28** (`46437bf`, content schema v30 with the binary and `PlantHazel`; the bag's item
card, `266d28e`, went with it):
- every estate starts with **the hazel** («🌳 Ліщина»): a plot in slot 1 that the player never chooses or
  builds, planted ripe when the estate is named, growing a forest nut an hour and holding five
  (`content/spec/spec-progression.md` §8). Every tier gains its slot, so the slots a player builds on stay as
  many as before; the plots already built move down one (the farm in «Ділянка 1» reads «Ділянка 2»), and every
  existing estate finds its hazel ripe. The first plot a player builds still costs the light first price, and
  «Перша ділянка» still asks for a plot of their own. The welcome after registration says where it stands.
- a plot's build card can be pinned to the journal: «📌 У нотатник» between «✅ Будувати» and «🔙 Назад», each button
  on a row of its own. The note reads «🌾 Ферма · Ділянка, маєток» with the materials of the player's next plot, and
  goes once a farm is built; building another type first keeps it, at the new price. The plot screens say «ємність»
  (was «єм»), and "capacity" in English.
- the «🩸 Кров для Короля» tab leaves 🏆 Рейтинги: a holiday's blood board shows only while the holiday is open
  (it stayed after Велесова ніч closed). The flasks and the palace's prizes are untouched.
- the capital's map on the square and both streets is the autumn one — orange trees, pumpkins at the gate, the
  castle labelled «Палац» (2026-11-02).
- the kitchen cooks several at once: a dish's card carries «🍳 ×5» and «🍳 Усі (N)» in a column under «🍳 Готувати», counted
  from the ingredients and the room in the bag and the warehouse; a bag that fills mid-batch sends the rest to the
  warehouse and the banner says how many went where. The workshop still makes one at a time (2026-11-04).
- the bag says how much room is left: «🎒 Сумка  5/35 місць (вільно 30)», «(5/35, вільно 30)» on the forest trail,
  «(вільно 30)» when the warehouse asks how many to take, and «(у 🎒 вільно 30)» when the trader asks how many to
  buy — the trader's questions quote the item's name (2026-11-04, the players' ask).
- «слот» is gone from the Ukrainian copy: a place for a plot is «Ділянка N» («➕ Ділянка 3 · вільна», «Ферма закладена на
  ділянці 3»), the bag's room is «місць», and a full bag says «вільно 1 місце / 3 місця / 5 місць» (2026-11-04). A built
  plot's button is its own icon and name — «🌳 Ліщина», and «🌾 Ферма (1)» / «🌾 Ферма (2)» when a type repeats.
- for the developer: `/news` sends one message — text or a photo, copied as written — to every registered player, any
  time and without a restart, after showing it back and asking «Надіслати N гравцям?» (2026-11-04).

**Live since 2026-11-07 21:16** (`11d16bb`, content schema v32 with the binary and two migrations):
- every creature the forest spawns drops one of five shared trophies beside its meat and hide: 💧 venom, 🪶 feather, 🦷 fang,
  📯 horn, 🐾 claw, 5% from the four nearest creatures and 15% deeper (`content/spec/spec-bestiary.md` §15).
- a step can turn up a plant, 3 steps in 100 anywhere in the forest: 🌿 thyme, 🌼 St John's wort, 🌱 wormwood, 🌸 pasque
  flower at 4 : 3 : 2 : 1 (`spec-bestiary.md` §16).
- the fortune teller brews **tinctures** from them for 10–40 silver: «🧪 Настоянки» on her screen, five recipes, a card that
  counts the bag and pins to the notebook. Two heals (+25% and +50% of the bar), thyme (+30% of the pool), strong thyme (the same,
  and every Vigor cost halved for an hour; a 50% chance to spend nothing since the 2026-12-22 changes, 25% for 30 minutes since 2026-12-24) and the sleep tincture, which saves the bag from one death on the way home
  (`content/spec/spec-tinctures.md`).
- the Ukrainian copy says «настоянка», never «зілля», on the bag's 🧪 category and everywhere else.
- every discard asks first, one unit and a lone unit included: «🥔 Картопля — викинути 1? Повернути не вийде.» (2026-11-07, the
  players' ask).

**Live since 2026-11-10 23:05** (`487b6b0`, content schema v33 with the binary and five migrations):
- «🐎 Стайня» on Поділ hires a **wagon** («🫏 Віз») for 1 hour / 3 hours / 1 day / 7 days at 100 / 190 / 670 / 2160 silver: 200
  places for anything the warehouse takes (gear a copy at a time, with its wear; never the class weapon). Leaving the estate the player
  chooses: on horseback in 2 minutes with the wagon left at home and its cargo out of reach in town, or with it in 3; the answer holds
  both ways. It waits in the yard during a walk. At home it is loaded and unloaded at the warehouse; in
  town the trader, the Master, the fortune teller, the jobs, the market, the guild vault and a trade take from the bag first and
  the wagon for the rest. An ended hire sends the cargo to the warehouse (`content/spec/spec-wagon.md`).
- A ✅ after a button's name says everything its card asks for is in hand: on recipes, the armour's enchant, the plot picker and the single upgrades.
- A double tap on the Master's enchant, the estate upgrade or the Training Ground pays once: each confirmation names the level it showed.
- The same stable hires a faster horse («🐴 Рисак») for the same four lengths at 50 / 100 / 340 / 1080 silver: every trip set out while
  it runs takes 1 min 30 s instead of 2. With the wagon alongside the road stays 3 minutes (`content/spec/spec-horse.md`).
- The estate's rooms and plots wear their own pictures: the warehouse, the kitchen, the workshop, the Training Ground and the five
  plot cards swap the photo of the estate's one message, and the manor comes back on the way out.
- the seven manor pictures, replaced by the owner's new ones (live at the second restart that night, 23:27).

**Live since 2026-11-29 17:10** (`9510352`, content schema v34 with the binary and three migrations):
- **Plot levels** (`content/spec/spec-progression.md` §9). Every plot has six levels, and a full takes 5 hours at each:
  - the hazel 5 → 10 🌰, the farm and the coop 5 → 15, the lumberyard 15 → 30 🪵;
  - the mine is a «Каменярня» of 15 🪨 at level 1, then a «Рудня» and a «Шахта» up to 30 🪨 + 30 🟤 iron ore;
  - a step costs the plot's build recipe × 2(L − 1) plus 50 / 200 / 450 / 800 / 1,250 silver, and its yes names the level;
  - names change every two levels, and every plot built before starts at level 1;
  - a harvest of a plot that is not full keeps each stream's part-grown unit, the ore on a clock of its own.
- **Iron from ore.** The workshop smelts 4 🟤 + 2 🪵 into 1 🔩, beside the ingot on its list. The trader deals in no ore.
- **The forest yields ore, never iron** (`spec-bestiary.md` §13.6): ore where iron was, 2–4 a find; before the workshop, iron was
  only bought — from the trader or from other players at the market — until the Master's smelt (built 2026-12-23).
- The walk's status card reads «Глибина: 7 км» in Ukrainian, where it printed a Latin «km».
- **The ingot is 10 🔩 + 2 🪵.** The trader buys ingots at 120 silver and sells none.
- **The King's chain follows the iron** (`content/spec/king.md` §6): «Камінь і залізо» asks stone and ore to be kept on the
  shelf (20 🪨 + 8 🟤, for 160 🪙 + 3 🍗), «Руки майстра» five iron smelted, and four new decrees — a plot of the player's own
  raised to level 2 (L6), 4 (L14) and 6 (L22), and a tincture brewed at the fortune teller (L9). The chain is 43 decrees; a
  player already past a new one skips it.
- **The iron jobs follow it too.** The Master's «Виплавка» counts iron smelted (2), «Ковальська руда» takes 8 ore from level 5,
  and the trader's «Оптовий день» asks 150 silver of sales.
- **The fortune teller gives jobs** (`content/spec/spec-tinctures.md` §7): «📜 Замовлення» under her cards — two herbs, a viper's
  venom, an eagle's feather or a tincture brewed with her, each for silver and Vigor.
- **The arena's Defend parries an Attack whole** and strikes back with a whole blow; a missed timer's Defend parries without
  striking; the duel's rules are printed on the arena's home; no job board draws a ▰▱ bar (2026-11-15).
- the decrees on plot level say they count the plots a player BUILT (the hazel does not count); «Руки майстра» asks for the
  smelt; a find the full bag cannot take no longer reads like a gain; a tincture, a smelt, the ingot or a dish that takes what a
  taken job waits for says so on its card (2026-11-22).
- a tarot card whose picture Telegram refuses arrives as text, and tapping the draw while a card runs shows the running card
  (2026-11-22).
- the profile says when the HP will be full — «❤️ Здоров'я: 52/194 · відновиться за 8хв» at the estate — and resting no longer
  slows down while the player taps around the estate (2026-11-22, the players' ask).
- the trader's «how many to sell?» offers «💰 Продати всі (N) · 🪙 M», naming the wagon's load when it carries some (2026-11-23,
  a player's ask).
- the watchdog no longer restarts a healthy bot right after the Pi boots (2026-11-22).

**Live since 2026-12-02 00:26** (`af37fd4`, schema v34 and one migration):
- the winter art: the owner's twenty pictures in twenty-two slots — the capital map, the road, the manor at every level, the plot cards,
  the estate's rooms, the trader and the palace (2026-12-01).
- winter on the walk, from 1.12 to 1.03 (`content/spec/spec-winter-forest.md`): the trip is the ice and the silver find has winter
  words; a hunter's fire names the next band's beast and roasts up to two raw meat; a stranger's sled stuck in a drift pays silver for a
  hand (🍖 2), his pocket empty one help in three; each at most once a walk, on the active walk only.

**Live since the move (2026-12-15 19:58)** — everything below, content schema v35 and eight migrations on a fresh database:
- the winter texts quote speech in «…», not „…“ (`8346e28`).

Opening by its dates (`28603e4`, 2026-12-03, audited and committed 2026-12-04; postponed 2026-12-17, OPENED 2026-12-20 12:00 — the
12-20 entries below):
- **the Christmas event «Зимові знамення»** (named 2026-12-06; `content/spec/event-christmas-2026.md` + `-part2.md`), 20.12 12:00 → 8.01
  12:00 (the dates of 2026-12-20) — a holiday without a manor:
  - **the wolf cub**: found on km 1–5 of an active walk and taken home; it grows through four stages on its own schedule, waits in
    «🏠 Дім» to be fed raw meat and stroked once a day for «🤍 Турбота», walks along from the puppy stage and, from the teen, chases a beast
    out of a fight once a walk;
  - **the carolers** (from 24.12 17:00): a host lights a window for nuts and berries (a bowl of kutia, 20 Vigor + 10 HP); a caroler picks
    it at the palace with a plot to praise, walks the road, and the plot grows two hours over its capacity; 🌟 light for both — the caroler's
    with a kutia, at the carol (a host's gift or thanks until 2026-12-20);
  - **the wondrous deer** (from 20.12 17:00 since 2026-12-20, with a notice of its own): a km a day per player, tracks on the way, met
    without a fight (12-06); a bow pays 🌟, «Вбити» gives a golden antler the winter sled's stranger buys for 100 silver;
  - **the farewell** (8.01 12:00): the wolf leaves with the deer, the care turns into 🌟, and each player reads the holiday's total —
    the thresholds and prizes are still to come;
  - **pictures** (§10, all eight the owner's, 2026-12-06): the cub's four stages, the find, the deer, its bow, and the farewell in which
    the deer takes the wolf — each with its text as the caption; optional files in `Assets/events/christmas_2026/`.

Shipped with the move itself:
- **zlatnyks for Telegram Stars** (`80b257e`, 2026-12-04, `content/spec/spec-stars.md`; two migrations, content schema v35):
  «⚙️ → 💛 Донат» sells 20 / 50 / 100 / 200 🟡 at 5 ⭐ each, the terms accepted once before the first purchase, `/terms` and
  `/paysupport` for players, `/refund` and `/reconcile` for the developer; a payment confirmed but never credited (a restart in
  between) is credited by the reconciliation a minute after each boot; the ledger and the carry-over survive a wipe. It ships
  with the move, on the new bot; the terms (version 2, 2026-12-06) add 30 days' notice if the game closes with no refund of
  unspent zlatnyks (point 3 names that exception) and «only from 18».
- **the invite-a-friend programme** (`4d8dc47`, 2026-12-05, `content/spec/spec-referrals.md`; one migration): a link per account on
  the same screen; when a brand-new account invited by it reaches level 5, 10 and 20, both sides are owed 200 / 500 / 1,000 🪙 and
  food, collected by «🎁 Забрати» milestone by milestone as the bag takes it; opens at `referrals.json` → `opensAt` — the wipe's
  moment, 14.12 at 20:00. The move's fresh database kept no list of old accounts, so every old player counted as new (accepted).
- **eight known defects** (`6e5ad93`, 2026-12-08; Swift + uk/en + `quests.json`, no migration): one open question a player and a «❌ Скасувати» that takes its
  own; `/menu` gives back the keyboard of the player's real state on every screen; a trade invite closes with its outcome, and a trade can be answered
  and continued from any screen in town; a mage whose fire outlives him wins on 1 HP; the hides and raw-meat jobs open at level 3; the Master's
  enchant list shows each piece's wear; an unknown arena button no longer loops.
- **the player's guide, «📖 Довідник»** (`79fe411`, 2026-12-06, `content/spec/spec-help.md`; Swift + uk/en, no content, no migration): `/help` and a
  button in Settings open twelve sections and 42 topics in one message, every number filled from the live content; `/settings` typed on
  any screen opens a Settings that works (a fight, a live duel and the registration keep the player).
- **a double tap pays once; a refused picture goes as text** (`4e700dd`, 2026-12-05; Swift only and the tarot's pictures, no migration):
  every known paid button names what its question showed — the Master's armour and the tavern's dish the balance, a craft, a smelt and
  a tincture what the card counted, the weapon and the bag the tier, a tavern roll the round count (only the newest result
  replays) — so the second of two fast taps redraws the screen and pays nothing; `sendCachedPhoto` sends the text alone when
  a picture does not go (anything but a blocked player); the 22 tarot cards are 1280-px JPEGs (10 MB, were 69 MB of PNG).
- **first-impression fixes** (`5d2fae3`, 2026-12-05, Swift + uk/en): the fortune screen redrawn after a draw, the archer's defence named
  «Тінь лісу» on every line, five Ukrainian lines declined by count («1 раунд / 3 раунди / 5 раундів»).
- **balance before the wipe** (`49cb899`, 2026-12-05, content only): the staff's t3 asks 1 🧱 (54 🪙, was 102); the forest pie heals 10, not 8.
- **the owner's changes from the first test-bot walk** (`a8ac404`, 2026-12-06; Swift + uk/en + content + `AddDeerFirstWalk`): a carol is a
  30-second road, the host's manor picture with «🎶 Заколядувати» and the road back (the caroler's line names no plot); the deer is
  met without a fight, never on the day's first walk, then on one walk in ten; winter's fire and sled at 1 of 100 each; «⚙️
  Налаштування» on the capital's square; no place buttons on the road.
- **the name rules** (`714cb02`, 2026-12-06, `content/spec/spec-names.md`; Swift + uk/en): ' - _ . between letters, Latin letters with
  diacritics, one emoji at each end of a name; nicknames unique; guild names under the same rule; `/rename` for a developer. No
  word filter, on the owner's word. **Unique nicknames held by the database** (`38fdea0`, 2026-12-06, `AddNicknameKey`): a stored key
  under a UNIQUE index, so two registrations in the same instant cannot take one name.
- **old chat buttons** (`a0dc205`, 2026-12-06; Swift only): registration's buttons act only at their own step; a button nothing claims
  loses its buttons instead of spinning (a message over 48 h cannot be deleted); the workshop's and kitchen's cards ask their room's
  estate tier; the plot build and step, the class change, a job's drop and the decree's «report anyway» name what their question
  showed — the buttons a wipe leaves in every chat act on the new character only as a fresh screen would.
- **the move's parts** (`4485a5a`, `4e5312e`, 2026-12-06): the terms above, `opensAt`, and `ROI_MOVED_TO` for the old bot.
- **the wipe itself** (`WipeForTheMove`, `d884f5f`): every player's unspent zlatnyks into the carry-over, then every player table emptied,
  one transaction; rehearsed on a scratch Postgres. Production started on a fresh database instead, so it found nothing, and the three
  old balances were carried by hand; on `main` since 2026-12-16.
- **winter estate art at registration and the road's «⏳ Статус»** (`045dcff`, 2026-12-14): a popup with the time left under the road card.
- **a class's card at registration** (`b7d314d`, 2026-12-15): the starting stats, the weapon and the flee chance, from the data.
- **«💛 Донат» and «👥 Запросити друзів»** (`d2a5cff`, 2026-12-15): the support screen sells only; the invitations on a screen of their own;
  Settings reads [📖 Довідник] [💛 Донат] / [👥 Запросити друзів] [🌐 Мова].
- **«Чат гри»** (`a607b0a`, 2026-12-15): a link to the game's chat under the capital's square and on the guide's «report» page; since 2026-12-24 on both streets, the tavern,
  the market and the restart notice too.
- **«⚖️ Правила гри»** (`3a735c4`, 2026-12-15): a link button under the guide's menu to the owner's telegra.ph rules.

**Live since 2026-12-16 19:25** (`dc17dfb`, content only): the techniques open at levels 10 / 15 / 20 (were 10 / 11 / 14).

**Live since 2026-12-16 23:24** (`d20d0f4`, one migration): the registration funnel — the Telegram name offered as a button at the
name step, a taken name answered «add a word or a digit», one reminder an hour into a stalled step, `[REG]` in the log.

**Live since 2026-12-17 23:44** (`351f6fd`, three migrations): the Chancellery's charters «📜 Грамота про зміну імені» and «… назви
маєтку» (50 🟡 each) and the class change at 50 🟡; «🫏 Бричка» (30 / 150 🟡) and «🏇 Скакун» (20 / 100 🟡) for a 1-minute road;
«🧭 Компас» (20 🟡) — a death lays the bag on its km, a walk with a Compass finds it; the walk's XP on «Принесено:» and the death
screen; the level board ranks on XP within a level; a newcomer's hint at the forest edge below level 3. **2026-12-18 09:38**
(`2141adb`, one migration): the Compass is spent only for a stash opened.

**Live since 2026-12-20 11:47** (`2496b2a`, two migrations): no third trip in a row; the profile's «🧭 N компаси»; every Chancellery
shortage names «💛 Донат»; the guide's beasts and estate levels on pages; the class icon on every board; text screens widened to their
buttons; the trader's «Мішок картоплі» from level 1, «Оптовий день» from 13; a recipe's note stays after the craft; «📦 Викласти на
склад» under a return's list; the home meal counting the warehouse; «💬 Чат гри»; every friend on «👥 Запросити друзів», twenty a page;
the developer's `/silver`, `/give`, `/items`. **«Зимові знамення» opened at 12:00** with its 12-20 copy (the find told without naming
the cub, the cub's path home, «куті» on the bowl, no count on a window's button) and the caroler paid at the carol (no host buttons).
**2026-12-20 17:02** (`fdbb21b`): the deer from 20.12 17:00 with a notice of its own; «Вбити» with the class's attack icon.
**Live since 2026-12-23 11:34** (`5f6db9c`, no migration): levels past 15 cost more, up to twice from 22, and the estate's rest takes 15
minutes; «🍞 Королівський пайок» — half the Vigor on estate tiers 1–2 (`spec-ration.md`); techniques at 3 / 2 / 3 Vigor; sparing Vigor is a
chance, so a card and a tincture combine (`spec-vigor-chance.md`); a hint on the estate at 0 Vigor with food at hand. The holiday: the
deer's first meeting on one walk in four; the cub a teen from 25.12, fed 1 / 2 / 2 / 3, its chase-off paying a quarter of the beast's XP.
**Live since 2026-12-24 15:02** (`0400b2a`, one migration, `TeachSmeltToWorkshopOwners`): the cub's button in «🏠 Дім» shows what today's care still waits for, 🥩 then 🤍; the
12:00 message says the cub is hungry; the fortune teller buys herbs and trophies (`content/spec/spec-teller-buys.md`, content schema v36);
the Master smelts ore into iron for silver (`content/spec/spec-master-smelts.md`); the active walk comes home with a report
in the expedition's shape, after a death too; the arena's Honor has five leagues, Новак to Воєвода, everyone's Honor as it was;
a repair at the Master costs half as much, the weapon's too; the workshop smelts for whoever took the Master's lesson.
**In the same restart**, before the carols opened at 17:00: the carolers' list opens with the nick, ten windows a page; three
of the carols' lines that read untrue; the star's notice says where to go and what a carol brings.
**Live since the 2026-12-25 21:46 restart** (`c1ee777` · `7c6e228` · `d0a7d67` · `a0e835e`, no migration): a carol's bonus stands in the list of plots, not only on the plot's own card;
the deer's tracks come under one step in four again; a window is lit once a day;
the hunter's winter fire bakes potatoes too, three portions in all (content schema v37).
**In the same restart** (`572dbf8` · `662ff1e`, content schema v38): a beast more than 5 levels below the player pays less XP (−5% a level, never below
70%), and from the moose on a kill gives 1–2 meat at 60% and hide at 40% (`content/spec/spec-bestiary.md` §17).
**Built 2026-12-27, not live yet** (one migration, `CreateGuildHouse`; content schema v39): **the guild's house** (`content/spec/spec-guild-house.md`) — founding from level 10,
five levels (12 / 14 / 16 / 18 / 20 members) built by all into one heap, a common table, three tasks a week, a tag `[ВВК]` by the name in the ratings, a board of guilds, handing the guild over.
The ranks are Ватажок · Хорунжий / Хорунжа · Ратник / Ратниця (2026-12-28; `leader` · `officer` · `member` in the code), and each member has a card. The founder sends one emoji as the emblem, no two alike (2026-12-29).
**In the same restart:** the ratings end at the first fifty (`bc02303`); the tarot's odds follow the player's level — no Devil or Death below 10, the Chariot and the Hanged Man
rare by 20 (`content/spec/spec-vigor-chance.md` §7); a beast is met past its own ground, 5% of the meetings for each one whose km lie behind (`content/spec/spec-bestiary.md` §18).
- Ad texts for channels and chats: [`content/ads.md`](./content/ads.md).

A concept for class sets is parked, nothing built (`.memory/class-sets-concept.md`). The deployed
commit, the digest baseline and the next step are kept in [Prompt.md](./Prompt.md).

What is still owed is a **deliberate first-hour walkthrough** — nobody has stepped through
the opening against a checklist, though since 2026-10-07 real newcomers walk it every day
(what they showed: `.memory/live-ops.md`) — plus one run of `/reload` against a real database, and a
walk across every surface deployed or committed but never opened (listed in
[TODO.md](./TODO.md) → "Walk list").
Progress lives in the "Full Rebalance" section of [TODO.md](./TODO.md), the reasoning in
[`.memory/rebalance.md`](./.memory/rebalance.md), and what a fresh session should do next
in [Prompt.md](./Prompt.md).

See [**GDD.md**](./GDD.md) for systems detail and scope notes — but note it predates the
rebalance, so treat its numbers as design intent rather than what the game currently
does. `content/data/` is the truth.

---

## 🙏 Acknowledgments

- The [Hummingbird](https://github.com/hummingbird-project/hummingbird) team
- [swift-telegram-sdk](https://github.com/nerzh/swift-telegram-sdk) by @nerzh
- The Swift Server Work Group for the ecosystem

*"Rest Of Iryna" is the working title; **ROI** is the persistent brand — the letters will find new meaning as the game grows.*
