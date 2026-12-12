#!/usr/bin/env bash
# Generates real PDF policy files, renders the Knowledge Studio JSONL evaluation set
# with your PROJECT_ID / BQ_DATASET, and uploads all unstructured Knowledge Signals
# to Cloud Storage + configures BigQuery Object Table connection.
set -euo pipefail

if [[ -f ".env" ]]; then
  # shellcheck disable=SC1091
  source ".env"
fi

PROJECT_ID="${PROJECT_ID:?Set PROJECT_ID in .env or environment}"
BQ_DATASET="${BQ_DATASET:-auraretail_ds}"
BQ_LOCATION="${BQ_LOCATION:-US}"
GCS_SIGNALS_BUCKET="${GCS_SIGNALS_BUCKET:?Set GCS_SIGNALS_BUCKET in .env}"
BQ_CONNECTION_ID="${BQ_CONNECTION_ID:-auraretail-gcs-conn}"
ENRICHMENT_SA_NAME="${ENRICHMENT_SA_NAME:-auraretail-kc-enrichment-sa}"
ENRICHMENT_SA_EMAIL="${ENRICHMENT_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "==> Step 1: Generating real unstructured policy PDFs..."
python3 knowledge_signals/generate_policy_pdfs.py

echo "==> Step 2: Rendering Knowledge Studio JSONL evaluation set..."
sed -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  eval/enrichment_eval_set.template.jsonl > eval/enrichment_eval_set.jsonl

echo "==> Step 3: Creating Cloud Storage bucket gs://${GCS_SIGNALS_BUCKET} (${BQ_LOCATION})..."
gcloud storage buckets create "gs://${GCS_SIGNALS_BUCKET}" \
  --project="${PROJECT_ID}" \
  --location="${BQ_LOCATION}" \
  --uniform-bucket-level-access 2>/dev/null || echo "    Bucket already exists; continuing."

echo "==> Step 4: Uploading unstructured PDFs, Markdown docs, and Evaluation JSONL..."
gcloud storage cp knowledge_signals/generated_pdfs/*.pdf "gs://${GCS_SIGNALS_BUCKET}/policies/pdf/"
gcloud storage cp knowledge_signals/*.md "gs://${GCS_SIGNALS_BUCKET}/policies/markdown/"
gcloud storage cp eval/enrichment_eval_set.jsonl "gs://${GCS_SIGNALS_BUCKET}/eval/enrichment_eval_set.jsonl"

echo "==> Step 5: Granting Execution SA read access on gs://${GCS_SIGNALS_BUCKET}..."
gcloud storage buckets add-iam-policy-binding "gs://${GCS_SIGNALS_BUCKET}" \
  --member="serviceAccount:${ENRICHMENT_SA_EMAIL}" \
  --role="roles/storage.objectViewer" \
  --condition=None \
  --quiet >/dev/null

echo "==> Step 6: Creating BigQuery Cloud Resource Connection (${BQ_CONNECTION_ID}) for Object Table + Gemini..."
bq mk --connection \
  --project_id="${PROJECT_ID}" \
  --location="${BQ_LOCATION}" \
  --connection_type=CLOUD_RESOURCE \
  "${BQ_CONNECTION_ID}" 2>/dev/null || echo "    Connection already exists; continuing."

CONN_SA=$(bq show --format=json --connection --project_id="${PROJECT_ID}" "${BQ_LOCATION}.${BQ_CONNECTION_ID}" \
  | python3 -c "import json, sys; print(json.load(sys.stdin)['cloudResource']['serviceAccountId'])")

echo "    Granting storage.objectViewer + aiplatform.user to BigQuery Connection SA: ${CONN_SA}"
gcloud storage buckets add-iam-policy-binding "gs://${GCS_SIGNALS_BUCKET}" \
  --member="serviceAccount:${CONN_SA}" \
  --role="roles/storage.objectViewer" \
  --condition=None \
  --quiet >/dev/null

gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${CONN_SA}" \
  --role="roles/aiplatform.user" \
  --condition=None \
  --quiet >/dev/null

echo "==> Step 7: Creating BigQuery Object Table over gs://${GCS_SIGNALS_BUCKET}/policies/pdf/*..."
sed \
  -e "s/{{PROJECT_ID}}/${PROJECT_ID}/g" \
  -e "s/{{BQ_DATASET}}/${BQ_DATASET}/g" \
  -e "s/{{BQ_LOCATION}}/${BQ_LOCATION}/g" \
  -e "s/{{BQ_CONNECTION_ID}}/${BQ_CONNECTION_ID}/g" \
  -e "s/{{GCS_SIGNALS_BUCKET}}/${GCS_SIGNALS_BUCKET}/g" \
  sql/01_unstructured_object_table.sql | bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false

echo "==> Unstructured Knowledge Signals & BigQuery Object Table ready!"
gcloud storage ls -r "gs://${GCS_SIGNALS_BUCKET}/"
