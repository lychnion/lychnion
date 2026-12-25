# Shelter computer over local Wi-Fi

> **Name:** since 2026-11-18 the app calls the shelter computer a
> 「ベース」 / "base", because it also fits huts, schools and camps.
> Code and this note keep "shelter".

Date: 2026-11-05. The desktop app answers phones on the local network, so
slow or older phones get fast answers from a bigger model. This is the
"desktop version for shelters" from the Idea 4 plan.

## How it works

- **Shelter (desktop):** `SHELTER_SERVER=true` (optional `SHELTER_NAME`)
  starts a small HTTP server on port 8642 after the model has loaded
  (`lib/base/base_server.dart`).
  - `GET /info`: name, model, package and version, number of answers.
  - `POST /ask` `{"question": "…", "nonce": "…"}`: the full answer:
    safety lines, answer text, the passages given to the model with source
    and licence, timings (`lib/base/base_protocol.dart`, version 1).
  - Signed answers (`lib/base/answer_signing.dart`): the app sends a new
    random `nonce` (base64url, 16 to 64 characters) with each question.
    The base then sends `X-Lychnion-Signature: <keyId>.<signature>`, an
    Ed25519 signature with its key over
    `lychnion-answer-1\n<nonce>\n<SHA-256 of the request body, hex>\n`
    followed by the response body as sent. A phone that scanned the base's
    QR code checks it; once a base has signed, the phone refuses unsigned
    answers from it. A base that signs adds `s=1` to the app link in its
    QR code (`lychnion://base?url=…&key=…&s=1`); the phone then
    refuses unsigned answers from the first one. `GET /info` says
    `signs_answers`. Without a nonce
    (the browser page, older phones) the answer is not signed.
  - One model, so questions are answered one after another. Questions are
    limited to 500 characters and request bodies to 8 KB.
- **Phone:** `SHELTER_URL=http://<shelter>:8642` connects at start-up. Questions
  go to the shelter first; if it is not reachable, the phone's own model
  answers (if it has one). The phone rebuilds the same answer objects, so
  the citation check, safety lines, map link and licences work unchanged.
  Answers are marked 「避難所のコンピューターが回答：…」 / "Answered by
  shelter: …". The map stays on the phone.
- **Platforms:** macOS may accept incoming connections
  (`com.apple.security.network.server`); iOS allows plain `http` on the local
  network (`NSAllowsLocalNetworking`) and asks the user
  (`NSLocalNetworkUsageDescription`); Android allows plain `http`
  (`usesCleartextTraffic`, PoC only).

## Test

Shelter: MacBook Pro M4 Max with Gemma 4 E4B. Phone: Pixel 5a with **no model
of its own**.

| Question | Through the shelter | Pixel 5a alone (E2B, earlier test) |
|---|---|---|
| Tsunami (ja), from `curl` on the LAN | 1.9 s | |
| Bear (en), from `curl` on the LAN | 2.9 s (incl. translation) | |
| Heatstroke (not covered) | 0.06 s, "no answer in the sources" | |
| Tsunami (ja), Pixel app | **2.5 s** | 48 s median |

![Pixel 5a, answer from the shelter](images/pixel-shelter-answer.png)

## Finding: Wi-Fi that blocks devices from each other

The office Wi-Fi used for the test ("biz-nishinomiya-work") puts every device
in the same address range but blocks traffic between them (client or AP
isolation, common on guest and shared networks). `curl` from the Mac's own
LAN address worked; the Pixel got "No route to host". The phone test
therefore ran through a USB tunnel (`adb reverse tcp:8642 tcp:8642`, phone
uses `http://127.0.0.1:8642`): same app code, different path.

For a real shelter this means: the shelter computer should run its own Wi-Fi
(a hotspot or a small router it controls), or the shelter's network must
allow device-to-device traffic. This belongs in the shelter setup guide.

## Open points

- **No login:** anyone on the shelter network can ask. Fine for a shelter;
  rate limits and an optional PIN for staff-only functions later.
- **Finding the shelter:** the address is set by hand. Next: announce it on
  the network (Bonjour / mDNS) or show a QR code on the shelter screen.
- **Plain http:** acceptable on a closed local network for the PoC; answers
  could be signed by the shelter later (as planned for facts in Idea 5).
- **Several phones at once:** answered one after another; E4B needs about
  1.5 to 3 s per answer, so a queue forms with many users. Load-tested on
  2026-12-25, see below.

## Connect by QR code (2026-11-05)

Phones no longer need the shelter address at build time (`SHELTER_URL`).

- The shelter computer shows a QR code and its address under
  Settings → 避難所 (also in the status details on the Ask screen).
- The code holds `lychnion://base?url=http://<address>:8642&name=<name>`
  (`shelter` host when these notes were written; still read).
  Scanned with the phone's normal camera, it opens the app, which asks
  「〇〇に接続しますか？」 before it connects. No camera code in the app.
- Or, on the phone: Settings → 避難所のコンピューターに接続 → type the address
  (`192.168.1.20` is enough; http and port 8642 are added).
- The phone saves the shelter, reconnects after a restart, retries every
  30 s while the shelter is not reachable (e.g. before joining its Wi-Fi),
  and pulls current information once a minute. 切断 disconnects.

Tested: macOS as shelter computer, iPhone 17 simulator as phone. The link
opened the app (iOS asked first), the app asked to connect,
then pulled the facts and the shelter answered the question
(`answered: 1` on the shelter). Not yet tested on a real phone camera or
on Android (the intent filter is in place).

![Shelter computer: QR code](images/shelter-qr.png)
![Phone: answered by the shelter computer](images/shelter-answer-iphone.png)

Notes:
- A QR code can point anywhere. The app only accepts http(s) addresses
  without a path, always asks first and shows the address, and the text
  says to connect only to the shelter you are at. A fake shelter could
  still send wrong answers or facts: signed facts are still open.
- `app_links` only receives links in debug builds started by `flutter run`
  (its own check); release builds on phones are not affected.

## Sharing switch and browser page (2026-11-18)

> Since lychnion/lychnion#116 the browser page shows no current facts: it is
> not signed, so anyone on the Wi-Fi could change them. See docs/base.md.

- **Switch:** Settings → 避難所 on computers (macOS, Windows, Linux):
  「この端末を避難所として公開」 / "Share on the local network", and the
  shelter's name (asked when turning it on). The server starts, stops and
  renames itself to match, once the model has loaded
  (`BaseShareSection`, `_syncServer` in `lib/ask/base_sharing.dart`). The
  `SHELTER_SERVER` flag still works for development.
- **Browser page:** `GET /` serves `assets/web/base.html`, one
  self-contained file (no internet, no files from elsewhere).
  `GET /web.json?lang=` gives its texts from the app's ARB files, the
  language list and the current facts as display lines; `POST /ask`
  returns the answer ready to show (`lib/base/base_web.dart`).
  Answers follow the question's language, labels included. Text is shown
  with `textContent` only, never as HTML.
- **QR card:** one code at a time, browser first, the app on request;
  「大きく表示」 for a screen at the entrance.

Tested with the Mac (Gemma 4 E2B) as shelter and a Pixel 5a over Wi-Fi
(no USB tunnel this time):

| Check | Result |
|---|---|
| Browser page from `http://192.168.1.242:8642/` | Loads; Chrome shows "not secure" in the address bar, no warning page |
| Current information on the page | Shown, with shelter names (fixed: first showed site IDs) |
| "What should I do after a tick bite?" in the browser | Answered with two sources |
| Japanese question on an English page | Japanese answer, Japanese labels |
| App linked to the shelter | 「Shelter computer · 南小学校 避難所」 answers, with source |

Fixed during the test: site IDs instead of names on the page; the phone
keyboard staying open over the answer.

Scanning the codes with a phone camera was tried by hand and worked (the
links above were opened over USB). Not tested yet: an iPhone as the
phone, several phones at once, Windows as shelter.

## Many phones at once (2026-12-25)

[#5](https://github.com/lychnion/lychnion/issues/5): 5, 10 and 20 phones ask
at the same moment, half with the app's `BaseClient`, half with the browser
page's requests. All ran on one Mac over loopback against the real
`BaseServer`, so Wi-Fi and real phones are not in these numbers. Repeat it
with `flutter test tool/eval/base_queue_load.dart`.

**With a model that only waits** (3 s: a fast computer; 10 and 20 s: slower
notebooks). Seconds until the answer, shortest / middle / longest:

| Per answer | Phones | Before | Now |
|---|---|---|---|
| 3 s | 5 | 3 / 9 / 15 | the same |
| 3 s | 10 | 8 answered, longest 24; 2 refused at once | 3 / 18 / 30 |
| 3 s | 20 | 8 answered, longest 24; 12 refused at once | 3 / 33 / 60 |
| 10 s | 5 | 10 / 31 / 51 | 10 / 30 / 50 |
| 10 s | 10 | 8 answered, longest 81; 2 refused at once | 10 / 60 / 100 |
| 10 s | 20 | 8 answered, longest 81; 12 refused at once | 10 / 110 / 200 |
| 20 s | 5 | 21 / 61 / 101 | 20 / 60 / 100 |
| 20 s | 10 | 5 answered; 2 refused at once, 3 after 101 s | 20 / 120 / 200 |
| 20 s | 20 | 5 answered; 12 refused at once, 3 after 101 s | 20 / 220 / 400 |

Now everyone was answered in every run, and all but the first were told
their place.

What a refused phone did before: the browser page said "The base could not
answer. Please try again."; the app answered with its own model or, without
one, said that it cannot reach the base, which was not true.

**With real models** (MacBook Pro M4 Max, the desktop app as base, after the
change, one short question about tsunamis):

| Model | 5 phones | 10 phones | 20 phones |
|---|---|---|---|
| Gemma 4 E2B | 3 / 5 / 6 | 1 / 5 / 9 | 1 / 11 / 19 |
| Gemma 4 E4B | 2 / 6 / 10 | 2 / 12 / 21 | 3 / 42 / 62 |

About 1 s per answer with E2B and 2 to 3 s with E4B. Other programs were
running on the Mac, and with 20 phones some could not ask for their place
(all came from one address, which may have 24 connections). An E4B run at a
busier moment took up to 95 s for 20 phones. A typical notebook PC was not
measured: the 10 and 20 s rows stand in for it.

**Do browsers wait that long?** WebKit on macOS kept a request without any
reply open for 400 s. The base also sends the page a space every 30 s, for
browsers that end silent requests. Not tested on real phones: a locked
screen (the page and the app sleep then, and lose their place after 100 s)
and Wi-Fi with 20 devices.

Tried by hand in the app on an Android emulator, with a base on the Mac and
three other clients: the place counts down, and Stop gives it up.

![Waiting for a base: 3 people ahead of you](images/base-queue-app.png)
