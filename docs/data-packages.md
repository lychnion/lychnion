# Data packages and trust

The app answers only from **knowledge packages**: official pages, cut into
short passages, in one SQLite file each. Maps come as **map areas**. Both
are built, signed and published in
[lychnion/lychnion-data](https://github.com/lychnion/lychnion-data) (see
"How packages are made" there).

How to use downloads, publishers and catalogs in the app:
[help/en/04-downloads.md](../help/en/04-downloads.md) and
[help/en/07-publishers.md](../help/en/07-publishers.md).

## What the app bundles

| Folder | What |
|---|---|
| `assets/packages/` | Knowledge packages `jp.bousai.core`, `jp.bousai.recovery`, `jp.bousai.snow`, `jp.outdoor.hiking`, `intl.firstaid.basics` |
| `assets/maps/` | Evacuation sites for the Nishinomiya area |
| `assets/downloads/catalog.json` | The app's own copy of the download catalog |
| `assets/help/app.help.sqlite` | The app's help, built from `help/` by `tool/build_help.py` |

A download from the catalog replaces a bundled copy, unless the bundled
copy is newer: after an app update its guides count at once, also without
a network. The bundled copy is also used when the download cannot be opened
(damaged on disk, or in a later format than the app reads). The download
stays on disk, and Downloads says that it is not used. To refresh the
bundled files, copy the built files from a `lychnion-data` checkout.

To compare answers with the model alone, without any package, run with
`--dart-define=BARE=true`.

## Amounts of drinking water

The small answer models multiply wrongly, so the app answers this one kind
of question itself (`lib/knowledge/water_total.dart`): litres per person
per day × people × days. Without a number of days it gives the amount per
day. The answer is the sum, then the passage the litres are from, word for
word, and its source. The AI model is not run and no AI text is shown.

- **The figure** is read from the passages found for the question, never
  built into the app. Write it as 1人1日3リットル or "3 litres per person
  per day", on a line of its own that says it is for drinking. The app
  must know every word of that line (目安, 必要, "a guide", "for 3 days" and
  a few more). Any other word, such as a second amount, cooking, "up to",
  "not enough" or 高齢者, means no sum. So does a heading above it, or the line
  just before it, that names children, the elderly, the sick, soldiers and
  the like. Only 2 to 5 litres count.
- **Two different figures give no sum**, also when the app cannot read one
  of them. If any passage found has another amount of drinking water per
  day ("4 to 6 litres", "in summer 4 litres", "at least 4 litres", 2 litres
  for babies), the app does not choose. One kind of passage is left out:
  those from another country than the user's. Otherwise the US Army's
  figure for soldiers, in the first-aid guide, would stop the sum for
  families in Japan. A figure without a word for drinking on its line, in
  the line before or in the heading is not noticed.
- **The passage** shown is the shortest one found that has the figure, so
  give the line about water a passage of its own.
- **The question must ask for an amount.** Either one sentence asks how
  much water ("how much water", "how many litres", どれくらい, 何リットル,
  何本, 量は), or the whole question is a phrase without a verb ("water for
  4 people for 3 days", 4人で3日分の水は). Other sentences may only say who,
  how long and why ("We are 4."), or be polite (教えてください). "Can we drink the water?", "how long",
  いくら (a price) and "how much water do we have" get no sum.
  An amount per day together with a number of days ("per day for 4 people
  for 3 days") gets none either: the app cannot tell which is asked for.
  `test/support/water_questions.dart` has about 250 natural questions with
  a sum and 160 without, and those the app does not read yet. Add to it
  before changing the word lists.
- **People and days** are read by an allow-list too
  (`lib/knowledge/water_question.dart`): one number of people, one number
  of days, weeks or whole days in hours (72 hours), words for water, asking, storing and the household, and
  little more. Any other word ("and grandma", "3 groups of", ミルク) means
  no sum, because it could change the amount. So do more than 200
  characters, more than 1,000 people and more than 31 days. Some plain
  questions get no sum because of this; that is intended.
- **Without a sum** the AI answers as for any other question, and its own
  total can be wrong.
- **What is stored and sent.** The sum is worked out where an answer is
  shown, so it also appears in saved conversations and in answers from a
  base. With such an answer, a saved conversation keeps the user's country
  (`JP`), to know which sources are from abroad. Conversations saved
  without it show the text they were saved with. A report holds the
  line "calculated by the app", the passage and its source. It holds the
  sum, with the people and days, only when the question is sent too.

## Signing and trust

Every guide, map and model has a record signed by its publisher. The app
checks the signature and every file's SHA-256 before it uses a file. So a
file may come from any server, a USB stick, a base or another phone.

- Lychnion's own key is built into the app.
- **Publishers:** a city or a club signs its own guides and maps with its
  own key. People add the publisher with a link or QR code
  (`lychnion://publisher?…`). Removing a publisher deletes its guides and
  maps.
- **Publish your own (desktop):** the app makes a signing key that stays
  on that computer and signs a guide or map file. A computer that is a
  base then serves it to phones.
- **Catalogs:** the app can follow other catalogs. It shows only items
  signed by Lychnion or by a publisher the user added.
- **Headless node:** [`packages/lychnion_node`](../packages/lychnion_node/README.md)
  is one program for a server or a small box. It fills a folder from one
  or more catalogs, keeps it current, and serves it like a base.

The code for records is in `packages/lychnion_format`, and for downloads
in `packages/lychnion_fetch` and `lib/download/`.

The full design, including what is still open (sync between nodes, a
publisher guide): [distribution.md](distribution.md). Version numbers of
data and formats: [versioning.md](versioning.md).
