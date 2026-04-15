-- ================================================================
-- E-COMMERCE SCHEMA  (schema: ecom)
-- Tables: categories, customers, addresses, products,
--         product_variants, coupons, orders, order_items,
--         payments, reviews, returns
-- ================================================================

CREATE SCHEMA IF NOT EXISTS ecom;

CREATE TABLE ecom.categories (
    id        SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    slug      VARCHAR(100) UNIQUE NOT NULL,
    parent_id INTEGER REFERENCES ecom.categories(id)
);

CREATE TABLE ecom.customers (
    id            SERIAL PRIMARY KEY,
    email         VARCHAR(150) UNIQUE NOT NULL,
    full_name     VARCHAR(100) NOT NULL,
    phone         VARCHAR(20),
    date_of_birth DATE,
    gender        CHAR(1) CHECK (gender IN ('M','F','O')),
    tier          VARCHAR(20) DEFAULT 'standard'
                    CHECK (tier IN ('standard','silver','gold','platinum')),
    created_at    TIMESTAMP DEFAULT NOW(),
    last_login_at TIMESTAMP,
    is_active     BOOLEAN DEFAULT TRUE
);

CREATE TABLE ecom.addresses (
    id          SERIAL PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES ecom.customers(id) ON DELETE CASCADE,
    label       VARCHAR(10) DEFAULT 'home',
    street      VARCHAR(200) NOT NULL,
    city        VARCHAR(100) NOT NULL,
    state       VARCHAR(50),
    country     VARCHAR(50) NOT NULL DEFAULT 'USA',
    zip         VARCHAR(20),
    is_default  BOOLEAN DEFAULT TRUE
);

CREATE TABLE ecom.products (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(200) NOT NULL,
    description TEXT,
    category_id INTEGER REFERENCES ecom.categories(id),
    brand       VARCHAR(100),
    base_price  NUMERIC(10,2) NOT NULL CHECK (base_price >= 0),
    created_at  TIMESTAMP DEFAULT NOW(),
    is_active   BOOLEAN DEFAULT TRUE
);

CREATE TABLE ecom.product_variants (
    id             SERIAL PRIMARY KEY,
    product_id     INTEGER NOT NULL REFERENCES ecom.products(id) ON DELETE CASCADE,
    sku            VARCHAR(100) UNIQUE NOT NULL,
    size           VARCHAR(20),
    color          VARCHAR(50),
    price_modifier NUMERIC(10,2) DEFAULT 0,
    stock_qty      INTEGER NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),
    weight_kg      NUMERIC(6,3)
);

CREATE TABLE ecom.coupons (
    id             SERIAL PRIMARY KEY,
    code           VARCHAR(50) UNIQUE NOT NULL,
    discount_type  VARCHAR(10) NOT NULL CHECK (discount_type IN ('percent','fixed')),
    discount_value NUMERIC(10,2) NOT NULL,
    min_order      NUMERIC(10,2) DEFAULT 0,
    usage_limit    INTEGER,
    used_count     INTEGER DEFAULT 0,
    expires_at     TIMESTAMP
);

CREATE TABLE ecom.orders (
    id                  SERIAL PRIMARY KEY,
    customer_id         INTEGER NOT NULL REFERENCES ecom.customers(id),
    status              VARCHAR(20) NOT NULL DEFAULT 'pending'
                            CHECK (status IN ('pending','confirmed','processing',
                                              'shipped','delivered','cancelled','refunded')),
    coupon_id           INTEGER REFERENCES ecom.coupons(id),
    shipping_address_id INTEGER REFERENCES ecom.addresses(id),
    subtotal            NUMERIC(10,2) NOT NULL DEFAULT 0,
    discount_amount     NUMERIC(10,2) DEFAULT 0,
    shipping_fee        NUMERIC(10,2) DEFAULT 0,
    tax_amount          NUMERIC(10,2) DEFAULT 0,
    total               NUMERIC(10,2) NOT NULL DEFAULT 0,
    ordered_at          TIMESTAMP NOT NULL DEFAULT NOW(),
    shipped_at          TIMESTAMP,
    delivered_at        TIMESTAMP
);

CREATE TABLE ecom.order_items (
    id                 SERIAL PRIMARY KEY,
    order_id           INTEGER NOT NULL REFERENCES ecom.orders(id) ON DELETE CASCADE,
    product_variant_id INTEGER NOT NULL REFERENCES ecom.product_variants(id),
    quantity           INTEGER NOT NULL CHECK (quantity > 0),
    unit_price         NUMERIC(10,2) NOT NULL,
    line_total         NUMERIC(10,2) NOT NULL
);

CREATE TABLE ecom.payments (
    id             SERIAL PRIMARY KEY,
    order_id       INTEGER NOT NULL REFERENCES ecom.orders(id),
    method         VARCHAR(30) NOT NULL
                     CHECK (method IN ('credit_card','debit_card','paypal','crypto','bank_transfer')),
    status         VARCHAR(20) NOT NULL
                     CHECK (status IN ('pending','completed','failed','refunded')),
    amount         NUMERIC(10,2) NOT NULL,
    transaction_id VARCHAR(100) UNIQUE,
    paid_at        TIMESTAMP
);

CREATE TABLE ecom.reviews (
    id                   SERIAL PRIMARY KEY,
    product_id           INTEGER NOT NULL REFERENCES ecom.products(id),
    customer_id          INTEGER NOT NULL REFERENCES ecom.customers(id),
    rating               SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    title                VARCHAR(200),
    body                 TEXT,
    is_verified_purchase BOOLEAN DEFAULT FALSE,
    helpful_votes        INTEGER DEFAULT 0,
    created_at           TIMESTAMP DEFAULT NOW(),
    UNIQUE (product_id, customer_id)
);

CREATE TABLE ecom.returns (
    id            SERIAL PRIMARY KEY,
    order_item_id INTEGER NOT NULL REFERENCES ecom.order_items(id),
    reason        VARCHAR(30) CHECK (reason IN ('defective','wrong_item','changed_mind','damaged','other')),
    status        VARCHAR(20) DEFAULT 'requested'
                    CHECK (status IN ('requested','approved','received','refunded','rejected')),
    requested_at  TIMESTAMP DEFAULT NOW(),
    resolved_at   TIMESTAMP
);

CREATE INDEX ON ecom.orders(customer_id);
CREATE INDEX ON ecom.orders(status);
CREATE INDEX ON ecom.orders(ordered_at);
CREATE INDEX ON ecom.order_items(order_id);
CREATE INDEX ON ecom.order_items(product_variant_id);
CREATE INDEX ON ecom.product_variants(product_id);
CREATE INDEX ON ecom.reviews(product_id);

-- ----------------------------------------------------------------
-- SEED DATA
-- ----------------------------------------------------------------

-- Parent categories
INSERT INTO ecom.categories (name, slug, parent_id) VALUES
('Electronics',   'electronics',  NULL),
('Clothing',      'clothing',     NULL),
('Home & Garden', 'home-garden',  NULL),
('Sports',        'sports',       NULL),
('Books',         'books',        NULL);

-- Sub-categories
INSERT INTO ecom.categories (name, slug, parent_id) VALUES
('Phones',        'phones',       1),
('Laptops',       'laptops',      1),
('Headphones',    'headphones',   1),
('Cameras',       'cameras',      1),
('Men''s Wear',   'mens-wear',    2),
('Women''s Wear', 'womens-wear',  2),
('Kitchen',       'kitchen',      3),
('Furniture',     'furniture',    3),
('Fitness',       'fitness',      4),
('Outdoors',      'outdoors',     4),
('Fiction',       'fiction',      5),
('Non-Fiction',   'non-fiction',  5);

-- Customers (300)
INSERT INTO ecom.customers (email, full_name, phone, date_of_birth, gender, tier, created_at, last_login_at, is_active)
SELECT
    'user' || i || '@' || (ARRAY['gmail.com','yahoo.com','outlook.com','hotmail.com','icloud.com'])[1 + floor(random()*5)::int],
    (ARRAY['James','Mary','John','Patricia','Robert','Jennifer','Michael','Linda',
           'William','Barbara','David','Susan','Richard','Jessica','Joseph','Sarah',
           'Thomas','Karen','Charles','Lisa','Christopher','Nancy','Daniel','Betty',
           'Matthew','Margaret','Anthony','Sandra','Donald','Ashley'])[1 + floor(random()*30)::int]
    || ' ' ||
    (ARRAY['Smith','Johnson','Williams','Brown','Jones','Garcia','Miller','Davis',
           'Wilson','Taylor','Anderson','Thomas','Jackson','White','Harris','Martin',
           'Thompson','Young','Walker','Robinson','Lewis','Hall','Allen','King',
           'Wright','Scott','Torres','Nguyen','Hill','Flores'])[1 + floor(random()*30)::int],
    '+1' || (2000000000 + floor(random()*799999999))::bigint,
    CURRENT_DATE - INTERVAL '1 day' * (6570 + floor(random() * 16425))::int,
    (ARRAY['M','F','O'])[1 + floor(random()*3)::int],
    (ARRAY['standard','standard','standard','standard','silver','silver','gold','platinum'])[1 + floor(random()*8)::int],
    NOW() - INTERVAL '1 day' * floor(random() * 730)::int,
    NOW() - INTERVAL '1 day' * floor(random() * 60)::int,
    random() > 0.08
FROM generate_series(1, 300) i;

-- Addresses (one per customer)
INSERT INTO ecom.addresses (customer_id, label, street, city, state, country, zip, is_default)
SELECT
    i,
    (ARRAY['home','work','other'])[1 + floor(random()*3)::int],
    floor(random()*9999+1)::int || ' ' ||
        (ARRAY['Main','Oak','Maple','Cedar','Pine','Elm','Washington','Park','Lake','Hill'])[1 + floor(random()*10)::int]
        || ' ' ||
        (ARRAY['St','Ave','Blvd','Dr','Ln','Rd','Way','Ct','Pl'])[1 + floor(random()*9)::int],
    (ARRAY['New York','Los Angeles','Chicago','Houston','Phoenix','Philadelphia',
           'San Antonio','San Diego','Dallas','San Jose','Austin','Jacksonville',
           'Denver','Columbus','Charlotte','Seattle','Nashville','Boston','Portland','Miami'])[1 + floor(random()*20)::int],
    (ARRAY['NY','CA','IL','TX','AZ','PA','TX','CA','TX','CA','TX','FL','CO','OH','NC','WA','TN','MA','OR','FL'])[1 + floor(random()*20)::int],
    'USA',
    floor(random()*89999+10000)::int::text,
    TRUE
FROM generate_series(1, 300) i;

-- Products
INSERT INTO ecom.products (name, description, category_id, brand, base_price, created_at, is_active)
VALUES
('iPhone 15 Pro',           'Latest Apple flagship',           6,  'Apple',         999.99, NOW()-INTERVAL '400 days', TRUE),
('Samsung Galaxy S24',      'Android powerhouse',              6,  'Samsung',        849.99, NOW()-INTERVAL '380 days', TRUE),
('Google Pixel 8',          'Pure Android experience',         6,  'Google',         699.99, NOW()-INTERVAL '360 days', TRUE),
('OnePlus 12',              'Speed and value',                 6,  'OnePlus',        549.99, NOW()-INTERVAL '300 days', TRUE),
('Motorola Edge 40',        'Mid-range champion',              6,  'Motorola',       399.99, NOW()-INTERVAL '200 days', TRUE),
('MacBook Pro 14"',         'Pro-grade laptop',                7,  'Apple',         1999.99, NOW()-INTERVAL '450 days', TRUE),
('Dell XPS 15',             'Premium Windows laptop',          7,  'Dell',          1499.99, NOW()-INTERVAL '430 days', TRUE),
('ThinkPad X1 Carbon',      'Business ultrabook',              7,  'Lenovo',        1399.99, NOW()-INTERVAL '410 days', TRUE),
('HP Spectre x360',         '2-in-1 premium laptop',           7,  'HP',            1299.99, NOW()-INTERVAL '390 days', TRUE),
('ASUS ROG Zephyrus',       'Gaming laptop',                   7,  'ASUS',          1799.99, NOW()-INTERVAL '300 days', TRUE),
('Sony WH-1000XM5',         'Industry-best ANC headphones',    8,  'Sony',           349.99, NOW()-INTERVAL '500 days', TRUE),
('AirPods Pro 2',           'Apple wireless earbuds',          8,  'Apple',          249.99, NOW()-INTERVAL '480 days', TRUE),
('Bose QuietComfort 45',    'Premium noise cancelling',        8,  'Bose',           329.99, NOW()-INTERVAL '460 days', TRUE),
('Sony A7 IV',              'Full-frame mirrorless',           9,  'Sony',          2499.99, NOW()-INTERVAL '600 days', TRUE),
('Canon EOS R6 Mark II',    'Pro video & photo hybrid',        9,  'Canon',         2499.99, NOW()-INTERVAL '580 days', TRUE),
('Men''s Slim Jeans',       'Classic slim fit denim',         10,  'Levi''s',         59.99, NOW()-INTERVAL '700 days', TRUE),
('Men''s Oxford Shirt',     'Formal cotton shirt',            10,  'Ralph Lauren',    79.99, NOW()-INTERVAL '680 days', TRUE),
('Men''s Chinos',           'Versatile casual trousers',      10,  'Dockers',         49.99, NOW()-INTERVAL '660 days', TRUE),
('Men''s Running Shoes',    'Lightweight performance',         10,  'Nike',           119.99, NOW()-INTERVAL '640 days', TRUE),
('Men''s Puffer Jacket',    'Warm winter jacket',             10,  'North Face',     199.99, NOW()-INTERVAL '620 days', TRUE),
('Women''s Floral Dress',   'Summer casual dress',            11,  'Zara',            89.99, NOW()-INTERVAL '700 days', TRUE),
('Women''s Blazer',         'Tailored professional blazer',   11,  'H&M',             79.99, NOW()-INTERVAL '680 days', TRUE),
('Women''s Sneakers',       'Casual everyday sneaker',        11,  'Adidas',          99.99, NOW()-INTERVAL '660 days', TRUE),
('Yoga Pants',              'High-waist moisture wicking',    11,  'Lululemon',        98.00, NOW()-INTERVAL '640 days', TRUE),
('Instant Pot 8qt',         'Multi-use pressure cooker',      12,  'Instant Pot',     99.99, NOW()-INTERVAL '800 days', TRUE),
('Air Fryer XL 5.8qt',      'Rapid hot air technology',       12,  'Ninja',          129.99, NOW()-INTERVAL '750 days', TRUE),
('Blender Pro 750W',        'Professional grade blender',     12,  'Vitamix',        449.99, NOW()-INTERVAL '700 days', TRUE),
('Coffee Maker Pro',        'Thermal carafe 12-cup',          12,  'Breville',       299.99, NOW()-INTERVAL '650 days', TRUE),
('Standing Desk 60"',       'Electric height adjustable',     13,  'Uplift',         649.99, NOW()-INTERVAL '600 days', TRUE),
('Ergonomic Office Chair',  'Lumbar support mesh chair',      13,  'Herman Miller', 1499.99, NOW()-INTERVAL '580 days', TRUE),
('5-Shelf Bookcase',        'Solid wood bookcase',            13,  'IKEA',           149.99, NOW()-INTERVAL '560 days', TRUE),
('Premium Yoga Mat',        '6mm non-slip surface',           14,  'Manduka',         88.00, NOW()-INTERVAL '800 days', TRUE),
('Adjustable Dumbbells',    'Space-saving 5-52.5lb set',      14,  'Bowflex',        349.99, NOW()-INTERVAL '750 days', TRUE),
('Treadmill T10',           'Folding home treadmill',         14,  'NordicTrack',   1299.99, NOW()-INTERVAL '700 days', TRUE),
('Foam Roller 18"',         'Deep tissue recovery',           14,  'TriggerPoint',    34.99, NOW()-INTERVAL '650 days', TRUE),
('4-Person Camping Tent',   'Waterproof backpacking tent',    15,  'REI',            299.99, NOW()-INTERVAL '900 days', TRUE),
('Hiking Backpack 65L',     'Ergonomic trail pack',           15,  'Osprey',         199.99, NOW()-INTERVAL '880 days', TRUE),
('20° Sleeping Bag',        'Down insulation mummy bag',      15,  'Marmot',         149.99, NOW()-INTERVAL '860 days', TRUE),
('Insulated Water Bottle',  '32oz stainless steel',           15,  'Hydro Flask',     44.99, NOW()-INTERVAL '840 days', TRUE),
('Atomic Habits',           'Build good habits',              17,  'Avery',           16.99, NOW()-INTERVAL '1000 days', TRUE),
('Deep Work',               'Distraction-free productivity',  17,  'Grand Central',   14.99, NOW()-INTERVAL '980 days', TRUE),
('The Great Gatsby',        'Classic American novel',         16,  'Scribner',        12.99, NOW()-INTERVAL '1500 days', TRUE),
('Dune',                    'Epic science fiction',           16,  'Chilton Books',   14.99, NOW()-INTERVAL '1400 days', TRUE),
('1984',                    'Dystopian classic',              16,  'Secker',          11.99, NOW()-INTERVAL '1300 days', TRUE);

-- Product Variants (3 per product: S/M/L sizes with different colors)
INSERT INTO ecom.product_variants (product_id, sku, size, color, price_modifier, stock_qty, weight_kg)
SELECT
    p.id,
    'SKU-' || p.id || '-' || v.sz || '-' || v.cl,
    v.size_label,
    v.color_label,
    round((random() * 60 - 10)::numeric, 2),
    floor(random() * 200)::int,
    round((0.2 + random() * 4)::numeric, 3)
FROM ecom.products p
CROSS JOIN (VALUES
    ('S', 'BLK', 'S / Small',  'Black'),
    ('M', 'WHT', 'M / Medium', 'White'),
    ('L', 'NVY', 'L / Large',  'Navy Blue')
) AS v(sz, cl, size_label, color_label);

-- Coupons
INSERT INTO ecom.coupons (code, discount_type, discount_value, min_order, usage_limit, used_count, expires_at) VALUES
('SAVE10',    'percent', 10,   50,   1000, 342, NOW() + INTERVAL '30 days'),
('SAVE20',    'percent', 20,  100,    500, 198, NOW() + INTERVAL '60 days'),
('FLAT15',    'fixed',   15,   75,   NULL, 567, NOW() + INTERVAL '15 days'),
('FLAT50',    'fixed',   50,  200,    200,  89, NOW() + INTERVAL '45 days'),
('NEWUSER25', 'percent', 25,    0,      1,   0, NOW() + INTERVAL '90 days'),
('HOLIDAY30', 'percent', 30,  150,    300, 300, NOW() - INTERVAL '10 days'),
('WELCOME5',  'fixed',    5,    0,   NULL,1200, NOW() + INTERVAL '120 days'),
('VIP40',     'percent', 40,  300,    100,  45, NOW() + INTERVAL '30 days');

-- Orders (1000)
INSERT INTO ecom.orders (customer_id, status, coupon_id, shipping_address_id,
                         subtotal, discount_amount, shipping_fee, tax_amount, total,
                         ordered_at, shipped_at, delivered_at)
SELECT
    1 + floor(random() * 300)::int,
    stat,
    CASE WHEN random() < 0.2 THEN 1 + floor(random() * 8)::int ELSE NULL END,
    1 + floor(random() * 300)::int,
    subtotal,
    CASE WHEN random() < 0.2 THEN round((subtotal * 0.1)::numeric,2) ELSE 0 END,
    CASE WHEN subtotal > 100 THEN 0 ELSE 9.99 END,
    round((subtotal * 0.08)::numeric, 2),
    round((subtotal * 1.08 + CASE WHEN subtotal > 100 THEN 0 ELSE 9.99 END)::numeric, 2),
    ordered_at,
    CASE WHEN stat NOT IN ('pending','cancelled') AND random() < 0.85
         THEN ordered_at + INTERVAL '1 day' * (1 + floor(random()*3)::int) ELSE NULL END,
    CASE WHEN stat = 'delivered'
         THEN ordered_at + INTERVAL '1 day' * (3 + floor(random()*7)::int) ELSE NULL END
FROM (
    SELECT
        round((30 + random() * 1200)::numeric, 2) AS subtotal,
        NOW() - INTERVAL '1 day' * floor(random() * 730)::int AS ordered_at,
        (ARRAY['pending','confirmed','processing','shipped',
               'delivered','delivered','delivered','cancelled','refunded'])[1 + floor(random()*9)::int] AS stat
    FROM generate_series(1, 1000)
) sub;

-- Order Items (~2 per order)
INSERT INTO ecom.order_items (order_id, product_variant_id, quantity, unit_price, line_total)
SELECT
    o.id,
    1 + floor(random() * 132)::int,  -- 44 products × 3 variants
    1 + floor(random() * 3)::int     AS qty,
    round((10 + random() * 800)::numeric, 2) AS up,
    round(((1 + floor(random() * 3)) * (10 + random() * 800))::numeric, 2)
FROM ecom.orders o
UNION ALL
SELECT
    o.id,
    1 + floor(random() * 132)::int,
    1 + floor(random() * 3)::int,
    round((10 + random() * 800)::numeric, 2),
    round(((1 + floor(random() * 3)) * (10 + random() * 800))::numeric, 2)
FROM ecom.orders o
WHERE random() < 0.7;

-- Payments (one per order)
INSERT INTO ecom.payments (order_id, method, status, amount, transaction_id, paid_at)
SELECT
    o.id,
    (ARRAY['credit_card','credit_card','debit_card','paypal','bank_transfer'])[1 + floor(random()*5)::int],
    CASE o.status
        WHEN 'pending'   THEN 'pending'
        WHEN 'cancelled' THEN 'failed'
        WHEN 'refunded'  THEN 'refunded'
        ELSE 'completed'
    END,
    o.total,
    'TXN' || lpad(o.id::text, 7, '0') || floor(random()*9999)::int,
    CASE WHEN o.status NOT IN ('pending') THEN o.ordered_at + INTERVAL '30 minutes' * floor(random()*4)::int ELSE NULL END
FROM ecom.orders o;

-- Reviews
INSERT INTO ecom.reviews (product_id, customer_id, rating, title, body, is_verified_purchase, helpful_votes, created_at)
SELECT DISTINCT ON (p_id, c_id)
    p_id, c_id,
    1 + floor(random() * 5)::int,
    (ARRAY['Great product!','Highly recommend','Good value for money','Disappointed',
           'Excellent quality','Not what I expected','Perfect!','Could be better',
           'Amazing purchase','Would buy again'])[1 + floor(random()*10)::int],
    'This product is ' ||
    (ARRAY['fantastic','decent','okay','terrible','incredible','average'])[1 + floor(random()*6)::int] ||
    '. I would ' ||
    (ARRAY['definitely','probably','not','never'])[1 + floor(random()*4)::int] ||
    ' buy it again.',
    random() > 0.3,
    floor(random() * 80)::int,
    NOW() - INTERVAL '1 day' * floor(random() * 180)::int
FROM (
    SELECT 1 + floor(random() * 44)::int AS p_id, 1 + floor(random() * 300)::int AS c_id
    FROM generate_series(1, 400)
) sub;

-- Returns (~5% of order items)
INSERT INTO ecom.returns (order_item_id, reason, status, requested_at, resolved_at)
SELECT
    oi.id,
    (ARRAY['defective','wrong_item','changed_mind','damaged','other'])[1 + floor(random()*5)::int],
    (ARRAY['requested','approved','received','refunded','rejected'])[1 + floor(random()*5)::int],
    NOW() - INTERVAL '1 day' * floor(random() * 90)::int,
    CASE WHEN random() > 0.35 THEN NOW() - INTERVAL '1 day' * floor(random() * 20)::int ELSE NULL END
FROM ecom.order_items oi
WHERE random() < 0.05;
