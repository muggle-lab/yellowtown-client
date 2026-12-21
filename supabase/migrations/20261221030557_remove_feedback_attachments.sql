-- Preserve existing submissions and the environment-specific Slack title.
revoke insert (photo) on public.app_feedback from authenticated;

do $migration$
declare
  prefix text := case when position('[DEV]' in pg_get_functiondef(
    'private.feedback_slack_text(uuid)'::regprocedure)) > 0 then '[DEV] ' else '' end;
begin
  execute format($ddl$
    create or replace function private.feedback_slack_text(target uuid) returns text
    language sql stable set search_path = '' as $fn$
      select format(E'💌 %s노란동네 · 새로운 의견이 도착했어요\n%%s KST\n\n%%s',
        to_char(created_at at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI'), body)
      from public.app_feedback where id = target;
    $fn$
  $ddl$, prefix);
end
$migration$;
