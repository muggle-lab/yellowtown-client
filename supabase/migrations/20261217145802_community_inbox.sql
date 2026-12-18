-- One entry per source comment, independent of device registrations and FCM.
create index community_comments_author_inbox on public.community_comments(author_id);
create table private.community_inbox_reads (
  comment_id uuid primary key references public.community_comments(id) on delete cascade,
  read_at timestamptz not null default now()
);
alter table private.community_inbox_reads enable row level security;
revoke all on private.community_inbox_reads from public, anon, authenticated;

-- Only the original recipient can see or mark a comment. No client-supplied recipient.
create view private.community_inbox_items with (security_invoker=true) as
with me as (select auth.uid() as id), targets as (
  select c.id from me join public.community_posts p on p.author_id=me.id
  join public.community_comments c on c.post_id=p.id and c.parent_id is null
  where c.created_at >= now()-interval '30 days'
  union all
  select c.id from me join public.community_comments t on t.author_id=me.id
  join public.community_comments c on c.reply_to_comment_id=t.id and c.parent_id is not null
  where c.created_at >= now()-interval '30 days'
)
select c.id,c.post_id,c.created_at,c.nickname,left(c.body,150) as body,
       c.parent_id is not null as reply, seen.comment_id is null as unread
from targets join public.community_comments c using(id)
join public.community_posts p on p.id=c.post_id
left join public.community_comments root on root.id=c.parent_id
left join private.community_inbox_reads seen on seen.comment_id=c.id
cross join me
where c.author_id<>me.id and not exists (
  select from public.user_blocks b
  where (b.blocker_id=me.id and b.blocked_id in (c.author_id,p.author_id,root.author_id))
     or (b.blocked_id=me.id and b.blocker_id in (c.author_id,p.author_id,root.author_id))
);
revoke all on private.community_inbox_items from public,anon,authenticated;

create function private.community_inbox(p_owner uuid,p_list boolean,p_read uuid[])
returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or auth.uid() is distinct from p_owner then
    raise insufficient_privilege;
  end if;
  if cardinality(p_read)>0 then
    insert into private.community_inbox_reads(comment_id)
    select id from private.community_inbox_items where unread and id=any(p_read)
    on conflict do nothing;
  end if;
  if p_list then
    return (select coalesce(jsonb_agg(i order by created_at desc,id desc),'[]'::jsonb)
            from private.community_inbox_items i);
  end if;
  return (select to_jsonb(count(*)) from private.community_inbox_items where unread);
end $$;

create function public.community_inbox(p_owner uuid,p_list boolean default false,p_read uuid[] default '{}')
returns jsonb language sql security invoker set search_path='' begin atomic
  select private.community_inbox(p_owner,p_list,p_read);
end;
revoke all on function private.community_inbox(uuid,boolean,uuid[]),public.community_inbox(uuid,boolean,uuid[]) from public,anon;
grant execute on function private.community_inbox(uuid,boolean,uuid[]),public.community_inbox(uuid,boolean,uuid[]) to authenticated;
