alter table public.community_comments add column reply_to_comment_id uuid
  references public.community_comments(id) on delete set null;
create index community_reply_target on public.community_comments(reply_to_comment_id);
grant insert(reply_to_comment_id) on public.community_comments to authenticated;

create table private.push_preferences (
  owner uuid primary key references auth.users on delete cascade,
  comments boolean not null, replies boolean not null
);
create table private.push_devices (
  installation uuid primary key,
  owner uuid not null references auth.users on delete cascade,
  generation uuid unique not null default gen_random_uuid(),
  token text unique not null check(length(token) between 20 and 4096)
);
create index push_owner on private.push_devices(owner);
create table private.push_jobs (
  event_id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.community_comments on delete cascade,
  generation uuid not null references private.push_devices(generation) on delete cascade,
  created_at timestamptz not null default now(),
  due timestamptz not null default now(),
  attempt int not null default 0,
  status text not null default 'pending',
  unique(comment_id,generation)
);
create index push_due on private.push_jobs(due) where status='pending';
create index push_device_jobs on private.push_jobs(generation);
revoke all on private.push_preferences,private.push_devices,private.push_jobs from public,anon,authenticated;

-- Missing preferences mean opt-out. A rotated token keeps its outstanding jobs.
create function public.community_push_settings(p_install uuid, p_token text default null,
  p_comments boolean default null, p_replies boolean default null, p_remove boolean default false)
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
    insert into private.push_preferences values(u,p_comments,p_replies)
    on conflict(owner) do update set comments=p_comments,replies=p_replies;
  end if;
  select * into prefs from private.push_preferences where owner=u;
  if p_remove then
    delete from private.push_devices where installation=p_install and owner=u;
  elsif p_token is not null then
    delete from private.push_devices where (installation=p_install or token=p_token)
      and (owner<>u or installation<>p_install);
    if prefs.comments or prefs.replies then
      insert into private.push_devices(installation,owner,token) values(p_install,u,p_token)
      on conflict(installation) do update set token=p_token where push_devices.owner=u
      returning generation into g;
    end if;
  end if;
  if not (prefs.comments or prefs.replies) then
    delete from private.push_devices where owner=u;
  end if;
  return jsonb_build_object('comments',prefs.comments,'replies',prefs.replies,'generation',g);
end $$;
revoke all on function public.community_push_settings from public,anon;
grant execute on function public.community_push_settings to authenticated;

-- AFTER sees parent_id normalized by prepare_community_comment.
create function private.queue_community_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  recipient uuid;
  writer uuid;
begin
  select author_id into writer from public.community_posts where id=new.post_id;
  if new.reply_to_comment_id is not null then
    select author_id into recipient from public.community_comments
    where id=new.reply_to_comment_id and post_id=new.post_id
      and coalesce(parent_id,id)=new.parent_id and id<>new.id;
    if not found then raise exception 'invalid reply target' using errcode='23514'; end if;
  elsif new.parent_id is null then
    recipient := writer;
  else
    return null; -- older clients do not identify the selected reply
  end if;
  if recipient<>new.author_id then
    insert into private.push_jobs(comment_id,generation)
    select new.id,d.generation from private.push_devices d
    join private.push_preferences p using(owner)
    where d.owner=recipient and (case when new.parent_id is null then p.comments else p.replies end)
    and not exists(select from public.user_blocks where
      (blocker_id=recipient and blocked_id in (writer,new.author_id)) or
      (blocked_id=recipient and blocker_id in (writer,new.author_id)));
  end if;
  return null;
end $$;
create trigger queue_community_push after insert on public.community_comments
for each row execute function private.queue_community_push();

create function public.claim_community_push()
returns table(event_id uuid, generation uuid, token text, attempt int, post_id uuid, comment_id uuid, kind text)
language plpgsql security definer set search_path='' as $$
begin
  delete from private.push_jobs where created_at < now()-interval '1 day';
  return query
  with batch as (
    select j.event_id, d.token, c.post_id, c.parent_id,
      j.attempt<4 and j.created_at>now()-interval '1 hour'
      and (case when c.parent_id is null then pref.comments and d.owner=p.author_id
                else pref.replies and t.author_id=d.owner end)
      and not exists(select from public.user_blocks b where
        (b.blocker_id=d.owner and b.blocked_id in (c.author_id,p.author_id,r.author_id)) or
        (b.blocked_id=d.owner and b.blocker_id in (c.author_id,p.author_id,r.author_id))) as ok
    from private.push_jobs j join private.push_devices d on d.generation=j.generation
    join private.push_preferences pref on pref.owner=d.owner
    join public.community_comments c on c.id=j.comment_id
    join public.community_posts p on p.id=c.post_id
    left join public.community_comments t on t.id=c.reply_to_comment_id
    left join public.community_comments r on r.id=c.parent_id
    where j.status='pending' and j.due<=now()
    order by j.due limit 40 for update of j skip locked
  ), claimed as (
    update private.push_jobs j set attempt=j.attempt+1, due=now()+interval '2 minutes',
      status=case when b.ok then 'pending' else 'skipped' end
    from batch b where j.event_id=b.event_id
    returning j.*, b.token,b.post_id,b.parent_id
  )
  select x.event_id,x.generation,x.token,x.attempt,x.post_id,x.comment_id,
    case when x.parent_id is null then 'post_comment' else 'comment_reply' end
  from claimed x where x.status='pending';
end $$;

create function public.finish_community_push(p_event uuid,p_attempt int,p_token text,p_result text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_result='invalid' then
    delete from private.push_devices d using private.push_jobs j where j.event_id=p_event
      and j.generation=d.generation and j.attempt=p_attempt and d.token=p_token and j.status='pending';
  end if;
  update private.push_jobs set status=case
    when p_result='sent' then 'sent'
    when p_result in ('retry','invalid') and attempt<4 then 'pending' else 'failed' end,
    due=now()+make_interval(mins=> (array[1,5,30,30])[attempt])
  where event_id=p_event and attempt=p_attempt and status='pending';
end $$;
revoke all on function public.claim_community_push, public.finish_community_push from public,anon,authenticated;
grant execute on function public.claim_community_push, public.finish_community_push to service_role;
