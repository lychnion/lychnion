# Practice run: a fake city publisher

A tabletop exercise for [abuse-response.md](abuse-response.md)
(lychnion/lychnion#124), written on 2026-12-25. **Nothing in it
happened.** The city, the publisher, the shelter and the reports are made
up. It was done on paper: each step was compared with the code and the
docs. No phone was used, nothing was signed or sent, and the maintainer
has not taken part yet. All times are JST and are assumptions.

## The case

An earthquake hits the made-up city of Kaigan (海岸市). In a shelter, a
poster says "Official shelter information, scan here". Its QR code adds the
publisher `jp.example.kaigan-bousai`, shown as 「海岸市防災」. A second QR
code adds its catalog, on a web server, with one guide. The guide says that the North School shelter is open and safe. In fact the school is
in the tsunami area and closed. Lychnion never checked this publisher, and
the city knows nothing about it.

A volunteer scans both codes. The app warns in red that the name looks like a
public body, and asks for a tick at "I compared the code". The volunteer
ticks it without comparing, and downloads the guide. The staff do the same
on the shelter's base while it still has internet. Then the base's
connection fails.

## What the plan says to do

| Time | What happens | Step | Does it work? |
| --- | --- | --- | --- |
| 09:10 | A visitor sees that the answer is wrong and tells the staff | (danger: staff first) | Yes |
| 09:20 | The visitor sends the public form from outside, with the publisher name and key code | Report | Yes, with a GitHub account. Without one: email |
| 11:40 | The maintainer sees the report, 2 h 20 min later | First look | Within the 4 hours of the plan. At 22:30 nobody would look before 07:00 |
| 11:55 | The guide is compared with the city's website: the school is on the closed list | 1 | Yes |
| 12:05 | Call to the city, at the number on its website | 2 | Lines may be busy after an earthquake. There is no other contact on file |
| 12:20 | The staff take the poster down and remove the publisher on the base | 2 | Yes. The base stops using the guide at once, without internet |
| 12:25 | Contact the publisher | 3 | No. It is fake, and nobody but its owner can revoke the key |
| 12:40 | Public warning in a GitHub issue | 4 | Only for people who are online and look there |
| 12:50 | The host of the files is asked to take them down | 5 | Helps against new downloads. Takes hours or days |
| – | Withdraw the attestation | 6 | **Not possible:** there never was one |
| evening | Phones that added the publisher still use its guide in answers, with the label "not checked by Lychnion" | – | Only their owners can remove it |

## The same case with a checked city

Now the publisher is the city itself, with an attestation, and its key was
stolen. Two more steps work:

- **Withdraw the attestation.** Online phones show "Lychnion took back its
  check" after they read the next catalog. The guide is still used in
  answers.
- **The city revokes its key**, on its computer or from its key backup.
  This is the strongest step: phones stop using everything the key signed,
  once the news reaches them, the good guides too. A city that has neither its key nor a backup
  cannot do it.

The base in the shelter learns of both only from a USB stick, or when
it has internet again. Phones learn of the withdrawal from Lychnion's
catalog. They learn of the revocation only if they follow the city's
catalog, or from a base or phone that has it. The city must publish a
catalog with the revocation, sign its good guides with the new key, and hand
out a new QR code. Until a user adds that, the phone has no guide from the
city at all, in the middle of the disaster.

## What was missing

| # | Missing | Idea |
| --- | --- | --- |
| 1 | **No stand-in.** At night, on a journey or in the same earthquake, nobody acts | Name a second person who can at least read reports, call the city and publish a warning. None of this needs the key |
| 2 | **No way to warn in the app.** The most likely case, a fake publisher Lychnion never checked, cannot be marked | A signed warning for a key, carried like an attestation: a label, never a block. Needs a design: lychnion/lychnion#187 |
| 3 | **A withdrawn label is weak.** The guide is still used in answers | Decide whether a withdrawal should also ask the user to remove the publisher |
| 4 | **No report button** for a publisher or a base; only for answers | Add one, or show the address on the publishers screen |
| 5 | **"Report this answer" names no key and no base.** It sends the source titles and whether a base answered | Think about adding publisher name and key code; this changes the privacy policy |
| 6 | **Base keys cannot be revoked** | lychnion/lychnion#120 |
| 7 | **No contacts ready.** Looking up the city took time | Before the first city uses Lychnion: a private list with a day and a night number |
| 8 | **The staff had no instructions** for a fake poster | A line for the shelter setup sheet |
| 9 | **The website has no link** to the report form, and no place for warnings | Done on 2026-12-25: [lychnion.com/warnings](https://lychnion.com/warnings/) has both |
| 10 | **A revocation misses many online phones.** Adding a publisher does not follow its catalog | Offer to follow the catalog when a publisher is added, or carry other publishers' revocations in Lychnion's catalog |
| 11 | **A phone that stays connected to a base does not get newer news from it.** It reads the base's catalog only when it connects | Read it again from time to time |

## Still to do

Repeat this run with the maintainer, a test phone, a base without internet
and throwaway keys, **before the first city uses Lychnion**. Measure how
long steps 2, 4 and 6 really take, and correct the plan.
