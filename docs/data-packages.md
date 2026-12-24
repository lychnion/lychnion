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
  per day", on a line that says it is for drinking. A range ("2 to 3
  litres"), water for daily use, or two guides with different figures give
  no sum. Sources from another country than the user's are not used.
- **People and days** are read from the question. The app shows no sum
  when they are not clear: no number of people, adults and children,
  "4 or 5 people", months, more than 1,000 people or 31 days, or water for
  something else than drinking at home or in a shelter.
- **The AI** gets the sum as a fact to repeat. A sentence of its answer
  with litres that are neither in the question, a local passage nor the
  sum is not shown; nor is one with another number of bottles, or one
  that says the sources give no amount.
- **Nothing is stored or sent for it.** The sum is worked out where an
  answer is shown, so it also appears in saved conversations and in
  answers from a base.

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
