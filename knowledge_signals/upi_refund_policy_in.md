# AuraRetail India — UPI Refund & Dispute Policy (IN-UPI-POL-2026-01)

## Effective Date
December 2026

## 1. Instant Refund Threshold
- UPI orders with `net_amount_inr <= 2500` and `status = 'FAILED_DEBIT'` qualify for **instant auto-reversal** (within 15 minutes).
- Orders above ₹2,500 require **manual reconciliation** and settle within **T+1 business day**.

## 2. Refund Exceptions & Exclusions
- **Eligible for expedited dispute:** `cust_tier_cd = 1` (Enterprise VIP) with `dispute_flag = 'Y'` and `avg_csat_score < 3.0`.
- **Excluded categories:** `Beauty` and `Gift Cards` are strictly non-refundable after delivery.

## 3. Data Quality Definitions
- Valid `upi_status` values: `SUCCESS`, `FAILED_DEBIT`, `REVERSED`, `PENDING`.
- Negative `amount_inr` entries are POS glitch reversals and must be excluded from net revenue calculations.
