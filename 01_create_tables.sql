-- =====================================================================
-- UPI / FinTech Transaction Failure & Fraud Analysis  (SQL SERVER / SSMS)
-- 01_create_tables.sql
-- Pehle upar dropdown mein apna database select karo (ya neeche ka USE line chalao).
-- =====================================================================
USE UPI_Transaction_Froud_analysis;   -- <-- agar aapke database ka naam alag hai toh yahan badlo
GO

-- Purani tables hata do (dobara run karne par error na aaye)
DROP TABLE IF EXISTS transactions;
DROP TABLE IF EXISTS bank_downtime;
DROP TABLE IF EXISTS merchants;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS banks;
GO

CREATE TABLE banks (
    bank_id    INT          NOT NULL PRIMARY KEY,
    bank_name  VARCHAR(50)  NOT NULL,
    bank_type  VARCHAR(20)  NOT NULL            -- Public / Private / Small Finance
);

CREATE TABLE users (
    user_id            INT         NOT NULL PRIMARY KEY,
    city               VARCHAR(30),
    age_group          VARCHAR(10),
    kyc_status         VARCHAR(10),             -- Full KYC / Min KYC
    account_open_date  DATE,
    primary_bank_id    INT,
    FOREIGN KEY (primary_bank_id) REFERENCES banks(bank_id)
);

CREATE TABLE merchants (
    merchant_id    INT         NOT NULL PRIMARY KEY,
    merchant_name  VARCHAR(50),
    category       VARCHAR(30),
    risk_level     VARCHAR(10)                  -- Low / Medium / High
);

CREATE TABLE bank_downtime (
    downtime_id  INT          NOT NULL PRIMARY KEY,
    bank_id      INT          NOT NULL,
    start_time   DATETIME2(0) NOT NULL,
    end_time     DATETIME2(0) NOT NULL,
    reason       VARCHAR(40),
    FOREIGN KEY (bank_id) REFERENCES banks(bank_id)
);

CREATE TABLE transactions (
    txn_id            VARCHAR(12)   NOT NULL PRIMARY KEY,
    txn_timestamp     DATETIME2(0)  NOT NULL,
    txn_date          DATE          NOT NULL,
    txn_hour          TINYINT       NOT NULL,
    user_id           INT           NOT NULL,
    sender_bank_id    INT           NOT NULL,
    receiver_bank_id  INT           NOT NULL,
    merchant_id       INT           NULL,       -- NULL for P2P transfers
    txn_type          VARCHAR(20),              -- P2M / P2P / Bill Payment / Collect Request
    upi_app           VARCHAR(20),
    payment_gateway   VARCHAR(20),
    device_type       VARCHAR(10),
    amount            DECIMAL(12,2) NOT NULL,
    status            VARCHAR(10)   NOT NULL,   -- Success / Failed / Pending
    failure_reason    VARCHAR(40)   NULL,
    response_time_ms  INT,
    is_fraud          TINYINT       NOT NULL,   -- 1 = confirmed fraud after investigation
    FOREIGN KEY (user_id)          REFERENCES users(user_id),
    FOREIGN KEY (sender_bank_id)   REFERENCES banks(bank_id),
    FOREIGN KEY (receiver_bank_id) REFERENCES banks(bank_id),
    FOREIGN KEY (merchant_id)      REFERENCES merchants(merchant_id)
);

CREATE INDEX idx_txn_date   ON transactions(txn_date);
CREATE INDEX idx_txn_status ON transactions(status);
CREATE INDEX idx_txn_user   ON transactions(user_id);
GO

SELECT name AS table_created FROM sys.tables ORDER BY name;
