# AuraRetail UPI: Semantic Grounding with Google Cloud Knowledge Catalog

> **Google Cloud Skill Ville Challenge Submission** — Extended implementation of *Agent-Ready Data Prep: Semantic Enrichment, Unstructured Grounding & Context Sets in Google Cloud Knowledge Catalog*, featuring an **Indian Retail & UPI Refund Compliance** extension and an agent-ready `SKILL.md`.

---

## Overview

This repository extends the base AuraRetail Knowledge Catalog architecture with an **Indian Retail & UPI Refund Compliance** use case (`IN-UPI-POL-2026-01`). It demonstrates how structured BigQuery tables, unstructured policy documents, serverless data profiling and AutoDQ quality scans, Business Glossaries, bounded Knowledge Studio Context Sets, and programmatic agent grounding (`LookupContext` REST API and Remote MCP Server) work together to produce policy-accurate analytics.

---

## What Was Extended

| Component | File | Purpose |
| :--- | :--- | :--- |
| Agent Skill | `.agents/skills/auraretail-upi-kc-lab/SKILL.md` | Agent-readable skill instructions covering the end-to-end Knowledge Catalog deployment, UPI extension, and verification workflow. |
| Unstructured UPI Policy | `knowledge_signals/upi_refund_policy_in.md` | Defines `IN-UPI-POL-2026-01`: instant auto-reversal (`<= ₹2,500`), T+1 manual reconciliation (`> ₹2,500`), VIP dispute eligibility, and excluded categories (`Beauty`, `Gift Cards`). |
| UPI Transactions Table | `sql/01_create_upi_tables.sql` | Creates and seeds `auraretail_ds.upi_transactions` in BigQuery (`US`) with Indian retail test records including a negative POS reversal glitch (`UPI-1005`). |
| Custom AutoDQ Rules | `infra/dq_specs/upi_refunds_dq_spec.json` | Validates `upi_txn_id` uniqueness, `customer_id` completeness, valid `upi_status` values, and positive `amount_inr` range (`1` to `100000`). |
| Grounded UPI Refund SQL | `sql/02_grounded_upi_refund_query.sql` | Computes eligible instant auto-reversals vs. T+1 manual reviews per region using `IN-UPI-POL-2026-01` rules. |
| Grounded Q3 Executive SQL | `sql/02_grounded_5pm_query.sql` | Base AuraRetail Q3 FY2026 VIP net revenue query excluding adjusted/glitch orders and `Beauty` exclusions (`FIN-POL-2026-04`). |

---

## Repository Structure

```text
auraretail-upi-knowledge-catalog/
├── .agents/
│   └── skills/
│       └── auraretail-upi-kc-lab/
│           └── SKILL.md
├── infra/
│   ├── dq_specs/
│   │   ├── orders_dq_spec.json
│   │   └── upi_refunds_dq_spec.json
│   ├── 01_enable_apis_and_iam.sh
│   ├── 02_upload_unstructured_signals.sh
│   ├── 03_run_profiling_and_dq_scans.sh
│   └── 04_setup_glossary_and_templates.py
├── knowledge_signals/
│   └── upi_refund_policy_in.md
├── scripts/
│   ├── 01_lookup_context_demo.py
│   └── 02_remote_mcp_discovery.py
├── sql/
│   ├── 01_create_upi_tables.sql
│   ├── 02_grounded_5pm_query.sql
│   └── 02_grounded_upi_refund_query.sql
├── .env.example
├── .gitignore
├── LICENSE
└── README.md
```

---

## Architecture & Implementation Details

### 1. Security & 3-Identity IAM Model
`infra/01_enable_apis_and_iam.sh` enables the required Google Cloud APIs and configures least-privilege IAM role separation with `--condition=None`:
- **End User** (`PRINCIPAL_EMAIL`) — creates/reviews Context Sets (`roles/dataplex.contentCreator`, `roles/dataplex.contentAdmin`, `roles/dataplex.catalogAdmin`), manages scans, and calls Remote MCP (`roles/mcp.toolUser`).
- **Execution Service Account** (`auraretail-kc-enrichment-sa`) — executes Knowledge Studio Enrichment Tasks against BigQuery and Cloud Storage.
- **Knowledge Catalog Service Agent** (`service-<PROJECT_NUMBER>@gcp-sa-dataplex.iam.gserviceaccount.com`) — impersonates the Execution SA (`roles/iam.serviceAccountTokenCreator`) and reads BigQuery table metadata/data.

### 2. Unstructured Signals & BigQuery Object Table
`infra/02_upload_unstructured_signals.sh` uploads Markdown policy documents (`knowledge_signals/upi_refund_policy_in.md`) to Cloud Storage (`gs://<GCS_SIGNALS_BUCKET>/policies/markdown/`) and registers `auraretail_ds.obj_policy_documents` as a BigQuery Object Table backed by a Cloud Resource connection (`auraretail-gcs-conn`).

### 3. Serverless Data Profiling, AutoDQ & Business Glossary
- `infra/03_run_profiling_and_dq_scans.sh` creates and runs Dataplex scans in `us-central1`:
  - `auraretail-profile-customers` (`DATA_PROFILE`)
  - `auraretail-profile-orders` (`DATA_PROFILE`)
  - `auraretail-dq-orders` (`DATA_QUALITY` via `infra/dq_specs/orders_dq_spec.json`)
  - `auraretail-dq-upi-transactions` (`DATA_QUALITY` via `infra/dq_specs/upi_refunds_dq_spec.json`, triggered when `upi_transactions` exists)
- `infra/04_setup_glossary_and_templates.py` creates `auraretail-business-glossary` in `us-central1` with categories (`revenue-metrics`, `customer-segments`) and terms (`net-revenue`, `enterprise-vip`, `revenue-adjustment-flag`, `vip-refund-exception`).

### 4. Knowledge Studio Context Set (Human-in-the-Loop)
Configured in **Google Cloud Console → Knowledge Catalog → Studio**:
- **Context Set:** `auraretail-churn-context` in multi-region **`us`** (matching BigQuery `US`).
- **Target Tables:** `customers`, `orders`, `support_tickets`, `web_events`, and `upi_transactions` in `auraretail_ds`.
- **Knowledge Signals:** `gs://<GCS_SIGNALS_BUCKET>/policies/` and `auraretail-business-glossary`.
- **Run As:** `auraretail-kc-enrichment-sa@<PROJECT_ID>.iam.gserviceaccount.com`.
- **Publishing:** `Enable auto-publish` left **unchecked** so proposed metadata changes require manual review before publishing.

### 5. Programmatic Grounding Verification
- `scripts/01_lookup_context_demo.py` calls `projects.locations.lookupContext` in `us` and prints LLM-ready YAML metadata for `customers` and `orders`.
- `scripts/02_remote_mcp_discovery.py` queries the Knowledge Catalog Remote MCP Server (`https://dataplex.googleapis.com/mcp`) and discovers `search_entries`, `lookup_context`, and `lookup_entry`.

---

## Quick Start (Cloud Shell / Local)

### 1. Clone & Configure Environment

```bash
git clone https://github.com/Prabhum21/auraretail-upi-knowledge-catalog.git
cd auraretail-upi-knowledge-catalog

cp .env.example .env
# Edit .env and set PROJECT_ID, GCS_SIGNALS_BUCKET, and PRINCIPAL_EMAIL
source .env
```

### 2. Enable APIs & Bind 3-Identity IAM

```bash
bash infra/01_enable_apis_and_iam.sh
```

### 3. Upload Unstructured Signals & Create UPI Table

```bash
bash infra/02_upload_unstructured_signals.sh

sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  sql/01_create_upi_tables.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false
```

### 4. Run Data Profiling, AutoDQ Scans & Business Glossary Setup

```bash
bash infra/03_run_profiling_and_dq_scans.sh
python3 infra/04_setup_glossary_and_templates.py
```

### 5. Verify Programmatic Grounding (`LookupContext` & Remote MCP)

```bash
python3 scripts/01_lookup_context_demo.py
python3 scripts/02_remote_mcp_discovery.py
```

### 6. Execute Grounded Analytics Queries

```bash
# Base AuraRetail Q3 FY2026 VIP Net Revenue query
sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  sql/02_grounded_5pm_query.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false

# Indian Retail UPI Refund Compliance query (IN-UPI-POL-2026-01)
sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  sql/02_grounded_upi_refund_query.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false
```

---

## Verified Execution Results (GCP Project `gdp-event-2e6ojs`)

### Q3 FY2026 Executive Query (`sql/02_grounded_5pm_query.sql`)

| Region | Eligible VIP Customers | Clean Orders | Q3 Eligible Net Revenue (USD) |
| :--- | :---: | :---: | :---: |
| **Europe** | 19 | 32 | `$10,032.15` |
| **North America** | 7 | 15 | `$4,201.81` |
| **APAC** | 6 | 6 | `$1,891.45` |
| **LATAM** | 3 | 5 | `$1,528.29` |

### Platform Verification Status

| Component | Target / Endpoint | Status |
| :--- | :--- | :--- |
| **`LookupContext` API (YAML)** | `projects/gdp-event-2e6ojs/locations/us:lookupContext` via `scripts/01_lookup_context_demo.py` | **Verified** — Returns structured YAML semantic context for `customers` and `orders`. |
| **Remote MCP Server Discovery** | `https://dataplex.googleapis.com/mcp` (`tools/list`) via `scripts/02_remote_mcp_discovery.py` | **Verified** — Discovers `search_entries`, `lookup_context`, and `lookup_entry`. |
| **AutoDQ & Profiling Scans** | `auraretail-profile-customers`, `auraretail-profile-orders`, `auraretail-dq-orders`, `auraretail-dq-upi-transactions` (`us-central1`) | **Verified** — Data profiling and rule specs (`orders_dq_spec.json`, `upi_refunds_dq_spec.json`) configured and validated. |
| **Business Glossary** | `auraretail-business-glossary` (`us-central1`) via `infra/04_setup_glossary_and_templates.py` | **Verified** — Categories and business terms created and ready for Context Set grounding. |
| **Knowledge Studio Context Set** | `auraretail-churn-context` (`us`) | **Verified** — Configured in multi-region `us` with human-in-the-loop review (`Enable auto-publish` unchecked). |

---

## License

Licensed under the terms in [LICENSE](LICENSE).
