# The player's guide — `/help` (2026-12-06)

**LIVE since the move of 2026-12-15 19:58** (`@artania_gamebot` on a Hetzner server, a fresh database); §2.3–4 (2026-12-15) the chat's link and «⚖️ Правила гри» with it.

**Status: BUILT 2026-12-06 (`79fe411`), LIVE since the 2026-12-15 move** — it shipped with it (Swift + uk/en; no content, no
migration, the digest unmoved). The code says `help`; the player reads «📖 Довідник».

## 1. What was asked

The owner, 2026-12-06: a help for the players, on the model of another Telegram game's (`HelpController.swift` of Orion Nebula, sent
by its author): a knowledge base of sections and topics with exact numbers. First as a telegra.ph page, whose full text was drafted
in the chat; then, told that such a page is edited only from its author's browser or account and goes stale with every balance change,
«від телеграфу поки відмовлюсь, робитимемо хелп прямо в боті».

## 2. Decided (the owner, quiz of 2026-12-06)

1. **Section → topic**, every screen short, one message edited in place. Not taken: a whole section as one screen; pages with arrows.
   The menu is the approved preview's twelve buttons, so two subjects of the draft moved inside: the name rules are a topic of
   «👤 Персонаж», the holidays a topic of «📜 Укази».
2. **Opened by `/help` and by «📖 Довідник» in ⚙️ Налаштування** — «Довідник», not «Допомога», beside «💛 Допомога грі» (since 2026-12-15 «💛 Донат»; the friends' topic points to «👥 Запросити друзів»). Not taken:
   `/help` alone.
3. **A bug or an idea goes to the game's chat** — the owner's own answer; the link comes later. Until then the screen names no link.
   **Amended 2026-12-15 (the owner):** «чат гри» on the «report» page is a link to `chat.url`, the one key the capital's
   square reads for its «Чат гри» line too (since 2026-12-23 also both streets, the tavern, the market and the restart notice: `ChatLink`); the guide is sent and edited with no link preview (`HelpScreen`,
   `editScreen(linkPreview:)`), and `HelpTests` lets an https `<a href>` through and pins the address.
4. **«⚖️ Правила гри»** (2026-12-15, the owner): a link button, a row of its own under the menu's twelve sections, opening the
   owner's telegra.ph page (`rules.url`, the same in both languages); no button while the key holds no https address
   (the page was in the same evening: `https://telegra.ph/PRAVYLA-SVITU-ARTANIYA-12-06`). `HelpTests` pins the address to `https://telegra.ph/` or nothing.

## 3. How it works

- `Modules/ROIContent/HelpPages.swift` — the sections, the topics, every key, and `required` for the validator.
- `Modules/ROISim/HelpBook.swift` — the text: words from the locale, **every number and list from the live content**, so a `/reload`
  moves the guide too. `{name}` is a value, `{=key}` another key's text (a button is named by its own label), and a `%{name}` inside a
  borrowed key is filled from the same values: the gear sheet's wear rules and the Arena's rules are quoted, not retold.
- `Swift/Controllers/HelpScreen.swift` — the buttons: `help:`, `help:<section>`, `help:<section>:<topic>`, `help:<section>:<topic>:<part>` (§3.1). It reads no player state
  but the locale and the gender (the expedition's page says намісник / намісниця), so it opens from any screen, in a fight and during registration.
- `HelpTests` renders every page in both languages (nothing unfilled, ≤ 4,096 UTF-16, clean HTML) and **pins every claim made in
  words** — «вдвічі дорожче», «третя — потрійний», who pays with what, what each class is best at. A tuning that breaks one fails the
  test whose comment quotes the sentence: change the sentence with it. **`/reload` runs no test**: after a balance edit made by hand,
  `swift test --filter HelpTests` first. The tests cover the claims listed in the file, not every sentence.

### 3.1 Long lists on several pages (2026-12-19, the owner's picks)

The owner, on «🐾 Звірі»: «Важко сприймається інформація, треба змінити зовнішній вигляд». Picked by a quiz: **variant A** — each
entry its own block, a blank line between two, the second line in italics (`help.row.creature`, `help.row.estate`,
`help.row.estate_first`) — **on several pages, with arrows under the page** («◀️ 1–10 км» · «21–30 км ▶️», a row of their own above
«🔙 Назад»; callback `help:<section>:<topic>:<part>`, a part past the end opens the last). Not taken: one line a beast with drops as
icons, a monospace table, buttons of their own in the forest's section.

- **«🐾 Звірі» by the forest's bands** (`zones.json`, 10 km apiece): a beast on the page of the band its ground STARTS in, one past the
  last band on the last page, an empty band no page; the last page «від 31 км». Today 4 pages: 4 / 3 / 4 / 3 beasts.
- **«🏡 Рівні маєтку» five a page** (the owner: «Зроби 2 сторінки 5 і 2, бо потім буде більше рівнів маєтку»,
  `HelpBook.estateLevelsPerPage`): «🏡 Рівні маєтку · 1–5» and «· 6–7» in the title, «рівні 6–7 ▶️» on the arrow
  (`help.row.part_levels`, `help.row.part_level` for a page of one).
- **Decided in the build, not asked:** the text around the list stands on every page (the trophies' note under the beasts, the intro
  above the levels); the title says «рівні» once.
- Where else a list reads this way: «🧪 Настоянки» (three lines an entry, already a blank line between) and «🪄 Прийоми» (three groups
  under headings) — left as they are.
- `HelpTests`: every part of every page rendered; each beast and each level exactly once, on its page; the edges (a page of one
  level, a part past either end, a topic with no parts); italics balanced. A separator without the blank line fails four of them.

## 4. Adding a page

A topic: its id in `HelpPages.sections`, `help.<section>.<topic>.title` / `.body` in both locales, a value in `HelpBook.values()` for
every number. A new mechanic that players ask about gets its page in the same change.

## 5. Left out on the owner's earlier word

That the creatures grow with the estate tier (so the beasts' page carries level, km, XP and drops, never HP or ATK); how many decrees
there are; which recipe comes when; the stances' numbers; the Christmas event's contents.

## 6. Waiting on the owner

- ~~the link to the game's chat~~ — in since 2026-12-15 (`chat.url`, §2.3);
- the line on obscene names (`spec-names.md` §1.7), for `help.character.name.body` — the owner writes it;
- the English text is a working translation, not reviewed.

*Added 2026-12-22:* «🍖 Снага» carries the King's ration (`{ration}`, the row `help.row.ration`, empty without one) and the chance to spare Vigor; «Розвідка»
says a fifth of the finds on worn ground. `HelpTests` pins all three and the 15-minute rest.

*Added 2026-12-25:* «✨ Рівні» carries what an outgrown beast pays (`{outgrown}`, the row `help.row.outgrown`), and every page of «🐾 Звірі» a line that 📖 is the full XP
(`{outgrownNote}`, `help.row.outgrown_note`); both empty while `xpLevelDiff.perLevel` is 0 (`spec-bestiary.md` §17). `HelpTests` pins both states.

*Added 2026-12-29:* every page of «🐾 Звірі» says that the km beside a beast is its home and that it is met deeper too (`{roamingNote}`, `help.row.roaming_note`); empty while
`exploration.json` → `roaming.each` is 0 (`spec-bestiary.md` §18). `HelpTests` pins both states.
