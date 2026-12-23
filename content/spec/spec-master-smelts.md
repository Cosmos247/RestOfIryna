# The Master smelts ore for silver (2026-12-23)

**Status: SIGNED OFF («Затверджую разом із підказкою та галочкою») and BUILT 2026-12-23; NOT live — it goes out with the restart that ships
`spec-teller-buys.md`** (content schema v36, Swift and Lingo). §2 holds the owner's decisions, §7 what the build did. **§8 (the same night): his smelting
lesson, which the player's own workshop now waits for** — with a migration.

## 1. What was asked

The owner, 2026-12-23: «хочу щоб майстер переплавляв для гравців руду на залізо. Це він буде робити за срібники, гравцям не потрібно буде
давати йому брус».

Today ore becomes iron only in the player's own workshop (4 🟤 + 2 🪵 → 1 🔩), which opens at estate T3, and the step to T3 itself asks 8 🔩. So
before T3 found ore waits in the warehouse and iron is only bought. That was decided on 2026-11-13 (`spec-progression.md` §9.2.22), and this
replaces it; it also answers `TODO.md`'s open item «Iron before the workshop».

## 2. Decided (the owner, 2026-12-23)

1. **The Master smelts 4 🟤 into 1 🔩 for 10 🪙, with no board.** 12 🪙 was recommended and not taken (§5 says what the difference does).
2. **It counts neither for the decree «Руки майстра» nor for the job «Виплавка».** The decree asks for the player's own furnace («Куплене чужими
   руками нічого не варте. Розпаліть горно…»); the job is the Master's own, and he would be doing it for the player.

## 3. How it plays

- **«🔥 Виплавити залізо»** in the Master's menu, on a row of its own under «⚒️ Полагодити · ✨ Покращити», always there. It wears the «✅» of the
  other buttons when one piece can be paid for (`ReadyMark`).
- **The card** is a caption edit of his photo: his words, the ore and the silver as `RequirementLine`s, and the buttons «🔥 Виплавити» (one piece),
  «🔥 Усі (N) · 🪙 M» when N is 2 or more, «🔙 До майстра». N is what the ore and the purse both cover.
- **No gate**: no player level, no estate level. The silver and the ore are the price.
- **What it draws on** is where he stands: the bag, and the hired wagon while it is in town. The iron goes to the bag, then the wagon. Four units
  leave for each that comes, so there is room; a store left over its cap refuses and takes nothing.
- **At once**, like every craft in the game.
- **A tap pays once.** Each button carries what the card counted (`CraftMath.covered`); a mismatch — the second of a double tap, a card left in chat —
  redraws the card and takes nothing. The ore, the iron and the silver move in one transaction.
- **Short of ore or silver**: the shortage modal, the card stays.
- **«⚠️ Взяте замовлення»** stands under the price when a taken «Ковальська руда» waits for the ore, as on the workshop's card.
- **«⚠️ Відкритий указ»** stands there too while «Камінь і залізо» is open and its 8 🟤 are not all in the warehouse (2026-12-23, a side agent's note the owner
  passed on): he takes from the bag and the wagon, never from the shelf, so ore not put by yet would go into the fire, and the chain waits for it.
- **The player is told that it does not count** (§2.2): while «Виплавка» is taken or «Руки майстра» is the open decree, the card carries one line more
  (§4). Without it the player would pay for a smelt that moves nothing.
- **The workshop's price does not change**: 4 🟤 + 2 🪵, from T3, and both the decree and the job count it. Since §8 it waits for his lesson.

## 4. Copy

| where | uk | en |
|---|---|---|
| the button in his menu, the card's heading | 🔥 Виплавити залізо | 🔥 Smelt iron |
| his words | «Чотири грудки — один шматок. Дрова мої, срібло ваше.» | «Four lumps make one piece. The firewood is mine, the silver is yours.» |
| the price | ✅ 4× 🟤 Залізна руда  (18/4)<br>✅ 🪙 Срібло  (140/10) | the same lines |
| the card's buttons | [🔥 Виплавити] · [🔥 Усі (4) · 🪙 40] · [🔙 До майстра] | [🔥 Smelt] · [🔥 All (4) · 🪙 40] · [🔙 To the Master] |
| the banner | ✅ Виплавлено 4× 🔩 Шматок заліза — у сумку 🎒 · −🪙 40 *(the workshop's line; «— на віз 🫏» when the bag is full)* | ✅ Smelted 4× 🔩 Iron Lump — added to backpack 🎒 · −🪙 40 |
| the open decree that wants the ore | ⚠️ Відкритий указ: **Камінь і залізо** — на складі 3/8 🟤 | ⚠️ Open decree: **Stone and iron** — in the warehouse 3/8 🟤 |
| the line of §3, by what is open | ℹ️ Замовлення «Виплавка» рахує лише плавку у вашій Майстерні. · ℹ️ Указ «Руки майстра» рахує лише плавку у вашій Майстерні. | ℹ️ The job «Smelting» counts only what you smelt in your own Workshop. · the decree's the same |
| the guide, «Майстер» | Продає броню й покращує її, лагодить броню та зброю, переплавляє руду на залізо, дає перший урок перековки. *(new line under it:)* Плавка: {руда} і 🪙 {ціна} за шматок, брус не потрібен. *(and «Матеріали для уроку, покращень і плавки він бере із сумки…»)* | … smelts ore into iron … · Smelting: … a piece, no board needed. |
| the guide, «Майстерня» | Залізо в лісі не знаходять, там лише руда. Поки Майстерні немає, руду переплавить Майстер у столиці, або купіть залізо в Крамаря чи на Базарі. | … Until you have the Workshop, the Master in the capital smelts your ore, or buy iron from the Trader or at the Market. |
| the guide, «Де взяти залізо?» | Виплавити з руди: у своїй Майстерні (шлях, як зараз) або в Майстра в столиці, 🪙 {ціна} за шматок. *(the rest unchanged)* | … in your own Workshop (…) or at the Master in the capital, 🪙 {price} apiece … |

The names of the job and the decree and every number are read from the data, never typed.

## 5. What it changes

<!-- generated: roi-content spec economy -->
**Where a piece of iron comes from** — and the 8 of the step to T3

| from | a piece | the step's 8 |
|---|---|---|
| the trader | 20 🪙 | 160 🪙 |
| the Master | 10 🪙 + 4 `mat.iron_ore` | 80 🪙 + 32 `mat.iron_ore` |
| the player's workshop, from T3 | 4 `mat.iron_ore` + 2 `mat.pine_lumber` | — |
<!-- /generated -->

- **Ore is the slow half.** A walk to km 10 and back brings 0.76 🟤 on average, to km 49 10.95 (`.memory/rebalance.md`, 2026-11-13); a mine gives 6 🟤 a
  full from level 2.
- **Silver leaves the game** with every smelt — a sink, of which there are few (`spec-economy.md` §4).
- **Ore does not turn into silver through plain iron**: the trader buys a piece at the same 10 🪙. **Through an ingot it does, a little**: 10 🔩 at 100 🪙 and two
  boards at 8 make what he buys at 120, so 12 🪙 for 40 🟤. It needs the workshop. 12 🪙 a piece would have closed that; the owner took 10.
- **The workshop's smelt stays the cheaper**, by the boards' price of 8 🪙 against 10; for a player with a lumberyard, by more.
- **The job «Дефіцит заліза»** (5 🔩 for 91 🪙 authored) costs 50 🪙 and 20 🟤 this way, against 100 🪙 at the trader.
- **The decrees keep their order**: «Камінь і залізо» still asks 8 🟤 in the warehouse, «Руки майстра» still waits for the workshop.

## 6. Approved with the sign-off, beyond the sample

1. The «ℹ️» line for a taken «Виплавка» or the open «Руки майстра» (§3) — only while the job or the decree still waits for a smelt.
2. The «✅» on the menu's button (§3), the house rule for a card's button.

Not built, not asked: the card's «📌» for the journal; «×5» between one and «Усі».

## 7. What the build did

- **Content.** `master.json` → `smelt`: the furnace's recipe by its id, `leavesOut` the boards, the fee — so the 4 : 1 is written once, in `recipes.json`.
  Required; it joined schema v36. After the first release the price is a `/reload`. The digest names it (`records` alone moved: `17947dc515619c8c`).
- **The validator** refuses a recipe that is not the furnace's (`master.smelt_recipe`), a `leavesOut` the recipe does not hold or that leaves nothing to pay
  (`master.smelt_leaves_out`), a fee below 1 (`master.smelt_silver`) and one below what the trader pays for the iron (`master.smelt_arbitrage`): **9 🪙 is
  refused, 10 is the floor** while he pays 10.
- **`MasterSmeltService`** is the one funnel: `CraftMath` for the plan, the batch and the stamp, `WagonService` for the stores, one transaction for the ore, the
  iron and the silver. It never records `ironSmelted`, which is §2.2; `notes` finds the jobs and the decree of the card's «⚠️» and «ℹ️» lines.
- **`CapitalController+Smelt`**: `master:smelt` the card, `master:smeltok:<times>:<counted>` the tap. The banner is the workshop's own, with «на віз 🫏» and a
  split of its own.
- **His words name the 4 : 1** («Чотири грудки — один шматок»), and the guide says «брус не потрібен»: `MasterSmeltTests` holds both to the recipe.
- **No migration.**

## 8. The lesson: the workshop's smelt is taught (2026-12-23, the owner)

«Квест для 3 рівнів, де майстер вчить переплавляти, і після цього відкривається можливість переплавляти в майстерні маєтка» — the weapon lesson's shape, read as
estate level 3, where the workshop opens. **Status: decided and BUILT the same night, NOT live** (the same restart; a migration). An errand that would have opened the
Master's own paid smelt was offered first, on a misreading, and dropped.

**Picked (1А, 2А):**
1. **Whoever already has a workshop counts as taught** (34 of 128 that noon) — nothing is taken from anyone. Not taken: the lesson for all.
2. **The price is one ordinary smelt and 30 🪙**: 4 🟤 + 2 🪵, and the piece is the player's. Not taken: 12 🟤 + 6 🪵 + 50 🪙 for three.

The texts were shown with both questions and not commented on; they are built as shown.

**How it plays**
- «🔥 Урок: плавити руду» stands in his menu from estate level 3 until it is taken, with «✅» when the ore, the boards and the silver are there. No player level is asked.
- The card: his words, «📜 Ціна уроку» with the three lines, [🔥 Плавити], [🔙 До майстра]. He draws on the bag, and the wagon while it is in town. «⚠️» stands under the
  price when a taken job or the open decree waits for the same ore or boards — the house rule of every recipe card, beyond the sample.
- After it: the smelt's banner, then his words and «🔥 Ви навчилися плавити залізо. Тепер руду можна переплавляти в 🛠 Майстерні маєтку.» as a message of its own.
- Before it the workshop still lists «🔩 Шматок заліза», never with «✅»; the tap answers «Ви ще не вмієте плавити руду. Майстер на Подолі покаже — зазирніть до нього.»
- **His own smelt for 10 🪙 stays, for everyone, before the lesson and after it.** The lesson's piece counts neither for «Руки майстра» nor for «Виплавка», like every
  smelt in his shop.

**As built**
- The smelt is a **learned recipe**, as the innkeeper's dishes are: a `learned_recipes` row for `recipe.smelt_iron`. `RecipeCategory.requiresLearning` is true for the
  furnace, so every card and tap that asked it for a dish asks it for the smelt; `LearnedRecipe.knows` is the one question.
- `master.json` → `smelt.lessonSilver` (required, ≥ 1: `master.smelt_lesson`; joined v36). `MasterSmeltService.lesson` shares the bench and the transaction with the paid
  smelt; the ore, the boards, the silver, the iron and the row move together. A lesson already taken is stale, so a double tap pays once.
- **A furnace recipe the Master does not name is reported** (`reachability.recipe.unreachable`): nobody could learn it.
- `TeachSmeltToWorkshopOwners` writes the row for every account at estate level 3 or above. The check for the table is in its header.

Not asked, not built: the card's «📌»; a line about the lesson on the decree «Руки майстра», which comes two decrees after the workshop.
