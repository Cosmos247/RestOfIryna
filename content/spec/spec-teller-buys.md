# The fortune teller buys herbs and trophies (2026-12-23)

**Status: SIGNED OFF («Затверджую з запитанням») and BUILT 2026-12-23; LIVE since the 2026-12-24 15:02 restart** (content schema v36, Swift and
Lingo; no migration). §2 holds the owner's decisions, §7 what the build decided.

## 1. What was asked

The owner, 2026-12-21: «Якщо додати ворожці можливість купляти у гравців ресурси для настоянок, то яку б ти поставив ціну для кожного
ресурса». 2026-12-23: «хочу щоб Ворожка купляла ресурси для зілль». Today no NPC buys a herb or a trophy: they are brewed, given to her
job board, or sold on the Базар.

## 2. Decided (the owner, 2026-12-23)

1. **She buys the eight ingredients of her tinctures**, four herbs and four trophies.
2. **And the claw** («Додай кіготь»), which no tincture takes yet. It is the one exception to `spec-bestiary.md` §15.2.4 (a trophy is not
   sold until it has a use).
3. **The prices are the proposal of 2026-12-21, not its half.** The halves were picked first («поки, потім змінимо») and replaced the same
   evening. The claw is derived from them: one sixth above the horn, because it drops from km 21 and the horn from km 12.

<!-- generated: roi-content spec tinctures -->
| she buys | a unit 🪙 |
|---|---|
| 🌿 `mat.herb_thyme` | 5 |
| 🌼 `mat.herb_st_johns_wort` | 7 |
| 🌱 `mat.herb_wormwood` | 10 |
| 🌸 `mat.herb_pasque_flower` | 20 |
| 💧 `mat.trophy_venom` | 8 |
| 🦷 `mat.trophy_fang` | 8 |
| 🪶 `mat.trophy_feather` | 10 |
| 📯 `mat.trophy_horn` | 12 |
| 🐾 `mat.trophy_claw` | 14 |
<!-- /generated -->

4. **A lone unit is asked about too** (the owner, by the sign-off): she sells nothing back, so a mis-tap on a 🌸 would be final. The house rule
   (a quantity whose only answer is 1 is not asked) stands everywhere else.

## 3. How it plays

- **«💸 Продати»** on her screen, under «🧪 Настоянки», in every state of that screen. The words of the screen do not change.
- **The list** is a caption edit of her photo: the heading, her words, the balance, and one button for each of the nine the player holds,
  in the trader's form («🌿 Чебрець · 🎒 6 · 🪙 5»). No categories. With none in hand it says so.
- **What counts** is the bag, and the hired wagon while it is in town (`WagonService.townStock` / `take`): she stands in the capital, which
  has no warehouse.
- **The quantity question is the trader's**: a typed number, «💰 Продати всі (6) · 🪙 30» carrying the count it saw, «❌ Скасувати», and the
  «⚠️ Взяте замовлення» line when a taken job waits for the item.
- **A lone unit** is asked about too (§2.4), by a yes or no of its own: «Продати «Сон-трава» за 🪙 20? Назад Ворожка не продає.» with «✅ Продати»
  and «❌ Скасувати» (the owner's pick of two; not taken: the quantity question with «Продати всі (1)»). The job's ⚠️ line stands under it.
- **She only buys.** What was sold to her cannot be bought back.
- **It feeds nothing of the trader's**: not his «Оптовий день», not the decree that asks for a sale to him.
- **The prices do not grow with the level**, as the trader's do not.

## 4. Copy

| where | uk | en |
|---|---|---|
| the button on her screen | 💸 Продати | 💸 Sell |
| the heading | 💸 Продати ворожці | 💸 Sell to the fortune teller |
| the body | Ворожка перебирає вашу здобич сухими пальцями: трави підносить до носа, ікла — до свічки. | The fortune teller sorts your haul with dry fingers: the herbs she lifts to her nose, the fangs to the candle. |
| her words | «Зайве не викидайте, несіть мені. У моїх руках і гадючий зуб стане ліками.» | "Do not throw the spare away, bring it to me. In my hands even a viper's tooth turns to medicine." |
| nothing to sell | При вас немає ні трав, ні трофеїв для казана. | You carry no herbs and no trophies for the cauldron. |
| the question about one unit | Продати «Сон-трава» за 🪙 20?<br>Назад Ворожка не продає. · [✅ Продати] [❌ Скасувати] · *a word typed instead:* ❌ Оберіть кнопку | Sell «Pasque Flower» for 🪙 20?<br>The Fortune Teller sells nothing back. · [✅ Sell] [❌ Cancel] · ❌ Choose a button |
| the banner | ✅ Чебрець ×6 — продано за 🪙 30 *(the trader's own line)* | the trader's own line |
| the guide, «Звірі» | Крамар їх не купує: з деяких Ворожка варить настоянки, а зайві вона купує. Продати їх можна й на Базарі. | The Trader does not buy them: the Fortune Teller brews tinctures from some and buys the spare ones. You can also sell them at the Market. |
| the guide, «Крамар» | Руду, трави й трофеї звірів він не бере: руду продають на Базарі, а трави й трофеї — Ворожці або теж на Базарі. | He does not take ore, herbs or beast trophies: ore sells at the Market, herbs and trophies to the Fortune Teller or at the Market too. |
| the guide, «Настоянки», its last sentence | Трави ростуть у лісі, трофеї дають звірі. Зайві Ворожка купує: *(the nine with their prices, from the data)* | Herbs grow in the forest, trophies come from beasts. The Fortune Teller buys the spare ones: … |

## 5. What it changes (from the data and the 2026-12-21 estimate)

- **A walk to km 10 and back** brings about 0.6 herbs and 0.46 trophies (`spec-tinctures.md` §4), so about 8–9 🪙. The busiest players would
  make some 150–250 🪙 a day.
- **It is new silver** in a game with few sinks (`spec-economy.md` §4).
- **Her job stays the better pay**: from 25 🪙 and 20 🍖 for two herbs or one venom or feather, once a day.
- **The Базар gets a floor.** The active lots read on 2026-12-23 asked 5 🪙 for a fang, 6 / 14 / 50 for a venom, 18 for a pasque flower, and
  nothing for the other six. The cheapest of each stands below her price, about 50 🪙 of difference in all. The lots under her price will go,
  and nobody will ask less than she pays.
- **The first day** will be larger than the rest: everything put by since 15.12 can be sold at once. How much that is has not been read.

## 6. Open

- **How much is put by** in the bags and the warehouses, so what the first day will pay — not read (§5).
- **The claw** still has no recipe; a sale is all it is for.

## 7. What the build did

- **Content.** `fortune.json` → `buys`: `{ itemId, silver }`, required — **schema v36**, so the first release is a restart with the content and
  the binary together; after it a price is a `/reload`. The digest names every row (`records` alone moved: `2d738e33c49d67c9`).
- **The validator** refuses an unknown item, a repeat, a price below 1 (`fortune.buy_price`) and an item the trader sells for less than she pays
  (`fortune.buy_arbitrage`).
- **One question and one sale for both buyers** (`TownBuyer`: what a unit is worth, and the prefix of the callbacks). The trader's prompt, its
  «Продати всі» and its typed number carry the buyer; `TraderService.sell(…to:…)` feeds the trader's job and decree only for him.
- **The list** is `CapitalController+TellerBuys`; its rows are the trader's (`sellRowLabel`). An old row — sold out since, or dropped by a
  `/reload` — asks nothing and redraws the list.
- **A price is read at the sale**, not carried by the question: a `/reload` that moves it while a question is open sells at the new one — the trader's
  own behaviour. The count is what the button carries.
- **The button** is the trader's «💸 Продати», in every state of her screen, not on the card's reveal.
- **The guide** says it in three places (§4); `TellerBuysTests` pins that she takes every herb and trophy and the trader none.
