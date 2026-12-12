SELECT
  region,
  COUNTIF(amount_inr <= 2500) AS instant_auto_reversal_count,
  COUNTIF(amount_inr > 2500) AS t_plus_1_manual_review_count,
  ROUND(SUM(amount_inr), 2) AS total_eligible_refund_inr
FROM `{{PROJECT_ID}}.{{BQ_DATASET}}.upi_transactions`
WHERE upi_status = 'FAILED_DEBIT'
  AND dispute_flag = 'Y'
  AND cust_tier_cd = 1
  AND avg_csat_score < 3.0
  AND product_category NOT IN ('Beauty', 'Gift Cards')
  AND amount_inr > 0
GROUP BY region
ORDER BY total_eligible_refund_inr DESC;
