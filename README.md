# AuraRetail UPI: Semantic Grounding with Google Cloud Knowledge Catalog

> **Skill Ville Challenge Submission** — Extended implementation of *Agent-Ready Data Prep: Semantic Enrichment, Unstructured Grounding & Context Sets in Google Cloud Knowledge Catalog*.

---

## Overview

This repository extends the AuraRetail Knowledge Catalog lab with an **Indian Retail & UPI Refund Compliance** use case. It demonstrates how to combine structured BigQuery tables, unstructured policy documents, serverless data profiling and quality scans, bounded Knowledge Studio Context Sets, and programmatic agent grounding (`LookupContext` REST API and Remote MCP Server) so AI agents return policy-accurate answers.

---

## What This Project Extends

- **Unstructured UPI Policy Signal:** `knowledge_signals/upi_refund_policy_in.md` (`IN-UPI-POL-2026-01`) defining instant auto-reversal thresholds (`<= ₹2,500`), T+1 manual review, and non-refundable category exclusions (`Beauty`, `Gift Cards`).
- **New BigQuery Table:** `sql/01_create_upi_tables.sql` creating and seeding `auraretail_ds.upi_transactions`.
- **Custom AutoDQ Rules:** `infra/dq_specs/upi_refunds_dq_spec.json` validating UPI ID uniqueness, `customer_id` completeness, settlement statuses (`SUCCESS`, `FAILED_DEBIT`, `REVERSED`, `PENDING`), and positive INR amounts.
- **Grounded SQL Queries:**
  - `sql/02_grounded_upi_refund_query.sql` — applies `IN-UPI-POL-2026-01` rules to compute eligible instant vs. T+1 manual refunds.
  - `sql/02_grounded_5pm_query.sql` — verified base lab executive query across all four regions.

---

## Architecture

1. **IAM & APIs:** 3-identity separation (`End User`, `auraretail-kc-enrichment-sa`, and `gcp-sa-dataplex` Service Agent) with `--condition=None`.
2. **Unstructured + Structured Grounding:** Policy documents stored in Cloud Storage, indexed via BigQuery Object Table (`auraretail_ds.obj_policy_documents`), and attached as Knowledge Signals in Knowledge Studio.
3. **Trust Signals:** Serverless Data Profiling and AutoDQ scans in `us-central1` plus Business Glossary (`auraretail-business-glossary`).
4. **Bounded Context Set:** `auraretail-churn-context` created in Knowledge Studio (`us` multi-region) with human-in-the-loop Change Request review enabled (`Enable auto-publish` unchecked).
5. **Agent Grounding:** Verified via the `LookupContext` REST API (`format=yaml`) and Google-hosted Knowledge Catalog Remote MCP Server (`https://dataplex.googleapis.com/mcp`).

---

## Repository Structure

```text
auraretail-upi-knowledge-catalog/
├── infra/
│   ├── 01_enable_apis_and_iam.sh         # APIs + 3-identity IAM configuration
│   ├── 02_upload_unstructured_signals.sh # GCS signals + BigQuery Object Table
│   ├── 03_run_profiling_and_dq_scans.sh  # Serverless Data Profiling & AutoDQ scans
│   ├── 04_setup_glossary_and_templates.py# Business Glossary setup (Dataplex v1 API)
│   └── dq_specs/
│       ├── orders_dq_spec.json           # AutoDQ rules for auraretail_ds.orders
│       └── upi_refunds_dq_spec.json      # AutoDQ rules for auraretail_ds.upi_transactions
├── knowledge_signals/
│   └── upi_refund_policy_in.md           # Unstructured Indian Retail UPI refund policy
├── sql/
│   ├── 01_create_upi_tables.sql          # Creates & seeds auraretail_ds.upi_transactions
│   ├── 02_grounded_upi_refund_query.sql  # Grounded UPI refund eligibility query
│   └── 02_grounded_5pm_query.sql         # Grounded Q3 VIP net revenue query
├── scripts/
│   ├── 01_lookup_context_demo.py         # LookupContext REST API (format=yaml)
│   └── 02_remote_mcp_discovery.py        # Remote MCP Server tool discovery
├── docs/
│   └── screenshots/                      # Console & verification screenshots
├── .env.example                          # Environment variable template
├── .gitignore                            # Excludes .env and generated artifacts
└── README.md
