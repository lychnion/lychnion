# Report relay

A small Cloudflare Worker. The app's "Report this answer" sends one report
to `https://report.lychnion.com/v1/answer`; the Worker checks it and emails
it to the maintainers. The Worker stores nothing: no database, and Workers
Logs are off. The email stays in the maintainers' mailbox, and Cloudflare
keeps its own delivery records (such as time, sender, receiver, subject).

## What a report holds

What is wrong (one of three choices), the answer, the titles and
publishers of its sources, the app version, the language, the type of
device (such as `android`), and whether a base answered. The question and a comment only
if the user adds them. No name, contact details, position or ID.

The Worker uses the sender's IP address for a moment to limit how many
reports come in (an IPv6 network counts as one sender), and does not put
it in the email. The limits are approximate and count per Cloudflare
location, not worldwide. Cloudflare handles the request and the email, so
it sees both, and keeps technical records of them for a limited time,
including the IP address.

The app counts a report as sent only on the answer `204`.

## Test

```bash
cd services/report && node --test
```

## Deploy (maintainers)

Live at `report.lychnion.com` since 2026-12-24. A new version is deployed
by hand from `main`; merging a pull request does not deploy it.

1. From this folder, on an up-to-date `main` (rate limits need wrangler
   4.36 or newer):

   ```bash
   git switch main && git pull && node --test
   ```

2. Check the account. The list must hold the account that has
   `lychnion.com`, and best only that one:

   ```bash
   npx wrangler@4 whoami
   ```

   If it is not in the list, run `npx wrangler@4 auth create <name>`, allow
   only the right account in the browser, and bind the sign-in to your
   folder with `npx wrangler@4 auth activate <name> <folder>`. If the list
   holds several accounts, set `CLOUDFLARE_ACCOUNT_ID` in your shell; do
   not commit it.

3. Deploy:

   ```bash
   npx wrangler@4 deploy
   ```

4. Send a report from the app with "test" in the comment, and check that
   the email arrives.

If the relay is set up again, for example in another account, first:

- The `lychnion.com` zone must be in that account, with Email Routing on,
  and the address that receives reports must be a verified destination
  address.
- If `lychnion.com` is also set up for Email Sending, turn its "Email
  preview" off: it keeps the full text of sent emails for days.
- The two rate limit `namespace_id`s in `wrangler.jsonc` must not be used
  by another Worker in the account.

Then follow the steps above. After step 3, set the receiving address with
`npx wrangler@4 secret put REPORT_TO`; until then, sending fails and the
app says so. It is a secret only to keep it out of this public repository.

A change in what a report holds, or in who handles it, needs an update of
the [privacy policy](https://lychnion.com/privacy/) before the app version
with it reaches anyone, testers included.
