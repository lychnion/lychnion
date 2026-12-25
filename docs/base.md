# Base

A base (「ベース」) is a computer with the desktop app that serves everyone
on the same Wi-Fi: in an evacuation shelter, a mountain hut, a school or a
camp. Older notes call it a "shelter" or "shelter computer"; the code
says "base" since 2026-11-19. QR codes say `lychnion://base?…`; older
`lychnion://shelter?…` codes still work.

How to set up and use a base, step by step:
[help/en/05-base.md](../help/en/05-base.md). One page to print for shelter
staff: [help/en/10-base-sheet.md](../help/en/10-base-sheet.md), as PDF in
`assets/help/`. Sharing between phones
without a base: [help/en/06-share-nearby.md](../help/en/06-share-nearby.md).

## What a base serves

Phones with the app and phones without it both get:

- answers to their questions, from the computer's model (faster than most
  phones);
- current information entered on the computer (shelter status, closed
  roads, warnings).

Phones with the app also get the computer's guides, maps and models, so
they can download them there without internet.

Phones do not answer each other's questions: phones are too slow for that.

## Network

- The phones and the computer must be on the same Wi-Fi, and the Wi-Fi
  must let devices reach each other. Many guest and office networks block
  this ("client isolation").
- The safest setup is a Wi-Fi that the shelter controls: the computer's
  own hotspot or a small router. No internet is needed.
- The base listens on port 8642, only on the computer's private
  addresses (10/8, 172.16/12, 192.168/16) on interfaces with a known
  Wi-Fi, hotspot, tethering or wired name: never on a public address,
  mobile data, carrier-grade NAT (100.64/10), or a known VPN or virtual
  machine network (`lib/base/lan_sockets.dart`,
  [#64](https://github.com/lychnion/lychnion/issues/64)). Windows names
  its interfaces in the system's language; English, Japanese
  (イーサネット, ローカル エリア接続), Chinese, French and Spanish names
  are known. An interface with an unknown name is not used: the screen
  then shows no address rather than listening on mobile data, and the
  log says `base_interface_unknown` with the name, so it can be added. It looks at the addresses every
  10 seconds, so a hotspot turned on later works too. The screen lists
  every address it listens on, Wi-Fi and hotspot first; a computer on an
  office LAN as well as the shelter Wi-Fi listens on both. It also
  listens on loopback (`127.0.0.1`, not shown), so the iOS simulator or
  Android emulator on the same computer can use it. Share nearby on a
  phone (port 8643) works the same way.
- The browser page uses plain http on a local address. Chrome shows "not
  secure" in the address bar, but no warning page (checked on a Pixel
  5a).
- The browser page is not signed, so anyone on the Wi-Fi can change it on
  the way. It therefore answers questions but shows no current facts
  (shelter status, warnings), and says at the top that it is not checked.
  Under its QR code the base's screen says the same, where nobody on the
  Wi-Fi can change it: show shelter status and warnings on that screen or
  tell people directly. Phones with the app get facts signed and checked
  (lychnion/lychnion#116; encryption: #109).
- For a plain question about an amount of drinking water, the base does
  not run the model: the page shows the sum the base's app calculated and
  the passage its figure is from
  ([Amounts of drinking water](data-packages.md#amounts-of-drinking-water)).
  A phone with the app works out the sum itself, from the question it
  asked, the passages the base sent and its own region. It has not checked
  those passages, so the sum stands under the same line as any answer of a
  base: the base's name, and the caveat when the app could not check the
  base. The base also sends the sum and the passage as plain text, for
  older apps. When the base is older, the app does not show its AI text
  next to a sum.
- Opening the page by itself when a phone joins the Wi-Fi is planned
  ([#3](https://github.com/lychnion/lychnion/issues/3)).

## Many phones at once

The base has one model, so it answers one question after another, first
come, first served ([#5](https://github.com/lychnion/lychnion/issues/5)).

- **Place in line:** the app and the browser page show how many people are
  ahead (「順番待ち：あと3人」 / "3 people ahead of you") and ask for it
  every 2 seconds. Screen readers say the first place, later changes at
  most every 10 seconds, and when it is this phone's turn.
- **How:** the phone sends a random `ticket` with its question and asks
  `GET /place?ticket=…`; the base answers `{"v": 1, "ahead": 3}`, `0` when
  it is on that question, `null` when the ticket is not in the line. Only
  the address that asked gets a number, and nobody learns who else waits or
  what they asked. The ticket is kept in memory until the answer, never
  logged.
- **Limits:** one question at a time per phone (per address: phones behind
  one hotspot share it), 24 questions in all. More are refused at once, and
  the phone says that the base is busy or answers itself.
- **Leaving:** a phone that closes the connection (Stop in the app, page or
  app closed, disconnected) gives up its place at once. One that is silent
  for 100 seconds (out of the Wi-Fi, or its screen locked) loses it. Nobody waits longer than 10 minutes.
  Whoever loses their place this way is told so.
- **Older apps:** they send no ticket, so they see no place and give up
  after 2 minutes. The base takes them only while fewer than 8 questions
  are ahead, as before. With an older base this app gets a 404 for
  `/place`, shows no place and waits 2 minutes, as before.
- **Browsers:** while the page waits, the base sends a space every 30
  seconds, so that a browser does not end a silent request. An error after
  that comes in the body, as `{"error": …, "status": 503}`.

Measured with 5, 10 and 20 phones:
[shelter-results.md](shelter-results.md#many-phones-at-once-2026-12-25).

Questions asked on the base computer itself are not in this line.

## QR codes

The base shows one QR code at a time, so a camera cannot pick up the
wrong one:

- 「ブラウザで」 / "In the browser": an `http://` address, works on every
  phone.
- 「アプリで」 / "With the app": a `lychnion://base?url=…&name=…&key=…`
  link (with `&s=1` when the base signs its answers) that connects the
  app. The app asks before it connects and remembers the base. Under
  this code the base shows its key's code (`XXXX-XXXX-XXXX`); the phone
  trusts the base's notices only when the user ticks that the code on
  the phone is the same (lychnion/lychnion#63). That trust ends after 30
  days unless the user scans and compares again, and "Remove this base" in
  Settings ends it at once and deletes the base's notices
  ([base-key-design.md](base-key-design.md)).

Older codes (`lychnion://shelter`) still work.

## Code

- `lib/base/`: the server, the data for the browser page, QR codes and
  links.
- `assets/web/base.html`: the browser page.
- To start a base from the command line, see `BASE_SERVER` in
  [dev-flags.md](dev-flags.md#base-and-current-information).

## Results

- [shelter-results.md](shelter-results.md): tests on real phones, speed,
  the Wi-Fi finding, the browser page.
- [facts-results.md](facts-results.md): current information.
