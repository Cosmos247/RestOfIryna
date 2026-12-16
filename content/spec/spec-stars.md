# Zlatnyks for Telegram Stars (2026-12-04)

**LIVE since the move of 2026-12-15 19:58** (`@artania_gamebot` on a Hetzner server, a fresh database); the shop is «⚙️ → 💛 Донат» since 2026-12-15 (§4.2). No test payment was ever made, so none needed
a refund before it.

**Status: DECIDED by quiz 2026-12-04, signed off by the owner («Так на специфікацію») and BUILT the same night
(audited and committed 2026-12-04 as `80b257e`; §6 holds what the build decided).** The code says `stars`; the player reads
«💛 Допомога грі» and ⭐. It joins content schema v35 under the same number (no binary reading v35 is deployed yet),
on top of the Christmas event (`28603e4`); **since 2026-12-06 it ships WITH the wipe and the move to `@artania_gamebot` on
14.12 at 20:00**, not in a deploy of its own before it (§2.4, superseded); terms version 2 the same day (§5.2). Two migrations (`CreateStarPayments`, `AddStarsTermsVersion`). Rehearsed on a scratch Postgres 15 with a
fake Telegram: 53 of 53 scenarios after the audit's fixes (`.memory/sessions.md`, the 12-04 later entry). Not live until the Pi is rebuilt and
restarted, and never yet paid for on Telegram.

## 1. What was asked

The owner, 2026-12-04: «В мене перед тим як станеться івент буде вайп. Я хочу до нього підготуватися. Перш за все
додати донатну систему. Мені потрібна можливість обмінювати зірки телеграму на златники. Як це взагалі можна
зробити?» Then, on the first quiz: «Продаж златників повинен бути на екрані "допомога грі"».

Today zlatnyks enter the game only by hand: the owner credits `users.zlatnyks` in DBeaver and the watchman announces
it (`project-premium-currency-zlatnyk`). They buy one thing, the class change in the palace's Chancellery, 100 🟡.

## 2. Decided (the owner, 2026-12-04, two quizzes)

1. **The rate is 5 ⭐ for 1 🟡**, so the class change costs 500 ⭐. Shown and not taken: 1, 2 and 10 ⭐.
2. **Four packs without discount: 20 / 50 / 100 / 200 🟡** (100 / 250 / 500 / 1,000 ⭐). Shown and not taken: one
   pack, packs with a discount, any amount typed; and the pack sets 50–500 and 100–1,000.
3. **The packs live on «⚙️ Налаштування → 💛 Допомога грі»**, not in the Chancellery. The Chancellery's line «Як
   отримати златники — ⚙️ Налаштування → 💛 Допомога грі» already points there and stays.
4. **SUPERSEDED 2026-12-06: the stars ship WITH the wipe, on the new bot** (`@artania_gamebot`, the move on 14.12 at 20:00 — one
   deploy for everything; the old bot never sells). **Every star payment made on the test bot during the walks must be
   refunded before the move**: the same bot's history reaches production after the token swap, and `StarShopService.reconcile`
   credits every unrefunded payment it does not find in `star_payments` (the review of 2026-12-06). As first decided:
   **Stars ship before the wipe; the wipe comes with the event.** Stars are built on `main` above the Christmas event,
   so their deploy carries the event's code, closed by its dates until 18.12 12:00. Before that deploy: the event's
   three migrations rehearsed and normal play walked on the test bot. Not taken: a branch from `af37fd4` with stars
   alone; one deploy for everything.
5. **A wipe carries the UNSPENT balance**, bought and hand-credited alike, back after the player registers again.
   What zlatnyks already bought (a class change) goes with the character. Not taken: everything ever credited,
   nothing at all.
6. **The donation contact stays** under the packs: the owner's text of 2026-10-04 («Якщо маєте бажання фінансово
   допомогти у розвитку гри, ви можете звернутись до @…»). It earns nothing in the game, so Telegram's Stars-only rule
   does not touch it. Not taken: removing it.
7. **A refund is refused when the purchase's zlatnyks are already spent.** The developer's command returns the stars
   only while the balance still holds all of that purchase's zlatnyks, and takes them back; otherwise it does nothing
   and says why. Not taken: a negative balance; taking what is left.
8. **The terms are accepted once, before the first purchase**: the first tap on a pack shows them with «✅
   Погоджуюсь»; after that a pack opens the invoice at once. Not taken: a line in every invoice; asking every time.
9. **/paysupport points to the same contact as «💛 Допомога грі»**, under the player's own last payments. Not taken:
   the developer's account; a message relayed by the bot.
10. **Every purchase is reported to the developer** by a silent message carrying the payment's number (for `/refund`).
    Not taken: the ledger alone.

## 3. How Telegram takes the payment (facts, with sources in §8)

- A bot sells digital goods only for Telegram Stars, currency `XTR` (Apple's and Google's rule, enforced by Telegram).
- `sendInvoice` with `currency: "XTR"`, an empty `provider_token` and exactly ONE price item. Tips and every `need_*`
  field are ignored for Stars.
- `start_parameter` non-empty: a forwarded copy then carries a link to the bot, not a Pay button, and an invoice sent to
  the bot's own chat can be paid only once.
- Telegram asks the bot `pre_checkout_query`; **the answer must come within 10 seconds**, or the payment is cancelled.
  A refusal carries a human-readable reason that Telegram shows to the player.
- Only a `successful_payment` message means the stars were taken; its `telegram_payment_charge_id` must be kept —
  `refundStarPayment(user_id, telegram_payment_charge_id)` needs it.
- The bot must answer `/terms` (the player confirms the terms BEFORE paying) and `/paysupport`, must handle disputes,
  and must tell players that Telegram's support does not help with purchases made in the bot. A chargeback the buyer
  wins at Apple or Google is taken from the bot's star balance.
- Stars earned can be withdrawn through Fragment 21 days after each payment, from 1,000 ⭐, or spent on Telegram Ads.
  The rate is Telegram's and changes; third-party guides put 1,000 ⭐ at about 13 $.

## 4. The design

### 4.1 Data

`content/data/treasury.json` gains a `stars` block, in the house style:

```json
"stars" : {
  "packs" : [20, 50, 100, 200],
  "starsPerZlatnyk" : 5,
  "termsVersion" : 1
}
```

- A pack is a count of zlatnyks; its price in stars is `zlatnyks × starsPerZlatnyk` — ONE rate, so «without discount»
  cannot drift (§2.2). `/reload` changes packs and the rate without a restart.
- Validator: packs positive, strictly ascending, at least one; the rate positive; the terms' version from 1; a
  missing block warns. Telegram documents no ceiling for one XTR invoice, so none is guessed (§6).
- `termsVersion` raised → every player is asked to accept again before the next purchase.
- Content schema v35 (§6); `roi-content spec stars` prints the pack table below; the digest names the block
  (`feedback-digest-names-constants`) and moved `records` alone.

<!-- generated: roi-content spec stars -->
| pack | 🟡 | ⭐ |
|---|---|---|
| 1 | 20 | 100 |
| 2 | 50 | 250 |
| 3 | 100 | 500 |
| 4 | 200 | 1000 |

One zlatnyk: **5 ⭐**, in every pack. Terms version 2.

`class_change` (100 🟡) costs **500 ⭐**.
<!-- /generated -->

### 4.2 The screen «💛 Допомога грі» («💛 Донат» since 2026-12-15)

**Amended 2026-12-15 (the owner):** the button reads «💛 Донат» («💛 Donate») and the screen holds only what is below — the
invite-a-friend block it gained on 12-05 moved to «👥 Запросити друзів» (`spec-referrals.md` §4.6). The Chancellery's line
now names both buttons by their keys (`treasury.how_to_get`: «… — %{settings} → %{support}.»), and the refusals' «%{place}»
was already the button's own label.

The reply button keeps its name and place in ⚙️ Налаштування. The message it sends becomes the shop: the balance read
fresh (`ZlatnykService.balance`), one inline button per pack, and the donation contact as the text's last paragraph.
Copy in §5.1. A Telegram message's text always stands ABOVE its inline buttons, so «під пакетами» (§2.6) is the last
paragraph of the text — a second message after the buttons was the alternative, and is the owner's to ask for.

### 4.3 The terms (§2.8)

- `/terms` shows them at any time, from any screen (a global command, like `/help`).
- A pack tap from a player who has not accepted the current `termsVersion` edits the shop into the terms screen with
  «✅ Погоджуюсь» / «🔙 Назад». «✅» stores the version on the player (`users.stars_terms_version`, a `User` field:
  only the player's own tap writes it) and sends the invoice for the pack the player tapped (the button carries it).
- A wipe resets the acceptance with the row, so after a wipe the first purchase asks again.

### 4.4 The invoice

- Title «100 златників», the description in §5.3, payload `zl:<zlatnyks>:<stars>` — the invoice names what the screen
  showed (the rule of 2026-11-09: a yes that spends names its question).
- `start_parameter` set (§3), so a forwarded copy cannot be paid by someone else.
- Two taps send two invoices; nothing is paid until the player pays one.

### 4.5 The pre-checkout answer

A dispatcher handler of its own, ahead of routing and of the per-user chain — today's catch-all
(`TGDispatcher.swift:48`) returns on an update with no message and no callback, so every payment would time out.
One read, then the answer; refused when:
- the payload does not parse, or its pack and price are not on sale NOW (a `/reload` changed them while the invoice sat
  in chat) — «Цей пакет більше не продається…»;
- the payer has no row or is still in registration (a wipe can land between the invoice and the payment);
- the payer has not accepted the current terms.

### 4.6 The payment

`successful_payment` arrives as a MESSAGE and is intercepted ahead of routing (as `NewsBroadcast` is), or the screen the
player stands on would read it as a stray message. ONE transaction:
1. `INSERT INTO star_payments … ON CONFLICT (charge_id) DO NOTHING RETURNING` — a redelivered update (a restart between
   the payment and the offset) credits nothing twice;
2. only when the row was inserted: `users.zlatnyks` and `users.zlatnyks_announced` both += the pack — the receipt is the
   announcement, so the watchman stays silent;
3. no `users` row (a wipe in between): the zlatnyks go to the carry-over (§4.8) instead.

Then the receipt to the player (§5.4) and the silent report to the developer (§2.10, §5.7). The amount credited is the
payload's; a `total_amount` that disagrees with it is logged loudly.

### 4.7 The ledger

`star_payments`: id, `telegram_id` (NOT the user's UUID, which a wipe deletes), `charge_id` UNIQUE, stars, zlatnyks,
`created_at`, `refunded_at`. It is never wiped: it goes into the next wipe's `preserved` list beside `allowed_users`. `/paysupport` and `/refund` read it.

### 4.8 The wipe carries the balance (§2.5)

**Built 2026-12-06 as `WipeForTheMove`** (one transaction: the carry-over ADDED to a row already there, the truncate, the
schema asked; rehearsed on a scratch Postgres, a refused wipe rolls the carry-over back), on a commit of its own deployed only on
14.12 at 20:00 with the move to `@artania_gamebot`.

- `zlatnyk_carryover` (`telegram_id` PRIMARY KEY, zlatnyks), never wiped.
- The wipe migration (designed separately, with the event) copies `telegram_id, zlatnyks` of every row above 0 into it
  BEFORE the truncate, in the same transaction.
- Registration's finish — beside `PlotService.plantGranted`, once the estate is named — moves the carry-over into the
  new row in one statement and deletes it; `zlatnyks_announced` is left behind, so the watchman announces «🟡 Вам
  нараховано N златників» by itself.
- The table and the registration step ship with stars (empty until the wipe); only the copy step waits for the wipe.

### 4.9 /refund (developer-only, §2.7)

`/refund <номер платежу>`. ONE transaction: the ledger row locked; refused if already refunded; the pack's zlatnyks
taken by `ZlatnykService.spend` (both columns) — refused with the balance named if it does not cover them;
`refundStarPayment`; on success `refunded_at` set and committed, on failure rolled back whole. The player gets §5.6.
A `refunded_payment` service message the bot did not cause (a chargeback) is logged and reported to the developer;
nothing is taken automatically.

### 4.10 /paysupport (§2.9)

The player's last five payments (date, ⭐, 🟡, number) and the contact. The contact is ONE locale key used by both
«💛 Допомога грі» and `/paysupport`, so the two cannot name different people.

### 4.11 Buttons and routing

- Callback prefix `stars:` (`stars:pack:<zlatnyks>:<stars>`, `stars:terms:<version>:<zlatnyks>:<stars>`, `stars:back`), under
  64 bytes.
- Handled by `MainController`, the catch-all every controller forwards to. `SettingsController.onCallbackQuery`
  today DELETES every callback it does not know and forwards nothing (a house defect, `project-dead-inline-buttons`):
  it must forward `stars:` before its delete, or the shop's buttons would vanish under the player's finger.
- `/terms` and `/paysupport` join the hamburger menu (`setMyCommands`) — proposed, not asked.

### 4.12 Testing

On the test bot, after asking: a working copy of `treasury.json` with a pack of 1 🟡 · 5 ⭐, never committed; buy it,
see the receipt, the ledger row and the report; `/refund` it — the stars come back; refuse a refund after spending;
`/reload` a changed price while an old invoice sits in chat and pay it (refused). The migrations rehearsed on a
scratch Postgres (`reference-deploy-rehearsal`) together with the event's three.

## 5. Copy (uk, «ви»; English written with the build)

### 5.1 «💛 Допомога грі»

```
💛 Допомога грі

🟡 Ваші златники: 0

Златник — монета з королівської скарбниці. Його приймає Канцелярія в палаці.

Якщо маєте бажання фінансово допомогти у розвитку гри, ви можете звернутись до @….

[ 🟡 20 · ⭐ 100 ]
[ 🟡 50 · ⭐ 250 ]
[ 🟡 100 · ⭐ 500 ]
[ 🟡 200 · ⭐ 1000 ]
```

### 5.2 The terms (`/terms` and before the first purchase)

```
📜 Умови покупки златників

1. Златники — ігрова валюта. Вони діють лише в цій грі, не мають грошової вартості, їх не можна обміняти назад
   на зірки чи гроші або передати іншому гравцю.
2. Оплата — лише Telegram Stars ⭐, у самому боті. Златники зараховуються одразу після оплати.
3. Повернення можливе, поки златники цієї покупки не витрачені, окрім випадку з п. 5. Звертайтеся через /paysupport.
4. Гра розвивається: ціни, товари й правила можуть змінюватися. Якщо прогрес гри буде скинуто, невитрачені
   златники повернуться вам після нової реєстрації; придбане за них — ні.
5. Якщо гру буде закрито, ми попередимо щонайменше за 30 днів. Невитрачені златники не повертаються і не компенсуються.
6. Купувати златники можна лише з 18 років.
7. Підтримка Telegram не розглядає питання щодо покупок у цьому боті. З питань оплати — /paysupport.

Натискаючи «✅ Погоджуюсь», ви підтверджуєте, що прочитали й приймаєте ці умови.

[ ✅ Погоджуюсь ]
[ 🔙 Назад ]
```

Not discussed and left out on purpose: what happens to zlatnyks if the game closes, and an age clause — the owner's
to add. **Decided 2026-12-06 (the owner's quiz) and built the same day as points 5 and 6 above, `termsVersion` 1 → 2:** a closure point — «Якщо гру буде закрито, ми попередимо
щонайменше за 30 днів. Невитрачені златники не повертаються і не компенсуються.» — and an age point — «Купувати златники можна
лише з 18 років.» The stars ship on the new bot (`@artania_gamebot`) with the wipe, not in a deploy of their own before it.

### 5.3 The invoice

Title «100 златників»; description «Златники для Канцелярії в палаці. Зараховуються одразу після оплати.»

### 5.4 The receipt

«✅ Зараховано 🟡 100 златників. Тепер у вас 120.»

### 5.5 Pre-checkout refusals

- «Цей пакет більше не продається. Відкрийте «💛 Допомога грі» ще раз.»
- «Спершу завершіть реєстрацію.»
- «Спершу прийміть умови покупки в «💛 Допомога грі».»

### 5.6 A refund

«↩️ Покупку скасовано: ⭐ 500 повернуто, 🟡 100 знято.»

### 5.7 To the developer

- «⭐ <нік> (<telegram id>) купив 🟡 100 за ⭐ 500 · `<номер>`»
- `/refund`: «Повернуто: ⭐ 500, знято 🟡 100.» / «Не повернуто: на балансі 🟡 40, а покупка дала 🟡 100.» /
  «Не повернуто: цю покупку вже повернено.» / «Не знайдено такого платежу.»

### 5.8 /paysupport

```
💬 Питання щодо оплати

Ваші останні покупки:
• 04.12 21:15 — 🟡 100 за ⭐ 500 · №<номер>

Напишіть @… і вкажіть номер платежу. Підтримка Telegram з покупками в боті не допомагає.
```

With no purchases the list reads «Покупок ще не було.»

## 6. What the build decided by itself

- `stars` as the code's name; the table names in §4.7–4.8.
- The ledger keyed by `telegram_id`, the receipt moving the announced marker.
- Five payments on `/paysupport`.

Built 2026-12-04, after the sign-off:

1. **Schema v35, not v36.** The stars block joined v35 under the same number, as the Rysak joined v33 and the iron
   package v34: no binary that reads v35 has been deployed.
2. **No price ceiling in the validator.** The Bot API documents none for a one-off XTR invoice; the largest pack asks
   1,000 ⭐.
3. **The balance line is the Chancellery's own**, «🟡 Ваші златники: N» rendered by `treasury.balance` — one phrasing of
   one number — not the draft's «Ваші златники: 🟡 0».
4. **«✅ Погоджуюсь» carries the terms' version it showed** (`stars:terms:<version>:<z>:<s>`); a raised version
   redraws the shop instead of accepting terms nobody read.
5. **The contact is one key**, `support.contact`, read by «💛 Допомога грі» (`settings.support.text` now takes
   `%{contact}`) and by `/paysupport`.
6. **Old shop buttons tapped while registering again after a wipe** are answered by the shop (its pre-checkout asks to
   finish registration first), never a spinning button.
7. **A refund reaches the carry-over too**: a purchase made before a wipe whose zlatnyks wait in `zlatnyk_carryover`
   is refunded from there.
8. **The dev report says «Покупка: …»**, never «купив / купила»: the buyer's gender is not the line's business.
9. **A `refunded_payment` that `/refund` did not make** is checked after 10 s (the refund's own transaction may still
   be committing) and only then reported; the report says to run `/refund` again if the refund was the owner's.

Fixed by the audit before the commit (an independent review, 2026-12-04):

10. **The reconciliation.** The SDK moves the poll's offset the moment `getUpdates` returns and runs the handler
    afterwards, so a restart or a crash in between confirms a payment to Telegram that was never credited, and a credit
    whose write failed leaves the same gap. `StarShopService.reconcile` reads the bot's star transactions
    (`getStarTransactions`; a transaction's id is the payment's `telegram_payment_charge_id`, a refund carries the id of
    what it refunded) and credits every invoice payment the ledger lacks — a minute after each boot, and by the
    developer's `/reconcile`. A failed credit's report sends the developer there, never to a hand credit, which would
    leave the payment outside the ledger: no `/refund`, no `/paysupport`, and a second credit if it were ever redelivered.
11. **An unclear refund settles on the second try.** A refund whose answer is lost (a timeout, a commit that failed after
    Telegram's yes) rolls back whole, and the developer is told nothing changed; a second `/refund` that Telegram
    answers `CHARGE_ALREADY_REFUNDED` takes the zlatnyks and marks the row. The same holds for a chargeback the owner
    chooses to follow with `/refund`.
12. **The watchman claims a stranded carry-over** (`claimAllCarryovers`, every sweep, accounts past registration only),
    so a claim registration could not make is not lost.
13. **The payment messages name the player by the private chat**, not by `from` (a service message may carry none, or
    the bot's own), and they are taken before the dispatcher asks for a sender at all.
14. **A refund refused for want of zlatnyks names the carry-over** when no player row stands.

## 7. Not in this spec

- The wipe itself — what it resets and when — is designed with the event's deploy; only its carry-over step is here.
- Withdrawing the stars (Fragment) is the owner's, outside the code.
- The Chancellery's shelf: still the class change alone.

## 8. Sources

- https://core.telegram.org/bots/payments-stars — the flow, the 10 seconds, `/terms`, `/paysupport`, disputes.
- https://core.telegram.org/bots/api — `sendInvoice` (XTR rules), `refundStarPayment`.
- https://telegram.org/tos/content-creator-rewards — the 21-day hold.
- https://dev.to/starsearn/how-telegram-creators-cash-out-stars-the-complete-2026-withdrawal-guide-dko — the 1,000 ⭐
  minimum and ~13 $ (third-party).
