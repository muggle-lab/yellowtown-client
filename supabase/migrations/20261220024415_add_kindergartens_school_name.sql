SET LOCAL lock_timeout = '1s';
ALTER TABLE public.kindergartens
  ADD COLUMN school_name text GENERATED ALWAYS AS (disclosure ->> 'name') STORED;
CREATE INDEX kindergartens_school_name_idx ON public.kindergartens (school_name);
ANALYZE public.kindergartens (school_name);
NOTIFY pgrst, 'reload schema';
