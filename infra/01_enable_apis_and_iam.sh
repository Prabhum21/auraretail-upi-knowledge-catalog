#!/usr/bin/env bash
# Enables required APIs for Knowledge Catalog, Knowledge Studio Enrichment Tasks,
# Remote MCP Server, LookupContext API, and BigQuery Object Tables + Gemini.
# Creates the customer-managed Execution Service Account and binds IAM roles across
# all 3 required identities (User, Execution SA, and Knowledge Catalog Service Agent).
set -euo pipefail

if [[ -f ".env" ]]; then
  # shellcheck disable=SC1091
  source ".env"
fi

PROJECT_ID="${PROJECT_ID:?Set PROJECT_ID in .env or environment}"
PRINCIPAL_EMAIL="${PRINCIPAL_EMAIL:?Set PRINCIPAL_EMAIL (e.g., user:you@example.com)}"
ENRICHMENT_SA_NAME="${ENRICHMENT_SA_NAME:-auraretail-kc-enrichment-sa}"
ENRICHMENT_SA_EMAIL="${ENRICHMENT_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "==> Setting active project: ${PROJECT_ID}"
gcloud config set project "${PROJECT_ID}"

echo "==> Enabling required APIs (Dataplex API also activates the Knowledge Catalog Remote MCP Server)..."
gcloud services enable \
  dataplex.googleapis.com \
  bigquery.googleapis.com \
  bigqueryconnection.googleapis.com \
  dataform.googleapis.com \
  compute.googleapis.com \
  storage.googleapis.com \
  iamcredentials.googleapis.com \
  aiplatform.googleapis.com \
  cloudaicompanion.googleapis.com \
  serviceusage.googleapis.com

PROJECT_NUMBER=$(gcloud projects describe "${PROJECT_ID}" --format="value(projectNumber)")
KC_SERVICE_AGENT="service-${PROJECT_NUMBER}@gcp-sa-dataplex.iam.gserviceaccount.com"

echo "==> Ensuring Knowledge Catalog Service Agent identity exists..."
gcloud beta services identity create --service=dataplex.googleapis.com --project="${PROJECT_ID}" >/dev/null 2>&1 || true

echo "==> Creating dedicated Execution Service Account: ${ENRICHMENT_SA_EMAIL}..."
gcloud iam service-accounts create "${ENRICHMENT_SA_NAME}" \
  --project="${PROJECT_ID}" \
  --display-name="AuraRetail Knowledge Catalog Enrichment SA" \
  --description="Least-privilege execution SA for Knowledge Studio enrichment tasks" \
  2>/dev/null || echo "    Service account already exists; continuing."

echo "==> [Identity 1/3] Granting User IAM roles to ${PRINCIPAL_EMAIL}..."
# NOTE: Knowledge Studio Context Set permissions are NOT included in roles/dataplex.catalogAdmin;
# predefined Content roles (contentCreator/contentAdmin) MUST be granted explicitly.
USER_ROLES=(
  "roles/dataplex.catalogAdmin"
  "roles/dataplex.contentCreator"
  "roles/dataplex.contentAdmin"
  "roles/dataplex.dataScanEditor"
  "roles/mcp.toolUser"
  "roles/serviceusage.serviceUsageConsumer"
  "roles/bigquery.connectionAdmin"
  "roles/bigquery.studioUser"
  "roles/aiplatform.colabEnterpriseUser"
)
for ROLE in "${USER_ROLES[@]}"; do
  echo "    User -> ${ROLE}"
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="${PRINCIPAL_EMAIL}" \
    --role="${ROLE}" \
    --condition=None \
    --quiet >/dev/null
done

gcloud iam service-accounts add-iam-policy-binding "${ENRICHMENT_SA_EMAIL}" \
  --project="${PROJECT_ID}" \
  --member="${PRINCIPAL_EMAIL}" \
  --role="roles/iam.serviceAccountUser" \
  --condition=None \
  --quiet >/dev/null

echo "==> [Identity 2/3] Granting Execution SA roles to ${ENRICHMENT_SA_EMAIL}..."
SA_ROLES=(
  "roles/serviceusage.serviceUsageConsumer"
  "roles/dataplex.contentEditor"
  "roles/dataplex.catalogEditor"
  "roles/dataplex.catalogViewer"
  "roles/bigquery.dataViewer"
  "roles/bigquery.jobUser"
  "roles/bigquery.resourceViewer"
  "roles/storage.objectViewer"
)
for ROLE in "${SA_ROLES[@]}"; do
  echo "    Execution SA -> ${ROLE}"
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${ENRICHMENT_SA_EMAIL}" \
    --role="${ROLE}" \
    --condition=None \
    --quiet >/dev/null
done

echo "==> [Identity 3/3] Granting Knowledge Catalog Service Agent roles to ${KC_SERVICE_AGENT}..."
gcloud iam service-accounts add-iam-policy-binding "${ENRICHMENT_SA_EMAIL}" \
  --project="${PROJECT_ID}" \
  --member="serviceAccount:${KC_SERVICE_AGENT}" \
  --role="roles/iam.serviceAccountTokenCreator" \
  --condition=None \
  --quiet >/dev/null

for ROLE in "roles/bigquery.dataViewer" "roles/bigquery.resourceViewer"; do
  echo "    KC Service Agent -> ${ROLE}"
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${KC_SERVICE_AGENT}" \
    --role="${ROLE}" \
    --condition=None \
    --quiet >/dev/null
done

echo "==> All APIs and 3-identity IAM bindings configured cleanly!"
