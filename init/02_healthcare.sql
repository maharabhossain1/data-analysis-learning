-- ================================================================
-- HEALTHCARE & INSURANCE SCHEMA  (schema: hc)
-- Tables: specializations, hospitals, doctors, patients,
--         insurance_plans, insurance_policies, appointments,
--         diagnoses, prescriptions, claims, claim_items
-- ================================================================

CREATE SCHEMA IF NOT EXISTS hc;

CREATE TABLE hc.specializations (
    id   SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    code VARCHAR(20) UNIQUE NOT NULL
);

CREATE TABLE hc.hospitals (
    id      SERIAL PRIMARY KEY,
    name    VARCHAR(200) NOT NULL,
    type    VARCHAR(20) CHECK (type IN ('general','specialty','clinic','urgent_care','children')),
    city    VARCHAR(100),
    state   VARCHAR(50),
    beds    INTEGER,
    rating  NUMERIC(3,1) CHECK (rating BETWEEN 1 AND 5)
);

CREATE TABLE hc.doctors (
    id                SERIAL PRIMARY KEY,
    full_name         VARCHAR(100) NOT NULL,
    specialization_id INTEGER REFERENCES hc.specializations(id),
    hospital_id       INTEGER REFERENCES hc.hospitals(id),
    license_number    VARCHAR(50) UNIQUE NOT NULL,
    years_experience  INTEGER,
    consultation_fee  NUMERIC(10,2),
    is_active         BOOLEAN DEFAULT TRUE
);

CREATE TABLE hc.patients (
    id                SERIAL PRIMARY KEY,
    full_name         VARCHAR(100) NOT NULL,
    email             VARCHAR(150) UNIQUE,
    date_of_birth     DATE NOT NULL,
    gender            CHAR(1) CHECK (gender IN ('M','F','O')),
    blood_type        VARCHAR(5) CHECK (blood_type IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
    phone             VARCHAR(20),
    address           TEXT,
    emergency_contact VARCHAR(100),
    registered_at     TIMESTAMP DEFAULT NOW()
);

CREATE TABLE hc.insurance_plans (
    id              SERIAL PRIMARY KEY,
    name            VARCHAR(100) NOT NULL,
    provider        VARCHAR(100) NOT NULL,
    plan_type       VARCHAR(10) CHECK (plan_type IN ('HMO','PPO','EPO','HDHP')),
    monthly_premium NUMERIC(10,2),
    deductible      NUMERIC(10,2),
    out_of_pocket_max NUMERIC(10,2),
    coverage_limit  NUMERIC(12,2),
    covers_dental   BOOLEAN DEFAULT FALSE,
    covers_vision   BOOLEAN DEFAULT FALSE,
    covers_mental   BOOLEAN DEFAULT TRUE
);

CREATE TABLE hc.insurance_policies (
    id            SERIAL PRIMARY KEY,
    patient_id    INTEGER NOT NULL REFERENCES hc.patients(id),
    plan_id       INTEGER NOT NULL REFERENCES hc.insurance_plans(id),
    policy_number VARCHAR(50) UNIQUE NOT NULL,
    start_date    DATE NOT NULL,
    end_date      DATE,
    is_active     BOOLEAN DEFAULT TRUE,
    employer_name VARCHAR(100),
    deductible_met NUMERIC(10,2) DEFAULT 0
);

CREATE TABLE hc.appointments (
    id           SERIAL PRIMARY KEY,
    patient_id   INTEGER NOT NULL REFERENCES hc.patients(id),
    doctor_id    INTEGER NOT NULL REFERENCES hc.doctors(id),
    hospital_id  INTEGER NOT NULL REFERENCES hc.hospitals(id),
    scheduled_at TIMESTAMP NOT NULL,
    duration_min INTEGER DEFAULT 30,
    type         VARCHAR(20) CHECK (type IN ('consultation','follow_up','emergency','routine','surgery','telemedicine')),
    status       VARCHAR(20) CHECK (status IN ('scheduled','completed','cancelled','no_show')),
    chief_complaint TEXT,
    notes        TEXT,
    created_at   TIMESTAMP DEFAULT NOW()
);

CREATE TABLE hc.diagnoses (
    id             SERIAL PRIMARY KEY,
    appointment_id INTEGER NOT NULL REFERENCES hc.appointments(id),
    icd_code       VARCHAR(10) NOT NULL,
    description    VARCHAR(200) NOT NULL,
    severity       VARCHAR(20) CHECK (severity IN ('mild','moderate','severe','critical')),
    is_chronic     BOOLEAN DEFAULT FALSE,
    is_primary     BOOLEAN DEFAULT TRUE
);

CREATE TABLE hc.prescriptions (
    id             SERIAL PRIMARY KEY,
    appointment_id INTEGER NOT NULL REFERENCES hc.appointments(id),
    patient_id     INTEGER NOT NULL REFERENCES hc.patients(id),
    drug_name      VARCHAR(100) NOT NULL,
    dosage         VARCHAR(50),
    frequency      VARCHAR(50),
    duration_days  INTEGER,
    refills        INTEGER DEFAULT 0,
    is_generic     BOOLEAN DEFAULT FALSE,
    estimated_cost NUMERIC(10,2),
    prescribed_at  TIMESTAMP DEFAULT NOW()
);

CREATE TABLE hc.claims (
    id              SERIAL PRIMARY KEY,
    patient_id      INTEGER NOT NULL REFERENCES hc.patients(id),
    policy_id       INTEGER NOT NULL REFERENCES hc.insurance_policies(id),
    appointment_id  INTEGER REFERENCES hc.appointments(id),
    claim_number    VARCHAR(50) UNIQUE NOT NULL,
    submitted_at    TIMESTAMP DEFAULT NOW(),
    status          VARCHAR(20) CHECK (status IN ('submitted','under_review','approved','denied','paid','appealed')),
    billed_amount   NUMERIC(10,2),
    approved_amount NUMERIC(10,2),
    patient_liability NUMERIC(10,2),
    denial_reason   VARCHAR(200),
    paid_at         TIMESTAMP
);

CREATE TABLE hc.claim_items (
    id           SERIAL PRIMARY KEY,
    claim_id     INTEGER NOT NULL REFERENCES hc.claims(id),
    service      VARCHAR(100) NOT NULL,
    cpt_code     VARCHAR(20),
    billed_amount NUMERIC(10,2),
    approved_amount NUMERIC(10,2),
    is_covered   BOOLEAN DEFAULT TRUE
);

CREATE INDEX ON hc.appointments(patient_id);
CREATE INDEX ON hc.appointments(doctor_id);
CREATE INDEX ON hc.appointments(scheduled_at);
CREATE INDEX ON hc.claims(patient_id);
CREATE INDEX ON hc.claims(status);
CREATE INDEX ON hc.prescriptions(patient_id);
CREATE INDEX ON hc.diagnoses(appointment_id);

-- ----------------------------------------------------------------
-- SEED DATA
-- ----------------------------------------------------------------

INSERT INTO hc.specializations (name, code) VALUES
('Cardiology',            'CARD'),
('Orthopedics',           'ORTH'),
('Neurology',             'NEUR'),
('Dermatology',           'DERM'),
('Pediatrics',            'PEDI'),
('Oncology',              'ONCO'),
('Psychiatry',            'PSYC'),
('Gastroenterology',      'GAST'),
('Endocrinology',         'ENDO'),
('General Practice',      'GENP'),
('Emergency Medicine',    'EMED'),
('Obstetrics/Gynecology', 'OBGN');

INSERT INTO hc.hospitals (name, type, city, state, beds, rating) VALUES
('City General Hospital',       'general',     'New York',     'NY', 800, 4.2),
('St. Mary''s Medical Center',  'general',     'Los Angeles',  'CA', 650, 4.5),
('Riverside Specialty Clinic',  'specialty',   'Chicago',      'IL', 120, 4.7),
('Sunrise Urgent Care',         'urgent_care', 'Houston',      'TX',  40, 3.9),
('Pacific Children''s Hospital','children',    'San Francisco','CA', 300, 4.8),
('Metro Heart Institute',       'specialty',   'Dallas',       'TX', 200, 4.6),
('Lakeside Clinic',             'clinic',      'Seattle',      'WA',  60, 4.1),
('Eastern Medical Center',      'general',     'Boston',       'MA', 550, 4.3),
('Westside Family Practice',    'clinic',      'Phoenix',      'AZ',  30, 3.8),
('Central University Hospital', 'general',     'Nashville',    'TN', 900, 4.4),
('Bay Area Neurology Center',   'specialty',   'San Jose',     'CA', 100, 4.9),
('Greenfield Urgent Care',      'urgent_care', 'Denver',       'CO',  35, 3.7);

-- Doctors (48)
INSERT INTO hc.doctors (full_name, specialization_id, hospital_id, license_number, years_experience, consultation_fee, is_active)
SELECT
    'Dr. ' ||
    (ARRAY['James','Sarah','Michael','Emily','Robert','Lisa','William','Jennifer',
           'David','Amanda','Richard','Megan','Charles','Rachel','Thomas','Hannah'])[1 + floor(random()*16)::int]
    || ' ' ||
    (ARRAY['Adams','Baker','Carter','Davis','Evans','Foster','Grant','Hall',
           'Irving','Jones','Klein','Lopez','Moore','Nash','Owen','Park'])[i % 16 + 1],
    1 + floor(random() * 12)::int,
    1 + floor(random() * 12)::int,
    'LIC-' || lpad(i::text, 6, '0'),
    5 + floor(random() * 30)::int,
    round((100 + random() * 400)::numeric, 2),
    random() > 0.05
FROM generate_series(1, 48) i;

-- Patients (250)
INSERT INTO hc.patients (full_name, email, date_of_birth, gender, blood_type, phone, address, emergency_contact, registered_at)
SELECT
    (ARRAY['Alice','Bob','Carol','Dan','Eve','Frank','Grace','Hank','Ivy','Jack',
           'Karen','Leo','Mia','Nick','Olivia','Paul','Quinn','Ruth','Sam','Tina',
           'Uma','Victor','Wendy','Xander','Yara','Zoe'])[1 + floor(random()*26)::int]
    || ' ' ||
    (ARRAY['Adams','Baker','Clark','Dixon','Ellis','Ford','Green','Hunt',
           'Irwin','Jensen','Kim','Lane','Mason','Neal','Oliver','Penn',
           'Quinn','Reed','Stone','Turner','Upton','Vega','Walsh','York'])[1 + floor(random()*24)::int],
    'patient' || i || '@health.com',
    CURRENT_DATE - INTERVAL '1 day' * (6570 + floor(random() * 29200))::int,
    (ARRAY['M','F','O'])[1 + floor(random()*3)::int],
    (ARRAY['A+','A-','B+','B-','AB+','AB-','O+','O-'])[1 + floor(random()*8)::int],
    '+1' || (2000000000 + floor(random()*799999999))::bigint,
    floor(random()*999+1)::int || ' Health Blvd, ' ||
    (ARRAY['New York','Chicago','Houston','Phoenix','Dallas'])[1 + floor(random()*5)::int],
    'Contact' || i || ' Family',
    NOW() - INTERVAL '1 day' * floor(random() * 1000)::int
FROM generate_series(1, 250) i;

INSERT INTO hc.insurance_plans (name, provider, plan_type, monthly_premium, deductible, out_of_pocket_max, coverage_limit, covers_dental, covers_vision, covers_mental) VALUES
('BlueCare Basic',      'Blue Cross',    'HMO',  250.00, 1500.00,  5000.00, 1000000.00, FALSE, FALSE, TRUE),
('BlueCare Plus',       'Blue Cross',    'PPO',  420.00,  750.00,  4000.00, 2000000.00, TRUE,  TRUE,  TRUE),
('Aetna Select',        'Aetna',         'EPO',  310.00, 1200.00,  6000.00, 1500000.00, FALSE, TRUE,  TRUE),
('United Gold',         'United Health', 'PPO',  580.00,  500.00,  3000.00, 5000000.00, TRUE,  TRUE,  TRUE),
('Cigna HDHP',          'Cigna',         'HDHP', 180.00, 3000.00, 10000.00, 1000000.00, FALSE, FALSE, FALSE),
('Kaiser Premium',      'Kaiser',        'HMO',  350.00,  800.00,  4500.00, 2500000.00, TRUE,  TRUE,  TRUE),
('Humana Dental+',      'Humana',        'PPO',  490.00,  600.00,  3500.00, 2000000.00, TRUE,  FALSE, TRUE);

-- Insurance Policies
INSERT INTO hc.insurance_policies (patient_id, plan_id, policy_number, start_date, end_date, is_active, employer_name, deductible_met)
SELECT
    i,
    1 + floor(random() * 7)::int,
    'POL-' || lpad(i::text, 7, '0'),
    CURRENT_DATE - INTERVAL '1 day' * floor(random() * 730)::int,
    CASE WHEN random() > 0.15 THEN CURRENT_DATE + INTERVAL '1 year' ELSE CURRENT_DATE - INTERVAL '1 day' * floor(random() * 90)::int END,
    random() > 0.1,
    (ARRAY['TechCorp Inc','Retail Group','Hospital Network','University','Self-Employed','Gov Agency','Manufacturing Co'])[1 + floor(random()*7)::int],
    round((random() * 1500)::numeric, 2)
FROM generate_series(1, 220) i;

-- Appointments (700)
INSERT INTO hc.appointments (patient_id, doctor_id, hospital_id, scheduled_at, duration_min, type, status, chief_complaint, notes)
SELECT
    1 + floor(random() * 250)::int,
    1 + floor(random() * 48)::int,
    1 + floor(random() * 12)::int,
    NOW() - INTERVAL '1 day' * floor(random() * 365)::int + INTERVAL '1 hour' * (8 + floor(random() * 10)::int),
    (ARRAY[15,30,30,45,60,90,120])[1 + floor(random()*7)::int],
    (ARRAY['consultation','follow_up','follow_up','emergency','routine','routine','surgery','telemedicine'])[1 + floor(random()*8)::int],
    (ARRAY['completed','completed','completed','completed','cancelled','no_show','scheduled'])[1 + floor(random()*7)::int],
    (ARRAY['Chest pain','Headache','Back pain','Skin rash','Fever','Fatigue','Knee pain','Anxiety',
           'Diabetes follow-up','Annual checkup','Shortness of breath','Abdominal pain'])[1 + floor(random()*12)::int],
    'Patient seen and evaluated.'
FROM generate_series(1, 700);

-- Diagnoses (for completed appointments)
INSERT INTO hc.diagnoses (appointment_id, icd_code, description, severity, is_chronic, is_primary)
SELECT
    a.id,
    (ARRAY['I10','E11.9','J06.9','M54.5','F32.0','K21.0','J18.9','E78.5',
           'M17.11','G43.909','J45.20','E03.9'])[1 + floor(random()*12)::int],
    (ARRAY['Hypertension','Type 2 Diabetes','Upper respiratory infection','Low back pain',
           'Major depressive disorder','GERD','Pneumonia','Hyperlipidemia',
           'Osteoarthritis of knee','Migraine','Mild asthma','Hypothyroidism'])[1 + floor(random()*12)::int],
    (ARRAY['mild','mild','moderate','moderate','severe','critical'])[1 + floor(random()*6)::int],
    random() > 0.6,
    TRUE
FROM hc.appointments a
WHERE a.status = 'completed' AND random() < 0.85;

-- Prescriptions
INSERT INTO hc.prescriptions (appointment_id, patient_id, drug_name, dosage, frequency, duration_days, refills, is_generic, estimated_cost, prescribed_at)
SELECT
    a.id,
    a.patient_id,
    (ARRAY['Lisinopril','Metformin','Atorvastatin','Amoxicillin','Omeprazole',
           'Sertraline','Ibuprofen','Levothyroxine','Amlodipine','Metoprolol',
           'Prednisone','Albuterol'])[1 + floor(random()*12)::int],
    (ARRAY['10mg','25mg','50mg','100mg','200mg','500mg','1g','5mg','20mg','40mg'])[1 + floor(random()*10)::int],
    (ARRAY['Once daily','Twice daily','Three times daily','Every 8 hours','As needed','Weekly'])[1 + floor(random()*6)::int],
    (ARRAY[7,10,14,30,60,90])[1 + floor(random()*6)::int],
    floor(random() * 4)::int,
    random() > 0.4,
    round((5 + random() * 200)::numeric, 2),
    a.scheduled_at
FROM hc.appointments a
WHERE a.status = 'completed' AND random() < 0.7;

-- Claims (for completed appointments with insurance)
INSERT INTO hc.claims (patient_id, policy_id, appointment_id, claim_number, submitted_at, status, billed_amount, approved_amount, patient_liability, denial_reason, paid_at)
SELECT
    a.patient_id,
    ip.id,
    a.id,
    'CLM-' || lpad(a.id::text, 8, '0'),
    a.scheduled_at + INTERVAL '1 day' * floor(random() * 5)::int,
    (ARRAY['submitted','under_review','approved','approved','approved','denied','paid','paid'])[1 + floor(random()*8)::int],
    billed,
    CASE WHEN random() > 0.15 THEN round((billed * (0.7 + random() * 0.25))::numeric, 2) ELSE 0 END,
    round((billed * (0.1 + random() * 0.3))::numeric, 2),
    CASE WHEN random() < 0.12 THEN
        (ARRAY['Not covered','Prior auth required','Out of network','Exceeded benefit limit','Missing documentation'])[1 + floor(random()*5)::int]
    ELSE NULL END,
    CASE WHEN random() > 0.3 THEN a.scheduled_at + INTERVAL '1 day' * (10 + floor(random()*20)::int) ELSE NULL END
FROM hc.appointments a
JOIN hc.insurance_policies ip ON ip.patient_id = a.patient_id
CROSS JOIN LATERAL (SELECT round((150 + random() * 3000)::numeric, 2) AS billed) b
WHERE a.status = 'completed' AND random() < 0.75
ON CONFLICT DO NOTHING;

-- Claim Items
INSERT INTO hc.claim_items (claim_id, service, cpt_code, billed_amount, approved_amount, is_covered)
SELECT
    c.id,
    (ARRAY['Office Visit','Lab Work','X-Ray','MRI Scan','Blood Panel','Consultation',
           'Physical Therapy','Vaccination','Ultrasound','EKG'])[1 + floor(random()*10)::int],
    (ARRAY['99213','80053','71046','70553','85025','99244','97110','90686','76700','93000'])[1 + floor(random()*10)::int],
    round((50 + random() * 500)::numeric, 2),
    round((40 + random() * 400)::numeric, 2),
    random() > 0.1
FROM hc.claims c
CROSS JOIN generate_series(1, 1 + floor(random()*3)::int);
