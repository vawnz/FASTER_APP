-- ============================================================
-- FASTER (First-Aid Service Team Emergency Response)
-- Supabase PostgreSQL Database Setup & Repair Migration
-- ============================================================
-- Run this SQL in the Supabase SQL Editor:
-- Dashboard -> Project -> SQL Editor -> New Query -> Run
-- ============================================================

-- 1. Students Table (fast_stud_info)
CREATE TABLE IF NOT EXISTS public.fast_stud_info (
    stud_id BIGINT PRIMARY KEY,
    stud_fn VARCHAR(50) NOT NULL,
    stud_mi VARCHAR(10) DEFAULT 'N/A',
    stud_ln VARCHAR(50) NOT NULL,
    stud_user VARCHAR(50) UNIQUE NOT NULL,
    stud_password VARCHAR(100) NOT NULL,
    stud_program VARCHAR(50) NOT NULL,
    stud_yrlevel VARCHAR(20) NOT NULL,
    stud_section VARCHAR(20) NOT NULL,
    stud_phoneno VARCHAR(20) NOT NULL,
    user_role VARCHAR(20) DEFAULT 'STUDENT',
    is_distress BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Ensure user_role and is_distress exist if table was already created
ALTER TABLE public.fast_stud_info ADD COLUMN IF NOT EXISTS user_role VARCHAR(20) DEFAULT 'STUDENT';
ALTER TABLE public.fast_stud_info ADD COLUMN IF NOT EXISTS is_distress BOOLEAN DEFAULT FALSE;

-- 2. Distress Records Table (fast_stud_record)
-- Separates `user_role` (STUDENT / FACULTY / STAFF) from `distress_loc` (where the distress signal was sent).
CREATE TABLE IF NOT EXISTS public.fast_stud_record (
    id BIGSERIAL PRIMARY KEY,
    stud_id BIGINT NOT NULL,
    stud_name VARCHAR(120) NOT NULL,
    stud_program VARCHAR(50),
    stud_yrlevel VARCHAR(20),
    stud_section VARCHAR(20),
    user_role VARCHAR(20) DEFAULT 'STUDENT',
    distress_loc TEXT,
    stud_status VARCHAR(50) DEFAULT 'ACTIVE DISTRESS',
    room_name VARCHAR(100),
    floor INT DEFAULT 0,
    stud_reqtime TIMESTAMPTZ DEFAULT NOW()
);

-- Ensure all columns exist on fast_stud_record if previously created
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS stud_status VARCHAR(50) DEFAULT 'ACTIVE DISTRESS';
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS user_role VARCHAR(20) DEFAULT 'STUDENT';
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS distress_loc TEXT;
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS room_name VARCHAR(100);
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS floor INT DEFAULT 0;
ALTER TABLE public.fast_stud_record ADD COLUMN IF NOT EXISTS stud_reqtime TIMESTAMPTZ DEFAULT NOW();

-- Migrate any legacy JSON location payloads out of `user_role` into `distress_loc`
-- and restore `user_role` to the user's clean role (STUDENT / FACULTY / STAFF).
UPDATE public.fast_stud_record r
SET
    distress_loc = CASE
        WHEN r.distress_loc IS NULL AND r.user_role LIKE '{%}' THEN r.user_role
        ELSE r.distress_loc
    END,
    user_role = COALESCE(
        (SELECT i.user_role FROM public.fast_stud_info i WHERE i.stud_id = r.stud_id LIMIT 1),
        CASE WHEN r.user_role LIKE '{%}' THEN 'STUDENT' ELSE COALESCE(NULLIF(TRIM(r.user_role), ''), 'STUDENT') END
    )
WHERE r.user_role LIKE '{%}' OR r.user_role IS NULL;

-- 3. Emergency Request Log (user_request)
CREATE TABLE IF NOT EXISTS public.user_request (
    id BIGSERIAL PRIMARY KEY,
    stud_id BIGINT,
    stud_name VARCHAR(120) NOT NULL,
    stud_program VARCHAR(50),
    user_reqtime TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.user_request ADD COLUMN IF NOT EXISTS user_reqtime TIMESTAMPTZ DEFAULT NOW();

-- 3b. Separate User Email Table (fast_stud_email)
-- Students require @cvsu.edu.ph (enforced by app), while Faculty & Staff may use any valid email.
CREATE TABLE IF NOT EXISTS public.fast_stud_email (
    id BIGSERIAL PRIMARY KEY,
    stud_id BIGINT UNIQUE NOT NULL REFERENCES public.fast_stud_info(stud_id) ON DELETE CASCADE,
    stud_user VARCHAR(50) NOT NULL,
    stud_email VARCHAR(120) UNIQUE NOT NULL
        CHECK (LOWER(stud_email) ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
    firebase_uid VARCHAR(128),
    email_verified BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Relax any legacy @cvsu.edu.ph-only CHECK constraint on existing databases so Faculty & Staff can use any email
ALTER TABLE public.fast_stud_email DROP CONSTRAINT IF EXISTS fast_stud_email_stud_email_check;
ALTER TABLE public.fast_stud_email
    ADD CONSTRAINT fast_stud_email_stud_email_check
    CHECK (LOWER(stud_email) ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$');

-- 3c. Separate Stakeholder Table for Faculty & Staff (up to 10-character VARCHAR IDs)
-- Preserves fast_stud_info while storing native up-to-10-char VARCHAR IDs and any valid email.
CREATE TABLE IF NOT EXISTS public.fast_stakeholder_info (
    stakeholder_id VARCHAR(10) PRIMARY KEY
        CHECK (CHAR_LENGTH(stakeholder_id) BETWEEN 1 AND 10),
    stud_id_ref BIGINT UNIQUE REFERENCES public.fast_stud_info(stud_id) ON DELETE CASCADE,
    stakeholder_type VARCHAR(20) NOT NULL
        CHECK (stakeholder_type IN ('FACULTY', 'STAFF')),
    first_name VARCHAR(50) NOT NULL,
    middle_initial VARCHAR(10) DEFAULT 'N/A',
    last_name VARCHAR(50) NOT NULL,
    department VARCHAR(80) DEFAULT 'CvSU-CCC',
    username VARCHAR(50) UNIQUE NOT NULL,
    email VARCHAR(120) UNIQUE NOT NULL
        CHECK (LOWER(email) ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.fast_stakeholder_info DROP CONSTRAINT IF EXISTS fast_stakeholder_info_stakeholder_id_check;
ALTER TABLE public.fast_stakeholder_info
    ADD CONSTRAINT fast_stakeholder_info_stakeholder_id_check
    CHECK (CHAR_LENGTH(stakeholder_id) BETWEEN 1 AND 10);

ALTER TABLE public.fast_stakeholder_info DROP CONSTRAINT IF EXISTS fast_stakeholder_info_email_check;
ALTER TABLE public.fast_stakeholder_info
    ADD CONSTRAINT fast_stakeholder_info_email_check
    CHECK (LOWER(email) ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$');

-- 3d. Device Push Notification Tokens Table (fast_device_tokens)
-- Stores FCM device tokens for Android APKs and Web browsers per user/admin role.
CREATE TABLE IF NOT EXISTS public.fast_device_tokens (
    id BIGSERIAL PRIMARY KEY,
    fcm_token TEXT UNIQUE NOT NULL,
    stud_id VARCHAR(50) NOT NULL,
    stud_id_num BIGINT,
    user_role VARCHAR(20) NOT NULL DEFAULT 'STUDENT',
    platform VARCHAR(20) NOT NULL DEFAULT 'android',
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_fast_device_tokens_role ON public.fast_device_tokens (user_role);
CREATE INDEX IF NOT EXISTS idx_fast_device_tokens_stud_id ON public.fast_device_tokens (stud_id);

-- 4. Safely drop any legacy broken triggers referencing old schema
DROP TRIGGER IF EXISTS trigger_sync_distress ON public.fast_stud_info;
DROP TRIGGER IF EXISTS trigger_auto_record ON public.fast_stud_info;
DROP FUNCTION IF EXISTS public.fn_sync_distress_record();

-- 5. Enable Row Level Security (RLS) & Grant Access for Anon role
ALTER TABLE public.fast_stud_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fast_stud_record ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_request ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fast_stud_email ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fast_stakeholder_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fast_device_tokens ENABLE ROW LEVEL SECURITY;

-- Allow anon read/write policies
DO $$
BEGIN
    DROP POLICY IF EXISTS "Anon public full access fast_stud_info" ON public.fast_stud_info;
    CREATE POLICY "Anon public full access fast_stud_info" ON public.fast_stud_info FOR ALL USING (true) WITH CHECK (true);

    DROP POLICY IF EXISTS "Anon public full access fast_stud_record" ON public.fast_stud_record;
    CREATE POLICY "Anon public full access fast_stud_record" ON public.fast_stud_record FOR ALL USING (true) WITH CHECK (true);

    DROP POLICY IF EXISTS "Anon public full access user_request" ON public.user_request;
    CREATE POLICY "Anon public full access user_request" ON public.user_request FOR ALL USING (true) WITH CHECK (true);

    DROP POLICY IF EXISTS "Anon public full access fast_stud_email" ON public.fast_stud_email;
    CREATE POLICY "Anon public full access fast_stud_email" ON public.fast_stud_email FOR ALL USING (true) WITH CHECK (true);

    DROP POLICY IF EXISTS "Anon public full access fast_stakeholder_info" ON public.fast_stakeholder_info;
    CREATE POLICY "Anon public full access fast_stakeholder_info" ON public.fast_stakeholder_info FOR ALL USING (true) WITH CHECK (true);

    DROP POLICY IF EXISTS "Anon public full access fast_device_tokens" ON public.fast_device_tokens;
    CREATE POLICY "Anon public full access fast_device_tokens" ON public.fast_device_tokens FOR ALL USING (true) WITH CHECK (true);
END
$$;

-- 6. Enable Realtime Replication for distress sync
ALTER PUBLICATION supabase_realtime ADD TABLE public.fast_stud_info;
ALTER PUBLICATION supabase_realtime ADD TABLE public.fast_stud_record;
ALTER PUBLICATION supabase_realtime ADD TABLE public.user_request;
