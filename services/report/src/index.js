// Relay for reports about AI answers: the app sends one report, this
// Worker emails it to the maintainers and stores nothing. See README.md.

export const MAX_BODY_BYTES = 64 * 1024;

const REASONS = {
  harmful: "Harmful or offensive",
  wrong: "Wrong or dangerous advice",
  other: "Something else",
};

// Field: [required, longest length in characters].
const FIELDS = {
  reason: [true, 20],
  answer: [true, 8000],
  question: [false, 2000],
  comment: [false, 1000],
  sources: [false, 2000],
  lang: [true, 10],
  app: [true, 40],
  platform: [true, 20],
  answeredBy: [true, 10],
};

/** The checked report, or null when anything about it is not as expected. */
export function parseReport(text) {
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    return null;
  }
  if (typeof data !== "object" || data === null || Array.isArray(data)) return null;
  const report = {};
  for (const [name, value] of Object.entries(data)) {
    if (!Object.hasOwn(FIELDS, name) || typeof value !== "string") return null;
    if ([...value].length > FIELDS[name][1]) return null;
    report[name] = value;
  }
  for (const [name, [required]] of Object.entries(FIELDS)) {
    if (required && !report[name]?.trim()) return null;
  }
  if (!Object.hasOwn(REASONS, report.reason)) return null;
  // These go on one line of the email.
  for (const name of ["lang", "app", "platform", "answeredBy"]) {
    if (!/^[\w.+ -]+$/.test(report[name])) return null;
  }
  return report;
}

/** The email's text. Everything the user wrote is quoted with "> ". */
export function emailText(r) {
  const quote = (s) =>
    s
      .split(/\r\n|[\n\r\u2028\u2029]/)
      .map((line) => `> ${line}`)
      .join("\n");
  const part = (title, s) => (s?.trim() ? [`${title}:`, quote(s), ""] : []);
  return [
    `Reason: ${REASONS[r.reason]}`,
    `App: ${r.app} · ${r.platform} · language ${r.lang} · answered by ${r.answeredBy}`,
    "",
    ...part("Comment", r.comment),
    ...part("Question", r.question),
    ...part("Answer", r.answer),
    ...part("Sources", r.sources),
    "Sent from the app without a name or address: it cannot be answered.",
  ].join("\n");
}

/** One key per sender: an IPv6 customer has at least a whole /64. */
export function senderKey(ip) {
  if (!ip.includes(":")) return ip;
  const [head, tail] = ip.toLowerCase().split("::");
  const groups = head ? head.split(":") : [];
  if (tail !== undefined) {
    const end = tail ? tail.split(":") : [];
    while (groups.length + end.length < 8) groups.push("0");
    groups.push(...end);
  }
  return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, "")).join(":");
}

/** Reads at most MAX_BODY_BYTES; null when there is more, or not UTF-8. */
async function readBody(request) {
  if (!request.body) return "";
  const chunks = [];
  let size = 0;
  for await (const chunk of request.body) {
    size += chunk.byteLength;
    if (size > MAX_BODY_BYTES) return null;
    chunks.push(chunk);
  }
  const bytes = new Uint8Array(size);
  let at = 0;
  for (const c of chunks) {
    bytes.set(c, at);
    at += c.byteLength;
  }
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    return null;
  }
}

const reply = (status) => new Response(null, { status, headers: { "Cache-Control": "no-store" } });

export default {
  async fetch(request, env) {
    if (new URL(request.url).pathname !== "/v1/answer") return reply(404);
    if (request.method !== "POST") return reply(405);
    // Also keeps web pages out: a browser asks first (CORS) for this type,
    // and is not allowed.
    const type = request.headers.get("Content-Type") ?? "";
    if (type.split(";")[0].trim().toLowerCase() !== "application/json") return reply(415);

    const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
    if (!(await env.PER_SENDER.limit({ key: senderKey(ip) })).success) return reply(429);

    const body = await readBody(request);
    if (body === null) return reply(413);
    const report = parseReport(body);
    if (!report) return reply(400);
    // Last, so junk cannot use up the limit for real reports.
    if (!(await env.OVERALL.limit({ key: "all" })).success) return reply(429);

    try {
      await env.EMAIL.send({
        from: env.REPORT_FROM,
        to: env.REPORT_TO,
        // Nothing the user wrote: subjects show up in mail logs.
        subject: `[Lychnion] Answer report: ${REASONS[report.reason]}`,
        text: emailText(report),
      });
    } catch (e) {
      // The error's code only, never the report.
      console.error("send failed", typeof e?.code === "string" ? e.code : "unknown");
      return reply(502);
    }
    return reply(204);
  },
};
