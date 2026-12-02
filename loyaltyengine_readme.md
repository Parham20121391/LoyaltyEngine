# 🌟 LoyaltyEngine — Smart Customer Loyalty, SMS Club & Churn Prevention Engine

**LoyaltyEngine** is a full-stack **MarTech / Loyalty CRM & POS** solution built on **Microsoft SQL Server** and **Python (Flask + pyodbc)**. Designed for retail chains, cafés, restaurants, and boutiques, it enables frictionless, mobile-number-based customer loyalty—without requiring customers to install a mobile app.

The system handles instant POS checkout, referral networks (Self-Join), automated tier upgrades, point expiration ledgers, single-use coupon fraud prevention, behavioral churn detection, and an automated SMS outbox queue.

---

## ✨ Key Features

### 🗄️ Database Layer (`LoyaltyEngineDB` — SQL Server)
* **Normalized 9-Table Schema:** Built with strict data integrity (`PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `CHECK`, `DEFAULT`), `BIGINT` keys for high-volume tables (`Purchases`, `PointLedger`), `DECIMAL(18,0)` for currency, and `DATETIME2` for precise timestamps.
* **Self-Referencing Referral Network:** Models customer-to-customer referrals via `Members.ReferrerMemberID` with a `CHECK (ReferrerMemberID <> MemberID)` guard against self-referrals.
* **ACID Stored Procedures (`TRY...CATCH` + Transactions):**
  * `sp_RegisterMemberWithReferral` — Registers new members, awards +100 referral bonus points (6-month expiry), and queues welcome/referral SMS.
  * `sp_RecordPurchaseAndAwardPoints` — Validates coupons atomically (ownership, redemption status, expiration), calculates tier-multiplied points, records purchases, and updates balances.
  * `sp_RedeemPointsForCoupon` — Deducts available points safely (never negative) and issues unique, expiring single-use coupon codes.
  * `sp_ExpireOutdatedPoints` — Batch-expires outdated ledger rows and logs negative `Expire` entries.
* **Triggers & Audit Protection:**
  * `trg_AutoUpgradeMemberTier` (`AFTER UPDATE`) — Automatically upgrades membership tiers (`Bronze` → `Silver` → `Gold` → `VIP`), logs changes in `TierUpgradeLogs`, and queues congratulatory SMS.
  * `trg_PreventPurchaseDelete` & `trg_PreventPointLedgerDelete` (`INSTEAD OF DELETE`) — Strictly blocks physical deletion of financial and point history.
* **Advanced Analytics & Views:**
  * `vw_ReferralNetworkTree` (Self-Join with `Direct / Organic` fallback).
  * `vw_ActiveMemberCoupons` (Real-time POS coupon lookup).
  * `vw_ChurnWinBackTargets` (45+ days inactive buyers prioritized via `CASE`).
  * **Window Functions (`DENSE_RANK`, `ROW_NUMBER`)** for city-level Top Whales and monthly branch rankings.
  * **Behavioral Churn Detection (`ALL` + `NOT EXISTS`)** and **Brand Advocates (`EXISTS`)**.
  * **Monthly Point Liability Balance (`UNION ALL` + `GROUP BY`)**.
* **Performance, Archiving & Backup:**
  * Composite and unique indexes on `Members(MobileNumber)`, `Coupons(CouponCode)`, `Purchases(MemberID, PurchaseDate)`, and `PointLedger(ExpiresAt, RemainingPoints)`.
  * Automated archiving of sent SMS older than 6 months into `SMSOutboxQueue_Archive`.
  * Full (`FULL BACKUP`) and Differential (`DIFFERENTIAL BACKUP`) database backup scripts.

### 💻 Web Application Layer (`03_App`)
* **Modern SaaS Studio UI:** Glassmorphism design, **Dark / Light Mode**, interactive **Chart.js** analytics, cursor-tracking spotlight cards, and celebratory confetti feedback.
* **Cashier POS:** Instant 11-digit mobile lookup, interactive **3D Holographic Digital Loyalty Pass**, active coupon viewer, and atomic checkout.
* **Member 360° Slide-Over Drawer:** Click any member row to inspect live points, coupons, and recent purchases via AJAX without reloading.
* **Global Command Palette (`Ctrl + K`):** Instant keyboard navigation across all modules and demo accounts.
* **Built-in Defense Lab (`/defense`):** One-click, rollback-protected live test suite verifying all 8 critical security and business-logic edge cases.
* **100% SQL Injection Safe:** Every query and stored procedure call uses strict parameterized queries (`?`).

---

## 📂 Project Structure

```text
LoyaltyEngine_Project/
├── 01_Docs/                         # ERD diagram and technical documentation
├── 02_SQL_Scripts/                  # Ordered SQL Server setup & test scripts
│   ├── 01_Schema_DDL.sql            # Database, tables, keys & CHECK constraints
│   ├── 02_Seed_Data.sql             # Realistic multi-month sample dataset
│   ├── 03_Functions_UDF.sql         # Scalar & Table-Valued Functions
│   ├── 04_Triggers.sql              # Auto tier-upgrade & anti-delete triggers
│   ├── 05_Stored_Procedures.sql     # 4 transactional ACID stored procedures
│   ├── 06_Views_And_Reports.sql     # Views, Window Functions & Churn analytics
│   ├── 07_Indexes_Archive_Backup.sql# Indexes, SMS archive & Full/Diff backups
│   ├── 08_Edge_Case_Tests.sql       # Automated T-SQL edge-case verification
│   └── 09_Switch_To_English.sql     # English localization for data & errors
├── 03_App/                          # Python Flask Web Application
│   ├── db.py                        # Auto-detecting SQL Server ODBC connector
│   ├── web_app.py                   # Flask routes, APIs & UI templates
│   └── static/
│       ├── studio.css               # Design system, Dark/Light themes & animations
│       └── motion.js                # 3D tilt, Ctrl+K, 360° Drawer & Defense Lab
├── 04_Backups/                      # SQL Server .bak files (Full & Differential)
└── README.md                        # Project documentation
```

---

## 🚀 Quick Start & Installation

### 1. Prerequisites
* **Microsoft SQL Server** (2019 or 2022) & **SSMS**
* **Python 3.10+**
* **ODBC Driver 17 or 18 for SQL Server**

### 2. Database Setup (SQL Server)
Open **SQL Server Management Studio (SSMS)** and execute the scripts inside `02_SQL_Scripts/` in numerical order (`01` through `09`):
1. `01_Schema_DDL.sql`
2. `02_Seed_Data.sql`
3. `03_Functions_UDF.sql`
4. `04_Triggers.sql`
5. `05_Stored_Procedures.sql`
6. `06_Views_And_Reports.sql`
7. `07_Indexes_Archive_Backup.sql`
8. `09_Switch_To_English.sql` *(optional: ensures all seed data & messages are in English)*

> **Alternative:** Restore the pre-built database directly from `04_Backups/LoyaltyEngineDB_Full.bak`.

### 3. Application Setup (Python)
Install the required dependencies:
```bash
pip install pyodbc flask
```

Verify the database connection (if using SQL Server Express, update `SERVER_NAME` in `03_App/db.py` to `r"localhost\SQLEXPRESS"`):
```bash
python 03_App/db.py
```

### 4. Launch the Web Application
```bash
python 03_App/web_app.py
```
Open your browser and navigate to:
👉 **`http://127.0.0.1:5000`**

---

## 🛡️ Verified Defense & Edge-Case Tests (`8/8 Passed`)

You can run all 8 critical scenarios live from the **Defense Lab** (`/defense`) tab in the web app (or via `08_Edge_Case_Tests.sql` in SSMS):

| # | Test Scenario | Protection Mechanism | Expected Result |
|---|--------------|----------------------|-----------------|
| 1 | **Redeemed Coupon Reuse** (`CPN-USED-001`) | `sp_RecordPurchaseAndAwardPoints` | Blocked (`50025`) + Rollback |
| 2 | **Expired Coupon Usage** (`CPN-EXPR-009`) | `sp_RecordPurchaseAndAwardPoints` | Blocked (`50026`) + Rollback |
| 3 | **Cross-Member Coupon Theft** | `sp_RecordPurchaseAndAwardPoints` | Blocked (`50024`) + Rollback |
| 4 | **Self-Referral Attempt** | `sp_RegisterMemberWithReferral` & `CHECK` | Blocked (`50011`) + Rollback |
| 5 | **Negative Point Balance Guard** | `sp_RedeemPointsForCoupon` & `CHECK` | Blocked (`50032`) + Rollback |
| 6 | **Physical `DELETE` on `Purchases`** | `trg_PreventPurchaseDelete` | Blocked (`50001`) |
| 7 | **Physical `DELETE` on `PointLedger`** | `trg_PreventPointLedgerDelete` | Blocked (`50002`) |
| 8 | **SQL Injection (`' OR '1'='1`)** | Parameterized Queries (`?`) | 0 rows leaked, safely rejected |

---

## 🛠️ Tech Stack
* **Database:** Microsoft SQL Server (T-SQL)
* **Backend:** Python 3, Flask, `pyodbc`
* **Frontend:** HTML5, CSS3 (Custom Glassmorphism Design System), Vanilla JavaScript, Chart.js