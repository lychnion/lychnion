# Changelog

All notable changes to the Lychnion app. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); version numbers
follow [docs/versioning.md](docs/versioning.md). Data packages and maps
have their own releases in
[lychnion-data](https://github.com/lychnion/lychnion-data/releases).

## [Unreleased]

Planned as **0.1.0**, the first tagged version. It is a prototype: not in
the App Store or Google Play yet, the data is for testing, and nothing
here should be relied on alone in an emergency. Testers get builds through
Google Play; everyone else builds it as
[docs/development.md](docs/development.md) describes.

### Added

- **Trust in a base ends by itself, and one button removes a base**
  ([#120](https://github.com/lychnion/lychnion/issues/120)). 30 days after
  its code was compared, a base's notices show as unconfirmed until the user
  scans its QR code and compares again; the app reminds them 3 days before.
  "Remove this base" in Settings ends the trust, deletes the notices the base
  signed and disconnects. So a stolen base computer cannot send official
  notices to a phone for ever. The code can no longer be compared in Settings
  without a scan. Base keys still cannot be backed up or revoked
  ([design](docs/base-key-design.md)).
- **Offline answers with sources.** Japanese or English questions are
  answered from installed guides (official pages). Answers cite their
  sources and the app checks the citation numbers; an answer without a
  valid citation is shown with a warning. When a question matches a
  hazard in a guide (for example a tsunami), the answer starts with a
  safety line from an official source: the official text word for word,
  or our translation (not official) when the source is in another
  language, with the official text one tap away. Answer models to
  download: Gemma 4 E2B for phones, E4B for computers. Search with
  EmbeddingGemma 2. All on the device. On Android, Gemma 4 E2B also comes
  as a LiteRT-LM model that answers about twice as fast (Google's engine,
  on the CPU, Android 11 or newer); the app uses it when it is installed,
  unless another answer model was picked, and falls back to the GGUF
  model if it cannot load it. Computers and
  iPhones keep llama.cpp.
- **How much water, multiplied by the app.** For a plain question such as
  "How much water for four people for three days?" the answer is
  "3 L × 4 people × 3 days = 36 L", marked as the app's calculation and as
  a guide value, and below it the guide passage the litres are from. The
  AI is not used for it: the small models gave 12 L (#85). The litres never
  come from a source from abroad, and two different figures give no sum.
  The question must ask for an amount, and the app must know its every
  word: with "and grandma" or "can we drink it?" the AI answers as before,
  and can be wrong.
- **A guide for the weeks after a disaster** comes with the app: damage
  certificate, support money, housing and repair, taxes, loans and fraud,
  from official Japanese pages.
- **A guide for heavy snow and avalanches** comes with the app: cars stuck
  in snow, carbon monoxide, power cuts, frozen pipes, snow blowers, chain
  rules and the signs of an avalanche, from official Japanese pages. Three
  new safety lines: exhaust gas in a car stuck in snow, generators
  indoors, and signs of an avalanche. It is not a warning or a forecast.
- **Heat illness, first aid and carbon monoxide in the disaster guide**
  (data 2026.12.5), from official Japanese pages, also without a network.
  Four new safety lines: heat stroke, carbon monoxide, a person who does
  not respond near something that burns, and a person buried by an
  avalanche. Matching lines of a guide are shown in the order the guide
  stores them, and lines on exhaust gas or carbon monoxide from any
  built-in guide stay above heat stroke. It
  does not replace a doctor's diagnosis or treatment. In the snow guide,
  the line on signs of an avalanche no longer shows for words such as
  "signal" or "design".
- **Three safety lines show for more questions** (data 2026.12.8); no text
  changed. "Call 119 and get an AED" shows for someone who does not respond
  or breathe for many more reasons, for example nearly drowned or dug out of
  snow. "Leave the coast" also shows without the word "earthquake", for
  example for 「津波が来た」, and "search and dig them out" for more ways to
  say that someone is under snow. Words cannot tell every case apart: a line
  can still be missing, show when it is not needed, or stand above one that
  matters more.
- **A safety line for hypothermia** (data 2026.12.7): what to do for someone
  who is dangerously cold, from the Ministry of Health, Labour and Welfare,
  also without a network. The line on calling 119 and an AED now also shows
  for a cold person who does not respond. The words cannot tell every case
  apart: the line can be missing for someone who is cold, or show for
  someone with heat illness who shivers, has cold hands or wears wet clothes.
- **No "cool the body" for a person who is cold.** The safety line on heat
  stroke stays away when the question speaks of snow, a cold place or
  hypothermia, and the AI gets no page on heat illness for it: people with
  severe hypothermia may say they are hot. Where a line tells to wrap the
  person up, the AI gets no such page either, unless the
  question speaks of summer or the sun. A question that names heat
  stroke keeps both. The app knows only certain words, so it cannot catch
  every such question. The other way round, the safety line for
  hypothermia ("wrap up") stays away when the heat stroke line shows,
  or when the question names heat stroke, very hot weather, a fever, sweat or
  cooling. A guide keeps such a line in a table of its own
  (`guarded_alerts`), which older versions of the app do not read.
- **"It was hot down in the valley" no longer hides that someone is cold**
  ([#213](https://github.com/lychnion/lychnion/issues/213)). When a question
  names heat only for the low country, and the person is up on the mountain
  and wet or cold, the heat stroke line stays away. "It's boiling out here"
  now counts as heat, so the line on wrapping up stays away for clammy hands
  on a hot day. Someone who is cold on a day that was hot earlier can still
  get the heat stroke line.
- **Better answers about a person who is cold**
  ([#205](https://github.com/lychnion/lychnion/issues/205)). When the line on
  hypothermia shows, the AI also gets up to two more pages, on hypothermia,
  which the user's own words often did not find. They come on top of the pages
  found, not in place of them, since the cold may not be the only danger. The AI
  no longer gets passages that say in common words to cool a person or move them
  into the shade, whatever the page is about. On the pages about hypothermia and
  frostbite it no longer gets the advice to exercise or to give food or
  drink: it repeated it for people who were limp or did not wake up. So it
  also rarely suggests a warm drink to someone who is awake; the source below
  the answer still does. No pages are added when the question
  mentions heat and has no word for cold, since that line also shows for some
  people with heat stroke.
- **The AI reads the first steps of CPR when someone may not respond.** For
  "my kid drowned in the pool, not breathing" the line on calling 119 and an
  AED showed, but the AI below it said "No answer in the sources". Whenever
  that line shows, the AI now also gets the pages on calling 119 and on
  checking the breathing, which says when to start chest compressions. They
  come on top of the pages found, after those of a danger whose line stands
  higher (tsunami, avalanche, fresh air), also for someone who is awake again,
  a dog or a fallen tree, since no list of words can tell those apart for
  sure. Only a prompt that is too long for the phone can still drop one,
  mostly when many safety lines show at once. When the question does not say
  for sure that someone does not respond now, the AI is asked to write about
  both cases (not with another safety line, nor for a how-to, an animal or a
  thing): what to do if they do not respond, and no compressions if they are
  awake. It gets no page on how to do compressions on top, since the depth
  differs for adults and children and the question does not always say who it
  is about. The guides have no page on choking yet.
- **Tsunami and avalanche come before "wrap up".** When the line on
  hypothermia shows and the question names a tsunami, the line on leaving the
  coast shows too, above it. For someone buried by an avalanche the line on
  digging them out comes before the one on calling 119 and an AED, but after
  the one on fresh air when the question is also about carbon monoxide.
- **"Go back the way you came" is always the last safety line.** Someone who
  is lost and cannot stop shivering, hears thunder or sits in a car with its
  exhaust pipe under snow first reads about that.
- **No pages on warming for a person who is too hot.** When a question names
  heat stroke, brings up its safety line or says it is very hot, the
  AI no longer gets pages on hypothermia or frostbite, nor passages that say
  to warm the person (a page on altitude sickness made it advise blankets).
  Pages on carbon monoxide poisoning stay. A question that also names
  hypothermia or frostbite keeps all pages, and so does one that speaks of
  snow, a cold place or falling into water, unless it names heat stroke. As
  above, the app knows only certain words.
- **"My baby is cold" is rarely searched as a baby with a fever now.**
  Without the search model, the AI first translates an English question into
  Japanese. It took "cold" for an illness or even for hot, and "hot" for
  good-looking. For a question with these words it is now told that they may
  be about how warm a person is. This makes the mistake rare, not impossible.
- **Guides and maps published on this computer keep their area** (the
  places they are for), so that Downloads can rank them by it.
- **Place in line at a base.** While a base answers others first, the app
  and the browser page show how many people are ahead. In the app, Stop
  gives up the place.
- **Offline maps** for three areas to download: Nishinomiya, Kushimoto
  and central Tokyo. Evacuation sites per hazard, tsunami inundation areas
  by depth (not for Tokyo: the national data has none there), and
  walking routes; tsunami routes keep to higher ground. The evacuation
  sites for Nishinomiya come with the app. The nearest site is on Home.
- **Home, Ask and Map tabs.** Saved conversations, first steps, a guided
  tour, and a first-start notice on what the app can and cannot do.
- **Downloads.** Models, guides and maps from catalogs of signed package
  records, with resume, SHA-256 checks, several mirrors, updates and
  filters. Each item shows its area; the user's region (detected offline
  or picked in Settings) comes first.
- **Base (ベース).** A computer with the desktop app answers phones on the
  same Wi-Fi, shows current information (shelter status, closed roads,
  warnings) and passes on guides, maps and models. Phones connect by QR
  code or find the base on the Wi-Fi; phones without the app use a web
  page.
- **Base setup sheet for shelter staff.** One page, in Japanese and
  English, for people who have never seen Lychnion: what to prepare, how
  to start a base, what to tell people, and what to check when phones
  cannot connect. In Settings → "Base", offline; a computer can save it
  as a PDF to print (#152).
- **Phone to phone.** Share downloads with a phone nearby on the same
  Wi-Fi or a phone's hotspot, without internet.
- **USB stick (desktop).** The desktop app copies downloads to and from a
  USB stick. Phones cannot read a stick yet.
- **Short internet windows.** Catalogs refresh when a connection comes
  back and every 30 minutes. A computer with the desktop app can keep
  every guide and map current for the phones nearby.
- **Publishers and catalogs.** A city or a club can sign and publish its
  own guides and maps; people add the publisher by link or QR code and
  can follow its catalog. The desktop app can make its own key and
  publish.
- **Which items may be passed on.** Every format 1 package record is free
  to share. Restricted items (paid, encrypted or not to be passed on), if
  they ever come, use a new record format, which older apps skip. Emergency
  packages and safety lines are never restricted
  ([docs/distribution.md](docs/distribution.md#which-items-may-be-passed-on),
  #122).
- **Back up, replace and revoke a publisher key** (desktop,
  [#41](https://github.com/lychnion/lychnion/issues/41)). A backup file
  protected by a passphrase, and restore from it. Replacing a key: the old
  key signs the new one, and phones that trust the old key accept the new
  one. Revoking a stolen key: phones stop using it and what it signed, and
  add the publisher's new link. Phones learn of both from catalogs, USB
  sticks, a base and phones nearby, also offline; the headless node
  passes them on.
- **Headless node** (`packages/lychnion_node`): serves, mirrors and keeps
  catalogs current on a server.
- **Guide files** (`packages/lychnion_guide`): the tables, writing a guide
  and checking that the app can open it, shared with lychnion-studio. The
  desktop app runs the same check before it signs a guide.
- **Help inside the app**, in Japanese and English, readable and
  searchable without the AI; the AI also answers questions about the app.
- **Report an answer.** "Report this answer" under each answer sends it to
  the maintainers without leaving the app. The user sees everything
  first; the question goes along only when they include it. No name,
  contact details or ID. Reports pass through a small relay
  ([services/report](services/report/README.md)) that emails them and
  stores nothing. Settings links to the
  [privacy policy](https://lychnion.com/privacy/).
- **Reporting harmful content.** The help says how to remove a publisher,
  how to stop using a base, and how to report a harmful publisher, guide
  or QR code: with a public form in Japanese and English, or by email.
  Warnings are on [lychnion.com/warnings](https://lychnion.com/warnings/),
  not in the app. What happens after a report:
  [docs/abuse-response.md](docs/abuse-response.md) (#124).
- **Settings and About:** language, region, mobile data, sharing on the
  local network, app and data versions.
- Signed Android release builds (`tool/build_release.sh`).
- CI (format, analyze, test) and Dependabot.

### Changed

- **Newer AI engines** (flutter_edge_ai 2.9.3, with newer versions of
  llama.cpp and LiteRT-LM). The models already on a phone stay in use.
  Measured on a Mac and in the Android emulator, not on a phone yet
  ([docs/device-results.md](docs/device-results.md)).
- **The map is drawn by another library** (flutter_map_vector_tiles, with
  flutter_map 8), because the one used before is discontinued
  ([#34](https://github.com/lychnion/lychnion/issues/34)). The map files stay
  the same. The app no longer writes map images to disk and deletes the ones
  that earlier versions left.
- **Tsunami areas show again after another hazard.** Choosing tsunami, then
  another hazard, then tsunami again broke the map.
- **A newer built-in guide is used instead of an older download.** After an
  app update that brings a newer version of a built-in guide, Ask uses it at
  once, also without a network, so corrected safety lines reach people who
  had downloaded an older version. Before, the download was used until it was
  updated in Downloads. The download stays on the device; Downloads says that
  it is not used, and Settings shows the version in use.
- **The built-in guide is used when its download cannot be opened** (the file
  is damaged, or in a later format than this app reads). Before, that guide
  and its official safety lines were missing from Ask, and Downloads did not
  say so. The download stays on the device; Downloads says that it is not
  used, and Settings shows the version in use.
- Search gives the model the rest of a guide's section when fewer
  passages than it reads (4) pass the relevance cut-off: the Japanese question about
  carbon monoxide in a tent found only the prevention passage, now also
  the symptoms and what to do (#85).
- Search compares an English question with a passage's English text when
  the guide ships vectors for it (`<model>@en`, from
  [lychnion-data](https://github.com/lychnion/lychnion-data)), and across
  languages otherwise, as before (also for a guide without them next to
  one with them). The bundled guides have them
  (data 2026.11.10), so "water for four people for three days" in English
  now finds its source (#85).
- A base builds and fits its catalog again only when what is installed
  or the key statements changed, instead of for every phone that asks
  (about 6 ms each time for a catalog near 2 MB). It still reads the
  install records for each request (#59).
- New name and brand: Lychnion (リクニオン). IDs are `com.lychnion.app`
  and `lychnion://`.
- Base QR codes say `lychnion://base?…` (was `lychnion://shelter?…`,
  still read). A base's default name is "Lychnion base".
- Licence: GNU AGPL 3.0 with an app store exception. Versions up to
  commit `064f50a` were published under Apache 2.0.
- Built with Flutter 3.50 (Dart 3.14). Material and Cupertino widgets
  now come from the `material_ui` and `cupertino_ui` packages. sqlite3
  3.9 and newer native build tools.
- The data tools moved to
  [lychnion-data](https://github.com/lychnion/lychnion-data). Bundled
  data is from its release 2026.12.8. Release 2026.12.1 corrected two
  English safety lines of the disaster guide: tsunami ("see or hear a tsunami warning or
  a similar alert", "warnings and advisories may come too late") and bears
  ("move quietly and slowly", not "move away").
- The map drags smoothly on slow phones: shapes are drawn once per tile
  as images, only the labels are drawn as vectors. On a Pixel 5a, dragging
  at zoom 15 went from about 12 to 55-58 frames per second. Lines look a
  little softer on high-density screens.

### Security

- Key scopes (#125): a key may sign only what its scope allows (`data`,
  `models`, `safety-lines`, `attestations`, `keys`); a key granted only
  `data` cannot ship a model, official safety lines or attestations, and
  a Lychnion download signed by such a key never replaces a bundled
  package's safety lines. Only the current root (the newest key of a
  root's chain) grants, never `keys`, and revokes granted keys; roots
  only revoke themselves or are replaced. After a root rotation the new
  root grants the everyday keys again. The root's statements are kept
  first by phones, sticks, bases and nodes, and never crowded out; a
  phone takes at most 100 grants, 100 revocations and 200 rotations
  from each publisher's roots (grants and revocations counted apart),
  and keeps revocations (by a key itself, and a root's of a granted key)
  and theft proofs in a budget nothing else uses, so another publisher's
  root cannot push them out. Half of that budget is kept for the built-in
  publishers: added publishers' revocations and theft proofs together
  use at most the other half, and a theft proof that arrives in one download is kept whole or not at all.
  Built-in keys keep every scope for now; delegating `keys` returns
  with more than one signature (#118 stage 2).
- Held-back updates show (#117). Downloads says when a publisher's
  signed status names a newer version than the one a stick, base or
  download source offers ("a newer version exists, but it is not
  available here yet"), and when the device last heard from Lychnion;
  after 30 days without news it says gently that the data may be out of
  date. Key revocations and taken-back attestations travel inside the
  status, so a carrier that passes it on passes them on too. Never a
  block: old data keeps working. Shown once Lychnion's data releases
  carry a status.
- Publishers Lychnion checked are labelled "Checked by Lychnion", under
  the name Lychnion checked, in the publishers screen, the add dialog and
  Downloads; others are "Added by you · not checked by Lychnion". A link
  whose name looks like a public body or like a checked publisher, or
  that has another key than the checked one, is warned about in red, and
  Add works only after ticking "I compared the code". Answers say under
  a passage who signed its guide when that is not Lychnion ("via “Aoba
  Club” · not checked by Lychnion"; in red when its key is no longer
  trusted), also for a base's answers (as the base says) and on the
  base's web page. Labels only: a
  publisher never needs Lychnion's check, and nothing is refused. How
  Lychnion checks: [docs/attestations.md](docs/attestations.md) (#119).
- The base's browser page (for phones without the app) no longer shows
  current facts such as shelter status or warnings: it is plain http and
  not signed, so anyone on the Wi-Fi could change them on the way. It now
  says at the top that it is not checked, and the base's screen says so
  next to the page's QR code. Facts stay on the base's screen and in the
  app, which checks them (#116).
- One device on the base Wi-Fi can no longer take all of the base's
  connections: at most 24 come from one address (#36).
- Publishing your own: the app no longer tells you to keep a copy of the
  unencrypted key file; it points to "Save a key backup" instead.
  Passphrases are normalised (Unicode NFKC), so a Japanese passphrase
  typed on another system still opens the backup (older backups still
  open). Restoring a backup asks first, with the key id and the date the
  backup was made, and Replace is refused for a key that was replaced
  already, which would make phones drop the publisher; this works also
  before your first publish and when the list of key statements is full
  (if even its reserve is used up, the key change says so). The app
  warns before the 50th replacement, the most phones take. A stick, a
  base or a node now says when key statements did not fit in its
  catalog (#59).
- A key statement whose key or signature is written another way
  (base64 padding, the other alphabet) is refused, so one statement can
  no longer count many times against the limits. When not all
  statements fit (a catalog, stick or base), revocations and theft
  proofs are kept first, then each chain of replacements from its first
  key. A phone reads back every revocation it kept past its 1000-statement
  limit (also one stored with its signature spelled the old way), and
  keeps a theft proof whose two halves arrive together also when the list
  is full, for a key it trusted before (#59).
- A catalog with a deeply nested entry in its `keys` list can no longer
  crash the reader with a stack overflow; on the headless node it could
  end the whole pull, for every source. Such entries are now skipped,
  and a record with a nested id costs only that record, not the whole
  catalog (#78).
- A hazard question that also has an app word in it (for example
  「ベースキャンプ」, 「共有」 or "offline") is no longer answered from the
  app's help without its safety line: hazards are matched first, and the
  help answers only when none matches (#77). A question about the app
  that also names a hazard (「津波のガイドをダウンロード」) now gets the
  safety line and the guides instead of the help.
- A record whose id or file name ends in a dot or is a Windows device
  name (`NUL`, `con.sqlite`) is refused, as is one with two file names
  that differ only in case: such a name could reach another publisher's
  file on Windows, or by case on macOS and Windows (#76).
- The headless node no longer forgets a version when no version of a
  record is complete (a file deleted by hand and a failed fetch): the
  record is set aside with its files instead of dropped, so a later pull
  does not accept an older signed version (#75).
- The headless node no longer sends requests to its own machine or
  network from an internet catalog through `::`, multicast, special
  ranges or an IPv4 address carried in IPv6 (NAT64, 6to4), and an
  internet catalog may not redirect it there either (#74).
- A base or a phone nearby at a 100.64/10 address (some hotspots), or at
  a plain name without a dot, can no longer redirect downloads to another
  host. The download guard and base discovery now share one definition of
  the local network (#73). A followed catalog at a plain name (for
  example `http://intranet/`) counts as local too, so its files must be
  served from that same host.
- A fact dated more than 30 minutes in the future, living longer than 3
  days, or expiring more than 3 days from now is refused and never
  current. Before, one fact dated 2099 won its topic for years, and a
  "cleared" one hid it. A fact dated a little ahead (clocks differ) is
  accepted, but until its time comes it loses to every report that is
  not; one that only looks ahead after the device's clock was set back
  is hidden, not deleted. A device whose clock is more than 30 minutes
  behind refuses fresh facts, so set the clock on phones without network
  time (#70).
- Only confirmed facts change the suggested evacuation site and the
  walking route. A resident report, or an "official" fact whose
  signature does not check out (anyone on a base's Wi-Fi can send one),
  is still shown with its "unconfirmed" label, but no longer makes the
  app steer away from a shelter, route around a road or switch to a
  warning's hazard (#69).
- The AI model never answers alone. When the guides or the search model
  fail to load after the model is up, the question bar turns off (unless
  a base answers) and the screen says the guides could not be loaded;
  before, the model answered by itself, with no sources and no safety
  line (#65). A reload (after a download, or a publisher removed) drops
  the guides loaded before, so a failed reload does not go on answering
  from the old set; questions asked meanwhile get the explanation when
  nothing can answer them.
- Release builds no longer write questions, answers, the sources that
  matched or the region to the system log (logcat on Android), and log
  errors only by their type; timings are still logged. The `LOG_ANSWERS`
  define (and `ASK`, `AUTO_BENCH`, which the eval reads) logs them in a
  release build for development (#71).
- A base address must be on the local network: a private IPv4 address,
  a link-local or private IPv6 address, a `.local` name, or loopback
  (debug builds and desktops only), on a port from 1 to 65535. A link or
  a typed address naming an internet host is refused, so a web page can
  no longer send a phone's questions to a server on the internet; a base
  saved that way by an older build is forgotten. The privacy help now
  says that questions go to a connected base (#72).
- Only Lychnion publishes models. A publisher the user added can bring
  guides and maps, but its model records are refused in catalogs, on USB
  sticks, from bases and by nodes when they pull, and a model of theirs
  installed by an older build is never loaded or picked as the chat or
  search model. A model's file is parsed by native code and its text is
  what answers (#67). Such an older install is not listed in Downloads;
  removing that publisher in Settings → Publishers deletes it and frees
  the space.
- Lychnion's ids and file names are reserved even before they are
  installed: the bundled packages, the bundled catalog and Lychnion's
  items in every catalog of Lychnion's the app has checked. An added
  publisher can no longer install a package, map or model under one of
  them, from a USB stick, a followed catalog or a base. A copy installed
  that way before is not used; Lychnion's own update replaces it,
  whatever version the copy claims, and removes the copy's files that no
  other item lists (#68). Deleting an item never removes a file another
  installed item lists. The headless node does not reserve ids yet.
- Only packages signed by Lychnion supply the fixed official safety line
  above an answer. A package from a publisher the user added is still
  searched and quoted with its source, but its safety lines are left out.
  A copy of a built-in Lychnion package installed from an added
  publisher is not used: the app answers from Lychnion's own. An empty
  trigger word no longer matches every question (#66).
- The base and Share nearby listen only on the device's private
  addresses on interfaces with a known Wi-Fi, hotspot, tethering or
  wired name, the addresses the screen shows, and follow them as the
  network changes. Before, they listened on every interface: a desktop
  base on its upstream network or the internet, a sharing phone on
  mobile data (#64). A computer on two private networks still listens on
  both.
- The app installs only package records signed by Lychnion or by a
  publisher the user added, checks every file's size and SHA-256, and
  never installs an older version.
- Facts from a base are trusted only after the user compared the base's
  code with its screen. A `lychnion://base` link, which a web page or a
  message can open too, only connects and pins the key; before, one tap
  on any such link made the base's facts official (#63). Settings lists
  the trusted bases with their codes and can remove them; the name from
  a link is cleaned and capped like publisher names. Answers from a base
  whose code was not compared carry the "not checked" note. Bases trusted
  before this version stay trusted: check the list in Settings → "Base".
- A base limits what each phone can send and how long it may hold a
  connection, and its errors don't show file paths. Phones limit what
  they accept from a base.
- An answer from a base that was not connected by its QR code says so.
- Base answers are signed. A phone that scanned the base's QR code sends
  a new random value with each question, and the base signs its answer
  together with it and the question as received. The phone refuses an
  answer that was changed, signed by another key, sent before, or made
  for a changed question, and answers itself. An answer from an older
  base without a signature says so; once a base has signed, the phone
  refuses unsigned answers from it. The QR code of a base that signs
  says so, so the phone refuses unsigned answers from the first one.
  When the phone refuses a base's answer, its own answer says so. The
  page for phones without the app stays unsigned.
- A phone keeps at most 5,000 facts and drops expired ones.
- A base stops an answer when the phone that asked has left.
- From a base or a phone nearby, the app downloads only files on that
  device, never from other addresses its catalog names or redirects to.

### Formats

Catalog `format: 2` (with optional `keys`, `attestations` and `status`
lists), signed record `format: 1`, key statement `format: 1`, attestation
`format: 1`, publisher status `format: 1`, key backup `format: 1`, base
protocol `v: 1`. Older builds ignore `keys`:
they do not accept a replacement key or honour a revocation. They also
ignore `attestations` (Lychnion's labels for official publishers, #119).
The app keeps attestations in `downloads/attestations.json` (`format: 1`) and
passes them on with sticks and a base's catalog; a node keeps those of
every source it pulls and passes them on. A source in a base's answer
may carry a `label` (who signed its guide, as the base labels it);
older phones ignore it.
A publisher status (#117) says what is newest from a publisher: its
items' newest versions, its key statements and, for Lychnion, the
attestations it took back. It travels in a catalog's `status` list. The
app keeps the newest of each publisher in `downloads/status.json`
(`format: 1`) and passes them on with sticks and a base's catalog; a
node keeps those of every source. Older builds ignore `status`.
Key statements may be `grant`s, and a `revoke` may carry `by`; records
may carry a `signatures` list (#125). Older builds ignore grants and
revocations `by` another key, and check only `key` and `signature`: a
key the root revoked stays trusted there until they update, and records
signed only by a granted key are refused there. An older build that
rewrites its stored statements leaves grants and such revocations out.
Lychnion's packages with safety lines must be signed by a key holding
`safety-lines`: a download of a bundled package signed otherwise is not
used (Downloads says so on that item), and the bundled copy answers.

### Known gaps

- Sync between nodes is not finished (distribution step 5), and there is
  no publisher guide or package studio yet (step 6).
- Help links on each screen
  ([#9](https://github.com/lychnion/lychnion/issues/9)).
- Opening the base page by itself on a shelter Wi-Fi
  ([#3](https://github.com/lychnion/lychnion/issues/3)), several phones
  at one base ([#5](https://github.com/lychnion/lychnion/issues/5)),
  Android Nearby ([#6](https://github.com/lychnion/lychnion/issues/6)).
- On phones without a fast GPU, answers are slow (Pixel 5a: about 48 s).
- Questions and answers on the base Wi-Fi are not encrypted
  ([#109](https://github.com/lychnion/lychnion/issues/109)). A base found
  on the Wi-Fi without its QR code is shown as not checked until its code
  is compared. A base tells phones apart by address only, so phones
  behind one hotspot share its limits (one question at a time, 24
  connections).

[Unreleased]: https://github.com/lychnion/lychnion/commits/main
