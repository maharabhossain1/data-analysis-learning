# Data Analytics SQL Practice Environment

A self-contained PostgreSQL environment with 6 real-world business schemas for practicing SQL — from basic queries to advanced analytics patterns.

---

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) installed and running

---

## Quick Start

```bash
# 1. Start the database (first run downloads Postgres and builds all schemas automatically)
docker compose up -d

# 2. Check it's ready
docker compose ps

# 3. Open a SQL shell
docker exec -it analytics-db psql -U analytics -d analytics
```

That's it. All 6 schemas are already loaded and populated with data.

**Connection string** (for GUI tools like DBeaver, TablePlus, DataGrip):
```
Host: localhost  |  Port: 5432  |  User: analytics  |  Password: analytics123  |  DB: analytics
```

---

## What's Inside

Six independent PostgreSQL schemas, each modelling a real business domain:

| Schema | Prefix | What it covers |
|--------|--------|----------------|
| E-Commerce | `ecom` | customers, orders, products, payments, reviews, returns |
| Healthcare | `hc` | hospitals, doctors, patients, insurance, appointments, claims |
| Web Analytics | `wa` | sessions, page views, events, conversions, A/B tests |
| Procurement | `proc` | suppliers, purchase orders, warehouses, inventory |
| Garments | `gmt` | brands, collections, production orders, quality checks, retail sales |
| Financial | `fin` | clients, accounts, transactions, loans, credit cards |

Practice questions are in [`PRACTICE_QUESTIONS.md`](./PRACTICE_QUESTIONS.md) — 100+ questions from Basic → Intermediate → Advanced, plus cross-schema challenges and window function drills.

---

## Useful psql Commands

Once inside the SQL shell (`docker exec -it analytics-db psql -U analytics -d analytics`):

```sql
\dn                      -- list all schemas
\dt ecom.*               -- list tables in the ecom schema
\d ecom.orders           -- describe a table (columns, types, constraints)
\timing                  -- toggle query execution time display
\e                       -- open current query in your $EDITOR
\q                       -- quit
```

---

## Run a Query Without Entering the Shell

```bash
docker exec -it analytics-db psql -U analytics -d analytics -c "SELECT COUNT(*) FROM ecom.orders;"
```

---

## Import Your Own Data

**SQL file:**
1. Drop your `.sql` file into the `imports/` folder
2. Run:
```bash
docker exec -it analytics-db psql -U analytics -d analytics -f /imports/your-file.sql
```

**CSV file:**
1. Drop your `.csv` into `imports/`
2. Create the target table, then:
```bash
docker exec -it analytics-db psql -U analytics -d analytics -c \
  "\COPY your_schema.table_name FROM '/imports/your-file.csv' DELIMITER ',' CSV HEADER;"
```

---

## Reset to a Clean State

```bash
# Wipe all data and re-run the init scripts from scratch
docker compose down -v && docker compose up -d
```

> The `init/` scripts only run on the very first container start. This is the only way to re-run them.

---

## Stop the Database

```bash
# Stop (data is preserved)
docker compose down

# Stop and delete all data
docker compose down -v
```

---

## Project Structure

```
.
├── docker-compose.yml          # PostgreSQL container config
├── init/                       # SQL scripts that build and seed all schemas (auto-run once)
│   ├── 00_extensions.sql
│   ├── 01_ecommerce.sql
│   ├── 02_healthcare.sql
│   ├── 03_web_analytics.sql
│   ├── 04_procurement.sql
│   ├── 05_garments.sql
│   └── 06_financial.sql
├── questions/                  # Per-schema practice question sets
├── imports/                    # Drop CSV or SQL files here to load into the DB
├── docs/                       # Deep-dive PostgreSQL reference guides
└── PRACTICE_QUESTIONS.md       # Master index of all 100+ questions
```
