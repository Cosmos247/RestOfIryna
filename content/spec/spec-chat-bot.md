# The chat bot — a second bot for the players' group (2026-12-22)

**Status: BUILT 2026-12-22 and LIVE since 19:28 that evening** as `@pysar_artanii_bot` (pm2 `ArtaniaChat` on the Hetzner server; the game
restarted 19:27 with `CreateTavernRecords` and `CreateChatCards`). `/card` as an answer (§3.2) since 19:41; the names, the greeting (the
general topic) and the market (topic 8032) (§3.4, §3.6–3.7) since 19:46, when the group's number went into the server's `.env`. The ten
greetings (§3.6), the card's falls and the word «картка» (§3.2), and the thanks (§3.8) are built 2026-12-25 and **LIVE since 2026-12-26 00:13**. Updates and phrases (§3.3, §3.5) are not built; §4 is open.

## 1. What was asked

The owner, 2026-12-22: the players' group has topics (Спілкування · Базар · Баги та пропозиції · Оновлення у грі); he wants a bot there
that answers commands, publishes the game's updates and has various fun things for the players.

## 2. Answered (the owner, 2026-12-22, one quiz)

1. **A separate bot**, with its own token — picked over the game's `@artania_gamebot`.
2. **Updates**: «може новий бот просто пересилатиме інформацію про оновлення з гри?» — the new bot carries them over from the game.
3. **Commands**: the player's card, by the owner's own sample (§3.2). The ratings, `/day` and `/bug` were offered and not picked.
4. **Fun**: «можливо видавати звання за щось або реагувати на якісь окремі фрази» — titles and reactions to phrases.

## 3. How it works (proposed)

### 3.1 Where it lives
**A program of its own** (the owner, 2026-12-22: «щоб він не був в одній збірці»): the `ArtaniaChat` product in `ChatBot/`, a second pm2
app, a token of its own (`CHAT_BOT_TOKEN`; the game's is refused). Building it does not touch the game's binary. Shared with the game:
`ROIContent` (the card's drawing, the commands), `ROITelegram` (the HTTP client, the watchdog, `.env`), `Localizations/`, `arena.json`.
It reads ONE thing from the database, the view `chat_cards` (`CreateChatCards`; its current text in `AddForestFalls`), through a role that may read nothing else
(`CHAT_DB_USER` / `CHAT_DB_PASSWORD`, no fallback to the game's role). It writes one table, `chat_thanks` (§3.8). The view holds the level board's rule for the
place: change `LevelStanding` and the view changes with it, in a migration. Postgres refuses to drop or retype a column the view reads:
such a migration drops the view first and creates it again. A column ADDED at the end needs neither: `CREATE OR REPLACE VIEW` takes it and keeps the GRANT.
**The game restarts first, the chat bot second**: the bot reads a new column by name, and before the migration every card would fail.
**`@artania_gamebot` must never be added to the group**: its dispatcher does not tell a group from a
private chat, so a command there would run as a move in the game, and with the open door it would admit a stranger.

### 3.2 The card
The owner's sample. What the database holds today (read from the models, 2026-12-22):

| Line | Source | Stored today |
|---|---|---|
| nickname, class, level | `users` | yes |
| estate's name and level | `users.estate_name`, `estate_level` | yes |
| guild | `users.guild_id` → `guilds` | yes |
| deepest walk | `users.deepest_km` | yes |
| falls in the forest | `users.forest_falls` | since `AddForestFalls` (2026-12-26 00:13); everyone starts from 0 |
| honor and league | `arena_profiles.honor`, `arena.json` → `leagues` | yes, once the player has opened the arena |
| place in the rating | the level board's rule (level, then XP) | computed |
| darts and dice: wins, streak, silver won and lost | `tavern_records` | since this build; everyone starts from 0 |

**Silver won and lost** (the owner, 2026-12-22: «я б ще додав інформацію хто скільки виграв чи програв»): one line under the two games, both
games together, net of the stake («🪙 Виграно: 450 · програно: 300»). Each game's own sums and the lost rounds are stored too. Read as the
card's line; a list of all players was not asked about.

**Thanks** («🤝 Подяк: 12», under the falls): §3.8.

**Falls in the forest** (the owner, 2026-12-25: «рахувати скільки разів послизнувся гравець»; the line picked of four): «🦵 Падінь у лісі: 27», under the
deepest walk. The game's trip, whichever words it wears: the ice in winter, the root the rest of the year; on foot and on the 🏕 run alike, counted
as it happens, so a death after it takes nothing back. The walks before the build left no count behind. Offered and not picked: two joking
lines, a count of the ice alone.

**What the build decided, to be confirmed by the owner:** the command is `/card`; «серія» is the BEST streak (the running one is stored
too, so the other choice is one line); a tie touches no streak; a woman's title is «Картка намісниці» (his sample said «намісника» — the
gendered-noun rule); a player never at the arena shows the honor it opens with; the card is Ukrainian for everyone. The player is found by
the Telegram id. A command older than ten minutes (the bot was stopped) is not answered.

**The word «картка»** (the owner, 2026-12-25: «нашу наявну команду не змінювати, а просто додати ще слово»; LIVE since 2026-12-26 00:13): the same as `/card`, an answer to
a player's message included, when it is the whole message in any case of letters. It is there because Telegram's own apps put «@pysar_artanii_bot» after a command
picked from the list in a group, and no setting takes that away. Offered and not picked: deleting the command after the answer, taking it out of the list, a
button under the card. The bot hears the word because it is an administrator.

**Another player's card** (the owner, 2026-12-22): `/card` as an answer to a player's message shows that player's card, the silver won and
lost with it; anybody may ask. An answer to a bot's message shows one's own. In a topic Telegram marks every plain message as an answer
to the one that opened the topic — `ChatBotDispatcher.answered(by:)` tells the two apart.

### 3.3 Updates
Telegram does not let one bot read another bot's private messages, so nothing can be literally forwarded. Instead a confirmed `/news`
also leaves its post in a table, and the chat bot publishes it into the topic. Needs a change in the game and one restart.

### 3.4 Names beside the players (`NameTags`)
The owner, 2026-12-22: «може хай змінить всі позначки учасників чату на справжні імена у грі?» Telegram's member tag
(`setChatMemberTag`): one a member, at most 16 characters, no emoji, never on an administrator, and the bot must be an administrator with
the right to manage tags. So the name holds the only tag, and a title (not built) can live only in the card and in a message.
- A sweep over every registered player at boot and hourly (a rename or a new registration lands within the hour); a join is tagged at once.
- `ChatTag`: the edge emoji off, a long name loses whole words, a long single word is cut.
- **No way to hide the name, and none is offered** (the owner, 2026-12-22: «ми не будемо давати можливість ховати імʼя»). `/hidename` and
  `/showname` were built the same day and removed on that word; do not bring them back unasked.
- A tag a player set by hand is replaced; somebody who does not play is not touched. Nothing is stored: Telegram says what a member wears.

### 3.5 Phrases
A list of phrase → answers in data. The bot must see every message of the group (privacy mode off in @BotFather, or administrator). It
stores no messages. One answer per topic in a set time, so it does not flood; silent in Базар and Оновлення.

### 3.6 The greeting
Only in the group of `CHAT_GROUP_ID`; in the topic of `CHAT_WELCOME_TOPIC`, or the general one. The newcomer's Telegram name, and no
command in the text (the owner, 2026-12-22, when one text served everybody).

**Ten texts, chosen by the circumstances** (the owner, 2026-12-25: picked from fifteen; `ChatGreeting`, `Greeter`):

| When | Text |
|---|---|
| anybody | 👋 Вітаємо в чаті Артанії, **Олег**! Тут гомонять намісники: радяться, торгуються й хизуються здобиччю. |
| anybody | 📜 Писар вмочує перо й виводить новий рядок: «**Олег**». Вітаємо в чаті Артанії! Питайте сміливо, тут люблять давати поради. |
| anybody | 🏰 Варта біля брами киває: «Проходьте, **Олег**, тут свої». Вітаємо в чаті Артанії! |
| plays, up to level 5 | 🌱 Вітаємо, **Олег**! Про маєток «Вербівка» тут уже чули. Перші дні в Артанії найважчі, тож питайте: підкажемо. |
| plays, from level 15 | ⚔️ Розступіться, намісники: **Олег**, рівень 17! Вітаємо в чаті, тут є з ким помірятися походами. |
| plays, has been past km 25 | 🌲 **Олег** знає ліс аж до 34 км. Вітаємо в чаті! Такі розповіді тут слухають до ранку. |
| 23:00–4:59 Kyiv | 🌙 Столиця спить, а брама чату відчинена. Вітаємо, **Олег**! Хтось із намісників точно ще сидить біля вогню. |
| 5:00–8:59 Kyiv | 🌅 Півні ще не докричали, а в чаті вже нове ім'я. Доброго ранку, **Олег**! |
| several within 10 seconds | 👥 Біля брами одразу кілька нових облич: **Олег**, **Ірина**, **Тарас**. Вітаємо в чаті Артанії! |
| the group's every 50th member | 🎉 Заходить **Олег**, і нас у чаті вже 100! Вітаємо! |

- **The order**: several people → the round number → the player → the hour → anybody. A text just said gives way to the next circumstance, so
  none comes twice in a row (several people have the one text; the last text is forgotten at a restart).
- **The bounds are the build's own, not asked**: levels 5 and 15, km 25, the hours, every 50th, the 10 seconds a newcomer waits for others,
  ten names a message. Telegram's count holds the bots too.
- Asked and not answered, so not built: the game's nickname in place of the Telegram name; a line with the game's address for somebody who
  does not play. Offered and not picked: the innkeeper's and the fire's texts, a guild's, the Christmas one, the one for a member who added them.
- Whether somebody has been here before is not known: a join does not say it, and the bot stores nothing.

### 3.7 The market topic (`MarketRules`, `MarketWatch`)
The owner's rules for «Базар» (2026-12-22): on topic only, one post = a tag (#куплю, #продам, #обмін), the goods, the amount and the price;
no spam; bargaining in private; honesty. **What the bot holds is one thing**
(the owner, the same evening: «в базарі бот має тільки видаляти дописи без хештегів даючи підказку, чому видалено»):
- a post without one of the three tags is deleted — replies, stickers and commands too — and a notice naming the player says why; the
  notice is deleted after 30 seconds, and a player has one at a time;
- never touched: administrators, posts made while the bot was not running, edits, the photos of a tagged album;
- nothing else happens there: no command is answered, an administrator's `/card` neither. The 12-hour repeat and the word about an amount
  and a price were built and removed on that word; real money is not looked for. Do not bring them back unasked.

Needs the right to delete messages and `CHAT_MARKET_TOPIC`; without the number nothing is ever deleted.

### 3.8 Thanks (`ChatThanks`, `ThanksBook`)
The owner, 2026-12-25, from the second list of ideas; built that day, LIVE since 2026-12-26 00:13. Somebody answers a player's message with a thanks — or tags them in it — and the player gets one:
«🤝 **Мур**: +1 подяка · тепер 12» — under the message that earned it, so Telegram tells its author. At 10, 25, 50, 100 and every hundred after:
«🎉 **Мур**: +1 подяка · уже 25!» The name is the game's nickname, as on the card, which shows them all: «🤝 Подяк: 12».

- **The words** are the chat's own. The owner exported the talk topic (07.09 → 25.12, 12,418 messages; the copy was deleted, nothing of it kept): 200 thanks, 109
  of them as an answer. «дякую» 161, «дякуємо» 21, «дяка» 9, «дяк» 5, «мерсі» 2, «спасіба» and «пасібачкі» 1 each; «спасибі», «спс», «дякс» never — the first two count
  all the same. «Вдячні» does not count (a request, mostly); «ні, дякую» does not either.
- **A tag counts too** (the owner, 2026-12-26: «якщо я хочу подякувати новачку, тегнувши його»; one tag, picked over up to three; LIVE since 2026-12-29 22:05): «@mur дякую за залізо!» gives
  one to whoever is tagged, and the line stands under the thanks. The first tag alone; an answer comes before a tag, so a message never counts twice; the deed is the thanks
  itself. The thanks has to stand in the tag's own LINE (the build's rule: in the export a question opened with a name and ended in «Дякую.»). Telegram gives a bot the name and
  no account, so `Usernames` learns whose is whose from the names' sweep and from everybody who writes; for a minute or two after a restart a tag may go unheard.
- **Otherwise only an answer** (`answered(by:)`): without either the bot would have to guess whom. Guessing by who had just answered was tried on the export and was wrong about
  half the time.
- **Reactions do not count** (the owner). ❤️ and 🤝 are given to answers as often as the word.
- **One good deed, one thanks from each** (the owner, the same evening, in place of the daily limits he had first agreed to: several people may thank for one deed, one person
  may not shower another for it, and a second deed the same day counts again). A deed is a MESSAGE: one person thanks for it once, any number of people may. Help often takes
  several messages, so the same two people also wait **an hour** between thanks — the build's number, read off the export: two thanks of one pair stood 0–27 minutes apart, or 93
  and more. There is no limit a day.
- Both have to play. Not oneself, not a bot, not in «Базар», not outside the players' group. What does not count is passed over in silence.
- **No reward and no minus**: either would be the start of trading in them.
- **They outlive a wipe**: keyed by Telegram account, `chat_thanks` in `WipeForRebalance.preserved`. Everybody starts from 0.
- The name: «карма», «добре слово», «шана» and others were offered; the owner: «просто подяк».

## 4. Open
- Which post of `/news` reaches the topic: every one, or asked each time.
- The titles, what earns them and where they show (the tag holds the name).
- The phrases and their answers.
- The streak on the tavern lines: built as the best one, not confirmed.

## 5. Turning it on
1. The owner: a new bot in @BotFather, added to the group as an administrator with TWO rights:
   managing the members' tags (the names) and deleting messages (the market).
2. The game: push, pull, build, `pm2 restart ROI` — `CreateTavernRecords` and `CreateChatCards` run, the counting starts.
3. The role, as the Postgres admin in `ArtaniaDB`:
   `CREATE ROLE artania_chat LOGIN PASSWORD '…'; GRANT SELECT ON chat_cards TO artania_chat;`
   (a migration that re-creates the view must grant again).
4. The server's `.env`: `CHAT_BOT_TOKEN` (pasted by the owner, never into a chat), `CHAT_DB_USER`, `CHAT_DB_PASSWORD`, `CHAT_GROUP_ID` and,
   if wanted, `CHAT_WELCOME_TOPIC` and `CHAT_MARKET_TOPIC` — while any is unset, the bot logs the group and the topic of every command.
   `CreateChatThanks` gives the role `artania_chat` its right to `chat_thanks` by itself; a role of another name is given `SELECT, INSERT` on it by hand.
5. `swift build --product ArtaniaChat`, then a second pm2 app over `.build/debug/ArtaniaChat` with the same `ROI_PROJECT_PATH`.
Every start is the owner's word, like the game's.
