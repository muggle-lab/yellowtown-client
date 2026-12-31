alter table private.push_preferences add column debates boolean not null default false;
alter table private.push_devices add column debate_capable boolean not null default false;
create function public.community_push_settings_v2(p_install uuid, p_token text default null,
  p_comments boolean default null, p_replies boolean default null, p_remove boolean default false,p_debates boolean default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  u uuid := auth.uid();
  prefs private.push_preferences;
  g uuid;
begin
  if u is null then raise exception 'login required'; end if;
  -- Installation is a random local secret. Clear stale bindings even when
  -- the next account has not opted in or the last logout happened offline.
  delete from private.push_devices where installation=p_install and owner<>u;
  if p_comments is not null and p_replies is not null then
    insert into private.push_preferences as pref(owner,comments,replies,debates) values(u,p_comments,p_replies,coalesce(p_debates,false))
    on conflict(owner) do update set comments=p_comments,replies=p_replies,debates=coalesce(p_debates,pref.debates);
  end if;
  select * into prefs from private.push_preferences where owner=u;
  if p_remove then
    delete from private.push_devices where installation=p_install and owner=u;
  elsif p_token is not null then
    delete from private.push_devices where (installation=p_install or token=p_token)
      and (owner<>u or installation<>p_install);
    if prefs.comments or prefs.replies or prefs.debates then
      insert into private.push_devices(installation,owner,token,debate_capable) values(p_install,u,p_token,true)
      on conflict(installation) do update set token=p_token,debate_capable=true where push_devices.owner=u
      returning generation into g;
    end if;
  end if;
  if not (prefs.comments or prefs.replies or prefs.debates) then
    delete from private.push_devices where owner=u;
  end if;
  return jsonb_build_object('comments',prefs.comments,'replies',prefs.replies,'debates',prefs.debates,'generation',g);
end $$;
revoke all on function public.community_push_settings_v2 from public,anon;
grant execute on function public.community_push_settings_v2 to authenticated;
create table private.debate_jobs(
 event_id uuid primary key default gen_random_uuid(),
 day date not null references public.parenting_topics on delete cascade,
 generation uuid not null references private.push_devices(generation) on delete cascade,
 due timestamptz not null default now(),
 attempt int not null default 0,
 status text not null default 'pending',
 unique(day,generation)
);
create index debate_jobs_generation on private.debate_jobs(generation);
create index debate_jobs_due on private.debate_jobs(due) where status='pending';
revoke all on private.debate_jobs from public,anon,authenticated;

create function private.enqueue_debate() returns void language sql set search_path='' as $$
 delete from private.debate_jobs where day < (now() at time zone 'UTC')::date - 7;
 insert into private.debate_jobs(day,generation)
 select t.day,d.generation from public.parenting_topics t
 cross join private.push_devices d join private.push_preferences p on d.owner=p.owner
 where t.day=(now() at time zone 'UTC')::date and d.debate_capable and p.debates
 on conflict(day,generation) do nothing;
$$;

create function public.claim_debate_push()
returns table(event_id uuid,generation uuid,token text,attempt int,day date,title text,kind text)
language sql security definer set search_path='' as $$
 with batch as (
 select j.event_id,d.token,t.title,
   p.debates and d.debate_capable and j.attempt<4 and
   j.day=(now() at time zone 'UTC')::date and (now() at time zone 'UTC')::time < time '01:00' as ok
 from private.debate_jobs j join private.push_devices d using(generation)
 join private.push_preferences p on p.owner=d.owner join public.parenting_topics t on t.day=j.day
 where j.status='pending' and j.due<=now()
 order by j.due limit 40 for update of j skip locked
 ), claimed as (
 update private.debate_jobs j set attempt=j.attempt+1,due=now()+interval '2 minutes',
 status=case when b.ok then 'pending' else 'skipped' end
 from batch b where j.event_id=b.event_id returning j.*,b.token,b.title)
 select x.event_id,x.generation,x.token,x.attempt,x.day,x.title,'parenting_debate'::text
 from claimed x where x.status='pending';
$$;
create function public.finish_debate_push(p_event uuid,p_attempt int,p_token text,p_result text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_result='invalid' then
    delete from private.push_devices d using private.debate_jobs j where j.event_id=p_event
      and j.generation=d.generation and j.attempt=p_attempt and d.token=p_token and j.status='pending';
  end if;
  update private.debate_jobs set status=case
    when p_result='sent' then 'sent'
    when p_result in ('retry','invalid') and attempt<4 then 'pending' else 'failed' end,
    due=now()+make_interval(mins=> (array[1,5,30,30])[attempt])
  where event_id=p_event and attempt=p_attempt and status='pending';
end $$;

revoke all on function public.claim_debate_push,public.finish_debate_push,private.enqueue_debate from public,anon,authenticated;
grant execute on function public.claim_debate_push,public.finish_debate_push to service_role;

create function private.dispatch_debate() returns void language plpgsql set search_path='' as $$
begin
 if exists(select from private.debate_jobs where status='pending' and due<=now()) then
   perform net.http_post(
     url := (select regexp_replace(decrypted_secret,'/community-push/?$','/debate-push') from vault.decrypted_secrets where name='community_push_url'),
     headers := jsonb_build_object('Content-Type','application/json','x-push-secret',
       (select decrypted_secret from vault.decrypted_secrets where name='community_push_secret')),
     body := '{}'::jsonb,timeout_milliseconds := 30000);
 end if;
end $$;
revoke all on function private.dispatch_debate from public,anon,authenticated;
-- pg_cron UTC midnight = 09:00 KST. Dispatch after enqueue commits.
select cron.schedule('debate-push','0-59 0 * * *',$job$
 do $tick$
 begin
   if extract(minute from now() at time zone 'UTC')=0 then perform private.enqueue_debate(); end if;
   perform private.dispatch_debate();
 end $tick$;
$job$);
