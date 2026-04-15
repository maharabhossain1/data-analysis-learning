-- ================================================================
-- FINANCIAL ANALYTICS SCHEMA  (schema: fin)
-- Tables: banks, branches, clients, accounts, transactions,
--         loan_products, loans, loan_payments,
--         credit_cards, card_transactions,
--         investment_portfolios, securities, trades,
--         financial_advisors, advisory_relationships,
--         budgets, budget_categories
-- ================================================================

CREATE SCHEMA IF NOT EXISTS fin;

-- ─────────────────────────────────────────
-- INSTITUTIONS
-- ─────────────────────────────────────────

CREATE TABLE fin.banks (
    id         SERIAL PRIMARY KEY,
    name       VARCHAR(150) NOT NULL,
    code       VARCHAR(20) UNIQUE NOT NULL,
    country    VARCHAR(50) NOT NULL DEFAULT 'USA',
    founded    INTEGER,
    type       VARCHAR(20) CHECK (type IN ('retail','investment','credit_union','online','cooperative'))
);

CREATE TABLE fin.branches (
    id         SERIAL PRIMARY KEY,
    bank_id    INTEGER NOT NULL REFERENCES fin.banks(id),
    name       VARCHAR(150) NOT NULL,
    city       VARCHAR(100),
    state      VARCHAR(50),
    is_active  BOOLEAN DEFAULT TRUE
);

-- ─────────────────────────────────────────
-- CLIENTS
-- ─────────────────────────────────────────

CREATE TABLE fin.clients (
    id              SERIAL PRIMARY KEY,
    full_name       VARCHAR(150) NOT NULL,
    email           VARCHAR(150) UNIQUE NOT NULL,
    phone           VARCHAR(20),
    date_of_birth   DATE,
    gender          CHAR(1) CHECK (gender IN ('M','F','O')),
    ssn_last4       CHAR(4),
    employment      VARCHAR(20) CHECK (employment IN ('employed','self_employed','retired','student','unemployed')),
    annual_income   NUMERIC(14,2),
    credit_score    INTEGER CHECK (credit_score BETWEEN 300 AND 850),
    risk_profile    VARCHAR(10) CHECK (risk_profile IN ('conservative','moderate','aggressive')),
    kyc_verified    BOOLEAN DEFAULT FALSE,
    joined_at       TIMESTAMP DEFAULT NOW(),
    branch_id       INTEGER REFERENCES fin.branches(id)
);

-- ─────────────────────────────────────────
-- ACCOUNTS
-- ─────────────────────────────────────────

CREATE TABLE fin.accounts (
    id              SERIAL PRIMARY KEY,
    account_number  VARCHAR(20) UNIQUE NOT NULL,
    client_id       INTEGER NOT NULL REFERENCES fin.clients(id),
    branch_id       INTEGER REFERENCES fin.branches(id),
    type            VARCHAR(20) NOT NULL CHECK (type IN ('checking','savings','money_market','cd','ira','brokerage')),
    currency        CHAR(3) NOT NULL DEFAULT 'USD',
    balance         NUMERIC(16,2) NOT NULL DEFAULT 0 CHECK (balance >= -10000),
    interest_rate   NUMERIC(6,4) DEFAULT 0,
    opened_at       DATE NOT NULL DEFAULT CURRENT_DATE,
    closed_at       DATE,
    status          VARCHAR(10) DEFAULT 'active' CHECK (status IN ('active','frozen','closed','dormant'))
);

-- ─────────────────────────────────────────
-- TRANSACTIONS
-- ─────────────────────────────────────────

CREATE TABLE fin.transaction_categories (
    id        SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    type      VARCHAR(10) CHECK (type IN ('income','expense','transfer','fee')),
    parent_id INTEGER REFERENCES fin.transaction_categories(id)
);

CREATE TABLE fin.transactions (
    id              SERIAL PRIMARY KEY,
    account_id      INTEGER NOT NULL REFERENCES fin.accounts(id),
    category_id     INTEGER REFERENCES fin.transaction_categories(id),
    amount          NUMERIC(14,2) NOT NULL,           -- positive = credit, negative = debit
    direction       CHAR(1) NOT NULL CHECK (direction IN ('C','D')),  -- Credit / Debit
    description     VARCHAR(255),
    merchant        VARCHAR(150),
    channel         VARCHAR(20) CHECK (channel IN ('atm','branch','online','mobile','pos','wire','ach')),
    ref_number      VARCHAR(50) UNIQUE,
    balance_after   NUMERIC(16,2),
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    posted_at       TIMESTAMP,
    is_flagged      BOOLEAN DEFAULT FALSE
);

-- ─────────────────────────────────────────
-- LOANS
-- ─────────────────────────────────────────

CREATE TABLE fin.loan_products (
    id                  SERIAL PRIMARY KEY,
    name                VARCHAR(100) NOT NULL,
    type                VARCHAR(20) CHECK (type IN ('personal','mortgage','auto','student','business','heloc')),
    min_amount          NUMERIC(14,2),
    max_amount          NUMERIC(14,2),
    min_term_months     INTEGER,
    max_term_months     INTEGER,
    base_rate           NUMERIC(6,4) NOT NULL,
    origination_fee_pct NUMERIC(5,4) DEFAULT 0
);

CREATE TABLE fin.loans (
    id                  SERIAL PRIMARY KEY,
    client_id           INTEGER NOT NULL REFERENCES fin.clients(id),
    product_id          INTEGER NOT NULL REFERENCES fin.loan_products(id),
    account_id          INTEGER REFERENCES fin.accounts(id),
    principal           NUMERIC(14,2) NOT NULL,
    interest_rate       NUMERIC(6,4) NOT NULL,
    term_months         INTEGER NOT NULL,
    monthly_payment     NUMERIC(10,2) NOT NULL,
    disbursed_at        DATE,
    maturity_date       DATE,
    status              VARCHAR(15) DEFAULT 'active'
                            CHECK (status IN ('pending','active','paid_off','defaulted','written_off')),
    outstanding_balance NUMERIC(14,2),
    days_past_due       INTEGER DEFAULT 0,
    collateral          VARCHAR(200)
);

CREATE TABLE fin.loan_payments (
    id              SERIAL PRIMARY KEY,
    loan_id         INTEGER NOT NULL REFERENCES fin.loans(id),
    amount          NUMERIC(10,2) NOT NULL,
    principal_part  NUMERIC(10,2),
    interest_part   NUMERIC(10,2),
    paid_at         TIMESTAMP NOT NULL DEFAULT NOW(),
    method          VARCHAR(20) CHECK (method IN ('ach','check','wire','cash','card')),
    is_late         BOOLEAN DEFAULT FALSE,
    late_fee        NUMERIC(8,2) DEFAULT 0
);

-- ─────────────────────────────────────────
-- CREDIT CARDS
-- ─────────────────────────────────────────

CREATE TABLE fin.credit_cards (
    id              SERIAL PRIMARY KEY,
    client_id       INTEGER NOT NULL REFERENCES fin.clients(id),
    card_number_last4 CHAR(4) NOT NULL,
    network         VARCHAR(20) CHECK (network IN ('Visa','Mastercard','Amex','Discover')),
    credit_limit    NUMERIC(10,2) NOT NULL,
    current_balance NUMERIC(10,2) DEFAULT 0,
    apr             NUMERIC(6,4),
    cashback_pct    NUMERIC(4,2) DEFAULT 0,
    rewards_points  INTEGER DEFAULT 0,
    issued_at       DATE,
    expires_at      DATE,
    status          VARCHAR(10) DEFAULT 'active' CHECK (status IN ('active','blocked','cancelled','expired'))
);

CREATE TABLE fin.card_transactions (
    id            SERIAL PRIMARY KEY,
    card_id       INTEGER NOT NULL REFERENCES fin.credit_cards(id),
    category_id   INTEGER REFERENCES fin.transaction_categories(id),
    merchant      VARCHAR(150) NOT NULL,
    amount        NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    currency      CHAR(3) DEFAULT 'USD',
    mcc           CHAR(4),            -- merchant category code
    city          VARCHAR(100),
    country       VARCHAR(50) DEFAULT 'USA',
    is_online     BOOLEAN DEFAULT FALSE,
    is_declined   BOOLEAN DEFAULT FALSE,
    decline_reason VARCHAR(50),
    transacted_at TIMESTAMP NOT NULL DEFAULT NOW()
);

-- ─────────────────────────────────────────
-- INVESTMENTS
-- ─────────────────────────────────────────

CREATE TABLE fin.securities (
    id          SERIAL PRIMARY KEY,
    ticker      VARCHAR(10) UNIQUE NOT NULL,
    name        VARCHAR(200) NOT NULL,
    type        VARCHAR(20) CHECK (type IN ('stock','etf','bond','mutual_fund','crypto','reit','option')),
    sector      VARCHAR(100),
    exchange    VARCHAR(20),
    currency    CHAR(3) DEFAULT 'USD',
    current_price NUMERIC(14,4)
);

CREATE TABLE fin.investment_portfolios (
    id           SERIAL PRIMARY KEY,
    client_id    INTEGER NOT NULL REFERENCES fin.clients(id),
    account_id   INTEGER REFERENCES fin.accounts(id),
    name         VARCHAR(100),
    strategy     VARCHAR(20) CHECK (strategy IN ('growth','income','balanced','index','speculative')),
    created_at   TIMESTAMP DEFAULT NOW()
);

CREATE TABLE fin.portfolio_holdings (
    id              SERIAL PRIMARY KEY,
    portfolio_id    INTEGER NOT NULL REFERENCES fin.investment_portfolios(id),
    security_id     INTEGER NOT NULL REFERENCES fin.securities(id),
    quantity        NUMERIC(14,4) NOT NULL CHECK (quantity >= 0),
    avg_cost        NUMERIC(14,4),
    UNIQUE(portfolio_id, security_id)
);

CREATE TABLE fin.trades (
    id              SERIAL PRIMARY KEY,
    portfolio_id    INTEGER NOT NULL REFERENCES fin.investment_portfolios(id),
    security_id     INTEGER NOT NULL REFERENCES fin.securities(id),
    side            VARCHAR(4) NOT NULL CHECK (side IN ('BUY','SELL')),
    quantity        NUMERIC(14,4) NOT NULL CHECK (quantity > 0),
    price           NUMERIC(14,4) NOT NULL,
    fee             NUMERIC(8,2) DEFAULT 0,
    total_amount    NUMERIC(14,2),
    traded_at       TIMESTAMP NOT NULL DEFAULT NOW(),
    settled_at      TIMESTAMP,
    order_type      VARCHAR(10) CHECK (order_type IN ('market','limit','stop','stop_limit'))
);

-- ─────────────────────────────────────────
-- ADVISORS
-- ─────────────────────────────────────────

CREATE TABLE fin.financial_advisors (
    id              SERIAL PRIMARY KEY,
    full_name       VARCHAR(150) NOT NULL,
    license_number  VARCHAR(50) UNIQUE NOT NULL,
    certification   VARCHAR(20) CHECK (certification IN ('CFP','CFA','ChFC','CRPC','none')),
    branch_id       INTEGER REFERENCES fin.branches(id),
    aum_target      NUMERIC(16,2),
    is_active       BOOLEAN DEFAULT TRUE
);

CREATE TABLE fin.advisory_relationships (
    id          SERIAL PRIMARY KEY,
    advisor_id  INTEGER NOT NULL REFERENCES fin.financial_advisors(id),
    client_id   INTEGER NOT NULL REFERENCES fin.clients(id),
    started_at  DATE NOT NULL DEFAULT CURRENT_DATE,
    ended_at    DATE,
    fee_pct     NUMERIC(5,4),
    UNIQUE(advisor_id, client_id)
);

-- ─────────────────────────────────────────
-- BUDGETS
-- ─────────────────────────────────────────

CREATE TABLE fin.budget_categories (
    id        SERIAL PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    parent_id INTEGER REFERENCES fin.budget_categories(id)
);

CREATE TABLE fin.budgets (
    id          SERIAL PRIMARY KEY,
    client_id   INTEGER NOT NULL REFERENCES fin.clients(id),
    category_id INTEGER NOT NULL REFERENCES fin.budget_categories(id),
    month       DATE NOT NULL,           -- store as first day of month
    planned     NUMERIC(12,2) NOT NULL,
    actual      NUMERIC(12,2) DEFAULT 0,
    UNIQUE(client_id, category_id, month)
);

-- ─────────────────────────────────────────
-- SEED DATA
-- ─────────────────────────────────────────

INSERT INTO fin.banks (name, code, country, founded, type) VALUES
    ('NorthStar Bank',      'NSB',  'USA', 1923, 'retail'),
    ('Capital Horizons',    'CHB',  'USA', 1987, 'investment'),
    ('Greenfield CU',       'GCU',  'USA', 1965, 'credit_union'),
    ('SwiftBank Online',    'SBO',  'USA', 2012, 'online'),
    ('Pacific Cooperative', 'PCB',  'USA', 1978, 'cooperative');

INSERT INTO fin.branches (bank_id, name, city, state) VALUES
    (1, 'NorthStar - New York HQ',    'New York',    'NY'),
    (1, 'NorthStar - Los Angeles',    'Los Angeles', 'CA'),
    (1, 'NorthStar - Chicago',        'Chicago',     'IL'),
    (2, 'Capital Horizons - NYC',     'New York',    'NY'),
    (2, 'Capital Horizons - Houston', 'Houston',     'TX'),
    (3, 'Greenfield CU - Seattle',    'Seattle',     'WA'),
    (4, 'SwiftBank Online HQ',        'Austin',      'TX'),
    (5, 'Pacific Coop - San Diego',   'San Diego',   'CA');

INSERT INTO fin.transaction_categories (name, type, parent_id) VALUES
    ('Income',           'income',   NULL),   -- 1
    ('Salary',           'income',   1),       -- 2
    ('Freelance',        'income',   1),       -- 3
    ('Dividends',        'income',   1),       -- 4
    ('Expense',          'expense',  NULL),    -- 5
    ('Housing',          'expense',  5),       -- 6
    ('Food & Dining',    'expense',  5),       -- 7
    ('Transport',        'expense',  5),       -- 8
    ('Healthcare',       'expense',  5),       -- 9
    ('Entertainment',    'expense',  5),       -- 10
    ('Shopping',         'expense',  5),       -- 11
    ('Utilities',        'expense',  5),       -- 12
    ('Travel',           'expense',  5),       -- 13
    ('Transfer',         'transfer', NULL),    -- 14
    ('Bank Fee',         'fee',      NULL);    -- 15

INSERT INTO fin.clients (full_name, email, phone, date_of_birth, gender, employment, annual_income, credit_score, risk_profile, kyc_verified, branch_id) VALUES
    ('Alice Morgan',    'alice.morgan@email.com',   '555-0101', '1985-03-12', 'F', 'employed',      95000,  760, 'moderate',     TRUE,  1),
    ('Bob Chen',        'bob.chen@email.com',       '555-0102', '1979-07-22', 'M', 'self_employed', 140000, 710, 'aggressive',   TRUE,  4),
    ('Carol Davis',     'carol.davis@email.com',    '555-0103', '1992-11-05', 'F', 'employed',      58000,  680, 'conservative', TRUE,  2),
    ('David Kim',       'david.kim@email.com',      '555-0104', '1968-01-30', 'M', 'retired',       42000,  790, 'conservative', TRUE,  6),
    ('Eva Patel',       'eva.patel@email.com',      '555-0105', '1995-06-18', 'F', 'student',       18000,  640, 'moderate',     FALSE, 7),
    ('Frank Torres',    'frank.torres@email.com',   '555-0106', '1983-09-14', 'M', 'employed',      110000, 740, 'aggressive',   TRUE,  3),
    ('Grace Lee',       'grace.lee@email.com',      '555-0107', '1990-04-25', 'F', 'employed',      72000,  705, 'moderate',     TRUE,  5),
    ('Henry Walsh',     'henry.walsh@email.com',    '555-0108', '1975-12-08', 'M', 'self_employed', 200000, 815, 'aggressive',   TRUE,  4),
    ('Irene Nakamura',  'irene.naka@email.com',     '555-0109', '1988-02-14', 'F', 'employed',      83000,  720, 'moderate',     TRUE,  8),
    ('James Okafor',    'james.okafor@email.com',   '555-0110', '1972-08-03', 'M', 'employed',      125000, 755, 'moderate',     TRUE,  1);

INSERT INTO fin.accounts (account_number, client_id, branch_id, type, balance, interest_rate, opened_at) VALUES
    ('ACC-1001', 1, 1, 'checking',   15420.50,  0.0010, '2015-06-01'),
    ('ACC-1002', 1, 1, 'savings',    48200.00,  0.0420, '2015-06-01'),
    ('ACC-1003', 2, 4, 'checking',   32100.75,  0.0010, '2018-03-15'),
    ('ACC-1004', 2, 4, 'brokerage',  210000.00, 0.0000, '2018-03-15'),
    ('ACC-1005', 3, 2, 'checking',   4800.20,   0.0010, '2020-01-10'),
    ('ACC-1006', 3, 2, 'savings',    9600.00,   0.0380, '2020-01-10'),
    ('ACC-1007', 4, 6, 'savings',    85000.00,  0.0450, '2005-09-20'),
    ('ACC-1008', 4, 6, 'ira',        320000.00, 0.0000, '2005-09-20'),
    ('ACC-1009', 5, 7, 'checking',   1200.00,   0.0010, '2022-08-01'),
    ('ACC-1010', 6, 3, 'checking',   27500.00,  0.0010, '2016-04-12'),
    ('ACC-1011', 6, 3, 'savings',    55000.00,  0.0420, '2016-04-12'),
    ('ACC-1012', 7, 5, 'checking',   9800.00,   0.0010, '2019-07-30'),
    ('ACC-1013', 8, 4, 'checking',   78000.00,  0.0010, '2010-02-14'),
    ('ACC-1014', 8, 4, 'brokerage',  580000.00, 0.0000, '2010-02-14'),
    ('ACC-1015', 9, 8, 'checking',   18700.00,  0.0010, '2017-11-05'),
    ('ACC-1016', 10,1, 'checking',   41200.00,  0.0010, '2012-05-22'),
    ('ACC-1017', 10,1, 'savings',    120000.00, 0.0420, '2012-05-22');

INSERT INTO fin.transactions (account_id, category_id, amount, direction, description, merchant, channel, ref_number, created_at) VALUES
    (1,  2,  4583.33,  'C', 'Monthly salary',         'TechCorp Inc',      'ach',    'TXN-00001', NOW() - INTERVAL '30 days'),
    (1,  6,  -2100.00, 'D', 'Rent payment',           'Skyline Properties','online', 'TXN-00002', NOW() - INTERVAL '29 days'),
    (1,  7,  -340.50,  'D', 'Grocery shopping',       'Whole Foods',       'pos',    'TXN-00003', NOW() - INTERVAL '25 days'),
    (1,  12, -120.00,  'D', 'Electric bill',          'ConEdison',         'online', 'TXN-00004', NOW() - INTERVAL '20 days'),
    (1,  8,  -55.00,   'D', 'Gas station',            'Shell',             'pos',    'TXN-00005', NOW() - INTERVAL '18 days'),
    (1,  2,  4583.33,  'C', 'Monthly salary',         'TechCorp Inc',      'ach',    'TXN-00006', NOW() - INTERVAL '1 day'),
    (2,  2,  500.00,   'C', 'Savings transfer',       'Self',              'online', 'TXN-00007', NOW() - INTERVAL '28 days'),
    (3,  2,  8333.33,  'C', 'Consulting payment',     'StartupXYZ',        'wire',   'TXN-00008', NOW() - INTERVAL '15 days'),
    (3,  13, -4200.00, 'D', 'Business travel',        'Delta Airlines',    'online', 'TXN-00009', NOW() - INTERVAL '14 days'),
    (5,  2,  2416.67,  'C', 'Salary deposit',         'RetailCo',          'ach',    'TXN-00010', NOW() - INTERVAL '30 days'),
    (5,  7,  -210.00,  'D', 'Dining out',             'The Cheesecake F',  'pos',    'TXN-00011', NOW() - INTERVAL '22 days'),
    (5,  15, -15.00,   'D', 'Monthly account fee',    'Greenfield CU',     'branch', 'TXN-00012', NOW() - INTERVAL '1 day'),
    (10, 2,  5416.67,  'C', 'Bi-weekly paycheck',     'GlobalBank LLC',    'ach',    'TXN-00013', NOW() - INTERVAL '14 days'),
    (10, 11, -890.00,  'D', 'Electronics purchase',   'Best Buy',          'pos',    'TXN-00014', NOW() - INTERVAL '10 days'),
    (10, 9,  -250.00,  'D', 'Dental visit',           'SmileCare Clinic',  'pos',    'TXN-00015', NOW() - INTERVAL '7 days'),
    (16, 2,  6250.00,  'C', 'Monthly salary',         'FinanceCo',         'ach',    'TXN-00016', NOW() - INTERVAL '30 days'),
    (16, 6,  -3200.00, 'D', 'Mortgage payment',       'NorthStar Bank',    'ach',    'TXN-00017', NOW() - INTERVAL '28 days'),
    (16, 4,  1200.00,  'C', 'Dividend payment',       'Vanguard',          'ach',    'TXN-00018', NOW() - INTERVAL '5 days');

INSERT INTO fin.loan_products (name, type, min_amount, max_amount, min_term_months, max_term_months, base_rate, origination_fee_pct) VALUES
    ('Personal Flex Loan',    'personal',  1000,     50000,   12,  84,  0.0899, 0.0200),
    ('Home Mortgage 30yr',    'mortgage',  100000,   2000000, 360, 360, 0.0675, 0.0100),
    ('Auto Loan',             'auto',      5000,     100000,  24,  84,  0.0599, 0.0050),
    ('Student Refi Loan',     'student',   5000,     200000,  60,  180, 0.0425, 0.0000),
    ('Business Line',         'business',  10000,    500000,  12,  60,  0.0750, 0.0150),
    ('HELOC',                 'heloc',     20000,    500000,  60,  360, 0.0825, 0.0050);

INSERT INTO fin.loans (client_id, product_id, account_id, principal, interest_rate, term_months, monthly_payment, disbursed_at, maturity_date, status, outstanding_balance, days_past_due) VALUES
    (1, 2, 1, 450000, 0.0675, 360, 2919.87, '2020-05-01', '2050-05-01', 'active',   435200.00, 0),
    (3, 1, 5, 15000,  0.0989, 48,  380.44,  '2022-03-01', '2026-03-01', 'active',   8200.00,   0),
    (5, 4, 9, 32000,  0.0450, 120, 330.52,  '2023-09-01', '2033-09-01', 'active',   30100.00,  15),
    (6, 3, 10,28000,  0.0599, 60,  540.91,  '2021-11-01', '2026-11-01', 'active',   15600.00,  0),
    (7, 1, 12,8000,   0.0899, 36,  254.53,  '2023-01-01', '2026-01-01', 'paid_off', 0.00,      0),
    (10,2, 16,320000, 0.0650, 360, 2022.79, '2018-01-01', '2048-01-01', 'active',   285000.00, 0);

INSERT INTO fin.loan_payments (loan_id, amount, principal_part, interest_part, paid_at, method, is_late, late_fee) VALUES
    (1, 2919.87, 387.24, 2532.63, NOW() - INTERVAL '5 days',  'ach', FALSE, 0),
    (2, 380.44,  244.23, 136.21,  NOW() - INTERVAL '3 days',  'ach', FALSE, 0),
    (3, 330.52,  207.77, 122.75,  NOW() - INTERVAL '18 days', 'ach', TRUE,  25.00),
    (4, 540.91,  400.74, 140.17,  NOW() - INTERVAL '2 days',  'ach', FALSE, 0),
    (6, 2022.79, 686.12, 1336.67, NOW() - INTERVAL '4 days',  'ach', FALSE, 0);

INSERT INTO fin.credit_cards (client_id, card_number_last4, network, credit_limit, current_balance, apr, cashback_pct, rewards_points, issued_at, expires_at) VALUES
    (1,  '4521', 'Visa',       10000, 2340.50, 0.1999, 0.015, 8200,  '2022-01-01', '2027-01-01'),
    (2,  '8832', 'Amex',       25000, 8100.00, 0.1749, 0.030, 45000, '2021-06-01', '2026-06-01'),
    (3,  '1194', 'Mastercard', 5000,  3800.00, 0.2299, 0.010, 1200,  '2023-03-01', '2028-03-01'),
    (6,  '7763', 'Visa',       15000, 1200.00, 0.1899, 0.020, 15600, '2020-09-01', '2025-09-01'),
    (8,  '5509', 'Amex',       50000, 12000.00,0.1599, 0.050, 98000, '2019-04-01', '2024-04-01'),
    (10, '3347', 'Mastercard', 20000, 5600.00, 0.1749, 0.025, 32000, '2017-11-01', '2027-11-01');

INSERT INTO fin.card_transactions (card_id, category_id, merchant, amount, mcc, city, country, is_online, transacted_at) VALUES
    (1, 7,  'Chipotle',            18.50,  '5812', 'New York',    'USA', FALSE, NOW() - INTERVAL '2 days'),
    (1, 11, 'Amazon',              125.99, '5999', 'Online',      'USA', TRUE,  NOW() - INTERVAL '5 days'),
    (1, 13, 'United Airlines',     480.00, '4511', 'New York',    'USA', TRUE,  NOW() - INTERVAL '10 days'),
    (2, 7,  'Nobu Restaurant',     340.00, '5812', 'New York',    'USA', FALSE, NOW() - INTERVAL '1 day'),
    (2, 13, 'Marriott Hotels',     890.00, '7011', 'Miami',       'USA', FALSE, NOW() - INTERVAL '3 days'),
    (3, 7,  'McDonald\'s',         12.40,  '5812', 'Los Angeles', 'USA', FALSE, NOW() - INTERVAL '4 days'),
    (3, 12, 'AT&T',                85.00,  '4813', 'Online',      'USA', TRUE,  NOW() - INTERVAL '7 days'),
    (4, 11, 'Best Buy',            299.99, '5732', 'Chicago',     'USA', FALSE, NOW() - INTERVAL '2 days'),
    (5, 13, 'Four Seasons Hotel',  2200.00,'7011', 'Paris',       'FRA', FALSE, NOW() - INTERVAL '15 days'),
    (5, 11, 'Louis Vuitton',       1850.00,'5699', 'Paris',       'FRA', FALSE, NOW() - INTERVAL '14 days'),
    (6, 6,  'Home Depot',          420.00, '5211', 'New York',    'USA', FALSE, NOW() - INTERVAL '6 days');

INSERT INTO fin.securities (ticker, name, type, sector, exchange, currency, current_price) VALUES
    ('AAPL',  'Apple Inc.',                    'stock',       'Technology',    'NASDAQ', 'USD', 185.40),
    ('MSFT',  'Microsoft Corp.',               'stock',       'Technology',    'NASDAQ', 'USD', 378.20),
    ('VOO',   'Vanguard S&P 500 ETF',          'etf',         'Diversified',   'NYSE',   'USD', 468.10),
    ('BND',   'Vanguard Bond ETF',             'etf',         'Fixed Income',  'NYSE',   'USD', 73.50),
    ('AMZN',  'Amazon.com Inc.',               'stock',       'Consumer',      'NASDAQ', 'USD', 182.30),
    ('GOOGL', 'Alphabet Inc.',                 'stock',       'Technology',    'NASDAQ', 'USD', 160.50),
    ('JNJ',   'Johnson & Johnson',             'stock',       'Healthcare',    'NYSE',   'USD', 152.80),
    ('JPM',   'JPMorgan Chase',                'stock',       'Financials',    'NYSE',   'USD', 193.40),
    ('BTC-X', 'Bitcoin',                       'crypto',      'Crypto',        'CRYPTO', 'USD', 68200.00),
    ('VNQ',   'Vanguard Real Estate ETF',      'reit',        'Real Estate',   'NYSE',   'USD', 85.20),
    ('AGG',   'iShares Core US Agg Bond ETF',  'etf',         'Fixed Income',  'NYSE',   'USD', 97.80),
    ('TSLA',  'Tesla Inc.',                    'stock',       'Automotive',    'NASDAQ', 'USD', 245.60);

INSERT INTO fin.investment_portfolios (client_id, account_id, name, strategy) VALUES
    (2,  4,  'Bob Growth Portfolio',    'growth'),
    (4,  8,  'David Retirement IRA',   'income'),
    (8,  14, 'Henry Aggressive Mix',   'aggressive'),
    (10, 17, 'James Balanced',         'balanced');

INSERT INTO fin.portfolio_holdings (portfolio_id, security_id, quantity, avg_cost) VALUES
    (1, 1,  150.0000, 155.20),
    (1, 2,  80.0000,  310.50),
    (1, 5,  200.0000, 145.00),
    (1, 12, 50.0000,  200.30),
    (2, 3,  500.0000, 380.00),
    (2, 4,  1000.0000, 72.10),
    (2, 7,  300.0000,  140.00),
    (2, 10, 200.0000,  80.50),
    (3, 1,  500.0000,  130.00),
    (3, 2,  300.0000,  280.00),
    (3, 6,  400.0000,  120.00),
    (3, 9,  1.5000,    42000.00),
    (4, 3,  800.0000,  420.00),
    (4, 11, 500.0000,  95.00),
    (4, 8,  200.0000,  160.00);

INSERT INTO fin.trades (portfolio_id, security_id, side, quantity, price, fee, total_amount, traded_at, order_type) VALUES
    (1, 1,  'BUY',  150, 155.20, 0,    23280.00, NOW() - INTERVAL '180 days', 'market'),
    (1, 2,  'BUY',  80,  310.50, 0,    24840.00, NOW() - INTERVAL '150 days', 'limit'),
    (1, 5,  'BUY',  200, 145.00, 0,    29000.00, NOW() - INTERVAL '120 days', 'market'),
    (1, 12, 'BUY',  50,  200.30, 0,    10015.00, NOW() - INTERVAL '60 days',  'market'),
    (1, 12, 'SELL', 20,  230.00, 0,    4600.00,  NOW() - INTERVAL '10 days',  'limit'),
    (2, 3,  'BUY',  500, 380.00, 0,    190000.00,NOW() - INTERVAL '365 days', 'market'),
    (2, 7,  'BUY',  300, 140.00, 0,    42000.00, NOW() - INTERVAL '300 days', 'market'),
    (3, 9,  'BUY',  1.5, 42000, 50,    63050.00, NOW() - INTERVAL '400 days', 'market'),
    (3, 1,  'BUY',  500, 130.00, 0,    65000.00, NOW() - INTERVAL '500 days', 'market'),
    (4, 3,  'BUY',  800, 420.00, 0,    336000.00,NOW() - INTERVAL '700 days', 'market'),
    (4, 8,  'BUY',  200, 160.00, 0,    32000.00, NOW() - INTERVAL '600 days', 'market');

INSERT INTO fin.financial_advisors (full_name, license_number, certification, branch_id, aum_target) VALUES
    ('Samuel Rivera',  'FA-001', 'CFP', 1, 50000000),
    ('Linda Chang',    'FA-002', 'CFA', 4, 80000000),
    ('Marcus Wright',  'FA-003', 'CFP', 3, 40000000),
    ('Sophia Bennett', 'FA-004', 'CFA', 6, 60000000);

INSERT INTO fin.advisory_relationships (advisor_id, client_id, started_at, fee_pct) VALUES
    (1, 1,  '2020-05-01', 0.0100),
    (2, 2,  '2018-03-15', 0.0075),
    (2, 8,  '2010-02-14', 0.0050),
    (3, 6,  '2016-04-12', 0.0100),
    (4, 4,  '2005-09-20', 0.0090),
    (1, 10, '2012-05-22', 0.0085);

INSERT INTO fin.budget_categories (name, parent_id) VALUES
    ('Monthly Budget', NULL),    -- 1
    ('Housing',        1),       -- 2
    ('Food',           1),       -- 3
    ('Transport',      1),       -- 4
    ('Healthcare',     1),       -- 5
    ('Entertainment',  1),       -- 6
    ('Savings Goal',   1),       -- 7
    ('Debt Payments',  1);       -- 8

INSERT INTO fin.budgets (client_id, category_id, month, planned, actual) VALUES
    (1, 2, DATE_TRUNC('month', NOW()),                2100, 2100),
    (1, 3, DATE_TRUNC('month', NOW()),                 400,  340.50),
    (1, 4, DATE_TRUNC('month', NOW()),                 150,   55),
    (1, 7, DATE_TRUNC('month', NOW()),                 500,  500),
    (1, 2, DATE_TRUNC('month', NOW()) - INTERVAL '1 month', 2100, 2100),
    (1, 3, DATE_TRUNC('month', NOW()) - INTERVAL '1 month',  400,  412.80),
    (3, 2, DATE_TRUNC('month', NOW()),                 900,  900),
    (3, 3, DATE_TRUNC('month', NOW()),                 300,  210),
    (3, 8, DATE_TRUNC('month', NOW()),                 380,  380),
    (6, 2, DATE_TRUNC('month', NOW()),                3200, 3200),
    (6, 4, DATE_TRUNC('month', NOW()),                 200,  150),
    (6, 6, DATE_TRUNC('month', NOW()),                 200,  299.99);
