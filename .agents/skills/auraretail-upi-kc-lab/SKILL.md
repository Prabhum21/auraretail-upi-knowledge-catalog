---
name: auraretail-upi-kc-lab
description: End-to-end guide for deploying, grounding, and verifying the AuraRetail Google Cloud Knowledge Catalog lab and its Indian Retail UPI Refund Policy extension (IAM, Cloud Storage signals, BigQuery Object Tables, Data Profiling, AutoDQ, Business Glossary, Knowledge Studio Context Sets, LookupContext API, and Remote MCP Server).
---

# AuraRetail Knowledge Catalog & UPI Refund Policy Lab

Use this skill when deploying, troubleshooting, or verifying the AuraRetail Knowledge Catalog architecture and its **Indian Retail & UPI Refund Compliance** extension (`IN-UPI-POL-2026-01`) on Google Cloud.

## Target Environment Defaults

- **GCP Region (Dataplex scans & Business Glossary):** `us-central1`
- **BigQuery Multi-Region & Knowledge Studio Context Set Location:** `US` (BigQuery) / `us` (Knowledge Catalog Context Set & `LookupContext`)
- **BigQuery Dataset:** `auraretail_ds`
- **Business Glossary ID:** `auraretail-business-glossary`
- **Context Set ID:** `auraretail-churn-context`
- **Execution Service Account:** `auraretail-kc-enrichment-sa@<PROJECT_ID>.iam.gserviceaccount.com`

---

## Step-by-Step Workflow

### Step 1: Configure Local Environment
Copy `.env.example` to `.env` (never commit `.env`) and populate your GCP identifiers:

```bash
cp .env.example .env
# Edit .env with your PROJECT_ID, GCS_SIGNALS_BUCKET, and PRINCIPAL_EMAIL
source .env
```

Required variables:
- `PROJECT_ID` — GCP Project ID (e.g., `gdp-event-2e6ojs`)
- `REGION` — `us-central1`
- `BQ_DATASET` — `auraretail_ds`
- `BQ_LOCATION` — `US`
- `GCS_SIGNALS_BUCKET` — `${PROJECT_ID}-auraretail-kc-signals`
- `CONTEXT_SET_ID` — `auraretail-churn-context`
- `CONTEXT_SET_LOCATION` — `us`
- `PRINCIPAL_EMAIL` — `user:<your-email>`

### Step 2: Enable APIs & Configure 3-Identity IAM
Run `infra/01_enable_apis_and_iam.sh` to enable required Google Cloud APIs (`dataplex.googleapis.com`, `bigquery.googleapis.com`, `bigqueryconnection.googleapis.com`, `aiplatform.googleapis.com`, etc.) and apply least-privilege `--condition=None` IAM bindings across the three required identities:
1. **End User** (`PRINCIPAL_EMAIL`) — `roles/dataplex.catalogAdmin`, `roles/dataplex.contentCreator`, `roles/dataplex.contentAdmin`, `roles/dataplex.dataScanEditor`, `roles/mcp.toolUser`, `roles/iam.serviceAccountUser`
2. **Execution Service Account** (`auraretail-kc-enrichment-sa`) — `roles/dataplex.contentEditor`, `roles/dataplex.catalogEditor`, `roles/dataplex.catalogViewer`, `roles/bigquery.dataViewer`, `roles/bigquery.jobUser`, `roles/bigquery.resourceViewer`, `roles/storage.objectViewer`
3. **Dataplex Service Agent** (`service-<PROJECT_NUMBER>@gcp-sa-dataplex.iam.gserviceaccount.com`) — `roles/iam.serviceAccountTokenCreator` on the Execution SA plus `roles/bigquery.dataViewer` and `roles/bigquery.resourceViewer`

```bash
bash infra/01_enable_apis_and_iam.sh
```

### Step 3: Upload Unstructured Policy Signals & Register BigQuery Object Table
Upload `knowledge_signals/upi_refund_policy_in.md` (`IN-UPI-POL-2026-01`) to Cloud Storage and register `auraretail_ds.obj_policy_documents` over `gs://${GCS_SIGNALS_BUCKET}/policies/*`:

```bash
bash infra/02_upload_unstructured_signals.sh
```

### Step 4: Create & Seed the UPI Transactions Table (Indian Retail Extension)
Render placeholders (`{{PROJECT_ID}}`, `{{BQ_DATASET}}`) and execute `sql/01_create_upi_tables.sql` in BigQuery to create and seed `auraretail_ds.upi_transactions` (including the negative POS reversal glitch test row `UPI-1005`):

```bash
sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  sql/01_create_upi_tables.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false
```

### Step 5: Run Serverless Data Profiling & AutoDQ Scans
Run `infra/03_run_profiling_and_dq_scans.sh` to create and execute:
- `auraretail-profile-customers` (`DATA_PROFILE`)
- `auraretail-profile-orders` (`DATA_PROFILE`)
- `auraretail-dq-orders` (`DATA_QUALITY` using `infra/dq_specs/orders_dq_spec.json`)
- `auraretail-dq-upi-transactions` (`DATA_QUALITY` using `infra/dq_specs/upi_refunds_dq_spec.json`, run automatically when `upi_transactions` exists)

```bash
bash infra/03_run_profiling_and_dq_scans.sh
```

### Step 6: Create Business Glossary & Optional Certified Query Template
Run `infra/04_setup_glossary_and_templates.py` to create `auraretail-business-glossary` in `us-central1` with categories (`revenue-metrics`, `customer-segments`) and business terms (`net-revenue`, `enterprise-vip`, `revenue-adjustment-flag`, `vip-refund-exception`).

```bash
python3 infra/04_setup_glossary_and_templates.py
```

To also publish a certified standalone `query-template` entry into an existing Context Set:

```bash
PUBLISH_QUERY_TEMPLATE=true python3 infra/04_setup_glossary_and_templates.py
```

### Step 7: Configure Knowledge Studio Context Set (Human-in-the-Loop)
In **Google Cloud Console → Knowledge Catalog → Studio**:
1. Create or open Context Set `auraretail-churn-context` in location **`us`** (matching BigQuery `US`).
2. Target tables in `auraretail_ds`: `customers`, `orders`, `support_tickets`, `web_events`, and `upi_transactions`.
3. Attach Knowledge Signals: `gs://${GCS_SIGNALS_BUCKET}/policies/` and glossary `auraretail-business-glossary`.
4. Set **Run As** to `auraretail-kc-enrichment-sa@${PROJECT_ID}.iam.gserviceaccount.com`.
5. Keep **Enable auto-publish** unchecked so generated metadata proposals require human review before publishing.

### Step 8: Verify Programmatic Grounding (`LookupContext` & Remote MCP)
1. **LookupContext REST API (YAML):**
   ```bash
   python3 scripts/01_lookup_context_demo.py
   ```
   Verifies `projects.locations.lookupContext` returns LLM-ready YAML metadata for `auraretail_ds.customers` and `auraretail_ds.orders`.

2. **Remote MCP Server Discovery:**
   ```bash
   python3 scripts/02_remote_mcp_discovery.py
   ```
   Queries `https://dataplex.googleapis.com/mcp` via `tools/list` (`MCP-Protocol-Version: 2026-07-28`) and discovers `search_entries`, `lookup_context`, and `lookup_entry`.

### Step 9: Run Grounded Analytics Queries
1. **Base AuraRetail Q3 FY2026 Executive Query (`sql/02_grounded_5pm_query.sql`):**
   ```bash
   sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
     sql/02_grounded_5pm_query.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false
   ```
   Expected verified Q3 FY2026 output:
   - `Europe`: 19 eligible VIP customers | 32 clean orders | `$10,032.15`
   - `North America`: 7 eligible VIP customers | 15 clean orders | `$4,201.81`
   - `APAC`: 6 eligible VIP customers | 6 clean orders | `$1,891.45`
   - `LATAM`: 3 eligible VIP customers | 5 clean orders | `$1,528.29`

2. **Indian Retail UPI Refund Compliance Query (`sql/02_grounded_upi_refund_query.sql`):**
   ```bash
   sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
     sql/02_grounded_upi_refund_query.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false
   ```
   Applies `IN-UPI-POL-2026-01`:
   - `upi_status = 'FAILED_DEBIT'`, `dispute_flag = 'Y'`, `cust_tier_cd = 1`, `avg_csat_score < 3.0`
   - Excludes `Beauty` & `Gift Cards` and negative POS glitch rows (`amount_inr > 0`)
   - Splits eligible refunds into instant auto-reversals (`amount_inr <= 2500`) vs. T+1 manual reviews (`amount_inr > 2500`).
