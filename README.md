# Capstone 04 starter kit — SecureLife claims service

Capstone brief: **Capstone 04 – Claims Processing** (PDF from your trainer).

> **You do not write or change application code.** Everything under `app/` is provided. You containerise it, deploy
> it to AWS and Azure, secure it, automate it, monitor it, break it on purpose, and tear it down.

## What the application does

Policyholders file claims and upload evidence (JPG/PNG/PDF up to 5 MB, checked by file content, not extension). Files go to S3 with SSE-KMS on every upload, or to a private Azure Blob container through the VM's managed identity. Downloads are time-limited links (pre-signed URL / user-delegation SAS). Policy numbers are masked in logs; names and phone numbers are never logged. If storage or the key is unavailable the API returns 503 and writes nothing.

## What's in this kit

| Path | What it is |
|---|---|
| `app/` | Application source: `main.py`, `platform_lib.py` (shared logging/secrets/storage helpers) |
| `requirements.txt` | Python dependencies (pinned) |
| `scripts/` | Smoke tests, scenario tests and k6 load scripts |
| `README.md` | This file |

You add: `Dockerfile`, `.dockerignore`, `infra/aws`, `infra/azure`, `.github/workflows/`, and the evidence folders listed in your brief.

## Run it locally first (no Docker)

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
KIT=$PWD; cd app && GIT_SHA=local uvicorn main:app --host 0.0.0.0 --port 8080
# new terminal, from the kit root:
./scripts/smoke.sh http://localhost:8080
```

## How to run it in a container (what your Dockerfile must achieve)

- Python 3.12 base image; install `requirements.txt`; copy `app/` into the working directory.
- Start command: `uvicorn main:app --host 0.0.0.0 --port <PORT>` (use the port your trainer assigned).
- Run as a non-root user; add a `HEALTHCHECK` on the health path; pass `GIT_SHA` as a build argument → environment variable.
- Logs go to stdout as JSON — don't write log files.

## Settings (environment variables)

| Variable | Purpose | Default |
|---|---|---|
| `EVIDENCE_BUCKET + KMS_KEY_ID` | AWS: bucket name and CMK ARN/ID (objects stored under evidence/) | — |
| `EVIDENCE_ACCOUNT + EVIDENCE_CONTAINER` | Azure: storage account and container (identity needs Storage Blob Data Contributor + Storage Blob Delegator) | — / evidence |
| `LINK_TTL_SECONDS` | Lifetime of download links | 300 |
| `GIT_SHA` | Short commit SHA, reported by /version | unknown |
| `IMAGE_DIGEST` | Image digest you deployed (set by your pipeline), reported by /version | unknown |
| `CLOUD / REGION` | aws or azure / region name, reported by /version and in every log line | local |
| `LOG_FORMAT` | json (one JSON object per line on stdout) or text | json |
| `SEED` | Your learner seed from the trainer; makes your synthetic data unique | 1000 |
| `FAULT_RATE` | 0.0–1.0 share of API requests that return 500 (never /health or /version) | 0 |

## Endpoints you will test (not build)

| Endpoint | Behaviour |
|---|---|
| `GET /health · GET /version` | ops |
| `POST /claims` | create; policyNo format POL-nnnnnnnn |
| `POST /claims/{id}/evidence` | multipart field 'file'; 201 · 413 too big · 415 wrong type · 503 key/storage unavailable |
| `GET /claims/{id}/evidence/{n}` | returns {url, expiresInSeconds} |
| `PATCH /claims/{id}/decision` | APPROVED / REJECTED (+reason) |

Seed data: evidence-pack/ holds valid samples, a disguised .exe (invoice.jpg) and pii-values.txt (values that must never appear in logs).

## Scripts

| Script | Purpose |
|---|---|
| `scripts/smoke.sh BASE_URL` | 11 checks incl. size/type rejection |
| `scripts/pii-check.sh exported-logs.txt` | searches exported logs for seeded PII; must find 0 |
| `scripts/load.js (k6)` | claim-creation load |

All shell scripts need `bash`, `curl` and `python3`. k6 scripts need [k6](https://k6.io). Run scripts from the kit root.

## Rules

- Never commit secrets, key files or `local-secrets/`. Run `gitleaks detect` before every push.
- Synthetic data only. Deploy only in your approved sandbox, regions and budget.
