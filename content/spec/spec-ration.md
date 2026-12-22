# The King's ration — half the Vigor for a young estate (2026-12-22)

**Status: DECIDED and BUILT 2026-12-22, NOT live.** The owner took the proposal whole («Беремо «Королівський пайок» на 1–2 рівні
маєтку з такими текстами»). The three lines of §3 are approved; the rest of §3's copy is a draft for his look.

## 1. What was asked

The owner, 2026-12-22: make the start easier — half the Vigor on the first two estate levels — and tie it to the lore, because
players often write that the game is hard.

**What production showed that evening** (read-only, on his word; accounts older than two days, 106 of them):
- **47 had not fought or moved a decree for 48 hours; 33 of them left at level 1**, one of those at 0 Vigor, 12 without a single
  fight. The ration does not reach them: they leave in the first minutes, with the pool full.
- **At levels 2–6 Vigor is the daily pain**: 36–47% of fights are fought at 0 Vigor; of the 71 players with 20 fights or more 68 have
  starved, half of them by their 13th fight.
- **From level 4 nearly everyone stays**: 5 of 59 have gone.

## 2. The rule

- **While the estate is on tier 1 or 2, every Vigor cost is 50% cheaper** (`tuning/vigor.json` → `ration`: `maxEstateTier` 2,
  `percentOff` 50). Tier 3 ends it for good.
- **The estate's tier and not the player's level**, the owner's idea, and the numbers carry it: tier 3 is where the plots take over
  (120 → 300 Vigor a day in `simulate`'s table), so the price doubles as the income more than does.
- **What it comes to**, rounded once and never below 1 (`MealMath.discountedCost`): a step 2 → 1, an attack 2 → 1, an autobattle round
  2 → 1, a flee 3 → 2 (the mage's 5 → 3), a Defend stays 1. About −40% on a real walk: km 5 and back 45 → 27.
- **Halves do not stack.** Міцна настоянка чебрецю and the cards that spare Vigor (the Chariot, the Hanged Man) move no step and no blow
  on top of it, only a flee. Their cards say so (§3). The Devil still bites: a step is 2.
- **Known and accepted: staying on tier 2 keeps the ration.** It also keeps the player out of the workshop (weapons, iron), of a third
  plot and of the King's chain past its tier-3 decree.
- **Known and accepted: at a step of 1, pacing over cleared km about pays for itself** (0.84 Vigor of finds a step raw, ~1.2 cooked;
  measured 2026-11-03). That is why the ration must end with a tier: **never give a step of 1 to everyone** without cutting the
  third pass's finds first.

## 3. The copy

Approved (each line on one screen, `RationKeys`; 🍞 is prepended in Swift):
- **the end of the registration**, under the hazel: «🍞 Доки ваша земля не вродить досхочу, Корона ділиться хлібом із власної комори. З
  королівським пайком сили тануть повільніше.»
- **the upgrade card of the tier that ends it**, under the next tier's name: «🍞 Це останній королівський пайок: далі маєток годуватиме
  вас сам.»
- **after that upgrade**, a message of its own: «Королівський обоз розвернувся біля ваших воріт. «Тут уже й самі когось нагодують», —
  усміхнувся візник і рушив до наступного маєтку.»

A draft for the owner:
- **what does not stack** — Міцна настоянка чебрецю's card at the fortune teller's and in the bag, and the reveal of a card that spares
  Vigor: «🍞 На королівському пайку сили вже й так тануть повільно, тож ця ощадність майже нічого не додасть.»
- **the guide**, «🍖 Снага», under the prices (`help.row.ration`; the numbers from the tuning): «🍞 Королівський пайок. Доки маєток не
  виросте до 3-го рівня, Корона ділиться хлібом, і все коштує менше: крок — 1, атака — 1, втеча — 2, для Мага — 3. Настоянки й карти, що
  бережуть снагу, з пайком майже нічого не додають.»

The numbers stand in the guide alone. A player already on tier 1–2 gets no message at the deploy.

## 4. As built

- **One place charges**: `VigorService.cost(base:multiplier:for:)` takes the ration off, then the tincture, and rounds once;
  `VigorService.ration(for:)` is the one test of who is on it. The passive governor's «eat before this step» asks the same price now (it
  asked the raw one and opened the bag a step early under a card or a bottle too).
- **The simulator pays it too**: the opening ledger (tier 1) and the pace's first tiers; the bands stay at the full price.
- **Rules**: `tuning.vigor.ration_tier` (it must end below the top tier), `tuning.vigor.ration_moves_nothing`; `RationKeys.required`.
  The key is optional, so the schema stays v35.
- **Measured**: levels 1–3 end with Vigor to spare at every depth (km 1 −286 → +47, km 5 −87 → +60; `spec-economy.md` §2).
  `simulate --strict`: 0 broken bands, 14 warnings (15 before: `opening.shallow_is_bankrupt` is silent); the pace to 40 164–182 days
  (169–188). 892 tests, `validate --strict` clean; of the digest only `tuning` moved.
