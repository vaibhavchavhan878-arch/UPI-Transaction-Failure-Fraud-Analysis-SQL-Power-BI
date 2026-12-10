-- =====================================================================
-- UPI / FinTech Transaction Failure & Fraud Pattern Analysis
-- 03_analysis_queries.sql  |  SQL SERVER (T-SQL) / SSMS
-- Period: 01-Sep-2026 to 30-Nov-2026  |  2,000 transactions (synthetic data)
--
-- KAISE CHALAYEIN: Ek query ko select (highlight) karo aur Execute (F5) dabao.
-- Agar kuch select nahi karoge toh poori file chal jayegi.
-- =====================================================================
USE UPI_Transaction_Froud_analysis;
GO

-- =====================================================================
-- SECTION A : DATA CHECKS
-- =====================================================================

-- A1. Row counts and date range
SELECT COUNT(*) AS total_txns, MIN(txn_date) AS first_date, MAX(txn_date) AS last_date,
       COUNT(DISTINCT user_id) AS active_users, ROUND(SUM(amount),0) AS total_value_inr
FROM transactions;

-- A2. Consistency check: failure_reason sirf Failed/Pending rows mein hona chahiye
SELECT status,
       COUNT(*) AS txns,
       SUM(CASE WHEN failure_reason IS NULL     THEN 1 ELSE 0 END) AS reason_null,
       SUM(CASE WHEN failure_reason IS NOT NULL THEN 1 ELSE 0 END) AS reason_present
FROM transactions GROUP BY status;

-- A3. Duplicate transaction IDs (expected: 0 rows)
SELECT txn_id, COUNT(*) AS cnt FROM transactions GROUP BY txn_id HAVING COUNT(*) > 1;

-- =====================================================================
-- SECTION B : TRANSACTION STATUS (Success / Failed / Pending)
-- =====================================================================

-- B1. Overall status split (count, share, value)
SELECT status,
       COUNT(*)                                                  AS txns,
       ROUND(100.0*COUNT(*)/SUM(COUNT(*)) OVER (),2)             AS pct_txns,
       ROUND(SUM(amount),0)                                      AS value_inr,
       ROUND(100.0*SUM(amount)/SUM(SUM(amount)) OVER (),2)       AS pct_value
FROM transactions
GROUP BY status
ORDER BY txns DESC;

-- B2. Monthly trend + month-over-month change in failure rate
WITH m AS (
    SELECT CONVERT(CHAR(7), txn_date, 120) AS month_label,
           COUNT(*) AS txns,
           ROUND(100.0*AVG(CASE WHEN status='Success' THEN 1.0 ELSE 0 END),2) AS success_pct,
           ROUND(100.0*AVG(CASE WHEN status='Failed'  THEN 1.0 ELSE 0 END),2) AS failed_pct,
           ROUND(100.0*AVG(CASE WHEN status='Pending' THEN 1.0 ELSE 0 END),2) AS pending_pct
    FROM transactions
    GROUP BY CONVERT(CHAR(7), txn_date, 120)
)
SELECT month_label, txns, success_pct, failed_pct, pending_pct,
       ROUND(failed_pct - LAG(failed_pct) OVER (ORDER BY month_label),2) AS failed_pct_change_pts
FROM m
ORDER BY month_label;

-- B3. Hour-of-day failure rate -> kaunse ghante risky hain?
SELECT txn_hour,
       COUNT(*) AS txns,
       SUM(CASE WHEN status='Failed' THEN 1 ELSE 0 END) AS failed,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct,
       ROUND(AVG(1.0*response_time_ms),0) AS avg_response_ms
FROM transactions
GROUP BY txn_hour
ORDER BY txn_hour;

-- B4. Failure reasons: count, share and value
SELECT failure_reason,
       COUNT(*) AS txns,
       ROUND(100.0*COUNT(*)/SUM(COUNT(*)) OVER (),2) AS pct_of_non_success,
       ROUND(SUM(amount),0) AS value_inr
FROM transactions
WHERE status <> 'Success'
GROUP BY failure_reason
ORDER BY txns DESC;

-- B5. Failure rate by transaction type and device
SELECT txn_type, device_type, COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct
FROM transactions
GROUP BY txn_type, device_type
HAVING COUNT(*) >= 20
ORDER BY failed_pct DESC;

-- B6. Weekday vs weekend
SELECT day_type, COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct
FROM (SELECT status,
             CASE WHEN DATENAME(WEEKDAY, txn_date) IN ('Saturday','Sunday') THEN 'Weekend' ELSE 'Weekday' END AS day_type
      FROM transactions) d
GROUP BY day_type;

-- =====================================================================
-- SECTION C : PAYMENT GATEWAYS & UPI APPS
-- =====================================================================

-- C1. Gateway scorecard
SELECT payment_gateway,
       COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Success' THEN 1.0 ELSE 0 END),2) AS success_pct,
       ROUND(100.0*AVG(CASE WHEN status='Failed'  THEN 1.0 ELSE 0 END),2) AS failed_pct,
       ROUND(100.0*AVG(CASE WHEN status='Pending' THEN 1.0 ELSE 0 END),2) AS pending_pct,
       ROUND(AVG(1.0*response_time_ms),0) AS avg_response_ms,
       RANK() OVER (ORDER BY AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END) DESC) AS failure_rank   -- 1 = worst
FROM transactions
GROUP BY payment_gateway
ORDER BY failed_pct DESC;

-- C2. Gateways jo overall failure rate se kharab hain
WITH overall AS (
    SELECT AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END) AS f FROM transactions
)
SELECT t.payment_gateway,
       ROUND(100.0*AVG(CASE WHEN t.status='Failed' THEN 1.0 ELSE 0 END),2)          AS gateway_failed_pct,
       ROUND(100.0*o.f,2)                                                          AS overall_failed_pct,
       ROUND(100.0*(AVG(CASE WHEN t.status='Failed' THEN 1.0 ELSE 0 END) - o.f),2) AS gap_pts
FROM transactions t CROSS JOIN overall o
GROUP BY t.payment_gateway, o.f
HAVING AVG(CASE WHEN t.status='Failed' THEN 1.0 ELSE 0 END) > o.f
ORDER BY gap_pts DESC;

-- C3. Gateway x peak / off-peak (peak = 12-14 aur 19-22 baje)
SELECT payment_gateway, period, COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct
FROM (SELECT payment_gateway, status,
             CASE WHEN txn_hour IN (12,13,19,20,21) THEN 'Peak' ELSE 'Off-peak' END AS period
      FROM transactions) x
GROUP BY payment_gateway, period
ORDER BY payment_gateway, period;

-- C4. UPI app scorecard
SELECT upi_app, COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Success' THEN 1.0 ELSE 0 END),2) AS success_pct,
       ROUND(100.0*AVG(CASE WHEN status='Failed'  THEN 1.0 ELSE 0 END),2) AS failed_pct,
       ROUND(AVG(1.0*response_time_ms),0) AS avg_response_ms
FROM transactions
GROUP BY upi_app
ORDER BY txns DESC;

-- C5. Sabse slow successful transactions (average + 2 standard deviation se upar)
SELECT TOP 10 txn_id, payment_gateway, response_time_ms
FROM transactions
WHERE status='Success'
  AND response_time_ms > (SELECT AVG(1.0*response_time_ms) + 2*STDEV(response_time_ms)
                          FROM transactions WHERE status='Success')
ORDER BY response_time_ms DESC;

-- =====================================================================
-- SECTION D : BANK SERVER DOWNTIME
-- =====================================================================

-- D1. Downtime summary per bank
SELECT b.bank_name, b.bank_type,
       COUNT(*) AS incidents,
       ROUND(SUM(DATEDIFF(MINUTE, d.start_time, d.end_time))/60.0,1) AS total_downtime_hrs,
       ROUND(MAX(DATEDIFF(MINUTE, d.start_time, d.end_time))/60.0,1) AS longest_hrs
FROM bank_downtime d
JOIN banks b ON b.bank_id = d.bank_id
GROUP BY b.bank_id, b.bank_name, b.bank_type
ORDER BY total_downtime_hrs DESC;

-- D2. Wo transactions jo downtime window mein aaye (sender bank down tha)
SELECT b.bank_name,
       COUNT(*) AS txns_in_downtime,
       SUM(CASE WHEN t.status='Failed'  THEN 1 ELSE 0 END) AS failed,
       SUM(CASE WHEN t.status='Pending' THEN 1 ELSE 0 END) AS pending,
       SUM(CASE WHEN t.failure_reason='Bank Server Down' THEN 1 ELSE 0 END) AS bank_down_failures,
       ROUND(SUM(CASE WHEN t.status<>'Success' THEN t.amount END),0) AS value_stuck_inr
FROM transactions t
JOIN bank_downtime d ON d.bank_id = t.sender_bank_id
                    AND t.txn_timestamp BETWEEN d.start_time AND d.end_time
JOIN banks b ON b.bank_id = t.sender_bank_id
GROUP BY b.bank_name
ORDER BY bank_down_failures DESC;

-- D3. Non-success rate: downtime ke DAURAN vs NORMAL time (har bank ke liye)
WITH flagged AS (
    SELECT t.txn_id, t.sender_bank_id, t.status,
           CASE WHEN EXISTS (SELECT 1 FROM bank_downtime d
                             WHERE d.bank_id = t.sender_bank_id
                               AND t.txn_timestamp BETWEEN d.start_time AND d.end_time)
                THEN 1 ELSE 0 END AS in_dt
    FROM transactions t
)
SELECT b.bank_name,
       COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN f.in_dt=1 THEN CASE WHEN f.status<>'Success' THEN 1.0 ELSE 0 END END),2) AS non_success_pct_in_downtime,
       ROUND(100.0*AVG(CASE WHEN f.in_dt=0 THEN CASE WHEN f.status<>'Success' THEN 1.0 ELSE 0 END END),2) AS non_success_pct_normal
FROM flagged f
JOIN banks b ON b.bank_id = f.sender_bank_id
GROUP BY b.bank_name
ORDER BY non_success_pct_in_downtime DESC;

-- D4. Kitne 'Bank Server Down' failures logged downtime se match hote hain?
WITH f AS (
    SELECT CASE WHEN EXISTS (SELECT 1 FROM bank_downtime d
                             WHERE d.bank_id = t.sender_bank_id
                               AND t.txn_timestamp BETWEEN d.start_time AND d.end_time)
                THEN 1 ELSE 0 END AS in_dt
    FROM transactions t
    WHERE t.failure_reason = 'Bank Server Down'
)
SELECT COUNT(*) AS bank_down_failures, SUM(in_dt) AS matched_to_logged_downtime FROM f;

-- D5. Downtime reason aur bank type ke hisaab se
SELECT d.reason, b.bank_type, COUNT(*) AS incidents,
       ROUND(AVG(DATEDIFF(MINUTE, d.start_time, d.end_time))/60.0,1) AS avg_hrs
FROM bank_downtime d
JOIN banks b ON b.bank_id = d.bank_id
GROUP BY d.reason, b.bank_type
ORDER BY incidents DESC;

-- D6. Top 10 downtime incidents (impact ke hisaab se)
SELECT TOP 10 d.downtime_id, b.bank_name, d.start_time, d.end_time, d.reason,
       COUNT(t.txn_id) AS txns_attempted,
       SUM(CASE WHEN t.status<>'Success' THEN 1 ELSE 0 END) AS non_success
FROM bank_downtime d
JOIN banks b ON b.bank_id = d.bank_id
LEFT JOIN transactions t ON t.sender_bank_id = d.bank_id
                        AND t.txn_timestamp BETWEEN d.start_time AND d.end_time
GROUP BY d.downtime_id, b.bank_name, d.start_time, d.end_time, d.reason
ORDER BY non_success DESC;

-- =====================================================================
-- SECTION E : HIGH-VALUE & FRAUD PATTERNS
-- =====================================================================

-- E1. Amount bands
SELECT amount_band, COUNT(*) AS txns,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct,
       SUM(CAST(is_fraud AS INT)) AS fraud_txns
FROM (SELECT status, is_fraud,
             CASE WHEN amount < 500   THEN '1. < 500'
                  WHEN amount < 2000  THEN '2. 500-1,999'
                  WHEN amount < 10000 THEN '3. 2,000-9,999'
                  WHEN amount < 50000 THEN '4. 10,000-49,999'
                  ELSE '5. 50,000+' END AS amount_band
      FROM transactions) x
GROUP BY amount_band
ORDER BY amount_band;

-- E2. High-value (>= 50,000) transactions: kitne aur kitne risky?
SELECT COUNT(*) AS high_value_txns,
       ROUND(100.0*COUNT(*)/(SELECT COUNT(*) FROM transactions),2)    AS pct_of_txns,
       ROUND(100.0*SUM(amount)/(SELECT SUM(amount) FROM transactions),2) AS pct_of_value,
       SUM(CAST(is_fraud AS INT)) AS confirmed_fraud,
       ROUND(100.0*AVG(1.0*is_fraud),2) AS fraud_rate_pct,
       ROUND(100.0*AVG(CASE WHEN status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct
FROM transactions
WHERE amount >= 50000;

-- E3. Fraud rate: raat (00-05) vs baaki din
SELECT period, COUNT(*) AS txns, SUM(CAST(is_fraud AS INT)) AS fraud,
       ROUND(100.0*AVG(1.0*is_fraud),2) AS fraud_rate_pct, ROUND(AVG(amount),0) AS avg_amount
FROM (SELECT is_fraud, amount,
             CASE WHEN txn_hour BETWEEN 0 AND 5 THEN 'Night 00-05' ELSE 'Rest of day' END AS period
      FROM transactions) x
GROUP BY period;

-- E4. User ke apne average se 5x zyada amount
WITH u AS (
    SELECT user_id, AVG(amount) AS avg_amt, COUNT(*) AS n FROM transactions GROUP BY user_id
)
SELECT TOP 15 t.txn_id, t.user_id, t.txn_timestamp, t.amount, ROUND(u.avg_amt,0) AS user_avg,
       ROUND(t.amount/u.avg_amt,1) AS times_avg, t.status, t.is_fraud
FROM transactions t
JOIN u ON u.user_id = t.user_id
WHERE u.n >= 3 AND t.amount > 5*u.avg_amt AND t.amount >= 20000
ORDER BY times_avg DESC;

-- E5. Naye accounts (< 30 din purane) vs purane accounts
SELECT account_type, COUNT(*) AS txns, ROUND(AVG(amount),0) AS avg_amount,
       SUM(CAST(is_fraud AS INT)) AS fraud_txns, ROUND(100.0*AVG(1.0*is_fraud),2) AS fraud_rate_pct
FROM (SELECT t.amount, t.is_fraud,
             CASE WHEN DATEDIFF(DAY, u.account_open_date, t.txn_date) < 30 THEN 'New (<30 days)' ELSE 'Established' END AS account_type
      FROM transactions t
      JOIN users u ON u.user_id = t.user_id) x
GROUP BY account_type;

-- E6. Merchant category risk
SELECT m.category, m.risk_level, COUNT(*) AS txns, ROUND(AVG(t.amount),0) AS avg_amount,
       SUM(CAST(t.is_fraud AS INT)) AS fraud_txns,
       ROUND(100.0*AVG(1.0*t.is_fraud),2) AS fraud_rate_pct,
       ROUND(100.0*AVG(CASE WHEN t.status='Failed' THEN 1.0 ELSE 0 END),2) AS failed_pct
FROM transactions t
JOIN merchants m ON m.merchant_id = t.merchant_id
GROUP BY m.category, m.risk_level
ORDER BY fraud_rate_pct DESC, txns DESC;

-- E7. VELOCITY: 10 minute ke andar 4+ transactions karne wale users
SELECT user_id, window_start, txns_in_10min, total_amount
FROM (
    SELECT t1.user_id, t1.txn_timestamp AS window_start,
           COUNT(*) AS txns_in_10min,
           ROUND(SUM(t2.amount),0) AS total_amount,
           ROW_NUMBER() OVER (PARTITION BY t1.user_id ORDER BY COUNT(*) DESC, t1.txn_timestamp) AS rn
    FROM transactions t1
    JOIN transactions t2 ON t2.user_id = t1.user_id
                        AND t2.txn_timestamp >= t1.txn_timestamp
                        AND t2.txn_timestamp <  DATEADD(MINUTE, 10, t1.txn_timestamp)
    GROUP BY t1.user_id, t1.txn_id, t1.txn_timestamp
    HAVING COUNT(*) >= 4
) x
WHERE rn = 1
ORDER BY txns_in_10min DESC, total_amount DESC;

-- E8. Confirmed fraud ka pattern-wise breakup
SELECT pattern, COUNT(*) AS fraud_txns, ROUND(SUM(amount),0) AS fraud_value_inr, ROUND(AVG(amount),0) AS avg_amount
FROM (SELECT t.amount,
             CASE WHEN m.risk_level = 'High' THEN 'High-risk merchant'
                  WHEN DATEDIFF(DAY, u.account_open_date, t.txn_date) < 30
                       AND t.txn_hour BETWEEN 0 AND 5 THEN 'New account + night'
                  WHEN t.txn_type = 'P2P' THEN 'P2P velocity burst'
                  ELSE 'Other' END AS pattern
      FROM transactions t
      JOIN users u ON u.user_id = t.user_id
      LEFT JOIN merchants m ON m.merchant_id = t.merchant_id
      WHERE t.is_fraud = 1) x
GROUP BY pattern
ORDER BY fraud_txns DESC;

-- E9. Fraud: KYC level aur city ke hisaab se
SELECT u.kyc_status, COUNT(*) AS txns, SUM(CAST(t.is_fraud AS INT)) AS fraud_txns,
       ROUND(100.0*AVG(1.0*t.is_fraud),2) AS fraud_rate_pct
FROM transactions t JOIN users u ON u.user_id = t.user_id
GROUP BY u.kyc_status;

SELECT u.city, COUNT(*) AS txns, SUM(CAST(t.is_fraud AS INT)) AS fraud_txns,
       ROUND(100.0*AVG(1.0*t.is_fraud),2) AS fraud_rate_pct
FROM transactions t JOIN users u ON u.user_id = t.user_id
GROUP BY u.city
ORDER BY fraud_rate_pct DESC;

-- E10. Kya fraud transactions nikal gaye? (status check)
SELECT status, COUNT(*) AS fraud_txns, ROUND(SUM(amount),0) AS value_inr
FROM transactions WHERE is_fraud = 1 GROUP BY status;

-- =====================================================================
-- SECTION F : RULE-BASED FRAUD DETECTION (advanced)
-- Risk points -> flag -> precision / recall check against is_fraud
-- =====================================================================
GO
CREATE OR ALTER VIEW v_txn_scored AS
SELECT t.txn_id, t.user_id, t.txn_timestamp, t.amount, t.status, t.is_fraud,
       CASE WHEN t.amount >= 25000 THEN 2 ELSE 0 END                                  AS pts_amount,
       CASE WHEN t.txn_hour BETWEEN 0 AND 5 THEN 2 ELSE 0 END                         AS pts_night,
       CASE WHEN DATEDIFF(DAY, u.account_open_date, t.txn_date) < 30 THEN 2 ELSE 0 END AS pts_new_acct,
       CASE WHEN m.risk_level = 'High' THEN 2 ELSE 0 END                              AS pts_merchant,
       CASE WHEN (SELECT COUNT(*) FROM transactions v
                  WHERE v.user_id = t.user_id
                    AND v.txn_timestamp BETWEEN DATEADD(MINUTE,-10,t.txn_timestamp) AND t.txn_timestamp) >= 4
            THEN 3 ELSE 0 END                                                         AS pts_velocity
FROM transactions t
JOIN users u ON u.user_id = t.user_id
LEFT JOIN merchants m ON m.merchant_id = t.merchant_id;
GO

-- F1. Risk score distribution vs fraud
SELECT risk_score, COUNT(*) AS txns, SUM(CAST(is_fraud AS INT)) AS fraud_txns
FROM (SELECT is_fraud, pts_amount + pts_night + pts_new_acct + pts_merchant + pts_velocity AS risk_score
      FROM v_txn_scored) s
GROUP BY risk_score
ORDER BY risk_score;

-- F2. Confusion matrix. DECLARE wali line ko SELECT ke saath hi select karke run karo.
--     @threshold badal kar alag cut-off try karo (2, 3, 4, 5 ...).
DECLARE @threshold INT = 4;
SELECT SUM(CASE WHEN flagged=1 AND is_fraud=1 THEN 1 ELSE 0 END) AS true_positive,
       SUM(CASE WHEN flagged=1 AND is_fraud=0 THEN 1 ELSE 0 END) AS false_positive,
       SUM(CASE WHEN flagged=0 AND is_fraud=1 THEN 1 ELSE 0 END) AS false_negative,
       SUM(CASE WHEN flagged=0 AND is_fraud=0 THEN 1 ELSE 0 END) AS true_negative,
       ROUND(100.0*SUM(CASE WHEN flagged=1 AND is_fraud=1 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN flagged=1 THEN 1 ELSE 0 END),0),1) AS precision_pct,
       ROUND(100.0*SUM(CASE WHEN flagged=1 AND is_fraud=1 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN is_fraud=1 THEN 1 ELSE 0 END),0),1) AS recall_pct
FROM (SELECT is_fraud,
             CASE WHEN pts_amount + pts_night + pts_new_acct + pts_merchant + pts_velocity >= @threshold THEN 1 ELSE 0 END AS flagged
      FROM v_txn_scored) s;

-- F3. Fraud-ops team ko bhejne wale high-risk transactions (score >= 4, abhi confirmed fraud nahi)
SELECT TOP 15 txn_id, user_id, txn_timestamp, amount, status,
       pts_amount + pts_night + pts_new_acct + pts_merchant + pts_velocity AS risk_score
FROM v_txn_scored
WHERE pts_amount + pts_night + pts_new_acct + pts_merchant + pts_velocity >= 4 AND is_fraud = 0
ORDER BY risk_score DESC, amount DESC;

-- =====================================================================
-- SECTION G : EXECUTIVE SUMMARY (ek query mein poora summary)
-- =====================================================================
SELECT COUNT(*) AS total_txns,
       ROUND(100.0*AVG(CASE WHEN status='Success' THEN 1.0 ELSE 0 END),2) AS success_pct,
       ROUND(100.0*AVG(CASE WHEN status='Failed'  THEN 1.0 ELSE 0 END),2) AS failed_pct,
       ROUND(100.0*AVG(CASE WHEN status='Pending' THEN 1.0 ELSE 0 END),2) AS pending_pct,
       ROUND(SUM(CASE WHEN status='Failed'  THEN amount END),0) AS failed_value_inr,
       ROUND(SUM(CASE WHEN status='Pending' THEN amount END),0) AS pending_value_inr,
       SUM(CAST(is_fraud AS INT)) AS confirmed_fraud_txns,
       ROUND(SUM(CASE WHEN is_fraud=1 THEN amount END),0) AS fraud_value_inr,
       SUM(CASE WHEN failure_reason='Bank Server Down' THEN 1 ELSE 0 END) AS bank_down_failures
FROM transactions;
