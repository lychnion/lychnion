#!/usr/bin/env python3
"""Ask Liquid AI's d1-2B decision model whether the retrieved passages answer each eval question.

Usage:
  python3 -I tool/eval/d1_check.py OUT.json [--d1 http://127.0.0.1:8092/v1/systemone]
      [--embed http://127.0.0.1:8091/embedding] [--packages ../lychnion-data/build/packages]

Needs two llama.cpp servers (b11960 or newer for d1):
  llama-server -m embeddinggemma-2-Q8_0.gguf --embedding --pooling mean --port 8091 -c 2048 -ub 2048 -b 2048
  llama-server -m d1-2B-Q4_0.gguf --port 8092 -b 8192 -ub 8192 -c 8192
The d1 server can run on a phone: `adb forward tcp:8093 tcp:8093`, then pass
--d1 http://127.0.0.1:8093/v1/systemone (the embedding server stays on the computer).
See docs/decision-model-results.md.

Retrieval is cosine only (EmbeddingGemma vectors stored in the built packages, top 4); the app's
hybrid retriever also uses full-text search and compares across languages. Each passage is cut to
its first 700 characters (only English translations are that long). A question counts as covered ("truth") when it has
expected sources in lib/spike/eval_questions.dart and one of them is among the 4 passages.
"""
import argparse
import json
import math
import os
import pathlib
import re
import sqlite3
import struct
import sys
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
QFILE = os.path.join(REPO, "lib", "spike", "eval_questions.dart")
PKGS = ["jp.bousai.core", "intl.firstaid.basics", "jp.outdoor.hiking"]
MODEL = "embeddinggemma-2-Q8_0.gguf"
QUERY_PREFIX = "task: search result | query: "  # flutter_edge_ai TaskType.retrievalQuery
TOP_K = 4

D1_QUESTIONS = {
    "covered": {
        "type": "noul",
        "instructions": "Do the passages contain the information needed to answer the user's question? "
        "Answer yes only if a passage directly answers it.",
    },
    "urgency": {
        "type": "score",
        "instructions": "How urgent is the user's situation?",
        "criteria": [
            "Planning ahead, no danger now",
            "Problem now but not life-threatening",
            "Life in danger right now",
        ],
    },
}


def post(url, body):
    req = urllib.request.Request(url, json.dumps(body).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r:
        return json.load(r)


def questions():
    src = open(QFILE, encoding="utf-8").read()
    out = []
    pattern = r"EvalQuestion\(\s*'((?:[^'\\]|\\.)*)',\s*\[([^\]]*)\](?:,\s*lang:\s*'(\w+)')?"
    for m in re.finditer(pattern, src):
        text = m.group(1).replace("\\'", "'")  # the only Dart escape the questions use today
        out.append({"q": text, "expected": re.findall(r"'([^']+)'", m.group(2)), "lang": m.group(3) or "ja"})
    declared = src.count("EvalQuestion(") - 1  # minus the class constructor
    if len(out) != declared:
        sys.exit(f"parsed {len(out)} of {declared} questions in {QFILE}: update the pattern")
    return out


def ro(path):
    return pathlib.Path(path).resolve().as_uri() + "?mode=ro"


def norm(v):
    n = math.sqrt(sum(x * x for x in v)) or 1.0
    return [x / n for x in v]


def passages(pkg_dir):
    rows = []
    for p in PKGS:
        path = os.path.join(pkg_dir, p + ".sqlite")
        if not os.path.exists(path):
            sys.exit(f"package not found: {path}")
        db = sqlite3.connect(ro(path), uri=True)
        texts = {}
        try:
            for pid, lang, h, t in db.execute("select passage_id, lang, heading, text from passage_texts"):
                texts[(pid, lang)] = (h, t)
        except sqlite3.OperationalError:  # package without translations
            pass
        for pid, sid, h, t in db.execute("select id, source_id, heading, text from passages"):
            for model, lang in ((MODEL, "ja"), (MODEL + "@en", "en")):
                v = db.execute("select vec from vectors where model=? and passage_id=?", (model, pid)).fetchone()
                if not v:
                    continue
                heading, text = (h, t) if lang == "ja" else texts.get((pid, "en"), (h, t))
                rows.append({
                    "source": sid, "lang": lang, "heading": heading, "text": text,
                    "vec": norm(struct.unpack(f"<{len(v[0]) // 4}f", v[0])),
                })
        db.close()
    return rows


def versions(pkg_dir):
    out = {}
    for p in PKGS:
        db = sqlite3.connect(ro(os.path.join(pkg_dir, p + ".sqlite")), uri=True)
        row = db.execute("select value from meta where key='version'").fetchone()
        out[p] = row[0] if row else None
        db.close()
    return out


def embed(url, text):
    r = post(url, {"content": QUERY_PREFIX + text})
    e = r[0]["embedding"] if isinstance(r, list) else r["embedding"]
    return norm(e[0] if isinstance(e[0], list) else e)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--d1", default="http://127.0.0.1:8092/v1/systemone")
    ap.add_argument("--embed", default="http://127.0.0.1:8091/embedding")
    ap.add_argument("--packages", default=os.path.join(REPO, "..", "lychnion-data", "build", "packages"))
    ap.add_argument("--platform", default="", help="recorded in the output, e.g. 'Pixel 5a, CPU, 4 threads'")
    ap.add_argument("--model", default="d1-2B-Q4_0.gguf", help="recorded in the output")
    args = ap.parse_args()

    qs, ps = questions(), passages(args.packages)
    print(len(qs), "questions,", len(ps), "passage vectors", file=sys.stderr)
    run = {"platform": args.platform, "model": args.model, "embedding_model": MODEL, "top_k": TOP_K,
           "date": time.strftime("%Y-%m-%d"), "packages": versions(args.packages), "questions": D1_QUESTIONS, "results": []}
    results = run["results"]
    for q in qs:
        qv = embed(args.embed, q["q"])
        pool = [p for p in ps if p["lang"] == q["lang"]] or ps
        scored = sorted(((sum(a * b for a, b in zip(qv, p["vec"])), p) for p in pool), key=lambda x: -x[0])[:TOP_K]
        top = [{"cos": round(c, 3), "source": p["source"], "heading": p["heading"], "text": p["text"][:700]}
               for c, p in scored]
        truth = bool(q["expected"]) and any(t["source"] in q["expected"] for t in top)
        state = {"question": q["q"], "passages": [{"heading": t["heading"], "text": t["text"]} for t in top]}
        t0 = time.time()
        r = post(args.d1, {"state": state, "questions": D1_QUESTIONS})
        ms = (time.time() - t0) * 1000
        a = r["answers"]
        res = {
            "q": q["q"], "lang": q["lang"], "expected": q["expected"], "truth": truth,
            "top_cos": top[0]["cos"], "retrieved": [t["source"] for t in top],
            "p_covered": a["covered"].get("noul"), "urgency": a["urgency"], "ms": round(ms),
            "input_tokens": r.get("usage", {}).get("input_tokens"),
        }
        print(json.dumps({k: res[k] for k in ("truth", "p_covered", "top_cos", "ms", "q")}, ensure_ascii=False),
              file=sys.stderr)
        results.append(res)
        tmp = args.out + ".tmp"  # saved after every question: a phone run is slow
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(run, f, ensure_ascii=False, indent=1)
        os.replace(tmp, args.out)


if __name__ == "__main__":
    main()
