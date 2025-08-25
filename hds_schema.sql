
-- Healthcare Data System (HDS) - PostgreSQL Schema (MVP)
-- Author: ChatGPT
-- Notes:
--  - Uses UUID primary keys
--  - Timestamps in UTC
--  - Basic RBAC
--  - Designed for offline sync (created_at/updated_at + soft delete)

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ========================
-- Core / RBAC
-- ========================

CREATE TABLE IF NOT EXISTS facilities (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    type TEXT CHECK (type IN ('CLINIC','HOSPITAL','PHARMACY','LAB')) DEFAULT 'CLINIC',
    country TEXT,
    region TEXT,
    city TEXT,
    address TEXT,
    phone TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS roles (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code TEXT UNIQUE NOT NULL, -- ADMIN, CLINICIAN, NURSE, RECEPTION, PATIENT, PHARMACY, LAB_TECH
    name TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    facility_id UUID REFERENCES facilities(id) ON DELETE SET NULL,
    email TEXT UNIQUE,
    phone TEXT,
    password_hash TEXT NOT NULL,
    first_name TEXT NOT NULL,
    last_name TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_users_facility ON users(facility_id);

CREATE TABLE IF NOT EXISTS user_roles (
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    role_id UUID REFERENCES roles(id) ON DELETE CASCADE,
    PRIMARY KEY (user_id, role_id)
);

-- ========================
-- Patients & Clinical
-- ========================

CREATE TABLE IF NOT EXISTS patients (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    facility_id UUID REFERENCES facilities(id) ON DELETE SET NULL,
    national_id TEXT,             -- optional national identifier
    patient_code TEXT,            -- human-readable code per facility
    qr_token UUID UNIQUE DEFAULT uuid_generate_v4(), -- used for QR linking
    first_name TEXT NOT NULL,
    last_name TEXT NOT NULL,
    sex TEXT CHECK (sex IN ('M','F','O')),
    date_of_birth DATE,
    phone TEXT,
    email TEXT,
    address TEXT,
    blood_type TEXT,
    allergies TEXT,
    emergency_contact_name TEXT,
    emergency_contact_phone TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_patients_facility ON patients(facility_id);
CREATE INDEX IF NOT EXISTS idx_patients_name ON patients(last_name, first_name);
CREATE INDEX IF NOT EXISTS idx_patients_code ON patients(patient_code);

CREATE TABLE IF NOT EXISTS encounters (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    patient_id UUID NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    facility_id UUID REFERENCES facilities(id) ON DELETE SET NULL,
    clinician_id UUID REFERENCES users(id) ON DELETE SET NULL,
    encounter_date TIMESTAMPTZ NOT NULL DEFAULT now(),
    type TEXT CHECK (type IN ('OUTPATIENT','INPATIENT','EMERGENCY','FOLLOWUP')) DEFAULT 'OUTPATIENT',
    chief_complaint TEXT,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_encounters_patient ON encounters(patient_id, encounter_date DESC);

CREATE TABLE IF NOT EXISTS diagnoses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    encounter_id UUID NOT NULL REFERENCES encounters(id) ON DELETE CASCADE,
    code TEXT,          -- ICD-10/SNOMED optional
    description TEXT NOT NULL,
    is_primary BOOLEAN DEFAULT false
);

CREATE TABLE IF NOT EXISTS observations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    encounter_id UUID NOT NULL REFERENCES encounters(id) ON DELETE CASCADE,
    name TEXT NOT NULL,           -- e.g., 'BP', 'Temperature'
    value_text TEXT,
    value_numeric DOUBLE PRECISION,
    value_unit TEXT,
    taken_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS medications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    form TEXT,        -- tablet, syrup
    strength TEXT
);

CREATE TABLE IF NOT EXISTS prescriptions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    encounter_id UUID NOT NULL REFERENCES encounters(id) ON DELETE CASCADE,
    prescribed_by UUID REFERENCES users(id) ON DELETE SET NULL,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS prescription_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    prescription_id UUID NOT NULL REFERENCES prescriptions(id) ON DELETE CASCADE,
    medication_id UUID REFERENCES medications(id),
    medication_name TEXT,             -- in case medication not in catalog
    dosage TEXT,                      -- e.g., 500mg
    frequency TEXT,                   -- e.g., 1-0-1
    duration_days INTEGER,
    instructions TEXT
);

-- Labs
CREATE TABLE IF NOT EXISTS lab_tests_catalog (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code TEXT UNIQUE,
    name TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS lab_orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    encounter_id UUID NOT NULL REFERENCES encounters(id) ON DELETE CASCADE,
    ordered_by UUID REFERENCES users(id) ON DELETE SET NULL,
    status TEXT CHECK (status IN ('ORDERED','COLLECTED','COMPLETED','CANCELLED')) DEFAULT 'ORDERED',
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS lab_order_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lab_order_id UUID NOT NULL REFERENCES lab_orders(id) ON DELETE CASCADE,
    test_catalog_id UUID REFERENCES lab_tests_catalog(id),
    test_name TEXT
);

CREATE TABLE IF NOT EXISTS lab_results (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lab_order_item_id UUID NOT NULL REFERENCES lab_order_items(id) ON DELETE CASCADE,
    result_value TEXT,
    result_unit TEXT,
    reference_range TEXT,
    result_date TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Appointments
CREATE TABLE IF NOT EXISTS appointments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    patient_id UUID NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    facility_id UUID REFERENCES facilities(id) ON DELETE SET NULL,
    scheduled_for TIMESTAMPTZ NOT NULL,
    reason TEXT,
    status TEXT CHECK (status IN ('SCHEDULED','CHECKED_IN','COMPLETED','CANCELLED','NO_SHOW')) DEFAULT 'SCHEDULED',
    created_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_appointments_facility ON appointments(facility_id, scheduled_for);
CREATE INDEX IF NOT EXISTS idx_appointments_patient ON appointments(patient_id, scheduled_for DESC);

-- Files (e.g., scans, documents)
CREATE TABLE IF NOT EXISTS files (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    patient_id UUID REFERENCES patients(id) ON DELETE CASCADE,
    encounter_id UUID REFERENCES encounters(id) ON DELETE SET NULL,
    file_name TEXT NOT NULL,
    mime_type TEXT NOT NULL,
    storage_path TEXT NOT NULL,
    uploaded_by UUID REFERENCES users(id),
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Consent & Access Grants
CREATE TABLE IF NOT EXISTS access_grants (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    patient_id UUID NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    grantee_user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    scope TEXT, -- e.g., 'READ', 'READ_WRITE'
    expires_at TIMESTAMPTZ
);

-- Audit (basic trail)
CREATE TABLE IF NOT EXISTS audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id),
    action TEXT NOT NULL,          -- e.g., PATIENT_CREATE
    entity_type TEXT NOT NULL,     -- e.g., 'patient'
    entity_id UUID,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Sync support
CREATE TABLE IF NOT EXISTS device_sync_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    device_id TEXT NOT NULL,       -- mobile device identifier
    user_id UUID REFERENCES users(id),
    last_synced_at TIMESTAMPTZ,
    token TEXT UNIQUE NOT NULL,    -- for delta sync
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Helpful seed data
INSERT INTO roles (id, code, name) VALUES
    (uuid_generate_v4(), 'ADMIN', 'Administrator'),
    (uuid_generate_v4(), 'CLINICIAN', 'Clinician/Doctor'),
    (uuid_generate_v4(), 'NURSE', 'Nurse'),
    (uuid_generate_v4(), 'RECEPTION', 'Reception/Front Desk'),
    (uuid_generate_v4(), 'PATIENT', 'Patient'),
    (uuid_generate_v4(), 'PHARMACY', 'Pharmacy'),
    (uuid_generate_v4(), 'LAB_TECH', 'Lab Technician')
ON CONFLICT DO NOTHING;
