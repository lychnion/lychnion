# Base keys, replace and revoke: design

Design note, 2026-12-25, for
[#120](https://github.com/lychnion/lychnion/issues/120). Status: proposal,
nothing built yet.

## Recommendation

A thief with a base's key can sign everything that base can, also a
"replacement". So **trust moves to a new key only when a person compares its
code on the spot**, as today. We make old trust easy to end, and let it end
by itself.

- **Step 1, phones only:** remove a base and its notices in one step; trust
  ends 30 days after the code was compared.
- **Step 2, base computers:** key backup with a passphrase, "Make a new key",
  and a signed revocation that other bases pass on.
- **Not planned:** a replacement signed by the old key. The honest use, a new
  computer, needs only the backup.

## Today

- The key is an unencrypted file on the computer. It signs facts and answers.
- Once its code was compared, a phone trusts a key without a time limit, and
  takes facts it signed from **any** base. Over plain http, anyone on the
  Wi-Fi can slip them in. The newest official fact wins. So trusting the new
  base is not enough: the old key must go.
- "Stop trusting" and "Disconnect" are separate buttons. Only the first makes
  the notices unconfirmed; none are deleted. One fact lasts at most 3 days,
  but a thief can sign more.

## The cases

| Case | Shelter staff | Phone user |
| --- | --- | --- |
| **Lost or stolen** | Set up another computer. Change the Wi-Fi password. Put up a notice: remove the old base (its code, if known), and compare the new code with the new base's screen. Step 2: load the old key's revocation on the new base | Removes the old base, scans the new QR code, compares. Step 2: the old key goes by itself on phones that connect to a base with the revocation |
| **Reinstalled**, key gone | Step 1: the same, without the password. Step 2: restore the backup | Step 1: the same. Step 2: nothing |
| **Replaced on purpose** | Step 1: the same. Step 2: restore the backup on the new computer, erase the old one | Step 1: the same. Step 2: scans again if the address changed (#43) |
| **Key leaked**, computer still there | Step 1: use another computer. Step 2: "Make a new key", which revokes the old one | As for lost or stolen |

A stolen computer that also published guides holds that publisher key too:
revoke it from its backup. Without a backup, each user must remove the
publisher.

**Phones that were offline or never see the notice** trust the old key until
their 30 days end. Until then a thief can show them false official notices,
on a Wi-Fi where the thief can reach them.

## Step 1: phones

1. **"Remove this base"** replaces "Stop trusting". It ends trust, deletes
   the notices this key signed, and disconnects if it is the connected base.
   Unsigned reports stay, as unconfirmed, until they end. Guides stay: their
   publishers signed them.
2. **Trust ends 30 days after the comparison.** Notices then show as
   unconfirmed and answers as unchecked; the base stays in the list, marked
   "ended". Being connected does not extend trust, or a thief's base could
   keep itself trusted.
   - **Renewing** means opening the "With the app" QR code and comparing
     again, as the first time. Such a scan does nothing today while the key
     is trusted; it will ask. Neither the reminder, 3 days before, nor
     Settings offers to compare without a scan: a tap at home would renew a
     stolen key.
   - **Clock:** for each base the app keeps the latest time it has seen since
     the comparison, and counts to that. Comparing again starts it anew, so
     one wrong clock does not block a base for good. A comparison date in the
     future counts as ended.
   - Bases trusted before the update get 30 days from the update.
3. **The list shows when each code was compared**, because an old and a new
   base often have the same name. After a new base is trusted, the phone says
   that it still trusts others and links to the list. It does not offer to
   remove them there: a thief showing the stolen base could use that to get
   the real one removed.

## Step 2: base computers

- **Backup:** the `.lychnion-key` format with a type of its own, so it never
  loads as a publisher key. Keep the passphrase with the city or operator,
  not with the computer. Every desktop makes a key at its first start, so
  restoring replaces that one, after asking.
- **Revocation:** signed by the key it revokes, ready-made in the backup,
  usable without the passphrase. Staff load it on any base, which passes it
  on. Phones then remove the base as in step 1 and never connect to or trust
  that key again. Anyone can make revocations for keys of their own, so
  phones always keep those for keys they trust, are connected to or removed
  (they remember these from step 2 on), and only a limited number of others.
- **"Make a new key":** staff enter the current notices again. Signing them
  again automatically could include a thief's.

## What this does not protect against

After a phone removed the old key, or its 30 days ended, nothing that key
signs counts as official, and the key alone cannot make a phone trust another
one. But:

- **Before that, a thief's facts and answers look genuine**, and staff cannot
  reach phones that are elsewhere.
- **A thief who shows the stolen base in person** has the right code: people
  can trust or renew it, also after they removed it. Only a revocation that
  arrived first, or the staff's notice, prevents that.
- **A link instead of a scan:** the app cannot tell a link on a web page from
  the QR code. Someone who ticks "same code" without looking at the base's
  screen renews the key. This is so today for the first comparison too.
- **Removed notices can come back** from a base or the Wi-Fi, but only as
  unconfirmed.
- **A key copied without anyone noticing** stays good. Comparing renews it.
- **Revocations can be held back** by someone on the Wi-Fi. A phone that
  never knew the old key can miss one too, if someone floods the limit.
- **A false revocation:** whoever has the key or the backup file can revoke a
  base in use. Phones delete its notices, also "full" and "road blocked",
  until everyone compares a new key. So guard the backup file, although the
  key in it is encrypted.
- **A wrong clock** can make the 30 days longer.

## Old apps, browser page, node, related issues

- **Older apps** trust without a limit and ignore revocations; their users
  need "Stop trusting" and "Disconnect". Step 1 changes nothing on the wire.
  Going back to an older app loses the dates.
- **Browser page:** no keys and no facts, so no change. A stolen base can
  show the page, as any computer on the Wi-Fi can.
- **Headless node:** no base key and no facts, so no change.
- **#43 (a base that moves):** after step 1. It must check a fresh signature,
  because the key in `/info` is text anyone can copy, and never follow a
  removed, ended or revoked key.
- **#109 (encryption):** can use the same key, with the same end of trust.

## What changes when it is built

- **Tests, step 1:** removal disconnects, deletes only that key's facts, and
  survives a stop halfway or a pull at the same moment; trust ends on day 30,
  also while the app is open and with a wrong clock; only a scan
  with a comparison renews, never Settings; renewing works after the clock
  jumped ahead and was corrected; the device's own key never ends; older files load. **Step 2:**
  wrong passphrase or type, forged and flooded revocations, older apps.
- **Texts, step 1** (drafts):

  | English | Japanese |
  | --- | --- |
  | Remove this base | このベースを削除 |
  | This phone stops trusting the base and deletes its notices. | このベースの信頼をやめ、受け取ったお知らせを削除します。 |
  | Code compared on {date} | {date}にコードを見比べました |
  | Trust ended. Scan the QR code on its screen again. | 信頼の期限が切れました。ベースの画面の QR コードをもう一度読み取ってください。 |
  | After {date}, this base's notices show as unconfirmed. To keep trusting it, scan the "With the app" QR code on its screen and compare the code. | {date}を過ぎると、このベースのお知らせは「未確認」と表示されます。引き続き信頼するには、ベースの画面で「アプリで」の QR コードを読み取り、コードを見比べてください。 |
  | You also trust other bases. If the staff say one was replaced, lost or stolen, remove it. | ほかにも信頼しているベースがあります。交換・紛失・盗難についてスタッフから案内があったら、そのベースを削除してください。 |

- **Help, both languages:** `05-base.md`, with a new part "The base computer
  was lost or stolen"; `10-base-sheet.md` and its PDF, with a line for the
  base's code and what to do after a loss.
- **Docs:** base.md, distribution.md, facts-results.md, abuse-response.md,
  CHANGELOG.md.
- **Threat model** (also YAML and JSON): §1.12 `key-revocation` narrows to
  the list above; §1.11 `key-consent` gets the 30 days; §1.10 gets "holder of
  a stolen base key"; the "cannot be revoked" row in §1.7 and the trigger in
  §1.16 change.

## Questions for Daniel

1. **Build step 1 first, alone?** Proposed: yes. It helps in every case, also
   without a backup.
2. **How long does trust last?** Proposed: 30 days. Shorter limits a thief
   more, but people in a long stay must compare more often.
3. **No replacement signed by the old key?** Proposed: leave it out.
4. **Delete a removed base's notices, or keep them as unconfirmed?**
   Proposed: delete.
5. **When does step 2 come?** Proposed: before a city or shelter runs a base
   for real, not right away. #43 waits only for step 1.
