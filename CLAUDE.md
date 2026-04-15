# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A self-contained SQL learning environment with 6 PostgreSQL schemas representing real-world business domains. The database runs in Docker and is pre-populated with seed data for practicing SQL queries from basic to advanced levels.

## Database Management

```bash
# Start PostgreSQL container
docker compose up -d

# Connect to interactive SQL shell
docker exec -it analytics-db psql -U analytics -d analytics

# Run a one-off SQL query
docker exec -it analytics-db psql -U analytics -d analytics -c "SELECT ..."

# Import a SQL file from imports/
docker exec -it analytics-db psql -U analytics -d analytics -f /imports/filename.sql

# Import a CSV into a table
docker exec -it analytics-db psql -U analytics -d analytics -c "\COPY table_name FROM '/imports/file.csv' DELIMITER ',' CSV HEADER;"

# Wipe all data and re-initialize from init/ scripts
docker compose down -v && docker compose up -d

# Stop without losing data
docker compose down
```

**Connection string:** `postgresql://analytics:analytics123@localhost:5432/analytics`

## Architecture

### Database Schemas

Six independent PostgreSQL schemas, each in a corresponding `init/0N_*.sql` initialization file (auto-run on first container start):

| Schema | Prefix | Domain |
|--------|--------|--------|
| E-Commerce | `ecom` | customers, orders, products, payments, reviews, returns |
| Healthcare | `hc` | hospitals, doctors, patients, insurance, appointments, claims |
| Web Analytics | `wa` | sites, sessions, page_views, events, conversions, A/B tests |
| Procurement | `proc` | suppliers, purchase_orders, warehouses, inventory |
| Garments | `gmt` | brands, garments, production_orders, quality_checks, retail_sales |
| Financial | `fin` | banks, accounts, transactions, loans, credit_cards |

### Practice Questions

- `PRACTICE_QUESTIONS.md` — master index of 100+ questions by schema and difficulty
- `questions/0N_*.md` — per-schema question sets (Basic → Intermediate → Advanced)
- `questions/07_cross_schema.md` — multi-schema join challenges

### Reference Documentation

`docs/` contains 13 deep-dive guides on PostgreSQL internals, indexing, transactions, replication, security, database design, and Django ORM integration.

### Data Imports

The `imports/` directory is mounted into the container at `/imports/` — place CSV or SQL files there to load custom data.

## Key Design Notes

- **Schema isolation**: Each business domain is a separate PostgreSQL schema. Cross-schema queries prefix tables with the schema name (e.g., `ecom.customers`, `hc.patients`).
- **Seed data**: All data is generated in `init/` SQL files. To reset to a clean state, use `docker compose down -v`.
- **No application code**: This is data-only — no build system, no tests, no linter. All work happens in SQL.
- **`init/` scripts run once**: Docker only runs initialization scripts on first volume creation. Changes to `init/` files require `docker compose down -v` to take effect.
