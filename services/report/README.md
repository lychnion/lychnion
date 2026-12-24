# Report relay

A small Cloudflare Worker. The app's "Report this answer" sends one report
to `https://report.lychnion.com/v1/answer`; the Worker checks it and emails
it to the maintainers. The Worker stores nothing: no database, and Workers
Logs are off. The email stays in the maintainers' mailbox, and Cloudflare
keeps its own delivery records (such as time, sender, receiver, subject).

## What a report holds

What is wrong (one of three choices), the answer, the titles of its
sources, the app version, the language, the type of device (such as
`android`), and whether a base answered. The question and a comment only
if the user adds them. No name, contact details, position or ID.

The Worker uses the sender's IP address for a moment to limit how many
reports come in (an IPv6 network counts as one sender), and does not put
it in the email. The limits are approximate and count per Cloudflare
location, not worldwide. Cloudflare handles the
request and the email, so it sees both.

The app counts a report as sent only on the answer `204`.

## Test

```bash
cd services/report && node --test
```

## Deploy (maintainers)

Live at `report.lychnion.com` since 2026-12-24. A new version is deployed
by hand from `main`; merging a pull request does not deploy it.

Check the account first: `whoami` must show the one that holds
`lychnion.com`. If it does not, sign in to that account with
`npx wrangler@4 auth create <name>` and bind it to your folder with
`npx wrangler@4 auth activate <name> <folder>`.

From this folder (rate limits need wrangler 4.36 or newer):

```bash
npx wrangler@4 whoami
npx wrangler@4 deploy
```

Then send one marked test report and check that the email arrives.

If the relay is set up again, for example in another account:

1. In Cloudflare, `lychnion.com` must have Email Routing on, and the
   address that receives reports must be a verified destination address.
2. If `lychnion.com` is also set up for Email Sending, turn its "Email
   preview" off: it keeps the full text of sent emails for days.
3. The two rate limit `namespace_id`s in `wrangler.jsonc` must not be used
   by another Worker in the account.
4. Deploy, then set the receiving address with
   `npx wrangler@4 secret put REPORT_TO`. It is a secret only to keep it
   out of this public repository.

A change in what a report holds, or in who handles it, needs an update of
the [privacy policy](https://lychnion.com/privacy/) before the app version
with it reaches anyone, testers included.
