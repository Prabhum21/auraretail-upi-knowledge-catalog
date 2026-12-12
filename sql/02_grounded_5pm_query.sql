-- =============================================================================
-- Solving Project 1's 5:00 PM VP of Finance Query — Fully Grounded by
-- Knowledge Catalog Context Set (`auraretail-churn-context`) + Unstructured
-- Policy Extraction (`refund_policy.pdf`, Document ID FIN-POL-2026-04)
-- =============================================================================
-- Question:
--   "Calculate last quarter's net revenue for Enterprise VIP customers who were
--    eligible for an exception under our refund policy."
--
-- Grounded Rules Applied:
--   1. Enterprise VIP   -> customers.cust_tier_cd = 1
--   2. Tenure rule      -> customers.tenure_days >= 180
--   3. Support trigger  -> SUM(is_escalated) >= 1 OR COALESCE(AVG(csat_score), 3.5) < 3.0
--   4. Net Revenue rule -> orders.rev_adj_flg = 'N' AND orders.net_amount_usd > 0
--   5. Policy exclusion -> orders.product_category != 'Beauty'
--   6. Last Quarter     -> Q3 FY2026 (2026-07-01 to 2026-09-30)
-- =============================================================================

WITH eligible_vips AS (
  SELECT
    c.customer_id,
    c.region,
    c.tenure_days,
    COALESCE(SUM(t.is_escalated), 0) AS escalated_tickets,
    ROUND(COALESCE(AVG(t.csat_score), 3.5), 2) AS avg_csat_score
  FROM `{{PROJECT_ID}}.{{BQ_DATASET}}.customers` AS c
  LEFT JOIN `{{PROJECT_ID}}.{{BQ_DATASET}}.support_tickets` AS t
    USING (customer_id)
  WHERE c.cust_tier_cd = 1
    AND c.tenure_days >= 180
  GROUP BY c.customer_id, c.region, c.tenure_days
  HAVING COALESCE(SUM(t.is_escalated), 0) >= 1
      OR COALESCE(AVG(t.csat_score), 3.5) < 3.0
)
SELECT
  o.region,
  COUNT(DISTINCT o.customer_id) AS eligible_vip_customers,
  COUNT(DISTINCT o.order_id) AS eligible_clean_orders,
  ROUND(SUM(o.net_amount_usd), 2) AS q3_eligible_net_revenue_usd
FROM `{{PROJECT_ID}}.{{BQ_DATASET}}.orders` AS o
INNER JOIN eligible_vips AS v
  USING (customer_id)
WHERE o.rev_adj_flg = 'N'
  AND o.net_amount_usd > 0
  AND o.product_category != 'Beauty'
  AND o.order_date BETWEEN DATE '2026-07-01' AND DATE '2026-09-30'
GROUP BY o.region
ORDER BY q3_eligible_net_revenue_usd DESC;
