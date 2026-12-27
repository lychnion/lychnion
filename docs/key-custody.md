# Key custody

How Lychnion's keys are kept and used, and what to do when one is lost or
stolen (lychnion/lychnion#118, stage 1). Whoever holds Lychnion's keys can
sign models, safety lines and guides that every phone trusts. The keys
themselves are outside the threat model (threat-model.md §1.3); this page
is how they are kept safe instead.

For now one maintainer holds every key. Stage 1 protects against loss
(fire, a lost laptop, a forgotten passphrase) and keeps the root, which
can grant and revoke keys, away from everyday use. It does not make a
stolen everyday key harmless (see "The keys"), and with one key holder
there is no one to take over (see "When a key is lost or stolen").
Stages 2 and 3 (more key holders, several signatures, a public log) are
in #118.

## The keys

This is the state after the one-time move below. Until its last step,
the root is also still in 1Password, so until then a stolen 1Password is
a stolen root.

| Key | What it signs | Where it lives |
| --- | --- | --- |
| **Root** (the key built into the app) | By rule only key statements: grants, revocations of granted keys, its own replacement | An encrypted key backup on two USB sticks, never on a computer's disk |
| Root backup passphrase | (opens the root's backup) | 1Password item `lychnion-root-passphrase`, apart from the sticks; split on paper with SLIP-39 (3 parts, any 2 restore it) |
| **Everyday key** | Data, models, safety lines, attestations (the scopes the root granted it; never `keys`) | 1Password item `lychnion-everyday-key` |
| Android upload key | App bundles, and the APKs testers install | 1Password item `lychnion-android-upload-key` ([release-builds.md](release-builds.md)) |

```mermaid
flowchart LR
  R["Root<br/>(2 USB sticks, offline)"] -- grants scopes --> E["Everyday key<br/>(1Password)"]
  R -- revokes --> E
  E -- signs --> D["Guides, maps, models,<br/>safety lines, status"]
  P["Passphrase<br/>(1Password + 3 paper parts)"] -. opens .-> R
```

What each loss gives away:

- A thief of the **everyday key** can sign anything it holds a scope for,
  models, safety lines and "Checked by Lychnion" attestations included,
  until the root revokes it. Phones stop trusting it only once they get
  a catalog, stick or base that carries the revocation (in Lychnion's
  status, docs/distribution.md "Freshness: publisher status"); a phone
  that gets nothing new keeps trusting it.
- A thief of a **USB stick** gets an encrypted file. Without the
  passphrase it can neither sign nor revoke anything: the root's backup
  carries no ready-made revocation (the app's own backups do).
- A thief of **1Password** gets the everyday key, the passphrase and the
  Android upload key, but not the root, which is only on the sticks. All
  of them are then burnt (see the table below).
- If **1Password is lost**, any 2 of the 3 paper parts restore the
  passphrase. If **one stick is lost**, the other one still has the root.

**The root's rule is not enforced yet.** Until an app update limits the
built-in key to `keys` (docs/distribution.md "Backing up and replacing
the key"; planned once data releases are signed with the everyday key),
every phone trusts the root for every scope. That update makes the rule
a check, but it does not protect against a stolen root: a thief with the
root can grant a key of their own every scope. It should ship before the
first store release.

Where the two sticks and the three paper parts are kept is written down
privately, not in this repository. Keep them in different places, never
a stick and two paper parts in one place. Label the sticks neutrally (not
"root" or "Lychnion"). Places to consider: at home, in a bank safe
deposit box (closed in a disaster, so never the only place you can
reach), and in a sealed envelope with someone trusted.

## Rules for the root

- By rule, the root signs only key statements. Data is signed with the
  everyday key.
- The root is used on the maintainer's Mac in a **clean session**: a
  separate macOS user account used for nothing else, with Dart, git, the
  1Password app and a clone of lychnion-data (a public repository, so no
  GitHub sign-in), and no agent, editor plug-in or other tool. Its
  1Password sees the same vault (signing in there needs the Emergency
  Kit), so it is as sensitive as the everyday account; keep it that
  plain. Log out of the everyday account first; switching users leaves
  its programs running. The tool and its dependencies see the root and
  its passphrase, and lychnion-data's `main` needs no approving review,
  so before each session read the diff since the last commit you trusted
  (above all `tool/`, `pubspec.yaml` and `pubspec.lock`): a local tag
  marks it (`git tag -f trusted` once read; `git diff trusted origin/main`
  next time). Then run `dart pub get` before the network goes off.
- Files move between the two accounts only through `/Users/Shared`: the
  grant request in, `keys/lychnion.json` out. The pull request is made
  from the everyday account. `--expect-key` guards the way in; on the way
  out, note the file's `shasum -a 256` in the clean session and compare
  it before committing (an older, validly signed file would drop a
  revocation, and `check-keys` would not notice).
- The network is **off** while the root is open (Wi-Fi off, cable out),
  and the stick is ejected before it comes back. This does not help
  against a tool that saves the key and sends it later: that is what the
  clean session is for.
- The passphrase is copied from the 1Password app (signed in, in the
  clean account too) and pasted at the prompt only. The app shows and
  copies items with the network off; the `op` command line may need the
  network. Turn off Universal Clipboard (Handoff) and clipboard managers
  in that account, and copy something else afterwards.
- Every signature by the root ends in a pull request to lychnion-data
  that changes `keys/lychnion.json`. The pull request says when, why, and
  with which stick. With git history, this is the log of the root's
  intended signatures; it cannot show one a thief made.
- The root's backup file is never copied to a computer's disk, a server,
  a repository, cloud storage or a chat.

## Using the root (checklist)

1. In your everyday account, prepare what the root will sign. For a
   grant, run `grant-request` with the new key, note the key it prints
   (on paper, or read it out), and put the request in `/Users/Shared`.
   Log out.
2. Log in to the clean account. Update its lychnion-data clone to the
   merged `main`, read what changed since the last commit you trusted,
   check `git status` is clean, and run `dart pub get`.
3. Turn off Wi-Fi and unplug network cables. Plug in one root stick.
4. Run the command with `--key /Volumes/<stick>/lychnion-root.lychnion-key`,
   and paste the passphrase from 1Password when asked. For a grant,
   `--expect-key` is the key noted in step 1.
5. Eject the stick and put it back in its place. Copy
   `keys/lychnion.json` to `/Users/Shared`, note its `shasum -a 256`,
   set the clone back (`git checkout -- keys/lychnion.json`), and log out
   of the clean account.
6. Turn the network back on. In the everyday account, check the file's
   `shasum -a 256` against the one noted, put it in your lychnion-data
   clone, commit it, and open the pull request.

The commands are in the lychnion-data README, "The root and the everyday
key" and "The offline root".

## Moving the root offline (once)

Today the root is the key in 1Password item
`lychnion-package-signing-key`. It leaves 1Password in this order, so
that data releases never stop. lychnion/lychnion-data#41 (the `backup`
command) must be merged first.

1. **Split the passphrase.** In the clean account, while online, install
   Trezor's SLIP-39 tool, pinned with hashes (it sees the passphrase):

   ```bash
   cat > ~/slip39-requirements.txt <<'EOF'
   shamir-mnemonic==0.3.0 --hash=sha256:188c6b5bd00d5e756e12e2b186c3cb7c98ff7ff44df608d4c1d2077f6b6e730f
   click==8.5.1 --hash=sha256:8bb5376d2006950386f8c6427613334a2acadc5f559cb80e638d00b4df957e37
   EOF
   python3 -m venv ~/slip39
   ~/slip39/bin/pip install --require-hashes --no-deps -r ~/slip39-requirements.txt
   ```

   Then turn the network off, open a new Terminal window with no agent
   or other session attached, and start a shell that keeps no history:

   ```bash
   HISTFILE=/dev/null zsh
   ~/slip39/bin/shamir create 2of3 -s 128
   ```

   It prints `Using master secret: <32 characters>` and three parts of 20
   words each. The 32 characters are the backup passphrase. Write each
   part on its own sheet of paper with its number, the date, and "SLIP-39,
   shamir-mnemonic 0.3.0" (its parts are of the newer, extendable kind).
   Save the passphrase in a new 1Password item, `lychnion-root-passphrase`
   (the 1Password app saves offline and syncs later).
   Check that `~/slip39/bin/shamir recover` with any two parts prints the
   same 32 characters. Then clear the window (Cmd+K), close it, and quit
   Terminal.
2. **Make the backup.** In the clean account, with two USB sticks
   plugged in. `op read` may need the network; that is fine for this one
   command, because the root is still in 1Password anyway. Run the first
   command online, then turn the network off for the rest:

   ```bash
   op read op://Lychnion/lychnion-package-signing-key/credential \
     | dart run tool/records.dart backup --key - \
         --out /Volumes/<stick A>/lychnion-root.lychnion-key
   cp /Volumes/<stick A>/lychnion-root.lychnion-key /Volumes/<stick B>/
   ```

   Paste the 32 characters from 1Password at both prompts (no other
   passphrase). Eject both sticks, plug in stick B alone, and run
   `dart run tool/records.dart public --key /Volumes/<stick B>/lychnion-root.lychnion-key`.
   It must print the key in lychnion-data's `keys/lychnion.pub` and in
   `packages/lychnion_format/lib/src/publishers.dart`. Do the same for
   stick A.
3. **Make and grant the everyday key.** In your everyday account:

   ```bash
   dart run tool/records.dart keygen --1password --title lychnion-everyday-key \
     | op item create --vault Lychnion -
   ```

   Then grant it `data,models,safety-lines,attestations` with the root
   from a stick (the two-step grant, "Using the root" above), and merge
   the pull request with `keys/lychnion.json`.
4. **Switch data releases to the everyday key** once phones can take it:
   0.1.0, the app's first release, is out with key scopes, and testers
   on builds from before #140 have updated. Older builds ignore grants and
   would reject records the everyday key signed. From then on, `sign`,
   `catalog` and `attest` read
   `op://Lychnion/lychnion-everyday-key/credential`.
5. **Check before deleting.** A data release signed by the everyday key
   passes `verify --release`, and a current build of the app installs it.
   (Until step 6, the root still works from 1Password; after it, every
   command takes the root from a stick.)
6. **Delete the root from 1Password**: the item
   `lychnion-package-signing-key`, then again from "Recently Deleted".
   Check that `op read` of it fails, also on other devices that sync the
   vault. Delete any other copy of the root: a copy of the item in another
   vault or 1Password account (there, also from "Recently Deleted"), and
   above all an app-style backup
   made earlier (it carries a ready-made revocation of the root), and any
   `keygen` output or `publisher/publisher.json` saved to a file, Time
   Machine backups and local snapshots included.
   Update the comment in `packages/lychnion_format/lib/src/publishers.dart`
   that says where the root's private key is.

## Replacing the root

The root can be replaced by a new key with a `replace` key statement
(lychnion/lychnion#144): the current root signs it, and the new key
countersigns it. Phones follow the chain from the built-in key through
the statements every catalog carries, so no app update is needed. Do it
for a planned rotation, or when the root may be exposed (a passphrase
seen, a stick out of sight for a while) but the maintainer is still its
only holder. A thief who holds the root too can race the replacement:
two successors of one key prove a theft, and phones then distrust both
chains ("Root stolen" below).

It takes two root sessions on the offline Mac, as in "Using the root",
with the old stick and two new sticks: the everyday key's new grant has
to name the new root, which only exists after the first.

1. Before the first session, make a **new passphrase** for the new root,
   store it in 1Password as a new item, and split it into three new
   paper parts, as in step 1 of "Moving the root offline". Never reuse
   the old passphrase or its parts.
2. First session, network off: make the new root straight into its
   backup on the first new stick (the seed only passes through the pipe;
   `keygen` prints the public key):
   `dart run tool/records.dart keygen | dart run tool/records.dart backup --key - --out /Volumes/<new stick>/lychnion-root.lychnion-key`.
   Copy it to the second new stick with `backup --key <first new stick>`
   and the same passphrase, and check both with `public --key`.
3. Still in the first session, step 1 of the replacement, with the new
   root: `replace-request --key /Volumes/<new stick>/lychnion-root.lychnion-key`.
   Note the new key it prints (on paper). The request stays in the clean
   account's clone (`build/replace-request.json`).
4. In the everyday account: `grant-request` for the everyday key with
   `--root <the new key>`, and put it in `/Users/Shared`, as for any
   grant.
5. Second session, step 2, with the old root:
   `replace --key /Volumes/<old stick>/lychnion-root.lychnion-key --from build/replace-request.json --expect-key <the new key>`.
   It signs only as a current root that has named no successor, refuses
   a new key that is already one of Lychnion's keys, and refuses more
   replacements than phones take (200). The old root's grants and
   revocations lapse with it: then `grant` the everyday key again with
   the new root's stick. Keys the old root revoked need no new
   revocation: their grants lapsed too, so they are no longer trusted
   (and `revoke-key` refuses a key the new root did not grant); just
   never grant them again. Don't leave the grant out: until it is in,
   nothing the everyday key signs counts. `check-keys` reports the old root's
   statements as no longer counting.
6. Out of the session as in "Using the root": one pull request with
   `keys/lychnion.json`, then publish a catalog right away (data signed
   by the everyday key does not count between the replacement and the
   new grant).
7. **Destroy the old root** once a release carrying the replacement
   passes `verify --release` and a current build of the app takes data
   signed by the newly granted everyday key: destroy both old sticks
   physically (neither deleting nor reformatting reliably erases flash),
   and destroy the old paper parts and the old passphrase's 1Password
   item. Until then keep
   them as before. Whoever later gets the old root with its passphrase
   could still revoke it or name a second successor, and either makes
   phones stop trusting the whole chain.
8. Update the comment in `packages/lychnion_format/lib/src/publishers.dart`
   that says where the root's private key is. A later app update may
   build in the new root; until then the built-in key stays the old one.

The commands are in the lychnion-data README, "Replacing the root".

## When a key is lost or stolen

| What happened | What to do |
| --- | --- |
| Everyday key stolen or leaked | Make a new everyday key and its `grant-request` first. Then, in one root session, `revoke-key` the old key and `grant` the new one, in one pull request, and publish a catalog right away. Records the old key signed stop counting; sign those items again with the new key. A thief can publish a very high version, and a phone never installs an older version than one it installed (threat-model.md §1.11 `no-downgrade-installed`): such phones only take the real version again after the item is deleted on the phone. Tell users how, with the revocation. |
| Everyday key lost (no theft) | Make a new one and grant it. Revoke the old one too if it might turn up somewhere. |
| 1Password stolen or compromised | First lock the thief out: move to a new 1Password account the thief never had (or change the password and Secret Key, and sign out every other device); the new items below go only there. Treat everything in the old vault as stolen: the everyday key (row above), the Android upload key (its row), and the passphrase. While the sticks are still safe, make the root again under a new passphrase: `backup --key <old backup> --out <new stick>`, with the old passphrase taken from 2 paper parts (`shamir recover`), not from the old vault; then new SLIP-39 parts, the old ones destroyed. Reformat the old sticks (a deleted file can be recovered from flash) before using them again. Before the move is finished, the root itself was in 1Password: see "Root stolen". |
| 1Password lost or locked out (no theft) | Restore the passphrase from 2 of the 3 paper parts (`shamir recover`). Make a new everyday key and grant it. |
| One stick lost | The other stick still works: copy its backup to a new stick. The lost one is useless without the passphrase. If the passphrase might be known to anyone, make the root again under a new passphrase (`backup --key <old backup>`, as in the row above). |
| Both sticks lost or destroyed | The root is gone: no new grants or revocations. The everyday key keeps signing until it is lost too. The way out is an app update with a new built-in root. |
| One paper part lost or stolen | Make new parts: in a history-free shell as in step 1, `shamir create 2of3 -S <the 32 characters>`, and destroy the old parts you still have. A stolen part plus one other restores the passphrase, so if one might be stolen, make the root again under a new passphrase instead (`backup --key <old backup>`, then new parts of the new passphrase). |
| Root possibly exposed, still held (a passphrase seen, a stick out of sight for a while) | Replace the root right away ("Replacing the root"), with a new passphrase, before anyone who might have it uses it. |
| Root stolen together with its passphrase | The thief can grant a key of their own every scope and sign anything, also after the app limits the built-in key to `keys`. While the maintainer still holds the root, replace it at once ("Replacing the root"); a thief can race that, and a theft proof makes phones distrust both chains. If the thief signed first, or that happens, the way out is an app update with a new built-in root. |
| The Mac compromised | Treat everything used on it as stolen: the everyday key, and, if the clean account or a root session may have been reached, the root with its passphrase ("Root stolen"). |
| The maintainer's GitHub account compromised | It cannot sign key statements (they need the root), but it can merge code into lychnion-data that the next root session runs. Lock the account, and read every change since the last commit you trusted before the next root session. |
| Android upload key stolen | It signs app builds, which can change the built-in keys. If the app is enrolled in Play App Signing, reset the upload key with Google Play. Testers' APKs signed with it can no longer be trusted either way. |
| Maintainer unavailable | With one key holder, nobody can sign. The sealed paper part alone does not restore the passphrase. Handing over is stage 2 of #118. |

## Accounts and releases

- **GitHub:** the lychnion organisation requires two-factor
  authentication (to be switched on in the organisation's settings; the
  API cannot). In lychnion-data, `main` changes only through a pull
  request with green CI, and tags can never be moved or deleted; the
  maintainer, as admin, can still merge a pull request past the checks.
  In lychnion, `main` needs green CI.
- **App stores:** use two-factor authentication with a hardware key on
  the Google Play and Apple developer accounts. Whoever can ship the app
  can change the built-in keys, so the root is only as safe as the
  releases.
- **Release signing:** [release-builds.md](release-builds.md) and
  [releasing.md](releasing.md). Builds are made on the maintainer's Mac;
  iOS and macOS signing is not written down yet. Builds in CI with
  provenance are stage 3 of #118.

## Once a year

Check one thing at a time, so that the sticks and paper parts are never
together in one place:

- Open each stick in a clean session (`public --key …`), and check it
  prints the root's key.
- Restore the passphrase from two paper parts, and compare it with the
  1Password item.
- Check that the sticks and paper parts are still in their places.
  Replace sticks every few years: they wear out.
- Read this page and fix what has changed.

The grant, revocation, replacement and backup commands are also tested
end to end in lychnion-data's CI with throwaway keys (`tool/test_keys.sh`,
`tool/test_passphrase_tty.py`).
