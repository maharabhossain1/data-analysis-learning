# Advanced PostgreSQL Features: The Complete Senior Engineer's Guide

> Tier 3 — Senior Database Engineer Reference
> PostgreSQL 14+ unless otherwise noted. GUC defaults are for PostgreSQL 16.

---

## Table of Contents

1. [Declarative Table Partitioning](#1-declarative-table-partitioning)
2. [JSONB — Deep Dive](#2-jsonb--deep-dive)
3. [Full-Text Search](#3-full-text-search)
4. [Window Functions — Advanced Patterns](#4-window-functions--advanced-patterns)
5. [CTEs — Materialization and Optimization](#5-ctes--materialization-and-optimization)
6. [Lateral Joins](#6-lateral-joins)
7. [Materialized Views](#7-materialized-views)
8. [Generated Columns](#8-generated-columns)
9. [Foreign Data Wrappers](#9-foreign-data-wrappers)
10. [Array Types and Operations](#10-array-types-and-operations)
11. [Inheritance and Table Hierarchies](#11-inheritance-and-table-hierarchies)
12. [Parallel Query Deep Dive](#12-parallel-query-deep-dive)
13. [Advisory Locks](#13-advisory-locks)
14. [Row-Level Security (RLS)](#14-row-level-security-rls)

---

## 1. Declarative Table Partitioning

### Why Partitioning

Partitioning splits one logical table into many physical child tables. The reasons to do it are concrete and measurable:

- **Partition pruning**: the planner eliminates irrelevant child tables at plan time. A query for `WHERE created_at BETWEEN '2025-01-01' AND '2025-01-31'` never touches the 2024 or 2023 partitions. On a 5-billion-row table spread over 60 monthly partitions, you may be scanning 1/60th of the data.
- **Faster VACUUM**: VACUUM is per-relation. A monthly partition of 50M rows vacuums in seconds; vacuuming a monolithic 3B-row table can take hours and bloat the visibility map across the whole table.
- **Archival**: detach old partitions with `DETACH PARTITION`, dump them, drop them, or move them to cold storage — without touching live data.
- **Parallelism**: the planner can assign parallel workers per partition (partition-wise join and aggregation).

**When NOT to partition**: Tables under ~100M rows rarely benefit. You pay overhead in planning time (more child relations to consider), complexity in index management, and limitations on unique constraints. Partitioning is not a substitute for proper indexing.

---

### Range Partitioning

The most common pattern: time-series data partitioned by month or quarter.

```sql
-- Create the partitioned parent table.
-- The parent holds no rows directly; it is purely a logical container.
CREATE TABLE events (
    id          bigserial,
    created_at  timestamptz NOT NULL,
    user_id     bigint      NOT NULL,
    event_type  text        NOT NULL,
    payload     jsonb
) PARTITION BY RANGE (created_at);

-- January 2025 partition.
-- FOR VALUES FROM is inclusive, TO is exclusive — standard half-open interval.
CREATE TABLE events_2025_01
    PARTITION OF events
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');

-- February 2025 partition.
CREATE TABLE events_2025_02
    PARTITION OF events
    FOR VALUES FROM ('2025-02-01') TO ('2025-03-01');

-- March 2025 partition.
CREATE TABLE events_2025_03
    PARTITION OF events
    FOR VALUES FROM ('2025-03-01') TO ('2025-04-01');

-- Default partition: catches rows that don't fit any other partition.
-- Without this, an INSERT with an out-of-range value raises an error.
-- With it, the row lands here — useful but must be monitored.
CREATE TABLE events_default
    PARTITION OF events
    DEFAULT;
```

```sql
-- Insert routes automatically to the correct child partition.
INSERT INTO events (created_at, user_id, event_type, payload)
VALUES
    ('2025-01-15 10:30:00+00', 42, 'page_view', '{"url": "/home"}'),
    ('2025-02-03 14:22:00+00', 99, 'purchase',  '{"amount": 49.99}');

-- Querying the parent is transparent — PostgreSQL unions all children.
SELECT event_type, count(*)
FROM   events
WHERE  created_at >= '2025-01-01'
  AND  created_at <  '2025-02-01'
GROUP BY event_type;
-- The planner prunes events_2025_02, events_2025_03, events_default entirely.
```

```sql
-- Confirm partition pruning with EXPLAIN.
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM events
WHERE  created_at >= '2025-01-01'
  AND  created_at <  '2025-02-01';
-- Look for "Partitions: events_2025_01" and "Pruned Partitions: ..." in output.
```

---

### List Partitioning

Good for low-cardinality categorical columns: country codes, status enums, region labels.

```sql
CREATE TABLE orders (
    id         bigserial,
    region     text        NOT NULL,
    amount     numeric     NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
) PARTITION BY LIST (region);

CREATE TABLE orders_us
    PARTITION OF orders
    FOR VALUES IN ('US', 'CA');  -- United States and Canada in same shard

CREATE TABLE orders_eu
    PARTITION OF orders
    FOR VALUES IN ('DE', 'FR', 'GB', 'NL', 'SE');

CREATE TABLE orders_apac
    PARTITION OF orders
    FOR VALUES IN ('JP', 'SG', 'AU', 'KR');

CREATE TABLE orders_other
    PARTITION OF orders
    DEFAULT;

-- Insert and list routing:
INSERT INTO orders (region, amount) VALUES ('DE', 299.00);
-- Lands in orders_eu.

SELECT * FROM orders WHERE region = 'DE';
-- Planner prunes orders_us, orders_apac, orders_other.
```

---

### Hash Partitioning

Use when there is no natural range or list key but you still want to distribute rows evenly — e.g., sharding a users table.

```sql
-- MODULUS is the total number of partitions.
-- REMAINDER is which bucket this partition handles (0-indexed).
CREATE TABLE users (
    id         bigserial    PRIMARY KEY,  -- NOTE: see unique constraint caveats below
    email      text         NOT NULL,
    created_at timestamptz  NOT NULL DEFAULT now()
) PARTITION BY HASH (id);

-- Four hash partitions.
CREATE TABLE users_p0 PARTITION OF users FOR VALUES WITH (MODULUS 4, REMAINDER 0);
CREATE TABLE users_p1 PARTITION OF users FOR VALUES WITH (MODULUS 4, REMAINDER 1);
CREATE TABLE users_p2 PARTITION OF users FOR VALUES WITH (MODULUS 4, REMAINDER 2);
CREATE TABLE users_p3 PARTITION OF users FOR VALUES WITH (MODULUS 4, REMAINDER 3);

-- All inserts route automatically.
INSERT INTO users (email) VALUES ('alice@example.com'), ('bob@example.com');
```

Hash partitioning does NOT help partition pruning on range queries. It only helps for equality lookups on the partition key. Plan accordingly.

---

### Automatic Partition Creation with pg_partman

`pg_partman` is the standard extension for automating time-based partition creation and maintenance.

```sql
-- Install the extension.
CREATE EXTENSION pg_partman SCHEMA partman;

-- Register the partitioned table with pg_partman.
-- This creates the initial set of partitions and schedules future ones.
SELECT partman.create_parent(
    p_parent_table   => 'public.events',
    p_control        => 'created_at',         -- partition key column
    p_type           => 'range',
    p_interval       => 'monthly',            -- 'daily', 'weekly', 'monthly', 'yearly'
    p_premake        => 4,                    -- pre-create 4 future partitions
    p_start_partition => '2025-01-01'
);

-- pg_partman maintenance function: run via pg_cron or a scheduled job.
-- Creates future partitions, optionally drops/archives old ones.
SELECT partman.run_maintenance(p_analyze => false);

-- Configuration table for your partition set:
SELECT * FROM partman.part_config WHERE parent_table = 'public.events';
```

---

### Partition Pruning

GUC: `enable_partition_pruning` (default: `on`)

Partition pruning eliminates child partitions from the plan when the WHERE clause makes it provably unnecessary to scan them.

**Static pruning** happens at plan time when the WHERE value is a literal or a stable/immutable expression. **Dynamic pruning** (PG11+) happens at execution time when the value is a parameter (e.g., `$1` in a prepared statement or a function result known only at runtime).

```sql
-- Static pruning example — literal value, pruned at plan time.
EXPLAIN SELECT * FROM events WHERE created_at = '2025-01-20 00:00:00+00';
-- Output: Seq Scan on events_2025_01 — only one partition scanned.

-- Dynamic pruning — parameter from a function call.
-- enable_partition_pruning must be on; PostgreSQL defers to execution time.
EXPLAIN SELECT * FROM events WHERE created_at = now() - interval '10 days';
-- "Runtime Pruning" appears in EXPLAIN output.
```

For pruning to work, the WHERE clause must reference the partition key directly. An expression like `date_trunc('month', created_at) = '2025-01-01'` may NOT prune because the planner cannot invert the function unless it is immutable and the index is defined on the expression.

```sql
-- Pruning does NOT work on a non-immutable expression over the key.
-- This scans all partitions:
EXPLAIN SELECT * FROM events WHERE created_at::date = '2025-01-15';
-- Cast to date is stable, not immutable — planner cannot prune at plan time.
-- Dynamic pruning may still apply at execution time in some cases.
```

---

### Constraint Exclusion (Legacy Inheritance Partitioning)

For the older inheritance-based partitioning pattern, PostgreSQL uses `constraint_exclusion` to eliminate child tables.

GUC: `constraint_exclusion` (default: `partition`, meaning only for partitioned tables; `on` applies to all tables; `off` disables it entirely).

```sql
-- Legacy inheritance-based partitioning pattern (pre-PG10).
CREATE TABLE events_legacy (id bigserial, created_at timestamptz);

CREATE TABLE events_legacy_2024 () INHERITS (events_legacy);
ALTER TABLE events_legacy_2024
    ADD CONSTRAINT chk_year CHECK (created_at >= '2024-01-01' AND created_at < '2025-01-01');

-- The CHECK constraint enables constraint exclusion — the planner sees
-- "created_at < '2024-01-01' is impossible given the check constraint"
-- and skips the child.
SET constraint_exclusion = partition;  -- default, also works for this case
EXPLAIN SELECT * FROM events_legacy WHERE created_at >= '2025-01-01';
```

Prefer declarative partitioning (`PARTITION BY`) for all new work. Inheritance-based partitioning has many limitations: no row routing, manual trigger required for INSERTs, no native partition management.

---

### Indexes on Partitioned Tables

PostgreSQL does NOT have global indexes on partitioned tables (as of PG16). All indexes are **local** — created per partition.

When you create an index on the parent, PostgreSQL automatically creates matching indexes on all existing children and on future partitions created via `CREATE TABLE ... PARTITION OF`.

```sql
-- Create index on the parent — propagates to all children automatically.
CREATE INDEX ON events (created_at);

-- Create index on the parent with a specific name pattern.
CREATE INDEX events_user_id_idx ON events (user_id);
-- Creates: events_2025_01_user_id_idx, events_2025_02_user_id_idx, etc.

-- Verify: list all indexes across all partitions.
SELECT
    c.relname         AS partition_name,
    i.relname         AS index_name,
    ix.indisunique    AS is_unique
FROM   pg_class c
JOIN   pg_index ix       ON ix.indrelid = c.oid
JOIN   pg_class i        ON i.oid = ix.indexrelid
JOIN   pg_inherits inh   ON inh.inhrelid = c.oid
JOIN   pg_class p        ON p.oid = inh.inhparent
WHERE  p.relname = 'events'
ORDER BY c.relname, i.relname;
```

**Unique constraints** on partitioned tables must include the partition key. Otherwise PostgreSQL cannot enforce uniqueness globally (no global index exists).

```sql
-- This FAILS — uniqueness across partitions cannot be enforced without partition key.
ALTER TABLE events ADD CONSTRAINT events_id_unique UNIQUE (id);
-- ERROR: unique constraint on partitioned table must include all partitioning columns

-- This works: include created_at (the partition key) in the unique constraint.
ALTER TABLE events ADD CONSTRAINT events_id_created_unique UNIQUE (id, created_at);
-- Each child partition enforces uniqueness locally, covering the whole range.
```

---

### Foreign Keys TO Partitioned Tables

Since PG12, you can create foreign keys that reference a partitioned table, provided the referenced columns match a unique constraint that includes the partition key.

```sql
-- Referenced table: partitioned events (with unique constraint on id, created_at).
CREATE TABLE event_tags (
    id         bigserial PRIMARY KEY,
    event_id   bigint    NOT NULL,
    event_date timestamptz NOT NULL,
    tag        text      NOT NULL,
    FOREIGN KEY (event_id, event_date) REFERENCES events (id, created_at)
);
-- This FK works in PG12+.
```

---

### Partition-Wise Join and Aggregation

When both sides of a join are partitioned on the same key with matching bounds, PostgreSQL can join partition-by-partition instead of building a single large hash table.

GUC: `enable_partitionwise_join` (default: `off` — enable deliberately, it increases planning time)
GUC: `enable_partitionwise_aggregate` (default: `off`)

```sql
SET enable_partitionwise_join      = on;
SET enable_partitionwise_aggregate = on;

-- Example: join two partitioned tables on their partition key.
CREATE TABLE page_views (
    session_id  bigint,
    created_at  timestamptz NOT NULL,
    url         text
) PARTITION BY RANGE (created_at);

-- (Assume matching monthly partitions exist for both events and page_views.)

EXPLAIN (ANALYZE, BUFFERS)
SELECT e.user_id, count(pv.session_id)
FROM   events     e
JOIN   page_views pv ON pv.created_at = e.created_at
                     AND pv.created_at >= '2025-01-01'
                     AND pv.created_at <  '2025-02-01'
GROUP BY e.user_id;
-- With partition-wise join: planner joins events_2025_01 with page_views_2025_01 directly.
-- Without it: planner may build a full hash of one side first.
```

Partition-wise join increases planning time O(n) with the number of partitions. Disable for OLTP workloads. Enable only for known large analytical queries.

---

### ATTACH and DETACH PARTITION

The core of archival workflows: bring in pre-populated data or retire old partitions without downtime.

```sql
-- DETACH: logically remove a partition from the parent.
-- The child table still exists independently; no data is lost.
-- In PG14+, DETACH PARTITION ... CONCURRENTLY avoids an ACCESS EXCLUSIVE lock.
ALTER TABLE events DETACH PARTITION events_2024_01 CONCURRENTLY;

-- The detached table can now be archived, dumped, or dropped independently.
\COPY events_2024_01 TO '/archive/events_2024_01.csv' CSV HEADER;
DROP TABLE events_2024_01;

-- ATTACH: bring in an existing table as a partition.
-- PostgreSQL scans the table to validate all rows satisfy the partition bounds
-- UNLESS you add a matching CHECK constraint first (avoids the scan).
CREATE TABLE events_2025_04 (
    id          bigint,
    created_at  timestamptz NOT NULL,
    user_id     bigint,
    event_type  text,
    payload     jsonb,
    -- Matching constraint lets ATTACH skip full table scan.
    CONSTRAINT chk_april CHECK (
        created_at >= '2025-04-01' AND created_at < '2025-05-01'
    )
);

-- Load data into the standalone table before attaching (bulk load, COPY, etc.).
COPY events_2025_04 FROM '/staging/events_april.csv' CSV HEADER;

-- Attach acquires ShareUpdateExclusiveLock — non-blocking for reads/writes.
ALTER TABLE events ATTACH PARTITION events_2025_04
    FOR VALUES FROM ('2025-04-01') TO ('2025-05-01');
```

---

### UPDATE Crossing Partition Boundaries

When an UPDATE changes the partition key value and moves a row to a different partition, PostgreSQL performs a DELETE from the source partition and an INSERT into the destination partition. This is transparent but carries the cost of both operations plus any triggers on both.

```sql
-- Row in events_2025_01:
INSERT INTO events (created_at, user_id, event_type)
VALUES ('2025-01-31 23:59:00+00', 1, 'signup');

-- Update the partition key to February — row moves partitions.
UPDATE events
SET    created_at = '2025-02-01 00:01:00+00'
WHERE  id = 1;
-- Internally: DELETE from events_2025_01, INSERT into events_2025_02.
-- BEFORE/AFTER ROW triggers fire on both old and new partitions.
```

---

### Sub-partitioning

Partitions can themselves be partitioned — useful for very large datasets with two orthogonal access patterns (e.g., range by month, then list by region).

```sql
CREATE TABLE metrics (
    recorded_at timestamptz NOT NULL,
    region      text        NOT NULL,
    metric_name text        NOT NULL,
    value       numeric
) PARTITION BY RANGE (recorded_at);

-- Monthly partition that is itself partitioned by region.
CREATE TABLE metrics_2025_01
    PARTITION OF metrics
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01')
    PARTITION BY LIST (region);

CREATE TABLE metrics_2025_01_us
    PARTITION OF metrics_2025_01
    FOR VALUES IN ('US');

CREATE TABLE metrics_2025_01_eu
    PARTITION OF metrics_2025_01
    FOR VALUES IN ('EU');
```

Sub-partitioning multiplies the number of physical relations quickly. Keep it to 2 levels maximum in practice; planning overhead grows with every additional partition.

---

## 2. JSONB — Deep Dive

### JSON vs JSONB

| Feature                  | JSON                        | JSONB                                 |
|--------------------------|-----------------------------|---------------------------------------|
| Storage format           | Text (verbatim input)       | Binary decomposed                     |
| Write speed              | Faster (no parse overhead)  | Slower (parses and decomposes)        |
| Read speed               | Slower (re-parse each time) | Faster (already decomposed)           |
| Key ordering             | Preserved                   | Sorted (duplicates removed)           |
| Whitespace               | Preserved                   | Stripped                              |
| Indexing                 | No GIN support              | Full GIN, B-tree on expressions       |
| Operators (@>, <@, ?)    | Not supported               | Supported                             |
| jsonpath support (PG12+) | Limited                     | Full                                  |

**Always use JSONB** unless you specifically need to preserve exact input formatting or key order.

---

### JSONB Operators

```sql
-- Setup: a products table with JSONB attributes.
CREATE TABLE products (
    id         bigserial PRIMARY KEY,
    name       text NOT NULL,
    attributes jsonb NOT NULL DEFAULT '{}'
);

INSERT INTO products (name, attributes) VALUES
    ('Laptop Pro', '{"brand":"Dell","ram":32,"tags":["portable","workstation"],"specs":{"cpu":"i9","storage":1024}}'),
    ('Keyboard',   '{"brand":"Logitech","wireless":true,"tags":["peripheral"],"specs":{"layout":"TKL"}}'),
    ('Monitor 4K', '{"brand":"LG","size":27,"tags":["display","4k"],"specs":{"resolution":"3840x2160","refresh":144}}');

-- -> returns a JSONB value (preserves type for nested access).
SELECT attributes -> 'brand' FROM products;
-- Returns: "Dell", "Logitech", "LG"  (quoted, as JSONB text values)

-- ->> returns a TEXT value (unwraps the JSON string).
SELECT attributes ->> 'brand' FROM products WHERE id = 1;
-- Returns: Dell  (no quotes)

-- #> navigates a path using an array of keys.
SELECT attributes #> '{specs,cpu}' FROM products WHERE id = 1;
-- Returns: "i9"

-- #>> same but returns text.
SELECT attributes #>> '{specs,resolution}' FROM products WHERE id = 3;
-- Returns: 3840x2160

-- @> containment: does the left JSONB contain the right JSONB?
-- "Does this product have brand=Dell?"
SELECT name FROM products WHERE attributes @> '{"brand":"Dell"}';
-- Returns: Laptop Pro

-- <@ is contained by: is the left JSONB a subset of the right?
SELECT '{"brand":"LG"}'::jsonb <@ attributes FROM products WHERE id = 3;
-- Returns: true

-- ? key existence: does the top-level key exist?
SELECT name FROM products WHERE attributes ? 'wireless';
-- Returns: Keyboard

-- ?| any key exists:
SELECT name FROM products WHERE attributes ?| ARRAY['wireless', 'size'];
-- Returns: Keyboard, Monitor 4K

-- ?& all keys exist:
SELECT name FROM products WHERE attributes ?& ARRAY['brand', 'specs'];
-- Returns: all three products

-- || concatenate/merge two JSONB objects (right-side keys win on conflict).
SELECT '{"a":1,"b":2}'::jsonb || '{"b":99,"c":3}'::jsonb;
-- Returns: {"a": 1, "b": 99, "c": 3}

-- - delete a key.
SELECT attributes - 'wireless' FROM products WHERE id = 2;

-- #- delete a nested key by path.
SELECT attributes #- '{specs,cpu}' FROM products WHERE id = 1;
```

---

### jsonpath (PostgreSQL 12+)

jsonpath is a dedicated path language for JSONB, analogous to XPath for XML.

```sql
-- jsonb_path_query: returns all matching values as a set.
-- Find all tags across all products that start with 'd'.
SELECT id, jsonb_path_query(attributes, '$.tags[*] ? (@ starts with "d")')
FROM   products;

-- jsonb_path_exists: returns boolean, useful in WHERE clauses.
-- Products that have a tag matching 'port*'.
SELECT name
FROM   products
WHERE  jsonb_path_exists(attributes, '$.tags[*] ? (@ starts with "port")');
-- Returns: Laptop Pro

-- jsonb_path_match: evaluates a boolean jsonpath predicate.
SELECT name
FROM   products
WHERE  jsonb_path_match(attributes, '$.specs.refresh >= 120');
-- Returns: Monitor 4K

-- jsonpath with variables (safer than string interpolation).
SELECT name
FROM   products
WHERE  jsonb_path_match(attributes, '$.specs.refresh >= $min', '{"min": 100}');

-- Filter numeric values in an array:
SELECT jsonb_path_query('[1,5,10,15,20]'::jsonb, '$[*] ? (@ > 8)');
-- Returns: 10, 15, 20
```

---

### Indexing JSONB

```sql
-- GIN index on the entire JSONB column.
-- Supports: @>, <@, ?, ?|, ?& operators.
-- Cost: large index, all keys and values indexed.
CREATE INDEX products_attributes_gin ON products USING GIN (attributes);

-- GIN with jsonb_path_ops operator class.
-- Supports ONLY @> — but index is much smaller and faster for containment queries.
CREATE INDEX products_attributes_path_ops
    ON products USING GIN (attributes jsonb_path_ops);

-- B-tree index on an extracted scalar field.
-- Use when you frequently filter on one specific field.
CREATE INDEX products_brand_idx ON products ((attributes ->> 'brand'));

-- Usage: the B-tree index is used automatically for this query.
SELECT name FROM products WHERE attributes ->> 'brand' = 'LG';

-- Partial index on JSONB — index only rows matching a condition.
-- Useful when you have mixed document types in one table.
CREATE INDEX products_refresh_idx
    ON products ((attributes -> 'specs' ->> 'refresh'))
    WHERE attributes ? 'size';  -- only index products that have a 'size' key
```

**GIN vs B-tree on JSONB**: Use GIN when you query arbitrary keys (containment checks, key existence). Use a B-tree expression index when you consistently filter or sort on one specific extracted scalar field. A GIN index on the whole column enables the most flexible queries but is larger and slower to build.

---

### Modifying JSONB

```sql
-- jsonb_set(target, path, new_value, create_missing := true)
-- Update a nested field. Does not affect other keys.
UPDATE products
SET    attributes = jsonb_set(attributes, '{specs,cpu}', '"i9-13900K"', true)
WHERE  id = 1;

-- jsonb_insert: insert into an array at a position.
-- Append a new tag to the tags array.
UPDATE products
SET    attributes = jsonb_insert(
           attributes,
           '{tags,0}',       -- insert at index 0 (beginning of array)
           '"gaming"',
           true              -- insert_after = true means insert AFTER the path position
       )
WHERE  id = 1;

-- Remove a key using the - operator in an UPDATE.
UPDATE products
SET    attributes = attributes - 'wireless'
WHERE  id = 2;

-- Remove a nested key using #-.
UPDATE products
SET    attributes = attributes #- '{specs,layout}'
WHERE  id = 2;
```

---

### Aggregating JSONB

```sql
-- jsonb_agg: aggregate rows into a JSONB array.
SELECT jsonb_agg(
    jsonb_build_object('id', id, 'name', name, 'brand', attributes ->> 'brand')
)
FROM products;

-- jsonb_object_agg: build a JSONB object from key-value pairs.
SELECT jsonb_object_agg(name, attributes ->> 'brand')
FROM   products;
-- Returns: {"Laptop Pro": "Dell", "Keyboard": "Logitech", "Monitor 4K": "LG"}
```

---

### Unpacking JSONB

```sql
-- jsonb_each: expands the top-level keys of a JSONB object into rows.
SELECT p.name, kv.key, kv.value
FROM   products p, jsonb_each(p.attributes) AS kv(key, value)
WHERE  p.id = 1;

-- jsonb_object_keys: just the top-level keys.
SELECT jsonb_object_keys(attributes) FROM products WHERE id = 1;

-- jsonb_array_elements: expand a JSONB array into rows.
SELECT p.name, tag.value #>> '{}'
FROM   products p, jsonb_array_elements(p.attributes -> 'tags') AS tag(value);
```

---

### Anti-patterns and When to Use JSONB

**Anti-patterns**:

- Using JSONB for columns you filter or sort on frequently. A `WHERE attributes ->> 'user_id' = '42'` on a large table is slower than `WHERE user_id = 42` on a typed column — even with an expression index.
- Using JSONB to avoid schema design. If you know the fields up front, define typed columns.
- Deeply nested JSONB that requires multi-level path traversal in WHERE clauses — these are hard to index.
- Storing large JSONB blobs (>8KB) in hot OLTP tables — TOAST overhead on every read.

**When JSONB is right**:

- Semi-structured data where the schema varies per row (product catalog with heterogeneous attributes, event payloads, config blobs).
- EAV (Entity-Attribute-Value) replacement: instead of a separate `attributes` table with one row per attribute, store the whole attribute bag as JSONB. Vastly simpler queries.
- When you receive arbitrary JSON from an external API and need to store and query it without knowing all fields in advance.
- Document storage where you need containment queries (`@>`) — the GIN index makes these fast.

---

## 3. Full-Text Search

### Core Types

PostgreSQL's FTS operates on two dedicated types:

- `tsvector`: a sorted, deduplicated list of lexemes (normalized word stems) with optional position and weight information. This is what you index and match against.
- `tsquery`: a boolean query of lexemes combined with `&` (AND), `|` (OR), `!` (NOT), `<->` (phrase/followed-by).

```sql
-- tsvector: normalize and tokenize a string.
SELECT to_tsvector('english', 'The quick brown foxes jumped over the lazy dogs');
-- Returns: 'brown':3 'dog':9 'fox':4 'jump':5 'lazi':8 'quick':2
-- Articles and stop words are removed; words are stemmed.

-- tsquery: build a query.
SELECT to_tsquery('english', 'fox & jump');         -- AND
SELECT to_tsquery('english', 'fox | cat');          -- OR
SELECT to_tsquery('english', '!lazy & dog');        -- NOT lazy AND dog
SELECT to_tsquery('english', 'quick <-> fox');      -- "quick" followed immediately by "fox"
SELECT to_tsquery('english', 'quick <2> brown');    -- "quick" within 2 positions of "brown"

-- plainto_tsquery: parses free text into AND-connected terms (safest for user input).
SELECT plainto_tsquery('english', 'quick brown fox');
-- Returns: 'quick' & 'brown' & 'fox'

-- phraseto_tsquery: requires terms in exact order.
SELECT phraseto_tsquery('english', 'quick brown fox');
-- Returns: 'quick' <-> 'brown' <-> 'fox'

-- websearch_to_tsquery (PG11+): Google-like syntax — quoted phrases, - for NOT.
SELECT websearch_to_tsquery('english', '"quick brown" -lazy fox');
-- Returns: 'quick' <-> 'brown' & !'lazi' & 'fox'
```

---

### Matching and Ranking

```sql
CREATE TABLE articles (
    id      bigserial PRIMARY KEY,
    title   text NOT NULL,
    body    text NOT NULL
);

INSERT INTO articles (title, body) VALUES
    ('PostgreSQL Full-Text Search',
     'PostgreSQL provides powerful full-text search capabilities using tsvector and tsquery.'),
    ('Database Indexing Strategies',
     'Proper indexing is crucial for database performance. GIN and GiST indexes support FTS.'),
    ('Advanced Query Optimization',
     'The PostgreSQL query planner uses statistics to generate efficient execution plans.');

-- @@ operator: does the tsvector match the tsquery?
SELECT id, title
FROM   articles
WHERE  to_tsvector('english', title || ' ' || body)
       @@ plainto_tsquery('english', 'postgresql index');
-- Returns rows 1 and 2.

-- ts_rank: relevance score based on term frequency.
SELECT
    id,
    title,
    ts_rank(
        to_tsvector('english', title || ' ' || body),
        plainto_tsquery('english', 'postgresql index')
    ) AS rank
FROM   articles
WHERE  to_tsvector('english', title || ' ' || body)
       @@ plainto_tsquery('english', 'postgresql index')
ORDER BY rank DESC;

-- ts_rank_cd: cover density ranking — rewards matches that are closer together.
-- Better for phrase-like relevance.
SELECT
    id,
    ts_rank_cd(
        to_tsvector('english', body),
        phraseto_tsquery('english', 'full text search')
    ) AS rank_cd
FROM articles
ORDER BY rank_cd DESC;
```

---

### GIN Index and Generated Columns

The standard production pattern: store the tsvector in a generated column and index it.

```sql
-- Generated column (PG12+): PostgreSQL computes and stores the tsvector automatically.
ALTER TABLE articles
    ADD COLUMN search_vector tsvector
        GENERATED ALWAYS AS (
            to_tsvector('english', coalesce(title, '') || ' ' || coalesce(body, ''))
        ) STORED;

-- GIN index on the generated tsvector column.
CREATE INDEX articles_search_gin ON articles USING GIN (search_vector);

-- Query uses the index — no per-row tsvector recomputation.
SELECT id, title
FROM   articles
WHERE  search_vector @@ plainto_tsquery('english', 'postgresql planner');
```

Without the generated column, you could store the tsvector manually (maintain it via trigger) or compute it inline (no index benefit). The generated column pattern is cleanest for PG12+.

---

### Weighted Multi-Column Search

Assign weights A > B > C > D to boost matches in more important fields (e.g., title over body).

```sql
-- Concatenate weighted tsvectors with ||.
SELECT
    id,
    title,
    ts_rank_cd(
        setweight(to_tsvector('english', title), 'A') ||
        setweight(to_tsvector('english', body),  'B'),
        plainto_tsquery('english', 'full text search')
    ) AS weighted_rank
FROM   articles
ORDER BY weighted_rank DESC;

-- With a stored generated column for weighted multi-column search:
ALTER TABLE articles
    ADD COLUMN search_vector_weighted tsvector
        GENERATED ALWAYS AS (
            setweight(to_tsvector('english', coalesce(title, '')), 'A') ||
            setweight(to_tsvector('english', coalesce(body,  '')), 'B')
        ) STORED;

CREATE INDEX articles_weighted_gin ON articles USING GIN (search_vector_weighted);
```

---

### Search Result Highlighting

```sql
-- ts_headline: marks the matching terms in the original text.
SELECT
    id,
    title,
    ts_headline(
        'english',
        body,
        plainto_tsquery('english', 'postgresql index'),
        'StartSel=<b>, StopSel=</b>, MaxWords=30, MinWords=15, ShortWord=3'
    ) AS excerpt
FROM   articles
WHERE  search_vector @@ plainto_tsquery('english', 'postgresql index');
```

`ts_headline` is expensive — it operates on the original text, not the tsvector. Call it only on the final result set after filtering and pagination, never in a subquery over millions of rows.

---

### Custom Text Search Configurations

```sql
-- See available configurations:
SELECT cfgname FROM pg_ts_config;

-- Create a custom configuration based on English but with a synonym dictionary.
CREATE TEXT SEARCH CONFIGURATION myapp_english (COPY = english);

-- Create a synonym dictionary (file must exist in $SHAREDIR/tsearch_data/).
-- Example: nyc.syn containing "nyc new york city"
CREATE TEXT SEARCH DICTIONARY nyc_syn (
    TEMPLATE  = synonym,
    SYNONYMS  = nyc           -- references nyc.syn file
);

-- Map the 'asciiword' token type to use our synonym dict first, then English stem.
ALTER TEXT SEARCH CONFIGURATION myapp_english
    ALTER MAPPING FOR asciiword
    WITH nyc_syn, english_stem;

-- Now searching for "nyc" also matches "new york city" and vice versa.
SELECT to_tsvector('myapp_english', 'Visit NYC for the best pizza');
```

---

### Unaccent Extension

```sql
-- Enables accent-insensitive search: "café" matches "cafe".
CREATE EXTENSION unaccent;

-- Use in a text search configuration.
CREATE TEXT SEARCH CONFIGURATION unaccent_english (COPY = english);
ALTER TEXT SEARCH CONFIGURATION unaccent_english
    ALTER MAPPING FOR hword, hword_part, word
    WITH unaccent, english_stem;

SELECT to_tsvector('unaccent_english', 'Ångström resumé naïve');
-- Tokens are accent-stripped before stemming.
```

---

### pg_trgm — Trigram Similarity and LIKE Acceleration

`pg_trgm` breaks strings into 3-character overlapping substrings (trigrams) and uses them for similarity scoring and indexed LIKE/ILIKE.

```sql
CREATE EXTENSION pg_trgm;

-- similarity(): returns 0.0–1.0 overlap between two strings.
SELECT similarity('postgresql', 'postgresq');     -- ~0.88
SELECT similarity('cat', 'dog');                  -- ~0.0

-- word_similarity(): checks if one string is similar to any word in the other.
SELECT word_similarity('quick', 'the quick brown fox');  -- ~1.0

-- GIN trigram index for fast similarity queries and LIKE/ILIKE.
CREATE INDEX articles_title_trgm ON articles USING GIN (title gin_trgm_ops);

-- Now LIKE is index-supported:
SELECT title FROM articles WHERE title ILIKE '%postgres%';

-- % operator: returns rows above similarity threshold (default 0.3, set via GUC).
-- GUC: pg_trgm.similarity_threshold (default 0.3)
SET pg_trgm.similarity_threshold = 0.4;
SELECT title FROM articles WHERE title % 'Postgress';  -- typo-tolerant search

-- GiST index for k-nearest neighbor similarity ordering.
CREATE INDEX articles_title_gist ON articles USING GIST (title gist_trgm_ops);

SELECT title, similarity(title, 'postgresql search') AS sim
FROM   articles
ORDER BY title <-> 'postgresql search'   -- <-> is trigram distance operator with GiST
LIMIT 5;
```

GIN trigram indexes are larger but faster for equality-style lookups. GiST trigram indexes are smaller and support KNN ordering with `<->`. Use GIN for LIKE acceleration; GiST for "find most similar" queries.

---

## 4. Window Functions — Advanced Patterns

### Anatomy of a Window Function

```
function_name(args) OVER (
    [PARTITION BY partition_expression, ...]
    [ORDER BY sort_expression [ASC|DESC] ...]
    [frame_clause]
)
```

The `PARTITION BY` splits rows into independent groups. The `ORDER BY` defines the logical ordering within each partition. The `frame_clause` defines the sliding window of rows considered for each output row.

---

### Frame Clauses

Three frame modes:

- `ROWS BETWEEN`: frame defined by physical row offsets.
- `RANGE BETWEEN`: frame defined by logical value range relative to current row's value.
- `GROUPS BETWEEN` (PG11+): frame defined by peer groups (rows with the same ORDER BY value).

```sql
CREATE TABLE daily_sales (
    sale_date date   NOT NULL,
    region    text   NOT NULL,
    amount    numeric NOT NULL
);

INSERT INTO daily_sales VALUES
    ('2025-01-01','US',100), ('2025-01-02','US',150), ('2025-01-03','US',200),
    ('2025-01-04','US',120), ('2025-01-05','US',180), ('2025-01-06','US',250),
    ('2025-01-07','US',300),
    ('2025-01-01','EU', 80), ('2025-01-02','EU',120), ('2025-01-03','EU',160);

-- Running total (cumulative sum) — default frame is RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW.
SELECT
    sale_date,
    region,
    amount,
    SUM(amount) OVER (
        PARTITION BY region
        ORDER BY sale_date
        -- Default frame: RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM daily_sales
ORDER BY region, sale_date;

-- 3-day moving average using ROWS frame.
SELECT
    sale_date,
    region,
    amount,
    AVG(amount) OVER (
        PARTITION BY region
        ORDER BY sale_date
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW  -- current row + 2 before it
    ) AS moving_avg_3d
FROM daily_sales
ORDER BY region, sale_date;

-- Centered 3-day moving average (one before, current, one after).
SELECT
    sale_date,
    amount,
    AVG(amount) OVER (
        ORDER BY sale_date
        ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING
    ) AS centered_avg
FROM daily_sales
WHERE region = 'US'
ORDER BY sale_date;

-- RANGE BETWEEN with a time-based interval (PG11+).
-- Sum of sales within 3 days before and including current date.
SELECT
    sale_date,
    amount,
    SUM(amount) OVER (
        ORDER BY sale_date
        RANGE BETWEEN interval '3 days' PRECEDING AND CURRENT ROW
    ) AS rolling_3day_sum
FROM daily_sales
WHERE region = 'US'
ORDER BY sale_date;

-- GROUPS BETWEEN (PG11+): frame by peer groups, not row positions.
SELECT
    sale_date,
    amount,
    SUM(amount) OVER (
        ORDER BY sale_date
        GROUPS BETWEEN 1 PRECEDING AND 1 FOLLOWING
    ) AS group_sum
FROM daily_sales
WHERE region = 'US'
ORDER BY sale_date;
```

---

### Ranking Functions

```sql
-- Setup: product sales rankings.
CREATE TABLE product_sales (
    product_id   int,
    category     text,
    total_revenue numeric
);

INSERT INTO product_sales VALUES
    (1,'Electronics',50000), (2,'Electronics',50000), (3,'Electronics',30000),
    (4,'Clothing',20000),    (5,'Clothing',15000),    (6,'Clothing',15000),
    (7,'Books',8000),        (8,'Books',6000);

SELECT
    product_id,
    category,
    total_revenue,
    -- ROW_NUMBER: unique rank, no ties, arbitrary tiebreaking.
    ROW_NUMBER() OVER (PARTITION BY category ORDER BY total_revenue DESC) AS row_num,
    -- RANK: tied rows get same rank; next rank skips (1,1,3).
    RANK()       OVER (PARTITION BY category ORDER BY total_revenue DESC) AS rnk,
    -- DENSE_RANK: tied rows get same rank; next rank does NOT skip (1,1,2).
    DENSE_RANK() OVER (PARTITION BY category ORDER BY total_revenue DESC) AS dense_rnk,
    -- NTILE(n): divides rows into n buckets as evenly as possible.
    NTILE(3)     OVER (PARTITION BY category ORDER BY total_revenue DESC) AS tertile
FROM product_sales
ORDER BY category, total_revenue DESC;
```

---

### Offset Functions

```sql
SELECT
    sale_date,
    region,
    amount,
    -- LAG: value from N rows before current row.
    LAG(amount, 1, 0) OVER (PARTITION BY region ORDER BY sale_date) AS prev_day,
    -- LEAD: value from N rows after current row.
    LEAD(amount, 1)   OVER (PARTITION BY region ORDER BY sale_date) AS next_day,
    -- Day-over-day change.
    amount - LAG(amount, 1, amount) OVER (PARTITION BY region ORDER BY sale_date) AS daily_delta,
    -- FIRST_VALUE: first value in the partition window.
    FIRST_VALUE(amount) OVER (PARTITION BY region ORDER BY sale_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS first_day_amount,
    -- LAST_VALUE: requires explicit frame to reach the last row.
    LAST_VALUE(amount) OVER (PARTITION BY region ORDER BY sale_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_day_amount,
    -- NTH_VALUE: value at a specific position in the window.
    NTH_VALUE(amount, 3) OVER (PARTITION BY region ORDER BY sale_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS third_day_amount
FROM daily_sales
ORDER BY region, sale_date;
```

**Critical `LAST_VALUE` gotcha**: The default frame is `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`. `LAST_VALUE` with the default frame returns the current row's value, not the actual last row in the partition. You must explicitly set `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING` to get the true last value.

---

### FILTER Clause with Window Aggregates

```sql
-- Count only days where sales exceeded 150, but still in a window context.
SELECT
    sale_date,
    region,
    amount,
    COUNT(*) FILTER (WHERE amount > 150) OVER (
        PARTITION BY region
        ORDER BY sale_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS high_sales_days_so_far
FROM daily_sales
ORDER BY region, sale_date;
```

---

### Practical Patterns

```sql
-- TOP-N PER GROUP (top 2 products per category by revenue).
SELECT product_id, category, total_revenue
FROM (
    SELECT
        product_id, category, total_revenue,
        ROW_NUMBER() OVER (PARTITION BY category ORDER BY total_revenue DESC) AS rn
    FROM product_sales
) ranked
WHERE rn <= 2;

-- GAPS AND ISLANDS: find contiguous runs of consecutive dates with data.
-- (e.g., consecutive login days).
WITH dated AS (
    SELECT DISTINCT sale_date FROM daily_sales WHERE region = 'US'
),
numbered AS (
    SELECT
        sale_date,
        ROW_NUMBER() OVER (ORDER BY sale_date) AS rn
    FROM dated
),
grouped AS (
    SELECT
        sale_date,
        -- If dates are consecutive, (date - rn) is constant within an island.
        sale_date - (rn * INTERVAL '1 day') AS island_key
    FROM numbered
)
SELECT
    MIN(sale_date) AS island_start,
    MAX(sale_date) AS island_end,
    COUNT(*)       AS days_in_island
FROM   grouped
GROUP BY island_key
ORDER BY island_start;

-- PERCENTILE CALCULATIONS.
SELECT
    region,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY amount) AS median_amount,
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY amount) AS p95_amount
FROM daily_sales
GROUP BY region;
-- Note: PERCENTILE_CONT and PERCENTILE_DISC are ordered-set aggregates, not window functions.
-- For a windowed percentile, use CUME_DIST() or PERCENT_RANK() OVER (...).
```

---

### Performance Considerations

Window functions are evaluated after the WHERE clause filters rows but before ORDER BY and LIMIT in the outer query. The planner must process all rows in the partition before returning any results for that partition — this means window functions can be expensive on large result sets.

For performance, always:
1. Filter as early as possible with WHERE to reduce the rows entering the window.
2. Partition on indexed columns when possible — PostgreSQL can process each partition incrementally using index scans.
3. Prefer window functions over self-joins for running calculations: `SUM(amount) OVER (ORDER BY date)` is dramatically faster than a correlated subquery summing all previous rows.

---

## 5. CTEs — Materialization and Optimization

### Pre-PG12 Behavior: CTEs as Optimization Fences

Before PostgreSQL 12, every CTE was **always materialized**: the CTE query was executed exactly once, results were stored in memory (or on disk for large results), and the outer query read from that in-memory table. Critically, this made CTEs an **optimization fence** — the planner could not push predicates from the outer query into the CTE.

```sql
-- Pre-PG12: the inner query runs fully, materializing all users,
-- even though the outer query only wants user_id = 42.
WITH all_users AS (
    SELECT id, email, status FROM users
)
SELECT * FROM all_users WHERE id = 42;
-- Pre-PG12: full table scan of users, then filter.
-- PG12+: planner inlines the CTE and pushes the filter into the scan.
```

### PG12+: Controlled Materialization

GUC: No single GUC controls this; it is per-CTE with hints.

By default in PG12+, the planner decides whether to inline or materialize based on cost estimates. You can override:

```sql
-- Force materialization (useful if the CTE has side effects or you want to
-- guarantee it runs only once for correctness).
WITH expensive_calc AS MATERIALIZED (
    SELECT user_id, SUM(amount) AS total
    FROM   orders
    GROUP BY user_id
)
SELECT u.name, ec.total
FROM   users u
JOIN   expensive_calc ec ON ec.user_id = u.id;

-- Force inlining (useful to let the planner push predicates into the CTE).
WITH recent_orders AS NOT MATERIALIZED (
    SELECT * FROM orders WHERE created_at > now() - interval '30 days'
)
SELECT * FROM recent_orders WHERE user_id = 42;
-- With NOT MATERIALIZED, the planner may rewrite this as:
-- SELECT * FROM orders WHERE created_at > now() - interval '30 days' AND user_id = 42
-- and use a composite index.
```

**When to force MATERIALIZED**:
- The CTE contains volatile functions (`random()`, `now()` in a specific context, sequences).
- The CTE is referenced multiple times and you want to guarantee consistent results across all references.
- The CTE modifies data (see data-modifying CTEs below) — those are always materialized regardless.

---

### Recursive CTEs

```sql
-- Syntax: anchor UNION ALL recursive member.
-- The recursive member can reference the CTE name itself.

-- Example 1: Generate a sequence of numbers.
WITH RECURSIVE counter(n) AS (
    SELECT 1                -- anchor: starting value
    UNION ALL
    SELECT n + 1            -- recursive member: increment
    FROM   counter
    WHERE  n < 10           -- termination condition (MUST have one)
)
SELECT n FROM counter;

-- Example 2: Tree traversal — organizational hierarchy.
CREATE TABLE employees (
    id         int PRIMARY KEY,
    name       text,
    manager_id int REFERENCES employees(id)
);

INSERT INTO employees VALUES
    (1, 'CEO',    NULL),
    (2, 'CTO',    1),
    (3, 'CFO',    1),
    (4, 'Dev Lead',2),
    (5, 'Engineer',4),
    (6, 'Engineer',4),
    (7, 'Accountant',3);

-- Find all reports under the CTO (id=2), including indirect reports.
WITH RECURSIVE reports(id, name, manager_id, depth, path) AS (
    -- Anchor: start at the CTO.
    SELECT id, name, manager_id, 0, ARRAY[id]
    FROM   employees
    WHERE  id = 2
    UNION ALL
    -- Recursive: find direct reports of each person in the current set.
    SELECT e.id, e.name, e.manager_id, r.depth + 1, r.path || e.id
    FROM   employees e
    JOIN   reports   r ON r.id = e.manager_id
    WHERE  NOT e.id = ANY(r.path)  -- cycle guard: don't revisit visited nodes
)
SELECT id, name, depth, path FROM reports ORDER BY path;
```

---

### PG14 CYCLE and SEARCH Clauses

```sql
-- CYCLE clause (PG14+): PostgreSQL handles cycle detection automatically.
WITH RECURSIVE reports(id, name, manager_id) AS (
    SELECT id, name, manager_id FROM employees WHERE id = 2
    UNION ALL
    SELECT e.id, e.name, e.manager_id
    FROM   employees e
    JOIN   reports   r ON r.id = e.manager_id
)
CYCLE id SET is_cycle USING cycle_path  -- adds is_cycle boolean and cycle_path array
SELECT id, name, is_cycle FROM reports WHERE NOT is_cycle;

-- SEARCH clause (PG14+): controls depth-first vs breadth-first traversal.
WITH RECURSIVE reports(id, name, manager_id) AS (
    SELECT id, name, manager_id FROM employees WHERE id = 1
    UNION ALL
    SELECT e.id, e.name, e.manager_id
    FROM   employees e
    JOIN   reports   r ON r.id = e.manager_id
)
SEARCH DEPTH FIRST BY id SET traversal_order  -- adds ordering column
SELECT id, name FROM reports ORDER BY traversal_order;

-- Breadth-first variant:
-- SEARCH BREADTH FIRST BY id SET traversal_order
```

---

### Data-Modifying CTEs

CTEs can contain INSERT, UPDATE, and DELETE statements. They always run exactly once and always see the same snapshot of data (the snapshot at the start of the outer query). This is useful for processing pipelines.

```sql
-- Move rows from a staging table to a main table atomically.
WITH moved AS (
    DELETE FROM orders_staging
    WHERE  processed_at IS NULL
    RETURNING *
)
INSERT INTO orders (id, user_id, amount, created_at)
SELECT id, user_id, amount, created_at FROM moved;

-- Example: Update and capture the old values for audit logging.
WITH updated AS (
    UPDATE products
    SET    price = price * 1.10
    WHERE  category = 'Electronics'
    RETURNING id, name, price / 1.10 AS old_price, price AS new_price
)
INSERT INTO price_audit_log (product_id, product_name, old_price, new_price, changed_at)
SELECT id, name, old_price, new_price, now()
FROM   updated;
```

Data-modifying CTEs are always materialized — the planner executes them fully before the outer query runs. The changes are not visible to other statements in the same query (they see the pre-modification snapshot), but they are visible to subsequent queries in the same transaction.

---

## 6. Lateral Joins

### What LATERAL Means

In a normal join, each side is evaluated independently. With `LATERAL`, the right-hand side can reference columns from tables to the left of it — making it behave like a correlated subquery but with the full power of a table expression (can return multiple rows and columns).

```sql
-- LATERAL with a subquery: the inner query references c.id from the outer table.
CREATE TABLE customers (id bigserial PRIMARY KEY, name text, region text);
CREATE TABLE orders (id bigserial PRIMARY KEY, customer_id bigint, amount numeric, created_at timestamptz DEFAULT now());

INSERT INTO customers VALUES (1,'Alice','US'), (2,'Bob','EU'), (3,'Carol','US');
INSERT INTO orders (customer_id, amount, created_at) VALUES
    (1, 100, '2025-01-01'), (1, 200, '2025-02-01'), (1, 150, '2025-03-01'),
    (2,  50, '2025-01-15'), (2,  75, '2025-02-20'),
    (3, 300, '2025-01-10');
```

---

### Top-N Per Group with LATERAL

```sql
-- Fetch the 3 most recent orders for each customer.
-- LATERAL makes the inner query reference c.id — it runs once per customer row.
SELECT c.name, recent.amount, recent.created_at
FROM   customers c
CROSS JOIN LATERAL (
    SELECT amount, created_at
    FROM   orders o
    WHERE  o.customer_id = c.id
    ORDER BY created_at DESC
    LIMIT 3
) AS recent;
-- "CROSS JOIN LATERAL" means: for every customer, lateral must produce at least 0 rows.
-- If no orders exist for a customer, that customer is excluded (like an INNER JOIN).

-- Use LEFT JOIN LATERAL for optional results — customers with no orders appear with NULLs.
SELECT c.name, recent.amount, recent.created_at
FROM   customers c
LEFT JOIN LATERAL (
    SELECT amount, created_at
    FROM   orders o
    WHERE  o.customer_id = c.id
    ORDER BY created_at DESC
    LIMIT 3
) AS recent ON TRUE;
-- ON TRUE is required syntax for LEFT JOIN LATERAL.
```

---

### LATERAL with Set-Returning Functions

```sql
-- unnest() with LATERAL (most common idiom).
SELECT c.id, c.name, tag
FROM   customers c
CROSS JOIN LATERAL unnest(string_to_array(c.region, ',')) AS tag;
-- Equivalent to: SELECT c.id, c.name, unnest(string_to_array(c.region, ',')) FROM customers c;
-- LATERAL makes the relationship explicit and composable.

-- LATERAL with jsonb_each to expand JSONB attributes.
SELECT p.id, p.name, kv.key, kv.value
FROM   products p
CROSS JOIN LATERAL jsonb_each(p.attributes) AS kv(key, value);

-- LATERAL with generate_series to create time-series scaffolding.
SELECT
    day::date,
    COALESCE(SUM(amount), 0) AS daily_total
FROM   generate_series('2025-01-01'::date, '2025-01-07'::date, '1 day') AS gs(day)
LEFT JOIN LATERAL (
    SELECT amount FROM orders
    WHERE  created_at::date = gs.day
) AS o ON TRUE
GROUP BY day
ORDER BY day;
```

---

### LATERAL vs Correlated Subquery

A correlated subquery can return only a single value (scalar subquery) or a single column (subquery in `IN`/`EXISTS`). `LATERAL` returns a full relation (multiple rows and columns) and can use `LIMIT` — which is what makes it uniquely suited for top-N-per-group patterns.

For cases where you only need a single value per row (e.g., latest order date per customer), a correlated subquery and a lateral are equivalent in expressiveness and the planner often produces identical plans. When you need multiple columns or multiple rows from the correlated relation, LATERAL is the right tool.

---

## 7. Materialized Views

### Creating and Refreshing

```sql
-- Materialized view: stores the result of a query on disk.
-- Reads are instant (no recomputation); writes require explicit REFRESH.
CREATE MATERIALIZED VIEW monthly_revenue AS
    SELECT
        date_trunc('month', created_at)::date AS month,
        region,
        SUM(amount)                           AS total_revenue,
        COUNT(*)                              AS order_count
    FROM   orders
    GROUP BY 1, 2
WITH DATA;  -- WITH DATA executes the query immediately; WITH NO DATA defers it.

-- Query the materialized view like a regular table.
SELECT * FROM monthly_revenue WHERE month = '2025-01-01' ORDER BY region;

-- REFRESH: recomputes the entire query and replaces the stored data.
-- Takes an ACCESS EXCLUSIVE lock — all reads are blocked during refresh.
REFRESH MATERIALIZED VIEW monthly_revenue;

-- REFRESH CONCURRENTLY: uses a diff algorithm to update only changed rows.
-- Requires a UNIQUE index; does NOT block reads.
-- Slower than regular refresh because it computes the diff.
CREATE UNIQUE INDEX monthly_revenue_uk ON monthly_revenue (month, region);
REFRESH MATERIALIZED VIEW CONCURRENTLY monthly_revenue;
```

---

### Indexes on Materialized Views

```sql
-- Materialized views support all standard index types.
CREATE INDEX monthly_revenue_month_idx ON monthly_revenue (month);
CREATE INDEX monthly_revenue_region_idx ON monthly_revenue (region);
-- Indexes are NOT automatically refreshed; they update as part of REFRESH.
```

---

### When to Use Materialized Views

**Use when**:
- A query is expensive and results are needed repeatedly but staleness is acceptable.
- Complex aggregations over millions of rows needed for a dashboard endpoint.
- Denormalization for reporting without modifying the normalized base tables.
- You need an index on a derived value that cannot be a simple expression index.

**Do not use when**:
- Data must be real-time. Materialized views are always stale relative to the base tables.
- The underlying data changes faster than you can refresh. You will spend more time refreshing than querying.
- The base query runs fast enough (under ~100ms). A regular view or CTEs may be clearer.

---

### Refresh Strategies

```sql
-- 1. Cron-based refresh (via pg_cron extension or external scheduler).
-- Schedule a refresh every 15 minutes:
CREATE EXTENSION pg_cron;
SELECT cron.schedule('refresh-monthly-revenue', '*/15 * * * *',
    $$REFRESH MATERIALIZED VIEW CONCURRENTLY monthly_revenue$$);

-- 2. Trigger-based refresh: refresh when the base table changes.
-- WARNING: triggers fire on every INSERT/UPDATE/DELETE — can cause a refresh storm.
-- Use carefully; typically batched with a condition.
CREATE OR REPLACE FUNCTION refresh_monthly_revenue()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY monthly_revenue;
    RETURN NULL;
END;
$$;

CREATE TRIGGER refresh_after_order
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH STATEMENT EXECUTE FUNCTION refresh_monthly_revenue();
-- This is aggressive — consider a debounce via NOTIFY/LISTEN or a pg_cron job instead.

-- Inspect all materialized views:
SELECT schemaname, matviewname, hasindexes, ispopulated, definition
FROM   pg_matviews;
```

PostgreSQL has no native incremental refresh (as of PG16). Every `REFRESH` recomputes the full query. For true incremental refresh, look at TimescaleDB continuous aggregates or application-managed summary tables updated via triggers with proper delta logic.

---

## 8. Generated Columns

### Definition and Syntax

Generated columns are virtual columns whose values are computed from other columns in the same row. PostgreSQL only supports **STORED** generated columns (computed and physically stored, not computed on read).

```sql
CREATE TABLE contacts (
    id          bigserial    PRIMARY KEY,
    first_name  text         NOT NULL,
    last_name   text         NOT NULL,
    -- Computed and stored automatically; cannot be written to directly.
    full_name   text         GENERATED ALWAYS AS (first_name || ' ' || last_name) STORED,
    birth_date  date,
    -- Computed age in years (caution: becomes stale if not recomputed — see note below).
    age_years   int          GENERATED ALWAYS AS (
                                 date_part('year', age(birth_date))::int
                             ) STORED,
    weight_kg   numeric,
    -- Unit conversion.
    weight_lbs  numeric      GENERATED ALWAYS AS (weight_kg * 2.20462) STORED
);

INSERT INTO contacts (first_name, last_name, birth_date, weight_kg)
VALUES ('Alice', 'Smith', '1990-06-15', 68.0);

-- full_name, weight_lbs are stored and returned automatically.
SELECT id, full_name, weight_lbs FROM contacts;
```

**Important caveat on `age_years`**: The expression `age(birth_date)` uses `current_date` internally. However, generated columns are only recomputed when the row is written (INSERT or UPDATE). If you do not UPDATE the row, `age_years` will become stale over time. For truly dynamic values like age, use a view or functional index instead.

---

### Constraints

- The expression must be **immutable** — it cannot call functions that depend on current time, session state, random values, or other rows.
- Cannot reference other generated columns.
- Cannot be updated manually — any attempt raises an error.
- Can be indexed like any regular column.

```sql
-- Index a generated column directly.
CREATE INDEX contacts_full_name_idx ON contacts (full_name);

-- Query uses the index transparently:
SELECT * FROM contacts WHERE full_name = 'Alice Smith';
-- Planner uses contacts_full_name_idx automatically.
```

---

### Generated Columns vs Functional Indexes

| Aspect                        | Generated Column                        | Functional Index                              |
|-------------------------------|-----------------------------------------|-----------------------------------------------|
| Storage                       | Physically stored per row               | Index entries only                            |
| Visible in SELECT *           | Yes                                     | No (must SELECT the expression explicitly)    |
| Queryable as a column name    | Yes (`WHERE full_name = ...`)           | No (must use the exact expression)            |
| Space cost                    | Row storage + index                     | Index storage only                            |
| Update cost                   | Computed on every INSERT/UPDATE         | Updated on every INSERT/UPDATE                |
| Usable in CHECK constraints   | Yes (on other constraints)              | No                                            |

Use a generated column when the computed value needs to be **selected by name**, referenced in constraints, or returned in API responses. Use a functional index when you only need fast lookups and don't want to store the extra column.

---

## 9. Foreign Data Wrappers

### What FDW Is

FDWs (Foreign Data Wrappers) implement the SQL/MED standard: query external data sources using standard SQL as if the data were in local tables. The remote system does the data retrieval; PostgreSQL provides the query interface.

```sql
-- Available FDW extensions in a default PostgreSQL installation:
-- postgres_fdw: remote PostgreSQL server
-- file_fdw:     CSV/text files on the local filesystem
-- Others (need installation): mysql_fdw, oracle_fdw, redis_fdw, etc.
```

---

### postgres_fdw

```sql
-- On the local server:
CREATE EXTENSION postgres_fdw;

-- Define the remote server.
CREATE SERVER remote_analytics
    FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (
        host      'analytics-db.internal',
        port      '5432',
        dbname    'analytics'
    );

-- Map a local user to a remote user.
CREATE USER MAPPING FOR current_user
    SERVER remote_analytics
    OPTIONS (
        user     'analytics_reader',
        password 'secret'
    );

-- Import the remote schema (create foreign table definitions automatically).
IMPORT FOREIGN SCHEMA public
    LIMIT TO (events, page_views)           -- import only these tables
    FROM SERVER remote_analytics
    INTO analytics_schema;                  -- local schema to place foreign tables in

-- Or define a foreign table manually.
CREATE FOREIGN TABLE remote_events (
    id          bigint,
    created_at  timestamptz,
    user_id     bigint,
    event_type  text
)
SERVER remote_analytics
OPTIONS (schema_name 'public', table_name 'events');

-- Query as if local.
SELECT event_type, count(*) FROM remote_events GROUP BY event_type;
-- PostgreSQL sends the query to the remote server (with pushdown).
```

---

### FDW Pushdown

`postgres_fdw` pushes down WHERE clauses, JOIN conditions, and aggregates to the remote server when possible. This minimizes data transfer.

```sql
-- This WHERE clause gets pushed to the remote server:
SELECT * FROM remote_events WHERE created_at > '2025-01-01' AND user_id = 42;
-- Remote server executes: SELECT * FROM events WHERE created_at > '2025-01-01' AND user_id = 42

-- Verify pushdown with EXPLAIN VERBOSE:
EXPLAIN VERBOSE
SELECT * FROM remote_events WHERE created_at > '2025-01-01';
-- Look for "Remote SQL: SELECT ... FROM public.events WHERE ..."
```

Aggregate pushdown (enabled by default in postgres_fdw) sends `GROUP BY` and aggregate functions to the remote server:

```sql
-- Remote server executes the full aggregation; only group results are returned.
EXPLAIN VERBOSE
SELECT user_id, count(*), sum(amount)
FROM   remote_events
GROUP BY user_id;
```

**Performance considerations**: FDW queries incur network round-trip latency. Local indexes do not exist for foreign tables. Joins between local and foreign tables may require full table transfers from the remote. Always `EXPLAIN VERBOSE` to confirm pushdown is happening. For high-frequency queries, cache frequently accessed remote data in local materialized views.

---

### file_fdw

```sql
-- Query CSV files as tables — useful for bulk data ingestion workflows.
CREATE EXTENSION file_fdw;

CREATE SERVER local_files
    FOREIGN DATA WRAPPER file_fdw;

CREATE FOREIGN TABLE imported_orders (
    id          int,
    customer_id int,
    amount      numeric,
    created_at  text
)
SERVER local_files
OPTIONS (filename '/data/orders_export.csv', format 'csv', header 'true');

SELECT * FROM imported_orders LIMIT 10;
```

file_fdw is read-only, has no pushdown, and reads the entire file on every query. Use it for one-off data exploration, not production query patterns.

---

## 10. Array Types and Operations

### Declaration and Literals

```sql
CREATE TABLE user_profiles (
    id       bigserial PRIMARY KEY,
    username text      NOT NULL,
    tags     text[]    NOT NULL DEFAULT '{}',
    scores   integer[] NOT NULL DEFAULT '{}',
    roles    text[]    NOT NULL DEFAULT '{}'
);

-- ARRAY[] constructor syntax.
INSERT INTO user_profiles (username, tags, scores, roles) VALUES
    ('alice', ARRAY['admin','power-user'], ARRAY[95, 87, 91], ARRAY['read','write','admin']),
    ('bob',   ARRAY['user'],              ARRAY[72, 68],      ARRAY['read']),
    ('carol', ARRAY['user','beta'],        ARRAY[88, 92, 85],  ARRAY['read','write']);

-- Literal syntax with curly braces.
INSERT INTO user_profiles (username, tags) VALUES ('dave', '{"user","new-user"}'::text[]);
```

---

### Array Operators

```sql
-- @> contains: does the left array contain all elements of the right?
SELECT username FROM user_profiles WHERE tags @> ARRAY['admin'];
-- Returns: alice

-- <@ is contained by:
SELECT username FROM user_profiles WHERE ARRAY['read'] <@ roles;
-- Returns: alice, bob, carol (all have 'read')

-- && overlap: do the arrays share any element?
SELECT username FROM user_profiles WHERE tags && ARRAY['admin','beta'];
-- Returns: alice, carol

-- || concatenate arrays.
SELECT username, tags || ARRAY['verified'] AS new_tags FROM user_profiles WHERE id = 2;

-- Element access with subscript (1-indexed).
SELECT username, scores[1] AS first_score FROM user_profiles;

-- Slice: scores[1:2] returns the first two elements.
SELECT username, scores[1:2] AS top_scores FROM user_profiles;
```

---

### Array Functions

```sql
-- unnest: expand array to rows (set-returning function).
SELECT username, unnest(tags) AS tag FROM user_profiles;

-- array_agg: aggregate rows into an array.
SELECT array_agg(username ORDER BY username) AS all_users FROM user_profiles;

-- array_length(array, dimension): length along a given dimension.
SELECT username, array_length(scores, 1) AS score_count FROM user_profiles;

-- array_dims: returns text representation of dimensions.
SELECT array_dims(ARRAY[[1,2],[3,4]]);  -- Returns: [1:2][1:2]

-- ANY / ALL: compare a scalar to any/all elements of an array.
SELECT username FROM user_profiles WHERE 'admin' = ANY(roles);
SELECT username FROM user_profiles WHERE 90 < ALL(scores);  -- all scores above 90

-- array_position: find the position of an element (1-indexed, NULL if not found).
SELECT array_position(ARRAY['a','b','c','b'], 'b');  -- Returns: 2

-- array_remove: remove all occurrences of a value.
SELECT array_remove(ARRAY['a','b','a','c'], 'a');  -- Returns: {b,c}
```

---

### Indexing Arrays

```sql
-- GIN index enables @>, <@, && operators efficiently.
CREATE INDEX user_profiles_tags_gin ON user_profiles USING GIN (tags);
CREATE INDEX user_profiles_roles_gin ON user_profiles USING GIN (roles);

-- Query uses the GIN index:
EXPLAIN SELECT username FROM user_profiles WHERE tags @> ARRAY['admin'];
-- Index Scan using user_profiles_tags_gin

-- B-tree index on an element is not directly possible.
-- Use a generated column or unnest into a separate table for individual element lookups.
```

---

### Arrays vs Normalized Tables

**Use arrays when**:
- The set of values is a true unordered collection of tags, labels, or flags.
- You primarily query for existence (`ANY`, `@>`) rather than joining to the array elements.
- The number of elements is small and bounded (< ~100 elements).
- You want to avoid a separate join table for simple tag-like data.

**Do not use arrays when**:
- You need to query attributes of the array elements (each element has its own columns).
- The array elements are foreign keys to another table — normalization is clearer and safer.
- The array can grow unboundedly — storing thousands of elements per row is a TOAST and planning problem.
- You need to aggregate, sort, or filter on element values across rows.

---

### JSONB vs Arrays Trade-offs

| Aspect             | Arrays                          | JSONB                                           |
|--------------------|---------------------------------|-------------------------------------------------|
| Element types      | Homogeneous                     | Heterogeneous (mixed types, nested)             |
| Indexing           | GIN (@>, &&, <@)                | GIN (@>, ?, ?|, ?&), B-tree expression          |
| Element operations | array_agg, unnest, ANY/ALL      | jsonb_array_elements, jsonb_agg, @>             |
| Storage overhead   | Lower                           | Higher (key names stored with values)           |
| Schema rigidity    | Type-enforced                   | Schema-free                                     |
| Best for           | Tags, flags, small collections  | Documents, variable structure, nested data      |

---

## 11. Inheritance and Table Hierarchies

### CREATE TABLE ... INHERITS

```sql
-- Parent table defines the common structure.
CREATE TABLE content (
    id         bigserial    PRIMARY KEY,
    title      text         NOT NULL,
    created_at timestamptz  NOT NULL DEFAULT now(),
    author_id  bigint
);

-- Child tables inherit all parent columns and can add their own.
CREATE TABLE articles () INHERITS (content);
ALTER TABLE articles ADD COLUMN body text;
ALTER TABLE articles ADD COLUMN reading_time_minutes int;

CREATE TABLE videos () INHERITS (content);
ALTER TABLE videos ADD COLUMN duration_seconds int;
ALTER TABLE videos ADD COLUMN url text;

INSERT INTO articles (title, author_id, body) VALUES ('My Article', 1, 'Content here...');
INSERT INTO videos  (title, author_id, url)  VALUES ('My Video',   2, 'https://...');

-- Query the parent to get all content (articles + videos).
SELECT id, title, created_at FROM content;
-- Returns rows from both articles and videos tables.

-- ONLY keyword: query only the parent table, exclude all children.
SELECT id, title FROM ONLY content;
-- Returns: 0 rows (no rows directly in the parent).
```

---

### Limitations

- **No inherited foreign keys**: a FK on the parent does not apply to child tables. Each child needs its own FK.
- **No inherited unique constraints across the hierarchy**: uniqueness on `id` in the parent does not prevent duplicate `id` in children.
- **No row routing**: INSERTs into the parent go to the parent only; you must INSERT directly into the child.
- **Triggers on parent do not fire for child inserts** (unless each child also has the trigger).
- For partitioning use cases, all these limitations are solved by declarative partitioning.

---

### Remaining Use Cases for Inheritance

Inheritance is largely superseded by declarative partitioning for performance use cases. The remaining legitimate uses are:

1. **Polymorphic table hierarchies** where different subtypes have genuinely different columns (e.g., a `payments` parent with `credit_card_payments`, `bank_transfer_payments` children).
2. **Schema evolution**: adding shared columns to a parent propagates to all children without ALTER TABLE on each.
3. Legacy systems where migrating from inheritance to declarative partitioning is not yet feasible.

---

## 12. Parallel Query Deep Dive

### Key GUCs

| GUC                                | Default | Description                                                          |
|------------------------------------|---------|----------------------------------------------------------------------|
| `max_worker_processes`             | 8       | Total background worker slots available to the whole cluster         |
| `max_parallel_workers`             | 8       | Max workers usable for parallel queries across all sessions           |
| `max_parallel_workers_per_gather`  | 2       | Max workers per single Gather/GatherMerge node                        |
| `parallel_setup_cost`              | 1000    | Planner cost estimate for launching a parallel worker                |
| `parallel_tuple_cost`              | 0.1     | Per-tuple cost for passing rows through Gather                       |
| `min_parallel_table_scan_size`     | 8MB     | Minimum table size before parallel scan is considered                |
| `min_parallel_index_scan_size`     | 512kB   | Minimum index size before parallel index scan is considered          |

---

### Function Parallel Safety

```sql
-- Functions are classified as: PARALLEL SAFE, PARALLEL RESTRICTED, PARALLEL UNSAFE.
-- Default is PARALLEL UNSAFE — prevents any query calling this function from parallelizing.

-- Mark a function parallel-safe (only if it truly has no session state side effects,
-- does not access sequences, does not modify data, etc.).
CREATE OR REPLACE FUNCTION clean_text(t text)
RETURNS text
LANGUAGE sql
IMMUTABLE
PARALLEL SAFE  -- This function can run in parallel workers
AS $$
    SELECT regexp_replace(lower(trim(t)), '\s+', ' ', 'g');
$$;

-- PARALLEL RESTRICTED: function can run in parallel, but only in the leader process
-- (e.g., functions that read GUCs or use cursors).
-- PARALLEL UNSAFE: prevents parallelism in any plan containing this function.
```

---

### Operations That Parallelize

```sql
-- Confirm parallelism is working with EXPLAIN ANALYZE.
SET max_parallel_workers_per_gather = 4;

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*), sum(amount) FROM orders;
-- Look for: Gather (nworkers_planned=4, nworkers_launched=4)
--           -> Partial Aggregate
--                -> Parallel Seq Scan on orders

-- Operations that support parallelism:
-- - Parallel Seq Scan
-- - Parallel Index Scan / Index Only Scan
-- - Parallel Bitmap Heap Scan
-- - Parallel Hash (in Hash Join)
-- - Parallel Aggregate (Partial Aggregate + Gather + Finalize Aggregate)
-- - Parallel Sort (PG13+)
-- - Parallel Nested Loop (inner side only)
-- - Parallel Append (for partitioned tables with partition-wise append)
```

---

### Operations That Cannot Parallelize

- Queries with `FOR UPDATE / FOR SHARE` (row locking).
- Queries that call `PARALLEL UNSAFE` functions.
- CTEs with data-modifying statements.
- `LIMIT` in certain positions (can prevent parallel execution if the planner determines sequential is cheaper).
- Queries running inside an already-parallel context (no nested parallelism — a worker cannot spawn more workers).

---

### Parallel Append for Partitioned Tables

```sql
-- With partition-wise parallel: each worker scans a different partition.
SET enable_parallel_append = on;   -- default: on (PG11+)

EXPLAIN (ANALYZE)
SELECT count(*) FROM events;
-- Look for: Gather with Parallel Append underneath,
-- each worker assigned one or more partitions.
```

---

### When Parallel Query Hurts

- **OLTP short queries**: the `parallel_setup_cost` (1000 by default) means parallelism is only considered when the sequential cost exceeds that threshold. Short index scans are faster without the overhead of spawning workers.
- **High connection counts**: each parallel worker consumes a connection slot (`max_worker_processes`). On a server with 1000 connections and `max_parallel_workers=8`, parallel workers contend with each other.
- **Frequent short queries on partitioned tables**: planning time increases O(n partitions). Even with `enable_partition_pruning=on`, the planner inspects all partition boundaries.

```sql
-- Disable parallelism for a session (e.g., an OLTP connection pool):
SET max_parallel_workers_per_gather = 0;

-- Or increase the cost threshold so parallelism kicks in less aggressively:
SET parallel_setup_cost = 10000;
```

---

## 13. Advisory Locks

### What Advisory Locks Are

Advisory locks are application-defined locks managed by PostgreSQL's lock manager but with no semantic meaning to PostgreSQL itself. The application assigns meaning to the lock keys. They are useful for distributed coordination without the overhead of row-level locking.

Lock keys are either:
- A single `bigint`
- A pair of `int` values (interpreted as two 32-bit integers forming a 64-bit key)

---

### Session-Level vs Transaction-Level

```sql
-- SESSION-LEVEL advisory locks: held until explicitly released or session ends.
-- They are NOT released at COMMIT/ROLLBACK.

-- Acquire a session-level lock — blocks until the lock is available.
SELECT pg_advisory_lock(12345);

-- Try to acquire — returns true if got it, false if already locked.
SELECT pg_try_advisory_lock(12345);

-- Release explicitly.
SELECT pg_advisory_unlock(12345);

-- Release all session-level advisory locks held by this session.
SELECT pg_advisory_unlock_all();

-- TRANSACTION-LEVEL advisory locks: automatically released at end of transaction.
BEGIN;
SELECT pg_advisory_xact_lock(12345);
-- ... do work ...
COMMIT;  -- lock is automatically released here

-- Transaction-level try (non-blocking):
BEGIN;
SELECT pg_try_advisory_xact_lock(12345);
-- Returns true or false; if false, the caller can choose to skip or retry.
COMMIT;
```

---

### Key Selection Strategy

The key must be a bigint. A consistent hashing strategy ensures your application uses unique, reproducible keys for each "logical resource."

```sql
-- Derive a bigint key from a business identifier using hashtext().
-- hashtext is fast, deterministic, and gives good distribution.
SELECT hashtext('job:daily-report:2025-01-15')::bigint;

-- Or use two int parameters (lower 32 bits, upper 32 bits):
-- pg_advisory_lock(classid int, objid int)
-- Convention: classid = object type namespace, objid = specific object ID.
SELECT pg_advisory_lock(1001, 42);    -- 1001 = 'background job', 42 = job_id
SELECT pg_advisory_unlock(1001, 42);

-- Application pattern: distributed cron job — only one worker runs at a time.
DO $$
DECLARE
    lock_key bigint := hashtext('cron:daily-report')::bigint;
    got_lock boolean;
BEGIN
    SELECT pg_try_advisory_lock(lock_key) INTO got_lock;
    IF NOT got_lock THEN
        RAISE NOTICE 'Another instance is already running, skipping.';
        RETURN;
    END IF;

    -- Do the work here.
    PERFORM pg_sleep(1);  -- simulated work

    PERFORM pg_advisory_unlock(lock_key);
END;
$$;
```

---

### Inspecting Advisory Locks

```sql
-- View all advisory locks currently held in the cluster.
SELECT
    pid,
    locktype,
    classid,
    objid,
    mode,
    granted
FROM   pg_locks
WHERE  locktype = 'advisory'
ORDER BY pid;

-- See which application sessions are holding which advisory locks.
SELECT
    l.pid,
    a.application_name,
    a.query,
    l.classid,
    l.objid,
    l.mode,
    l.granted
FROM   pg_locks l
JOIN   pg_stat_activity a USING (pid)
WHERE  l.locktype = 'advisory';
```

---

## 14. Row-Level Security (RLS)

### Enabling RLS

RLS is opt-in per table. Enabling it without creating any policies blocks all access for non-superusers by default.

```sql
CREATE TABLE documents (
    id          bigserial    PRIMARY KEY,
    tenant_id   uuid         NOT NULL,
    owner_id    bigint       NOT NULL,
    title       text         NOT NULL,
    content     text,
    is_public   boolean      NOT NULL DEFAULT false,
    created_at  timestamptz  NOT NULL DEFAULT now()
);

-- Enable RLS on the table.
ALTER TABLE documents ENABLE ROW LEVEL SECURITY;

-- FORCE ROW LEVEL SECURITY: applies RLS even to table owners.
-- Without this, the table owner bypasses all RLS policies.
ALTER TABLE documents FORCE ROW LEVEL SECURITY;
```

---

### Creating Policies

```sql
-- USING: the filter applied to SELECT, UPDATE, DELETE (which rows are visible/accessible).
-- WITH CHECK: the filter applied on INSERT and UPDATE (which values are allowed to be written).

-- Policy: users can only see documents in their tenant.
-- current_setting() reads a GUC set by the application at connection time.
CREATE POLICY tenant_isolation ON documents
    FOR ALL                            -- applies to SELECT, INSERT, UPDATE, DELETE
    USING       (tenant_id = current_setting('app.tenant_id')::uuid)
    WITH CHECK  (tenant_id = current_setting('app.tenant_id')::uuid);

-- More granular policies: separate policies for each command.
-- Policy: users see their own documents OR public documents.
CREATE POLICY read_own_or_public ON documents
    FOR SELECT
    USING (
        owner_id = current_setting('app.user_id')::bigint
        OR is_public = true
    );

-- Policy: users can only insert documents for themselves.
CREATE POLICY insert_own ON documents
    FOR INSERT
    WITH CHECK (
        owner_id  = current_setting('app.user_id')::bigint
        AND tenant_id = current_setting('app.tenant_id')::uuid
    );

-- Policy: users can only update their own documents.
CREATE POLICY update_own ON documents
    FOR UPDATE
    USING      (owner_id = current_setting('app.user_id')::bigint)
    WITH CHECK (owner_id = current_setting('app.user_id')::bigint);

-- Policy: users can only delete their own documents.
CREATE POLICY delete_own ON documents
    FOR DELETE
    USING (owner_id = current_setting('app.user_id')::bigint);
```

---

### Multi-Tenant RLS Pattern

The standard production pattern for SaaS multi-tenancy:

```sql
-- 1. Application sets the tenant ID at connection time (in the connection pool
--    or at the start of each request).
SET app.tenant_id  = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890';
SET app.user_id    = '42';

-- 2. A single policy enforces isolation.
-- With the policy in place, no application code can accidentally read another tenant's data.
INSERT INTO documents (tenant_id, owner_id, title) VALUES
    ('a1b2c3d4-e5f6-7890-abcd-ef1234567890', 42, 'My Doc');

-- 3. All queries are automatically filtered.
SELECT * FROM documents;
-- Returns only documents where tenant_id = current_setting('app.tenant_id')

-- 4. Attempting to INSERT for a different tenant is rejected by WITH CHECK.
SET app.tenant_id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
INSERT INTO documents (tenant_id, owner_id, title)
VALUES ('a1b2c3d4-e5f6-7890-abcd-ef1234567890', 42, 'Cross-tenant attempt');
-- ERROR: new row violates row-level security policy for table "documents"
```

---

### BYPASSRLS and Service Roles

```sql
-- A role with BYPASSRLS bypasses all RLS policies on all tables.
-- Grant only to trusted service roles (e.g., background workers, admin tools).
CREATE ROLE service_admin BYPASSRLS LOGIN PASSWORD 'secret';

-- A role without BYPASSRLS is subject to RLS even if it owns the table,
-- IF FORCE ROW LEVEL SECURITY is set on the table.
CREATE ROLE app_user LOGIN PASSWORD 'app_secret';
GRANT SELECT, INSERT, UPDATE, DELETE ON documents TO app_user;
-- app_user is still subject to RLS policies.
```

---

### Security Definer Functions to Bypass RLS

Sometimes legitimate internal functions need to access rows across tenant boundaries (e.g., a cross-tenant reporting function called by a trusted scheduler). Use a `SECURITY DEFINER` function owned by a role with `BYPASSRLS`.

```sql
-- Function runs with the privileges of the owner (service_admin, which has BYPASSRLS).
-- Even if called by a restricted role, it bypasses RLS.
CREATE OR REPLACE FUNCTION get_all_tenant_counts()
RETURNS TABLE (tenant_id uuid, doc_count bigint)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public    -- always set search_path in SECURITY DEFINER functions
AS $$
    SELECT tenant_id, count(*) FROM documents GROUP BY tenant_id;
$$;

-- Owned by service_admin (which has BYPASSRLS):
ALTER FUNCTION get_all_tenant_counts() OWNER TO service_admin;

-- Now any role that has EXECUTE on this function can get cross-tenant counts,
-- but cannot directly query the documents table cross-tenant.
GRANT EXECUTE ON FUNCTION get_all_tenant_counts() TO reporting_role;
```

---

### Performance Considerations

RLS policies add filter conditions to every query against the table. These conditions are injected by the planner as if they were part of the WHERE clause. For RLS to be fast:

1. **The policy expression must be indexable.** A policy on `tenant_id` should have an index on `tenant_id`. Without an index, every policy check is a sequential scan.
2. **Use simple expressions.** Complex subqueries in policies are evaluated per row.
3. **`current_setting()` is stable**: the planner treats it as a stable function — it can be evaluated once per query rather than per row in some contexts.

```sql
-- Index to support the tenant isolation policy:
CREATE INDEX documents_tenant_idx ON documents (tenant_id);

-- Composite index when you frequently filter by tenant + owner:
CREATE INDEX documents_tenant_owner_idx ON documents (tenant_id, owner_id);

-- Verify the policy is using the index with EXPLAIN:
SET app.tenant_id = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890';
EXPLAIN SELECT * FROM documents WHERE title ILIKE '%report%';
-- Should show: Index Scan using documents_tenant_idx
-- The RLS filter on tenant_id is applied automatically.
```

---

### Inspecting Active Policies

```sql
-- List all RLS policies on all tables.
SELECT
    schemaname,
    tablename,
    policyname,
    permissive,   -- 'PERMISSIVE' (rows from any matching policy) vs 'RESTRICTIVE' (must match all)
    roles,
    cmd,          -- SELECT, INSERT, UPDATE, DELETE, ALL
    qual,         -- USING expression
    with_check    -- WITH CHECK expression
FROM pg_policies
ORDER BY tablename, policyname;

-- Check if RLS is enabled on a table:
SELECT relname, relrowsecurity, relforcerowsecurity
FROM   pg_class
WHERE  relname = 'documents';
```

---

*End of Guide — Advanced PostgreSQL Features: The Complete Senior Engineer's Reference.*
