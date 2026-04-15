-- ================================================================
-- GARMENTS / FASHION RETAIL SCHEMA  (schema: gmt)
-- Tables: brands, collections, fabric_types, garment_categories,
--         garments, garment_variants, production_orders,
--         quality_checks, retail_stores, sales
-- ================================================================

CREATE SCHEMA IF NOT EXISTS gmt;

CREATE TABLE gmt.brands (
    id         SERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    country    VARCHAR(50),
    founded    INTEGER,
    tier       VARCHAR(20) CHECK (tier IN ('luxury','premium','mid','fast_fashion','athletic')),
    website    VARCHAR(100)
);

CREATE TABLE gmt.collections (
    id           SERIAL PRIMARY KEY,
    brand_id     INTEGER NOT NULL REFERENCES gmt.brands(id),
    name         VARCHAR(100) NOT NULL,
    season       VARCHAR(10) CHECK (season IN ('SS','FW','Resort','Cruise','AW')),
    year         INTEGER NOT NULL,
    theme        VARCHAR(200),
    launched_at  DATE,
    is_active    BOOLEAN DEFAULT TRUE
);

CREATE TABLE gmt.fabric_types (
    id                 SERIAL PRIMARY KEY,
    name               VARCHAR(100) NOT NULL,
    composition        VARCHAR(200),
    weight_gsm         INTEGER,
    stretch            BOOLEAN DEFAULT FALSE,
    care_instructions  TEXT,
    cost_per_meter     NUMERIC(8,2)
);

CREATE TABLE gmt.garment_categories (
    id        SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    parent_id INTEGER REFERENCES gmt.garment_categories(id)
);

CREATE TABLE gmt.garments (
    id              SERIAL PRIMARY KEY,
    style_code      VARCHAR(50) UNIQUE NOT NULL,
    name            VARCHAR(200) NOT NULL,
    brand_id        INTEGER REFERENCES gmt.brands(id),
    collection_id   INTEGER REFERENCES gmt.collections(id),
    category_id     INTEGER REFERENCES gmt.garment_categories(id),
    fabric_id       INTEGER REFERENCES gmt.fabric_types(id),
    gender          VARCHAR(10) CHECK (gender IN ('men','women','unisex','kids')),
    description     TEXT,
    wholesale_price NUMERIC(10,2),
    retail_price    NUMERIC(10,2),
    cost_to_make    NUMERIC(10,2),
    is_active       BOOLEAN DEFAULT TRUE,
    created_at      TIMESTAMP DEFAULT NOW()
);

CREATE TABLE gmt.garment_variants (
    id         SERIAL PRIMARY KEY,
    garment_id INTEGER NOT NULL REFERENCES gmt.garments(id) ON DELETE CASCADE,
    size       VARCHAR(10) NOT NULL,
    color      VARCHAR(50) NOT NULL,
    color_code VARCHAR(20),
    barcode    VARCHAR(100) UNIQUE,
    stock_qty  INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE gmt.production_orders (
    id           SERIAL PRIMARY KEY,
    po_number    VARCHAR(50) UNIQUE NOT NULL,
    garment_id   INTEGER NOT NULL REFERENCES gmt.garments(id),
    factory_name VARCHAR(200),
    factory_country VARCHAR(50),
    status       VARCHAR(20) CHECK (status IN ('planned','cutting','sewing','finishing','quality_check','completed','cancelled')),
    quantity     INTEGER NOT NULL,
    unit_cost    NUMERIC(10,2),
    ordered_at   TIMESTAMP DEFAULT NOW(),
    due_at       TIMESTAMP,
    completed_at TIMESTAMP
);

CREATE TABLE gmt.quality_checks (
    id                  SERIAL PRIMARY KEY,
    production_order_id INTEGER NOT NULL REFERENCES gmt.production_orders(id),
    stage               VARCHAR(30) CHECK (stage IN ('inline','pre-shipment','final')),
    inspector           VARCHAR(100),
    checked_at          TIMESTAMP DEFAULT NOW(),
    sample_size         INTEGER,
    pass_qty            INTEGER,
    fail_qty            INTEGER,
    defect_type         VARCHAR(100),
    aql_level           NUMERIC(3,1),
    result              VARCHAR(20) CHECK (result IN ('pass','fail','conditional_pass')),
    notes               TEXT
);

CREATE TABLE gmt.retail_stores (
    id         SERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    brand_id   INTEGER REFERENCES gmt.brands(id),
    type       VARCHAR(20) CHECK (type IN ('flagship','outlet','department','online','pop_up')),
    city       VARCHAR(100),
    state      VARCHAR(50),
    country    VARCHAR(50) DEFAULT 'USA',
    opened_at  DATE,
    sqft       INTEGER,
    is_active  BOOLEAN DEFAULT TRUE
);

CREATE TABLE gmt.sales (
    id           SERIAL PRIMARY KEY,
    store_id     INTEGER NOT NULL REFERENCES gmt.retail_stores(id),
    variant_id   INTEGER NOT NULL REFERENCES gmt.garment_variants(id),
    quantity     INTEGER NOT NULL CHECK (quantity > 0),
    unit_price   NUMERIC(10,2) NOT NULL,
    discount_pct NUMERIC(5,2) DEFAULT 0,
    total        NUMERIC(10,2) NOT NULL,
    channel      VARCHAR(20) CHECK (channel IN ('in_store','online','wholesale','marketplace')),
    sold_at      TIMESTAMP NOT NULL,
    sale_season  VARCHAR(10)
);

CREATE INDEX ON gmt.garments(brand_id);
CREATE INDEX ON gmt.garments(collection_id);
CREATE INDEX ON gmt.garment_variants(garment_id);
CREATE INDEX ON gmt.sales(store_id);
CREATE INDEX ON gmt.sales(sold_at);
CREATE INDEX ON gmt.sales(variant_id);
CREATE INDEX ON gmt.production_orders(garment_id);

-- ----------------------------------------------------------------
-- SEED DATA
-- ----------------------------------------------------------------

INSERT INTO gmt.brands (name, country, founded, tier, website) VALUES
('Apex Apparel',    'USA',   1995, 'premium',     'apexapparel.com'),
('UrbanThread',     'USA',   2005, 'mid',          'urbanthread.com'),
('VeloSport',       'USA',   2010, 'athletic',     'velosport.com'),
('LuxeMode Paris',  'France',1978, 'luxury',       'luxemode.fr'),
('SwiftWear',       'UK',    2015, 'fast_fashion',  'swiftwear.co.uk'),
('TerraNova',       'Italy', 1988, 'premium',      'terranova.it'),
('StreetEdge',      'USA',   2008, 'mid',          'streetedge.com'),
('PureForm',        'Canada',2012, 'athletic',     'pureform.ca');

-- Collections (2 per brand per recent year)
INSERT INTO gmt.collections (brand_id, name, season, year, theme, launched_at, is_active)
SELECT
    b.id,
    b.name || ' ' || s.season || ' ' || s.yr,
    s.season,
    s.yr,
    (ARRAY['Nature Inspired','Urban Minimalism','Bold Geometry','Retro Revival',
           'Future Forward','Coastal Living','Mountain Spirit','City Nights'])[1 + floor(random()*8)::int],
    make_date(s.yr, CASE s.season WHEN 'SS' THEN 2 WHEN 'FW' THEN 8 WHEN 'AW' THEN 9 ELSE 3 END, 1),
    s.yr >= 2024
FROM gmt.brands b
CROSS JOIN (VALUES
    ('SS', 2023), ('FW', 2023), ('SS', 2024), ('FW', 2024), ('SS', 2025)
) AS s(season, yr);

INSERT INTO gmt.fabric_types (name, composition, weight_gsm, stretch, care_instructions, cost_per_meter) VALUES
('100% Cotton Jersey',      '100% Cotton',                  180, FALSE, 'Machine wash 30°C',          3.20),
('Cotton Twill',            '98% Cotton, 2% Elastane',      280, TRUE,  'Machine wash 40°C',          4.50),
('Polyester Microfiber',    '100% Polyester',               120, FALSE, 'Machine wash 30°C',          2.10),
('Wool Blend',              '70% Wool, 30% Polyester',      350, FALSE, 'Dry clean only',             12.80),
('Linen',                   '100% Linen',                   200, FALSE, 'Machine wash cold',          6.40),
('Stretch Denim',           '98% Cotton, 2% Spandex',       420, TRUE,  'Machine wash 40°C',          7.20),
('Recycled Poly Fleece',    '100% Recycled Polyester',      300, FALSE, 'Machine wash 30°C',          3.80),
('Merino Wool',             '100% Merino Wool',             200, TRUE,  'Hand wash cold',             18.50),
('Nylon Ripstop',           '100% Nylon',                   90,  FALSE, 'Machine wash 30°C',          4.90),
('Bamboo Blend',            '70% Bamboo, 30% Cotton',       160, TRUE,  'Machine wash 30°C',          5.60);

-- Garment Categories
INSERT INTO gmt.garment_categories (name, parent_id) VALUES
('Tops',      NULL), ('Bottoms', NULL), ('Outerwear', NULL),
('Footwear',  NULL), ('Accessories', NULL),
('T-Shirts',  1),    ('Shirts', 1),     ('Hoodies',  1),   ('Jackets', 3),
('Jeans',     2),    ('Shorts', 2),     ('Trousers', 2),   ('Coats',   3);

-- Garments (80)
INSERT INTO gmt.garments (style_code, name, brand_id, collection_id, category_id, fabric_id, gender, wholesale_price, retail_price, cost_to_make, is_active, created_at)
SELECT
    'STY-' || lpad(i::text, 5, '0'),
    (ARRAY['Classic','Essential','Modern','Urban','Athletic','Casual','Formal','Weekend',
           'Performance','Vintage','Slim','Relaxed','Technical','Signature','Elite'])[1 + floor(random()*15)::int]
    || ' ' ||
    (ARRAY['Tee','Shirt','Hoodie','Jacket','Jeans','Shorts','Trouser','Sweater',
           'Dress','Coat','Polo','Sweatshirt','Legging','Vest','Cardigan'])[1 + floor(random()*15)::int],
    1 + floor(random()*8)::int,
    1 + floor(random()*40)::int,
    6 + floor(random()*7)::int,     -- leaf categories
    1 + floor(random()*10)::int,
    (ARRAY['men','men','women','women','unisex','kids'])[1 + floor(random()*6)::int],
    round((15 + random()*150)::numeric, 2),
    round((40 + random()*400)::numeric, 2),
    round((8 + random()*60)::numeric, 2),
    random() > 0.08,
    NOW() - INTERVAL '1 day' * floor(random()*730)::int
FROM generate_series(1, 80) i;

-- Garment Variants (4 variants per garment: 2 sizes × 2 colors)
INSERT INTO gmt.garment_variants (garment_id, size, color, color_code, barcode, stock_qty)
SELECT
    g.id,
    v.size_label,
    v.color_name,
    v.c_code,
    'BAR' || g.id || v.vnum || floor(random()*999999)::int,
    floor(random()*300)::int
FROM gmt.garments g
CROSS JOIN (VALUES
    (1, 'S',  'Black',   '#000000'),
    (2, 'M',  'White',   '#FFFFFF'),
    (3, 'L',  'Navy',    '#003087'),
    (4, 'XL', 'Grey',    '#808080')
) AS v(vnum, size_label, color_name, c_code);

-- Production Orders (100)
INSERT INTO gmt.production_orders (po_number, garment_id, factory_name, factory_country, status, quantity, unit_cost, ordered_at, due_at, completed_at)
SELECT
    'GPO-' || lpad(i::text, 5, '0'),
    1 + floor(random()*80)::int,
    (ARRAY['Sunrise Garments Ltd','Delta Textiles Co','PrimeFab Manufacturing',
           'Eastern Stitching Corp','Global Fashion Factory','Trendy Apparel Works',
           'Quality First Garments','FastMade Industries'])[1 + floor(random()*8)::int],
    (ARRAY['Bangladesh','Vietnam','China','Turkey','India','Cambodia','Indonesia','Pakistan'])[1 + floor(random()*8)::int],
    stat,
    floor(100 + random()*4900)::int,
    round((4 + random()*40)::numeric, 2),
    ordered_at,
    ordered_at + INTERVAL '1 day' * (30 + floor(random()*60)::int),
    CASE WHEN stat = 'completed' THEN ordered_at + INTERVAL '1 day' * (25 + floor(random()*50)::int) ELSE NULL END
FROM generate_series(1, 100) i
CROSS JOIN LATERAL (
    SELECT
        NOW() - INTERVAL '1 day' * floor(random()*365)::int AS ordered_at,
        (ARRAY['planned','cutting','sewing','finishing','quality_check','completed','completed','cancelled'])[1 + floor(random()*8)::int] AS stat
) sub;

-- Quality Checks
INSERT INTO gmt.quality_checks (production_order_id, stage, inspector, checked_at, sample_size, pass_qty, fail_qty, defect_type, aql_level, result, notes)
SELECT
    po.id,
    (ARRAY['inline','pre-shipment','final'])[1 + floor(random()*3)::int],
    (ARRAY['Inspector A','Inspector B','Inspector C','QC Team Lead','External Auditor'])[1 + floor(random()*5)::int],
    po.ordered_at + INTERVAL '1 day' * (10 + floor(random()*30)::int),
    floor(po.quantity * 0.1)::int,
    floor(po.quantity * 0.1 * (0.85 + random()*0.14))::int,
    floor(po.quantity * 0.1 * random()*0.1)::int,
    CASE WHEN random() < 0.3 THEN
        (ARRAY['Stitching defect','Color mismatch','Measurement off','Fabric pull',
               'Button misalignment','Zipper fault','Print smear','Fabric hole'])[1 + floor(random()*8)::int]
    ELSE NULL END,
    (ARRAY[1.0, 1.5, 2.5, 4.0])[1 + floor(random()*4)::int],
    (ARRAY['pass','pass','pass','conditional_pass','fail'])[1 + floor(random()*5)::int],
    'Quality inspection completed per AQL standards.'
FROM gmt.production_orders po
WHERE po.status NOT IN ('planned','cutting');

-- Retail Stores (25)
INSERT INTO gmt.retail_stores (name, brand_id, type, city, state, country, opened_at, sqft, is_active)
SELECT
    (ARRAY['Downtown','Midtown','Uptown','Westside','Eastside','Mall','Plaza','Avenue',
           'Harbor','Gateway','Central','Market','Square','District','Boulevard'])[i] || ' Store',
    1 + floor(random()*8)::int,
    (ARRAY['flagship','flagship','outlet','department','online','pop_up'])[1 + floor(random()*6)::int],
    (ARRAY['New York','Los Angeles','Chicago','Houston','Miami','Seattle',
           'Boston','Denver','Austin','Las Vegas','Portland','Nashville',
           'Atlanta','San Francisco','Dallas'])[i],
    (ARRAY['NY','CA','IL','TX','FL','WA','MA','CO','TX','NV','OR','TN','GA','CA','TX'])[i],
    'USA',
    CURRENT_DATE - INTERVAL '1 day' * (365 + floor(random()*3650))::int,
    floor(1000 + random()*9000)::int,
    random() > 0.1
FROM generate_series(1, 15) i
UNION ALL
SELECT
    'Online Store ' || (i-15),
    1 + floor(random()*8)::int,
    'online',
    NULL, NULL, 'USA',
    CURRENT_DATE - INTERVAL '1 day' * (180 + floor(random()*1460))::int,
    NULL,
    TRUE
FROM generate_series(16, 25) i;

-- Sales (3000)
INSERT INTO gmt.sales (store_id, variant_id, quantity, unit_price, discount_pct, total, channel, sold_at, sale_season)
SELECT
    1 + floor(random()*25)::int,
    1 + floor(random()*320)::int,
    qty,
    up,
    disc,
    round((qty * up * (1 - disc/100))::numeric, 2),
    (ARRAY['in_store','in_store','online','online','wholesale','marketplace'])[1 + floor(random()*6)::int],
    NOW() - INTERVAL '1 day' * floor(random()*730)::int,
    (ARRAY['SS23','FW23','SS24','FW24','SS25'])[1 + floor(random()*5)::int]
FROM generate_series(1, 3000)
CROSS JOIN LATERAL (
    SELECT
        1 + floor(random()*5)::int       AS qty,
        round((20 + random()*380)::numeric, 2) AS up,
        round((random()*40)::numeric, 2)  AS disc
) sub;
