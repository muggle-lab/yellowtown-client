BEGIN;

DO $roles$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'kindergarten_app_reader') THEN
        CREATE ROLE kindergarten_app_reader NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'kindergarten_review_admin') THEN
        CREATE ROLE kindergarten_review_admin NOLOGIN;
    END IF;
END
$roles$;

CREATE SCHEMA IF NOT EXISTS kindergarten_content;
CREATE SCHEMA IF NOT EXISTS kindergarten_internal;

CREATE TABLE IF NOT EXISTS kindergarten_content.summaries (
    kindergarten_code text PRIMARY KEY,
    name text NOT NULL,
    address text NOT NULL,
    status text NOT NULL CHECK (status IN ('ok', 'insufficient')),
    one_line_summary text CHECK (char_length(one_line_summary) <= 130),
    facility text CHECK (char_length(facility) <= 200),
    education text CHECK (char_length(education) <= 200),
    communication text CHECK (char_length(communication) <= 200),
    commute_safety text CHECK (char_length(commute_safety) <= 200),
    care_vacation text CHECK (char_length(care_vacation) <= 200),
    CHECK ((status = 'ok') = (one_line_summary IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS kindergarten_internal.review_flags (
    kindergarten_code text NOT NULL REFERENCES kindergarten_content.summaries,
    source_post_number integer NOT NULL CHECK (source_post_number > 0),
    source_url text NOT NULL CHECK (source_url ~ '^https?://'),
    finding text NOT NULL CHECK (char_length(finding) BETWEEN 1 AND 500),
    review_status text NOT NULL DEFAULT 'pending'
        CHECK (review_status IN ('pending', 'reviewed', 'dismissed')),
    reviewed_at timestamptz,
    reviewed_by text,
    review_notes text,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (kindergarten_code, source_url, finding)
);

REVOKE ALL ON SCHEMA kindergarten_content, kindergarten_internal FROM PUBLIC;
REVOKE ALL ON TABLE kindergarten_content.summaries, kindergarten_internal.review_flags FROM PUBLIC;
REVOKE ALL ON SCHEMA kindergarten_internal FROM kindergarten_app_reader;
REVOKE ALL ON TABLE kindergarten_internal.review_flags FROM kindergarten_app_reader;
GRANT USAGE ON SCHEMA kindergarten_content TO kindergarten_app_reader, kindergarten_review_admin;
GRANT SELECT ON kindergarten_content.summaries TO kindergarten_app_reader, kindergarten_review_admin;
GRANT USAGE ON SCHEMA kindergarten_internal TO kindergarten_review_admin;
GRANT SELECT ON kindergarten_internal.review_flags TO kindergarten_review_admin;
GRANT UPDATE (review_status, reviewed_at, reviewed_by, review_notes)
    ON kindergarten_internal.review_flags TO kindergarten_review_admin;

ALTER TABLE kindergarten_internal.review_flags ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS review_admin_access ON kindergarten_internal.review_flags;
CREATE POLICY review_admin_access ON kindergarten_internal.review_flags
    FOR ALL TO kindergarten_review_admin USING (true) WITH CHECK (true);

DO $verify$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_roles AS roles
        WHERE roles.rolname IN ('anon', 'authenticated', 'authenticator', 'service_role')
          AND (
            has_schema_privilege(roles.rolname, 'kindergarten_internal', 'USAGE')
            OR has_table_privilege(roles.rolname, 'kindergarten_internal.review_flags', 'SELECT')
          )
    ) THEN
        RAISE EXCEPTION 'Unexpected existing role grant on new review schema or table';
    END IF;
END
$verify$;
COMMIT;
