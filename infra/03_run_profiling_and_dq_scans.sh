#!/usr/bin/env bash
# Runs Knowledge Catalog Data Profiling scans on customers & orders and an
# AutoDQ Data Quality scan on orders (feeds statistical trust signals directly
# into Knowledge Catalog LookupContext & Enrichment Tasks!).
set -euo pipefail

if [[ -f ".env" ]]; then
  # shellcheck disable=SC1091
  source ".env"
fi

PROJECT_ID="${PROJECT_ID:?Set PROJECT_ID in .env or environment}"
REGION="${REGION:-us-central1}"
BQ_DATASET="${BQ_DATASET:-auraretail_ds}"

echo "==> Creating & running Data Profile scan on ${BQ_DATASET}.customers..."
gcloud dataplex datascans create data-profile auraretail-profile-customers \
  --project="${PROJECT_ID}" \
  --location="${REGION}" \
  --display-name="AuraRetail Customers Data Profile" \
  --data-source-resource="//bigquery.googleapis.com/projects/${PROJECT_ID}/datasets/${BQ_DATASET}/tables/customers" \
  --on-demand=true 2>/dev/null || echo "    Scan exists; triggering run..."

gcloud dataplex datascans run auraretail-profile-customers \
  --project="${PROJECT_ID}" \
  --location="${REGION}"

echo "==> Creating & running Data Profile scan on ${BQ_DATASET}.orders..."
gcloud dataplex datascans create data-profile auraretail-profile-orders \
  --project="${PROJECT_ID}" \
  --location="${REGION}" \
  --display-name="AuraRetail Orders Data Profile" \
  --data-source-resource="//bigquery.googleapis.com/projects/${PROJECT_ID}/datasets/${BQ_DATASET}/tables/orders" \
  --on-demand=true 2>/dev/null || echo "    Scan exists; triggering run..."

gcloud dataplex datascans run auraretail-profile-orders \
  --project="${PROJECT_ID}" \
  --location="${REGION}"

echo "==> Creating & running Data Quality scan on ${BQ_DATASET}.orders..."
gcloud dataplex datascans create data-quality auraretail-dq-orders \
  --project="${PROJECT_ID}" \
  --location="${REGION}" \
  --display-name="AuraRetail Orders Quality Rules" \
  --data-source-resource="//bigquery.googleapis.com/projects/${PROJECT_ID}/datasets/${BQ_DATASET}/tables/orders" \
  --data-quality-spec-file="infra/dq_specs/orders_dq_spec.json" \
  --on-demand=true 2>/dev/null || echo "    Scan exists; triggering run..."

gcloud dataplex datascans run auraretail-dq-orders \
  --project="${PROJECT_ID}" \
  --location="${REGION}"

if bq show --project_id="${PROJECT_ID}" "${BQ_DATASET}.upi_transactions" >/dev/null 2>&1; then
  echo "==> Creating & running Data Quality scan on ${BQ_DATASET}.upi_transactions..."
  gcloud dataplex datascans create data-quality auraretail-dq-upi-transactions \
    --project="${PROJECT_ID}" \
    --location="${REGION}" \
    --display-name="AuraRetail UPI Refunds Quality Rules" \
    --data-source-resource="//bigquery.googleapis.com/projects/${PROJECT_ID}/datasets/${BQ_DATASET}/tables/upi_transactions" \
    --data-quality-spec-file="infra/dq_specs/upi_refunds_dq_spec.json" \
    --on-demand=true 2>/dev/null || echo "    Scan exists; triggering run..."

  gcloud dataplex datascans run auraretail-dq-upi-transactions \
    --project="${PROJECT_ID}" \
    --location="${REGION}"
else
  echo "==> Skipping auraretail-dq-upi-transactions (${BQ_DATASET}.upi_transactions not created yet; run sql/01_create_upi_tables.sql first)."
fi

echo "==> Data Profiling & Data Quality scans submitted! Monitor status:"
echo "    gcloud dataplex datascans jobs list --datascan=auraretail-dq-orders --location=${REGION} --project=${PROJECT_ID}"
