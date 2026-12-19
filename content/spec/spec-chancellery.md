# The Chancellery's charters — the renames (2026-12-16)

**Status: signed off and BUILT 2026-12-16 (the owner: «Так, пиши»), committed 2026-12-17 at PLACEHOLDER prices (the owner: «Закоміть з тимчасовими цінами»), priced by the owner the same evening — 50 / 50 🟡 (§6) — NOT live.** The mechanics (§1) and the copy (§5)
are the owner's quizzes of 2026-12-16; §8 is what the build decided; the prices (§6) are the owner's and come after the mechanics («Давай спочатку зробимо механіку, потім будемо
вирішувати по вартості»). The Chancellery itself — the zlatnyk, `treasury.json`, the class change — is `spec-economy.md` §7b and
auto-memory `project-premium-currency-zlatnyk`; the name rules this spec reuses are `spec-names.md`.

## 1. Decided (the owner, 2026-12-16)

1. **Two charters first**, items 1 and 2 of the eight proposed that day: the nickname and the estate's name. The list is updated
   and decided afterwards (§7).
2. **Every charter's name begins «Грамота про зміну …»** (the owner: «Всі грамоти повинні починатись з Грамота про зміну»):
   «📜 Грамота про зміну імені», «📜 Грамота про зміну назви маєтку», beside «📜 Грамота про зміну класу».
3. **Only the price limits how often** — as the class change: no cooldown, no rising price, no counter.
4. **The old nickname is free at once**: anyone may take it the moment the charter is sealed. No reservation, no table.
5. **Nothing is free** — no first rename on the house. A name broken by a defect (the 12-15 «⚡ Удар магією» estate) stays the
   owner's `/rename`; the registration defect is its own item (`TODO.md` → "After the move").
6. **The guild's rename comes later**: founding needs level 30 (`guild.json` → `foundLevelGate`), and the fresh database of 15.12
   holds no guild. Until then `/rename guild` is the only way.

## 2. The shelf

`treasury.json` → `items`, in the order the Chancellery lists them:

| id | kind | zlatnyks |
|---|---|---|
| `class_change` | `class_change` | 50 (100 until 2026-12-17) |
| `name_change` | `name_change` | 50 (§6) |
| `estate_name_change` | `estate_name_change` | 50 (§6) |

Each kind is a `TreasuryKind` case of its own; the validator's treasury rules stand as they are (a known kind, a price above 0, the
entry's name key in both locales).

## 3. The flow (the nickname's shown; the estate's is the same with its own length and lines)

Every screen is a caption edit of the palace's one bubble, as the class change's are; only the question is a message of its own.

1. **The Chancellery** lists «📜 Грамота про зміну імені · 🟡 N» and «📜 Грамота про зміну назви маєтку · 🟡 N» under the class
   change.
2. **The card**: the title, the body, «Зараз: <name>», «Ціна:» and `RequirementLine` `✅ 🟡 Златники  (have/N)`; buttons
   [✏️ Вписати нове ім'я] and [⬅️ До канцелярії]. Shown whatever the balance — looking is free and the seal refuses with the
   shortage (the class change's rule).
3. **The question**: [✏️ Вписати …] sends the prompt as a message with [❌ Скасувати]. It follows the one-open-question rule:
   `closeOpenQuestions` after the prompt is sent and before its record is set; a new record (the charter's kind, the prompt's id, the
   Chancellery bubble's id and whether it is a photo) joins `EphemeralChatState.dropOpenQuestions` and `.dropQuestion`; the cancel is
   `cancelQuestion`.
4. **The answer** is the next text on the capital's router, read in `unmatched` beside the trader's, the market's, the trade's and
   the carols' questions:
   - `PlayerNameRules.normalized`, then the rule — nickname 2–20, estate 2–30 — refused with registration's own lines; the question
     stays open and the player types again;
   - a nickname another player holds (`NameService.isTaken(_, except: self)`) → «❌ Це ім'я вже зайняте. Оберіть інше.»;
   - exactly the current name → a line of its own (§5), nothing to buy. The same unique key spelled otherwise («вовк» → «🐺 Вовк») is a
     rename and is allowed;
   - **a reply-keyboard label** (any `Commands` button, any locale) is not an answer — «🏰 Маєток» passes the name rules. It falls
     through to the capital's usual handling, and the question stays open (the 12-15 estate step took a fight button as a name);
   - accepted: the prompt bubble is taken away (`removeStaleButtons`) and the Chancellery bubble becomes the preview.
5. **The preview**: «📜 «Вовк» → «🐺 Сірий Вовк»», «Писар перепише вас за 🟡 N.» and, for the nickname only, the line about the old
   name (§5, П5); buttons [✅ Скріпити печаткою] and [✏️ Інше ім'я], which asks again. The new name waits in the question's record —
   twenty letters and two emoji do not fit a 64-byte callback — and the yes names what the preview showed:
   `treasury:rename_ok:<item>:<old>:<new>:<price>`, `old` and `new` as 8-hex stable digests of the exact strings.
6. **The seal** — ONE transaction (`RenameService.perform`, after `ClassChangeService.perform`):
   - the balance read and spent in one statement from `zlatnyks` and `zlatnyks_announced` alike; short → the modal
     «Не вистачає златників: have/N», nothing moves. *Since 2026-12-19* (the owner, on a screenshot of the Compass's: «треба додати
     на цей екран інформацію про те, де можна придбати златники») every Chancellery shortage — the class change, the charters, the
     Brychka, the Skakun, the Compass — adds the Chancellery's own line under it, «Як отримати златники — ⚙️ Налаштування →
     💛 Донат.» (`CapitalController.zlatnykShortage` / `howToGetZlatnyks`, the buttons named by their keys); 84 of 200 UTF-16
     units in Ukrainian at a five-digit balance;
   - the cached session renamed in place — `User.setNickname`, so `users.nickname_key` moves with it and the UNIQUE index is the
     judge: a name taken a moment ago refuses the save, the session is put back exactly as it was and the answer is «зайняте»;
   - a `zlatnyk_purchases` row, `detail` «Вовк → 🐺 Сірий Вовк»; logged `[TREASURY]`.

   **A stale yes pays nothing**: a name that is no longer the one the preview started from, another price, or a held name a restart
   forgot → the card is drawn again. A double tap's second finds the name already changed and stays silent; the first's banner stands.
7. **The receipt**: the banner (§5, П7) and the Chancellery redrawn with the balance left.

**Who sees the change.** Every screen reads the live column: the profile, the estate's «🏰 Маєток «…»», the leaderboards, the arena,
the trade, the guild invite, the carols (the host's nickname and estate). `fight_log.nickname` and `zlatnyk_purchases.nickname` are
history and keep the name of their moment. A carol already under way follows its host by id, never by name. Nobody else is told.

## 4. What the build touches

- `treasury.json`: two entries (§2); `TreasuryKind` two cases; the digest's `records` and the content hash move (the schema
  stays v35: no file changed its shape).
- `CapitalController+Treasury.swift`: the two cards, the question, the preview, the seal; `CapitalController.unmatched` reads the
  answer; `EphemeralChatState` one record.
- `RenameService` (new): `perform` for both charters, its refusals; no migration (no new column).
- Locale keys in `en.json` and `uk.json` (§5); the registration refusals reused.
- **The guide** (`spec-help.md`, «a change to a mechanic changes its page»): `help.zlatnyks.body` and `help.capital.palace.body` say
  the Chancellery changes the class; they name the two charters too.
- `spec-economy.md` §7b: the generated block gains the two rows (`roi-content spec economy`), the prose names them.
- Tests: the flow on a stand-in (the rule's refusals, taken, unchanged, a button label, the stale and the double yes, the short
  balance, the index refusing a raced name and the session put back).

## 5. The copy (the owner's picks, 2026-12-16 — П1, П2, П3/П4 and П5 each picked from two or three; the rest follow the class change)

П1 (the card's body, nickname): «Писар перепише ваше ім'я в книгах Корони. Рівень, клас, маєток, речі й срібло лишаються.» (picked
over «… — відтепер вас знатимуть інакше.»)
П2 (the card's body, estate): «Писар перепише назву вашого маєтку в книгах Корони, а над входом повісять нову табличку.» (the plaque
of registration's estate step; picked over «… Будівлі, ділянки й склад лишаються.»)
П3 (the question, nickname): «✏️ Напишіть нове ім'я (2–20 символів).» — the characters allowed are said only by a refusal (picked over
the whole rule line in the question).
П4 (the question, estate): «✏️ Напишіть нову назву маєтку (2–30 символів).»
П5 (the preview, nickname only, after «Писар перепише вас за 🟡 N.»): «Повернути старе ім'я можна лише ще однією грамотою, якщо
його ніхто не візьме.» — the class change's «Повернутися до … можна лише ще одним записом» in kind (picked over a plain «Старе ім'я
одразу стане вільним — його зможе взяти будь-хто.» and over no line)
П6 (exactly the current name): «Це ваше теперішнє ім'я. Напишіть інше.» / «Маєток уже так зветься. Напишіть іншу назву.»
П7 (the banner): «✅ Тепер ви — «🐺 Сірий Вовк». 🟡 −N, залишилось M.» / «✅ Ваш маєток тепер зветься «Сонячний Яр». 🟡 −N,
залишилось M.» (the class change's shape)
Buttons: «✏️ Вписати нове ім'я» / «✏️ Вписати нову назву», «✏️ Інше ім'я» / «✏️ Інша назва»; «✅ Скріпити печаткою» and
«⬅️ До канцелярії» are the class change's own keys.

Every name typed by a player goes through `TelegramHTML.escaped` before an HTML message.

## 6. Prices — the owner's

Not decided (§1). The build carries a placeholder in `treasury.json`, and **nothing is deployed until the owner names the two
prices**. For scale: 1 🟡 ≈ 4.5 UAH to a player; the packs are 20 / 50 / 100 / 200; the class change is 100.

**Decided 2026-12-17 (the owner's quiz): 50 🟡 the nickname, 50 🟡 the estate's name** — and the class change lowered to 50 the same
day (`spec-economy.md` §7b).

## 7. Not in this spec

- The guild's rename (§1.6).
- The other six of the 2026-12-16 list — the supporter's mark beside the nickname, the recipe notebook at 6, the gift charter, a
  holiday decoration, the zlatnyk wagon (the owner's of 2026-11-09, `spec-horse.md` §7), an own Rysak — «потім оновимо список і
  вирішимо».
- The zlatnyk wagon became the Brychka (2026-12-17): its own spec, `spec-brychka.md` — signed off and built, priced by its lengths.
- The own Rysak became the Skakun (2026-12-17, the owner: «коня, який також бігає за хвилину, але коштує дешевше ніж бричка»): its
  own spec, `spec-skakun.md` — a hire of a day or a week (the month dropped 12-17), not a horse for good; signed off and built, priced by its lengths.
- The Compass (2026-12-17, the owner's own idea, `spec-compass.md`): the last death's bag found again on its km — the closest the
  shelf has come to the «buying back a bag after a death» listed below; the owner picked it knowing that.
- Not offered, and why (the shelf of 2026-10-11, `.memory/rebalance.md`): Vigor, food, XP, passive minutes, the arena, a tarot card,
  repairs, the bag's / estate's / warehouse's rungs, the gender, buying back a bag after a death.

## 8. As built (2026-12-16)

- **The pure half is `CharterRename`** (in `ROIContent`): `read` — a reply-keyboard label, then registration's rule and lengths, then
  the current name — and the seal's `stamp` (FNV-1a, eight hex digits), `sealData` and `parseSeal`. `TreasuryKind.renames` names the
  target. `CharterRenameTests` (+8) fails each verdict on purpose and puts the longest seal at 60 of Telegram's 64 bytes.
- **The write is `RenameService.perform`**: the name asked again inside the transaction (a second tap → `.unchanged`), a nickname
  asked of `NameService`, the spend, `setNickname` — the index refusing a raced name is mapped to `.taken`, the zlatnyks rolled back
  with it — and the purchase row, whose `nickname` is the buyer's name BEFORE the change. The cached session takes the new name only
  after the commit. Logged `[TREASURY]`.
- **The screens are `CapitalController+Renames.swift`**; `CapitalController.unmatched` reads the answer right after the carols' search.
  The seal's button reuses the class change's «✅ Скріпити печаткою» key.
- **The held name is not a question** (`EphemeralChatState.heldRename`): a question asked elsewhere does not take it; «✏️ Інше …»
  and a restart do. A seal refused for the balance keeps it, so a top-up and the same tap work; a raced name drops it and draws the card.
- **A reply-keyboard label is every `Commands` label in both locales.** A capital button never reaches the question (its route
  answers first); a label of another screen's keyboard (the estate's, the road's) is what reaches it.
- **Decided in the build, not asked:** the «same name» lines carry «❌» like registration's refusals they stand beside (§5 П6); the
  guide's line «Старе ім'я одразу стає вільним, і його може взяти інший гравець.» (`help.zlatnyks.body`, and the palace page names
  «ім'я чи назву маєтку»); the English copy; the preview has no «⬅️» — «✏️ Інше …» draws the card, which has one.
- **Placeholder prices 50 / 30** in `treasury.json`, so the validator and the tests run on real numbers — replaced by the owner's 50 / 50
  on 2026-12-17 (§6).
- **Measured** (the uk copy rendered from `uk.json`, UTF-16): the cards 208 / 220 of 1,024, the previews 180 / 113, the longest
  question with a refusal 211; the modals 36 («зайняте») and 28 («Не вистачає…») of 200.
- **The digest**: `records` `9606e088480cc7a3` → `c97ef17c43f6ebaf`, the content hash `92870a3d` → `ee374425`; tuning, spawns, quests
  and king unmoved. 788 tests, `validate --strict` clean.
