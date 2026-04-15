-- ================================================================
-- WEB ANALYTICS + USER BEHAVIOR SCHEMA  (schema: wa)
-- Tables: sites, campaigns, users, sessions, page_views,
--         events, conversions, ab_tests, ab_assignments
-- ================================================================

CREATE SCHEMA IF NOT EXISTS wa;

CREATE TABLE wa.sites (
    id         SERIAL PRIMARY KEY,
    domain     VARCHAR(100) NOT NULL,
    name       VARCHAR(100),
    industry   VARCHAR(50),
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE wa.campaigns (
    id         SERIAL PRIMARY KEY,
    site_id    INTEGER NOT NULL REFERENCES wa.sites(id),
    name       VARCHAR(100) NOT NULL,
    source     VARCHAR(50),   -- google, facebook, instagram, email, organic
    medium     VARCHAR(50),   -- cpc, social, email, organic, referral
    term       VARCHAR(100),  -- keyword for paid search
    content    VARCHAR(100),  -- ad variant label
    budget     NUMERIC(10,2),
    started_at TIMESTAMP,
    ended_at   TIMESTAMP
);

CREATE TABLE wa.users (
    id            SERIAL PRIMARY KEY,
    site_id       INTEGER NOT NULL REFERENCES wa.sites(id),
    anonymous_id  VARCHAR(100) NOT NULL,
    app_user_id   INTEGER,  -- NULL = still anonymous
    first_seen_at TIMESTAMP NOT NULL DEFAULT NOW(),
    last_seen_at  TIMESTAMP NOT NULL DEFAULT NOW(),
    country       VARCHAR(50),
    city          VARCHAR(100),
    device_type   VARCHAR(20) CHECK (device_type IN ('desktop','mobile','tablet')),
    os            VARCHAR(30),
    browser       VARCHAR(50),
    UNIQUE (site_id, anonymous_id)
);

CREATE TABLE wa.sessions (
    id            SERIAL PRIMARY KEY,
    user_id       INTEGER NOT NULL REFERENCES wa.users(id),
    site_id       INTEGER NOT NULL REFERENCES wa.sites(id),
    campaign_id   INTEGER REFERENCES wa.campaigns(id),
    started_at    TIMESTAMP NOT NULL,
    ended_at      TIMESTAMP,
    duration_sec  INTEGER,
    page_view_cnt INTEGER DEFAULT 0,
    is_bounce     BOOLEAN DEFAULT FALSE,
    referrer      VARCHAR(300),
    landing_page  VARCHAR(200),
    exit_page     VARCHAR(200)
);

CREATE TABLE wa.page_views (
    id               SERIAL PRIMARY KEY,
    session_id       INTEGER NOT NULL REFERENCES wa.sessions(id),
    page_url         VARCHAR(300) NOT NULL,
    page_title       VARCHAR(200),
    viewed_at        TIMESTAMP NOT NULL,
    time_on_page_sec INTEGER,
    scroll_depth_pct INTEGER CHECK (scroll_depth_pct BETWEEN 0 AND 100)
);

CREATE TABLE wa.events (
    id          SERIAL PRIMARY KEY,
    session_id  INTEGER NOT NULL REFERENCES wa.sessions(id),
    event_type  VARCHAR(50) NOT NULL,
    element     VARCHAR(100),
    page_url    VARCHAR(300),
    properties  JSONB,
    occurred_at TIMESTAMP NOT NULL
);

CREATE TABLE wa.conversions (
    id          SERIAL PRIMARY KEY,
    session_id  INTEGER NOT NULL REFERENCES wa.sessions(id),
    user_id     INTEGER REFERENCES wa.users(id),
    type        VARCHAR(50) CHECK (type IN ('signup','purchase','lead','subscription','add_to_cart','checkout_start')),
    value       NUMERIC(10,2),
    occurred_at TIMESTAMP NOT NULL
);

CREATE TABLE wa.ab_tests (
    id          SERIAL PRIMARY KEY,
    site_id     INTEGER NOT NULL REFERENCES wa.sites(id),
    name        VARCHAR(100) NOT NULL,
    description TEXT,
    hypothesis  TEXT,
    started_at  TIMESTAMP,
    ended_at    TIMESTAMP,
    status      VARCHAR(20) CHECK (status IN ('draft','running','paused','concluded')),
    winner      VARCHAR(20)
);

CREATE TABLE wa.ab_assignments (
    id          SERIAL PRIMARY KEY,
    test_id     INTEGER NOT NULL REFERENCES wa.ab_tests(id),
    user_id     INTEGER NOT NULL REFERENCES wa.users(id),
    variant     VARCHAR(20) NOT NULL,
    assigned_at TIMESTAMP DEFAULT NOW(),
    converted   BOOLEAN DEFAULT FALSE,
    revenue     NUMERIC(10,2),
    UNIQUE (test_id, user_id)
);

CREATE INDEX ON wa.sessions(user_id);
CREATE INDEX ON wa.sessions(started_at);
CREATE INDEX ON wa.sessions(campaign_id);
CREATE INDEX ON wa.page_views(session_id);
CREATE INDEX ON wa.page_views(viewed_at);
CREATE INDEX ON wa.events(session_id);
CREATE INDEX ON wa.events(event_type);
CREATE INDEX ON wa.conversions(user_id);
CREATE INDEX ON wa.conversions(type);

-- ----------------------------------------------------------------
-- SEED DATA
-- ----------------------------------------------------------------

INSERT INTO wa.sites (domain, name, industry) VALUES
('shop.example.com',    'ExampleShop',   'e-commerce'),
('saas.example.io',     'ExampleSaaS',   'software'),
('news.example.net',    'ExampleNews',   'media');

INSERT INTO wa.campaigns (site_id, name, source, medium, term, content, budget, started_at, ended_at)
SELECT
    1 + floor(random()*3)::int,
    (ARRAY['Spring Sale 2024','Black Friday','Brand Awareness','Retargeting Q1',
           'Email Welcome','Influencer Push','Google Search','Facebook Prospecting',
           'Instagram Stories','YouTube Pre-roll','Referral Program','Abandoned Cart',
           'Win-back Campaign','Loyalty Upsell','New User Promo'])[i],
    (ARRAY['google','facebook','instagram','email','organic','referral','youtube','tiktok'])[1 + floor(random()*8)::int],
    (ARRAY['cpc','social','email','organic','referral','video','affiliate'])[1 + floor(random()*7)::int],
    CASE WHEN random() > 0.5 THEN (ARRAY['buy online','best price','shop now','free shipping','sale'])[1 + floor(random()*5)::int] ELSE NULL END,
    (ARRAY['banner_v1','banner_v2','text_ad','video_30s','carousel'])[1 + floor(random()*5)::int],
    round((500 + random() * 9500)::numeric, 2),
    NOW() - INTERVAL '1 day' * (60 + floor(random()*300)::int),
    CASE WHEN random() > 0.4 THEN NOW() - INTERVAL '1 day' * floor(random()*30)::int ELSE NULL END
FROM generate_series(1, 15) i;

-- Users (600)
INSERT INTO wa.users (site_id, anonymous_id, app_user_id, first_seen_at, last_seen_at, country, city, device_type, os, browser)
SELECT
    1 + floor(random()*3)::int,
    'anon-' || i || '-' || floor(random()*999999)::int,
    CASE WHEN random() > 0.45 THEN 10000 + i ELSE NULL END,
    first_seen,
    first_seen + INTERVAL '1 day' * floor(random()*90)::int,
    (ARRAY['USA','USA','USA','Canada','UK','Germany','France','Australia','Brazil','India','Japan','Mexico'])[1 + floor(random()*12)::int],
    (ARRAY['New York','Los Angeles','Chicago','Houston','London','Toronto','Berlin','Paris','Sydney','Mumbai'])[1 + floor(random()*10)::int],
    (ARRAY['desktop','desktop','mobile','mobile','mobile','tablet'])[1 + floor(random()*6)::int],
    (ARRAY['Windows','macOS','iOS','Android','Linux'])[1 + floor(random()*5)::int],
    (ARRAY['Chrome','Chrome','Safari','Firefox','Edge','Samsung Internet'])[1 + floor(random()*6)::int]
FROM generate_series(1, 600) i
CROSS JOIN LATERAL (SELECT NOW() - INTERVAL '1 day' * floor(random()*365)::int AS first_seen) fs;

-- Sessions (2500)
INSERT INTO wa.sessions (user_id, site_id, campaign_id, started_at, ended_at, duration_sec, page_view_cnt, is_bounce, referrer, landing_page, exit_page)
SELECT
    1 + floor(random()*600)::int,
    1 + floor(random()*3)::int,
    CASE WHEN random() < 0.35 THEN 1 + floor(random()*15)::int ELSE NULL END,
    started,
    started + INTERVAL '1 second' * dur,
    dur,
    pv_cnt,
    pv_cnt = 1,
    CASE WHEN random() > 0.4 THEN
        (ARRAY['https://google.com','https://facebook.com','https://instagram.com',
               'direct','https://twitter.com','https://reddit.com','https://bing.com'])[1 + floor(random()*7)::int]
    ELSE 'direct' END,
    (ARRAY['/','/','/products','/blog','/pricing','/about','/signup','/sale'])[1 + floor(random()*8)::int],
    (ARRAY['/','/','/products','/cart','/checkout','/blog','/contact','/pricing'])[1 + floor(random()*8)::int]
FROM generate_series(1, 2500)
CROSS JOIN LATERAL (
    SELECT
        NOW() - INTERVAL '1 day' * floor(random()*365)::int + INTERVAL '1 hour' * floor(random()*16)::int AS started,
        floor(10 + random()*1200)::int AS dur,
        (1 + floor(random()*8))::int AS pv_cnt
) sub;

-- Page Views (~10k)
INSERT INTO wa.page_views (session_id, page_url, page_title, viewed_at, time_on_page_sec, scroll_depth_pct)
SELECT
    s.id,
    (ARRAY['/','/','/products','/products/1','/products/2','/products/3',
           '/cart','/checkout','/blog','/blog/post-1','/blog/post-2',
           '/pricing','/about','/contact','/signup','/login','/account'])[1 + floor(random()*17)::int],
    (ARRAY['Home','Shop','Product Detail','Cart','Checkout','Blog','Pricing','About Us','Contact','Sign Up'])[1 + floor(random()*10)::int],
    s.started_at + INTERVAL '1 second' * floor(random() * GREATEST(s.duration_sec, 10))::int,
    floor(5 + random()*300)::int,
    10 + floor(random()*91)::int
FROM wa.sessions s
JOIN generate_series(1, 4) ON random() < 0.85;

-- Events (~5k)
INSERT INTO wa.events (session_id, event_type, element, page_url, properties, occurred_at)
SELECT
    s.id,
    ev.etype,
    ev.elem,
    (ARRAY['/','/','/products','/cart','/checkout','/signup'])[1 + floor(random()*6)::int],
    ev.props::jsonb,
    s.started_at + INTERVAL '1 second' * floor(random() * GREATEST(s.duration_sec, 5))::int
FROM wa.sessions s
CROSS JOIN LATERAL (
    SELECT
        (ARRAY['click','scroll','form_submit','add_to_cart','remove_from_cart',
               'video_play','search','filter_apply','coupon_apply','wishlist_add'])[1 + floor(random()*10)::int] AS etype,
        (ARRAY['buy-now-btn','nav-link','search-box','filter-dropdown','add-cart-btn',
               'checkout-btn','promo-banner','footer-link','product-image','review-section'])[1 + floor(random()*10)::int] AS elem,
        '{"value":' || round((random()*200)::numeric,2) || ',"position":' || floor(random()*10)::int || '}' AS props
) ev
WHERE random() < 0.7;

-- Conversions (~400)
INSERT INTO wa.conversions (session_id, user_id, type, value, occurred_at)
SELECT
    s.id,
    s.user_id,
    (ARRAY['add_to_cart','add_to_cart','checkout_start','purchase','signup','lead','subscription'])[1 + floor(random()*7)::int],
    CASE WHEN random() > 0.3 THEN round((10 + random()*500)::numeric, 2) ELSE NULL END,
    s.started_at + INTERVAL '1 second' * floor(random() * GREATEST(s.duration_sec, 5))::int
FROM wa.sessions s
WHERE random() < 0.16;

-- A/B Tests
INSERT INTO wa.ab_tests (site_id, name, description, hypothesis, started_at, ended_at, status, winner) VALUES
(1, 'Checkout Button Color',   'Test green vs blue CTA',    'Green button will increase checkout rate by 5%',    NOW()-INTERVAL '90 days',  NOW()-INTERVAL '30 days',  'concluded', 'variant_a'),
(1, 'Homepage Hero Layout',    'Single vs split hero image','Split layout will reduce bounce rate',               NOW()-INTERVAL '60 days',  NULL,                      'running',   NULL),
(2, 'Pricing Page Copy',       'Value vs feature framing',  'Value framing will increase trial signups by 8%',   NOW()-INTERVAL '45 days',  NOW()-INTERVAL '5 days',   'concluded', 'variant_b'),
(2, 'Onboarding Flow Length',  '3-step vs 5-step onboard', 'Shorter onboarding increases activation rate',      NOW()-INTERVAL '30 days',  NULL,                      'running',   NULL),
(3, 'Article Recommendation',  'Sidebar vs inline recs',   'Inline recs will increase pages per session',       NOW()-INTERVAL '120 days', NOW()-INTERVAL '60 days',  'concluded', 'control');

-- A/B Assignments
INSERT INTO wa.ab_assignments (test_id, user_id, variant, assigned_at, converted, revenue)
SELECT DISTINCT ON (t.id, u.id)
    t.id,
    u.id,
    (ARRAY['control','variant_a','variant_b'])[1 + floor(random()*3)::int],
    t.started_at + INTERVAL '1 hour' * floor(random()*100)::int,
    random() > 0.7,
    CASE WHEN random() > 0.7 THEN round((20 + random()*200)::numeric, 2) ELSE NULL END
FROM wa.ab_tests t
CROSS JOIN (SELECT id FROM wa.users ORDER BY random() LIMIT 400) u
WHERE random() < 0.6;
