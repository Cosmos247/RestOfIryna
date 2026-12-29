# Sparing Vigor is a chance (2026-12-22)

**Status: DECIDED by the owner and BUILT 2026-12-22, LIVE since the 2026-12-23 11:34 restart; §7 (the cards' odds by level) built 2026-12-27, LIVE since the 2026-12-29 21:19 restart.** §3's lines are his except the guide's paragraph, a draft for his look.

## 1. What was asked

The owner, 2026-12-22: the figure on a card should not lower the Vigor an action takes but be a chance that it takes none, which is easier
to combine — a −50% card with the −50% tincture should leave 25%.

**What was wrong with a multiplier.** Costs are 1–5 and round: a Defend at 1 never got cheaper, a flee at 3 lost a third, and a second
saver on top of the first moved nothing, because no action costs less than 1. A Міцна drunk under the Chariot was thrown away.

## 2. The rule

- **Each saver is its own chance that an action takes no Vigor**: the Chariot and the Hanged Man 50%, Міцна настоянка чебрецю 25% for its
  30 minutes (50% for an hour until 2026-12-23, §6). A card and the tincture leave 37.5% of the price on average.
- **The Devil mirrors it**: 50% that an action takes twice as much — exactly +50% on average, where rounding made a Defend 2 instead of 1.5.
- **The savers are asked first**, the Devil only about what they did not spare. The tincture under the Devil: 25% nothing, 37.5% the price,
  37.5% twice; 2.25 on an attack at 2.
- **One tap is one roll**: a step, an attack, a Defend, a technique, a flee (the mage's surcharge in the same spend), the sled.
- **The King's ration stays a fixed price** (`spec-ration.md`): newcomers can count on it. The chance works on that price too.
- **Worn ground finds less**: the third pass over a km finds 10 in 100, not 23 (`exploration.json` → `weightTiers`), because with two savers of 50% a
  step cost 0.5 (0.75 since 2026-12-23) and pacing would have paid. Raw food there is worth 0.29–0.36 a step now. A walk out and home passes each km twice and never
  sees it.

| what works | an action at 2 | an 18 km walk (164) |
|---|---|---|
| nothing | 2 | 164 |
| a card | 1 | 82, nine times in ten above 70 and below 94 |
| the tincture (since 2026-12-23) | 1.5 | 123 |
| a card and the tincture | 0.75 | 62 |
| the Devil | 3 | 246 (234–258) |
| the tincture and the Devil | 2.25 | 185 |

(The ranges are the 10th and the 90th percentile.) Told to the owner of a 50% saver: six unspared actions in a row come in about every second long walk, and
about half the walks on it cost more than the fixed half did, never more than without it.

## 3. On the screens

- **What luck did stands by the pool**, on the fight's and the walk's status cards (the owner's form): «🍖 53/110 (−0)» when it spared the
  action, «🍖 53/110 (−4)» when the Devil doubled it. An action at its plain price adds nothing.
- **The card, the profile, the reveal**: «🍖 50% шанс не витратити снагу» and «🍖 50% шанс витратити вдвічі більше снаги»
  (`vigor.chance.spare` / `.double`).
- **The tincture**: «🍖 +30% Снаги · 25% шанс не витратити снагу · 30хв».
- **The guide**, «🍖 Снага» (a draft): «Деякі карти й Міцна настоянка чебрецю дають шанс не витратити снагу на дію, і разом вони діють обидві.
  Коли пощастило, біля снаги стоїть (−0). Диявол навпаки: може забрати вдвічі більше.» The walk's page says a fifth of the finds.

## 4. As built

- `VigorMath` (ROISim): `charge` is the roll, `average` the design's number; the data did not move — a card's `vigorDrainMultiplier` is the
  AVERAGE it costs (×0.5 → 50% to spare, ×1.5 → 50% to double; `fortune.vigor_chance_range` refuses more than 2), and `vigor_thrift` a percent
  chance (`tincture.thrift_range`, 1–99). The schema stays v35.
- `VigorService.cost` is the PRICE (a button prints it), `drain` rolls, `worstCost` is what the 🏕 governor eats
  against before a stride, `roadCost` (the Devil's average, no saver's) what he plans the road home by.
- `User.vigorLuck` carries the roll to the status card of the same tap; it is no column, and `RouterStore` clears it before every update.
- **`fight_log.vigor_spent` = 0 no longer proves hunger**: a short fight can be spared whole (`.memory/live-ops.md`).
- 898 tests (`VigorChanceTests`), `validate --strict` clean, `simulate` unmoved; of the digest only `tuning` moved.

## 5. The hungry governor's hint (the same evening)

At 0 Vigor, at home, with food that is eaten as it is: the estate's root says «🍖 У коморі пахне горіхами й ягодами, а ви ледь тримаєтесь на
ногах. 🎒 Сумка → 🍖 Їжа.» — or «🏠 Дім → 📦 Склад.» when it lies in the warehouse alone, because the bag's card opens only on what the bag
holds. The owner picked the text of three. Why: 25 of the 29 players at 0 Vigor that evening held a full pool of food.

## 6. The tincture weakened (2026-12-23, the owner)

«Міцна настоянка тепер повинна давати 25% шансу та на 30 хвилин» (`items.json` → `potion.thyme_strong`: 25, 1800 s; live since 2026-12-24 15:02). The +30% of the pool, the recipe and her
30 🪙 stay. In the same play it spares a quarter of what it did: half the chance for half the time. The cards keep their 50%. A bottle already drunk runs as it was
stamped; one still in the bag gives the new effect. Worn ground's finds stay at 10 in 100: pacing under a card and the tincture costs 0.75 a step now.

## 7. The cards' odds follow the level (2026-12-27, the owner)

«Для гравців початківців взагалі не повинна випадати карта Диявол, а для гравців високих рівнів шанс випадіння карти на зменшення снаги [має бути] дуже
маленьким.» Until then every card was one in 22 at every level. **Built 2026-12-27, LIVE since the 2026-12-29 21:19 restart.**

- **The Devil is not in the deck below level 10** (`fortune.json` → `minLevel`; 6 and 15 were offered). From 10 he is a card like the rest.
- **Nor is Death** (−10 attack, −10 defence for the window; proposed, the owner's yes the same day): it takes 10 of a level-1 warrior's 19 attack and a quarter of a
  level-10 one's 39.
- **The Chariot and the Hanged Man grow rare between 10 and 20** (`fade`: the weight slides from 1 at level 10 to 0.2 at level 20 in a straight line). Of three
  curves the owner took «Б»; to 1% on the same slope and a cut to 1% at once from 15 were offered.
- **The Lovers and the World, which fill the pool at once, stay as they were** (asked).
- **The Chariot and the Hanged Man are never likelier than they were** (the owner: «Не треба давати Колісниці чи повішеному збільшеного шансу»): what the Devil and
  Death leave below 10 goes to the other eighteen cards alone. What the two lose from 11 on the rest share equally.
- The free card and the second one are dealt by the same odds (`FortuneDeck`, `FortuneCatalog.draw(atLevel:)`).

| level | the Devil, and as much Death | the Chariot or the Hanged Man | every other card |
|---|---|---|---|
| 1–9 | — | 9.1% | 5.1% |
| 10 | 4.5% | 9.1% | 4.5% |
| 12 | 4.6% | 7.7% | 4.6% |
| 15 | 4.7% | 5.7% | 4.7% |
| 17 | 4.8% | 4.2% | 4.8% |
| 20–40 | 4.9% | 2.0% | 4.9% |

- **No screen says it, the guide neither** (the owner: «туда взагалі в цих змінах псевдорандома нічого додавати не потрібно»).
- Two validator rules for the fields and one for a level at which nothing could be drawn (`fortune.min_level`, `fortune.fade_range`,
  `fortune.deck_empty_at_level`); `FortuneDeckTests` pins the table. Both numbers are a `/reload` once v39 is live.
