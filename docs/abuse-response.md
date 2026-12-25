# When someone reports harmful content

What Lychnion does when a guide, a publisher, a base or a QR code may
harm people (lychnion/lychnion#124). A signature says who published
something, not that it is true
([threat-model.md](../threat-model.md) §1.12 `signed-means-true`), so
harmful content from a valid key is a case to expect.

The maintainer decided the times and rules below on 2026-12-25. Who stands
in for the maintainer is still open. This page describes the
app as of 2026-12-25; check it again when attestations, key scopes or
base keys change. It was tried once on paper:
[practice run](abuse-response-dry-run.md).

## How to report

- **Someone is in danger now:** call 119 or 110 (in Japan), and tell the staff on
  site. Lychnion is not an emergency service.
- **Public:** the form
  [Report harmful content](https://github.com/lychnion/lychnion/issues/new?template=harmful-content.yml).
  No personal data.
- **Private** (it names a person, or is sensitive):
  [hello@lychnion.com](mailto:hello@lychnion.com), or GitHub's
  [private reporting](https://github.com/lychnion/lychnion/security/advisories/new)
  (a form made for security bugs, but it works). Email is not end-to-end
  encrypted.
- **An answer in the app:** "Report this answer" under the answer. It
  needs no account, and we cannot reply to it.

## Who looks, and who decides

Today one person does both: Daniel Kastl, the maintainer, who is also the
only holder of Lychnion's key. **There is no stand-in.** If the maintainer
cannot be reached, nobody reads the reports and nobody can sign. This is open
(see also [key-custody.md](key-custody.md)).

First look: within 4 hours, between 7:00 and 22:00 JST,
when people may be harmed now; otherwise within 3 days. These are goals,
not a promise to people who report.

## Steps, from mild to strong

Always do step 1 first, also in a hurry: a wrong accusation does harm too.
After that, skip ahead when people may be harmed now. Steps 2 to 5 need no
key.

| # | Step | What it does | What it does not do |
| --- | --- | --- | --- |
| 1 | **Check the report.** Look at the guide or link on a test device, compare it with the official source, note the publisher name, key code and full link | Shows whether it is wrong, fake or a misunderstanding | |
| 2 | **Tell the place.** Shelter or city staff take the poster down, and remove the publisher on the base's computer | Stops new scans, and new answers from that base | Phones that added the publisher keep it |
| 3 | **Contact the publisher**, with contact details from its official website, never from the link. Ask for a corrected version, or for "Revoke the key" if the key was stolen | A new version replaces the old one. A revocation makes phones that learn of it stop using everything that key signed | Only the publisher can do either. A revocation also stops its good guides, until the user adds the new link: hand out the new QR code at the same time |
| 4 | **Warn in public**, in a GitHub issue and then on [lychnion.com/warnings](https://lychnion.com/warnings/) ([how to add or withdraw one](https://github.com/lychnion/lychnion.github.io#warnings-about-publishers)): name, key code, full key, what is wrong, how to remove it | Reaches people who read it there | The page reaches only people who open it. The app cannot show such a warning (lychnion/lychnion#187) |
| 5 | **Ask the host** (GitHub, a web host) to take the files down | Stops downloads from there | Copies elsewhere still work |
| 6 | **Withdraw the attestation**, if there is one ([attestations.md](attestations.md)) | The app shows "Lychnion took back its check" in red | Only a label: the guides stay and are still used in answers. A publisher that never had an attestation cannot be marked at all |

**If the content is Lychnion's own:** publish a corrected version. If a key
Lychnion controls was misused, follow
[key-custody.md](key-custody.md#when-a-key-is-lost-or-stolen).

**What the user can do at any time, also offline:** remove the publisher in
Settings → "Offline data" → "Publishers". This deletes its guides and maps
from that device. A single guide can be deleted in "Downloads".

**If the shelter's own base shows something wrong:** staff correct a wrong notice on the base's computer, or
mark it "No longer true". Phones that stay connected get the correction
within about a minute, so do not tell people to disconnect.

**If a computer only pretends to be the shelter's base:** staff turn it off
or take it off the Wi-Fi. Each user taps "Remove this base" in Settings →
"Base" (or "Disconnect", if it is not under "Trusted bases"). This deletes
the notices it signed. Guides downloaded from it stay until the user deletes
them. The same helps when the shelter's own base computer was stolen
([base-key-design.md](base-key-design.md)).

## How fast a step reaches phones

A withdrawal or a corrected Lychnion guide goes out with the next catalog
in lychnion-data. The maintainer signs it by hand.

| Phone | A withdrawal | A corrected Lychnion guide |
| --- | --- | --- |
| **Online** | When the app reads the catalog: at start, when the connection comes back, and every 30 minutes while it runs. While it runs, not over mobile data unless the user allows that | The same, but the user must tap "Update", unless "Updates" is set to "Automatic" (then only on Wi-Fi) |
| **Online, "Updates" set to "Off"** | Only when the user opens "Downloads" (a computer that keeps everything for phones still checks) | As above |
| **Offline** | When it connects (again) to a base or a phone nearby that already has the news. A USB stick brings the news to a base, not to a phone. No time can be promised | The same, and the file must be there too |

**A publisher's own revocation or corrected guide is slower.** It is in the
publisher's catalog, not in Lychnion's, so the publisher must put it there.
It reaches only phones that follow that catalog, or that connect to a base
or phone that has it. Adding a publisher does not follow its catalog.

A carrier can hold news back. Phones then show only that their news is old
([distribution.md](distribution.md#freshness-publisher-status)).

## Who is told

- **The city or shelter concerned**, by telephone, at the number on its
  official website. Call them before anyone else when their name is
  misused or people there may be harmed.
- **The publisher**, unless that could put someone in danger.
- **Users**, by the public warning (step 4).
- **The person who reported it**, if we can reach them: what we did, and why.
  Do not pass on their name without asking them, unless the law requires
  it. The [privacy policy](https://lychnion.com/privacy/) promises this.
- **The police**, when it looks like a crime. The maintainer decides.

## What is written down

- **Private record**, as a draft security advisory on GitHub: when the
  report came, what was checked, the publisher name and key, the signed
  record and its hash, each decision with its reason, and times in JST.
  Do not write people's names in it: write "reporter A". If a name is there
  anyway, delete it 90 days after the case is closed at the latest. We have
  not tested whether GitHub really removes old text from a draft.
  A report sent through GitHub's private reporting shows the reporter's
  account. Keep the record of the case in a separate draft.
- **Public summary**, in the public issue (the report, or the warning from
  step 4), once the case is closed and
  if users were affected. No personal data.
- **A public report that holds personal data:** save what is needed in the
  private record, without names, then delete the issue. Editing alone is not enough,
  because GitHub keeps the old text. Emails already sent cannot be called
  back. Only an owner of the GitHub organisation can delete issues, so a
  stand-in would need that right.
- **Afterwards**, within 2 weeks: what was slow or missing,
  and an issue for each. Update the threat model when a case shows a misuse
  or a limit that §1.12 to §1.14 do not name.

## What Lychnion cannot do

- Remove a publisher or its guides from someone's phone.
- Revoke another publisher's key, or a base's key. Base keys cannot be
  revoked at all yet (lychnion/lychnion#120); a phone stops trusting one 30
  days after its code was compared, or when its user removes the base.
- Stop someone from adding the same link again. There is no block list.
- Reach phones that stay offline, or send a warning into the app.
- Judge whether every guide is right. An attestation says who a publisher
  is, not that its content is true.
