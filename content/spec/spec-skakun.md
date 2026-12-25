# The Skakun — the zlatnyk horse, as fast as the Brychka and cheaper (2026-12-17)

**Status: DECIDED by quiz 2026-12-17, signed off the same day (the owner: «Підписую, починай») and BUILT, committed as `aa63b39`, LIVE since 2026-12-17 23:44; rehearsed on a scratch Postgres with the Compass (`spec-compass.md` §9).** §2 holds
the owner's decisions; §3 is how it plays, proposed after the Brychka's own picks (`spec-brychka.md` §3) and approved by the sign-off;
§6 the copy, a draft the sign-off took; §7 the prices, the owner's and later; §9 what the build decided. The code says `skakun`; the player reads «Скакун». It is the stable's horse of `spec-horse.md` —
the same row, the same rules of the road and the door — only faster, and hired for zlatnyks.

## 1. What was asked

The owner, 2026-12-17, after the review of the donation menu (the 2026-12-16 list's item 8, «🐴 власний Рисак»): «Давай почнемо з
коня, який також бігає за хвилину, але коштує дешевше ніж бричка.»

## 2. Decided (the owner, 2026-12-17, one quiz)

1. **A horse for zlatnyks that crosses in 1:00**, as the Brychka does, and **costs less than the Brychka** (the ask itself).
2. **The name «Скакун»**, picked from Аргамак / Скакун / Бахмат / Гінець.
3. **The icon 🏇**, picked over the Rysak's 🐴 (the Brychka kept the wagon's 🫏; the Skakun does not keep the Rysak's).
4. **Lengths 1 / 7 / 30 days**, the Brychka's — picked over the Rysak's 1 h / 3 h / 1 d / 7 d and over a horse owned for good. **The
   month dropped 2026-12-17** with the Brychka's (the owner: «Тільки день та тиждень»): a day and a week.
5. **Sold in the Chancellery**, beside the Brychka — picked over the stable and over both.

## 3. How it plays (proposed — the sign-off approves this)

### 3.1 Why it is cheaper: it carries nothing

- **The Skakun never speeds the wagon up**, as the Rysak never does (`spec-horse.md` §2.1). The fast wagon is the Brychka: it gives
  the 1:00 AND the wagon's 200 places; the Skakun gives the 1:00 alone.
- **One reading of a crossing** (`WagonMath.crossing`), in this order:
  1. the wagon rides along AND the Brychka runs → the Brychka's 1:00;
  2. the wagon rides along → the wagon's 3:00;
  3. the Skakun runs → 1:00;
  4. the Rysak runs → 1:30;
  5. the road's 2:00.
- Stamped on the trip, as today (`travel_state.crossing_seconds`): a Skakun that ends on the way changes nothing.

### 3.2 One horse, one clock (the Brychka's §3.1, on the horse's row)

- **The horse keeps ONE clock** (`horses.ends_at`, as today), and the Skakun is a mark on it: «fast until» (`horses.fast_until`).
- **A Skakun hire adds its length to the clock AND to the mark**, each from where it stands, so the fast part always runs FIRST and
  the hire never ends before the Skakun does. **A silver Rysak hire adds to the clock alone**: bought during the Skakun, it starts
  after it. No paid hour is lost: a Rysak until 15:00 and a 1-day Skakun bought at 13:00 → the Skakun until 13:00 tomorrow, the Rysak
  for two hours after it.
- **Every reader that asks «is a horse hired» keeps reading the one clock**; only the crossing and the screens that name the horse
  read the mark. The arithmetic is the Brychka's (`WagonMath.brychkaHire` — two `end` calls), shared, never copied.

### 3.3 The estate's door

- **The Skakun alone asks nothing**: «Столиця» sets out at 1:00.
- **With a running plain wagon the door asks what it asks today**, the horseback time printed from the ride the player will get:
  «🐎 Верхи · 1хв» / «🫏 З возом · 3хв». Riding out leaves the wagon at home (`spec-wagon.md` §2.11).
- **With the Brychka running the door asks nothing** (the Brychka's rule): the wagon rides along at 1:00 and the Skakun adds nothing.

### 3.4 Buying it — in the Chancellery (the Brychka's §3.2)

- **The Chancellery lists «🏇 Скакун · від 🟡 N»** under the Brychka, N the shortest length's price, printed from the data.
- **Its card**: what it is (§6), the horse's state if one is hired (§3.6), one button per length «1 день · 🟡 N».
- **Every length asks first**, the question ending with the zlatnyks' `RequirementLine`; only «✅ Найняти» spends.
- **ONE transaction**: the zlatnyks (`ZlatnykService.spend`), the horse row (created if there is none), a `zlatnyk_purchases` row
  («skakun 7d → fast until …»).
- **A double tap pays once**: the yes carries what its question saw of the mark (`WagonMath.hireStamp` on `fast_until`) and the price;
  a mismatch redraws the card and spends nothing.
- **Only in town, not on the road** — the stable's own guard.

### 3.5 The warnings (the Brychka's §3.5 in kind; nothing is refused)

- **The Rysak's question at the stable**, while the Skakun runs: «Скакун ваш ще 6дн 23год — цей найм почнеться після нього.»
- **The Skakun's question**, while the Brychka runs: «Бричка ваша ще 6дн 23год — з нею дорога й так 1хв.» (the stable's existing line
  for the Rysak, `stable.warn.brychka_horse`).
- **The Brychka's question**, while the Skakun runs — proposed, not asked: «Скакун ваш ще 6дн 23год — поки є бричка, він вам не
  потрібен.» (the Skakun's time runs on, unused, under the Brychka).

### 3.6 Where it is shown

- **Every horse line names the Skakun while it runs**, counting the Skakun's own time: the profile «🏇 Скакун: ще 6дн 23год», the
  road card «🏇 Скакун ще 6дн 23год.» (while no wagon rides along), the stable «🏇 Скакун ваш ще 6дн 23год».
- **The Chancellery's card and the stable say what follows**: «…, далі рисак ще 2год» (the Brychka's split: the profile and the road
  card count the fast part alone).
- When only the plain part is left, the line is the Rysak's again.

### 3.7 When it ends

- **The fast part ends with nothing after it** → the horse's own end, as today: one notice from the watchman, naming the Skakun
  («🏇 Оренда скакуна скінчилась.»), its marker `announced_end`.
- **The fast part ends with a Rysak part after it** → no notice of its own (the Brychka's pick, 2026-12-16): the next trip is 1:30.

### 3.8 What it never does

It never carries anything, never speeds the wagon, never enters the forest (a walk and a 🏕 run are on foot). **A wipe takes it**:
`horses` is a player table; only an unspent zlatnyk balance survives a wipe.

## 4. The rules the validator holds

- **Faster than the Rysak, and never faster than the Brychka** (`stable.skakun_not_faster_than_rysak`,
  `stable.skakun_faster_than_brychka`): riding alone must never beat the fast wagon that also carries the cargo. Equal is allowed — the
  owner's «також бігає за хвилину».
- **Cheaper than the Brychka at every length both sell** (`stable.skakun_not_cheaper_than_brychka`) — the owner's «дешевше ніж
  бричка», a rule so that no price edit can quietly break it.
- The lengths under the shared `checkPriced` (present, positive, each longer one pricier in total and cheaper a minute).
- `treasury.json` → `{"id": "skakun", "kind": "skakun"}` with no price of its own — its lengths carry them, as the Brychka's do
  (`treasury.hire_has_price`, `treasury.hire_without_lengths`).

## 5. What the build touches

- `stable.json` → `skakun`: `travelSeconds` 60 and `lengths` `[{minutes, zlatnyks}]` (optional, so the schema stays v35); the digest
  hashes them; `roi-content spec horse` prints the Skakun's table beside the Rysak's.
- `treasury.json` → the entry (§4); `TreasuryKind.skakun`.
- `horses.fast_until` (`AddHorseFastUntil`, a nullable column, no row rewritten); `WagonMath.crossing` gains the Skakun (§3.1);
  `TravelService.crossingSeconds`; the door's horseback time.
- The Chancellery's card (`CapitalController+Skakun.swift`, the Brychka's file as the pattern), the stable's Rysak question, the
  Brychka's question (§3.5), the profile, the road card, the watchman's end notice.
- **The guide** (`spec-help.md`): the zlatnyks', the palace's and the stable's pages name the Skakun. The stable's page says today
  «Швидша за все — бричка» — no longer the whole truth, it is rewritten.
- `spec-chancellery.md` §7 (item 8 of the 2026-12-16 list became the Skakun), `spec-horse.md` §7.
- Tests: the crossing's order, the clock (§3.2's example), each validator rule failing on purpose, the seal's stamp.

<!-- generated: roi-content spec horse -->
**The Skakun** — the same horse, hired for zlatnyks in the Chancellery

| length | minutes | zlatnyks | per day | the Brychka |
|---|---|---|---|---|
| 1 d | 1440 | 20 | 20.00 | 30 |
| 7 d | 10080 | 100 | 14.29 | 150 |

A crossing on the Skakun: **60 s** (the Brychka 60 s, the Rysak 90 s); with the wagon it stays 180 s.
<!-- /generated -->

(The owner's prices, 2026-12-17 — §7.)

## 6. The copy — a DRAFT

- The list: «🏇 Скакун · від 🟡 N».
- The card (the Brychka's «подорожня» in kind): «Писар випише вам подорожню: на королівських заставах вам даватимуть свіжого скакуна, і
  дорога між маєтком і столицею займе %{road} замість %{base}. Віз за ним не встигає: з возом дорога — %{wagon}.»
- The question: «Найняти скакуна на 7 днів за 🟡 N?» / «…ще на 7 днів…», ending with the zlatnyks' `RequirementLine`.
- The banner: «✅ Скакуна найнято на 7 днів · 🟡 −N, залишилось M.»
- The state: «Скакун ваш ще %{time}» and, with a Rysak part after it, «…, далі рисак ще %{rest}».
- The warnings (§3.5) and the end notice (§3.7).
- Refused away from town: «Скакуна наймають у Канцелярії, у столиці.»

Every time and price is printed from the data, never typed.

## 7. Prices — the owner's

**Decided 2026-12-17 (the owner's quiz): 20 🟡 a day, 100 🟡 a week** (≈ 90 / 450 UAH to a player), below the Brychka's 30 / 150 at
both lengths, as the validator demands; the month dropped the same day. The placeholders before were 5 / 30 / 90 for 1 / 7 / 30 days.

## 8. Not in this spec

- A horse owned for good (§2.4), a Skakun that speeds the wagon (§3.1 — that is the Brychka).
- The rest of the 2026-12-16 list (`spec-chancellery.md` §7).

## 9. As built (2026-12-17)

- **The data.** `stable.json` → `skakun` {`travelSeconds` 60, `lengths` 1 / 7 / 30 days at PLACEHOLDER 5 / 30 / 90 🟡}, below the
  Brychka's placeholders 10 / 50 / 150 — since the owner's prices of 2026-12-17 a day and a week at 20 / 100; `treasury.json` → `{"id": "skakun", "kind": "skakun"}`, no price. The field is optional, so
  **the schema stays v35**. The Brychka's `BrychkaDTO` / `BrychkaLengthDTO` became the shared `ZlatnykHireDTO` /
  `ZlatnykHireLengthDTO` — both hires read one shape.
- **The rules** (§4): `stable.skakun_not_faster_than_rysak`, `stable.skakun_faster_than_brychka`,
  `stable.skakun_not_cheaper_than_brychka` (a length the Brychka does not sell is not compared), the lengths under `checkPriced`
  (`stable.skakun_no_lengths` …), and `treasury.hire_without_lengths` now asks each hire for its own block.
- **The clock.** `horses.fast_until` (`AddHorseFastUntil`, nullable, no row touched). `WagonMath.brychkaHire` became
  `WagonMath.fastHire(clockEnd:fastUntil:now:adding:)` — one arithmetic for both hires; `WagonMath.crossing` takes `skakun:` after
  the wagon and before the Rysak; `HorseService.rides` hands the crossing the Rysak's and the Skakun's times;
  `HorseService.hireSkakun` — the zlatnyks, the row and the purchase log in ONE transaction, the yes stamped on `fast_until`;
  `EndedHire.skakun` names the end (§3.7).
- **The screens.** `CapitalController+Skakun.swift` (card → length → question → banner, the card drawn again);
  `treasury:skakun_len:<i>`, `treasury:skakun_ok:<i>:<price>:<seen>`. The door's «🐎 Верхи» prints the Skakun's 1хв
  (`roadQuestion` takes the hire). `HorseDisplay` names it (`skakunIcon`, `statusLine`, `skakunYours`); the road card's
  `travel.skakun_left`; the warnings `stable.warn.skakun_horse`, `brychka.warn.skakun`, and the stable's `stable.warn.brychka_horse` on
  the Skakun's question. The English name is «Courser» (the Rysak's is «Trotter»).
- **The guide.** The zlatnyks' page («Або скакуна, від 🟡 {skakunFrom}: з ним дорога теж займає {skakunRoad}, але віз за ним не
  встигає.»), the palace's («…і наймають бричку чи скакуна.») and the stable's — «Швидша за все — бричка» became «Найшвидші — бричка
  й скакун…».
- **Measured** (uk, UTF-16): the card 279 of 1,024 (a running Skakun with a Rysak after it), the question 129 (with the Brychka's
  warning), the banner 56, the modal 41; the longest callback 35 of 64 bytes.
- **The digest**: `records` `225c08254917f8b0` → `4c88a1938a958dbc`, the content hash `c97bd181` → `410447a4`; tuning, spawns, quests and
  king unmoved. 812 tests (`SkakunTests` +8), `validate --strict` clean. Not deployed: the prices are the owner's.
