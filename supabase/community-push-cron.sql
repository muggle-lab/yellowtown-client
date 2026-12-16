-- Opt in per environment after setting Vault keys and enabling delivery.
begin;
create extension if not exists pg_net;

create or replace function private.request_community_push()
returns bigint language sql security definer set search_path='' as $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='community_push_url'),
    headers := jsonb_build_object('Content-Type','application/json','x-push-secret',
      (select decrypted_secret from vault.decrypted_secrets where name='community_push_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 30000
  );
$$;
revoke all on function private.request_community_push() from public,anon,authenticated;

-- One request per insert statement, even when a recipient has multiple devices.
-- pg_net only sends after commit. Keep the comment if enqueueing HTTP fails.
create or replace function private.dispatch_community_push()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if exists(select from new_jobs where status='pending' and due<=now())
     and exists(select from cron.job where jobname='community-push' and active and username=current_user)
  then
    perform private.request_community_push();
  end if;
  return null;
exception when others then
  raise warning 'Community push deferred (SQLSTATE %)', SQLSTATE;
  return null;
end $$;
revoke all on function private.dispatch_community_push() from public,anon,authenticated;

create or replace trigger dispatch_community_push after insert on private.push_jobs
referencing new table as new_jobs for each statement
execute function private.dispatch_community_push();

-- Recover missed requests and retries, and clean up old records.
select cron.schedule('community-push','* * * * *',$job$
  select private.request_community_push()
  where exists(select from private.push_jobs where status='pending' and due<=now()
    and (attempt>0 or created_at<=now()-interval '1 minute'))
    or exists(select from private.push_jobs where created_at<now()-interval '1 day');
$job$);
commit;
