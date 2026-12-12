# AuraRetail UPI: Semantic Grounding with Google Cloud Knowledge Catalog

> **Skill Ville Challenge Submission** — Extended implementation of *Agent-Ready Data Prep: Semantic Enrichment, Unstructured Grounding & Context Sets in Google Cloud Knowledge Catalog*.

---

## Project Summary

This repository extends the base AuraRetail Knowledge Catalog lab with an **Indian Retail & UPI Refund Compliance** use case. It demonstrates how structured BigQuery tables, unstructured policy documents, serverless data profiling/quality scans, bounded Knowledge Studio Context Sets, and programmatic agent grounding (`LookupContext` REST API and Remote MCP Server) work together to produce policy-accurate analytics.

---

## What Was Extended

| Component | File | Purpose |
| :--- | :--- | :--- |
| Unstructured UPI Policy | `knowledge_signals/upi_refund_policy_in.md` | Defines `IN-UPI-POL-2026-01`: instant auto-reversal (`<= ₹2,500`), T+1 manual review (`> ₹2,500`), and non-refundable categories (`Beauty`, `Gift Cards`). |
| UPI Transactions Table | `sql/01_create_upi_tables.sql` | Creates and seeds `auraretail_ds.upi_transactions` in BigQuery with realistic Indian retail test records including a negative POS reversal glitch. |
| Custom AutoDQ Rules | `infra/dq_specs/upi_refunds_dq_spec.json` | Validates `upi_txn_id` uniqueness, `customer_id` completeness, valid `upi_status` values, and positive `amount_inr` range. |
| Grounded UPI SQL | `sql/02_grounded_upi_refund_query.sql` | Computes eligible instant auto-reversals vs. T+1 manual reviews per region using `IN-UPI-POL-2026-01` rules. |
| Grounded Q3 SQL (Base) | `sql/02_grounded_5pm_query.sql` | Computes eligible VIP net revenue across regions excluding adjusted/glitch orders. |

---

## Implementation Details

### 1. Security & 3-Identity IAM Model
`infra/01_enable_apis_and_iam.sh` enables the required Google Cloud APIs and configures role separation with `--condition=None`:
- **End User** (`PRINCIPAL_EMAIL`) — creates/reviews Context Sets and runs verification queries.
- **Execution Service Account** (`auraretail-kc-enrichment-sa`) — executes Knowledge Studio Enrichment Tasks against BigQuery and Cloud Storage.
- **Dataplex Service Agent** (`gcp-sa-dataplex`) — runs profiling, AutoDQ, and catalog enrichment jobs.

### 2. Unstructured Signals & BigQuery Object Table
`infra/02_upload_unstructured_signals.sh` uploads policy documents to Cloud Storage (`gs://<PROJECT_ID>-kc-signals/policies/`) and registers `auraretail_ds.obj_policy_documents` as a BigQuery Object Table so unstructured policy files can be referenced alongside structured tables.

### 3. Serverless Data Profiling, AutoDQ & Business Glossary
- `infra/03_run_profiling_and_dq_scans.sh` creates and runs three Dataplex scans in `us-central1`:
  - `auraretail-profile-customers` (`DATA_PROFILE`)
  - `auraretail-profile-orders` (`DATA_PROFILE`)
  - `auraretail-dq-orders` (`DATA_QUALITY`)
- `infra/04_setup_glossary_and_templates.py` creates the `auraretail-business-glossary` Business Glossary in `us-central1`.

### 4. Knowledge Studio Context Set (Human-in-the-Loop)
Configured in **Google Cloud Console → Knowledge Catalog → Studio**:
- **Context Set:** `auraretail-churn-context` in multi-region **`us`** (matching BigQuery `US`).
- **Target Tables:** `customers`, `orders`, `support_tickets`, `web_events` in `auraretail_ds`.
- **Knowledge Signals:** `gs://<PROJECT_ID>-kc-signals/policies/` and `auraretail-business-glossary`.
- **Run As:** `auraretail-kc-enrichment-sa@<PROJECT_ID>.iam.gserviceaccount.com`.
- **Publishing:** `Enable auto-publish` left **unchecked** so proposed metadata changes require manual review before publishing.

### 5. Programmatic Grounding Verification
- `scripts/01_lookup_context_demo.py` calls the Knowledge Catalog `LookupContext` REST API and returns LLM-ready YAML metadata for `customers` and `orders`.
- `scripts/02_remote_mcp_discovery.py` queries the Knowledge Catalog Remote MCP Server (`https://dataplex.googleapis.com/mcp`) and discovers `search_entries`, `lookup_context`, and `lookup_entry`.

---

## Step-by-Step Deployment (Google Cloud Shell)

### Step 1: Clone & Set Environment Variables
```bash
git clone [https://github.com/Prabhum21/auraretail-upi-knowledge-catalog.git](https://github.com/Prabhum21/auraretail-upi-knowledge-catalog.git)
cd auraretail-upi-knowledge-catalog

export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
export GCS_SIGNALS_BUCKET="${PROJECT_ID}-kc-signals"
export PRINCIPAL_EMAIL="user:your-email@gmail.com"

cat <<ENV> .env
PROJECT_ID=${PROJECT_ID}
REGION=${REGION}
GCS_SIGNALS_BUCKET=${GCS_SIGNALS_BUCKET}
PRINCIPAL_EMAIL=${PRINCIPAL_EMAIL}
ENV
