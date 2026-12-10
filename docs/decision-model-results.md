# Decision model: Liquid AI d1-2B

Date: 2026-12-11. Can a small decision model tell whether the retrieved
passages answer a question, better than the cosine cut-off, and is it fast
enough on the Pixel 5a?

**Short answer:** it decides much better than the cut-off, on the Mac and
the phone alike. But on the Pixel 5a, a check over the passages takes
about 21 s, so it is too slow to run before every answer there. A check
over the question alone takes about 4 s.

## What d1-2B is

[d1-2B](https://huggingface.co/LiquidAI/d1-2B) (Liquid AI, LFM3 family,
1.9B parameters) is not a chat model. It takes a "state" (text or JSON)
and named questions, and returns typed answers with probabilities (yes/no,
a choice, a score) from one pass, without writing any text. It is the
open-weight, on-device counterpart of TypeSafe's Jev, which runs only as a
hosted API and so cannot work offline.

- File: `d1-2B-Q4_0.gguf`, 1.05 GB, from
  [LiquidAI/d1-2B-GGUF](https://huggingface.co/LiquidAI/d1-2B-GGUF).
- Runs in llama.cpp b11960 or newer through the server's `/v1/systemone`
  endpoint. Tested with b12977 (Homebrew `llama.cpp` 1.1.1, commit
  `1579b02`).
- Languages include Japanese and English.
- Licence: LFM Open License v1.0, not an open-source licence. Commercial
  use is allowed only below US$10 million annual revenue. Check before
  shipping or re-publishing the model.

## Test

The 37 questions in `lib/spike/eval_questions.dart`. For each question,
the top 4 passages by EmbeddingGemma cosine, using the vectors stored in
the three built packages (`jp.bousai.core`, `intl.firstaid.basics`,
`jp.outdoor.hiking`, all version 2026.11.10). This retrieval is close to
the app's but not the same: the app also uses full-text search and
compares English questions with Japanese passages too, and here English
questions that find a first-aid passage get its Japanese text (the
script reads translations, not that package's English original). d1 got
the question and the first 700 characters of each of the 4 passages
(only English translations are long enough to be cut) and was asked:

- *Do the passages contain the information needed to answer the user's
  question? Answer yes only if a passage directly answers it.* (yes/no)
- *How urgent is the user's situation?* (three levels)

A question counts as covered when it has expected sources and one of them
is among the 4 passages: 31 covered, 6 not covered. Script:
[tool/eval/d1_check.py](../tool/eval/d1_check.py). Raw results:
[macOS](spike-results/macos-d1-2b-q4_0.json),
[Pixel 5a](spike-results/pixel5a-d1-2b-q4_0.json).

## Decisions

| | Covered kept | Not covered let through |
|---|---|---|
| Cosine cut-off 0.70 (top passage) | 31 / 31 | **4 / 6** |
| d1-2B, P(yes) ≥ 0.3 | 28 / 31 | **0 / 6** |
| d1-2B, P(yes) ≥ 0.5 | 27 / 31 | 0 / 6 |

- **Separation:** AUC 0.99 for d1, 0.95 for the top cosine. Every
  question that is not covered scored 0.20 or less (typhoon windows 0.06,
  earthquake insurance 0.04, pets at the shelter 0.02, fire extinguisher
  0.04).
- **The covered questions d1 rejected at 0.3 are mostly fair:**
  - マムシ (0.10): the passages are about snake bites in general, not
    マムシ.
  - 噴火警戒レベル3 (0.12) and "10 things to take to the shelter" (0.21):
    Gemma's own answers in spike 6 (with partly different passages) also
    said the sources do not answer these (the list and the level 3
    actions are not in them).

  So these low scores point at real gaps in the passages rather than
  plain errors. At 0.5, "lost in the mountains without a signal" (0.38)
  is rejected too, and that is a real miss: two of its 4 passages came
  from the expected source. The thresholds were read off this small set only.
- **Urgency did not work well:** "shaking right now" and "heavy bleeding"
  came out as "not life-threatening", heatstroke first aid as "life in
  danger". Not usable without better wording and its own test set.
- **The Pixel gave the same decisions as the Mac** (largest difference in
  P(yes): 0.006).

## Speed

| | MacBook Pro M4 Max (GPU) | Pixel 5a (CPU, 4 threads) |
|---|---|---|
| Reading, d1-2B (llama-bench, 720 tokens) | – | 42 tokens/s |
| Reading, Gemma 4 E2B (same test) | – | 61 tokens/s |
| Check over question + 4 passages (470 to 1,270 tokens, median 720) | median 0.24 s | **median 21 s, 11 to 40 s** |
| Check over the question only (about 120 tokens) | – | about 3.7 s |

d1 reads more slowly than Gemma E2B on the phone's CPU. The phone warmed
from 28 °C to 33 °C during the run, which probably explains some of the
slowest calls. The question-only check was two manual calls (hazard as a
choice, "in danger right now?" as yes/no); both answers were sensible
(tsunami / 0.78 for shaking by the sea, earthquake / 0.19 for earthquake
insurance), but two calls are no test.

## What this means

- **On old phones, a passage check before every answer costs too much.**
  It would add about 20 s to answers that already take about 48 s. It
  only saves time for questions the sources cannot answer, where the app
  could refuse at once instead of running Gemma.
- **A question-only check is affordable** (about 4 s) and could pick the
  map mode and the fixed safety lines before Gemma finishes. It needs its
  own test set first, especially for danger.
- **The passage check fits the base (shelter computer) and the desktop
  app**, where it takes well under a second.
- **Memory:** d1 needs about 1 GB more, on a phone where Gemma already
  uses about 2.2 GB and Android closes the app easily.

## Setup notes (Android)

llama.cpp b12977 was built with the NDK (r28) for `arm64-v8a`,
`-march=armv8.2-a+dotprod+fp16`, without OpenMP, and run from
`/data/local/tmp` over adb (`adb forward tcp:8093 tcp:8093`, then
`d1_check.py --d1 http://127.0.0.1:8093/v1/systemone`). The embedding
server ran on the Mac for both runs, so both got the same passages and
the phone timings are d1 only. The phone's existing Gemma file was read
in place; the app and its data were not changed. The test files were
removed afterwards and "stay awake while charging" was set back to 0.
