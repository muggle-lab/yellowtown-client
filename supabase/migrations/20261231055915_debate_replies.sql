alter table public.parenting_comments
  add column parent_id uuid references public.parenting_comments on delete cascade,
  add column reply_to_comment_id uuid references public.parenting_comments on delete set null;
create index parenting_parent on public.parenting_comments(parent_id);
create index parenting_reply_target on public.parenting_comments(reply_to_comment_id);
grant insert(reply_to_comment_id) on public.parenting_comments to authenticated;

create function private.prepare_debate_reply() returns trigger
language plpgsql security definer set search_path='' as $$
declare target public.parenting_comments;
begin
  select * into target from public.parenting_comments
    where id=new.reply_to_comment_id and day=new.day for key share;
  if not found or exists(select from public.user_blocks b where
      (b.blocker_id=new.author_id and b.blocked_id=target.author_id) or
      (b.blocked_id=new.author_id and b.blocker_id=target.author_id)) then
    raise exception 'reply target unavailable';
  end if;
  new.parent_id:=coalesce(target.parent_id,target.id);
  return new;
end $$;
create trigger prepare_debate_reply before insert on public.parenting_comments
for each row when(new.reply_to_comment_id is not null) execute function private.prepare_debate_reply();

create view public.debate_threads with (security_invoker=true) as
select c.*,coalesce(p.created_at,c.created_at) as root_time,coalesce(c.parent_id,c.id) as root_id,
       c.parent_id is not null as is_reply
from public.parenting_comments c left join public.parenting_comments p on p.id=c.parent_id
where c.parent_id is null or p.id is not null;
grant select on public.debate_threads to anon,authenticated;
create or replace view public.parenting_history with (security_invoker=true) as
select t.day,t.title,t.intro,count(c.id) as comment_count,max(c.created_at) as last_comment_at,now() as server_time
from public.parenting_topics t left join public.debate_threads c on c.day=t.day
where t.day<(now() at time zone 'UTC')::date group by t.day;

create table private.debate_reply_jobs (
  event_id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.parenting_comments on delete cascade,
  generation uuid not null references private.push_devices(generation) on delete cascade,
  created_at timestamptz not null default now(),
  due timestamptz not null default now(),
  attempt int not null default 0,
  status text not null default 'pending',
  unique(comment_id,generation)
);
revoke all on private.debate_reply_jobs from public,anon,authenticated;
create index debate_reply_device on private.debate_reply_jobs(generation);
create index debate_reply_due on private.debate_reply_jobs(due) where status='pending';

create function private.dispatch_debate_reply() returns void language sql security definer set search_path='' as $$
  select net.http_post(
    url := (select regexp_replace(decrypted_secret,'/community-push/?$','/debate-push') from vault.decrypted_secrets where name='community_push_url'),
    headers := jsonb_build_object('Content-Type','application/json','x-push-secret',
      (select decrypted_secret from vault.decrypted_secrets where name='community_push_secret')),
    body := '{"replies":true}'::jsonb,timeout_milliseconds := 30000)
  where exists(select from private.debate_reply_jobs where status='pending' and due<=now())
    and exists(select from cron.job where jobname='debate-replies' and active);
$$;
create function private.queue_debate_reply() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into private.debate_reply_jobs(comment_id,generation)
    select new.id,d.generation from public.parenting_comments t
    join private.push_devices d on d.owner=t.author_id and d.debate_capable
    join private.push_preferences p on p.owner=d.owner and p.replies
    where t.id=new.reply_to_comment_id and t.author_id<>new.author_id;
  if found then
    begin perform private.dispatch_debate_reply();
    exception when others then raise warning 'debate push deferred %',SQLSTATE; end;
  end if;
  return null;
end $$;
create trigger queue_debate_reply after insert on public.parenting_comments
for each row when(new.reply_to_comment_id is not null) execute function private.queue_debate_reply();

create function public.claim_debate_reply_push()
returns table(event_id uuid,generation uuid,token text,attempt int,day date,comment_id uuid,kind text)
language sql security definer set search_path='' as $$
 with batch as (
 select j.event_id,d.token,c.day,
   pref.replies and d.debate_capable and d.owner=t.author_id and d.owner<>c.author_id
   and j.attempt<4 and j.created_at>now()-interval '1 hour'
   and not exists(select from public.user_blocks b where
     (b.blocker_id=d.owner and b.blocked_id in (c.author_id,r.author_id)) or
     (b.blocked_id=d.owner and b.blocker_id in (c.author_id,r.author_id))) as ok
 from private.debate_reply_jobs j join private.push_devices d using(generation)
 join private.push_preferences pref on pref.owner=d.owner
 join public.parenting_comments c on c.id=j.comment_id
 join public.parenting_comments r on r.id=c.parent_id
 left join public.parenting_comments t on t.id=c.reply_to_comment_id
 where j.status='pending' and j.due<=now()
 order by j.due limit 40 for update of j skip locked
 ), claimed as (
 update private.debate_reply_jobs j set attempt=j.attempt+1,due=now()+interval '2 minutes',
 status=case when b.ok then 'pending' else 'skipped' end
 from batch b where j.event_id=b.event_id returning j.*,b.token,b.day)
 select x.event_id,x.generation,x.token,x.attempt,x.day,x.comment_id,'debate_reply'::text
 from claimed x where x.status='pending';
$$;
create function public.finish_debate_reply_push(p_event uuid,p_attempt int,p_token text,p_result text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_result='invalid' then
    delete from private.push_devices d using private.debate_reply_jobs j where j.event_id=p_event
      and j.generation=d.generation and j.attempt=p_attempt and d.token=p_token and j.status='pending';
  end if;
  update private.debate_reply_jobs set status=case
    when p_result='sent' then 'sent'
    when p_result in ('retry','invalid') and attempt<4 then 'pending' else 'failed' end,
    due=now()+make_interval(mins=> (array[1,5,30,30])[attempt])
  where event_id=p_event and attempt=p_attempt and status='pending';
end $$;
revoke all on function private.prepare_debate_reply,private.dispatch_debate_reply,private.queue_debate_reply,
 public.claim_debate_reply_push,public.finish_debate_reply_push from public,anon,authenticated;
grant execute on function public.claim_debate_reply_push,public.finish_debate_reply_push to service_role;
select cron.schedule('debate-replies','* * * * *',$job$
 delete from private.debate_reply_jobs where created_at<now()-interval '1 day';
 select private.dispatch_debate_reply() where exists(
   select from private.debate_reply_jobs where status='pending' and due<=now()
    and (attempt>0 or created_at<=now()-interval '1 minute'));
$job$);
