# Base keys, replace and revoke: design

Design note, 2026-12-25, for
[#120](https://github.com/lychnion/lychnion/issues/120). Status: proposal,
nothing built yet.

## Recommendation

A thief who holds a base's key can sign everything that base can. So no
message signed with that key can move trust to a new one. **Trust moves
only when a person compares a code on the spot**, as today. We make it
easy to end trust, and let it end by itself.

- **Step 1, phones only, no new format:** remove a base and its notices in
  one step; ask "does this base replace another one?" when a new base is
  trusted; trust ends 30 days after the code was compared.
- **Step 2, base computers:** a key backup with a passphrase, "Make a new
  key", and a signed revocation that other bases pass on.
- **Not planned:** a replacement signed by the old key.

## Today

- The key is a file on the computer (`signing_key`), not encrypted. It
  signs facts and answers.
- A phone trusts a key without a time limit once its code was compared. It
  then accepts facts with that signature **from any base it is connected
  to**, and over plain http anyone on the Wi-Fi can slip them in. Of two
  official facts, the newer wins. So trusting the new base is not enough:
  the old key must go.
- "Stop trusting" and "Disconnect" are two separate buttons. Notices stay,
  as unconfirmed. The phone does not remember that a key was removed.
- One fact lasts at most 3 days, but a thief can sign new ones.

## The cases

| Case | Shelter staff | Phone user |
| --- | --- | --- |
| **Lost or stolen** | Set up another computer as a base. Change the Wi-Fi password (the old computer knows it). Put up a notice with the old and the new code. Step 2: also load the revocation from the backup. If the computer also published guides, revoke that publisher key too | Scans the new QR code, compares the code, ticks the old base as replaced. Step 2: a phone that connects to a base with the revocation drops the old key by itself |
| **Reinstalled**, key gone | Step 1: as above, without the Wi-Fi password. Step 2: restore the backup, same key | Step 1: as above. Step 2: nothing |
| **Replaced on purpose** | Step 1: as above. Step 2: restore the backup on the new computer, then erase the old one | Step 1: as above. Step 2: nothing, but scans again if the address changed (#43) |
| **Key leaked**, computer still there | Step 1: use another computer. Step 2: "Make a new key", which also revokes the old one | As for lost or stolen |

**Phones that were offline or never see the notice** keep trusting the old
key until 30 days after they compared its code. During that time a thief
can show them false official notices, but only on a Wi-Fi where the thief
can reach them. After that the notices show as unconfirmed.

## Step 1: what the phone does

1. **"Remove this base"** replaces "Stop trusting" in Settings. It
   disconnects if this base is the connected one, ends trust, and deletes
   the notices its key signed. Unsigned reports that came through the base
   name no base; they stay as unconfirmed until they end. Guides stay:
   their publishers signed them.
2. **The phone remembers removed keys**, by the full key. Facts signed by
   one are not taken from anywhere. If its QR code is scanned again, the
   dialog says "You removed this base on 12 December. Its computer may be
   lost or stolen. Ask the staff." The user can still trust it again.
3. **"Does this base replace another one?"** After the user compared a new
   base's code, the phone lists the other trusted bases with their codes.
   Nothing is ticked; ticked ones are removed as in 1.
4. **Trust ends 30 days after the comparison.** Being connected does not
   extend it, or a thief's base could keep itself trusted. Three days
   before, Settings and the notices ask to compare the code again. Bases
   trusted before the update start their 30 days at the update. A
   comparison date in the future (wrong clock) is set to today.

The setup sheet gets a line for the base's code, written by hand, so that
staff can still name the old code when the computer is gone.

## Step 2: what the base does

- **Backup:** the `.lychnion-key` format with its own type, so a base key
  can never be loaded as a publisher key. The passphrase belongs with the
  city or the operator, not with the computer. Every desktop makes a key at
  its first start, so restoring has to replace one: the app asks first and
  stops trusting the old one itself.
- **Revocation:** signed by the key it revokes, under its own signing
  prefix. It is ready-made in the backup and needs no passphrase. Staff
  load it on any base, which passes it on with its facts. A phone checks it
  and removes the key as in step 1, but this key cannot be trusted again.
  Phones keep a limited number, keys they trust first.
- **"Make a new key":** staff enter the current notices again. They are not
  signed again automatically: false ones made with the leaked key would
  look the same.

## Why no replacement signed by the old key

Publishers have one, because their users cannot meet them. At a base the
screen is in the room. A thief could sign a replacement too, and phones
that followed it would then trust the thief's own key. The honest use, a
new computer, is covered by the backup, with the same key.

## What this protects against, and what not

**It does:**

- After a phone removed the old key, nothing signed by it counts, whoever
  sends it.
- A phone that hears nothing stops trusting the key within 30 days.
- The old key alone cannot make a phone trust another key.

**It does not:**

- **Before the phone removes the key or the 30 days end**, a thief's facts
  and answers look genuine. Staff cannot reach phones that are elsewhere.
- **A thief who shows the stolen base in person.** Its code is the right
  one, so new visitors can trust it, and others can renew. Only a
  revocation (step 2), a removal on that phone, or the staff's notice
  stops this.
- **A key copied without anyone noticing.** Comparing again renews it.
- **A person fooled into comparing a thief's own code**, who then also
  ticks the real base as replaced. The model already leaves this out
  (threat-model.md §1.10).
- **Held-back revocations:** someone on the Wi-Fi can filter them out. The
  30 days are the limit then.
- **A false revocation:** whoever has the key or the backup file can
  revoke a base that is still in use. Its notices then show as unconfirmed
  until a new key is compared. That is a nuisance, not a false notice.

## Old apps, browser page, node, related issues

- **Older apps** keep trusting without a limit and ignore revocations. The
  help tells them to use "Stop trusting" and "Disconnect". Step 1 changes
  nothing on the wire, so old and new apps and bases work together.
- **Browser page:** no keys and no facts, so no change. A stolen base can
  show the page like any computer on the Wi-Fi; the staff's notice and the
  new Wi-Fi password help.
- **Headless node:** has no base key and serves no facts, so no change. It
  does not pass on base revocations at first.
- **#43 (a base that moves):** should come after step 1, and must never
  follow a removed, revoked or expired key. The phone must also ask for a
  fresh signature: the key in `/info` is only text that anyone can copy.
- **#109 (encryption):** can bind to the same key. Removed, revoked and
  expired keys must end there too.

## What changes when it is built

- **Tests, step 1:** removal disconnects, deletes only that key's facts,
  and survives a stop halfway; facts of a removed key are refused, also
  from another base; the question ticks nothing and removes only what was
  ticked; trust ends on day 30, also while the app is open, with a clock
  set back or ahead; files from older apps load. **Step 2:** backup with a
  wrong passphrase or type, forged revocation, the limit on revocations, an
  older app with a newer base.
- **Texts** (drafts):

  | English | Japanese |
  | --- | --- |
  | Remove this base | このベースを削除 |
  | Its notices are deleted, and this phone no longer trusts it. | このベースのお知らせを削除し、今後は信頼しません。 |
  | Does this base replace another one? | このベースは、ほかのベースの代わりですか？ |
  | You removed this base on {date}. Its computer may be lost or stolen. Ask the staff. | このベースは{date}に削除しました。コンピューターが紛失したか、盗まれた可能性があります。スタッフに確認してください。 |
  | Compare the code again by {date} to keep trusting this base. | 引き続き信頼するには、{date}までにもう一度コードを見比べてください。 |

- **Help, both languages:** `05-base.md` (trusted bases, stop using a base,
  new: "The base computer was lost or stolen"), `10-base-sheet.md` and its
  PDF (the code line, what to do after a loss).
- **Docs:** base.md, distribution.md, facts-results.md ("Open"),
  abuse-response.md ("What Lychnion cannot do"), CHANGELOG.md.
- **Threat model:** §1.12 `key-revocation` narrows to what is left above;
  §1.11 `key-consent` gets the 30 days, and a new property says that a
  removed key stays removed; §1.10 gets "holder of a stolen base key"; the
  §1.16 trigger is used up. YAML and JSON follow.

## Questions for Daniel

1. **Build step 1 first, alone?** Proposed: yes. It helps in every case,
   also without a backup.
2. **How long does trust last?** Proposed: 30 days. Shorter limits a thief
   more but asks people in a long stay more often. A drill months before a
   disaster would not count on the day; the base's screen is there then.
3. **No replacement signed by the old key?** Proposed: yes, leave it out.
4. **Delete a removed base's notices, or keep them as unconfirmed?**
   Proposed: delete.
5. **May a user trust a removed base again?** Proposed: yes, after the
   warning, because people remove by mistake. Not after a revocation.
6. **Step 2 right after step 1, or later?** Proposed: later, when a city or
   shelter plans to run a base for real. #43 waits for step 1 only.
