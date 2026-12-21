SET LOCAL lock_timeout = '1s';
CREATE INDEX kindergartens_disclosure_name_idx
  ON public.kindergartens ((disclosure ->> 'name'));
