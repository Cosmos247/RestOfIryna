# Invite a friend — the referral programme (2026-12-05)

**LIVE since the move of 2026-12-15 19:58** (`@artania_gamebot` on a Hetzner server, a fresh database). The screen is «⚙️ → 👥 Запросити друзів» since 2026-12-15 (§4.6). The fresh database kept no
`allowed_users`, so every old player counted as new there — accepted by the owner.

**Status: DECIDED by quiz 2026-12-05, signed off by the owner («Так») and BUILT the same day, audited and committed as `4d8dc47` (§7 holds what
the build and the audit decided).** The code says `referral`;
the player reads «👥 Запросити друзів» on «⚙️ → 💛 Допомога грі». It is for the players who come AFTER the wipe, so it
ships with the wipe and the Christmas event (`spec-stars.md` §2.4: stars go first, the wipe with the event).

## 1. What was asked

The owner, 2026-12-05: «Я хочу одразу зробити для нових гравців після вайпу реферальне посилання та програму по якій
они будуть отримувати нагороду. Запропонуй варіанти того, як це можна реалізувати». Options were laid out in the chat,
then decided in four quizzes.

## 2. Decided (the owner, 2026-12-05)

1. **Both sides are rewarded**, the one who invited and the newcomer. Not taken: the inviter alone, the newcomer alone.
2. **At three milestones of the newcomer's level: 5, 10 and 20** (the owner's own answer, «5,10,20»). Shown and not
   taken: on registration (farmed by throwaway accounts), one milestone at 5 or at 10, two at 5 and 10. For scale:
   1,894 📖 to level 5, 42,386 to level 10; on the open test's first day (2026-10-08) the fastest newcomer reached 6.
3. **Silver and items, never zlatnyks.** Zlatnyks are sold for stars (`spec-stars.md`), so zlatnyks farmed by
   throwaway accounts would be donations nobody paid. Not taken: zlatnyks, silver with some zlatnyks, a title or badge.
4. **Only a brand-new account counts**: one the bot has never seen. `allowed_users` survives the wipe, so a player
   who played before cannot be "invited" after it. Not taken: also players who had been away.
5. **No limit** on how many invited friends pay one player; the milestones are the brake on farming. Not taken: 10, 25,
   N a day.
6. **The link and the tally live on «⚙️ → 💛 Допомога грі»**, beside the zlatnyks and the contact. Not taken: a profile
   button, `/invite`, both. **Amended 2026-12-15 (the owner): a screen of their own, «⚙️ → 👥 Запросити друзів»**, the
   support button renamed «💛 Донат» and left to the zlatnyks and the contact (§4.6).
7. **No leaderboard of inviters for now.**
8. **Telegram's own affiliate programme for channel owners: not now.**
9. **200 / 500 / 1,000 🪙 at levels 5 / 10 / 20.** Shown and not taken: 100 / 250 / 500, 500 / 1,000 / 2,500,
   1,000 / 2,500 / 5,000. For scale: a daily job pays about 25–30 🪙, a decree 50–300 🪙, the estate's step to T7 1,000 🪙.
10. **Plus food for the road** — the newcomers' early shortage is Vigor (on 2026-10-08 six of ten sat at 0 🍖 by
    midnight). Not taken: food and estate materials, tinctures, silver alone.
11. **The same reward for both sides.** Not taken: items to the newcomer and silver to the inviter, more to the inviter.
12. **Collected by a button**, «🎁 Забрати» on «💛 Допомога грі», after a notice — never written by itself into a bag
    that may be full or into the pocket of a player in a fight. The holiday prizes' shape (`EventRewardService.claim`).
    Not taken: credited automatically.
13. **No line in the newcomer's welcome** (the owner: «цього повідомлення взагалі не потрібно»). Offered and not
    taken: «За вас поручилася Олена», «Олена замовила за вас слово перед Короною», «Вас привела Олена».
14. **The milestone notice is the Crown's thanks with a «🎁 Забрати» button** (§5.2). Not taken: a bare line with the
    button, a line with no button.
15. **The share text is «🌲 Королівству потрібні сміливці. Приєднуйтесь до мене в Артанії ⚔️»** (§5.3). Not taken:
    «Я граю в Артанію… Заходь!» (on «ти»), «Мені потрібна підмога в лісах Артанії», a neutral one.

## 3. The numbers — the food is this draft's proposal

| the newcomer reaches | each side gets | the food restores | at the tavern's prices |
|---|---|---|---|
| level 5 | 🪙 200 + 4× 🍗 Смажене мʼясо | 56 🍖 — 45% of the L5 pool (125) | 140 🪙 |
| level 10 | 🪙 500 + 2× 🍲 Юшка мисливця | 84 🍖 — 56% of the L10 pool (150) | 210 🪙 |
| level 20 | 🪙 1,000 + 2× 🫕 Мʼясо в глині | 108 🍖 — 54% of the L20 pool (200) | 270 🪙 |

Per friend who reaches level 20: 1,700 🪙 and 8 dishes for each side. The food is sized at about half the Vigor pool at
the milestone's level — enough for a real walk, never a full bar. The silver is the owner's (§2.9); the dishes and their
counts are this draft's, to be changed at sign-off. All of it is data (`referrals.json`, §4.1), `/reload`-able.

## 4. The design

### 4.1 Data

`content/data/referrals.json`, a new file, joining content schema v35 under the same number (no binary that reads v35 is
deployed yet; the stars did the same):

```json
{
  "milestones" : [
    { "items" : [ { "count" : 4, "itemId" : "food.roasted_meat" } ],    "level" : 5,  "silver" : 200 },
    { "items" : [ { "count" : 2, "itemId" : "food.hunters_stew" } ],    "level" : 10, "silver" : 500 },
    { "items" : [ { "count" : 2, "itemId" : "food.clay_baked_meat" } ], "level" : 20, "silver" : 1000 }
  ],
  "opensAt" : "2026-12-18T12:00:00+02:00"
}
```

<!-- generated: roi-content spec referrals -->
| the newcomer reaches | each side gets | the food restores | at the tavern's prices |
|---|---|---|---|
| level 5 | 🪙 200 + 4× `food.roasted_meat` | 56 🍖 — 45% of the L5 pool (125) | 140 🪙 |
| level 10 | 🪙 500 + 2× `food.hunters_stew` | 84 🍖 — 56% of the L10 pool (150) | 210 🪙 |
| level 20 | 🪙 1000 + 2× `food.clay_baked_meat` | 108 🍖 — 54% of the L20 pool (200) | 270 🪙 |

Per friend who reaches the last milestone: **1700 🪙** for each side. Invitations count from 2026-12-14T20:00:00+02:00.
<!-- /generated -->

Validator: levels strictly ascending, above 1 and within the level cap; silver ≥ 0 and something paid at every milestone;
every item exists, once a milestone, and is not gear (a gear reward would need its `GearState`); `opensAt` readable.
The copy's keys are static, not built from ids, so no `requireKey` covers them. `spec referrals` prints §3's table; the
digest names the file.

### 4.2 The link

- Each account gets one code, `r_` + 8 characters of a–z and 0–9, made at its first look at the screen and kept in
  `referral_codes` (`telegram_id` PRIMARY KEY, `code` UNIQUE). **Never wiped**: links already posted in chats must keep
  working after the next wipe. A code is random, not the Telegram id, so the link does not reveal the account.
- The link is `t.me/<bot>?start=r_k7q2m9xa`, built from the bot's own username (`appState.botUsername`, as `/link`).
- «📤 Поділитися» is a URL button to `t.me/share/url` with the link and a line of text — Telegram's own share sheet.

### 4.3 Who counts as invited (§2.4)

- The referral is recorded at the account's **first contact**, in `TGDispatcher`'s open-door path: `grant` returns
  `added == true` only for an account not in `allowed_users`, and only then is the `/start r_…` payload read.
- Recorded once: `referrals` (`referred_telegram_id` PRIMARY KEY, `referrer_telegram_id`, `created_at`, one marker per
  milestone). An account that first came without a link, or with someone else's, is never re-assigned.
- Refused silently: a code that resolves to nobody, a code that is the account's own.
- With the door shut (`ROI_OPEN_ACCESS` off), a referral link is not an invite: the gate refuses as today.

### 4.4 The milestone

The watchman (`RestNotificationService`, every 60 s) asks one query: referrals whose newcomer's `users.level` has reached
a milestone whose marker is unset. For each: the marker is written FIRST (the house rule for every notice), then one
pending reward per side (`referral_rewards`: `telegram_id`, the milestone, `created_at`, `claimed_at`; the amounts are
read from the data at the claim), then the two notices (§5.2). No hook in any of the many places XP is granted, and a
level gained during a restart is caught on the next sweep. A newcomer still in registration is skipped, as every notice
skips it.

### 4.5 The claim (§2.12)

«🎁 Забрати: 🪙 N · 🍗 ×4 …» on «💛 Допомога грі» while anything is pending, and under each milestone notice (§2.14);
either button takes everything pending. ONE
transaction, `EventRewardService.claim`'s shape: the pending rows locked and marked claimed only where still unclaimed
(a double tap pays once), the food into the BAG after the fit check in units (`InventoryEntry` — the writer's own
arithmetic), the silver on a fresh row adopted into the session. A bag that cannot take the food refuses with a modal
naming the room it needs, and nothing is taken; the silver does not go alone. Refused during a 🏕 run, as the bag is
locked then. The banner names what came: «🎁 Отримано: 🪙 200 · 🍗 Смажене мʼясо ×4». A notice's button tapped when
nothing is pending any more answers «Нагороду вже забрано» and loses its button (the tapped message is the one edited,
so no message id needs keeping).

### 4.6 The screen «👥 Запросити друзів» (until 2026-12-15 a block on «💛 Допомога грі»)

**Amended 2026-12-15 (the owner's quiz):** the block below is a screen of its own, opened by «👥 Запросити друзів» in ⚙️
Налаштування, laid out [📖 Довідник] [💛 Донат] / [👥 Запросити друзів] [🌐 Мова] / [🔙 Назад]; the support button is
«💛 Донат» and shows only the zlatnyks, the packs and the contact. The screen is the block's lines, «🎁 Забрати» heading the
keyboard while anything is pending, «📤 Поділитися» while the link can count; with nothing to show, «👥 Запрошення друзів
зараз не діє.» (`referral.screen.closed`). As first built, below:

Under the zlatnyks, above the contact (§5.1): the link, the number of friends who came, each friend's nick and level with
the milestones already reached ✅ (the five most recent and a count beyond until 2026-12-20; EVERY friend since, twenty a page), and «📤 Поділитися». The claim button heads the
keyboard while anything is pending. `editScreen` throughout; the `stars:` callbacks gain a sibling prefix `ref:`, claimed
in `MainController` like the shop's (`SettingsController` and `RegistrationController` forward it).

### 4.7 The newcomer is not told at registration (§2.13)

The welcome stays as it is. The newcomer learns of the programme from the first milestone's notice and from
«💛 Допомога грі».

### 4.8 The wipe

`referral_codes` is never wiped (it goes into the next wipe's `preserved` beside the stars' tables). `referrals` and
`referral_rewards` are game state and go with the game; after a wipe every old account is in `allowed_users` and cannot
be referred again anyway. A reward pending at the wipe is lost with the game, as everything else not bought is.

## 5. Copy (uk, «ви»; English with the build)

### 5.1 On «💛 Допомога грі»

```
👥 Запросіть друзів — і обоє отримаєте нагороду, коли друг досягне 5, 10 і 20 рівня.

Ваше посилання:
t.me/<бот>?start=r_k7q2m9xa

Прийшло друзів: 3
• Олена — рівень 12 ✅ 5 ✅ 10
• Тарас — рівень 4
• Мирон — рівень 6 ✅ 5

[ 🎁 Забрати: 🪙 200 · 🍗 ×4 ]
[ 📤 Поділитися ]
```

With no friends yet: «Прийшло друзів: поки нікого.»

### 5.2 The notices (§2.14)

- To the inviter: «👥 %{nick} уже %{level}-го рівня. Корона дякує вам за нового Намісника.» — `.f` by the NEWCOMER's
  gender: «…за нову Намісницю.» The nick is the sentence's subject, in the nominative.
- To the newcomer — **this draft's proposal, not picked**: «👥 Ви вже %{level}-го рівня. Корона дякує вам за вірну
  службу.»
- Under both: [ 🎁 Забрати: 🪙 200 · 🍗 ×4 ] — everything pending, not only this milestone.

### 5.3 The share sheet (§2.15)

«🌲 Королівству потрібні сміливці. Приєднуйтесь до мене в Артанії ⚔️» and the link. The player can edit it before
sending.

## 6. Not in this spec

- A leaderboard of inviters; Telegram's affiliate programme for channels (§2.7–2.8).
- The wipe itself, designed with the event.
- The ads' copy, which mentions none of this yet.

## 7. What the build decided (2026-12-05)

1. **The programme opens at a time in the data, `referrals.json` → `opensAt`.** Stars ship before the wipe, and the
   referral code rides with them on `main`; an invitation recorded before the wipe would be wiped with the game, and
   its friend — by then an account the bot has seen — could never be invited again. So nothing is recorded and the
   screen shows no block before `opensAt`. **It holds the Christmas event's opening (18.12 12:00) as a placeholder:
   set it to the wipe's exact moment once that is known** (a `/reload` moves it). A friend who first writes to the
   bot between the wipe and a later `opensAt` is never counted.
2. **The items reuse the holiday prizes' shape**, `{ "itemId", "count" }`, not the draft's `quantity`.
3. **The claim is refused on ANY walk, active or 🏕**, not only on a 🏕 run: food handed into a walk's bag would sit
   outside its «Принесено» (`ExpeditionHaul`). «Нагороду можна забрати, коли повернетеся з лісу.»
4. **A notice goes only to an account past registration**; the reward of one without a row waits on the screen.
5. **The screen lists the five most recent friends** and «…і ще N»; a friend still registering reads «новий гравець». **Since
   2026-12-20 every friend** (a player: «було б добре мати можливість побачити усіх друзів… «…і ще 3» — так собі»; the owner's
   pick of three): newest first, twenty a page, arrows under the list naming the neighbouring range («◀️ 1–20», «21–40 ▶️»,
   `ref:page:<n>`, `FriendPaging`); «…і ще N» is gone.
6. **The claim's callbacks are `ref:claim:s` (the screen, redrawn after) and `ref:claim:n` (a notice, which loses its
   button).** The button's label sums everything owed, as the claim pays everything owed.
7. **Rehearsed on a scratch Postgres 15**: 20 of 20 scenarios — the code made once and kept by the wipe; nothing
   recorded before `opensAt`; an invitation recorded once and never re-assigned; one's own code, an unknown code and a
   foreign payload ignored; milestones 5 and 10 at level 12 and not 20, once a side; an account in registration
   skipped; the owed sum, the view, the claim (purse and bag), a second claim finding nothing, the newcomer's share
   still waiting; the invitations and rewards wiped, the codes kept. Mutations of the registration guard and the
   own-code guard were caught by seven checks.

**Fixed by the audit before the commit** (an independent review, 2026-12-05):

8. **The claim pays milestone by milestone while the bag can take the food**, lowest first; what does not fit stays owed
   and the banner says so («Решта нагороди чекає — звільніть місце в сумці.»). All-or-nothing locked a popular inviter
   out for good: seven friends at level 5 owe 28 portions against a first bag of 25. A notice keeps its button while
   anything is still owed.
9. **The invitation — the intro, the link, «📤 Поділитися» — shows only while it can count**: `opensAt` passed AND the
   door open (`ROI_OPEN_ACCESS`; with it shut a friend's link is refused at the gate and nothing is recorded). The tally
   and «🎁 Забрати» stay whenever there are friends or rewards, so a moved `opensAt` or a shut door hides nothing owed.
10. **The receipt comes before the redraw**, so a failed redraw cannot swallow the only word of a paid reward.
11. **A 🏕 run whose report already waits at home does not refuse the claim** (the player is not in the forest).
12. Small: the English intro says «levels»; no intro without milestones; an empty bot username gives no link.

