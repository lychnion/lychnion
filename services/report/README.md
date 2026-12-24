# Report relay

A small Cloudflare Worker. The app's "Report this answer" sends one report
to `https://report.lychnion.com/v1/answer`; the Worker checks it and emails
it to the maintainers. It keeps nothing: no database, and Workers Logs are
off.

## What a report holds

What is wrong (one of three choices), the answer, the titles of its
sources, the app version, the language, the type of device (such as
`android`), and whether a base answered. The question and a comment only
if the user adds them. No name, address, position or ID.

The Worker uses the sender's IP address for a moment to limit how many
reports come in, and does not put it in the email. Cloudflare handles the
request and the email, so it sees both.

The app counts a report as sent only on the answer `204`.

## Test

```bash
cd services/report && node --test
```

## Deploy (maintainers)

Not deployed yet. Before the first deployment:

1. In Cloudflare, `lychnion.com` must have Email Routing on, and the
   address that receives reports must be a verified destination address.
2. The two rate limit `namespace_id`s in `wrangler.jsonc` must not be used
   by another Worker in the account.
3. Update the privacy policy on lychnion.com before an app with reporting
   reaches users.

Then, from this folder:

```bash
npx wrangler deploy
npx wrangler secret put REPORT_TO
```

`REPORT_TO` is the receiving address. It is a secret only to keep it out
of this public repository. Send one report from the app and check that it
arrives.
