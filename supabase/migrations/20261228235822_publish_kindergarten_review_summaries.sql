BEGIN;

-- This view only reads the curated summary table. The private review table
-- remains outside the REST API and is never referenced here.
CREATE VIEW public.public_kindergarten_review_summaries
WITH (security_barrier = true, security_invoker = false) AS
SELECT kindergarten_code, one_line_summary, facility, education,
       communication, commute_safety, care_vacation
FROM kindergarten_content.summaries
WHERE status = 'ok'
  AND nullif(btrim(one_line_summary), '') IS NOT NULL;

REVOKE ALL ON public.public_kindergarten_review_summaries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.public_kindergarten_review_summaries TO anon, authenticated;

COMMIT;
