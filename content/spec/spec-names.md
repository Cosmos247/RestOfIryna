# Names — what a player, an estate and a guild may be called, and the filter (2026-12-06)

**LIVE since the move of 2026-12-15 19:58** (`@artania_gamebot` on a Hetzner server, a fresh database).

**Status: BUILT 2026-12-06 and committed as `714cb02` (LIVE since the 2026-12-15 move) from the quiz answers of §1; the filter (§3) DECLINED
the same day and **put on the TODO on 2026-12-27 with a new, shorter list (§3.2) — not built**; the rule's warning line is the owner's, later (§1.7); the deletion tool is not needed for now (§1.8, the owner,
2026-12-06).** Asked by the owner on 2026-12-06 («що можна додати в імʼя, але не
можна у нас в грі, і чи захищена гра від мату та нецензурних слів у імені?»); §1 holds the answers to that day's quiz. The
lists in §3 are a first draft for the owner to cut and extend; §8 holds what is still open. Ships before the wipe: everyone
registers again after it, so every new name meets these rules.

## 1. Decided (the owner, 2026-12-06)

1. **New characters**: a hyphen, an underscore and a dot, and Latin letters with diacritics (é, ü, ñ, ł, ś, č …).
2. **Emoji**: one at the start and one at the end of a name, each optional («🐺 Вовк», «Вовк 🔥», «🐺 Вовк 🔥»). Shown and not
   taken: none; one at the end only; two anywhere.
3. **No filter of obscene words.** First picked as "a filter + `/rename`"; then, shown the draft list (§3), the owner: «Список не
   потрібен, в правилах буде вказано видалення акаунту/гільдії у разі використання нецензурних слів». The deterrent is the rule
   and its enforcement by hand; §3 is kept below only as the record of what was drafted and declined.
4. **Nicknames are unique.**
5. **Guild names follow the same rules** (their own length, 3–24).
6. **`/rename` stays** without the filter — to correct a poor (not obscene) name instead of deleting the account.
7. **The rule is written under the name prompts** — registration's nickname and estate steps and the guild's founding — **and
   in `/help`** when it is reworked: an obscene name is a reason to delete the account or the guild. **The owner writes that
   line himself, later** («його додам пізніше») — nothing built for it.
8. **The tool for that deletion is for later** (the owner: «Це потім»): until then by hand in DBeaver. Shown: a developer
   command with a ban (the door is open, so a deleted account can register again), the command without one. **2026-12-06,
   later: not needed for now** (the owner: «взагалі поки не потрібен») — dropped from the open list.

## 2. The rules

Today (`PlayerNameRules`, since 2026-10-11): Latin A–Z, the Ukrainian alphabet (ґ є і ї й ь included), digits, single
spaces not at the edges, an apostrophe between two letters (three keyboard forms, stored as `'`). Nickname 2–20, estate 2–30.

After this spec:

- **Letters**: Latin A–Z, the Ukrainian alphabet, and Latin letters with diacritics (the Latin-1 Supplement and Latin
  Extended-A letters: à–ÿ, ā–ž, ł, ő, ű …). Russian ы э ъ ё stay out, and so does every other script.
- **Digits** 0–9.
- **Joiners**, each only BETWEEN two letters or digits, never at an edge, never two in a row, never beside a space:
  - the apostrophe (between two letters, as today) — «Дар'я»;
  - the hyphen `-` (between two letters) — «Анна-Марія», «Сірий-Вовк»;
  - the underscore `_` (between letters or digits) — «Dark_Knight», «Wolf_88»;
  - the dot `.` (after a letter, before a letter or a space) — «St. George», «O.Henry».
- **Spaces**: single, not at the edges (as today).
- **Emoji**: at most one before the name and one after it, each separated from the name by one space or by nothing
  («🐺Вовк» and «🐺 Вовк» both pass). One emoji = one grapheme (a skin tone or a ZWJ family is one; a flag — a pair of regional
  indicators, 🇺🇦 — is one). Refused: the letters and digits dressed as emoji — 🅰–🆉, 🆎–🆚, 🈁…, Ⓐ–ⓩ, ℹ, ™, a lone 🇦, the keycaps
  0️⃣–9️⃣, an ASCII character with the emoji selector (8️, #️) — and a symbol drawn as text by default (©) unless it carries the
  selector (❤️). An emoji is bounded (the review, 2026-12-06): a picture followed only by the selector, a skin tone, a joiner and the
  next picture, or tag characters after 🏴, at most ten scalars — no mark-stacked or endlessly joined grapheme passes.
- **A guild's name takes no emoji since 2026-12-29**: it has an emblem of its own (`spec-guild-house.md` §12).
- **The core** — the name without its emoji — keeps today's lengths: nickname 2–20, estate 2–30, guild 3–24. An emoji does not
  count towards them. (The draft's "at least two letters" was not asked and is not built: «12» stays a valid nickname, as today.)

## 3. The filter — DECLINED 2026-12-06, on the TODO since 2026-12-27 (NOT built; the owner says when)

**2026-12-27.** An estate with an obscene name turned up, and the owner asked how to prevent such names, asked for a list and put the
filter on the TODO. Two gaps behind the 12-06 decision: the rules' page forbids obscene language in the CHATS (its point 6) and says
nothing of names, and registration shows a newcomer neither the rules nor a warning (§1.7). **The list to build from is §3.2**; §3.1 stays
as the record — it would refuse «Дебальцеве», «стебло», «люблять», «рахує».


**Where it lives**: `content/data/names.json`, data like every list (`/reload`, no restart; Lingo untouched). Three lists:

- `roots` — refused anywhere inside a name;
- `words` — refused only as a whole word of the name (a word is what spaces, hyphens, underscores and dots separate):
  for what is also a common part of other words («dick» in «Dickens», «ass» in «Cassandra»);
- `exceptions` — ordinary words that contain a root and must pass («сукня», «мандарин», «Москаленко»).

**How a name is read** (one function, `NameFilter`, in `ROIContent`, asked by registration, the estate's name, the guild's
founding and `/rename`). The name is folded three ways and every list entry the same way, then compared:

1. lowercase; diacritics stripped (é → e); emoji, joiners, spaces and apostrophes removed; a letter repeated three or more
   times squeezed to one («хууууй» → «хуй»); Ukrainian і ї й → и, є → е, ґ → г;
2. **the Cyrillic reading by shape**: a Latin letter that looks Cyrillic becomes it (a→а, c→с, e→е, o→о, p→р, x→х, y→у, k→к,
   m→м, t→т, h→н, b→в, i→и); digits by shape (0→о, 3→з, 4→ч, 6→б, 1→и);
3. **the Cyrillic reading by sound**: Latin transliterated (p→п, s→с, z→з, d→д, u→у, l→л, g→г, n→н, f→ф, v→в, j→и, w→в, q→к,
   r→р, ya→я, yu→ю, ch→ч, sh→ш, zh→ж, kh→х);
4. **the Latin reading by shape**: the reverse of 2, for the English lists.

A root found in any reading — unless the place it was found is inside an exception — refuses the name. The raw digits are
checked too («1488»).

### 3.1 The draft lists (cut and add — §8)

Written folded (і → и, й → и, є → е). **Obscene, Ukrainian and Russian** (`roots`): хуи, хуя, хуе, хую · пизд, пезд · ебан, ебат,
ебал, ебуч, ебло, еблан, ебун, заеб, уеб, иобан, иоба, иобн · бляд, блят · сука, суки, сучк, сучар · мудак, мудил, мудоз ·
залуп · гандон, гондон · шлюх, шльондр, шалав · курв · дроч · пидор, пидар, педик, педераст · мраз.

**English** (`roots`): fuck, fuk, shit, cunt, bitch, pussy, whore, slut, nigg, fagg, porn. (`words`): dick, cock, ass, rape, fag,
sex, nazi.

**Transliterated Russian/Ukrainian** — caught by the reading by sound (3): suka, blyat, pizda, hui, huy, xuy, ebat, pidor,
mudak, zalupa, gandon need no entries of their own.

**Optional groups — the owner's choice (§8):**
- *mild*: жоп, срак, сран, лаино (лайно), говн, дуп;
- *about people*: жид, хохол, хохл, кацап, москал, чурк, черномаз, нигер, негр;
- *hate and the war*: гитлер, hitler, 1488, путин, putin, рашист;
- *service* (`words`): админ, администратор, admin, administrator, модератор, moderator, support, саппорт, пидтримка
  (підтримка), telegram, бот, bot, король (the King), king.

**Exceptions**: сукня, сукн, сукач · мудр (мудрий) · педикюр · мандарин · команд · дупл (дупло, дуплет) · москаленко ·
жидк · scunthorpe, dickens, dickson, hancock, cockburn, peacock, grape, drape, sussex, essex, cassandra, assassin, bass,
class, glass, mass, pass, grass.

The lists are proved two ways before they ship (§5): every root must refuse a name made of it, and a corpus of ordinary
names and words must pass. Players' current nicks and estate names on the Pi can be run through it as a third check — a
read of the production database, asked first.

### 3.2 The list of 2026-12-27 (shown to the owner; not approved yet)

Three ways to match, because one root is safe anywhere and another only at a word's start:
- **anywhere** in a word · **start** — a word begins with it · **whole** — the word is exactly it.

A word is what a space, a hyphen, an underscore or a dot parts; pieces are glued together when one of them is a single letter or all are
of two at most («х.у.й», «Х у й»). An apostrophe is dropped. A letter repeated is read as one («хууууй»). Folded as in §3 (і ї й → и, є → е,
ґ → г), except the row marked *as typed*. A name with a Cyrillic letter, or made of look-alike Latin letters alone, is also read by
SHAPE («Xyй», «пи3да», «cyka»); Latin words are matched as Latin («huy», «sh1t»), never transliterated letter by letter — that reading
refused «Oxygen»-like words, «Huey» and «Curve».

| Group | Way | Roots |
|---|---|---|
| **1. Obscene, uk / ru** | anywhere | пизд пезд бляд пидорас пидарас педерас мудак мудил гандон гондон хуило хуесос хуяр хуяч |
| | anywhere, *as typed* | їб йоб зєб боєб |
| | start | хуи хуе хуя хую ахуе ахуи охуе охуи нахуи нахуя похуи похую нихуя нихуи дохуя захуя нехуи схуя вихуя перехуя · мудоз блят пидар · ебат ебан ебал ебуч ебло еблан ебну ебош заеб наеб доеб виеб проеб разеб розеб уебан уебок уебищ |
| | whole | бля пидор пидори пидорок пидр залупа залупи залупу залупою залупка |
| **2. The same in Latin letters** | anywhere | pizd blyad bliad pidoras pidaras gandon zalupa mudak nahuy nahui nahuj pohuy pohui huylo huilo khuylo |
| | start | yoban ioban joban ebat ebal zaeb blyat bliat |
| | whole | huy hui huj xuy xui xuj khuy khui blya pidor pidar pidr |
| **3. English** | anywhere | fuck faggot whore bitch |
| | start | shit cunt nigger |
| | whole | nigga niggas pussy dick cock fuk fck slut sluts porn porno ass asshole |
| **4. Abuse short of obscene** (the owner's yes or no) | anywhere | шлюх шльондр шалав |
| | start | сукабл |
| | whole | сука суки суку суко сукою сучка сучки сучара курва курви курво курву курвою педик педики педрила дрочер дрочила · suka suki kurva kurwa shlyuha shluha |

**Exceptions:** караїб · найоб (найобачніший) · райоб (крайобраз) · shiite.
**Left out on purpose** — ask before adding: хер, жопа, срака, гівно, лайно; words about peoples; Гітлер, Путін, 1488; «адмін», «Король».

**Measured 2026-12-27** with a scratch prototype (not in the repo) against VESUM 6.8.6 (3,960,859 Ukrainian word forms), 237,284 English
words and the game's own 8,687: beyond abuse, it refuses «Нінся-Хуейський», «ХУІ» typed in Cyrillic as a numeral, «Йоббік», «наїб», «Hui»
and the name «Dick»; nothing of the game's. It lets through «пиз да» and «хй»: `/rename` stays for the rest. A `боєб` / `йоб` / `зєб` root is
never shortened to `єб`: that refused «Змієборець». The build repeats the check, plus the names players hold today (a read of production,
asked first).

**Where it is asked:** registration's nickname (typed and the Telegram-name button) and estate, the guild's founding, the Chancellery's two
charters, `/rename`. The refusal line is the owner's copy, not chosen. Names already taken are not touched by it.

### 3.3 The guild's tag — its own list of 2026-12-27 (shown to the owner; not approved yet)

The tag is exactly three letters, typed by the founder (`spec-guild-house.md` §7), so it is held against a list of whole tags, never roots.
A Cyrillic entry is compared by `GuildTag.uniqueKey` — one entry covers its look-alikes («XYЙ», «HAX» = «НАХ») and й / и, ї / і; a Latin
entry is compared as typed, a tag in Latin letters alone.

| Group | Tags |
|---|---|
| **1. Obscene, uk / ru** | ХУЙ ХУИ ХУІ ХУЇ ХУЯ ХУЮ ХУЄ ХУЕ ХЙЛ ХЛО НХЙ НХУ ПХЙ ПНХ ІНХ НАХ ПОХ БЛЯ БЛТ БЛД ПІЗ ПИЗ ПЗД ПЗЦ ЇБА ЇБЕ ЇБИ ЇБО ЇБУ ЇБЛ ЇБН ЇБТ ЄБА ЄБЕ ЄБЄ ЄБИ ЄБІ ЄБО ЄБУ ЄБЛ ЄБН ЄБТ ЕБА ЕБЕ ЕБИ ЕБІ ЕБО ЕБУ ЕБЛ ЕБН ЕБТ ЙОБ ЙБН УЄБ УЕБ УЇБ МДК МУД МНД ГНД ДЛБ ПИД ФАК |
| **2. The same in Latin letters** | HUY HUI HUJ XUY XUI XUJ NHY NHU NXY NXU NAX PNH PNX BLY BLT PZD PZC EBU EBL EBN EBT YOB MDK |
| **3. English** | FUK FUC FUQ FCK FKU GFY KYS ASS TIT CUM COK DIK DCK CNT FAG FGT NIG NGR NGA JIZ PIS SEX SHT SLT BCH VAG WNK XXX ANL PRN RPE |
| **4. Abuse short of obscene** (the owner's yes or no) | СУК ШЛЮ ПЕД ЛОХ ЧМО ЖОП ЖПА СРА СРИ СРУ ГВН ПУК ХЕР ХЄР ФАП ДРЧ ДБЛ ППЦ · SUK LOH LOX |
| **5. The enemy's marks and hatred** (the owner's yes or no) | ЗОВ ЗЗЗ СВО ДНР ЛНР ФСБ КГБ ЧВК СРС ССР ПТН ККК ЖИД ХАЧ ЦИГ ХОХ · ZOV ZZZ SVO DNR LNR FSB KGB PTN JEW |

**Left out, because each is also an ordinary tag** — ask before adding: ПІД, ПДР (traffic rules), КАЛ (Калина), КРВ (кров), ШЛХ (шлях), СКА (скеля),
СРІ (срібло), ПІС (пісня), ПИС (писар), ПОП, ГЕЙ, ДУП, БИЧ, РУС (Русь), ГРУ, ВВП, NAZ (Назар), VVV, HOE, HOR, GAY, WTF.

**Measured 2026-12-27** with a scratch prototype (not in the repo) against the 2,912 three-letter words and abbreviations of VESUM 6.8.6 that it does not
mark as abuse or slang, 1,427 English ones and the game's own 449: the ordinary ones it refuses are «сук», «шлю», «лох» (the shrub), «пук», «ФАП», «ібн», «ЄБА», English «tit»
and «lox»; nothing of the game's.

**Where it is asked:** the founding's tag step (`handleFoundTagInput`, before anything is paid) and `/rename tag`. The refusal line is the owner's copy, not chosen.

## 4. Uniqueness

A nickname is taken when another player's nickname reads the same (`PlayerNameRules.uniqueKey`): the core, case and accents
folded (which also reads й as и and ї as і), spaces and joiners dropped, Latin letters and the digits 0 and 3 shaped like Cyrillic
letters read as them, ł ø đ ı ĸ as l o d i к — «Вовк», «вовк», «🐺 Вовк», «Во-вк», «Boвк» with a Latin B, «В0вк» are one. A Latin l
is NOT read as і («Lia» and «Ila» stay two). Asked at
registration's step 2 and by `/rename`; refused with its own line (§6). Estates and guilds: estate names may repeat; a guild
name is already one per name. Enforced in code (the registration step asks before it saves) and, since later on 2026-12-06 (the
owner: «давай зробимо»), by the database: `users.nickname_key` holds `PlayerNameRules.storedKey` under a UNIQUE index
(`AddNicknameKey`), written only through `User.setNickname`; two registrations in the same instant both pass the check, and the
second save is refused and answered with the same «Це ім'я вже зайняте» (`NameService.isTakenByIndex`), the session put back as it
was. The migration fills the column oldest first (`PlayerNameRules.keyHolders`): a younger player sharing a key with an older one
from before the rule keeps the name and gets no key, so it runs on any table, before the wipe or after it. Lookups read the rows
holding the key plus the keyless ones. **A change to what `uniqueKey` reads ships with a migration that recomputes the column.**

The guild invite («by nickname») then finds exactly one player; it compares the same reading (the carol search did too, until 2026-12-24).

## 5. `/rename` (developer-only)

- `/rename <nick> | <new nick>` — the player's nickname;
- `/rename estate <nick> | <new estate name>`;
- `/rename guild <guild name> | <new guild name>`.

The new name meets §2 and, for a nickname, §4; a nickname two players hold today (before the wipe) is refused as ambiguous.
The player — every member, for a guild — is told «✏️ Канцелярія Короля переписала ваше ім'я: тепер ви — «…».» (the estate's and
the guild's in kind; the owner's pick, "in the spirit of the game"). A cached session is renamed in place. Logged as `[RENAME]`.

**Since 2026-12-16 a player renames themselves** — the nickname and the estate's name — in the Chancellery, for zlatnyks
(«📜 Грамота про зміну імені», «📜 Грамота про зміну назви маєтку»; `spec-chancellery.md`), under the same rule (§2) and, for a
nickname, the same uniqueness (§4). `/rename` stays the owner's: free, for a name to correct, and the guild's only way.

## 6. The copy (the owner's picks, 2026-12-06)

- the character refusal, one text for the nickname, the estate and the guild: «❌ Можна: латинські й українські літери, цифри,
  одиничні пробіли, а між літерами — апостроф, дефіс, крапку чи підкреслення. Емодзі — один на початку і один у кінці.»;
- the nickname taken: «❌ Це ім'я вже зайняте. Оберіть інше.»;
- the renamed player: «✏️ Канцелярія Короля переписала ваше ім'я: тепер ви — «…».» (the estate's, the guild's in kind);
- the guild's double space: «Не більше одного пробілу поспіль.» (the registration's line);
- the rule's warning under the prompts — the owner's, later.

## 7. As built

`PlayerNameRules` (in `ROIContent`): the joiners, the Latin letters with diacritics (composed by `normalized`), `core(of:)`
and `isEmoji` for the ends, `uniqueKey` (§4); the characters are checked before the lengths, so «🐺🔥🐻» is refused for what it
holds; `PlayerNameRulesTests` +5. `Guild.named` and the invite's `@username` lookup escape `\ % _` (an underscore was ILIKE's
wildcard). `NameService` (`holders(of:)`, `isTaken`,
`player(named:)`) reads every nickname's key — registration's step 2 refuses a taken one, the guild invite's nickname lookup
and the carols' search (gone 2026-12-24) use it (the invite's `@username` lookup is unchanged). The guild's founding runs the same rule at 3–24.
`/rename` in `GlobalCommandsController`. No migration, no content, the digest unmoved.

## 8. Open — the owner's

1. The rule's warning line under the three prompts (§1.7) — the owner writes it.
2. The filter (§3.2 the names, §3.3 the guild's tag; 2026-12-27): group 4 of each and the tag's group 5 in or out, the refusal lines, when to build. A line about names on the rules' page — offered.

Answered 2026-12-06, later (the review's two raised items): a nickname saved at registration's step 2 by someone who never
finishes stays taken — **left as is** (the owner: «Це не страшно»); two registrations in the same instant can both pass the check
in code — **to be closed by a stored key with a UNIQUE index** (the owner: «давай зробимо», described to the owner before it is
built).
