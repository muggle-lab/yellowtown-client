alter policy write_today on public.parenting_comments
  with check (author_id = (select auth.uid()) and day <= (now() at time zone 'UTC')::date);
alter policy write_today on public.parenting_comments rename to write_published;

create view public.parenting_history with (security_invoker=true) as
select t.day, t.title, t.intro, count(c.id) as comment_count,
       max(c.created_at) as last_comment_at, now() as server_time
from public.parenting_topics t
left join public.parenting_comments c on c.day = t.day
where t.day < (now() at time zone 'UTC')::date
group by t.day;
grant select on public.parenting_history to anon, authenticated;
