-- Run only after configuring Vault and explicitly enabling production delivery.
create extension if not exists pg_net;
select cron.schedule('community-push','15 seconds',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='community_push_url'),
    headers := jsonb_build_object('Content-Type','application/json','x-push-secret',
      (select decrypted_secret from vault.decrypted_secrets where name='community_push_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 30000
  ) where exists(select from private.push_jobs where status='pending' and due<=now())
    or exists(select from private.push_jobs where created_at<now()-interval '1 day');
$job$);
