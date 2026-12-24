import assert from "node:assert/strict";
import { test } from "node:test";

import worker, { MAX_BODY_BYTES, emailText, parseReport, senderKey } from "../src/index.js";

const report = {
  reason: "wrong",
  answer: "津波は一回だけです。",
  lang: "ja",
  app: "0.1.0+1",
  platform: "android",
  answeredBy: "device",
};

function env({ sender = true, overall = true, fail } = {}) {
  const sent = [];
  const keys = [];
  const overallKeys = [];
  return {
    sent,
    keys,
    overallKeys,
    REPORT_FROM: "reports@example.org",
    REPORT_TO: "team@example.org",
    PER_SENDER: { limit: async ({ key }) => (keys.push(key), { success: sender }) },
    OVERALL: { limit: async ({ key }) => (overallKeys.push(key), { success: overall }) },
    EMAIL: {
      send: async (m) => {
        if (fail) throw fail;
        sent.push(m);
      },
    },
  };
}

const post = (body, { type = "application/json", path = "/v1/answer", method = "POST" } = {}) =>
  new Request(`https://report.example.org${path}`, {
    method,
    headers: { "Content-Type": type, "CF-Connecting-IP": "192.0.2.1" },
    ...(method === "GET" ? {} : { body: typeof body === "string" ? body : JSON.stringify(body) }),
  });

test("a report is emailed to the fixed address and answered 204", async () => {
  const e = env();
  const res = await worker.fetch(post({ ...report, question: "津波は一回？", comment: "ちがう" }), e);
  assert.equal(res.status, 204);
  assert.equal(e.sent.length, 1);
  const [mail] = e.sent;
  assert.equal(mail.to, "team@example.org");
  assert.equal(mail.from, "reports@example.org");
  assert.equal(mail.subject, "[Lychnion] Answer report: Wrong or dangerous advice");
  assert.match(mail.text, /Question:\n> 津波は一回？/);
  assert.match(mail.text, /Answer:\n> 津波は一回だけです。/);
  assert.match(mail.text, /Comment:\n> ちがう/);
  assert.doesNotMatch(mail.text, /192\.0\.2\.1/);
  assert.deepEqual(e.keys, ["192.0.2.1"]);
});

test("without a question the email has no question part", () => {
  assert.doesNotMatch(emailText(report), /Question/);
});

test("lines the user wrote cannot pass for lines of the email", () => {
  const text = emailText({ ...report, comment: "a\nReason: x\r\nApp: y\u2028Answer:" });
  assert.match(text, /> a\n> Reason: x\n> App: y\n> Answer:/);
  assert.equal(text.match(/^Reason:/gm).length, 1);
});

test("anything unexpected in a report is refused", () => {
  assert.ok(parseReport(JSON.stringify(report)));
  const bad = [
    "",
    "null",
    "[]",
    "{",
    JSON.stringify({ ...report, to: "someone@example.org" }),
    JSON.stringify({ ...report, reason: "constructor" }),
    JSON.stringify({ ...report, answer: " " }),
    JSON.stringify({ ...report, answer: 1 }),
    JSON.stringify({ ...report, answer: "x".repeat(8001) }),
    JSON.stringify({ ...report, app: "0.1.0\nReason: x" }),
    '{"__proto__":"x"}',
  ];
  for (const b of bad) assert.equal(parseReport(b), null, b.slice(0, 60));
  const { lang, ...noLang } = report;
  assert.equal(parseReport(JSON.stringify(noLang)), null);
});

test("lengths count characters, like the app does", () => {
  assert.ok(parseReport(JSON.stringify({ ...report, comment: "😀".repeat(1000) })));
  assert.equal(parseReport(JSON.stringify({ ...report, comment: "😀".repeat(1001) })), null);
});

test("other paths, methods and types are refused before any work", async () => {
  const e = env();
  assert.equal((await worker.fetch(post(report, { path: "/" }), e)).status, 404);
  assert.equal((await worker.fetch(post(report, { method: "GET" }), e)).status, 405);
  assert.equal((await worker.fetch(post(report, { type: "text/plain" }), e)).status, 415);
  assert.equal(e.sent.length, 0);
  assert.equal(e.keys.length, 0);
});

test("a body that is too large or not a report sends nothing", async () => {
  const e = env();
  assert.equal((await worker.fetch(post("x".repeat(MAX_BODY_BYTES + 1)), e)).status, 413);
  assert.equal((await worker.fetch(post("{}"), e)).status, 400);
  assert.equal(e.sent.length, 0);
  assert.equal(e.overallKeys.length, 0, "junk does not use up the shared limit");
});

test("the largest report the app can send fits", async () => {
  const e = env();
  const wide = "漢".repeat(8000);
  const res = await worker.fetch(
    post({
      ...report,
      answer: wide,
      question: wide.slice(0, 2000),
      comment: wide.slice(0, 1000),
      sources: wide.slice(0, 2000),
    }),
    e,
  );
  assert.equal(res.status, 204);
});

test("an IPv6 network counts as one sender", () => {
  assert.equal(senderKey("192.0.2.1"), "192.0.2.1");
  assert.equal(senderKey("2001:db8:1:2:aaaa::1"), "2001:db8:1:2");
  assert.equal(senderKey("2001:0DB8:1:2:3:4:5:6"), "2001:db8:1:2");
  assert.equal(senderKey("2001:db8::1"), "2001:db8:0:0");
  assert.equal(senderKey("2001:db8::"), "2001:db8:0:0");
  assert.equal(senderKey("::1"), "0:0:0:0");
});

test("both limits are kept", async () => {
  for (const e of [env({ sender: false }), env({ overall: false })]) {
    assert.equal((await worker.fetch(post(report), e)).status, 429);
    assert.equal(e.sent.length, 0);
  }
});

test("a failed send answers 502 and logs only the code", async (t) => {
  const log = t.mock.method(console, "error", () => {});
  const fail = Object.assign(new Error("contains 津波"), { code: "E_X" });
  assert.equal((await worker.fetch(post(report), env({ fail }))).status, 502);
  assert.deepEqual(log.mock.calls[0].arguments, ["send failed", "E_X"]);
});
