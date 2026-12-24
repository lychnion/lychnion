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
| `assets/packages/` | Knowledge packages `jp.bousai.core`, `jp.outdoor.hiking`, `intl.firstaid.basics` |
| `assets/maps/` | Evacuation sites for the Nishinomiya area |
| `assets/downloads/catalog.json` | The app's own copy of the download catalog |
| `assets/help/app.help.sqlite` | The app's help, built from `help/` by `tool/build_help.py` |

A newer download from the catalog replaces a bundled copy. To refresh the
bundled files, copy the built files from a `lychnion-data` checkout.

To compare answers with the model alone, without any package, run with
`--dart-define=BARE=true`.

## Amounts of drinking water

The small answer models multiply wrongly, so the app does this one sum
itself (`lib/knowledge/water_total.dart`): litres per person per day ×
people × days. Without a number of days it gives the amount per day.

- **The figure** is read from the passages found for the question, never
  built into the app. Write it as 1人1日3リットル or "3 litres per person
  per day", on a line that says it is for drinking. Only a plain amount of
  2 to 5 litres counts. A range, a limit ("up to", 以上), a negation, a
  line or heading about children or soldiers, water for daily use, or two
  different figures give no sum. Sources from another country than the
  user's are not used.
- **People and days** are read by an allow-list
  (`lib/knowledge/water_question.dart`): the app must know every word of
  the question. It knows one number of people, one number of days or
  weeks, words for water, asking, storing and the household, and little
  more. Any other word ("and grandma", "3 groups of", ミルク) means no sum,
  because it could change the amount. So do more than 200 characters, more
  than 1,000 people and more than 31 days. Some plain questions get no sum
  because of this; that is intended.
- **The AI** gets the sum as a fact to repeat. Next to the sum, the app
  leaves out a sentence of the AI's (`lib/knowledge/water_text.dart`) when
  it gives litres, millilitres, gallons or bottles that are wrong for these
  people and days and are not in a source listed under the answer. It also
  leaves out a sentence that says the sources give no amount, unless that
  sentence gives advice. An AI text over 4,000 characters is shown whole.
- **What is stored and sent.** The sum is worked out where an answer is
  shown, so it also appears in saved conversations and in answers from a
  base, and is not part of what a base sends to the app. With an answer
  that has a sum, a saved conversation keeps the user's country (`JP`), to
  know which sources are from abroad. Conversations saved without it show
  no sum. A report includes the sum only when the question is sent too.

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
