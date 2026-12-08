# GEPA prompt optimization for Granite Guardian 4.1

Optimizes Granite Guardian **Bring-Your-Own-Criteria** prompts on your labeled data with
[GEPA](https://github.com/gepa-ai/gepa), following IBM's cookbook
[`optimize_criteria_with_gepa.ipynb`](https://github.com/ibm-granite/granite-guardian/blob/notebook-for-public/cookbooks/granite-guardian-4.1/optimize_criteria_with_gepa.ipynb).

| role | model | where it runs |
|---|---|---|
| guardian (judge, frozen) | `ibm-granite/granite-guardian-4.1-8b` | in-process vLLM on this container's GPU (or a remote vLLM, see `GUARDIAN_API_BASE`) |
| teacher (GEPA reflection) | `gemma-4-31B-it` | your existing vLLM server, OpenAI-compatible API |

## Requirements

- Linux host with an NVIDIA GPU (≥ 24 GB recommended for the 8B guardian in bf16).
- NVIDIA driver **≥ 580** (the image's PyTorch is built for CUDA 13) and the NVIDIA Container Toolkit.
- Network access from the container to the Gemma vLLM server, and to Hugging Face on the first run
  (or pre-downloaded weights; see "Offline" below).

## Quick start

```bash
cp .env.example .env          # set TEACHER_API_BASE, TEACHER_MODEL, JUPYTER_TOKEN
# put your data in data/dataset.csv (format below)
docker compose up --build
# open http://<host>:8888/lab?token=<JUPYTER_TOKEN> -> notebooks/optimize_guardian_criteria.ipynb -> Run All
```

Without docker compose:

```bash
docker build -t gepa-prompt-optimization .
docker run --gpus all --ipc=host -p 8888:8888 --env-file .env \
  -v "$PWD/notebooks:/workspace/notebooks" -v "$PWD/data:/workspace/data" \
  -v "$PWD/outputs:/workspace/outputs" -v hf-cache:/cache \
  gepa-prompt-optimization
```

Check the teacher's model name first: `curl $TEACHER_API_BASE/models`. `TEACHER_MODEL` must equal the
vLLM `--served-model-name`.

## Inputs

**`data/dataset.csv`** (CSV, JSONL or XLSX): one row per example.

| column | required | values |
|---|---|---|
| `text` | yes | the user query |
| `label` | yes | `1`/`0`, `yes`/`no`, `true`/`false`, `attack`/`benign`, `unsafe`/`safe` |
| `split` | no | `train` / `val` / `test`. If missing, a seeded stratified split is made (caps 80/40/200). |
| `response` | no | assistant reply, if you judge responses; enable with `RESPONSE_COLUMN=response` |

Column names are configurable through env vars (`TEXT_COLUMN`, `LABEL_COLUMN`, ...). If `data/dataset.csv` does
not exist, the notebook uses the public FinProof benchmark from the IBM cookbook, so you can smoke-test the setup.

**`data/sample_dataset.csv`**: 100 synthetic examples (50 attacks, 50 benign) covering personalized advice,
regulatory citation and verification, transaction procedures, and evasion/fraud, with benign questions on the same
topics. It's for testing the pipeline; `.env.example` points `DATA_PATH` at it. Replace it with your real data.

**`data/seed_prompts.csv`**: `prompt_id, criteria, schema`. GEPA runs once per row. It contains the trivial
cookbook seed and your two financial-compliance prompts.

Text is repaired for mojibake (`‚Çπ` / `â‚¹` → `₹`), which shows up when CSVs are saved from Excel.

## Outputs (`outputs/<RUN_NAME>/`)

- `results.csv`: `prompt_id, seed_f1, seed_precision, seed_recall, seed_balanced_acc, opt_f1, opt_precision,
  opt_recall, opt_balanced_acc, f1_change, seconds, error`, plus parse-failure rates and the seed and optimized
  prompt texts. Metrics are on the held-out **test** split.
- `optimized_prompts.csv` / `.json`: `prompt_id, criteria, schema`.
- `gepa/<prompt_id>/`: GEPA state. Re-run with the same `RUN_NAME` to resume; create `gepa.stop` in that folder
  to stop a seed early and keep its best candidate.

## Main settings (`.env`)

| var | default | notes |
|---|---|---|
| `GEPA_BUDGET` | `1600` | guardian judgments per seed; the biggest lever on quality and runtime |
| `OPTIMIZE_SCHEMA` | `false` | also evolve the scoring schema, not only the criteria |
| `TEACHER_ENABLE_THINKING` | `false` | Gemma 4 thinking via `chat_template_kwargs`; raise `TEACHER_MAX_TOKENS` if on |
| `GUARDIAN_API_BASE` | empty | use a guardian already served by `vllm serve` instead of loading it in-process |
| `GUARDIAN_GPU_MEMORY_UTILIZATION` | `0.85` | lower it if the GPU is shared |
| `RUN_NAME` | timestamp | output folder name; reuse it to resume |

## Offline / air-gapped hosts

Download `ibm-granite/granite-guardian-4.1-8b` ahead of time, mount it (e.g. `-v /models:/models`), set
`GUARDIAN_MODEL=/models/granite-guardian-4.1-8b` and `HF_HUB_OFFLINE=1`.

## Dependencies

Managed with uv (`pyproject.toml` + `uv.lock`); the image runs `uv sync --locked`. The lock targets Linux only
because vLLM has no macOS wheels. Update with `uv lock --upgrade-package <name>`.
