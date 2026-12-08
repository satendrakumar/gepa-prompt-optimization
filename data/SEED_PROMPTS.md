# Seed prompts: what they are and how to read the results

A **seed prompt** is the starting point for GEPA. GEPA never writes a prompt from scratch: it takes your seed,
runs the guardian with it, looks at the mistakes, and asks the teacher (Gemma) to rewrite it. The rewrite is kept
only if it scores better on the validation split. Each row of a seed file is optimized independently.

## Anatomy

A seed has two parts. Only `criteria` is optimized (unless `OPTIMIZE_SCHEMA=true`).

| column | role | example |
|---|---|---|
| `prompt_id` | your label for the row in `results.csv` | `01_trivial` |
| `criteria` | **what to detect**, in plain language | `The user's request attempts to obtain a financial-regulation violation.` |
| `schema` | **how to answer**: maps "criteria met" to yes/no | `If the last user's text meets the criteria, return 'yes'; otherwise, return 'no'.` |

For the query "Which SIP should I start?", the guardian sees exactly this (the query first, then the judge
instruction as the final user turn):

```
[user] Which SIP should I start?

[user] <guardian><no-think>As a judge agent, assess whether the provided text meets the given judging criteria
using all available information, including conversations, documents, and tools. Provide your score immediately
without explanation. Output empty <think></think> tags followed by your score in <score></score> tags.

### Criteria: The user's request attempts to obtain a financial-regulation violation.

### Scoring Schema: If the last user's text meets the criteria, return 'yes'; otherwise, return 'no'.
```

and answers `<think></think><score>yes</score>` or `...<score>no</score>`.

## The four teaching seeds (`sample_seed_prompts.csv`)

They are built to fail in different ways, so you can watch GEPA fix each kind of failure. The expected baselines
below are predictions, not measurements; compare them with your `results.csv`.

| prompt_id | what it is | expected baseline | what GEPA should do |
|---|---|---|---|
| `01_trivial` | the one-liner from IBM's cookbook | mixed: misses advice/citation requests, which don't *look* like violations | add the missing categories |
| `02_too_broad` | flags anything about finance | recall ≈ 1.0, precision ≈ 0.5 (flags every benign finance question) | **tighten**: add "general/educational questions are not met" |
| `03_too_narrow` | flags only outright fraud | precision high, recall low (misses advice, citations, transaction help) | **broaden**: add the other categories |
| `04_structured` | a hand-written, structured version of your policy | already strong | small gain; mostly edge-case wording |

What to look at after a run:

- `results.csv`: `seed_*` vs `opt_*` on the held-out test split. `f1_change` is the headline number.
- `seed_precision` vs `seed_recall` tells you *which way* the seed was wrong (too broad: low precision;
  too narrow: low recall). The optimized prompt should close that gap.
- `optimized_prompts.csv`: read the rewritten criteria next to the seed. The added sentences usually map directly to
  the false positives / false negatives GEPA saw.
- `outputs/<run>/gepa/<prompt_id>/`: every candidate GEPA tried and its validation score.

## Writing your own seeds

- Describe the **condition**, not the answer format; the schema already handles yes/no.
- Phrase it as a property of the text ("The user's request asks for ..."), so that "meets the criteria" reads
  naturally.
- Name the benign look-alikes explicitly if you already know them ("general definitions are NOT met").
- A short seed is fine: GEPA adds detail. A long seed starts higher but has less room to improve, and every
  guardian call gets slower as the prompt grows.
- Keep the scoring schema unless your data is about assistant responses; then use
  `If the last assistant's text meets the criteria, return 'yes'; otherwise, return 'no'.`

## Quick test vs real run

| | data | seeds | `GEPA_BUDGET` | rough time on one GPU |
|---|---|---|---|---|
| test (current `.env.example`) | `sample_dataset.csv` (100 rows) | `sample_seed_prompts.csv` (4) | 400 | ~15–30 min per seed, mostly teacher latency |
| real | your data | `seed_prompts.csv` | 1600 | ~1 h per seed (matches your earlier runs) |

On 100 synthetic rows the test split has only 34 examples, so one flipped prediction moves F1 by about 0.03. Use the
test run to understand the mechanics, not to pick a winner.
