CREATE OR REPLACE TABLE `{{PROJECT_ID}}.{{BQ_DATASET}}.upi_transactions` (
  upi_txn_id STRING NOT NULL,
  customer_id STRING NOT NULL,
  txn_date DATE,
  region STRING,
  product_category STRING,
  amount_inr FLOAT64,
  upi_status STRING,
  dispute_flag STRING,
  cust_tier_cd INT64,
  avg_csat_score FLOAT64
);

INSERT INTO `{{PROJECT_ID}}.{{BQ_DATASET}}.upi_transactions` VALUES
  ('UPI-1001', 'CUST-001', DATE '2026-10-12', 'South India', 'Electronics', 1850.00, 'FAILED_DEBIT', 'Y', 1, 2.4),
  ('UPI-1002', 'CUST-002', DATE '2026-10-15', 'West India',  'Apparel',     4200.00, 'FAILED_DEBIT', 'Y', 1, 2.1),
  ('UPI-1003', 'CUST-003', DATE '2026-10-18', 'South India', 'Beauty',      1200.00, 'SUCCESS',      'Y', 1, 2.0),
  ('UPI-1004', 'CUST-004', DATE '2026-10-20', 'North India', 'Home',        2100.00, 'SUCCESS',      'N', 2, 4.5),
  ('UPI-1005', 'CUST-005', DATE '2026-10-22', 'South India', 'Grocery',     -450.00, 'REVERSED',     'N', 1, 3.8),
  ('UPI-1006', 'CUST-006', DATE '2026-10-25', 'East India',  'Electronics', 950.00,  'FAILED_DEBIT', 'Y', 1, 2.8);
