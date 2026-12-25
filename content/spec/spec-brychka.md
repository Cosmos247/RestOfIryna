# The Brychka — the zlatnyk wagon that rides faster (2026-12-16)

**Status: signed off 2026-12-17 (the owner: «Підпис спеку брички») and BUILT the same night, committed at PLACEHOLDER prices (the owner: «Закоміть з тимчасовими цінами»), priced by the owner the same evening — 30 / 150 🟡 for a day /
a week, the month dropped (§2.4, §6) — LIVE since 2026-12-17 23:44.** §2 holds the owner's decisions from the 2026-12-16 quizzes; §3 is how it plays,
proposed — the sign-off approves it (§3.1's one clock and §3.6's silence already picked by the second quiz); §5 the copy, a draft; §6 the prices, the owner's. The code says `brychka`; the player
reads «Бричка». It is the wagon of `spec-wagon.md` — the same row, the same cargo, every rule of the town and the home — only faster.

## 1. What was asked

The owner, 2026-11-09, building the Rysak: «Поки 3хв. Потім буде окремий, донатний віз, який йде швидше» (`spec-horse.md` §7). The
owner, 2026-12-16, after the rename charters (`spec-chancellery.md`): «Продовжимо з донатним меню. Давай перейдемо до швидкісного
пересування. Додамо швидкого воза. Запропонуй варіанти реалізації.»

## 2. Decided (the owner, 2026-12-16)

1. **A hire of its own, for zlatnyks** — picked over a zlatnyk team of horses for the silver wagon and over a wagon owned for good.
2. **A crossing with it takes 1:00** — faster than anything silver buys (the road 2:00, the Rysak 1:30, the wagon 3:00); picked over
   1:30 and 2:00. To its holder the Rysak gives nothing — accepted with the pick.
3. **200 places, the wagon's own** — zlatnyks buy time, not what a trip can carry; 300 was offered and not taken.
4. **Lengths: a day and a week** — 1 / 7 / 30 days until 2026-12-17, when the owner dropped the month («треба прибрати можливість
   придбання на місяць. Тільки день та тиждень»); the prices §6.
5. **Sold in the Chancellery** — picked over the stable and over both.
6. **The name «Бричка»**, picked from Бричка / Швидкий віз / Тарантас / Ридван.
7. **The icon 🫏, the wagon's own** — it is the same wagon. (The quiz printed 🫨 by my typo; the option read «як у воза».)
8. **The stable warns**: hiring the Rysak or the silver wagon while the Brychka runs is allowed, and the question says so (§3.5).

## 3. How it plays (proposed — the sign-off approves this)

### 3.1 One wagon, one clock

- **The wagon keeps ONE clock** (`wagons.ends_at`, as today), and the Brychka is a mark on it: «fast until» (`wagons.fast_until`).
- **A Brychka hire adds its length to the wagon's clock AND to the mark**, each from where it stands (a running one grows, one that
  ran out starts from now). The fast part therefore always runs FIRST, and the wagon never ends before the Brychka does.
- **A silver hire adds its length to the wagon's clock alone**: bought while the Brychka runs, it starts after it.
- **No paid hour is lost either way.** Silver until day 3, a 7-day Brychka bought on day 1 → fast until day 8, a plain wagon until day
  10. A 1-day silver hire bought during a Brychka that ends on day 7 → a plain wagon on day 7–8.
- **Every reader that asks «is the wagon hired» keeps reading the one clock** — the town's second store, the home's screens, the
  settlement at the end, the cargo — unchanged. Only the road and the screens that name the wagon read the mark.
- **Decided by the owner's second quiz (2026-12-16): one clock**, picked over two clocks running side by side, where a silver hire
  bought during the Brychka would run under it and be lost.

### 3.2 Buying it — in the Chancellery

- **The Chancellery lists «🫏 Бричка · від 🟡 N»** under the charters, N the shortest length's price, printed from the data.
- **Its card**: what it is (§5), the wagon's state if one is hired (§3.4), and one button per length «1 день · 🟡 N».
- **Every length asks first**, the question ending with the zlatnyks' `RequirementLine`; only «✅ Найняти» spends.
- **ONE transaction**: the zlatnyks (`ZlatnykService.spend`), the wagon row (created if there is none), a `zlatnyk_purchases` row
  («brychka 7d → fast until …»).
- **A double tap pays once**: the yes carries what its question saw of the mark (`WagonMath.hireStamp` on `fast_until`) and the price;
  a mismatch redraws the card and spends nothing.
- **Only in town, not on the road** — the stable's own guard. A wagon whose hire ran out starts again beside the player; a running
  one left at home stays there until the player next leaves the estate (the wagon's rule, `spec-wagon.md` §3.2).

### 3.3 The road

- **One reading of a crossing** (`WagonMath.crossing`), in this order: the wagon rides along AND the Brychka runs → 1:00; the wagon
  rides along → its 3:00; the Rysak runs → 1:30; the road 2:00. Stamped on the trip, as today: a Brychka that ends on the way changes
  nothing.
- **The estate's door asks nothing while the Brychka runs**: «🐎 Верхи» could only be slower, so the wagon always rides along (and a
  wagon left at home comes with this departure). When only its plain part is left, the door asks as it does today.
- **It never enters the forest.** A walk and a 🏕 run are on foot, as today.

### 3.4 Where it is shown

- **Every wagon line names the Brychka while it runs** (`WagonDisplay`): «🫏 Бричка: 150/200 · ще 6дн 23год»; the warehouse, the bag,
  the road card, the profile and the stable read it. When only the plain part is left, the line is the wagon's again.
- **The Chancellery's card and the stable say what follows**: «Бричка ваша ще 6дн 23год, далі віз ще 2дн».
- **The wagon's button keeps «🫏 Віз (150/200)»** — it opens the cargo, which is the same.

### 3.5 The stable warns (§2.8)

- **The Rysak's question**, while the Brychka runs: «Бричка ваша ще 6дн 23год — з нею дорога й так 1хв.»
- **The silver wagon's question**, while it runs: «Бричка ваша ще 6дн 23год — цей найм почнеться після неї.»
- Nothing is refused; both buttons stay.

### 3.6 When it ends

- **The fast part ends with nothing after it** → the wagon's own end, as today: the cargo to the warehouse up to its cap, one notice
  («Оренда брички скінчилась.» — the wagon's notice naming the Brychka).
- **The fast part ends with a plain part after it** → no notice of its own (the owner's pick, 2026-12-16, over a notice that needs a
  marker column and the watchman): the next trip is 3:00 and the door asks again, which says it.

### 3.7 What it never does

- It holds 200, never more. It never speeds a trip it does not ride along on. It never enters the forest.
- **A wipe takes it**: `wagons` is a player table; only an UNSPENT zlatnyk balance survives a wipe (the terms, point 5).

## 4. What the build touches

- `stable.json` → `brychka`: `travelSeconds` 60 and `lengths` `[{minutes, zlatnyks}]` for a day and a week (prices §6). The road's
  numbers live together, as the Rysak's and the wagon's do. The digest hashes them; the content schema moves to v36.
- `treasury.json` → an entry `{"id": "brychka", "kind": "brychka"}` with NO price of its own — its lengths carry them, so the list
  and the card cannot disagree. `TreasuryKind.brychka`; `price` becomes optional, required for every other kind.
- The validator: the Brychka faster than the Rysak (`stable.brychka_not_fastest`), lengths present and positive, the longest the
  cheapest a minute (the wagon's rule), a `brychka` entry only with `stable.brychka` and without a price.
- `wagons.fast_until` (`AddWagonFastUntil`, a nullable column, no row rewritten); `WagonMath.crossing` and `end`; `WagonService`
  (`hireBrychka`, the status's fast part); `TravelService.crossingSeconds`; the door (`CapitalController.showCapital` → `askTheRoad`);
  `WagonDisplay`; the stable's two questions; the Chancellery's card (`CapitalController+Brychka.swift`).
- `roi-content spec wagon` prints the Brychka's lengths and crossing; this spec quotes them.
- The guide (`spec-help.md`): the zlatnyks' page and the stable's name the Brychka.
- Tests: the crossing order, the clock arithmetic (§3.1's examples), the validator rules failing on purpose, the seal's stamp.

## 5. The copy — a DRAFT

- The list: «🫏 Бричка · від 🟡 N».
- The card (the owner's pick, 2026-12-16, over a plain description: the Chancellery writes a «подорожня», the old travel pass that
  gave a traveller the royal post's horses — so it fits a desk of charters): «Писар випише вам подорожню: королівська пошта дасть бричку на %{cap} місць, і дорога між
  маєтком і столицею займе %{road} замість %{base}. Вантаж той самий, що на возі.»
- The question: «Найняти бричку на 7 днів за 🟡 N?» / «…ще на 7 днів…», ending with the zlatnyks' `RequirementLine`.
- The banner: «✅ Бричку найнято на 7 днів · 🟡 −N, залишилось M.»
- The state: «Бричка ваша ще %{time}» and, with a plain part after it, «…, далі віз ще %{rest}».
- The stable's two warnings (§3.5) and the end notice (§3.6).

<!-- generated: roi-content spec wagon -->
**The Brychka** — the same wagon, hired for zlatnyks in the Chancellery

| length | minutes | zlatnyks | per day |
|---|---|---|---|
| 1 d | 1440 | 30 | 30.00 |
| 7 d | 10080 | 150 | 21.43 |

A crossing with the Brychka: **60 s** (the Rysak 90 s, the road 120 s, the plain wagon 180 s).
<!-- /generated -->

(The owner's prices, 2026-12-17 — §6.)

## 6. Prices — the owner's

**Decided 2026-12-17 (the owner's quiz): 30 🟡 a day, 150 🟡 a week** (≈ 135 / 675 UAH to a player), the month dropped the same day.
The placeholders before were 10 / 50 / 150 for 1 / 7 / 30 days. For scale: the silver wagon is 670 🪙 a day and 2,160 🪙 a week; the
Skakun, which carries nothing, is 20 / 100 (`spec-skakun.md` §7).

## 7. Not in this spec

- A Brychka that holds more than 200, a team of horses for the silver wagon, a wagon owned for good (§2.1, §2.3).
- Anything else on the 2026-12-16 list (`spec-chancellery.md` §7).

## 8. As built (2026-12-17)

- **The data.** `stable.json` → `brychka` {`travelSeconds` 60, `lengths` 1 / 7 / 30 days at PLACEHOLDER 10 / 50 / 150 🟡 — since the owner's prices of 2026-12-17 a day and a week at 30 / 150};
  `treasury.json` → `{"id": "brychka", "kind": "brychka"}`. Both new fields are optional, so **the schema stays v35** (§4 said v36 —
  only a required field forces a bump, `ContentSchema`). The entry's `price` was NOT made optional — twenty readers of the class
  change and the charters ask it — it is absent from the file and reads 0, and the validator holds both sides:
  `treasury.hire_has_price`, `treasury.hire_without_lengths`, `treasury.price_not_positive` for every other kind.
- **The rules.** `stable.brychka_not_fastest` (≥ 1 s and below the Rysak's); the lengths under the wagon's own rule names
  (`stable.brychka_no_lengths`, `…_length_not_positive`, `…_length_not_longer`, `…_longer_not_pricier`,
  `…_longer_not_cheaper_per_minute`), through one `checkPriced` the wagon and the Rysak now share.
- **The clock.** `wagons.fast_until` (`AddWagonFastUntil`, nullable, no row touched); `WagonMath.brychkaHire` is the one arithmetic
  (§3.1's examples are `BrychkaTests`), `WagonMath.crossing` takes `brychka:` first; `WagonService.hireBrychka` — the zlatnyks, the row
  and the purchase log in ONE transaction, the yes stamped on `fast_until`; `Settlement.brychka` names the end (§3.6).
- **The screens.** `CapitalController+Brychka.swift` (card → length → question → banner, the card drawn again);
  `treasury:brychka_len:<i>`, `treasury:brychka_ok:<i>:<price>:<seen>`. The door asks nothing while it runs
  (`startTripToCapital`). `WagonDisplay.statusLine` names it, `WagonDisplay.brychkaYours` is the «…, далі віз ще …» line; the
  stable's two warnings (`stable.warn.brychka_wagon` / `_horse`). The Chancellery lists it «🫏 Бричка · від 🟡 N» and hides it when
  nothing prices it.
- **The guide.** The zlatnyks' page, the palace's and the stable's name it, printed from `{brychkaRoad}` and `{brychkaFrom}`; the
  stable's page says the door asks nothing with it.
- **Measured** (uk, UTF-16): the card 327 of 1,024 (running, with the plain part after it), the question 91, the banner 51, the modal 40.
- **The digest**: `records` → `225c08254917f8b0` (with the uncommitted rename charters), `tuning` unmoved; 803 tests, `validate --strict`
  clean. Not deployed: the three prices are the owner's.

