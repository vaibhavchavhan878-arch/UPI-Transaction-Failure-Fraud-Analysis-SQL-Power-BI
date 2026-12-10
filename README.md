# UPI Transaction Failure & Fraud Pattern Analysis (SQL Server + Power BI)

Analysis of 2,000 UPI transactions (Sep–Nov 2026) to understand payment failures, gateway performance, bank downtime and fraud patterns, with a 4-page Power BI dashboard.

> **Note:** The dataset is synthetic (generated with realistic patterns). It is not real NPCI or bank data.

## Business problem
Every failed UPI payment frustrates a customer and every undetected fraud costs money. This project answers:
1. How many transactions succeed, fail or stay pending, and why?
2. Which payment gateways and UPI apps perform worst?
3. How much damage does bank server downtime cause?
4. Which high-value or unusual transactions look like fraud?

## Tools
SQL Server (T-SQL, SSMS) | Power BI (DAX, data modelling) | CSV

## Database design
| Table | Rows | Purpose |
|---|---|---|
| `transactions` | 2,000 | Time, amount, status, failure reason, gateway, app, fraud label |
| `banks` | 10 | Bank name and type |
| `users` | 300 | City, KYC level, account open date |
| `merchants` | 28 | Category and risk level |
| `bank_downtime` | 22 | Bank outage windows |

## What I did

**SQL**
- Created the schema and loaded the data
- Wrote 35+ queries using joins, CTEs, subqueries and window functions (LAG, RANK, ROW_NUMBER)
- Analysed status split, failure reasons, gateway and app performance, hourly and monthly trends
- Linked failures to bank outages using time-range joins
- Built a rule-based fraud scoring view and measured precision and recall

**Power BI**
- Connected Power BI to SQL Server and built the data model with relationships and a date table
- Created calculated columns and DAX measures (Success %, Failed %, Fraud Rate %, etc.)
- Built a 4-page dashboard: Overview, Gateway & App Performance, Bank Downtime, Fraud & High Values

## Key findings
- Success rate was 86.8%, failed 10.7% and pending 2.5%; failed payments were worth about ₹8.6 lakh
- PayU had the highest failure rate (14.6% vs 10.7% overall)
- Bank downtime caused 97 "Bank Server Down" failures, all matching logged outage windows
- Payments of ₹50,000 and above were 2.8% of transactions but 62% of total value, and 45% of them were confirmed fraud
- Night-time (00–05 hrs) fraud rate was about 31% compared with under 1% for the rest of the day
- A simple 5-rule fraud score caught 64% of confirmed fraud with 71% precision

## Power BI dashboard preview
![Overview](pbi_overview.png)
![Gateway and App Performance](pbi_gateway_app.png)
![Bank Downtime](pbi_bank_downtime.png)
![Fraud and High Values](pbi_fraud.png)

## SQL results preview
![Status split](sql_status_split.png)
![Failure reasons](sql_failure_reasons.png)
![Gateway scorecard](sql_gateway_scorecard.png)
![Bank downtime](sql_bank_downtime.png)
![High value fraud](sql_high_value_fraud.png)
![Fraud rules](sql_fraud_rules.png)

## Recommendations
- Reroute traffic away from banks during known outages and show a clear "bank is down" message
- Review the weakest gateway's integration or shift volume to better performers
- Add step-up authentication for high-value, night-time payments from new accounts
- Apply a velocity limit (many payments within minutes) and hold the next transfer for review

## Repository structure
```
├── 01_create_tables.sql      create the 5 tables
├── 02_insert_data.sql        load the data
├── 03_analysis_queries.sql   analysis queries
├── UPI Project.pbix          Power BI dashboard
└── *.png                     SQL and dashboard screenshots
```

## How to run
1. In SQL Server (SSMS), run `01_create_tables.sql`, then `02_insert_data.sql`
2. Run queries from `03_analysis_queries.sql` one at a time
3. Open `UPI Project.pbix` in Power BI Desktop (to refresh, point it to your own SQL Server)

## How to run
1. In SQL Server (SSMS), run `sql/01_create_tables.sql`, then `sql/02_insert_data.sql`
2. Run queries from `sql/03_analysis_queries.sql` one at a time
3. Open the `.pbix` file in Power BI Desktop (to refresh, point it to your own SQL Server)

## Limitations
Synthetic data and a small sample (2,000 rows); fraud labels were assigned by the data generator, not by a real investigation.
