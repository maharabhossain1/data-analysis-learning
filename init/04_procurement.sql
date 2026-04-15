-- ================================================================
-- PROCUREMENT ANALYTICS SCHEMA  (schema: proc)
-- Tables: suppliers, supplier_contacts, warehouses, materials,
--         purchase_orders, po_line_items, supplier_invoices,
--         inventory_movements
-- ================================================================

CREATE SCHEMA IF NOT EXISTS proc;

CREATE TABLE proc.suppliers (
    id             SERIAL PRIMARY KEY,
    name           VARCHAR(200) NOT NULL,
    contact_email  VARCHAR(150),
    phone          VARCHAR(20),
    country        VARCHAR(100),
    city           VARCHAR(100),
    rating         NUMERIC(3,1) CHECK (rating BETWEEN 1 AND 5),
    payment_terms  INTEGER DEFAULT 30,  -- net days
    lead_time_days INTEGER,
    is_preferred   BOOLEAN DEFAULT FALSE,
    is_active      BOOLEAN DEFAULT TRUE,
    onboarded_at   TIMESTAMP DEFAULT NOW()
);

CREATE TABLE proc.supplier_contacts (
    id          SERIAL PRIMARY KEY,
    supplier_id INTEGER NOT NULL REFERENCES proc.suppliers(id) ON DELETE CASCADE,
    name        VARCHAR(100) NOT NULL,
    role        VARCHAR(100),
    email       VARCHAR(150),
    phone       VARCHAR(20),
    is_primary  BOOLEAN DEFAULT FALSE
);

CREATE TABLE proc.warehouses (
    id           SERIAL PRIMARY KEY,
    code         VARCHAR(20) UNIQUE NOT NULL,
    name         VARCHAR(100) NOT NULL,
    city         VARCHAR(100),
    state        VARCHAR(50),
    country      VARCHAR(50) DEFAULT 'USA',
    capacity_sqft INTEGER,
    manager      VARCHAR(100),
    is_active    BOOLEAN DEFAULT TRUE
);

CREATE TABLE proc.materials (
    id            SERIAL PRIMARY KEY,
    code          VARCHAR(50) UNIQUE NOT NULL,
    name          VARCHAR(200) NOT NULL,
    category      VARCHAR(100),
    unit          VARCHAR(20),
    unit_cost     NUMERIC(10,2),
    min_stock_qty INTEGER DEFAULT 0,
    reorder_qty   INTEGER,
    current_stock NUMERIC(12,3) DEFAULT 0,
    warehouse_id  INTEGER REFERENCES proc.warehouses(id),
    is_active     BOOLEAN DEFAULT TRUE
);

CREATE TABLE proc.purchase_orders (
    id            SERIAL PRIMARY KEY,
    po_number     VARCHAR(50) UNIQUE NOT NULL,
    supplier_id   INTEGER NOT NULL REFERENCES proc.suppliers(id),
    warehouse_id  INTEGER REFERENCES proc.warehouses(id),
    status        VARCHAR(20) CHECK (status IN ('draft','sent','confirmed','partial','received','cancelled')),
    priority      VARCHAR(10) CHECK (priority IN ('low','normal','high','urgent')),
    ordered_at    TIMESTAMP DEFAULT NOW(),
    expected_at   TIMESTAMP,
    received_at   TIMESTAMP,
    total_amount  NUMERIC(12,2),
    currency      CHAR(3) DEFAULT 'USD',
    notes         TEXT
);

CREATE TABLE proc.po_line_items (
    id           SERIAL PRIMARY KEY,
    po_id        INTEGER NOT NULL REFERENCES proc.purchase_orders(id) ON DELETE CASCADE,
    material_id  INTEGER NOT NULL REFERENCES proc.materials(id),
    quantity     NUMERIC(10,3) NOT NULL CHECK (quantity > 0),
    unit_price   NUMERIC(10,2) NOT NULL,
    line_total   NUMERIC(12,2) NOT NULL,
    received_qty NUMERIC(10,3) DEFAULT 0
);

CREATE TABLE proc.supplier_invoices (
    id           SERIAL PRIMARY KEY,
    po_id        INTEGER NOT NULL REFERENCES proc.purchase_orders(id),
    supplier_id  INTEGER NOT NULL REFERENCES proc.suppliers(id),
    invoice_num  VARCHAR(50) UNIQUE NOT NULL,
    issued_at    TIMESTAMP NOT NULL,
    due_at       TIMESTAMP NOT NULL,
    total_amount NUMERIC(12,2) NOT NULL,
    paid_amount  NUMERIC(12,2) DEFAULT 0,
    status       VARCHAR(20) CHECK (status IN ('pending','partial','paid','overdue','disputed'))
);

CREATE TABLE proc.inventory_movements (
    id           SERIAL PRIMARY KEY,
    material_id  INTEGER NOT NULL REFERENCES proc.materials(id),
    warehouse_id INTEGER NOT NULL REFERENCES proc.warehouses(id),
    type         VARCHAR(20) CHECK (type IN ('receipt','issue','transfer','adjustment','return')),
    quantity     NUMERIC(10,3) NOT NULL,
    unit_cost    NUMERIC(10,2),
    reference    VARCHAR(100),
    moved_at     TIMESTAMP DEFAULT NOW(),
    moved_by     VARCHAR(100)
);

CREATE INDEX ON proc.purchase_orders(supplier_id);
CREATE INDEX ON proc.purchase_orders(status);
CREATE INDEX ON proc.purchase_orders(ordered_at);
CREATE INDEX ON proc.po_line_items(po_id);
CREATE INDEX ON proc.po_line_items(material_id);
CREATE INDEX ON proc.inventory_movements(material_id);
CREATE INDEX ON proc.inventory_movements(moved_at);

-- ----------------------------------------------------------------
-- SEED DATA
-- ----------------------------------------------------------------

INSERT INTO proc.suppliers (name, contact_email, phone, country, city, rating, payment_terms, lead_time_days, is_preferred, is_active, onboarded_at)
VALUES
('Acme Industrial Supply',       'sales@acme.com',         '+1-800-111-0001', 'USA',   'Chicago',      4.5, 30, 7,  TRUE,  TRUE,  NOW()-INTERVAL '730 days'),
('Global Parts Co.',             'orders@globalparts.com',  '+1-800-111-0002', 'USA',   'Detroit',      4.2, 45, 14, TRUE,  TRUE,  NOW()-INTERVAL '600 days'),
('Pacific Manufacturing Ltd.',   'info@pacificmfg.com',    '+86-21-5555-0001','China', 'Shanghai',     3.8, 60, 45, FALSE, TRUE,  NOW()-INTERVAL '500 days'),
('Eurotech Components GmbH',     'orders@eurotech.de',     '+49-89-555-0001', 'Germany','Munich',      4.7, 30, 21, TRUE,  TRUE,  NOW()-INTERVAL '900 days'),
('FastShip Distributors',        'sales@fastship.com',     '+1-800-111-0005', 'USA',   'Dallas',       3.5, 15, 3,  FALSE, TRUE,  NOW()-INTERVAL '400 days'),
('Reliable Packaging Inc.',      'rp@reliablepack.com',    '+1-800-111-0006', 'USA',   'Atlanta',      4.1, 30, 10, FALSE, TRUE,  NOW()-INTERVAL '550 days'),
('Asian Textile Mills',          'trade@asiantextile.com', '+880-2-555-0001', 'Bangladesh','Dhaka',   3.6, 60, 60, FALSE, TRUE,  NOW()-INTERVAL '300 days'),
('Nordic Steel AB',              'orders@nordicsteel.se',  '+46-8-555-0001',  'Sweden','Stockholm',   4.9, 45, 28, TRUE,  TRUE,  NOW()-INTERVAL '800 days'),
('South American Chemicals SA',  'chem@sacchem.com',       '+55-11-555-0001', 'Brazil','Sao Paulo',   4.0, 60, 35, FALSE, TRUE,  NOW()-INTERVAL '450 days'),
('TechComponents Asia',          'sales@techcomp.sg',      '+65-6555-0001',   'Singapore','Singapore', 4.6, 30, 18, TRUE,  TRUE,  NOW()-INTERVAL '650 days'),
('Midwest Raw Materials',        'info@midwestraw.com',    '+1-800-111-0011', 'USA',   'Kansas City',  4.3, 30, 5,  TRUE,  TRUE,  NOW()-INTERVAL '700 days'),
('Eastern European Parts',       'eep@eep.pl',             '+48-22-555-0001', 'Poland','Warsaw',      3.9, 45, 25, FALSE, TRUE,  NOW()-INTERVAL '350 days'),
('Australian Mining Corp',       'procurement@ausmine.au', '+61-2-555-0001',  'Australia','Sydney',  4.4, 60, 42, FALSE, TRUE,  NOW()-INTERVAL '500 days'),
('Domestic Plastics LLC',        'sales@domplastics.com',  '+1-800-111-0014', 'USA',   'Houston',     3.7, 30, 7,  FALSE, FALSE, NOW()-INTERVAL '200 days'),
('Premium Alloys International', 'pai@premiumalloys.com',  '+44-20-555-0001', 'UK',    'London',      4.8, 45, 30, TRUE,  TRUE,  NOW()-INTERVAL '1000 days');

INSERT INTO proc.warehouses (code, name, city, state, country, capacity_sqft, manager) VALUES
('WH-EAST',   'East Coast DC',       'Edison',      'NJ',  'USA', 150000, 'Maria Chen'),
('WH-WEST',   'West Coast DC',       'Los Angeles', 'CA',  'USA', 200000, 'James Park'),
('WH-CENT',   'Central Distribution','Chicago',     'IL',  'USA', 180000, 'Sarah Johnson'),
('WH-SOUTH',  'Southern Hub',        'Atlanta',     'GA',  'USA', 120000, 'Robert Davis'),
('WH-MFG',    'Manufacturing Store', 'Detroit',     'MI',  'USA',  80000, 'Linda Wilson');

-- Materials (60)
INSERT INTO proc.materials (code, name, category, unit, unit_cost, min_stock_qty, reorder_qty, current_stock, warehouse_id)
SELECT
    'MAT-' || lpad(i::text, 4, '0'),
    m.name,
    m.cat,
    m.unit,
    round((1 + random() * 500)::numeric, 2),
    floor(50 + random() * 500)::int,
    floor(100 + random() * 1000)::int,
    round((random() * 2000)::numeric, 3),
    1 + floor(random() * 5)::int
FROM generate_series(1, 60) i
CROSS JOIN LATERAL (
    SELECT
        (ARRAY['Steel Rod','Aluminum Sheet','Copper Wire','Plastic Pellets','Cotton Fabric',
               'Polyester Fiber','Electronic Component','Circuit Board','Rubber Gasket',
               'Stainless Bolt','Nylon Strap','Glass Panel','Carbon Fiber','Foam Padding',
               'Adhesive Tape','Paint Pigment','Chemical Solvent','Filter Element',
               'Bearing Assembly','Drive Belt'])[1 + floor(random()*20)::int]
        || ' ' || (ARRAY['Type A','Type B','Grade 1','Grade 2','Premium','Standard','Industrial','Commercial'])[1 + floor(random()*8)::int]
        AS name,
        (ARRAY['Raw Materials','Components','Chemicals','Textiles','Electronics',
               'Packaging','Consumables','Hardware'])[1 + floor(random()*8)::int] AS cat,
        (ARRAY['kg','unit','liter','meter','sqm','roll','set','box'])[1 + floor(random()*8)::int] AS unit
) m;

-- Purchase Orders (200)
INSERT INTO proc.purchase_orders (po_number, supplier_id, warehouse_id, status, priority, ordered_at, expected_at, received_at, total_amount, currency)
SELECT
    'PO-' || lpad(i::text, 6, '0'),
    1 + floor(random() * 15)::int,
    1 + floor(random() * 5)::int,
    stat,
    (ARRAY['low','normal','normal','high','urgent'])[1 + floor(random()*5)::int],
    ordered_at,
    ordered_at + INTERVAL '1 day' * (7 + floor(random()*60)::int),
    CASE WHEN stat IN ('received','partial') THEN ordered_at + INTERVAL '1 day' * (5 + floor(random()*30)::int) ELSE NULL END,
    round((500 + random() * 49500)::numeric, 2),
    (ARRAY['USD','USD','USD','EUR','GBP','CNY'])[1 + floor(random()*6)::int]
FROM generate_series(1, 200) i
CROSS JOIN LATERAL (
    SELECT
        NOW() - INTERVAL '1 day' * floor(random()*365)::int AS ordered_at,
        (ARRAY['draft','sent','confirmed','partial','received','received','received','cancelled'])[1 + floor(random()*8)::int] AS stat
) sub;

-- PO Line Items (2-4 per PO)
INSERT INTO proc.po_line_items (po_id, material_id, quantity, unit_price, line_total, received_qty)
SELECT
    po.id,
    1 + floor(random() * 60)::int,
    qty,
    up,
    round((qty * up)::numeric, 2),
    CASE WHEN po.status = 'received' THEN qty
         WHEN po.status = 'partial'  THEN round((qty * (0.3 + random()*0.5))::numeric, 3)
         ELSE 0 END
FROM proc.purchase_orders po
CROSS JOIN LATERAL (
    SELECT
        round((10 + random() * 990)::numeric, 3) AS qty,
        round((5 + random() * 200)::numeric, 2)  AS up
    FROM generate_series(1, 2 + floor(random()*3)::int)
) items;

-- Supplier Invoices
INSERT INTO proc.supplier_invoices (po_id, supplier_id, invoice_num, issued_at, due_at, total_amount, paid_amount, status)
SELECT
    po.id,
    po.supplier_id,
    'INV-' || po.supplier_id || '-' || lpad(po.id::text, 5, '0'),
    po.received_at,
    po.received_at + INTERVAL '1 day' * (COALESCE((SELECT payment_terms FROM proc.suppliers WHERE id = po.supplier_id), 30)),
    po.total_amount,
    CASE
        WHEN random() > 0.6  THEN po.total_amount
        WHEN random() > 0.3  THEN round((po.total_amount * (0.3 + random()*0.5))::numeric, 2)
        ELSE 0
    END,
    (ARRAY['pending','partial','paid','paid','overdue','disputed'])[1 + floor(random()*6)::int]
FROM proc.purchase_orders po
WHERE po.status IN ('received','partial') AND po.received_at IS NOT NULL;

-- Inventory Movements
INSERT INTO proc.inventory_movements (material_id, warehouse_id, type, quantity, unit_cost, reference, moved_at, moved_by)
SELECT
    1 + floor(random() * 60)::int,
    1 + floor(random() * 5)::int,
    mv_type,
    CASE WHEN mv_type IN ('receipt','transfer') THEN round((10 + random()*500)::numeric, 3)
         ELSE -round((5 + random()*200)::numeric, 3) END,
    round((1 + random()*100)::numeric, 2),
    CASE WHEN mv_type = 'receipt' THEN 'PO-' || lpad((1 + floor(random()*200))::text, 6, '0')
         WHEN mv_type = 'issue'   THEN 'PROD-' || lpad((1 + floor(random()*100))::text, 5, '0')
         ELSE 'ADJ-' || i END,
    NOW() - INTERVAL '1 day' * floor(random()*365)::int,
    (ARRAY['Alice M','Bob K','Carol T','Dave R','Eve S'])[1 + floor(random()*5)::int]
FROM generate_series(1, 500) i
CROSS JOIN LATERAL (
    SELECT (ARRAY['receipt','receipt','issue','issue','adjustment','return','transfer'])[1 + floor(random()*7)::int] AS mv_type
) mv;
