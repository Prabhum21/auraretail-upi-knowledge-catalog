#!/usr/bin/env python3
"""Programmatically creates AuraRetail's Knowledge Catalog Business Glossary
(categories + business terms) via the Dataplex REST API (v1), and optionally
publishes a certified standalone `query-template` entry into an existing
Context Set.

Uses Application Default Credentials or `gcloud auth print-access-token` so
there are ZERO hardcoded secrets.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path
from typing import Any
from urllib import error, request


def load_dotenv() -> None:
    """Loads repo-root .env into os.environ without overwriting explicit exports."""
    env_path = Path(__file__).resolve().parent.parent / ".env"
    if not env_path.is_file():
        return
    for raw in env_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        if line.startswith("export "):
            line = line[len("export "):].strip()
        key, val = line.split("=", 1)
        key, val = key.strip(), val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in ("'", '"'):
            val = val[1:-1]
        if key:
            os.environ.setdefault(key, val)


def get_access_token() -> str:
    token = subprocess.check_output(
        ["gcloud", "auth", "print-access-token"], text=True
    ).strip()
    return token


def api_call(method: str, url: str, token: str, payload: dict[str, Any] | None = None) -> dict[str, Any]:
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Content-Type", "application/json")
    try:
        with request.urlopen(req, timeout=30) as resp:
            body = resp.read().decode("utf-8")
            return json.loads(body) if body else {}
    except error.HTTPError as exc:
        err_body = exc.read().decode("utf-8", errors="ignore")
        if exc.code == 409:
            return {"status": "already_exists", "detail": err_body}
        raise RuntimeError(f"HTTP {exc.code} on {method} {url}: {err_body}") from exc


def main() -> None:
    load_dotenv()
    project_id = os.environ.get("PROJECT_ID")
    location = os.environ.get("REGION", "us-central1")
    glossary_id = os.environ.get("GLOSSARY_ID", "auraretail-business-glossary")
    bq_dataset = os.environ.get("BQ_DATASET", "auraretail_ds")
    context_set_id = os.environ.get("CONTEXT_SET_ID", "")
    context_set_loc = os.environ.get("CONTEXT_SET_LOCATION", "us")

    if not project_id or project_id == "your-gcp-project-id":
        sys.exit("Error: export PROJECT_ID (or `source .env`) before running.")

    token = get_access_token()
    base = f"https://dataplex.googleapis.com/v1/projects/{project_id}/locations/{location}"

    # 1. Create Business Glossary
    print(f"==> Creating Business Glossary '{glossary_id}' in {location}...")
    res = api_call(
        "POST",
        f"{base}/glossaries?glossaryId={glossary_id}",
        token,
        {
            "displayName": "AuraRetail Business Glossary",
            "description": (
                "Standardized retail KPIs, loyalty tier mappings, and revenue adjustment "
                "definitions grounding AuraRetail Data Scientists and AI agents."
            ),
        },
    )
    print("    Glossary response:", res.get("name", res.get("status", "created")))

    glossary_parent = f"{base}/glossaries/{glossary_id}"

    # 2. Create Categories
    categories = [
        ("revenue-metrics", "Revenue & Finance Metrics", "Official GAAP/Finance revenue formulas and return exclusions."),
        ("customer-segments", "Customer Tiers & Channels", "Canonical decoding of loyalty tiers and acquisition source codes."),
    ]
    for cat_id, display_name, desc in categories:
        res = api_call(
            "POST",
            f"{glossary_parent}/categories?categoryId={cat_id}",
            token,
            {
                "displayName": display_name,
                "description": desc,
                "parent": f"projects/{project_id}/locations/{location}/glossaries/{glossary_id}",
            },
        )
        print(f"    Category '{cat_id}':", res.get("name", res.get("status", "created")))

    # 3. Create Business Terms (Keep <= 10 terms per table per official BigQuery Data Agent limit!)
    terms = [
        (
            "net-revenue",
            "Net Revenue",
            "revenue-metrics",
            "Official recognized revenue calculated strictly as SUM(net_amount_usd) WHERE rev_adj_flg = 'N' AND net_amount_usd > 0.",
        ),
        (
            "enterprise-vip",
            "Enterprise VIP Customer",
            "customer-segments",
            "Highest loyalty tier encoded as customers.cust_tier_cd = 1 (12-hour support SLA, eligible for 30-day VIP Refund Exception).",
        ),
        (
            "revenue-adjustment-flag",
            "Revenue Adjustment Flag (rev_adj_flg)",
            "revenue-metrics",
            "Indicator on orders: 'Y' denotes returns, refunds, or chargebacks (excluded from Net Revenue); 'N' denotes clean recognized sales.",
        ),
        (
            "vip-refund-exception",
            "30-Day VIP Refund Exception",
            "revenue-metrics",
            "FIN-POL-2026-04: Applies to cust_tier_cd = 1, tenure_days >= 180, >=1 escalated ticket or avg CSAT < 3.0, clean non-Beauty orders.",
        ),
    ]
    for term_id, display_name, cat_id, desc in terms:
        res = api_call(
            "POST",
            f"{glossary_parent}/terms?termId={term_id}",
            token,
            {
                "displayName": display_name,
                "description": desc,
                "parent": f"projects/{project_id}/locations/{location}/glossaries/{glossary_id}/categories/{cat_id}",
            },
        )
        print(f"    Term '{term_id}':", res.get("name", res.get("status", "created")))

    # 4. Optional: Publish Certified Standalone Query Template into an existing Context Set
    if context_set_id and os.environ.get("PUBLISH_QUERY_TEMPLATE", "false").lower() == "true":
        print(f"==> Publishing certified query-template into Context Set '{context_set_id}' ({context_set_loc})...")
        entry_id = "queries/vip-refund-eligible-net-revenue"
        qt_url = (
            f"https://dataplex.googleapis.com/v1/projects/{project_id}/locations/{context_set_loc}"
            f"/entryGroups/{context_set_id}/entries?entryId={entry_id}"
        )
        qt_payload = {
            "entryType": "projects/dataplex-types/locations/global/entryTypes/query-template",
            "aspects": {
                "dataplex-types.global.query-template": {
                    "aspectType": "projects/dataplex-types/locations/global/aspectTypes/query-template",
                    "data": {
                        "intent": "Calculate clean Net Revenue for Enterprise VIP customers eligible under FIN-POL-2026-04.",
                        "nlQuery": "Calculate last quarter Net Revenue for Enterprise VIP customers eligible for a refund exception.",
                        "sourceType": "BIGQUERY",
                        "sourceDialect": "GOOGLE_SQL",
                        "query": (
                            f"WITH eligible_vips AS ("
                            f"SELECT c.customer_id FROM `{project_id}.{bq_dataset}.customers` c "
                            f"LEFT JOIN `{project_id}.{bq_dataset}.support_tickets` t USING (customer_id) "
                            f"WHERE c.cust_tier_cd = 1 AND c.tenure_days >= 180 "
                            f"GROUP BY c.customer_id "
                            f"HAVING COALESCE(SUM(t.is_escalated), 0) >= 1 OR COALESCE(AVG(t.csat_score), 3.5) < 3.0) "
                            f"SELECT COUNT(DISTINCT o.customer_id) AS eligible_vip_customers, "
                            f"ROUND(SUM(o.net_amount_usd), 2) AS net_revenue_usd "
                            f"FROM `{project_id}.{bq_dataset}.orders` o INNER JOIN eligible_vips v USING (customer_id) "
                            f"WHERE o.rev_adj_flg = 'N' AND o.net_amount_usd > 0 AND o.product_category != 'Beauty' "
                            f"AND o.order_date BETWEEN @start_date AND @end_date"
                        ),
                    },
                }
            },
        }
        res = api_call("POST", qt_url, token, qt_payload)
        print("    Query Template:", res.get("name", res.get("status", "created")))

    print("==> Glossary setup complete! Attach this glossary as a Knowledge Signal in Knowledge Studio.")


if __name__ == "__main__":
    main()
